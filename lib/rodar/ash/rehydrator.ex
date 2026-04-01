defmodule Rodar.Ash.Rehydrator do
  @moduledoc """
  Reconciles orphaned process instances on application startup.

  When the BEAM restarts, any process instances that were `:running` or
  `:suspended` in the database no longer have live Rodar engine processes.
  The Rehydrator scans for these orphaned records and attempts to restore
  them from their persisted snapshots.

  ## Startup Sequence

  1. Query `ProcessInstance` for records with status `:running` or `:suspended`.
  2. For each, check if a live PID already exists in `ProcessTracker`.
  3. If no live PID, attempt rehydration:
     a. Ensure the definition is registered in `DefinitionCache`.
     b. Call `Rodar.Process.rehydrate/1` to restore the engine process.
     c. Register the returned PID in `ProcessTracker`.
     d. Wire hooks via `Runtime`.
  4. Log the results (recovered count, failed count).

  ## Supervision

  Started as a `Task` child in the application supervisor. Runs once and exits.
  """

  use Task, restart: :temporary

  require Ash.Query
  require Logger

  alias Rodar.Ash.{DefinitionCache, ProcessTracker, Runtime}

  @doc false
  def start_link(_opts) do
    Task.start_link(__MODULE__, :run, [])
  end

  @doc """
  Scan for orphaned instances and rehydrate them.

  Returns `{recovered, failed}` counts.
  """
  @spec run() :: {non_neg_integer(), non_neg_integer()}
  def run do
    orphans = find_orphaned_instances()

    if orphans == [] do
      {0, 0}
    else
      Logger.info(
        "[Rodar.Ash.Rehydrator] Found #{length(orphans)} orphaned instance(s), attempting recovery"
      )

      {recovered, failed} =
        Enum.reduce(orphans, {0, 0}, fn instance, {ok, err} ->
          case rehydrate_instance(instance) do
            :ok ->
              {ok + 1, err}

            {:error, reason} ->
              Logger.warning(
                "[Rodar.Ash.Rehydrator] Failed to rehydrate instance #{instance.id}: #{inspect(reason)}"
              )

              {ok, err + 1}
          end
        end)

      Logger.info(
        "[Rodar.Ash.Rehydrator] Recovery complete: #{recovered} recovered, #{failed} failed"
      )

      {recovered, failed}
    end
  end

  defp find_orphaned_instances do
    case Rodar.Ash.ProcessInstance
         |> Ash.Query.for_read(:read, %{}, domain: Rodar.Ash.Domain)
         |> Ash.Query.filter(status in [:running, :suspended])
         |> Ash.Query.load(:definition)
         |> Ash.read(domain: Rodar.Ash.Domain) do
      {:ok, instances} ->
        Enum.reject(instances, fn instance ->
          case ProcessTracker.lookup(instance.id) do
            {:ok, _pid} -> true
            :error -> false
          end
        end)

      {:error, _} ->
        []
    end
  end

  defp rehydrate_instance(instance) do
    definition = instance.definition

    with :ok <- ensure_definition_cached(definition),
         {:ok, pid} <- rehydrate_engine(instance),
         :ok <- ProcessTracker.register(instance.id, pid) do
      context = Rodar.Process.get_context(pid)
      wire_hooks(context, instance.id, definition)
      :ok
    end
  end

  defp ensure_definition_cached(definition) do
    case DefinitionCache.lookup(definition.process_key, definition.version) do
      {:ok, _} ->
        :ok

      :error ->
        # Re-parse and register from the stored BPMN XML
        diagram = Rodar.Engine.Diagram.load(definition.bpmn_xml)

        case diagram.processes do
          [process_tuple | _] ->
            DefinitionCache.register(definition.process_key, process_tuple, definition.version)
            :ok

          [] ->
            {:error, "no processes in definition #{definition.id}"}
        end
    end
  end

  defp rehydrate_engine(instance) do
    # Rodar.Process.rehydrate/1 uses the Rodar engine instance_id (not the Ash UUID).
    # We need to find it from the persistence layer.
    engine_instance_ids = Rodar.Persistence.list()

    # Try each persisted snapshot to find one matching this Ash instance.
    # The snapshot contains process_id which matches definition.process_key.
    matching =
      Enum.find(engine_instance_ids, fn engine_id ->
        case Rodar.Persistence.load(engine_id) do
          {:ok, snapshot} ->
            snapshot.process_id == instance.definition.process_key and
              snapshot.status in [:running, :suspended]

          _ ->
            false
        end
      end)

    case matching do
      nil -> {:error, "no snapshot found for instance #{instance.id}"}
      engine_id -> Rodar.Process.rehydrate(engine_id)
    end
  end

  defp wire_hooks(context, instance_id, definition) do
    Runtime.wire_hooks_for_rehydration(context, instance_id, definition)
  end
end
