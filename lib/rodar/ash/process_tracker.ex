defmodule Rodar.Ash.ProcessTracker do
  @moduledoc """
  Bidirectional mapping between Ash ProcessInstance IDs and Rodar process PIDs.

  When a process instance is activated, the Runtime registers the Rodar
  `Rodar.Process` PID here so that subsequent operations (status checks,
  task completion, termination) can locate the live engine process.

  ## Implementation

  Uses a single ETS table with two key patterns for O(1) lookups in
  both directions:

  * `{:id, instance_id} → pid` — Find the engine PID for an Ash record.
  * `{:pid, pid} → instance_id` — Find the Ash record for an engine PID.

  Each registered PID is monitored via `Process.monitor/1`. When a Rodar
  process exits (normal completion, crash, or termination), the `:DOWN`
  message triggers automatic cleanup of both ETS entries.
  """

  use GenServer

  @table __MODULE__

  @doc false
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "Register a mapping between an instance ID and a Rodar process PID."
  @spec register(String.t(), pid()) :: :ok
  def register(instance_id, pid) when is_binary(instance_id) and is_pid(pid) do
    GenServer.call(__MODULE__, {:register, instance_id, pid})
  end

  @doc "Look up the PID for an instance ID."
  @spec lookup(String.t()) :: {:ok, pid()} | :error
  def lookup(instance_id) when is_binary(instance_id) do
    case :ets.lookup(@table, {:id, instance_id}) do
      [{_, pid}] -> {:ok, pid}
      [] -> :error
    end
  end

  @doc "Look up the instance ID for a PID."
  @spec pid_to_instance(pid()) :: {:ok, String.t()} | :error
  def pid_to_instance(pid) when is_pid(pid) do
    case :ets.lookup(@table, {:pid, pid}) do
      [{_, instance_id}] -> {:ok, instance_id}
      [] -> :error
    end
  end

  @doc "Remove a mapping by instance ID."
  @spec unregister(String.t()) :: :ok
  def unregister(instance_id) when is_binary(instance_id) do
    GenServer.call(__MODULE__, {:unregister, instance_id})
  end

  # Server

  @impl true
  def init(_opts) do
    table = :ets.new(@table, [:named_table, :set, :protected, read_concurrency: true])
    {:ok, %{table: table, monitors: %{}}}
  end

  @impl true
  def handle_call({:register, instance_id, pid}, _from, state) do
    :ets.insert(@table, {{:id, instance_id}, pid})
    :ets.insert(@table, {{:pid, pid}, instance_id})
    ref = Process.monitor(pid)
    {:reply, :ok, put_in(state, [:monitors, pid], {ref, instance_id})}
  end

  def handle_call({:unregister, instance_id}, _from, state) do
    case :ets.lookup(@table, {:id, instance_id}) do
      [{_, pid}] ->
        cleanup(instance_id, pid, state)

      [] ->
        {:reply, :ok, state}
    end
  end

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state) do
    case Map.pop(state.monitors, pid) do
      {{_ref, instance_id}, monitors} ->
        :ets.delete(@table, {:id, instance_id})
        :ets.delete(@table, {:pid, pid})
        {:noreply, %{state | monitors: monitors}}

      {nil, _} ->
        {:noreply, state}
    end
  end

  defp cleanup(instance_id, pid, state) do
    :ets.delete(@table, {:id, instance_id})
    :ets.delete(@table, {:pid, pid})

    state =
      case Map.pop(state.monitors, pid) do
        {{ref, _}, monitors} ->
          Process.demonitor(ref, [:flush])
          %{state | monitors: monitors}

        {nil, _} ->
          state
      end

    {:reply, :ok, state}
  end
end
