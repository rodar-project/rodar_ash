defmodule Rodar.Ash.PubSub do
  @moduledoc """
  Optional Phoenix.PubSub integration for broadcasting workflow events.

  Broadcasts lifecycle events on two topic patterns:

  * `"rodar:instance:<instance_id>"` — All events for a specific instance.
  * `"rodar:process:<process_key>"` — All events for a process type.

  ## Configuration

  PubSub is opt-in. Configure the PubSub server name to enable broadcasting:

      config :rodar_ash, :pubsub,
        name: MyApp.PubSub

  If no `:name` is configured, all broadcast calls are no-ops.

  ## Subscribing

      # Subscribe to a specific instance
      Rodar.Ash.PubSub.subscribe(instance_id)

      # Subscribe to all instances of a process type
      Rodar.Ash.PubSub.subscribe_process("onboarding")

  ## Events

  Events are tuples of `{event_name, metadata}`:

  * `{:instance_started, %{instance_id, process_key, status}}`
  * `{:instance_completed, %{instance_id, status}}`
  * `{:instance_error, %{instance_id, error}}`
  * `{:instance_terminated, %{instance_id}}`
  * `{:task_created, %{instance_id, task_id, node_id, node_name, lane_name}}`
  * `{:task_completed, %{instance_id, task_id, node_id, output_data}}`
  """

  @doc "Subscribe the calling process to events for a specific instance."
  @spec subscribe(String.t()) :: :ok | {:error, term()}
  def subscribe(instance_id) do
    case pubsub_name() do
      nil -> :ok
      name -> Phoenix.PubSub.subscribe(name, instance_topic(instance_id))
    end
  end

  @doc "Subscribe the calling process to events for a process type."
  @spec subscribe_process(String.t()) :: :ok | {:error, term()}
  def subscribe_process(process_key) do
    case pubsub_name() do
      nil -> :ok
      name -> Phoenix.PubSub.subscribe(name, process_topic(process_key))
    end
  end

  @doc """
  Broadcast an event for a process instance.

  Sends the event to both the instance-specific and process-type topics.
  No-op if PubSub is not configured.
  """
  @spec broadcast(String.t(), String.t(), {atom(), map()}) :: :ok
  def broadcast(instance_id, process_key, event) do
    case pubsub_name() do
      nil ->
        :ok

      name ->
        Phoenix.PubSub.broadcast(name, instance_topic(instance_id), event)
        Phoenix.PubSub.broadcast(name, process_topic(process_key), event)
        :ok
    end
  end

  @doc "Broadcast an event to the instance topic only."
  @spec broadcast_instance(String.t(), {atom(), map()}) :: :ok
  def broadcast_instance(instance_id, event) do
    case pubsub_name() do
      nil -> :ok
      name -> Phoenix.PubSub.broadcast(name, instance_topic(instance_id), event)
    end
  end

  @doc "Returns the topic string for a specific instance."
  @spec instance_topic(String.t()) :: String.t()
  def instance_topic(instance_id), do: "rodar:instance:#{instance_id}"

  @doc "Returns the topic string for a process type."
  @spec process_topic(String.t()) :: String.t()
  def process_topic(process_key), do: "rodar:process:#{process_key}"

  @doc "Returns whether PubSub is configured and available."
  @spec enabled?() :: boolean()
  def enabled?, do: pubsub_name() != nil

  defp pubsub_name do
    Application.get_env(:rodar_ash, :pubsub, [])
    |> Keyword.get(:name)
  end
end
