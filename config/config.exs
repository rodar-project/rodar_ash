import Config

config :rodar_ash,
  ash_domains: [Rodar.Ash.Domain],
  ecto_repos: [Rodar.Ash.Repo]

import_config "#{config_env()}.exs"
