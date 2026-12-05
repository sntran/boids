defmodule BoidsExamples.Fork.Warden do
  @moduledoc """
  The warden of a fork: it owns the table of the fork, and keeps the
  budgets of its processes.

  The table has the state of the game (`game`), the keys and the pointer
  of the page (`input`), the values and the events of the gestures and
  the motion (`sense`, `events`), the key of the grids that the page has
  (`grids`), the view for the page (`view`), the boids that
  stopped (`stops`), the error of the game (`error`), and a mark for each
  step that runs (`{step, Pid}`, with its start and its reductions).

  Each 20 ms, the warden reads the marks: a step that took more time or
  more reductions than its budget does not end by itself (a loop in a
  rule, for example), so the warden stops its process. A boid that stops
  with an error, or over a budget, goes into `stops`, for the page. The
  warden stops with the world, and the table with it.
  """

  alias BoidsExamples.Fork

  @check 20
  @stops 5

  @doc "Start the warden of a world: `{Pid, Table}`."
  def start(%{owner: _} = space) do
    caller = self()
    ref = make_ref()
    pid = spawn(fn -> init(caller, ref, space) end)

    receive do
      {^ref, table} -> {pid, table}
    end
  end

  defp init(caller, ref, %{owner: owner}) do
    table = :ets.new(:boids_fork, [:set, :public, read_concurrency: true, write_concurrency: true])

    :ets.insert(table, [
      {:stops, []},
      {:error, nil},
      {:view, view(%{})},
      {:game, %{}},
      {:input, [], :undefined},
      {:sense, %{}},
      {:events, 0, []}
    ])

    Process.monitor(owner)
    send(caller, {ref, table})
    Process.send_after(self(), :check, @check)
    loop(%{table: table, owner: owner, watched: %{}, stopped: %{}})
  end

  defp loop(%{owner: owner} = state) do
    receive do
      :check ->
        Process.send_after(self(), :check, @check)
        state |> check() |> loop()

      {:watch, pid, what, budget} ->
        Process.monitor(pid)
        loop(%{state | watched: Map.put(state.watched, pid, {what, budget})})

      {:DOWN, _ref, :process, ^owner, _reason} ->
        :ok

      {:DOWN, _ref, :process, pid, reason} ->
        {stopped, state} = pop_in(state, [:stopped, pid])
        state |> down(pid, stopped || reason) |> Map.update!(:watched, &Map.delete(&1, pid)) |> loop()

      _other ->
        loop(state)
    end
  end

  # The steps that run: a step over its budget stops its process.
  defp check(%{table: table, watched: watched} = state) do
    now = System.monotonic_time(:microsecond)
    marks = :ets.select(table, [{{{:step, :"$1"}, :"$2", :"$3"}, [], [{{:"$1", :"$2", :"$3"}}]}])

    Enum.reduce(marks, state, fn {pid, start, before}, state ->
      with {_what, budget} <- Map.get(watched, pid),
           {:reductions, reductions} <- Process.info(pid, :reductions),
           over when over != nil <- over(budget, now - start, reductions - before) do
        Process.exit(pid, :kill)
        :ets.delete(table, {:step, pid})
        %{state | stopped: Map.put(state.stopped, pid, {:over, over})}
      else
        _ -> state
      end
    end)
  end

  defp over(%{time: time}, us, _reductions) when us > time * 1000, do: :time
  defp over(%{reductions: most}, _us, reductions) when reductions > most, do: :reductions
  defp over(_budget, _us, _reductions), do: nil

  # A process of the fork stopped. The page gets why, but for a boid
  # that the script removed or that stopped normally.
  defp down(%{table: table, watched: watched} = state, pid, reason) do
    case {Map.get(watched, pid), why(reason, watched[pid])} do
      {nil, _} ->
        state

      {_, nil} ->
        state

      {{:game, _budget}, text} ->
        :ets.insert(table, {:error, "The game stopped: " <> text})
        state

      {{{:boid, id, kind}, _budget}, text} ->
        who = "The boid #{Fork.label(id)}" <> if(kind, do: " (#{Fork.label(kind)})", else: "")
        [{:stops, stops}] = :ets.lookup(table, :stops)
        :ets.insert(table, {:stops, Enum.take([who <> " stopped: " <> text | stops], @stops)})
        state
    end
  end

  defp why(reason, _watched) when reason in [:normal, :shutdown], do: nil
  defp why({:shutdown, {:over, what}}, {_, budget}), do: over_text(what, budget)
  defp why({:over, what}, {_, budget}), do: over_text(what, budget)
  defp why({:shutdown, {:bad, text}}, _watched), do: text <> "."
  defp why({:shutdown, _}, _watched), do: nil
  defp why(:killed, {_, budget}), do: "it used more than #{div(budget.memory, 1024 * 1024)} MB of memory."

  defp why({reason, stack}, _watched) when is_list(stack) do
    Fork.text([BoidsExamples.Fork.Eval.error(:error, reason, stack)])
  rescue
    _ -> inspect(reason, limit: 5)
  end

  defp why(reason, _watched), do: inspect(reason, limit: 5)

  defp over_text(:time, budget), do: "its step took more than #{budget.time} ms."
  defp over_text(:reductions, budget), do: "its step used more than #{budget.reductions} reductions."

  # --- The view of the game for the page -------------------------------

  @doc """
  Write the view of a state of the game: its `readings`, `message`,
  `marks` and `zones`, as data for the page (no HTML).
  """
  def view(table, game) when is_map(game) do
    :ets.insert(table, {:view, view(game)})
  end

  def view(table, _game), do: :ets.insert(table, {:view, view(%{})})

  defp view(game) do
    %{
      readings: readings(Map.get(game, :readings)),
      message: message(Map.get(game, :message)),
      marks: Fork.marks(Map.get(game, :marks, [])),
      zones: Fork.zones(Map.get(game, :zones))
    }
  end

  defp readings(readings) when is_list(readings) do
    for {label, value} <- Enum.take(readings, 8),
        do: [label |> Fork.label() |> String.slice(0, 24), if(is_number(value), do: value, else: Fork.label(value))]
  end

  defp readings(_readings), do: []

  defp message(nil), do: nil
  defp message(text), do: text |> Fork.label() |> String.slice(0, 300)

  @doc "The view and the stops of a fork, for a moment of the page."
  def read(table) do
    [{:view, view}] = :ets.lookup(table, :view)
    [{:stops, stops}] = :ets.lookup(table, :stops)
    [{:error, error}] = :ets.lookup(table, :error)
    Map.merge(view, %{stops: stops, error: error})
  end
end
