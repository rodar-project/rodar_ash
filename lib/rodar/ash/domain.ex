defmodule Rodar.Ash.Domain do
  @moduledoc """
  Ash domain for the `rodar_ash` package.

  Registers the core resources that model BPMN workflow execution:

  * `Rodar.Ash.ProcessDefinition` — Deployed BPMN definitions (blueprints).
  * `Rodar.Ash.ProcessInstance` — Running workflow instances.
  * `Rodar.Ash.TaskInstance` — User/manual tasks awaiting completion.
  * `Rodar.Ash.ProcessSnapshot` — Serialized engine state for persistence.
  """

  use Ash.Domain

  resources do
    resource(Rodar.Ash.ProcessDefinition)
    resource(Rodar.Ash.ProcessInstance)
    resource(Rodar.Ash.TaskInstance)
    resource(Rodar.Ash.ProcessSnapshot)
  end
end
