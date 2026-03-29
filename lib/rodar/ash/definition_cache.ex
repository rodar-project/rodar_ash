defmodule Rodar.Ash.DefinitionCache do
  @moduledoc """
  Caches parsed BPMN definitions and bridges to `Rodar.Registry`.

  When a definition is deployed via `Rodar.Ash.deploy/3`, the parsed BPMN
  process tuple, lane set, and node names are stored in an ETS table keyed
  by `{process_key, version}`. Simultaneously, the process tuple is registered
  with `Rodar.Registry` so the Rodar engine can look it up at activation time.

  ## Why This Exists

  The Rodar engine's `Rodar.Registry` stores raw process tuples but has no
  knowledge of Ash-specific metadata (lane names for tasks, node display names).
  This cache holds both the engine-facing data and the Ash-facing metadata in
  one place, avoiding redundant BPMN re-parsing.

  ## ETS Key Structure

      {process_key, version} => %{
        lane_set: map() | nil,
        node_names: %{node_id => name},
        process_tuple: {:bpmn_process, attrs, elements}
      }
  """

  use GenServer

  @table __MODULE__

  @doc false
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Register a parsed process definition.

  Stores in the local ETS cache and registers with `Rodar.Registry`.
  """
  @spec register(String.t(), tuple(), pos_integer()) :: {:ok, pos_integer()}
  def register(process_key, process_tuple, version) do
    lane_set = extract_lane_set(process_tuple)
    node_names = extract_node_names(process_tuple)

    :ets.insert(
      @table,
      {{process_key, version},
       %{
         lane_set: lane_set,
         node_names: node_names,
         process_tuple: process_tuple
       }}
    )

    Rodar.Registry.register(process_key, process_tuple, version: version)
  end

  @doc "Look up a cached definition by process_key and version."
  @spec lookup(String.t(), pos_integer()) :: {:ok, map()} | :error
  def lookup(process_key, version) do
    case :ets.lookup(@table, {process_key, version}) do
      [{_, entry}] -> {:ok, entry}
      [] -> :error
    end
  end

  @doc "Get the lane name for a node within a cached definition."
  @spec get_lane_for_node(String.t(), pos_integer(), String.t()) :: {:ok, String.t()} | :error
  def get_lane_for_node(process_key, version, node_id) do
    case lookup(process_key, version) do
      {:ok, %{lane_set: nil}} ->
        :error

      {:ok, %{lane_set: lane_set}} ->
        case Rodar.Lane.find_lane_for_node(lane_set, node_id) do
          {:ok, lane} -> {:ok, lane.name}
          :error -> :error
        end

      :error ->
        :error
    end
  end

  @doc "Get the node name from the cached node_names map."
  @spec get_node_name(String.t(), pos_integer(), String.t()) :: String.t() | nil
  def get_node_name(process_key, version, node_id) do
    case lookup(process_key, version) do
      {:ok, %{node_names: node_names}} -> Map.get(node_names, node_id)
      :error -> nil
    end
  end

  @doc "Extract lane_set from a parsed process tuple."
  @spec extract_lane_set(tuple()) :: map() | nil
  def extract_lane_set({:bpmn_process, attrs, _elements}) do
    Map.get(attrs, :lane_set)
  end

  @doc "Extract a map of node_id => name from a parsed process tuple."
  @spec extract_node_names(tuple()) :: map()
  def extract_node_names({:bpmn_process, _attrs, elements}) do
    Enum.reduce(elements, %{}, fn {id, {_type, attrs}}, acc ->
      case Map.get(attrs, :name) do
        nil -> acc
        "" -> acc
        name -> Map.put(acc, id, name)
      end
    end)
  end

  # Server

  @impl true
  def init(_opts) do
    :ets.new(@table, [:named_table, :set, :public, read_concurrency: true])
    {:ok, %{}}
  end
end
