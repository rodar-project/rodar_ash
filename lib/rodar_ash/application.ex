defmodule RodarAsh.Application do
  @moduledoc """
  OTP Application supervisor for `rodar_ash`.

  Starts the following children under a `:one_for_one` strategy:

  * `Rodar.Ash.Repo` — Ecto/AshPostgres repository for PostgreSQL.
  * `Rodar.Ash.DefinitionCache` — ETS-backed cache for parsed BPMN definitions.
  * `Rodar.Ash.ProcessTracker` — Bidirectional PID ↔ instance ID registry.
  """

  use Application

  @doc false
  def start(_type, _args) do
    children = [
      Rodar.Ash.Repo,
      Rodar.Ash.DefinitionCache,
      Rodar.Ash.ProcessTracker
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: RodarAsh.Supervisor)
  end
end
