defmodule Rodar.Ash.ProcessInstance do
  @moduledoc """
  Ash resource representing a running (or completed) BPMN process instance.

  A process instance is created when a `ProcessDefinition` is started via
  `Rodar.Ash.start/2`. It tracks the execution lifecycle from creation through
  completion, including the current process data, visited nodes, and any errors.

  ## Status Lifecycle

      :created → :running → :suspended → :completed
                         ↘ :error
                         ↘ :terminated

  * `:created` — Record exists but engine has not activated yet.
  * `:running` — Engine is actively executing nodes.
  * `:suspended` — Execution paused on a user/manual task (waiting for input).
  * `:completed` — All paths reached end events.
  * `:error` — A node returned an error during execution.
  * `:terminated` — Manually stopped via `Rodar.Ash.terminate/1`.

  ## Attributes

  | Attribute             | Type           | Description |
  |----------------------|----------------|-------------|
  | `status`              | atom           | Current lifecycle status (see above) |
  | `input_data`          | map            | Data passed at instance creation |
  | `current_data`        | map            | Live process variables (synced from engine) |
  | `visited_nodes`       | list of string | Node IDs visited during execution |
  | `error_message`       | string         | Error details when status is `:error` |
  | `definition_version`  | integer        | Version of the definition at start time |
  | `definition_snapshot` | string         | Frozen BPMN XML at start time |
  | `started_at`          | datetime       | When activation began |
  | `completed_at`        | datetime       | When execution finished or was terminated |

  ## Relationships

  * `belongs_to :definition` — The `ProcessDefinition` this instance was created from.
  * `has_many :task_instances` — `TaskInstance` records created during execution.

  ## Actions

  * `:read` — Standard read action.
  * `:start` — Creates an instance, snapshots the definition, and activates
    execution in the Rodar engine. See `Rodar.Ash.Changes.StartProcess`.
  * `:sync_state` — Internal action used by `Rodar.Ash.Runtime` to persist
    engine state (status, data, visited nodes) back to the database.
  """

  use Ash.Resource,
    domain: Rodar.Ash.Domain,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("rodar_process_instances")
    repo(Rodar.Ash.Repo)
  end

  attributes do
    uuid_primary_key(:id)

    attribute :status, :atom do
      constraints(one_of: [:created, :running, :suspended, :completed, :error, :terminated])
      default(:created)
      allow_nil?(false)
    end

    attribute(:input_data, :map, default: %{})
    attribute(:current_data, :map)
    attribute(:visited_nodes, {:array, :string}, default: [])
    attribute(:error_message, :string)

    attribute(:definition_version, :integer)
    attribute(:definition_snapshot, :string)

    attribute(:started_at, :utc_datetime)
    attribute(:completed_at, :utc_datetime)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to(:definition, Rodar.Ash.ProcessDefinition, allow_nil?: false)
    has_many(:task_instances, Rodar.Ash.TaskInstance)
  end

  actions do
    defaults([:read])

    create :start do
      accept([:definition_id, :input_data])
      change(Rodar.Ash.Changes.StartProcess)
    end

    update :sync_state do
      accept([:status, :current_data, :visited_nodes, :completed_at, :error_message])
    end
  end
end
