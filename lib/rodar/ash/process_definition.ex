defmodule Rodar.Ash.ProcessDefinition do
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
    end

    update :deprecate do
      change(set_attribute(:status, :deprecated))
    end
  end
end
