import Config

config :rodar_ash,
  ash_domains: [Rodar.Ash.Domain]

import_config "#{config_env()}.exs"
