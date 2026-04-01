defmodule Rodar.Ash.ProcessSnapshot do
  @moduledoc """
  Ash resource for persisting serialized Rodar engine snapshots.

  When a Rodar process is dehydrated (either automatically on user task
  suspension or explicitly), its full execution state is serialized to binary
  and stored in this resource. On server restart, snapshots are used to
  rehydrate processes back to their pre-crash state.

  ## Attributes

  | Attribute            | Type           | Description |
  |---------------------|----------------|-------------|
  | `instance_id`        | string         | Rodar engine instance ID (unique key for upsert) |
  | `process_instance_id`| uuid           | FK to `ProcessInstance` (for querying) |
  | `snapshot_data`      | binary         | Erlang term binary from `Rodar.Persistence.Serializer` |
  | `status`             | atom           | Process status at dehydration time |
  | `dehydrated_at`      | utc_datetime_usec | When the snapshot was taken |

  ## Actions

  * `:read` — Standard read.
  * `:save` — Upsert a snapshot keyed by `instance_id`.
  * `:delete_by_instance` — Remove a snapshot by `instance_id`.
  """

  use Ash.Resource,
    domain: Rodar.Ash.Domain,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("rodar_process_snapshots")
    repo(Rodar.Ash.Repo)
  end

  attributes do
    uuid_primary_key(:id)

    attribute(:instance_id, :string, allow_nil?: false)
    attribute(:snapshot_data, :binary, allow_nil?: false)

    attribute(:status, :atom,
      constraints: [one_of: [:created, :running, :suspended, :completed, :error, :terminated]]
    )

    attribute(:dehydrated_at, :utc_datetime_usec, allow_nil?: false)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to(:process_instance, Rodar.Ash.ProcessInstance)
  end

  identities do
    identity(:unique_instance_id, [:instance_id])
  end

  actions do
    defaults([:read])

    create :save do
      accept([:instance_id, :snapshot_data, :status, :dehydrated_at, :process_instance_id])
      upsert?(true)
      upsert_identity(:unique_instance_id)
      upsert_fields([:snapshot_data, :status, :dehydrated_at])
    end

    destroy :delete_by_instance do
      require_atomic?(false)
    end
  end
end
