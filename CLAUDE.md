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
mix test test/rodar/ash/process_definition_test.exs      # Single file
mix test test/rodar/ash/process_definition_test.exs:10   # Single test at line
mix format            # Format code (imports Ash & AshPostgres DSL)
```

Test support modules go in `test/support/` (compiled via `elixirc_paths(:test)`).

## Architecture

### Layered Design

```
Rodar.Ash (facade)          — Public API: deploy, start, complete_task, pending_tasks, etc.
  └─ Rodar.Ash.Domain       — Ash domain registering all resources
       ├─ ProcessDefinition  — BPMN definition storage (parse, cache lanes, version)
       ├─ ProcessInstance    — Workflow execution instance (status, data, history)
       └─ TaskInstance       — Individual user/manual tasks (pending, complete, cancel)
           └─ Rodar.Ash.Repo — AshPostgres repo (PG 16+, ash-functions, uuid-ossp)
```

### Resources and Tables

| Resource | Table | Key Actions |
|---|---|---|
| `ProcessDefinition` | `rodar_process_definitions` | `:read`, `:deploy`, `:deprecate` |
| `ProcessInstance` | `rodar_process_instances` | `:read`, `:start`, `:sync_state` |
| `TaskInstance` | `rodar_task_instances` | `:read`, `:pending`, `:for_lane`, `:create`, `:complete`, `:cancel` |

### Relationships

- `ProcessInstance` belongs_to `ProcessDefinition` (via `definition_id`)
- `TaskInstance` belongs_to `ProcessInstance` (via `process_instance_id`)
- `ProcessInstance` has_many `TaskInstance`

### Key Design Decisions

1. **Lane set and node names cached at deploy time** — stored on `ProcessDefinition` to avoid re-parsing BPMN XML on every task query.
2. **Hooks registered before activation** — ensures all BPMN nodes dispatch events.
3. **State sync after activation** — batch-captures visited nodes rather than per-node DB writes.
4. **PubSub at boundaries only** — broadcasts on state transitions, not every internal step.
5. **Identity constraint** — `ProcessDefinition` has a unique identity on `(process_key, version)`.

### Planned Modules (not yet implemented)

- `Rodar.Ash.Runtime` — Activates instances, wires Rodar hooks, syncs state to DB
- `Rodar.Ash.ProcessTracker` — Maps PIDs to instance IDs (GenServer or Registry)
- `Rodar.Ash.DefinitionCache` — Caches definitions and registers with `Rodar.Registry`

## Dependencies

- **rodar** (path: `../rodar`) — Core BPMN engine (parsing, execution, registry, hooks)
- **ash** (~> 3.0) — Resource/domain framework
- **ash_postgres** (~> 2.0) — PostgreSQL data layer
- **phoenix_pubsub** (~> 2.0, optional) — Real-time event broadcasting
- **jason** (~> 1.4) — JSON encoding

## Implementation Status

The project skeleton is complete (resources, domain, repo, facade signatures). All facade functions currently raise "not implemented". Phase 1 (MVP) focuses on: implementing action changes, runtime module, process tracker, definition cache, migrations, and tests. See `PRD.md` for the full roadmap (Phases 1-4).

## Commit Message Format

Follow the Rodar project convention:

```
<type>(<scope>): <subject>
```

Types: `build`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `style`, `test`
Subject: imperative present tense, no capitalized first letter, no trailing dot.
