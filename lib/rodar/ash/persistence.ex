defmodule Rodar.Ash.Persistence do
  @moduledoc """
  PostgreSQL persistence adapter for the Rodar engine.

  Implements the `Rodar.Persistence` behaviour, storing serialized process
  snapshots in the `Rodar.Ash.ProcessSnapshot` Ash resource. This allows
  BPMN process instances to survive server restarts by dehydrating their
  state to PostgreSQL and rehydrating on startup.

  ## Configuration

      # config/config.exs
      config :rodar, :persistence,
        adapter: Rodar.Ash.Persistence,
        auto_dehydrate: true

  ## Snapshot Retention

      # config/config.exs
      config :rodar_ash, :persistence,
        retention_days: 30   # nil = keep forever

  When `retention_days` is set, expired snapshots for completed/terminated
  instances are cleaned up during `save/2` calls.
  """

  @behaviour Rodar.Persistence

  alias Rodar.Persistence.Serializer

  require Ash.Query

  @doc false
  def child_spec(_opts) do
    # No-op child — this adapter uses Ecto/Ash for persistence and does not
    # need its own process. Rodar.Application expects the adapter to be
    # supervisable, so we return a Task that completes immediately.
    %{id: __MODULE__, start: {Task, :start_link, [fn -> :ok end]}, restart: :temporary}
  end

  @doc """
  Serialize and persist a process snapshot.

  Receives a snapshot map from `Rodar.Persistence.Serializer.snapshot/1`,
  serializes it to binary, and upserts into the `ProcessSnapshot` table.
  """
  @impl Rodar.Persistence
  @spec save(String.t(), map()) :: :ok | {:error, any()}
  def save(instance_id, snapshot) do
    binary = Serializer.serialize(snapshot)

    attrs = %{
      instance_id: instance_id,
      snapshot_data: binary,
      status: snapshot.status,
      dehydrated_at: DateTime.utc_now()
    }

    case Rodar.Ash.ProcessSnapshot
         |> Ash.Changeset.for_create(:save, attrs, domain: Rodar.Ash.Domain)
         |> Ash.create(domain: Rodar.Ash.Domain) do
      {:ok, _} ->
        maybe_cleanup_expired()
        :ok

      {:error, error} ->
        {:error, error}
    end
  end

  @doc """
  Load and deserialize a snapshot by Rodar instance ID.
  """
  @impl Rodar.Persistence
  @spec load(String.t()) :: {:ok, map()} | {:error, :not_found}
  def load(instance_id) do
    case Rodar.Ash.ProcessSnapshot
         |> Ash.Query.for_read(:read, %{}, domain: Rodar.Ash.Domain)
         |> Ash.Query.filter(instance_id == ^instance_id)
         |> Ash.Query.limit(1)
         |> Ash.read(domain: Rodar.Ash.Domain) do
      {:ok, [snapshot]} ->
        {:ok, Serializer.deserialize(snapshot.snapshot_data)}

      {:ok, []} ->
        {:error, :not_found}

      {:error, _} ->
        {:error, :not_found}
    end
  end

  @doc """
  Delete a snapshot by Rodar instance ID.
  """
  @impl Rodar.Persistence
  @spec delete(String.t()) :: :ok
  def delete(instance_id) do
    case Rodar.Ash.ProcessSnapshot
         |> Ash.Query.for_read(:read, %{}, domain: Rodar.Ash.Domain)
         |> Ash.Query.filter(instance_id == ^instance_id)
         |> Ash.read(domain: Rodar.Ash.Domain) do
      {:ok, [snapshot | _]} ->
        Ash.destroy!(snapshot, action: :delete_by_instance, domain: Rodar.Ash.Domain)
        :ok

      _ ->
        :ok
    end
  end

  @doc """
  List all persisted Rodar instance IDs.
  """
  @impl Rodar.Persistence
  @spec list() :: [String.t()]
  def list do
    case Rodar.Ash.ProcessSnapshot
         |> Ash.Query.for_read(:read, %{}, domain: Rodar.Ash.Domain)
         |> Ash.read(domain: Rodar.Ash.Domain) do
      {:ok, snapshots} ->
        Enum.map(snapshots, & &1.instance_id)

      _ ->
        []
    end
  end

  @doc """
  Delete snapshots older than the configured retention period.

  Only cleans up snapshots for completed or terminated instances.
  Returns the number of deleted snapshots.
  """
  @spec cleanup_expired() :: non_neg_integer()
  def cleanup_expired do
    case retention_days() do
      nil ->
        0

      days ->
        cutoff = DateTime.add(DateTime.utc_now(), -days * 86_400, :second)

        case Rodar.Ash.ProcessSnapshot
             |> Ash.Query.for_read(:read, %{}, domain: Rodar.Ash.Domain)
             |> Ash.Query.filter(status in [:completed, :terminated] and dehydrated_at < ^cutoff)
             |> Ash.read(domain: Rodar.Ash.Domain) do
          {:ok, expired} ->
            Enum.each(expired, fn snapshot ->
              Ash.destroy!(snapshot, action: :delete_by_instance, domain: Rodar.Ash.Domain)
            end)

            length(expired)

          _ ->
            0
        end
    end
  end

  # -- Private --

  defp maybe_cleanup_expired do
    if retention_days(), do: cleanup_expired()
  end

  defp retention_days do
    Application.get_env(:rodar_ash, :persistence, [])
    |> Keyword.get(:retention_days)
  end
end
