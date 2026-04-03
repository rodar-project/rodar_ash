# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com),
and this project adheres to [Semantic Versioning](https://semver.org).

## [Unreleased]

### Added

- **Igniter installer** (`mix rodar_ash.install`) — One-command setup that
  configures repo, domain, config files, test helpers, task aliases, and
  generates database migrations
- **LiveView components** (`Rodar.Ash.Components`) — Functional components
  for rendering task lists, process status badges, and process detail views
  with `data-rodar-*` attributes for CSS styling
- **LiveView helpers** (`Rodar.Ash.Live`) — PubSub subscription helpers for
  real-time workflow monitoring in LiveView
- **Installation guide** and **LiveView integration guide**
- **PostgreSQL persistence adapter** (`Rodar.Ash.Persistence`) — Implements
  `Rodar.Persistence` behaviour, storing serialized engine snapshots in the
  database so processes survive server restarts
- **Process snapshot resource** (`Rodar.Ash.ProcessSnapshot`) — Ash resource
  for storing binary-serialized engine state with upsert support
- **PubSub integration** (`Rodar.Ash.PubSub`) — Optional Phoenix.PubSub
  wrapper broadcasting lifecycle events (instance started/completed/terminated,
  task created/completed) on per-instance and per-process topics
- **Startup rehydration** (`Rodar.Ash.Rehydrator`) — Recovers orphaned
  instances on application restart by loading snapshots, re-registering
  definitions, and rewiring hooks
- **Snapshot retention** — Configurable cleanup of expired snapshots for
  completed/terminated instances via `retention_days` setting
- **PubSub broadcasts in Runtime** — Lifecycle events emitted after
  activation, task creation, task completion, and termination

## [0.1.0] - 2026-03-29

### Added

- **Facade API** (`Rodar.Ash`) — High-level functions: `deploy/3`, `start/3`,
  `complete_task/3`, `pending_tasks/2`, `status/1`, `history/1`, `data/1`,
  `terminate/1`
- **Ash Resources**
  - `ProcessDefinition` — BPMN definition storage with deploy, deprecate actions,
    lane set and node name caching, auto-versioning per process key
  - `ProcessInstance` — Workflow instance tracking with status lifecycle
    (created → running → suspended → completed/error/terminated), definition
    snapshots, and state synchronization
  - `TaskInstance` — User and manual task records with pending/completed/cancelled
    lifecycle, lane assignment, and lane-filtered queries
- **Runtime bridge** (`Rodar.Ash.Runtime`) — Core integration between Ash
  persistence and Rodar's in-memory engine: instance activation, hook wiring,
  state synchronization, and task resumption
- **Process tracker** (`Rodar.Ash.ProcessTracker`) — Bidirectional PID to
  instance ID mapping with automatic cleanup on process exit
- **Definition cache** (`Rodar.Ash.DefinitionCache`) — ETS-backed cache for
  parsed BPMN definitions bridging to `Rodar.Registry`
- **Custom Ash changes**
  - `DeployProcess` — Parses BPMN XML, extracts lanes and node names,
    auto-increments version, registers with engine
  - `StartProcess` — Loads and validates definition, snapshots BPMN XML,
    activates engine process after transaction commit
- **OTP application** (`RodarAsh.Application`) — Supervisor for Repo,
  DefinitionCache, and ProcessTracker
- **Database migrations** for three PostgreSQL tables with foreign keys and
  unique constraints
- **ExDoc configuration** with module grouping
