defmodule Rodar.Ash.DataCase do
  @moduledoc """
  Test case for tests that require database access.

  Sets up the Ecto SQL Sandbox for transactional tests.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias Rodar.Ash.Repo
    end
  end

  setup tags do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(Rodar.Ash.Repo, shared: !tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
    :ok
  end
end
