defmodule Rodar.Ash.ProcessDefinition do
  @moduledoc """
  Ash resource representing a deployed BPMN process definition.

  A process definition is the blueprint for workflow execution. It stores
  the original BPMN XML along with pre-parsed metadata (lane assignments
  and node names) cached at deploy time for fast runtime lookups.

  ## Attributes

  | Attribute    | Type    | Description |
  |-------------|---------|-------------|
  | `name`       | string  | Human-readable display name |
  | `process_key`| string  | Unique identifier for the process (e.g., `"onboarding"`) |
  | `version`    | integer | Auto-incremented on each deploy of the same `process_key` |
  | `bpmn_xml`   | string  | Raw BPMN 2.0 XML (max 2 MB) |
  | `status`     | atom    | `:draft`, `:active`, or `:deprecated` |
  | `lane_set`   | map     | Parsed lane structure from BPMN (cached at deploy) |
  | `node_names` | map     | Map of `node_id => display_name` (cached at deploy) |

  ## Actions

  * `:read` — Standard read action.
  * `:deploy` — Parses BPMN XML, extracts lanes and node names, auto-increments
    version, sets status to `:active`, and registers the definition in the
    `Rodar.Registry` for engine execution. See `Rodar.Ash.Changes.DeployProcess`.
  * `:deprecate` — Sets status to `:deprecated`.

  ## Identity

  A unique constraint on `(process_key, version)` ensures no duplicate versions.
  """

  use Ash.Resource,
    domain: Rodar.Ash.Domain,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("rodar_process_definitions")
    repo(Rodar.Ash.Repo)
  end

  attributes do
    uuid_primary_key(:id)

    attribute(:name, :string, allow_nil?: false)
    attribute(:process_key, :string, allow_nil?: false)
    attribute(:version, :integer, default: 1, allow_nil?: false)
    attribute(:bpmn_xml, :string, allow_nil?: false, constraints: [max_length: 2_000_000])

    attribute(:status, :atom,
      constraints: [one_of: [:draft, :active, :deprecated]],
      default: :draft
    )

    attribute(:lane_set, :map)
    attribute(:node_names, :map)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  identities do
    identity(:unique_key_version, [:process_key, :version])
  end

  actions do
    defaults([:read])

    create :deploy do
      accept([:name, :process_key, :bpmn_xml])
      change(Rodar.Ash.Changes.DeployProcess)
    end

    update :deprecate do
      change(set_attribute(:status, :deprecated))
    end
  end
end
