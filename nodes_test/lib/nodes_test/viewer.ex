defmodule NodesTest.Viewer do
  @moduledoc """
  The moments of a page, as the socket of the site makes them: at each
  tick, `boids:snapshot/1` of all the world, then JSON. One viewer on
  each node. `stats/0` gives the moments of the last second, the time
  to make one, its size, and the moves of the boids to another node (a
  move starts a new process for the boid).
  """
  use GenServer

  def start_link(_options), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  def start(world, tick), do: GenServer.call(__MODULE__, {:start, world, tick})
  def stop, do: GenServer.call(__MODULE__, :stop)
  def stats, do: GenServer.call(__MODULE__, :stats, 10_000)

  @impl true
  def init(nil), do: {:ok, new(nil, 100)}

  defp new(world, tick) do
    %{
      world: world,
      tick: tick,
      token: make_ref(),
      done: [],
      bytes: 0,
      seen: %{},
      since: System.monotonic_time(:millisecond)
    }
  end

  @impl true
  def handle_call({:start, world, tick}, _from, _state) do
    state = new(world, tick)
    send(self(), {:tick, state.token})
    {:reply, :ok, state}
  end

  def handle_call(:stop, _from, _state), do: {:reply, :ok, new(nil, 100)}

  def handle_call(:stats, _from, %{done: done} = state) do
    now = System.monotonic_time(:millisecond)
    last = for {at, us} <- done, now - at <= 1000, do: us
    times = if last == [], do: nil, else: NodesTest.Probe.stats(last)

    stats = %{
      in_last_second: length(last),
      make_us: times,
      bytes: state.bytes,
      moves: NodesTest.Probe.moves(state.seen),
      seconds: div(now - state.since, 1000)
    }

    {:reply, stats, state}
  end

  @impl true
  def handle_info({:tick, token}, %{token: token, world: world, tick: tick} = state) when world != nil do
    Process.send_after(self(), {:tick, token}, tick)

    # The world can stop or start again at this moment: then no moment.
    case :timer.tc(fn -> moment(world) end) do
      {us, {:ok, json, rows}} ->
        now = System.monotonic_time(:millisecond)
        done = [{now, us} | Enum.take_while(state.done, fn {at, _} -> now - at <= 2000 end)]
        seen = NodesTest.Probe.pids(rows, state.seen)
        {:noreply, %{state | done: done, bytes: byte_size(json), seen: seen}}

      {_us, :error} ->
        {:noreply, state}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp moment(world) do
    rows = :boids.snapshot(world)

    boids =
      for %{id: id, pos: {x, y}, vel: {vx, vy}} <- rows do
        [
          :erlang.phash2(id, 1_000_000),
          Float.round(x * 1.0, 1),
          Float.round(y * 1.0, 1),
          Float.round(:math.atan2(vy, vx), 2)
        ]
      end

    {:ok, IO.iodata_to_binary(:json.encode(%{m: boids})), rows}
  catch
    _, _ -> :error
  end
end
