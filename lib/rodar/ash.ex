defmodule Rodar.Ash do
  @moduledoc """
  High-level API for BPMN workflow execution backed by Ash resources.

  ## Usage

      # Deploy a workflow
      {:ok, definition} = Rodar.Ash.deploy("onboarding", bpmn_xml)

      # Start an execution
      {:ok, instance} = Rodar.Ash.start(definition, %{employee_name: "Alice"})

      # List pending tasks
      tasks = Rodar.Ash.pending_tasks(instance)

      # Complete a task
      {:ok, instance} = Rodar.Ash.complete_task(task, %{approved: true})

      # Check status
      Rodar.Ash.status(instance) # => :suspended
  """

  @doc "Deploy a BPMN definition. Parses, validates, caches lanes, registers."
  def deploy(_process_key, _bpmn_xml, _opts \\ []) do
    raise "not implemented"
  end

  @doc "Start a new process instance from a definition."
  def start(_definition, _input_data \\ %{}, _opts \\ []) do
    raise "not implemented"
  end

  @doc "Resume a user task with output data."
  def complete_task(_task_instance, _output_data \\ %{}, _opts \\ []) do
    raise "not implemented"
  end

  @doc "List pending tasks, optionally filtered by lane_name."
  def pending_tasks(_instance, _opts \\ []) do
    raise "not implemented"
  end

  @doc "Get current process status (from live process or DB)."
  def status(_instance) do
    raise "not implemented"
  end

  @doc "Get execution history (visited nodes)."
  def history(_instance) do
    raise "not implemented"
  end

  @doc "Get current process data."
  def data(_instance) do
    raise "not implemented"
  end

  @doc "Terminate a running/suspended instance."
  def terminate(_instance) do
    raise "not implemented"
  end
end
