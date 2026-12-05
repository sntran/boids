defmodule BoidsExamples.Scene do
  @moduledoc """
  A scene: one world with its boids, which one visitor sees. A
  module of a scene starts the world, and tells how the page draws
  its boids.

  The site has a limit of the scenes at one time (`BOIDS_SCENES`, default
  8), because all the scenes use the processor of one VM. A visitor above
  the limit waits in a line (`BoidsExamples.Line`), and gets a scene when
  a scene stops.

  A scene stops when its visitor stops it (`stop/2`), or when the process
  of its visitor stops. The process of a visitor is its WebSocket
  (`BoidsExamples.Socket`): the page closes it when the visitor leaves the
  page or hides it, and the server closes it after 30 seconds at most
  with no message.

  A shared scene (`c:shared/0`) is one world that all the visitors of
  its page see (`BoidsExamples.World`). It takes one place of the line
  for all its visitors, and it stops when its last visitor goes.
  """

  @typedoc "A scene: its space (the map of `boids:space/1`), and what its module keeps."
  @type t :: %{required(:space) => map(), optional(atom()) => term()}

  @doc "Start the scene. The argument is the definition of a visitor, or nil."
  @callback start(term()) :: {:ok, t()} | {:error, String.t()}

  @doc "The kinds of boids of the scene, in the order of their numbers: how the page draws each one."
  @callback kinds(t()) :: [map()]

  @doc "The kind, the direction and the size of a boid, from its row."
  @callback look(t(), map()) :: {non_neg_integer(), number(), number()}

  @doc "More for a moment: `r` (readings for the page), and other keys."
  @callback more(t(), pos_integer()) :: map()

  @doc """
  A message of the visitor. A shared scene can give `{:close, TEXT}` for
  a bad message: the socket of the visitor then closes (see `input/2`).
  """
  @callback input(t(), term()) :: :ok | {:close, String.t()}

  @doc "The work of each second: for example new boids for boids that are gone."
  @callback direct(t()) :: :ok

  @doc "More for the header of the scene: for example `zones`, a list of `[x0, y0, x1, y1, color]`."
  @callback header(t()) :: map()

  @doc """
  True for a scene that starts only with a definition of the page: the
  page sends `{"scene": DEFINITION}`, and can send it again for a new
  scene. The default is false: the scene starts when the page opens.
  """
  @callback waits() :: boolean()

  @doc """
  False for a scene that does not wait in the line of the visitors
  (`BoidsExamples.Line`). When all the scenes are in use, or a visitor
  waits, it does not start: `start/2` gives `{:error, TEXT}` at once, and
  its page asks again later. Its page reads well with no scene (the home
  page), so it does not take a free scene before a visitor of a game.
  The default is true.
  """
  @callback line() :: boolean()

  @doc """
  True for a scene that the visitors share: one world for all the
  visitors of its page, with one place of the line (`BoidsExamples.World`).
  The scene that a visitor gets has the key `player`, the process of that
  visitor: `look/2`, `more/2` and `input/2` get it. The default is false:
  each visitor has a world of its own.
  """
  @callback shared() :: boolean()

  @doc "A visitor comes to a shared scene (the key `player` is not in the scene)."
  @callback join(t(), pid()) :: :ok

  @doc "A visitor goes from a shared scene."
  @callback leave(t(), pid()) :: :ok

  @optional_callbacks waits: 0, line: 0, more: 2, input: 2, direct: 1, header: 1, shared: 0, join: 2, leave: 2

  @doc "True for a scene that waits for a definition of the page (see `c:waits/0`)."
  def waits?(module) do
    Code.ensure_loaded?(module) and function_exported?(module, :waits, 0) and module.waits()
  end

  @doc "True for a scene that the visitors share (see `c:shared/0`)."
  def shared?(module) do
    Code.ensure_loaded?(module) and function_exported?(module, :shared, 0) and module.shared()
  end

  @doc "The milliseconds between two steps of a boid, and between two moments for the page."
  def tick, do: String.to_integer(System.get_env("BOIDS_TICK", "50"))

  @doc "The counter of the scenes now: `:counters.get(count, 1)`. `BoidsExamples.Line` keeps it."
  def setup do
    :persistent_term.put(__MODULE__, :counters.new(1, []))
  end

  @doc """
  Start a scene of a module for the process that calls this function.

  When all the scenes are in use, the result is `{:wait, TEXT}`, and the
  process is in the line: see `BoidsExamples.Line` for the messages that
  it then gets. With the message `{BoidsExamples.Line, :free}`, a place is
  kept for the process: it calls this function again.

  The process joins the world of a shared scene (`c:shared/0`), and the
  world starts with the first visitor (`BoidsExamples.World.join/2`).
  """
  def start(module, arg) do
    if shared?(module), do: BoidsExamples.World.join(module, arg), else: start_own(module, arg)
  end

  defp start_own(module, arg) do
    case enter(module) do
      :ok ->
        case module.start(arg) do
          {:ok, scene} ->
            guard = guard(self(), scene.space)
            :ok = BoidsExamples.Line.hand(self(), guard)
            # A scene can give another module for its callbacks: the
            # playground gives the module of a fork (BoidsExamples.Fork).
            {:ok, Map.merge(%{module: module}, Map.put(scene, :guard, guard))}

          {:error, _reason} = error ->
            :ok = BoidsExamples.Line.leave()
            error
        end

      {:wait, _text} = wait ->
        wait

      :busy ->
        {:error, BoidsExamples.Line.busy()}
    end
  end

  # A place in the line (Line.enter/0), or a free place only (Line.take/0)
  # for a scene that does not wait in the line (c:line/0).
  defp enter(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :line, 0) and module.line() == false,
      do: BoidsExamples.Line.take(),
      else: BoidsExamples.Line.enter()
  end

  # The guard of a scene has its place. It stops the world when the
  # visitor stops, or when the visitor stops the scene, and then gives
  # the place back.
  defp guard(visitor, space) do
    spawn(fn ->
      ref = Process.monitor(visitor)

      receive do
        {:DOWN, ^ref, :process, _pid, _reason} -> :ok
        :stop -> :ok
      end

      :boids.stop_world(space)
      BoidsExamples.Line.leave()
    end)
  end

  @doc """
  Stop a scene, and wait until its world stopped: the limit then counts
  it no more. With `keep: true`, the place stays with the process that
  calls this function, for its next scene (`start/2`), also when other
  visitors wait in the line.
  """
  def stop(scene, options \\ [])

  # The visitor goes from a shared world. The world stops after its last
  # visitor.
  def stop(%{world: world}, _options), do: BoidsExamples.World.leave(world)

  def stop(%{guard: guard}, options) do
    if options[:keep], do: BoidsExamples.Line.hand(guard, self())
    ref = Process.monitor(guard)
    send(guard, :stop)

    receive do
      {:DOWN, ^ref, :process, _pid, _reason} -> :ok
    after
      5000 ->
        Process.demonitor(ref, [:flush])
        :ok
    end
  end

  @doc "What does not change in a scene: the box, the kinds and the rocks."
  def header(%{module: module, space: space} = scene) do
    %{bounds: {_min, {width, height}}} = space

    header = %{
      box: [width, height],
      tick: tick(),
      kinds: module.kinds(scene),
      rocks: for(%{pos: {x, y}, radius: radius} <- :boids.obstacles(space), do: [x, y, radius])
    }

    if function_exported?(module, :header, 1), do: Map.merge(header, module.header(scene)), else: header
  end

  @doc """
  One moment of a scene: for each boid, a number in place of its id, its
  position, its direction, its kind and its size. Each second, the moment
  also has the relations between the boids.
  """
  def frame(%{module: module, space: space} = scene, number) do
    boids =
      Enum.flat_map(:boids.snapshot(space), fn %{id: id, pos: {x, y}} = row ->
        {kind, angle, size} = module.look(scene, row)
        [number(id), Float.round(x * 1.0, 1), Float.round(y * 1.0, 1), Float.round(angle * 1.0, 2), kind, size]
      end)

    frame = %{n: number, b: boids}
    frame = if function_exported?(module, :more, 2), do: Map.merge(frame, module.more(scene, number)), else: frame

    if rem(number * tick(), 1000) < tick() do
      if function_exported?(module, :direct, 1), do: module.direct(scene)
      links = for {from, to, _label} <- :graph.edges(:boids.relations(space)), do: [number(from), number(to)]
      Map.put(frame, :l, links)
    else
      frame
    end
  end

  @doc """
  A message of the page to its scene. A scene of one visitor gets only a
  JSON object. A shared scene gets each message, also a text that is not
  JSON (as nil), so that it can check each one: the result `{:close,
  TEXT}` closes the socket of the page.
  """
  def input(%{module: module} = scene, message) do
    if function_exported?(module, :input, 2) and (is_map(message) or is_map_key(scene, :world)),
      do: module.input(scene, message),
      else: :ok
  end

  @doc "The direction of a velocity, as an angle."
  def angle({vx, vy}), do: :math.atan2(vy, vx)

  # A small number for the page in place of the id of a boid.
  defp number(id), do: :erlang.phash2(id, 1_000_000)
end
