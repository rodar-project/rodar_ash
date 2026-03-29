defmodule RodarAsh do
  @moduledoc """
  Ash Framework integration for the Rodar BPMN engine.

  `rodar_ash` provides Ash resources and a high-level API for BPMN workflow
  execution backed by PostgreSQL persistence. It eliminates the boilerplate
  of wiring up Rodar's in-memory engine to a database-backed application.

  ## Main Entry Point

  Use `Rodar.Ash` for the public API — deploying definitions, starting
  instances, completing tasks, and querying execution state.

  ## Architecture

  * **Resources** — `Rodar.Ash.ProcessDefinition`, `Rodar.Ash.ProcessInstance`,
    `Rodar.Ash.TaskInstance` model the domain in PostgreSQL via Ash.
  * **Runtime** — `Rodar.Ash.Runtime` bridges Ash persistence with the
    Rodar engine's in-memory GenServer execution.
  * **Infrastructure** — `Rodar.Ash.DefinitionCache` and
    `Rodar.Ash.ProcessTracker` provide fast lookups between the two worlds.
  """
end
