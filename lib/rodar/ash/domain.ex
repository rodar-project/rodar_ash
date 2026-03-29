defmodule Rodar.Ash.Domain do
  use Ash.Domain

  resources do
    resource(Rodar.Ash.ProcessDefinition)
    resource(Rodar.Ash.ProcessInstance)
    resource(Rodar.Ash.TaskInstance)
  end
end
