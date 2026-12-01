defmodule BoidsExamples.Fork.Director do
  @moduledoc """
  The process of the game of a fork: at each tick, it calls the step
  funs of the script with the tick and the state of the game, then gives
  the new state to the boids (in `Seen`) and to the page (the view).

  The budget of a step of the game: 2,000,000 reductions and 500 ms, and
  32 MB of memory. A step that goes over, or that gives an error, stops
  the game: the boids continue, and the page shows the error with its
  line.
  """

  alias BoidsExamples.Fork.{Allow, Eval, Warden}

  @doc "Start the game of a fork. The process stops with the world."
  def start(session, steps, game), do: spawn(fn -> init(session, steps, game) end)

  defp init(%{world: space, table: table, warden: warden, budgets: %{game: budget}} = session, steps, game) do
    Process.put(Allow.key(), session)
    Eval.limit(budget.memory)
    send(warden, {:watch, self(), :game, budget})
    Process.monitor(space.owner)
    now = System.monotonic_time(:millisecond)
    Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
    loop(%{space: space, table: table, budget: budget, steps: steps, game: game, start: now, last: now})
  end

  defp loop(%{space: %{owner: owner}} = state) do
    receive do
      :tick ->
        Process.send_after(self(), :tick, BoidsExamples.Scene.tick())
        state |> step() |> loop()

      {:DOWN, _ref, :process, ^owner, _reason} ->
        :ok

      _other ->
        loop(state)
    end
  end

  defp step(%{table: table, budget: budget} = state) do
    now = System.monotonic_time(:millisecond)
    [{:input, keys, pointer}] = :ets.lookup(table, :input)

    tick = %{
      world: state.space,
      dt: min((now - state.last) / 1000, 0.25),
      time: (now - state.start) / 1000,
      keys: keys,
      pointer: pointer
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
        stop(table, %{line: nil, text: "The step of the game used more than #{budget.reductions} reductions."})

      time > budget.time ->
        stop(table, %{line: nil, text: "The step of the game took more than #{budget.time} ms."})

      true ->
        :ets.insert(table, {:game, game})
        Warden.view(table, game)
        %{state | game: game, last: now}
    end
  end

  # The game stops: the page shows the error.
  defp stop(table, error) do
    :ets.delete(table, {:step, self()})
    :ets.insert(table, {:error, "The game stopped. " <> BoidsExamples.Fork.text([error])})
    exit(:normal)
  end
end
