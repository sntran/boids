defmodule BoidsExamples.Fork.BloomGuardTest do
  # The fork of Bloom Guard, in Erlang and in Elixir: an edit of a weight
  # changes the locusts, the keys move the rain cloud, a message of the
  # page (a pinch and taps) drops showers, and the steps of the game give
  # points, a win and a loss.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # The edits of the scripts: a text, and the text that replaces it.
  @edits %{
    "erlang" => %{
      seek: {"Rules = fun(dive, P) -> [{seek, 3.0,", "Rules = fun(dive, P) -> [{seek, 0.0,"},
      one_bed: {"Beds = [12.0, 34.0, 80.0, 126.0, 148.0],\nBarrels = [57.0, 103.0],", "Beds = [80.0],\nBarrels = [],"},
      one_wave:
        {"Waves = [{4, 6, 5.0, 17.0}, {5, 6, 4.2, 20.5}, {6, 7, 3.6, 24.5}, {7, 7, 3.1, 29.5}, {8, 8, 2.7, 35.5}, {9, 8, 2.4, 43.0}],",
         "Waves = [{1, 6, 5.0, 17.0}],"}
    },
    "elixir" => %{
      seek: {":dive, p ->\n    [{:seek, 3.0,", ":dive, p ->\n    [{:seek, 0.0,"},
      one_bed: {"beds = [12.0, 34.0, 80.0, 126.0, 148.0]\nbarrels = [57.0, 103.0]", "beds = [80.0]\nbarrels = []"},
      one_wave:
        {"waves = [\n  {4, 6, 5.0, 17.0},\n  {5, 6, 4.2, 20.5},\n  {6, 7, 3.6, 24.5},\n  {7, 7, 3.1, 29.5},\n  {8, 8, 2.7, 35.5},\n  {9, 8, 2.4, 43.0}\n]",
         "waves = [{1, 6, 5.0, 17.0}]"}
    }
  }

  defp script(language), do: Fork.scripts(Game.find("bloom-guard"))[language]

  defp edit(language, name) do
    {from, to} = @edits[language][name]
    code = script(language)
    assert code =~ from, "#{language}: #{name}"
    String.replace(code, from, to)
  end

  # Start a fork in a process of its own, as the socket of a page does.
  # The fork stops with that process.
  defp started(language, code) do
    test = self()

    pid =
      spawn(fn ->
        send(test, {:scene, Scene.start(Playground, %{"code" => code, "language" => language})})
        Process.sleep(:infinity)
      end)

    on_exit(fn -> Process.exit(pid, :kill) end)
    assert_receive {:scene, {:ok, scene}}, 10_000
    scene
  end

  defp game(scene) do
    [{:game, game}] = :ets.lookup(scene.session.table, :game)
    game
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp boid(scene, id) do
    {:ok, boid} = :boids.lookup(scene.space, id)
    boid
  end

  defp group(scene, name),
    do: for(%{group: g} = b <- :boids.snapshot(scene.space), match?({^name, _}, g) or g == name, do: b)

  # The first swarm: 6 locusts in the sky, at most 3 apart from their
  # middle. The middle and the mean velocity of the swarm.
  defp swarm(scene) do
    assert within(3000, fn -> length(group(scene, :swarm)) == 6 end)
    middle(group(scene, :swarm))
  end

  defp middle(locusts) do
    sum = fn key -> Enum.reduce(locusts, {0.0, 0.0}, &:boids_vec.add(&2, Map.fetch!(&1, key))) end
    {:boids_vec.scale(sum.(:pos), 1 / length(locusts)), :boids_vec.scale(sum.(:vel), 1 / length(locusts))}
  end

  defp tap(count), do: %{"kind" => "tap", "count" => count, "point" => [80, 45], "side" => "left"}

  for language <- ["erlang", "elixir"] do
    @language language

    test "an edit of a weight changes the locusts: with seek 0, a swarm does not dive, in #{language}" do
      [dives, stays] =
        for code <- [script(@language), edit(@language, :seek)] do
          scene = started(@language, code)
          {start, _} = swarm(scene)
          Process.sleep(3000)
          {later, _} = middle(group(scene, :swarm))
          :boids.stop_world(scene.space)
          :boids_vec.dist(start, later)
        end

      # With seek 3, the swarm dives to its target: about 36 in 3 seconds
      # (cohesion and separation slow it a little). With seek 0, it
      # drifts on its first velocity, and cohesion slows it down: about 12.
      assert dives > 28.0 and stays < 20.0, "#{@language}: #{dives} and #{stays}"
    end

    test "the arrows push the rain cloud, and A drops a shower under it, in #{language}" do
      scene = started(@language, script(@language))
      %{pos: {x0, y0}} = boid(scene, :cloud)
      Fork.input(scene, %{"keys" => ["right"]})
      Process.sleep(1000)
      Fork.input(scene, %{"keys" => []})
      %{pos: {x1, y1}, vel: {vx, _}} = boid(scene, :cloud)
      # The push is 110 in a second for each second, to a speed of 45.
      assert x1 - x0 > 20.0 and abs(y1 - y0) < 2.0, "#{inspect({x0, y0})} to #{inspect({x1, y1})}"
      assert vx > 30.0
      Fork.input(scene, %{"keys" => ["a"]})
      # The game writes its state at the end of its step.
      assert within(1000, fn -> game(scene).showers == 1 end)
      [%{pos: {sx, _}, data: %{r: 8.0, storm: false}}] = group(scene, :rain)
      # The shower is under the cloud, which glides on.
      assert sx > x1 - 3.0, "#{sx} and #{x1}"
    end

    test "a message of the page: a pinch sets the size, a tap drops a shower, two fingers a large one, in #{language}" do
      scene = started(@language, script(@language))
      pinch = %{"kind" => "pinch", "phase" => "move", "scale" => 1.5, "change" => 1.5, "point" => [80, 45]}

      message = %{
        "sense" => %{"tilt" => [0.0, 0.0, "keys"], "device" => "phone", "motion" => "off"},
        "events" => [pinch, tap(1)]
      }

      Fork.input(scene, message)
      assert within(1000, fn -> game(scene).showers == 1 end)
      # The size goes from 8 to 12, and the shower costs 4 + 12 * 12 / 8 = 22.
      assert [%{data: %{r: 12.0, storm: false}}] = group(scene, :rain)
      assert %{size: 12.0, water: water} = game(scene)
      assert water > 77.0 and water < 82.0
      Fork.input(scene, %{"events" => [tap(2)]})
      assert within(1000, fn -> length(group(scene, :rain)) == 2 end)
      assert [%{data: %{r: 20.0, storm: true}}] = for(b <- group(scene, :rain), b.data.storm, do: b)
      assert within(1000, fn -> {"Large", 2} in game(scene).readings end)
    end

    test "the steps of the game: a large shower washes a swarm for points, then you win, in #{language}" do
      scene = started(@language, edit(@language, :one_wave))
      {middle, _} = swarm(scene)
      :ok = :boids.update(scene.space, :cloud, %{pos: middle, vel: {0.0, 0.0}})
      Fork.input(scene, %{"events" => [tap(2)]})
      # A large shower (radius 20) is at its full size in 0.6 seconds, and
      # washes each locust that it covers: 10 points.
      assert within(2000, fn -> game(scene).score > 0 end)
      %{score: score} = game(scene)
      assert score >= 40 and rem(score, 10) == 0, "#{score}"
      # The swarm leaves; the last locusts go. All 5 beds bloom: 500 points.
      # The wave ends 5 seconds after its last swarm came.
      assert within(8000, fn ->
               for %{id: id} <- group(scene, :away), do: :boids.remove(scene.space, id)
               game(scene).phase == :won
             end)

      assert %{message: "Wave 1 of 1 is over, and the garden is safe. You win!", score: total} = game(scene)
      assert total == score + 500
    end

    test "the steps of the game: a swarm eats the last bed, and you lose, in #{language}" do
      scene = started(@language, edit(@language, :one_bed))
      swarm(scene)
      assert [%{target: {:bed, 1}}] = Map.values(game(scene).swarms)
      [%{id: id} | _] = group(scene, :swarm)
      :ok = :boids.update(scene.space, id, %{pos: {80.0, 3.0}})
      assert within(2000, fn -> game(scene).phase == :lost end)
      assert %{message: "The locusts ate the last bed in wave 1 of 6.", beds: [false], readings: readings} = game(scene)
      assert {"Beds", "0 of 1"} in readings
      assert within(1000, fn -> group(scene, :swarm) == [] end)
    end
  end
end
