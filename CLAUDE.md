# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

`rodar_ash` is an Elixir package providing Ash Framework integration for the Rodar BPMN Engine. It eliminates ~300 lines of boilerplate that every Phoenix/Ash application needs to use Rodar in production with PostgreSQL. Version 0.1.0, targeting Elixir ~> 1.16.

The core Rodar engine lives at `../rodar` (path dependency). See its CLAUDE.md for engine internals (token model, context, registry, hooks, etc.).

## Build & Development Commands

```shell
mix deps.get          # Fetch dependencies
mix compile           # Compile
mix test              # Run all tests
mix test test/rodar/ash_test.exs                    # Single file
mix test test/rodar/ash_test.exs:36                 # Single test at line
mix format            # Format code (imports Ash & AshPostgres DSL)
mix docs              # Generate ExDoc documentation
mix ash.codegen <name>  # Generate migrations after resource changes
mix ash.setup         # Create database and run migrations
mix ash.migrate       # Run pending migrations
```

Test support modules go in `test/support/` (compiled via `elixirc_paths(:test)`).

## Architecture

### Layered Design

```
Rodar.Ash (facade)              — Public API: deploy, start, complete_task, etc.
  ├─ Rodar.Ash.Domain           — Ash domain registering all resources
  │    ├─ ProcessDefinition     — BPMN definition storage (parse, cache, version)
  │    ├─ ProcessInstance       — Workflow instance (status, data, history)
  │    └─ TaskInstance          — User/manual tasks (pending, complete, cancel)
  │
  ├─ Rodar.Ash.Runtime          — Core bridge: activate, wire hooks, sync state
  ├─ Rodar.Ash.ProcessTracker   — Bidirectional PID <-> instance_id mapping (ETS)
  ├─ Rodar.Ash.DefinitionCache  — Parsed BPMN cache + Rodar.Registry bridge (ETS)
  ├─ Rodar.Ash.Persistence      — PostgreSQL adapter for Rodar.Persistence behaviour
  ├─ Rodar.Ash.PubSub           — Optional Phoenix.PubSub event broadcasting
  ├─ Rodar.Ash.Rehydrator       — Startup recovery of orphaned instances
  └─ Rodar.Ash.Repo             — AshPostgres repo (PG 16+)
```

### Resources and Tables

| Resource | Table | Key Actions |
|---|---|---|
| `ProcessDefinition` | `rodar_process_definitions` | `:read`, `:deploy`, `:deprecate` |
| `ProcessInstance` | `rodar_process_instances` | `:read`, `:start`, `:sync_state` |
| `TaskInstance` | `rodar_task_instances` | `:read`, `:pending`, `:for_lane`, `:create`, `:complete`, `:cancel` |
| `ProcessSnapshot` | `rodar_process_snapshots` | `:read`, `:save` (upsert), `:delete_by_instance` |

### Custom Ash Changes

- `Rodar.Ash.Changes.DeployProcess` — On `:deploy`: parses BPMN, extracts lanes/names, auto-versions, registers in cache (after_action).
- `Rodar.Ash.Changes.StartProcess` — On `:start`: loads definition, snapshots BPMN, activates engine (after_transaction).

### Key Design Decisions

1. **Lane set and node names cached at deploy time** — stored on `ProcessDefinition` to avoid re-parsing BPMN XML on every task query.
2. **Hooks registered before activation** — ensures all BPMN nodes dispatch events.
3. **State sync after activation returns** — batch-captures visited nodes rather than per-node DB writes. Hooks must never call back to the Rodar.Process GenServer (deadlock risk).
4. **after_transaction for activation** — the DB record must be committed before engine hooks can create TaskInstance records with foreign keys.
5. **Identity constraint** — `ProcessDefinition` has a unique identity on `(process_key, version)`.
6. **PubSub at boundaries** — broadcasts happen after sync_state returns, never inside hooks (except task_created which uses non-blocking PubSub.broadcast).
7. **Persistence via Ash resource** — the `Rodar.Persistence` behaviour is implemented by writing to `ProcessSnapshot` via Ash, not raw Ecto.
8. **Rehydration re-registers definitions** — on startup, the Rehydrator ensures the DefinitionCache has the definition before calling `Rodar.Process.rehydrate/1`.

### Relationships

- `ProcessInstance` belongs_to `ProcessDefinition` (via `definition_id`)
- `TaskInstance` belongs_to `ProcessInstance` (via `process_instance_id`)
- `ProcessInstance` has_many `TaskInstance`

## Dependencies

- **rodar** (path: `../rodar`) — Core BPMN engine (parsing, execution, registry, hooks)
- **ash** (~> 3.0) — Resource/domain framework
- **ash_postgres** (~> 2.0) — PostgreSQL data layer
- **phoenix_pubsub** (~> 2.0, optional) — Real-time event broadcasting
- **phoenix_live_view** (~> 1.0, optional) — LiveView components
- **jason** (~> 1.4) — JSON encoding
- **ex_doc** (~> 0.34, dev only) — Documentation generation

## Implementation Status

Phase 1 (MVP) and Phase 2 (Persistence + PubSub) are complete. Full workflow execution with PostgreSQL persistence, snapshot-based recovery, and optional PubSub broadcasting. Phase 3 (Installer + LiveView) adds `mix rodar_ash.install` and optional LiveView components. See `PRD.md` for the roadmap (Phase 4: GraphQL/JSON:API).

## Commit Message Format

Follow the Rodar project convention:

```
<type>(<scope>): <subject>
```

Types: `build`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `style`, `test`
Subject: imperative present tense, no capitalized first letter, no trailing dot.
