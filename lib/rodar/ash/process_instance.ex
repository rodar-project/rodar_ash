defmodule Rodar.Ash.ProcessInstance do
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
    end

    update :sync_state do
      accept([:status, :current_data, :visited_nodes, :completed_at, :error_message])
    end
  end
end
