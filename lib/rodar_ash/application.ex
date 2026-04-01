defmodule RodarAsh.Application do
  @moduledoc """
  OTP Application supervisor for `rodar_ash`.

  Starts the following children under a `:one_for_one` strategy:

  * `Rodar.Ash.Repo` — Ecto/AshPostgres repository for PostgreSQL.
  * `Rodar.Ash.DefinitionCache` — ETS-backed cache for parsed BPMN definitions.
  * `Rodar.Ash.ProcessTracker` — Bidirectional PID ↔ instance ID registry.
  * `Rodar.Ash.Rehydrator` — One-shot startup task to recover orphaned instances.
  """

  use Application

  @doc false
  def start(_type, _args) do
    children =
      [
        Rodar.Ash.Repo,
        Rodar.Ash.DefinitionCache,
        Rodar.Ash.ProcessTracker
      ] ++ rehydrator_children()

    Supervisor.start_link(children, strategy: :one_for_one, name: RodarAsh.Supervisor)
  end

  defp rehydrator_children do
    if Application.get_env(:rodar_ash, :skip_rehydrator, false) do
      []
    else
      [Rodar.Ash.Rehydrator]
    end
  end
end
