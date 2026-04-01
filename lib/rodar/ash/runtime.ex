defmodule Rodar.Ash.Runtime do
  @moduledoc """
  Bridge between Ash resources and the Rodar BPMN engine.

  This module is the core integration layer that translates between Ash's
  declarative, database-backed world and Rodar's imperative, in-memory
  GenServer execution model.

  ## Responsibilities

  * **Activation** — Starts a Rodar process, sets input data, wires hooks,
    and triggers execution. Uses `Rodar.Workflow.start_process/2` pattern
    (start without activating → wire hooks → activate) to avoid race conditions.
  * **Hook Wiring** — Registers `:after_node` hooks on the Rodar context to
    create `TaskInstance` records when user/manual tasks are reached.
  * **State Sync** — Reads live state from the Rodar engine (status, data,
    visited nodes) and persists it to the `ProcessInstance` via `:sync_state`.
  * **Task Resumption** — Completes pending tasks by calling the appropriate
    Rodar handler (`User.resume/3` or `Manual.resume/3`) and syncing state.

  ## Important: Hook Safety

  Hooks run *inside* the Rodar process execution, potentially within
  `Task.async_stream` spawned tasks. They must **never** call back to the
  `Rodar.Process` GenServer (e.g., `Rodar.Process.status/1`) as this causes
  a deadlock. All GenServer calls happen only after `activate/1` or
  `resume/3` returns.
  """

  alias Rodar.Ash.{DefinitionCache, ProcessTracker, PubSub}

  @doc """
  Activate a process instance in the Rodar engine.

  Starts a Rodar process (without auto-activating), registers it in the
  ProcessTracker, wires hooks, then activates. Syncs state afterward.
  """
  @spec activate_instance(Ash.Resource.record(), Ash.Resource.record()) ::
          {:ok, pid()} | {:error, any()}
  def activate_instance(instance, definition) do
    process_key = definition.process_key
    input_data = instance.input_data || %{}

    with {:ok, pid} <- start_rodar_process(process_key),
         :ok <- ProcessTracker.register(instance.id, pid) do
      context = Rodar.Process.get_context(pid)

      Enum.each(input_data, fn {key, value} ->
        Rodar.Context.put_data(context, key, value)
      end)

      wire_hooks(context, instance.id, definition)
      Rodar.Process.activate(pid)

      # Sync after activate returns — safe to call back to the GenServer now
      status = sync_state(instance.id)

      PubSub.broadcast(instance.id, process_key, {
        status_event(status),
        %{instance_id: instance.id, process_key: process_key, status: status}
      })

      {:ok, pid}
    end
  rescue
    e -> {:error, Exception.message(e)}
  end

  @doc """
  Resume a user task with output data.

  Looks up the live Rodar process, resumes the task element, marks the
  TaskInstance as completed, and syncs state.
  """
  @spec resume_task(Ash.Resource.record(), map()) ::
          {:ok, Ash.Resource.record()} | {:error, any()}
  def resume_task(task_instance, output_data \\ %{}) do
    with {:ok, pid} <- ProcessTracker.lookup(task_instance.process_instance_id),
         :ok <- resume_in_engine(pid, task_instance, output_data),
         {:ok, completed_task} <- mark_task_completed(task_instance, output_data) do
      status = sync_state(task_instance.process_instance_id)

      PubSub.broadcast_instance(task_instance.process_instance_id, {
        :task_completed,
        %{
          instance_id: task_instance.process_instance_id,
          task_id: task_instance.id,
          node_id: task_instance.node_id,
          output_data: output_data
        }
      })

      if status in [:completed, :error] do
        PubSub.broadcast_instance(task_instance.process_instance_id, {
          status_event(status),
          %{instance_id: task_instance.process_instance_id, status: status}
        })
      end

      {:ok, completed_task}
    end
  end

  @doc """
  Synchronize Rodar engine state to the Ash ProcessInstance.

  Reads current state from the live Rodar process and writes it
  to the database via the `:sync_state` action.

  IMPORTANT: Must only be called from outside the Rodar process
  (not from hooks), to avoid GenServer deadlocks.
  """
  @spec sync_state(String.t()) :: atom() | {:error, any()}
  def sync_state(instance_id) do
    with {:ok, pid} <- ProcessTracker.lookup(instance_id) do
      status = resolve_status(pid)
      context = Rodar.Process.get_context(pid)
      state = Rodar.Context.get_state(context)
      history = Rodar.Context.get_history(context)
      visited = extract_visited_nodes(history)

      params = %{
        status: status,
        current_data: state.data,
        visited_nodes: visited
      }

      params =
        if status in [:completed, :terminated],
          do: Map.put(params, :completed_at, DateTime.utc_now()),
          else: params

      instance = Ash.get!(Rodar.Ash.ProcessInstance, instance_id, domain: Rodar.Ash.Domain)

      instance
      |> Ash.Changeset.for_update(:sync_state, params, domain: Rodar.Ash.Domain)
      |> Ash.update(domain: Rodar.Ash.Domain)

      status
    end
  end

  @doc """
  Terminate a running process instance.
  """
  @spec terminate_instance(String.t()) :: :ok | {:error, any()}
  def terminate_instance(instance_id) do
    case ProcessTracker.lookup(instance_id) do
      {:ok, pid} ->
        Rodar.Process.terminate(pid)
        ProcessTracker.unregister(instance_id)

        instance = Ash.get!(Rodar.Ash.ProcessInstance, instance_id, domain: Rodar.Ash.Domain)

        instance
        |> Ash.Changeset.for_update(
          :sync_state,
          %{
            status: :terminated,
            completed_at: DateTime.utc_now()
          },
          domain: Rodar.Ash.Domain
        )
        |> Ash.update(domain: Rodar.Ash.Domain)

        PubSub.broadcast_instance(instance_id, {
          :instance_terminated,
          %{instance_id: instance_id}
        })

        :ok

      :error ->
        {:error, "no live process found for instance #{instance_id}"}
    end
  end

  @doc """
  Wire hooks on a rehydrated process instance.

  Called by `Rodar.Ash.Rehydrator` after restoring a process from a snapshot.
  Registers the same `:after_node` hooks that `activate_instance/2` would.
  """
  @spec wire_hooks_for_rehydration(pid(), String.t(), Ash.Resource.record()) :: :ok
  def wire_hooks_for_rehydration(context, instance_id, definition) do
    wire_hooks(context, instance_id, definition)
  end

  # -- Private --

  defp start_rodar_process(process_key) do
    DynamicSupervisor.start_child(
      Rodar.ProcessSupervisor,
      {Rodar.Process, {process_key, %{}}}
    )
  end

  defp wire_hooks(context, instance_id, definition) do
    process_key = definition.process_key
    version = definition.version

    # Hooks run INSIDE the Rodar process execution (possibly in Task.async_stream
    # spawned tasks). They must NEVER call back to the Rodar.Process GenServer
    # or they'll deadlock. Use the context pid directly for state access.

    Rodar.Hooks.register(context, :after_node, fn meta ->
      handle_after_node(meta, instance_id, process_key, version, context)
    end)

    # on_complete and on_error are observational only here.
    # Actual DB sync happens after activate/resume returns.
  end

  defp handle_after_node(meta, instance_id, process_key, version, context) do
    node_type = meta[:node_type]

    if node_type in [:bpmn_activity_task_user, :bpmn_activity_task_manual] do
      node_id = meta[:node_id]
      create_task_instance(instance_id, node_id, node_type, process_key, version, context)
    end

    :ok
  end

  defp create_task_instance(instance_id, node_id, node_type, process_key, version, context) do
    lane_name =
      case DefinitionCache.get_lane_for_node(process_key, version, node_id) do
        {:ok, name} -> name
        :error -> nil
      end

    node_name = DefinitionCache.get_node_name(process_key, version, node_id)

    task_type =
      case node_type do
        :bpmn_activity_task_user -> :user_task
        :bpmn_activity_task_manual -> :manual_task
      end

    input_data = Rodar.Context.get(context, :data) || %{}

    case Rodar.Ash.TaskInstance
         |> Ash.Changeset.for_create(
           :create,
           %{
             node_id: node_id,
             node_name: node_name,
             lane_name: lane_name,
             task_type: task_type,
             input_data: input_data,
             process_instance_id: instance_id
           },
           domain: Rodar.Ash.Domain
         )
         |> Ash.create(domain: Rodar.Ash.Domain) do
      {:ok, task} ->
        PubSub.broadcast_instance(instance_id, {
          :task_created,
          %{
            instance_id: instance_id,
            task_id: task.id,
            node_id: node_id,
            node_name: node_name,
            lane_name: lane_name
          }
        })

        {:ok, task}

      error ->
        error
    end
  end

  defp resume_in_engine(pid, task_instance, output_data) do
    context = Rodar.Process.get_context(pid)
    process_map = Rodar.Context.get(context, :process)

    case Map.get(process_map, task_instance.node_id) do
      {:bpmn_activity_task_user, _attrs} = element ->
        Rodar.Activity.Task.User.resume(element, context, output_data)
        :ok

      {:bpmn_activity_task_manual, _attrs} = element ->
        Rodar.Activity.Task.Manual.resume(element, context, output_data)
        :ok

      nil ->
        {:error, "task node '#{task_instance.node_id}' not found in process"}

      {type, _} ->
        {:error, "node '#{task_instance.node_id}' is #{type}, not a user/manual task"}
    end
  end

  defp mark_task_completed(task_instance, output_data) do
    task_instance
    |> Ash.Changeset.for_update(:complete, %{output_data: output_data}, domain: Rodar.Ash.Domain)
    |> Ash.update(domain: Rodar.Ash.Domain)
  end

  defp resolve_status(pid) do
    case Rodar.Process.status(pid) do
      :suspended ->
        context = Rodar.Process.get_context(pid)
        nodes = Rodar.Context.get(context, :nodes)

        has_active =
          Enum.any?(nodes || %{}, fn
            {key, %{active: true}} when is_binary(key) -> true
            _ -> false
          end)

        if has_active, do: :suspended, else: :completed

      other ->
        other
    end
  end

  defp extract_visited_nodes(history) do
    history
    |> Enum.map(& &1[:node_id])
    |> Enum.filter(&is_binary/1)
    |> Enum.uniq()
  end

  defp status_event(:completed), do: :instance_completed
  defp status_event(:error), do: :instance_error
  defp status_event(:terminated), do: :instance_terminated
  defp status_event(:suspended), do: :instance_started
  defp status_event(_), do: :instance_started
end
