defmodule BoidsExamples.Fork.SkyGalleryTest do
  # The fork of Sky Gallery, in Erlang and in Elixir: an edit of a weight
  # changes the boids, the arrows move the sight and the keys A and B fire
  # and load, the aim and the taps of the page move the sight, fire and
  # load, and the steps of the game give points, a win and a loss.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # The edits of the scripts: a list of a text, and the text that
  # replaces it.
  @edits %{
    "erlang" => %{
      flee: [{~S"[{flee, 3.0, #{target => P", ~S"[{flee, 0.0, #{target => P"}],
      win: [
        {~S|Rounds = [#{name => <<"Gates open">>, goal => 1500,|,
         ~S|Rounds = lists:sublist([#{name => <<"Gates open">>, goal => 1200,|},
        {"every => 4.0}],", "every => 4.0}], 1),"},
        {"Seconds = 60.0,", "Seconds = 4.0,"}
      ],
      clear: [{"goal => 1500,", "goal => 0,"}, {"Seconds = 60.0,", "Seconds = 2.0,"}]
    },
    "elixir" => %{
      flee: [{"[{:flee, 3.0, %{target: p", "[{:flee, 0.0, %{target: p"}],
      win: [
        {"rounds = [", "rounds = Enum.take(["},
        {"goal: 1500,", "goal: 1200,"},
        {"    every: 4.0\n  }\n]\n", "    every: 4.0\n  }\n], 1)\n"},
        {"seconds = 60.0", "seconds = 4.0"}
      ],
      clear: [{"goal: 1500,", "goal: 0,"}, {"seconds = 60.0", "seconds = 2.0"}]
    }
  }

  defp script(language), do: Fork.scripts(Game.find("sky-gallery"))[language]

  defp edit(language, name) do
    Enum.reduce(@edits[language][name], script(language), fn {from, to}, code ->
      assert code =~ from, "#{language}: #{name}"
      String.replace(code, from, to)
    end)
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

  defp rows(scene, group), do: for(%{group: ^group} = row <- :boids.snapshot(scene.space), do: row)
  defp ids(scene, group), do: for(%{id: id} <- rows(scene, group), do: id)
  defp shots(scene), do: List.keyfind(game(scene).readings, "Shots", 0)
  defp touch(count, {x, y}), do: %{"kind" => "tap", "count" => count, "point" => [x, y], "side" => "right"}

  # The first flock: its leader and its 4 drones.
  defp first_flock(scene) do
    assert within(5000, fn -> length(ids(scene, :drones)) == 4 and length(ids(scene, :leaders)) == 1 end)
    {hd(ids(scene, :leaders)), ids(scene, :drones)}
  end

  # Put a boid at the sight, with no speed, and tap one time: the gun
  # fires at the sight, and the shot hits the boid.
  defp hit(scene, id, point) do
    score = game(scene).score
    :ok = :boids.update(scene.space, id, %{pos: point, vel: {0.0, 0.0}})
    Fork.input(scene, %{"events" => [touch(1, point)]})
    assert within(1000, fn -> game(scene).score > score end)
    assert :error = :boids.lookup(scene.space, id)
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "an edit of a weight changes the boids: a drone with flee 0 does not flee a shot, in #{language}" do
      shot = {66.0, 45.0}

      [goes, stays] =
        for code <- [script(@language), edit(@language, :flee)] do
          scene = started(@language, code)
          {leader, [drone | others]} = first_flock(scene)
          for id <- others, do: :ok = :boids.remove(scene.space, id)
          :ok = :boids.update(scene.space, leader, %{pos: {140.0, 75.0}, vel: {0.0, 0.0}})
          :ok = :boids.update(scene.space, drone, %{pos: {60.0, 45.0}, vel: {0.0, 0.0}})
          # A phone with no motion: the gun fires at the tap, 6 from the
          # drone. The shot misses, and the drone scatters.
          Fork.input(scene, %{"sense" => %{"device" => "phone", "motion" => "denied"}, "events" => [touch(1, shot)]})
          assert within(1000, fn -> boid(scene, drone).data.mode == :scatter end)
          :ok = :boids.update(scene.space, drone, %{pos: {60.0, 45.0}, vel: {0.0, 0.0}})
          Process.sleep(400)
          later = :boids_vec.dist(boid(scene, drone).pos, shot)
          :boids.stop_world(scene.space)
          later - 6.0
        end

      # In 0.4 seconds, flee moves the drone about 3 from the shot. With
      # flee 0, no force moves it.
      assert goes > 1.5 and abs(stays) < 0.3, "#{@language}: #{goes} and #{stays}"
    end

    test "the arrows move the sight, A fires and B loads, in #{language}" do
      scene = started(@language, script(@language))
      assert game(scene).aim == {80.0, 45.0}
      Fork.input(scene, %{"keys" => ["right"]})
      Process.sleep(500)
      Fork.input(scene, %{"keys" => []})
      Process.sleep(200)
      {x, y} = game(scene).aim
      # 60 in a second to the right.
      assert x > 95.0 and y == 45.0, inspect({x, y})
      Process.sleep(200)
      assert game(scene).aim == {x, y}
      assert within(500, fn -> :boids_vec.dist(boid(scene, :sight).pos, {x, y}) < 0.01 end)
      Fork.input(scene, %{"keys" => ["a"]})
      assert within(500, fn -> shots(scene) == {"Shots", "5 of 6"} end)
      Fork.input(scene, %{"keys" => []})
      Process.sleep(200)
      Fork.input(scene, %{"keys" => ["a"]})
      assert within(500, fn -> shots(scene) == {"Shots", "4 of 6"} end)
      assert %{fired: 2, hits: 0} = game(scene)
      Fork.input(scene, %{"keys" => ["b"]})
      assert within(500, fn -> shots(scene) == {"Shots", "6 of 6"} end)
      assert within(500, fn -> boid(scene, :sight).data.size == 6 end)
    end

    test "the aim of the page moves the sight, a tap fires and hits a leader, and two fingers or a turn of the phone load, in #{language}" do
      scene = started(@language, script(@language))
      {leader, drones} = first_flock(scene)
      for id <- drones, do: :ok = :boids.remove(scene.space, id)
      Fork.input(scene, %{"sense" => %{"aim" => [100, 60], "device" => "computer"}})
      assert within(500, fn -> game(scene).aim == {100.0, 60.0} end)
      assert within(500, fn -> :boids_vec.dist(boid(scene, :sight).pos, {100.0, 60.0}) < 0.01 end)
      # On a computer, the gun fires at the sight, not at the point of the tap.
      :ok = :boids.update(scene.space, leader, %{pos: {100.0, 60.0}, vel: {0.0, 0.0}})
      Fork.input(scene, %{"events" => [touch(1, {20.0, 20.0})]})
      assert within(1000, fn -> game(scene).score == 300 end)
      assert :error = :boids.lookup(scene.space, leader)
      assert %{hits: 1, fired: 1, points: 300} = game(scene)
      assert {"Score", 300} in game(scene).readings and shots(scene) == {"Shots", "5 of 6"}
      Fork.input(scene, %{"events" => [touch(2, {20.0, 20.0})]})
      assert within(500, fn -> shots(scene) == {"Shots", "6 of 6"} end)
      Fork.input(scene, %{"keys" => ["a"]})
      assert within(500, fn -> shots(scene) == {"Shots", "5 of 6"} end)
      # Face down, the sight stays; face up again, the gun loads.
      Fork.input(scene, %{
        "keys" => [],
        "sense" => %{"face" => "down", "aim" => [40, 30]},
        "events" => [%{"kind" => "face", "down" => true}]
      })

      Process.sleep(200)
      assert game(scene).aim == {100.0, 60.0} and shots(scene) == {"Shots", "5 of 6"}
      Fork.input(scene, %{"sense" => %{"face" => "up"}, "events" => [%{"kind" => "face", "down" => false}]})
      assert within(500, fn -> shots(scene) == {"Shots", "6 of 6"} end)
    end

    test "the steps of the game: all of a flock gives 500 more, and with the goal after the last round you win, in #{language}" do
      scene = started(@language, edit(@language, :win))
      {leader, drones} = first_flock(scene)
      Fork.input(scene, %{"sense" => %{"aim" => [100, 60], "device" => "computer"}})
      assert within(500, fn -> game(scene).aim == {100.0, 60.0} end)
      for id <- drones ++ [leader], do: hit(scene, id, {100.0, 60.0})
      # 4 drones, the leader, and 500 for all of the flock.
      assert %{score: 1200, hits: 5, fired: 5} = game(scene)
      assert within(4000, fn -> game(scene).phase == :won end)

      assert %{
               message: "All 1 rounds are clear. Your score is 1200, with 5 hits in 5 shots. You win!",
               readings: readings
             } = game(scene)

      assert {"Round", "1 of 1"} in readings and {"Goal", "1200 of 1200"} in readings
    end

    test "the steps of the game: a round with the goal is clear, the next round starts, and with less you lose, in #{language}" do
      scene = started(@language, edit(@language, :clear))
      assert within(3000, fn -> game(scene).phase == :clear end)

      assert game(scene).message ==
               "Round 1 is clear, with 0 points. The next round has more flocks, and they are faster."

      # The flocks leave the sky.
      assert within(500, fn -> Enum.all?(rows(scene, :leaders) ++ rows(scene, :drones), &(&1.data.mode == :leave)) end)
      assert within(5000, fn -> game(scene).phase == :play end)
      assert {"Round", "2 of 4"} in game(scene).readings
      assert within(3000, fn -> game(scene).phase == :over end)

      assert %{
               message: "The round ended with 0 of 2200 points, and the game is over. Your score is 0.",
               readings: readings
             } = game(scene)

      assert {"Time", "0 s"} in readings and {"Goal", "0 of 2200"} in readings
    end
  end
end
