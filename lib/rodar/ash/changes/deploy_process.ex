defmodule Rodar.Ash.Changes.DeployProcess do
  @moduledoc """
  Ash change for the `ProcessDefinition` `:deploy` action.

  Attached to the `:deploy` create action on `Rodar.Ash.ProcessDefinition`.
  Runs during changeset preparation (before the database insert) and
  registers an `after_action` hook for engine registration.

  ## What It Does

  1. **Parses BPMN XML** via `Rodar.Engine.Diagram.load/1`. Returns an error
     changeset if the XML is malformed or contains no processes.
  2. **Extracts metadata** — `lane_set` (BPMN lane assignments) and `node_names`
     (map of element ID → display name) from the first process in the diagram.
  3. **Auto-increments version** — Queries the latest version for the given
     `process_key` and sets `version = latest + 1`.
  4. **Forces attributes** — Sets `lane_set`, `node_names`, `version`, and
     `status: :active` on the changeset.
  5. **Registers in cache** (after_action) — Calls `DefinitionCache.register/3`
     which stores the parsed definition in ETS and registers it with
     `Rodar.Registry` so the engine can find it at activation time.
  """

  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    bpmn_xml = Ash.Changeset.get_attribute(changeset, :bpmn_xml)
    process_key = Ash.Changeset.get_attribute(changeset, :process_key)

    case parse_bpmn(bpmn_xml) do
      {:ok, process_tuple, lane_set, node_names} ->
        version = next_version(process_key)

        changeset
        |> Ash.Changeset.force_change_attribute(:lane_set, lane_set)
        |> Ash.Changeset.force_change_attribute(:node_names, node_names)
        |> Ash.Changeset.force_change_attribute(:version, version)
        |> Ash.Changeset.force_change_attribute(:status, :active)
        |> Ash.Changeset.after_action(fn _changeset, definition ->
          Rodar.Ash.DefinitionCache.register(
            definition.process_key,
            process_tuple,
            definition.version
          )

          {:ok, definition}
        end)

      {:error, reason} ->
        Ash.Changeset.add_error(changeset, field: :bpmn_xml, message: "invalid BPMN: #{reason}")
    end
  end

  defp parse_bpmn(bpmn_xml) do
    diagram = Rodar.Engine.Diagram.load(bpmn_xml)

    case diagram.processes do
      [{:bpmn_process, _attrs, _elements} = process_tuple | _] ->
        lane_set = Rodar.Ash.DefinitionCache.extract_lane_set(process_tuple)
        node_names = Rodar.Ash.DefinitionCache.extract_node_names(process_tuple)
        {:ok, process_tuple, lane_set, node_names}

      [] ->
        {:error, "no processes found in BPMN XML"}
    end
  rescue
    e -> {:error, Exception.message(e)}
  catch
    {:error, reason} -> {:error, to_string(reason)}
  end

  defp next_version(process_key) do
    case Ash.read(
           Ash.Query.for_read(Rodar.Ash.ProcessDefinition, :read)
           |> Ash.Query.filter(process_key == ^process_key)
           |> Ash.Query.sort(version: :desc)
           |> Ash.Query.limit(1),
           domain: Rodar.Ash.Domain
         ) do
      {:ok, [latest | _]} -> latest.version + 1
      {:ok, []} -> 1
      _ -> 1
    end
  end
end
