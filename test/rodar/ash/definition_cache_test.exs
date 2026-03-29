defmodule Rodar.Ash.DefinitionCacheTest do
  use ExUnit.Case, async: true

  alias Rodar.Ash.DefinitionCache

  @process_tuple {:bpmn_process,
                  %{
                    id: "Process_1",
                    lane_set: %{
                      id: "LS_1",
                      lanes: [
                        %{id: "L1", name: "HR", flow_node_refs: ["Task_1"], child_lane_set: nil}
                      ]
                    }
                  },
                  %{
                    "Task_1" =>
                      {:bpmn_activity_task_user, %{id: "Task_1", name: "Review Request"}},
                    "Start_1" => {:bpmn_event_start, %{id: "Start_1"}},
                    "End_1" => {:bpmn_event_end, %{id: "End_1", name: ""}}
                  }}

  test "extract_lane_set returns lane_set from process tuple" do
    lane_set = DefinitionCache.extract_lane_set(@process_tuple)
    assert lane_set.id == "LS_1"
    assert length(lane_set.lanes) == 1
  end

  test "extract_lane_set returns nil when no lanes" do
    tuple = {:bpmn_process, %{id: "P1", lane_set: nil}, %{}}
    assert DefinitionCache.extract_lane_set(tuple) == nil
  end

  test "extract_node_names builds id => name map" do
    names = DefinitionCache.extract_node_names(@process_tuple)
    assert names["Task_1"] == "Review Request"
    refute Map.has_key?(names, "Start_1")
    refute Map.has_key?(names, "End_1")
  end

  test "register and lookup round-trip" do
    {:ok, version} = DefinitionCache.register("test_proc", @process_tuple, 1)
    assert version == 1

    {:ok, entry} = DefinitionCache.lookup("test_proc", 1)
    assert entry.lane_set.id == "LS_1"
    assert entry.node_names["Task_1"] == "Review Request"
    assert entry.process_tuple == @process_tuple
  end

  test "get_lane_for_node returns lane name" do
    DefinitionCache.register("lane_test", @process_tuple, 1)

    assert {:ok, "HR"} = DefinitionCache.get_lane_for_node("lane_test", 1, "Task_1")
    assert :error = DefinitionCache.get_lane_for_node("lane_test", 1, "Unknown_Node")
  end

  test "get_node_name returns name" do
    DefinitionCache.register("name_test", @process_tuple, 1)

    assert "Review Request" = DefinitionCache.get_node_name("name_test", 1, "Task_1")
    assert nil == DefinitionCache.get_node_name("name_test", 1, "Start_1")
  end

  test "lookup returns :error for unknown key" do
    assert :error = DefinitionCache.lookup("nonexistent", 99)
  end
end
