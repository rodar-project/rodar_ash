defmodule Rodar.Ash.PersistenceTest do
  use Rodar.Ash.DataCase

  require Ash.Query

  alias Rodar.Ash.Persistence

  @snapshot %{
    version: 1,
    instance_id: "test-instance-001",
    process_id: "test_process",
    definition_version: 1,
    status: :suspended,
    root_token: %{
      id: "tok-001",
      current_node: "UserTask_1",
      state: :active,
      parent_id: nil,
      created_at: 1_000_000
    },
    context_state: %{
      init: %{},
      data: %{"requester" => "Alice"},
      process: %{},
      nodes: %{},
      history: []
    },
    dehydrated_at: System.system_time(:millisecond)
  }

  test "save and load round-trip" do
    assert :ok = Persistence.save("test-001", @snapshot)
    assert {:ok, loaded} = Persistence.load("test-001")

    assert loaded.instance_id == "test-instance-001"
    assert loaded.process_id == "test_process"
    assert loaded.status == :suspended
    assert loaded.context_state.data["requester"] == "Alice"
  end

  test "save upserts on same instance_id" do
    assert :ok = Persistence.save("test-002", @snapshot)

    updated = %{@snapshot | status: :completed}
    assert :ok = Persistence.save("test-002", updated)

    {:ok, loaded} = Persistence.load("test-002")
    assert loaded.status == :completed
  end

  test "load returns error for unknown instance" do
    assert {:error, :not_found} = Persistence.load("nonexistent")
  end

  test "delete removes snapshot" do
    Persistence.save("test-003", @snapshot)
    assert :ok = Persistence.delete("test-003")
    assert {:error, :not_found} = Persistence.load("test-003")
  end

  test "list returns all instance IDs" do
    Persistence.save("list-a", @snapshot)
    Persistence.save("list-b", @snapshot)

    ids = Persistence.list()
    assert "list-a" in ids
    assert "list-b" in ids
  end

  test "cleanup_expired removes old completed snapshots" do
    old_snapshot = %{@snapshot | status: :completed}
    Persistence.save("expired-001", old_snapshot)

    # Manually backdate the dehydrated_at via Ecto
    old_time = DateTime.add(DateTime.utc_now(), -31 * 86_400, :second)

    import Ecto.Query

    from(s in "rodar_process_snapshots", where: s.instance_id == "expired-001")
    |> Rodar.Ash.Repo.update_all(set: [dehydrated_at: old_time])

    # With retention_days configured, cleanup should remove it
    Application.put_env(:rodar_ash, :persistence, retention_days: 30)
    deleted = Persistence.cleanup_expired()
    assert deleted >= 1
    assert {:error, :not_found} = Persistence.load("expired-001")
  after
    Application.delete_env(:rodar_ash, :persistence)
  end
end
