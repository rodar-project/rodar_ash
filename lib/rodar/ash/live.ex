if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule Rodar.Ash.Live do
    @moduledoc """
    LiveView helpers for real-time BPMN workflow monitoring.

    Provides convenience functions for subscribing to `Rodar.Ash.PubSub`
    topics and handling workflow events in LiveView modules.

    ## Usage

        defmodule MyAppWeb.WorkflowLive do
          use MyAppWeb, :live_view
          import Rodar.Ash.Live

          def mount(%{"id" => id}, _session, socket) do
            instance = Ash.get!(Rodar.Ash.ProcessInstance, id, domain: Rodar.Ash.Domain)
            {:ok, tasks} = Rodar.Ash.pending_tasks(instance)

            socket =
              socket
              |> assign(instance: instance, tasks: tasks)
              |> subscribe_instance(instance.id)

            {:ok, socket}
          end

          def handle_info({:task_created, _meta} = event, socket) do
            # Refresh tasks
            {:ok, tasks} = Rodar.Ash.pending_tasks(socket.assigns.instance)
            {:noreply, assign(socket, :tasks, tasks)}
          end

          def handle_info({:instance_completed, _meta}, socket) do
            {:noreply, assign(socket, :instance, %{socket.assigns.instance | status: :completed})}
          end
        end
    """

    alias Rodar.Ash.PubSub

    @doc """
    Subscribe the LiveView process to events for a specific instance.

    Call in `mount/3` or `handle_params/3`. Only subscribes when the socket
    is connected (skips during static render).

    Returns the socket unchanged.
    """
    @spec subscribe_instance(Phoenix.LiveView.Socket.t(), String.t()) ::
            Phoenix.LiveView.Socket.t()
    def subscribe_instance(socket, instance_id) do
      if Phoenix.LiveView.connected?(socket) do
        PubSub.subscribe(instance_id)
      end

      socket
    end

    @doc """
    Subscribe the LiveView process to events for a process type.

    Receives all events for any instance of the given `process_key`.

    Returns the socket unchanged.
    """
    @spec subscribe_process(Phoenix.LiveView.Socket.t(), String.t()) ::
            Phoenix.LiveView.Socket.t()
    def subscribe_process(socket, process_key) do
      if Phoenix.LiveView.connected?(socket) do
        PubSub.subscribe_process(process_key)
      end

      socket
    end
  end
end
