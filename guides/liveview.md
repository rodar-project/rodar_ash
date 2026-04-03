# LiveView Integration

`rodar_ash` provides optional LiveView components and helpers for building
real-time workflow UIs. Requires `phoenix_live_view` in your dependencies.

## Setup

Ensure PubSub is configured:

```elixir
# config/config.exs
config :rodar_ash, :pubsub, name: MyApp.PubSub
```

## Components

Import the components in your LiveView:

```elixir
import Rodar.Ash.Components
```

### Task List

Renders a grouped list of tasks:

```heex
<.task_list tasks={@tasks} />
```

Group by lane instead of status:

```heex
<.task_list tasks={@tasks} group_by={:lane} />
```

### Process Status

A status badge for a process instance:

```heex
<.process_status instance={@instance} />
```

### Process Detail

Full instance view with status, data, and history:

```heex
<.process_detail instance={@instance} history={@history} />
```

Hide the data section:

```heex
<.process_detail instance={@instance} show_data={false} />
```

## Real-Time Updates

Use the `Rodar.Ash.Live` helpers to subscribe to PubSub events:

```elixir
defmodule MyAppWeb.WorkflowLive do
  use MyAppWeb, :live_view
  import Rodar.Ash.Components
  import Rodar.Ash.Live

  def mount(%{"id" => id}, _session, socket) do
    instance = Ash.get!(Rodar.Ash.ProcessInstance, id,
      domain: Rodar.Ash.Domain, load: [:definition]
    )
    {:ok, tasks} = Rodar.Ash.pending_tasks(instance)

    socket =
      socket
      |> assign(instance: instance, tasks: tasks)
      |> subscribe_instance(instance.id)

    {:ok, socket}
  end

  def render(assigns) do
    ~H\"\"\"
    <.process_detail instance={@instance} />
    <.task_list tasks={@tasks} />
    \"\"\"
  end

  # Handle PubSub events
  def handle_info({:task_created, _meta}, socket) do
    {:ok, tasks} = Rodar.Ash.pending_tasks(socket.assigns.instance)
    {:noreply, assign(socket, :tasks, tasks)}
  end

  def handle_info({:task_completed, _meta}, socket) do
    {:ok, tasks} = Rodar.Ash.pending_tasks(socket.assigns.instance)
    {:noreply, assign(socket, :tasks, tasks)}
  end

  def handle_info({:instance_completed, _meta}, socket) do
    instance = Ash.get!(Rodar.Ash.ProcessInstance, socket.assigns.instance.id,
      domain: Rodar.Ash.Domain
    )
    {:noreply, assign(socket, instance: instance, tasks: [])}
  end

  def handle_info(_event, socket), do: {:noreply, socket}
end
```

## Styling

All components render semantic HTML with `data-rodar-*` attributes.
Style with CSS attribute selectors:

```css
/* Status badges */
[data-rodar-status="completed"] { color: #16a34a; }
[data-rodar-status="suspended"] { color: #d97706; }
[data-rodar-status="error"]     { color: #dc2626; }
[data-rodar-status="running"]   { color: #2563eb; }

/* Task groups */
[data-rodar-task-group="pending"]   { border-left: 3px solid #d97706; }
[data-rodar-task-group="completed"] { border-left: 3px solid #16a34a; }

/* Individual tasks */
[data-rodar-task-status="pending"]   { font-weight: 600; }
[data-rodar-task-status="completed"] { opacity: 0.7; }
```

## Available Events

When subscribed via `subscribe_instance/2`:

| Event | Payload |
|-------|---------|
| `{:instance_started, meta}` | `instance_id`, `process_key`, `status` |
| `{:instance_completed, meta}` | `instance_id`, `status` |
| `{:instance_error, meta}` | `instance_id`, `error` |
| `{:instance_terminated, meta}` | `instance_id` |
| `{:task_created, meta}` | `instance_id`, `task_id`, `node_id`, `node_name`, `lane_name` |
| `{:task_completed, meta}` | `instance_id`, `task_id`, `node_id`, `output_data` |
