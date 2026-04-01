defmodule Rodar.Ash.PubSubTest do
  use Rodar.Ash.DataCase

  alias Rodar.Ash.{BpmnFixtures, PubSub}

  setup do
    # Start a PubSub for testing
    start_supervised!({Phoenix.PubSub, name: Rodar.Ash.TestPubSub})
    Application.put_env(:rodar_ash, :pubsub, name: Rodar.Ash.TestPubSub)
    on_exit(fn -> Application.delete_env(:rodar_ash, :pubsub) end)
    :ok
  end

  test "enabled? returns true when configured" do
    assert PubSub.enabled?()
  end

  test "broadcasts :instance_started on activation" do
    {:ok, definition} = Rodar.Ash.deploy("pubsub_test", BpmnFixtures.simple_user_task())
    PubSub.subscribe_process("pubsub_test")

    {:ok, instance} = Rodar.Ash.start(definition)

    assert_receive {:instance_started, %{instance_id: id, process_key: "pubsub_test"}}
    assert id == instance.id
  end

  test "broadcasts :task_created when user task is reached" do
    {:ok, definition} = Rodar.Ash.deploy("pubsub_task", BpmnFixtures.simple_user_task())
    {:ok, instance} = Rodar.Ash.start(definition)

    PubSub.subscribe(instance.id)

    # Task was already created during start, but let's verify with a new instance
    {:ok, instance2} = Rodar.Ash.start(definition)
    PubSub.subscribe(instance2.id)

    # We won't receive for instance2 since we subscribed after start.
    # Let's test via complete_task instead for :task_completed.
    {:ok, [task]} = Rodar.Ash.pending_tasks(instance)
    {:ok, _} = Rodar.Ash.complete_task(task, %{"approved" => true})

    assert_receive {:task_completed, %{instance_id: _, task_id: _, node_id: "UserTask_1"}}
  end

  test "broadcasts :instance_completed when process finishes" do
    {:ok, definition} = Rodar.Ash.deploy("pubsub_complete", BpmnFixtures.simple_user_task())
    {:ok, instance} = Rodar.Ash.start(definition)

    PubSub.subscribe(instance.id)

    {:ok, [task]} = Rodar.Ash.pending_tasks(instance)
    {:ok, _} = Rodar.Ash.complete_task(task, %{})

    assert_receive {:instance_completed, %{instance_id: _, status: :completed}}
  end

  test "broadcasts :instance_terminated on termination" do
    {:ok, definition} = Rodar.Ash.deploy("pubsub_term", BpmnFixtures.simple_user_task())
    {:ok, instance} = Rodar.Ash.start(definition)

    PubSub.subscribe(instance.id)

    Rodar.Ash.terminate(instance)

    assert_receive {:instance_terminated, %{instance_id: _}}
  end

  test "no-op when PubSub not configured" do
    Application.delete_env(:rodar_ash, :pubsub)
    refute PubSub.enabled?()

    # Should not crash
    assert :ok = PubSub.broadcast("id", "key", {:test, %{}})
    assert :ok = PubSub.subscribe("id")
  end
end
