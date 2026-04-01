# RodarAsh

Ash Framework integration for the [Rodar](https://hex.pm/packages/rodar) BPMN engine.

Deploy BPMN 2.0 workflows, execute them with Rodar's token-based engine, and
persist everything to PostgreSQL through Ash resources — with a single
high-level API.

## Features

- **Deploy** BPMN definitions with automatic version management
- **Start** process instances with input data
- **Complete** user and manual tasks to advance workflow execution
- **Query** pending tasks, process status, execution history, and live data
- **Terminate** running instances
- Lane assignment and node name caching at deploy time
- Automatic state synchronization between engine and database

## Requirements

- Elixir ~> 1.16
- PostgreSQL 16+
- Rodar ~> 1.4

## Installation

Add `rodar_ash` to your dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:rodar_ash, "~> 0.1.0"}
  ]
end
```

## Setup

### 1. Configure the repository

```elixir
# config/config.exs
config :rodar_ash,
  ash_domains: [Rodar.Ash.Domain],
  ecto_repos: [Rodar.Ash.Repo]

# config/dev.exs
config :rodar_ash, Rodar.Ash.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "my_app_dev"
```

### 2. Run migrations

```bash
mix ash.setup
```

This creates three tables: `rodar_process_definitions`, `rodar_process_instances`,
and `rodar_task_instances`.

## Usage

```elixir
# Deploy a BPMN workflow
bpmn_xml = File.read!("priv/workflows/onboarding.bpmn")
{:ok, definition} = Rodar.Ash.deploy("onboarding", bpmn_xml)

# Start an instance with input data
{:ok, instance} = Rodar.Ash.start(definition, %{employee: "Alice"})

# List pending tasks
{:ok, tasks} = Rodar.Ash.pending_tasks(instance)

# Complete a task
{:ok, _task} = Rodar.Ash.complete_task(hd(tasks), %{approved: true})

# Check status
:completed = Rodar.Ash.status(instance)
```

### Filtering tasks by lane

```elixir
{:ok, hr_tasks} = Rodar.Ash.pending_tasks(instance, lane: "HR Department")
```

### Querying process state

```elixir
# Current status (live from engine, falls back to DB)
Rodar.Ash.status(instance)

# Process variables
Rodar.Ash.data(instance)

# Execution history (visited nodes)
Rodar.Ash.history(instance)
```

## Architecture

```
Rodar.Ash (facade API)
  |
  +-- Rodar.Ash.Domain
  |     +-- ProcessDefinition   (BPMN blueprints)
  |     +-- ProcessInstance     (running workflows)
  |     +-- TaskInstance        (user/manual tasks)
  |
  +-- Rodar.Ash.Runtime         (Ash <-> Rodar engine bridge)
  +-- Rodar.Ash.ProcessTracker  (PID <-> instance ID mapping)
  +-- Rodar.Ash.DefinitionCache (parsed BPMN cache + Registry bridge)
  +-- Rodar.Ash.Persistence     (PostgreSQL snapshot adapter)
  +-- Rodar.Ash.PubSub          (optional Phoenix.PubSub events)
  +-- Rodar.Ash.Rehydrator      (startup recovery of orphaned instances)
  +-- Rodar.Ash.Repo            (AshPostgres, PG 16+)
```

**How it works:** When you call `Rodar.Ash.start/2`, the `StartProcess` change
creates a database record, then the `after_transaction` hook starts a Rodar
engine process, wires hooks to create `TaskInstance` records when user tasks
are reached, and syncs state back to the database after execution settles.

### Persistence

Processes survive server restarts. The Rodar engine automatically dehydrates
process state when a user task suspends execution. On restart, the
`Rehydrator` recovers orphaned instances from their snapshots.

### PubSub (optional)

Subscribe to real-time workflow events for building live UIs:

```elixir
# config/config.exs
config :rodar_ash, :pubsub, name: MyApp.PubSub

# In a LiveView or GenServer
Rodar.Ash.PubSub.subscribe(instance.id)

# Receive events
def handle_info({:task_created, %{node_name: name}}, socket) do
  # A new task is ready
end

def handle_info({:instance_completed, _}, socket) do
  # Workflow finished
end
```

## License

Apache-2.0.
