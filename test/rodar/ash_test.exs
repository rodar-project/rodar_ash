defmodule Rodar.AshTest do
  use Rodar.Ash.DataCase

  alias Rodar.Ash.BpmnFixtures

  describe "deploy/3" do
    test "deploys a BPMN definition and caches lane_set and node_names" do
      {:ok, definition} = Rodar.Ash.deploy("onboarding", BpmnFixtures.simple_user_task())

      assert definition.process_key == "onboarding"
      assert definition.version == 1
      assert definition.status == :active
      assert definition.node_names["UserTask_1"] == "Review Request"
    end

    test "auto-increments version on repeated deploy" do
      {:ok, v1} = Rodar.Ash.deploy("versioned", BpmnFixtures.simple_user_task())
      {:ok, v2} = Rodar.Ash.deploy("versioned", BpmnFixtures.simple_user_task())

      assert v1.version == 1
      assert v2.version == 2
    end

    test "caches lanes when present" do
      {:ok, definition} = Rodar.Ash.deploy("with_lanes", BpmnFixtures.user_task_with_lanes())

      assert definition.lane_set != nil
    end

    test "returns error for invalid BPMN" do
      assert {:error, _} = Rodar.Ash.deploy("bad", "not valid xml")
    end
  end

  describe "full workflow: deploy → start → complete" do
    test "straight-through process completes immediately" do
      {:ok, definition} = Rodar.Ash.deploy("straight", BpmnFixtures.straight_through())
      {:ok, instance} = Rodar.Ash.start(definition)

      assert Rodar.Ash.status(instance) == :completed
    end

    test "user task flow: start → pending task → complete" do
      {:ok, definition} = Rodar.Ash.deploy("user_flow", BpmnFixtures.simple_user_task())
      {:ok, instance} = Rodar.Ash.start(definition, %{"requester" => "Alice"})

      # Instance should be suspended (user task waiting)
      assert Rodar.Ash.status(instance) == :suspended

      # Should have one pending task
      {:ok, tasks} = Rodar.Ash.pending_tasks(instance)
      assert length(tasks) == 1

      [task] = tasks
      assert task.node_id == "UserTask_1"
      assert task.node_name == "Review Request"
      assert task.status == :pending
      assert task.task_type == :user_task

      # Complete the task
      {:ok, completed_task} = Rodar.Ash.complete_task(task, %{"approved" => true})
      assert completed_task.status == :completed

      # Instance should now be completed
      assert Rodar.Ash.status(instance) == :completed

      # Data should reflect the output
      data = Rodar.Ash.data(instance)
      assert data["approved"] == true
    end

    test "user task with lanes assigns lane_name" do
      {:ok, definition} = Rodar.Ash.deploy("lane_flow", BpmnFixtures.user_task_with_lanes())
      {:ok, instance} = Rodar.Ash.start(definition)

      {:ok, [task]} = Rodar.Ash.pending_tasks(instance)
      assert task.lane_name == "HR Department"
    end

    test "pending_tasks with lane filter" do
      {:ok, definition} = Rodar.Ash.deploy("lane_filter", BpmnFixtures.user_task_with_lanes())
      {:ok, instance} = Rodar.Ash.start(definition)

      {:ok, hr_tasks} = Rodar.Ash.pending_tasks(instance, lane: "HR Department")
      assert length(hr_tasks) == 1

      {:ok, other_tasks} = Rodar.Ash.pending_tasks(instance, lane: "Finance")
      assert other_tasks == []
    end
  end

  describe "status/1, history/1, data/1" do
    test "history returns visited nodes" do
      {:ok, definition} = Rodar.Ash.deploy("hist", BpmnFixtures.simple_user_task())
      {:ok, instance} = Rodar.Ash.start(definition)

      history = Rodar.Ash.history(instance)
      assert is_list(history)
      assert length(history) > 0
    end

    test "data returns current process data" do
      {:ok, definition} = Rodar.Ash.deploy("data_test", BpmnFixtures.simple_user_task())
      {:ok, instance} = Rodar.Ash.start(definition, %{"key" => "value"})

      data = Rodar.Ash.data(instance)
      assert data["key"] == "value"
    end
  end

  describe "terminate/1" do
    test "terminates a running instance" do
      {:ok, definition} = Rodar.Ash.deploy("term", BpmnFixtures.simple_user_task())
      {:ok, instance} = Rodar.Ash.start(definition)

      assert :ok = Rodar.Ash.terminate(instance)

      # Re-read from DB to check persisted status
      reloaded = Ash.get!(Rodar.Ash.ProcessInstance, instance.id, domain: Rodar.Ash.Domain)
      assert reloaded.status == :terminated
    end
  end
end
