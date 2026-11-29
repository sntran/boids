# Two streams of boids that cross in open land, with no walls: does dodge
# keep them apart, with and without its brake?
#
#     mix run examples/crossing.exs ANGLE GROUPS BRAKE [BOIDS] [SECONDS] [SEED]
#
# ANGLE:  head  - the two streams go in opposite directions (east and west).
#         cross - the two streams cross at a right angle (east and north).
# GROUPS: all   - dodge sees all its neighbors (the default of dodge).
#         other - dodge sees only the boids of the other stream.
# BRAKE:  true  - dodge can brake the boid (the default of dodge).
#         false - dodge only steers the boid to a side (brake => false).
#
# Each stream has BOIDS boids (80). A boid that gets to the far side starts
# again at its own side: one crossing. The land is 40 x 40, and the streams
# meet in the middle. The rules: flow (the direction of the stream),
# separation (radius 0.7, oncoming => false), and dodge (4.0).
#
# The result: the crossings, the contacts (a pair of boids of the two
# streams nearer than 0.35, counted at each step), and the closest distance
# between two boids of the two streams.
#
# The mean of the seeds 1 to 5, with dodge for all the neighbors: head-on,
# 14.6 contacts with the brake and 28.8 with no brake; at a right angle,
# 0.6 and 7.0.
[angle, groups, brake | rest] = System.argv()
[count, seconds, seed] = Enum.map(rest ++ Enum.drop(["80", "60", "1"], length(rest)), &String.to_integer/1)
:persistent_term.put(:crossing, %{angle: angle, groups: groups, brake: brake == "true"})

defmodule Walker do
  @behaviour :gen_boid

  def init({stream, pos, seed}) do
    %{groups: groups, brake: brake} = :persistent_term.get(:crossing)
    other = if stream == :a, do: :b, else: :a
    options = if groups == "other", do: %{groups: [other], brake: brake}, else: %{brake: brake}

    {:ok,
     %{
       pos: pos,
       vel: :boids_vec.scale(dir(stream), 2.0),
       tick: :manual,
       seed: seed,
       max_speed: 3.0,
       max_force: 24.0,
       perception: 2.0,
       group: stream,
       data: %{crossings: 0},
       rules: [
         {:flow, 1.0, %{field: dir(stream)}},
         {:separation, 1.5, %{radius: 0.7, oncoming: false}},
         {:dodge, 4.0, options}
       ]
     }}
  end

  # The direction of a stream.
  def dir(:a), do: {1.0, 0.0}

  def dir(:b) do
    if :persistent_term.get(:crossing).angle == "head", do: {-1.0, 0.0}, else: {0.0, 1.0}
  end

  # A boid at the far side starts again at its own side.
  def handle_act(boid = %{group: stream, pos: {x, y}, data: %{crossings: n}}) do
    angle = :persistent_term.get(:crossing).angle

    again =
      case {stream, angle} do
        {:a, _} when x > 38.0 -> {2.0, y}
        {:b, "head"} when x < 2.0 -> {38.0, y}
        {:b, "cross"} when y > 38.0 -> {x, 2.0}
        _ -> nil
      end

    if again, do: {:ok, %{boid | pos: again, data: %{crossings: n + 1}}}, else: {:ok, boid}
  end
end

{:ok, world} = :boids.start_world(%{bounds: {{0.0, 0.0}, {40.0, 40.0}}, cell_size: 2.0})
:rand.seed(:exsss, {seed, seed, seed})
band = fn -> 14.0 + :rand.uniform() * 12.0 end
along = fn -> 2.0 + :rand.uniform() * 14.0 end

for k <- 1..count do
  {:ok, _} = :gen_boid.start(world, Walker, {:a, {along.(), band.()}, seed * 1000 + k})
  pos_b = if angle == "head", do: {40.0 - along.(), band.()}, else: {band.(), along.()}
  {:ok, _} = :gen_boid.start(world, Walker, {:b, pos_b, seed * 1000 + 500 + k})
end

dt = 0.1

{contacts, closest} =
  Enum.reduce(1..round(seconds / dt), {0, :infinity}, fn _, {contacts, closest} ->
    :ok = :boids.step(world, dt)
    rows = :boids.snapshot(world)
    as = for %{group: :a, pos: p} <- rows, do: p
    bs = for %{group: :b, pos: p} <- rows, do: p
    ds = for a <- as, b <- bs, do: :boids_vec.dist(a, b)
    {contacts + Enum.count(ds, &(&1 < 0.35)), min(closest, Enum.min(ds))}
  end)

crossings = Enum.sum(for %{data: %{crossings: n}} <- :boids.snapshot(world), do: n)

IO.puts(
  "#{angle}, dodge #{groups}, brake #{brake}, seed #{seed}, #{count} + #{count} boids, #{seconds} s: " <>
    "#{crossings} crossings, #{contacts} contacts, closest #{Float.round(closest, 3)}"
)
