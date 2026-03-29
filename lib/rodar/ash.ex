defmodule Rodar.Ash do
  @moduledoc """
  High-level API for BPMN workflow execution backed by Ash resources.

  This module is the primary entry point for deploying BPMN definitions,
  starting process instances, managing user tasks, and querying execution
  state. All data is persisted to PostgreSQL via Ash resources while the
  Rodar engine handles in-memory execution.

  ## Quick Start

      # 1. Deploy a BPMN workflow
      {:ok, definition} = Rodar.Ash.deploy("onboarding", bpmn_xml)

      # 2. Start an instance with input data
      {:ok, instance} = Rodar.Ash.start(definition, %{employee: "Alice"})

      # 3. List pending tasks
      {:ok, tasks} = Rodar.Ash.pending_tasks(instance)

      # 4. Complete a task with output data
      {:ok, _task} = Rodar.Ash.complete_task(hd(tasks), %{approved: true})

      # 5. Check final status
      :completed = Rodar.Ash.status(instance)

  ## Architecture

  The facade delegates to three layers:

  * **Ash Resources** — `ProcessDefinition`, `ProcessInstance`, `TaskInstance`
    handle persistence via PostgreSQL.
  * **Rodar Engine** — In-memory BPMN execution with token-based flow,
    managed by `Rodar.Process` GenServers.
  * **Bridge Modules** — `Rodar.Ash.Runtime`, `Rodar.Ash.ProcessTracker`,
    and `Rodar.Ash.DefinitionCache` translate between the two worlds.
  """

  require Ash.Query

  alias Rodar.Ash.{ProcessTracker, Runtime}

  @type definition :: Rodar.Ash.ProcessDefinition.t()
  @type instance :: Rodar.Ash.ProcessInstance.t()
  @type task :: Rodar.Ash.TaskInstance.t()

  # -- Deploy --

  @doc """
  Deploy a BPMN definition.

  Parses the BPMN XML, extracts lane assignments and node names, auto-increments
  the version for the given `process_key`, and registers the definition with the
  Rodar engine for execution.

  ## Options

  * `:name` — Human-readable name for the definition. Defaults to `process_key`.

  ## Examples

      {:ok, def} = Rodar.Ash.deploy("onboarding", bpmn_xml)
      def.version   #=> 1
      def.status    #=> :active

      # Deploying the same key again increments the version
      {:ok, def_v2} = Rodar.Ash.deploy("onboarding", updated_xml)
      def_v2.version #=> 2
  """
  @spec deploy(String.t(), String.t(), keyword()) ::
          {:ok, definition()} | {:error, Ash.Error.t()}
  def deploy(process_key, bpmn_xml, opts \\ []) do
    name = Keyword.get(opts, :name, process_key)

    Rodar.Ash.ProcessDefinition
    |> Ash.Changeset.for_create(
      :deploy,
      %{
        process_key: process_key,
        name: name,
        bpmn_xml: bpmn_xml
      },
      domain: Rodar.Ash.Domain
    )
    |> Ash.create(domain: Rodar.Ash.Domain)
  end

  # -- Start --

  @doc """
  Start a new process instance from a deployed definition.

  Creates a `ProcessInstance` record, snapshots the definition's BPMN XML and
  version, then activates execution in the Rodar engine. The instance will
  transition to `:suspended` if a user task is reached, or `:completed` if
  all paths reach end events.

  ## Examples

      {:ok, instance} = Rodar.Ash.start(definition, %{requester: "Alice"})
      Rodar.Ash.status(instance) #=> :suspended
  """
  @spec start(definition(), map(), keyword()) ::
          {:ok, instance()} | {:error, Ash.Error.t()}
  def start(definition, input_data \\ %{}, _opts \\ []) do
    Rodar.Ash.ProcessInstance
    |> Ash.Changeset.for_create(
      :start,
      %{
        definition_id: definition.id,
        input_data: input_data
      },
      domain: Rodar.Ash.Domain
    )
    |> Ash.create(domain: Rodar.Ash.Domain)
  end

  # -- Tasks --

  @doc """
  Complete a pending user task with output data.

  Resumes execution in the Rodar engine by passing `output_data` to the
  waiting task node, marks the `TaskInstance` as completed, and syncs
  the updated process state to the database.

  ## Examples

      {:ok, completed_task} = Rodar.Ash.complete_task(task, %{approved: true})
      completed_task.status #=> :completed
  """
  @spec complete_task(task(), map(), keyword()) ::
          {:ok, task()} | {:error, any()}
  def complete_task(task_instance, output_data \\ %{}, _opts \\ []) do
    Runtime.resume_task(task_instance, output_data)
  end

  @doc """
  List pending tasks for a process instance.

  Returns all `TaskInstance` records with status `:pending` for the given
  instance. Optionally filter by BPMN lane name.

  ## Options

  * `:lane` — Filter to tasks assigned to this lane (e.g., `"HR Department"`).

  ## Examples

      {:ok, all_tasks} = Rodar.Ash.pending_tasks(instance)
      {:ok, hr_tasks}  = Rodar.Ash.pending_tasks(instance, lane: "HR Department")
  """
  @spec pending_tasks(instance(), keyword()) ::
          {:ok, [task()]} | {:error, Ash.Error.t()}
  def pending_tasks(instance, opts \\ []) do
    lane_name = Keyword.get(opts, :lane)

    if lane_name do
      Rodar.Ash.TaskInstance
      |> Ash.Query.for_read(:for_lane, %{lane_name: lane_name}, domain: Rodar.Ash.Domain)
      |> Ash.Query.filter(process_instance_id == ^instance.id)
      |> Ash.read(domain: Rodar.Ash.Domain)
    else
      Rodar.Ash.TaskInstance
      |> Ash.Query.for_read(:pending, %{}, domain: Rodar.Ash.Domain)
      |> Ash.Query.filter(process_instance_id == ^instance.id)
      |> Ash.read(domain: Rodar.Ash.Domain)
    end
  end

  # -- Query --

  @doc """
  Get the current status of a process instance.

  If the Rodar engine process is still alive, returns the live status
  (with suspended-to-completed detection when no active nodes remain).
  Otherwise, returns the last persisted status from the database.

  ## Examples

      Rodar.Ash.status(instance) #=> :suspended
  """
  @spec status(instance()) :: atom()
  def status(instance) do
    case ProcessTracker.lookup(instance.id) do
      {:ok, pid} ->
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

      :error ->
        instance.status
    end
  end

  @doc """
  Get the execution history (visited nodes) of a process instance.

  Returns the live history from the engine if available, or the
  last-synced `visited_nodes` list from the database.

  ## Examples

      history = Rodar.Ash.history(instance)
      # Live: [%{node_id: "Start_1", ...}, %{node_id: "UserTask_1", ...}]
      # DB fallback: ["Start_1", "UserTask_1"]
  """
  @spec history(instance()) :: [map()] | [String.t()]
  def history(instance) do
    case ProcessTracker.lookup(instance.id) do
      {:ok, pid} ->
        context = Rodar.Process.get_context(pid)
        Rodar.Context.get_history(context)

      :error ->
        instance.visited_nodes || []
    end
  end

  @doc """
  Get the current process data (variables) of an instance.

  Returns live data from the engine if available, or the last-synced
  `current_data` from the database.

  ## Examples

      data = Rodar.Ash.data(instance)
      data["approved"] #=> true
  """
  @spec data(instance()) :: map()
  def data(instance) do
    case ProcessTracker.lookup(instance.id) do
      {:ok, pid} ->
        context = Rodar.Process.get_context(pid)
        Rodar.Context.get(context, :data)

      :error ->
        instance.current_data || %{}
    end
  end

  # -- Lifecycle --

  @doc """
  Terminate a running or suspended process instance.

  Stops the Rodar engine process, unregisters it from the tracker,
  and persists `:terminated` status to the database.

  ## Examples

      :ok = Rodar.Ash.terminate(instance)
  """
  @spec terminate(instance()) :: :ok | {:error, any()}
  def terminate(instance) do
    Runtime.terminate_instance(instance.id)
  end
end
