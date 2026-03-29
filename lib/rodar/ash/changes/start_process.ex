defmodule Rodar.Ash.Changes.StartProcess do
  @moduledoc """
  Ash change for the `ProcessInstance` `:start` action.

  Attached to the `:start` create action on `Rodar.Ash.ProcessInstance`.
  Runs during changeset preparation and registers an `after_transaction`
  hook to activate the engine process.

  ## What It Does

  1. **Loads the definition** — Reads the `ProcessDefinition` by `definition_id`
     and validates its status is `:active`. Returns an error changeset if the
     definition is not found or not active.
  2. **Snapshots metadata** — Sets `definition_version`, `definition_snapshot`
     (frozen BPMN XML), `started_at`, and initial `status: :created`.
  3. **Activates after commit** (after_transaction) — Calls
     `Rodar.Ash.Runtime.activate_instance/2` *outside* the database transaction.
     This is intentional: the `ProcessInstance` record must be committed before
     the engine starts executing, because hook callbacks (e.g., creating
     `TaskInstance` records) need the committed `instance_id` as a foreign key.
  """

  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    definition_id = Ash.Changeset.get_attribute(changeset, :definition_id)

    case load_definition(definition_id) do
      {:ok, definition} ->
        changeset
        |> Ash.Changeset.force_change_attribute(:definition_version, definition.version)
        |> Ash.Changeset.force_change_attribute(:definition_snapshot, definition.bpmn_xml)
        |> Ash.Changeset.force_change_attribute(:started_at, DateTime.utc_now())
        |> Ash.Changeset.force_change_attribute(:status, :created)
        |> Ash.Changeset.after_transaction(fn
          _changeset, {:ok, instance} ->
            case Rodar.Ash.Runtime.activate_instance(instance, definition) do
              {:ok, _pid} -> {:ok, instance}
              {:error, reason} -> {:error, Ash.Error.to_ash_error(reason)}
            end

          _changeset, {:error, error} ->
            {:error, error}
        end)

      {:error, reason} ->
        Ash.Changeset.add_error(changeset,
          field: :definition_id,
          message: reason
        )
    end
  end

  defp load_definition(nil), do: {:error, "definition_id is required"}

  defp load_definition(definition_id) do
    case Ash.get(Rodar.Ash.ProcessDefinition, definition_id, domain: Rodar.Ash.Domain) do
      {:ok, definition} ->
        if definition.status == :active do
          {:ok, definition}
        else
          {:error, "definition is not active (status: #{definition.status})"}
        end

      {:error, _} ->
        {:error, "definition not found"}
    end
  end
end
