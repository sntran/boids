defmodule BoidsExamples.Line do
  @moduledoc """
  The places of the scenes, and the line of the visitors that wait for a
  place.

  The site shows `BOIDS_SCENES` scenes at one time (default 8). A visitor
  above this limit waits in the line: first in, first out. When a scene
  stops, the first visitor of the line gets its place at once, with the
  message `{BoidsExamples.Line, :free}`. While a visitor waits, it gets
  `{BoidsExamples.Line, {:wait, TEXT}}` each time its number in the line
  changes.

  A page that reads well with no scene (the home page) does not wait in
  the line: it takes a place only when one is free and no visitor waits
  (`take/0`), and it asks again later.

  A place belongs to a process: the visitor while its scene starts, then
  the guard of the scene (`BoidsExamples.Scene.start/2`). The place is
  free when that process gives it back (`leave/0`) or stops. The counter
  of `BoidsExamples.Scene.setup/0` has the number of the places in use.
  """
  use GenServer

  def start_link(_options), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "The scenes at one time (`BOIDS_SCENES`)."
  def limit, do: String.to_integer(System.get_env("BOIDS_SCENES", "8"))

  @doc """
  A place for the process that calls: `:ok`, or `{:wait, TEXT}` when all
  the places are in use. The process is then in the line. A process that
  is in the line keeps its number.
  """
  def enter, do: GenServer.call(__MODULE__, :enter)

  @doc """
  A place for the process that calls, only when a place is free and no
  visitor waits: `:ok`, or `:busy`. The process does not go in the line.
  A page that reads well with no scene (the home page) takes a place in
  this way, so that it never gets a free scene before a visitor that
  waits for a game.
  """
  def take, do: GenServer.call(__MODULE__, :take)

  @doc """
  Give the place of the process `from` to the process `to`: from a visitor
  to the guard of its new scene, or from the guard of a scene to its
  visitor, for a new scene of the same visitor.
  """
  def hand(from, to), do: GenServer.call(__MODULE__, {:hand, from, to})

  @doc "Give back the place of the process that calls, if it has one."
  def leave, do: GenServer.call(__MODULE__, :leave)

  @doc "The text for a visitor that does not wait in the line, when it gets no place (`take/0`)."
  def busy, do: "All #{limit()} scenes are in use."

  @doc "The text for a visitor with this number in the line."
  def text(number) do
    "All #{limit()} scenes are in use. You are number #{number} in the line. " <>
      "Your scene starts when a scene is free."
  end

  # The state: the processes with a place, and the line. Each process has
  # the reference of its monitor.
  @impl true
  def init(nil), do: {:ok, %{places: %{}, line: []}}

  @impl true
  def handle_call(:enter, {pid, _tag}, %{places: places, line: line} = state) do
    cond do
      Map.has_key?(places, pid) ->
        {:reply, :ok, state}

      number = Enum.find_index(line, &(elem(&1, 0) == pid)) ->
        {:reply, {:wait, text(number + 1)}, state}

      line == [] and map_size(places) < limit() ->
        {:reply, :ok, count(%{state | places: Map.put(places, pid, Process.monitor(pid))})}

      true ->
        line = line ++ [{pid, Process.monitor(pid)}]
        {:reply, {:wait, text(length(line))}, %{state | line: line}}
    end
  end

  def handle_call(:take, {pid, _tag}, %{places: places, line: line} = state) do
    cond do
      Map.has_key?(places, pid) ->
        {:reply, :ok, state}

      line == [] and map_size(places) < limit() ->
        {:reply, :ok, count(%{state | places: Map.put(places, pid, Process.monitor(pid))})}

      true ->
        {:reply, :busy, state}
    end
  end

  def handle_call({:hand, from, to}, _from, %{places: places} = state) do
    case Map.pop(places, from) do
      {ref, places} when is_reference(ref) and not is_map_key(places, to) ->
        Process.demonitor(ref, [:flush])
        {:reply, :ok, %{state | places: Map.put(places, to, Process.monitor(to))}}

      _ ->
        {:reply, :ok, state}
    end
  end

  def handle_call(:leave, {pid, _tag}, %{places: places} = state) do
    case Map.pop(places, pid) do
      {nil, _places} ->
        {:reply, :ok, state}

      {ref, places} ->
        Process.demonitor(ref, [:flush])
        {:reply, :ok, serve(%{state | places: places})}
    end
  end

  # A process with a place, or in the line, stopped.
  @impl true
  def handle_info({:DOWN, ref, :process, pid, _reason}, %{places: places, line: line} = state) do
    cond do
      Map.get(places, pid) == ref -> {:noreply, serve(%{state | places: Map.delete(places, pid)})}
      List.keymember?(line, pid, 0) -> {:noreply, serve(%{state | line: List.keydelete(line, pid, 0)})}
      true -> {:noreply, state}
    end
  end

  # The free places go to the first visitors of the line. The others get
  # their new numbers.
  defp serve(%{places: places, line: [{pid, ref} | rest]} = state) do
    if map_size(places) < limit() do
      send(pid, {__MODULE__, :free})
      serve(%{state | places: Map.put(places, pid, ref), line: rest})
    else
      for {{pid, _ref}, number} <- Enum.with_index(state.line, 1), do: send(pid, {__MODULE__, {:wait, text(number)}})
      count(state)
    end
  end

  defp serve(state), do: count(state)

  defp count(%{places: places} = state) do
    :counters.put(:persistent_term.get(BoidsExamples.Scene), 1, map_size(places))
    state
  end
end
