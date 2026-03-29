defmodule Rodar.Ash.Repo do
  @moduledoc """
  AshPostgres repository for `rodar_ash`.

  Requires PostgreSQL 16+ and installs the `ash-functions` and `uuid-ossp`
  extensions for Ash expression support and UUID generation.

  Configure the connection in your application's config:

      config :rodar_ash, Rodar.Ash.Repo,
        username: "postgres",
        password: "postgres",
        hostname: "localhost",
        database: "rodar_ash_dev"
  """

  use AshPostgres.Repo, otp_app: :rodar_ash

  @doc false
  def installed_extensions do
    ["ash-functions", "uuid-ossp"]
  end

  @doc false
  def min_pg_version do
    %Version{major: 16, minor: 0, patch: 0}
  end
end
