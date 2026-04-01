import Config

config :rodar_ash,
  ash_domains: [Rodar.Ash.Domain],
  ecto_repos: [Rodar.Ash.Repo]

config :rodar, :persistence,
  adapter: Rodar.Ash.Persistence,
  auto_dehydrate: true

import_config "#{config_env()}.exs"
