import Config

config :rodar_ash, Rodar.Ash.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "rodar_ash_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

config :ash, :disable_async?, true

config :rodar, :persistence, auto_dehydrate: false

config :logger, level: :warning
