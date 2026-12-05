defmodule BoidsExamples.CreekPoolTest do
  # The game Creek Pool, played as a person plays it: walk, cast, wait,
  # tap. The tests use the manual mode of the director: the world moves
  # only with Director.advance/2, so a test is the same each time.
  use ExUnit.Case, async: false
  alias BoidsExamples.Scene
  alias BoidsExamples.Games.CreekPool
  alias BoidsExamples.Games.CreekPool.Director

  # Start a morning in a process of its own, as a visitor.
  defp run(options) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(CreekPool, Map.merge(%{manual: true, seed: 7}, options))})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 5000
    scene
  end

  defp throw_at(scene, {x, y}), do: Director.input(scene.director, %{"tap" => [x, y]})
  defp say(scene, message), do: Director.input(scene.director, message)
  defp advance(scene, seconds), do: Director.advance(scene.director, seconds)
  defp status(scene), do: Director.status(scene.director)

  # Steps of 0.1 second until the function is true for the status, for
  # some seconds at most. The result is the status, or nil.
  defp until(scene, seconds, fun) do
    Enum.find_value(1..round(seconds * 10), fn _ ->
      x = advance(scene, 0.1).x
      if fun.(x), do: x
    end)
  end

  # All the statuses of some seconds.
  defp watch(scene, seconds), do: for(_ <- 1..round(seconds * 10), do: advance(scene, 0.1).x)

  defp fish(scene),
    do: for(%{group: g} = row <- :boids.snapshot(scene.space, :local), g in CreekPool.kinds_of_fish(), do: row)

  defp one(scene), do: hd(fish(scene))
  defp row(scene, id), do: Enum.find(:boids.snapshot(scene.space, :local), &(&1.id == id))

  defp scare(scene, row, from), do: :gen_boid.cast(:boids.whereis(scene.space, row.id), {:scare, from})

  # Cast, and cast again when the splash scares the fish (half of the
  # fish near a splash dart away).
  defp cast(scene, point, tries \\ 4) do
    throw_at(scene, point)
    x = advance(scene, 0.3).x
    assert x.phase in [:drift, :nibble, :bite], x.message

    if Enum.any?(fish(scene), & &1.data.startled) and tries > 0 do
      say(scene, %{"reel" => true})
      advance(scene, 12)
      cast(scene, point, tries - 1)
    else
      x
    end
  end

  test "the creek has a depth, a current and a clarity in each cell" do
    scene = run(%{})
    header = Scene.header(scene)
    assert header.box == [160, 90] and header.cell == 5.0
    assert length(header.rows) == 18 and Enum.all?(header.rows, &(String.length(&1) == 32))
    assert ["o", "pool", 5.0, 2.0, false] in header.legend
    assert is_binary(IO.iodata_to_binary(:json.encode(header)))

    clear = CreekPool.grid(:clear)
    rain = CreekPool.grid(:rain)
    pool = CreekPool.here(clear, {85.0, 47.0})
    riffle = CreekPool.here(clear, {12.0, 50.0})
    assert pool.place == :pool and pool.depth == 5.0
    assert riffle.place == :riffle and riffle.depth == 1.0 and riffle.current > pool.current
    # The person sees a fish in the shallow riffle better than in the
    # deep pool, and less in the rain.
    assert riffle.vis > pool.vis and CreekPool.here(rain, {85.0, 47.0}).vis < pool.vis
    assert CreekPool.here(clear, {150.0, 47.0}).muddy

    # A fish sees through clear water, less through mud, and not through
    # a rock.
    assert :boids_grid.clarity(clear, {70.0, 47.0}, {100.0, 47.0}) == 1.0
    assert :boids_grid.clarity(clear, {137.0, 47.0}, {157.0, 47.0}) < 0.3
    assert :boids_grid.clarity(clear, {38.0, 60.0}, {52.0, 60.0}) == 0.0
    assert :boids_grid.clarity(rain, {70.0, 47.0}, {100.0, 47.0}) < 1.0

    # A morning has three schools of minnows, bluegill, trout and a pike.
    counts = Enum.frequencies_by(fish(scene), & &1.group)
    assert counts == %{minnow: 50, bluegill: 8, trout: 3, pike: 1}
    assert [["Bait", "Worm"], ["Water under it", "-"], ["Caught", 0]] = status(scene).r

    moment = Scene.frame(scene, 1)
    assert length(moment.b) == (62 + 1) * 6
    assert is_binary(IO.iodata_to_binary(:json.encode(moment)))
  end

  # A bluegill in the deep pool, and the person on the bank far from it.
  @bluegill %{fish: [{:bluegill, {85.0, 47.0}}], angler: {60.0, 84.5}}

  test "a worm: the fish nibbles, the bobber goes under, and a tap catches it" do
    scene = run(@bluegill)
    x = cast(scene, {71.0, 47.0})
    assert x.message =~ "Your worm sinks to the bottom of the deep pool, 5 ft down."
    assert [["Bait", "Worm"], ["Water under it", "5 ft"], _] = status(scene).r

    x = until(scene, 15, &(&1.phase == :nibble))
    assert x, "no nibble"
    assert x.message =~ "nibbling"
    x = until(scene, 3, &(&1.phase == :bite))
    assert x, "no bite"
    assert x.message =~ "Tap now"

    throw_at(scene, {100.0, 30.0})
    x = advance(scene, 0.1).x
    assert x.phase == :none and x.book.bluegill == 1 and x.last == :bluegill
    assert x.message =~ "You caught a bluegill on a worm"
    assert x.bobber == nil
    assert [_, _, ["Caught", 1]] = status(scene).r

    # It is let go near the bank, and it is shy: it takes no bait.
    caught = one(scene)
    assert caught.data.startled and caught.data.wary
    assert elem(caught.pos, 1) > 65
    advance(scene, 12)
    assert one(scene).data.wary
  end

  test "a tap during the nibble is too soon: the fish darts away" do
    scene = run(@bluegill)
    cast(scene, {71.0, 47.0})
    assert until(scene, 15, &(&1.phase == :nibble)), "no nibble"
    say(scene, %{"reel" => true})
    x = advance(scene, 0.2).x
    assert x.phase == :drift and x.message =~ "Too soon!"
    assert one(scene).data.startled
    assert x.book.bluegill == 0
  end

  test "a bite that waits too long: the fish lets go, and is wary" do
    scene = run(@bluegill)
    cast(scene, {71.0, 47.0})
    assert until(scene, 15, &(&1.phase == :bite)), "no bite"
    x = until(scene, 3, &(&1.phase == :drift))
    assert x, "the bite does not end"
    assert x.message =~ "It let go"
    advance(scene, 0.1)
    assert one(scene).data.wary
    # The fish does not come back to the worm while it is wary.
    refute Enum.any?(watch(scene, 5), &(&1.phase in [:nibble, :bite]))
  end

  test "a trout sees a person who walks along the bank in front of it, but not from downstream" do
    # The trout holds in the slack water behind the rock, and faces the
    # current.
    trout = %{fish: [{:trout, {57.0, 60.0}}]}

    scene = run(Map.put(trout, :angler, {105.0, 84.5}))
    advance(scene, 1)
    throw_at(scene, {72.0, 85.0})
    states = for _ <- 1..60, do: advance(scene, 0.1) && one(scene).data
    refute Enum.any?(states, & &1.startled), "the trout saw the person from downstream"
    assert_in_delta elem(row(scene, :angler).pos, 0), 72.0, 1.5

    scene = run(Map.put(trout, :angler, {15.0, 84.5}))
    advance(scene, 1)
    throw_at(scene, {45.0, 85.0})
    states = for _ <- 1..60, do: advance(scene, 0.1) && one(scene).data
    assert Enum.any?(states, & &1.startled), "the trout did not see the person in front of it"
  end

  test "a person who stands still is seen from nearer than a person who walks" do
    assert CreekPool.range(true, false) > CreekPool.range(false, false)
    assert CreekPool.range(false, true) > CreekPool.range(false, false)
    scene = run(%{fish: [{:bluegill, {85.0, 47.0}}], angler: {70.0, 84.5}})
    refute Enum.any?(for(_ <- 1..30, do: advance(scene, 0.1) && one(scene).data), & &1.startled)
    assert status(scene).x.moving == false
  end

  test "rain muddies the creek: the fish see less, and the person comes closer" do
    walk = fn scene ->
      advance(scene, 1)
      throw_at(scene, {110.0, 85.0})
      for(_ <- 1..60, do: advance(scene, 0.1) && one(scene).data) |> Enum.any?(& &1.startled)
    end

    options = %{fish: [{:trout, {85.0, 45.0}}], angler: {50.0, 84.5}}
    assert walk.(run(options)), "the trout did not see the person on a clear day"

    scene = run(options)
    clear = one(scene).data.vis
    say(scene, %{"water" => "rain"})
    x = advance(scene, 0.2).x
    assert x.water == :rain and x.message =~ "Rain muddied the creek"
    assert one(scene).data.vis < clear
    refute walk.(scene), "the trout saw the person in the rain"

    say(scene, %{"water" => "clear"})
    assert advance(scene, 0.2).x.water == :clear
  end

  test "a trout in muddy water does not see a person who walks above it" do
    scene = run(%{fish: [{:trout, {151.0, 62.5}}], angler: {118.0, 84.5}})
    throw_at(scene, {156.0, 85.0})
    refute Enum.any?(for(_ <- 1..50, do: advance(scene, 0.1) && one(scene).data), & &1.startled)
  end

  test "a fly: a trout takes it in clear water, and no fish takes it in muddy water" do
    scene = run(%{fish: [{:trout, {60.0, 60.0}}], angler: {75.0, 84.5}, bait: :fly})
    x = cast(scene, {50.5, 64.0})
    assert x.message =~ "Your fly floats on slack water behind a rock"
    x = until(scene, 10, &(&1.phase == :bite))
    assert x, "the trout did not take the fly"
    assert x.message =~ "took the fly"
    say(scene, %{"reel" => true})
    x = advance(scene, 0.1).x
    assert x.book.trout == 1 and x.message =~ "You caught a rainbow trout on a fly"

    # In the muddy water, the trout does not see the fly on top.
    scene = run(%{fish: [{:trout, {151.0, 62.5}}], angler: {140.0, 84.5}, bait: :fly})
    cast(scene, {147.0, 57.0})
    refute Enum.any?(watch(scene, 8), &(&1.phase in [:nibble, :bite]))
    refute one(scene).data.hooked
  end

  test "the pike takes a spinner, and not a worm" do
    pike = %{fish: [{:pike, {80.0, 40.0}}], angler: {40.0, 84.5}}

    scene = run(Map.put(pike, :bait, :worm))
    cast(scene, {57.0, 40.0})
    refute Enum.any?(watch(scene, 8), &(&1.phase in [:nibble, :bite]))

    scene = run(Map.put(pike, :bait, :spinner))
    x = cast(scene, {100.0, 30.0})
    assert x.message =~ "spinner"
    x = until(scene, 12, &(&1.phase == :bite))
    assert x, "the pike did not take the spinner"
    assert x.message =~ "hit the spinner"
    throw_at(scene, {100.0, 30.0})
    x = advance(scene, 0.1).x
    assert x.book.pike == 1 and x.message =~ "You caught a northern pike on a spinner"
  end

  test "a spinner with no fish comes back to the person" do
    scene = run(%{fish: [], angler: {80.0, 84.5}, bait: :spinner})
    cast(scene, {80.0, 40.0})
    x = until(scene, 10, &(&1.phase == :none))
    assert x, "the spinner did not come back"
    assert x.message =~ "came back with no fish"
  end

  test "a worm that nothing takes drifts out of the pool" do
    scene = run(%{fish: [], angler: {130.0, 84.5}})
    cast(scene, {130.0, 50.0})
    x = until(scene, 20, &(&1.phase == :none))
    assert x, "the worm stays in the water"
    assert x.message =~ "drifted out"
  end

  test "the person walks with the keys and with a tap, and the taps that are not a cast give a message" do
    scene = run(%{fish: [], angler: {150.0, 84.5}})
    throw_at(scene, {20.0, 30.0})
    x = advance(scene, 0.1).x
    assert x.phase == :none and x.message =~ "too far"

    throw_at(scene, {107.0, 67.0})
    assert advance(scene, 0.1).x.message =~ "That is a rock"
    throw_at(scene, {60.0, 4.0})
    assert advance(scene, 0.1).x.message =~ "your side of the creek"
    say(scene, %{"reel" => true})
    assert advance(scene, 0.1).x.message =~ "Nothing is in the water"

    throw_at(scene, {100.0, 86.0})
    x = advance(scene, 5).x
    assert_in_delta hd(x.angler), 100.0, 1.0
    assert_in_delta List.last(x.angler), 86.0, 1.0

    say(scene, %{"keys" => ["left"]})
    x = advance(scene, 1).x
    assert hd(x.angler) < 90 and x.moving
    say(scene, %{"keys" => []})
    advance(scene, 1.5)
    x = status(scene).x
    refute x.moving
    # The person stays on the bank.
    say(scene, %{"keys" => ["down"]})
    x = advance(scene, 2).x
    assert List.last(x.angler) >= 81.0
  end

  test "a new bait reels in the old one" do
    scene = run(%{fish: [], angler: {80.0, 84.5}})
    cast(scene, {80.0, 50.0})
    say(scene, %{"bait" => "fly"})
    x = advance(scene, 0.1).x
    assert x.phase == :none and x.bobber == nil and x.bait == :fly and x.message =~ "Fly"
    x = cast(scene, {80.0, 50.0})
    assert x.message =~ "Your fly floats"
  end

  # A school of minnows in a grid, with a space between the fish.
  defp school({x, y}, step), do: for(i <- 0..3, j <- 0..2, do: {:minnow, {x + i * step, y + j * step}})

  test "a startle goes through a school in clear water, and is slow in the mud" do
    # The fish that dart away in 0.8 second, after a scare of one fish.
    startled = fn options ->
      scene = run(Map.put(options, :angler, {10.0, 84.5}))
      advance(scene, 0.2)
      first = Enum.min_by(fish(scene), &elem(&1.pos, 0))
      scare(scene, first, {elem(first.pos, 0) - 6, elem(first.pos, 1)})

      Enum.reduce(1..8, MapSet.new(), fn _, seen ->
        advance(scene, 0.1)
        for %{id: id, data: %{startled: true}} <- fish(scene), into: seen, do: id
      end)
      |> MapSet.size()
    end

    clear = startled.(%{fish: school({72.0, 40.0}, 6.0)})
    muddy = startled.(%{fish: school({138.0, 40.0}, 6.0)})
    assert clear >= 10, "#{clear} startled in clear water"
    assert muddy <= 4, "#{muddy} startled in muddy water, #{clear} in clear water"
  end

  test "the pike lunges at a minnow, and the birds come" do
    minnows = for i <- 0..5, do: {:minnow, {74.0 + i * 1.5, 41.0}}
    scene = run(%{fish: [{:pike, {80.0, 40.0}} | minnows], angler: {10.0, 84.5}})
    x = until(scene, 15, fn x -> Enum.any?(x.events, &(hd(&1) == :birds)) end)
    assert x, "no lunge"
  end

  test "start over: a new morning with an empty fish book" do
    scene = run(@bluegill)
    cast(scene, {71.0, 47.0})
    assert until(scene, 15, &(&1.phase == :bite))
    say(scene, %{"reel" => true})
    assert advance(scene, 0.1).x.book.bluegill == 1
    say(scene, %{"water" => "rain"})
    say(scene, %{"reset" => true})
    x = advance(scene, 0.1).x
    assert x.book == %{minnow: 0, bluegill: 0, trout: 0, pike: 0} and x.phase == :none and x.bobber == nil
    assert length(fish(scene)) == 1 and not one(scene).data.wary
  end

  # A cast with a bait at a place, then a tap at the bite. The result is
  # the last message.
  defp fish_at(scene, bait, point) do
    say(scene, %{"bait" => bait})
    advance(scene, 0.2)
    throw_at(scene, point)
    advance(scene, 0.2)

    Enum.find_value(1..250, fn _ ->
      x = advance(scene, 0.1).x

      cond do
        x.phase == :bite -> say(scene, %{"reel" => true}) && advance(scene, 0.1).x.message
        x.phase == :none -> x.message
        true -> nil
      end
    end)
  end

  test "a morning at the creek: a worm in the run, a fly behind the rock, and a spinner past the weeds" do
    scene = run(%{})
    walk = fn x -> throw_at(scene, {x, 84.0}) && advance(scene, 6) end
    walk.(100.0)
    assert fish_at(scene, "worm", {65.0, 34.0}) =~ "You caught"
    # Come from downstream, and cast upstream of the trout.
    walk.(75.0)
    assert fish_at(scene, "fly", {50.0, 62.0}) =~ "You caught a rainbow trout on a fly"
    # Let the spinner come back past the edge of the weeds.
    walk.(30.0)
    # A kid casts again when the spinner comes back with no fish.
    caught =
      Enum.find_value(1..3, fn _ ->
        (fish_at(scene, "spinner", {85.0, 32.0}) || "") =~ "You caught a northern pike" || nil
      end)

    assert caught
    x = status(scene).x
    assert x.book.trout == 1 and x.book.pike == 1 and x.book.minnow + x.book.bluegill == 1

    # The pike hunts the minnows of the run: the birds come.
    assert Enum.any?(watch(scene, 40), fn x -> Enum.any?(x.events, &(hd(&1) == :birds)) end)
  end

  test "a startle goes through a school once: then the school is calm again" do
    scene = run(%{fish: school({72.0, 40.0}, 6.0), angler: {10.0, 84.5}})
    advance(scene, 0.2)
    first = Enum.min_by(fish(scene), &elem(&1.pos, 0))
    scare(scene, first, {elem(first.pos, 0) - 6, elem(first.pos, 1)})
    advance(scene, 1.0)
    assert Enum.count(fish(scene), & &1.data.startled) >= 6
    # One second of a startle, and a rest of 5 seconds: no fish starts
    # the alarm again for its neighbors.
    advance(scene, 6.0)
    assert Enum.count(fish(scene), & &1.data.startled) == 0
  end

  test "a bait goes around a rock with the water" do
    scene = run(%{fish: [], angler: {140.0, 84.5}})
    say(scene, %{"bait" => "fly"})
    advance(scene, 0.2)
    # The rock is in the next cell downstream of this point.
    throw_at(scene, {104.0, 67.5})
    advance(scene, 3.0)
    {x, _} = row(scene, :bobber).pos
    assert x > 108.0, "the fly stays at the rock (x #{x})"
  end
end
