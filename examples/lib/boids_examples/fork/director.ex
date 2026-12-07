defmodule BoidsExamples.Fork.Director do
  @moduledoc """
  The process of the game of a fork: at each tick, it calls the step
  funs of the script with the tick and the state of the game, then gives
  the new state to the boids (in `Seen`) and to the page (the view). The
  tick has the keys and the pointer of the page, and the values and the
  events of the gestures and the motion (`BoidsExamples.Fork.Sense`):
  each event comes in one tick only.

  The budget of a step of the game: 2,000,000 reductions and 500 ms, and
  32 MB of memory. A step that goes over, or that gives an error, stops
  the game: the boids continue, and the page shows the error with its
  line. The message `:stop` stops the game with no error: a notebook
  (`BoidsExamples.Notebook`) gives its world a new game.
  """

  alias BoidsExamples.Fork.{Allow, Eval, Sense, Warden}

  @doc "Start the game of a fork. The process stops with the world."
  def start(session, steps, game), do: spawn(fn -> init(session, steps, game) end)

  defp init(%{world: space, table: table, warden: warden, budgets: %{game: budget}} = session, steps, game) do
    Process.put(Allow.key(), session)
    Eval.limit(budget.memory)
    send(warden, {:watch, self(), :game, budget})
    Process.monitor(space.owner)
    now = System.monotonic_time(:millisecond)
    Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
    state = %{space: space, table: table, budget: budget, steps: steps, game: game, start: now, last: now, seen: 0}
    loop(state)
  end

  defp loop(%{space: %{owner: owner}} = state) do
    receive do
      :tick ->
        Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
        state |> step() |> loop()

      {:DOWN, _ref, :process, ^owner, _reason} ->
        :ok

      :stop ->
        :ok

      _other ->
        loop(state)
    end
  end

  defp step(%{table: table, budget: budget} = state) do
    now = System.monotonic_time(:millisecond)
    [{:input, keys, pointer}] = :ets.lookup(table, :input)
    {sense, events, seen} = Sense.read(table, state.seen)

    tick = %{
      world: state.space,
      dt: min((now - state.last) / 1000, 0.25),
      time: (now - state.start) / 1000,
      keys: keys,
      pointer: pointer,
      sense: sense,
      events: events
    }

    {:reductions, before} = Process.info(self(), :reductions)
    :ets.insert(table, {{:step, self()}, System.monotonic_time(:microsecond), before})

    game =
      try do
        Enum.reduce(state.steps, state.game, fn step, game -> step.(tick, game) end)
      catch
        class, reason -> stop(table, Eval.error(class, reason, __STACKTRACE__))
      end

    :ets.delete(table, {:step, self()})
    {:reductions, later} = Process.info(self(), :reductions)
    time = System.monotonic_time(:millisecond) - now

    cond do
      later - before > budget.reductions ->
        stop(table, %{line: nil, text: "its step used more than #{budget.reductions} reductions."})

      time > budget.time ->
        stop(table, %{line: nil, text: "its step took more than #{budget.time} ms."})

      true ->
        :ets.insert(table, {:game, game})
        Warden.view(table, game)
        %{state | game: game, last: now, seen: seen}
    end
  end

  # The game stops: the page shows the error.
  defp stop(table, error) do
    :ets.delete(table, {:step, self()})
    :ets.insert(table, {:error, "The game stopped: " <> BoidsExamples.Fork.text([error])})
    exit(:normal)
  end
end
