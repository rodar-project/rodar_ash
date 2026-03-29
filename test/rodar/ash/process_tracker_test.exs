defmodule Rodar.Ash.ProcessTrackerTest do
  use ExUnit.Case, async: true

  alias Rodar.Ash.ProcessTracker

  test "register and lookup by instance_id" do
    pid = spawn(fn -> Process.sleep(:infinity) end)
    :ok = ProcessTracker.register("inst-1", pid)

    assert {:ok, ^pid} = ProcessTracker.lookup("inst-1")
  end

  test "pid_to_instance reverse lookup" do
    pid = spawn(fn -> Process.sleep(:infinity) end)
    :ok = ProcessTracker.register("inst-2", pid)

    assert {:ok, "inst-2"} = ProcessTracker.pid_to_instance(pid)
  end

  test "lookup returns :error for unknown instance" do
    assert :error = ProcessTracker.lookup("nonexistent")
  end

  test "unregister removes mapping" do
    pid = spawn(fn -> Process.sleep(:infinity) end)
    :ok = ProcessTracker.register("inst-3", pid)
    :ok = ProcessTracker.unregister("inst-3")

    assert :error = ProcessTracker.lookup("inst-3")
    assert :error = ProcessTracker.pid_to_instance(pid)
  end

  test "auto-cleans on process death" do
    pid = spawn(fn -> Process.sleep(:infinity) end)
    :ok = ProcessTracker.register("inst-4", pid)
    Process.exit(pid, :kill)

    # Give the monitor message time to arrive
    Process.sleep(50)

    assert :error = ProcessTracker.lookup("inst-4")
  end
end
