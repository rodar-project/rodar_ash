defmodule Rodar.Ash.TaskInstance do
  use Ash.Resource,
    domain: Rodar.Ash.Domain,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("rodar_task_instances")
    repo(Rodar.Ash.Repo)
  end

  attributes do
    uuid_primary_key(:id)

    attribute(:node_id, :string, allow_nil?: false)
    attribute(:node_name, :string)
    attribute(:lane_name, :string)

    attribute :task_type, :atom do
      constraints(one_of: [:user_task, :manual_task])
      default(:user_task)
    end

    attribute :status, :atom do
      constraints(one_of: [:pending, :completed, :cancelled])
      default(:pending)
      allow_nil?(false)
    end

    attribute(:input_data, :map, default: %{})
    attribute(:output_data, :map)
    attribute(:completed_at, :utc_datetime)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to(:process_instance, Rodar.Ash.ProcessInstance, allow_nil?: false)
  end

  actions do
    defaults([:read])

    read :pending do
      filter(expr(status == :pending))
    end

    read :for_lane do
      argument(:lane_name, :string, allow_nil?: false)
      filter(expr(status == :pending and lane_name == ^arg(:lane_name)))
    end

    create :create do
      accept([:node_id, :node_name, :lane_name, :task_type, :input_data])

      argument(:process_instance_id, :uuid, allow_nil?: false)
      change(manage_relationship(:process_instance_id, :process_instance, type: :append))
    end

    update :complete do
      accept([:output_data])
      change(set_attribute(:status, :completed))
      change(set_attribute(:completed_at, &DateTime.utc_now/0))
    end

    update :cancel do
      change(set_attribute(:status, :cancelled))
    end
  end
end
