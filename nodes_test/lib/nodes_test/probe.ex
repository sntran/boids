defmodule NodesTest.Probe do
  @moduledoc """
  The commands of the test, one for each path of `NodesTest.Http`. Each
  command gives a map, which the server sends as JSON. A time is in
  microseconds (`us`) or milliseconds (`ms`).

  - `/info`: this node, the connected nodes, and the memory of the VM.
  - `/ping?to=NODE`: `net_adm:ping/1`.
  - `/rpc?to=NODE&n=100`: `n` calls of `erpc:call/4` to the other node.
  - `/msg?to=NODE&n=100`: `n` messages to the process `NodesTest.Echo`
    of the other node, each with its answer.
  - `/world/start?n=80&tick=100&w=640&h=320&tile=8`: the world `sky` on
    each connected node, with `n` boids. The boids move with the clock.
    With `on=this`, the world is on this node only.
  - `/world/stats`: for each node, its boids, the use of its
    processor, its moments, and the boids that went to another node.
  - `/world/stop`: stop the world `sky` on each node.
  - `/bench?n=80&steps=20`: the time of one step (`boids:step/2`) of a
    world `bench` on all the nodes, and of a world `solo` on this node
    only, with the same boids.
  - `/frame`: one moment of the world `sky` for a page: `[x, y, node]`
    for each boid, with the index of its node.
  """

  @world :sky

  def handle(path, params) do
    case String.split(path, "/", trim: true) do
      [] -> info()
      ["info"] -> info()
      ["ping"] -> ping(to(params))
      ["rpc"] -> rpc(to(params), int(params, "n", 100))
      ["msg"] -> msg(to(params), int(params, "n", 100))
      ["world", "start"] -> world_start(world_options(params), int(params, "n", 80), params["on"] == "this")
      ["world", "stats"] -> world_stats()
      ["world", "stop"] -> world_stop()
      ["bench"] -> bench(world_options(params), int(params, "n", 80), int(params, "steps", 20))
      ["frame"] -> frame()
      _ -> %{error: "no such path: #{path}"}
    end
  end

  # --- The nodes -------------------------------------------------------

  def info do
    %{
      node: node(),
      nodes: Node.list(),
      world_nodes: world_nodes(@world),
      memory_mb: memory_mb(),
      schedulers: :erlang.system_info(:schedulers_online),
      otp: List.to_string(:erlang.system_info(:otp_release))
    }
  end

  def ping(to) do
    {us, result} = :timer.tc(fn -> :net_adm.ping(to) end)
    %{from: node(), to: to, result: result, us: us, nodes: Node.list()}
  end

  def rpc(to, n) do
    answer = :erpc.call(to, :erlang, :node, [])
    times = for _ <- 1..n, do: elem(:timer.tc(fn -> :erpc.call(to, :erlang, :node, []) end), 0)
    %{from: node(), to: to, answer: answer, round_trip_us: stats(times)}
  end

  def msg(to, n) do
    echo = {NodesTest.Echo, to}

    times =
      for i <- 1..n do
        ref = make_ref()
        t0 = now()
        send(echo, {self(), ref, i})

        receive do
          {^ref, ^to, ^i} -> now() - t0
        after
          5000 -> throw({:no_answer, to})
        end
      end

    %{from: node(), to: to, round_trip_us: stats(times)}
  end

  # --- The world -------------------------------------------------------

  defp world_options(params) do
    w = int(params, "w", 640)
    h = int(params, "h", 320)

    tick =
      case Map.get(params, "tick", "100") do
        "manual" -> :manual
        text -> String.to_integer(text)
      end

    %{
      bounds: {{0, 0}, {w, h}},
      wrap: true,
      tile: int(params, "tile", 8),
      defaults: %{tick: tick, max_speed: 30.0, min_speed: 15.0}
    }
  end

  # The world on each connected node, then the boids from this node. A
  # boid starts on the node of its tile.
  def world_start(options, n, this_only) do
    nodes = if this_only, do: [node()], else: [node() | Node.list()]
    started = :erpc.multicall(nodes, __MODULE__, :start_local, [@world, options], 10_000)
    together = wait_nodes(@world, length(nodes), 50)
    {us, {:ok, _ids}} = :timer.tc(fn -> :boids.populate(@world, n, %{}) end)
    :ok = NodesTest.Viewer.start(@world, tick_of(options))

    for other <- nodes -- [node()],
        do: :erpc.call(other, NodesTest.Viewer, :start, [@world, tick_of(options)])

    %{started: started, world_nodes: together, populate_us: us, count: :boids.count(@world)}
  end

  def start_local(name, options) do
    _ = :boids.stop_world(name)
    {:ok, _} = :boids.start_world(Map.put(options, :name, name))
    :ok
  end

  def stop_local(name) do
    NodesTest.Viewer.stop()
    :boids.stop_world(name)
  end

  def world_stop do
    %{stopped: :erpc.multicall([node() | Node.list()], __MODULE__, :stop_local, [@world], 10_000)}
  end

  # The numbers of each node, measured on all the nodes at one time.
  def world_stats do
    nodes = [node() | Node.list()]

    results = :erpc.multicall(nodes, __MODULE__, :local_stats, [@world], 10_000)

    for {node, result} <- Enum.zip(nodes, results), into: %{} do
      case result do
        {:ok, stats} -> {node, stats}
        error -> {node, %{error: inspect(error)}}
      end
    end
  end

  def local_stats(name) do
    [{:total, busy, _} | _] = :scheduler.utilization(1)

    %{
      boids: safe(fn -> :boids.count(name, :local) end),
      boids_all: safe(fn -> :boids.count(name) end),
      busy: Float.round(busy, 3),
      memory_mb: memory_mb(),
      moments: NodesTest.Viewer.stats()
    }
  end

  # One step of all the boids of a world with tick => manual, from this
  # node: first on all the nodes (bench), then on this node only (solo).
  def bench(options, n, steps) do
    options = put_in(options, [:defaults, :tick], :manual)
    nodes = [node() | Node.list()]
    _ = :erpc.multicall(nodes, __MODULE__, :start_local, [:bench, options], 10_000)
    together = wait_nodes(:bench, length(nodes), 50)
    {:ok, _} = :boids.populate(:bench, n, %{seed: 1})
    # The first steps move the boids to the node of their tiles.
    for _ <- 1..5, do: :ok = :boids.step(:bench, 0.1)
    {many, moves} = timed_steps(:bench, steps)
    per_node = :erpc.multicall(nodes, :boids, :count, [:bench, :local], 10_000)
    _ = :erpc.multicall(nodes, :boids, :stop_world, [:bench], 10_000)

    :ok = start_local(:solo, options)
    {:ok, _} = :boids.populate(:solo, n, %{seed: 1})
    for _ <- 1..5, do: :ok = :boids.step(:solo, 0.1)
    {one, _} = timed_steps(:solo, steps)
    :ok = :boids.stop_world(:solo)

    %{
      boids: n,
      world_nodes: together,
      boids_per_node: Map.new(Enum.zip(nodes, for({:ok, c} <- per_node, do: c))),
      moves: moves,
      step_us_two_nodes: stats(many),
      step_us_one_node: stats(one)
    }
  end

  # The time of each step, and the moves of the boids to another node in
  # these steps (outside of the time). A move starts a new process: the
  # count is the new processes of the boids.
  defp timed_steps(world, steps) do
    {times, seen} =
      Enum.map_reduce(1..steps, pids(:boids.snapshot(world), %{}), fn _, seen ->
        {us, :ok} = :timer.tc(fn -> :boids.step(world, 0.1) end)
        {us, pids(:boids.snapshot(world), seen)}
      end)

    {times, moves(seen)}
  end

  @doc "Add the process of each row to `seen`, a map of each id to its processes."
  def pids(rows, seen) do
    Enum.reduce(rows, seen, fn
      %{id: id, pid: pid}, acc when is_pid(pid) ->
        Map.update(acc, id, MapSet.new([pid]), &MapSet.put(&1, pid))

      _row, acc ->
        acc
    end)
  end

  @doc "The moves in `seen`: for each boid, its processes after the first."
  def moves(seen), do: Enum.sum(for {_id, pids} <- seen, do: MapSet.size(pids) - 1)

  # A moment for a page: the place of each boid, and the index of its node
  # in the sorted list of the nodes (the color of the boid).
  def frame do
    nodes = Enum.sort([node() | Node.list()])
    index = Map.new(Enum.with_index(nodes))
    {us, rows} = :timer.tc(fn -> :boids.snapshot(@world) end)

    boids =
      for %{pos: {x, y}} = row <- rows do
        [Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), Map.get(index, node_of(row), -1)]
      end

    %{nodes: nodes, snapshot_us: us, b: boids}
  end

  # --- Help ------------------------------------------------------------

  # nil when the world is not on this node.
  defp safe(fun) do
    fun.()
  catch
    _, _ -> nil
  end

  defp node_of(%{pid: pid}) when is_pid(pid), do: node(pid)
  defp node_of(_row), do: nil

  defp tick_of(%{defaults: %{tick: tick}}) when is_integer(tick), do: tick
  defp tick_of(_options), do: 100

  defp world_nodes(name) do
    :boids.nodes(name)
  catch
    _, _ -> []
  end

  defp wait_nodes(name, count, tries) do
    nodes = world_nodes(name)

    if length(nodes) >= count or tries == 0 do
      nodes
    else
      Process.sleep(100)
      wait_nodes(name, count, tries - 1)
    end
  end

  defp memory_mb do
    if Code.ensure_loaded?(:wasm_host) and function_exported?(:wasm_host, :memory, 0),
      do: Float.round(apply(:wasm_host, :memory, []) / 1_048_576, 1),
      else: Float.round(:erlang.memory(:total) / 1_048_576, 1)
  catch
    _, _ -> nil
  end

  defp now, do: System.monotonic_time(:microsecond)

  defp to(%{"to" => to}), do: String.to_atom(to)

  defp int(params, key, default) do
    case Map.get(params, key) do
      nil -> default
      text -> String.to_integer(text)
    end
  end

  # The smallest, the median, the 90th percentile and the largest.
  def stats(times) do
    sorted = Enum.sort(times)
    n = length(sorted)

    %{
      n: n,
      min: hd(sorted),
      median: Enum.at(sorted, div(n, 2)),
      p90: Enum.at(sorted, min(n - 1, div(n * 9, 10))),
      max: List.last(sorted),
      mean: div(Enum.sum(sorted), n)
    }
  end
end
