# Installation

## Quick Start

Add `rodar_ash` to your dependencies:

```elixir
# mix.exs
def deps do
  [
    {:rodar_ash, "~> 0.1.0"}
  ]
end
```

Then run the installer:

```bash
mix deps.get
mix rodar_ash.install
```

The installer configures:

- **Repository** — Creates an AshPostgres Repo with PostgreSQL 16+ support
- **Configuration** — Sets up `config.exs`, `dev.exs`, and `test.exs` with database connections
- **Domain** — Registers `Rodar.Ash.Domain` with your application's Ash domains
- **Persistence** — Configures `Rodar.Ash.Persistence` as the snapshot adapter
- **Test helpers** — Creates a `DataCase` module with Ecto SQL Sandbox
- **Migrations** — Generates database migrations for the four Rodar tables

## Manual Setup

If you prefer manual configuration or the installer doesn't fit your setup:

### 1. Configure the repository

```elixir
# config/config.exs
config :my_app,
  ash_domains: [Rodar.Ash.Domain],
  ecto_repos: [MyApp.Repo]

config :rodar, :persistence,
  adapter: Rodar.Ash.Persistence,
  auto_dehydrate: true
```

```elixir
# config/dev.exs
config :my_app, MyApp.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "my_app_dev"
```

```elixir
# config/test.exs
config :my_app, MyApp.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "my_app_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox

config :ash, :disable_async?, true
config :rodar, :persistence, adapter: Rodar.Ash.Persistence, auto_dehydrate: false
config :my_app, skip_rehydrator: true
```

### 2. Create and migrate the database

```bash
mix ash.setup
```

### 3. Optional: Enable PubSub

For real-time event broadcasting (useful with LiveView):

```elixir
# config/config.exs
config :rodar_ash, :pubsub, name: MyApp.PubSub
```

### 4. Optional: Snapshot retention

Automatically clean up old snapshots:

```elixir
# config/config.exs
config :rodar_ash, :persistence, retention_days: 30
```

## Installer Options

| Option | Description |
|--------|-------------|
| `--repo <Module>` | Custom repo module name (default: `<App>.Repo`) |
| `--yes` / `-y` | Accept all defaults without prompting |
