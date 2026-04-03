if Code.ensure_loaded?(Phoenix.Component) do
  defmodule Rodar.Ash.Components do
    @moduledoc """
    LiveView functional components for displaying BPMN workflow state.

    These components provide unstyled, data-attribute-rich HTML that can be
    themed with your application's CSS. Each element includes `data-rodar-*`
    attributes for styling hooks.

    ## Usage

    Import in your LiveView or component module:

        import Rodar.Ash.Components

    Then use in HEEx templates:

        <.task_list tasks={@tasks} />
        <.process_status instance={@instance} />
        <.process_detail instance={@instance} history={@history} />

    ## Styling

    All components render semantic HTML with `data-rodar-*` attributes.
    Style them with CSS attribute selectors:

        [data-rodar-status="completed"] { color: green; }
        [data-rodar-status="suspended"] { color: orange; }
        [data-rodar-task-status="pending"] { font-weight: bold; }

    Requires `phoenix_live_view` to be installed.
    """

    use Phoenix.Component

    @doc """
    Renders a grouped list of tasks for a process instance.

    ## Attributes

    * `tasks` (required) — List of `TaskInstance` records.
    * `group_by` — `:status` (default) or `:lane`. Groups tasks into sections.

    ## Example

        <.task_list tasks={@tasks} />
        <.task_list tasks={@tasks} group_by={:lane} />
    """
    attr(:tasks, :list, required: true)
    attr(:group_by, :atom, default: :status)

    def task_list(assigns) do
      grouped =
        case assigns.group_by do
          :lane ->
            Enum.group_by(assigns.tasks, fn t -> t.lane_name || "Unassigned" end)

          _ ->
            Enum.group_by(assigns.tasks, fn t -> t.status end)
        end

      assigns = assign(assigns, :grouped, grouped)

      ~H"""
      <div data-rodar-component="task-list">
        <div :for={{group, tasks} <- @grouped} data-rodar-task-group={to_string(group)}>
          <h3><%= format_group(group) %></h3>
          <ul>
            <li :for={task <- tasks} data-rodar-task-id={task.id} data-rodar-task-status={task.status}>
              <span data-rodar-task-name><%= task.node_name || task.node_id %></span>
              <span :if={task.lane_name} data-rodar-task-lane><%= task.lane_name %></span>
              <span data-rodar-task-type><%= task.task_type %></span>
              <time :if={task.completed_at} data-rodar-task-completed-at datetime={DateTime.to_iso8601(task.completed_at)}>
                <%= Calendar.strftime(task.completed_at, "%Y-%m-%d %H:%M") %>
              </time>
            </li>
          </ul>
        </div>
      </div>
      """
    end

    @doc """
    Renders a status badge for a process instance.

    ## Attributes

    * `instance` (required) — A `ProcessInstance` record, or any map with a `:status` field.

    ## Example

        <.process_status instance={@instance} />
    """
    attr(:instance, :map, required: true)

    def process_status(assigns) do
      ~H"""
      <span data-rodar-component="process-status" data-rodar-status={@instance.status}>
        <%= format_status(@instance.status) %>
      </span>
      """
    end

    @doc """
    Renders process instance details: status, data, and execution history.

    ## Attributes

    * `instance` (required) — A `ProcessInstance` record.
    * `history` — List of visited node entries (from `Rodar.Ash.history/1`).
      Defaults to the instance's `visited_nodes` field.
    * `show_data` — Whether to display current process data. Default `true`.

    ## Example

        <.process_detail instance={@instance} />
        <.process_detail instance={@instance} history={@live_history} show_data={false} />
    """
    attr(:instance, :map, required: true)
    attr(:history, :list, default: nil)
    attr(:show_data, :boolean, default: true)

    def process_detail(assigns) do
      history = assigns.history || assigns.instance.visited_nodes || []
      assigns = assign(assigns, :resolved_history, history)

      ~H"""
      <div data-rodar-component="process-detail" data-rodar-status={@instance.status}>
        <dl>
          <dt>Status</dt>
          <dd><.process_status instance={@instance} /></dd>

          <dt :if={@instance.started_at}>Started</dt>
          <dd :if={@instance.started_at}>
            <time datetime={DateTime.to_iso8601(@instance.started_at)}>
              <%= Calendar.strftime(@instance.started_at, "%Y-%m-%d %H:%M") %>
            </time>
          </dd>

          <dt :if={@instance.completed_at}>Completed</dt>
          <dd :if={@instance.completed_at}>
            <time datetime={DateTime.to_iso8601(@instance.completed_at)}>
              <%= Calendar.strftime(@instance.completed_at, "%Y-%m-%d %H:%M") %>
            </time>
          </dd>

          <dt :if={@instance.error_message}>Error</dt>
          <dd :if={@instance.error_message} data-rodar-error><%= @instance.error_message %></dd>
        </dl>

        <section :if={@show_data && @instance.current_data} data-rodar-section="data">
          <h4>Process Data</h4>
          <dl>
            <div :for={{key, value} <- @instance.current_data || %{}}>
              <dt><%= key %></dt>
              <dd><%= inspect(value) %></dd>
            </div>
          </dl>
        </section>

        <section :if={@resolved_history != []} data-rodar-section="history">
          <h4>Visited Nodes</h4>
          <ol>
            <li :for={entry <- @resolved_history} data-rodar-node={node_id(entry)}>
              <%= node_id(entry) %>
            </li>
          </ol>
        </section>
      </div>
      """
    end

    # -- Helpers --

    defp format_status(status) when is_atom(status) do
      status |> Atom.to_string() |> String.replace("_", " ") |> String.capitalize()
    end

    defp format_group(group) when is_atom(group), do: format_status(group)
    defp format_group(group), do: to_string(group)

    defp node_id(%{node_id: id}), do: id
    defp node_id(id) when is_binary(id), do: id
    defp node_id(other), do: inspect(other)
  end
end
