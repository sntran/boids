defmodule BoidsExamples.Fork.SpinWellTest do
  # The fork of Spin Well, in Erlang and in Elixir: an edit of a weight
  # changes the boids, the keys turn the lantern and shoot, a spin and a
  # press of the page turn the lantern and shoot a spark that gives
  # points, and the steps of the game give a win and a loss.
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
      climb: [{~S"Rules = fun(climb, Path) -> [{follow, 3.0,", ~S"Rules = fun(climb, Path) -> [{follow, 0.0,"}],
      one: [
        {~S|Levels = [#{name => <<"the ring">>, shape => ring, groups => [{flock, 5}, {flock, 5}, {swarm, 6}, {flock, 5}, {flock, 5}],|,
         ~S|Levels = lists:sublist([#{name => <<"the ring">>, shape => ring, groups => [{flock, 1}],|},
        {"jump => 2.0}],", "jump => 2.0}], 1),"}
      ],
      weak: [{"flames => 3, safe => 0.0", "flames => 1, safe => 0.0"}]
    },
    "elixir" => %{
      climb: [{":climb, path ->\n    [{:follow, 3.0,", ":climb, path ->\n    [{:follow, 0.0,"}],
      one: [
        {"levels = [", "levels = Enum.take(["},
        {"groups: [flock: 5, flock: 5, swarm: 6, flock: 5, flock: 5]", "groups: [flock: 1]"},
        {"  }\n]\n\npoints =", "  }\n], 1)\n\npoints ="}
      ],
      weak: [{"flames: 3,\n    safe: 0.0,", "flames: 1,\n    safe: 0.0,"}]
    }
  }

  defp script(language), do: Fork.scripts(Game.find("spin-well"))[language]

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
  defp leaders(scene), do: for(%{data: %{kind: :leaders}} = row <- rows(scene, :beetles), do: row)
  defp lane(scene), do: boid(scene, :lantern).data.lane

  # A point of the lane k of the ring, at the part `part` from the deep
  # water to the rim.
  defp at(k, part) do
    step = 2 * :math.pi() / 16
    r = 40.0 * :math.cos(step / 2) * (0.15 + 0.85 * part)
    {80.0 + r * :math.cos((k + 0.5) * step), 45.0 + r * :math.sin((k + 0.5) * step)}
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "an edit of a weight changes the boids: a leader with follow 0 does not climb its lane, in #{language}" do
      [goes, stays] =
        for code <- [script(@language), edit(@language, :climb)] do
          scene = started(@language, code)
          # The 5 beetles of the first flock: the leader and 4 that follow it.
          assert within(5000, fn -> length(rows(scene, :beetles)) == 5 end)
          [%{id: id, pos: start}] = leaders(scene)
          for %{id: other} <- rows(scene, :beetles), other != id, do: :ok = :boids.remove(scene.space, other)
          :ok = :boids.update(scene.space, id, %{vel: {0.0, 0.0}})
          Process.sleep(1500)
          later = boid(scene, id).pos
          :boids.stop_world(scene.space)
          :boids_vec.dist(start, later)
        end

      # In 1.5 seconds at its speed of 5, the leader climbs about 7. With
      # follow 0, no force moves it.
      assert goes > 4.0 and stays < 0.5, "#{@language}: #{goes} and #{stays}"
    end

    test "the keys turn the lantern one lane at a time, and A shoots, in #{language}" do
      scene = started(@language, script(@language))
      assert lane(scene) == 4
      Fork.input(scene, %{"keys" => ["left"]})
      assert within(500, fn -> lane(scene) == 5 end)
      Fork.input(scene, %{"keys" => []})
      Process.sleep(300)
      assert lane(scene) == 5
      Fork.input(scene, %{"keys" => ["right"]})
      Process.sleep(100)
      Fork.input(scene, %{"keys" => []})
      assert within(500, fn -> lane(scene) == 4 end)
      # The lantern is at the middle of its lane on the rim.
      assert :boids_vec.dist(boid(scene, :lantern).pos, at(4, 1.0)) < 0.01
      Fork.input(scene, %{"keys" => ["a"]})
      assert within(1000, fn -> rows(scene, :sparks) != [] end)
    end

    test "a spin of the page turns the lantern 3 lanes, and a press shoots a spark that hits a leader, in #{language}" do
      scene = started(@language, script(@language))
      assert within(3000, fn -> leaders(scene) != [] end)
      # 3 of 16 parts of a turn: the lantern goes to the lane 7, at most
      # 2 lanes in a step.
      Fork.input(scene, %{"sense" => %{"spin" => 3 * 2 * :math.pi() / 16, "device" => "phone"}})
      assert within(500, fn -> lane(scene) == 7 end)
      assert game(scene).fire == false and rows(scene, :sparks) == []
      [%{id: id}] = leaders(scene)
      :ok = :boids.update(scene.space, id, %{pos: at(7, 0.5), vel: {0.0, 0.0}})
      press = %{"kind" => "press", "down" => true, "side" => "right", "point" => [80, 20], "id" => 1}
      Fork.input(scene, %{"events" => [press]})
      assert within(1000, fn -> game(scene).score == 150 end)
      assert :error = :boids.lookup(scene.space, id)
      assert {"Score", 150} in game(scene).readings
      Fork.input(scene, %{"events" => [%{press | "down" => false}]})
      assert within(500, fn -> game(scene).fire == false end)
    end

    test "the steps of the game: the last well is clear, the lantern dives, and you win, in #{language}" do
      scene = started(@language, edit(@language, :one))
      assert within(3000, fn -> leaders(scene) != [] end)
      [%{id: id}] = leaders(scene)
      :ok = :boids.remove(scene.space, id)
      assert within(1000, fn -> game(scene).phase == :dive end)
      assert game(scene).message == "The last well is clear. Your lantern dives to the deep water."
      assert within(1000, fn -> boid(scene, :lantern).data.size == 3 end)
      assert within(3500, fn -> game(scene).phase == :won end)
      assert %{message: "All 1 wells are clear, with 0 points. You win!", readings: readings} = game(scene)
      assert {"Well", "1 of 1"} in readings and {"Creatures", 0} in readings
      # The lantern is down in the deep water.
      assert :boids_vec.dist(boid(scene, :lantern).pos, at(4, 0.0)) < 0.01
    end

    test "the steps of the game: a beetle touches the lantern with its last flame, and you lose, in #{language}" do
      scene = started(@language, edit(@language, :weak))
      assert within(3000, fn -> leaders(scene) != [] end)
      [%{id: id}] = leaders(scene)
      :ok = :boids.update(scene.space, id, %{pos: at(4, 0.95), vel: {0.0, 0.0}})
      assert within(2000, fn -> game(scene).phase == :over end)

      assert %{flames: 0, message: "The last flame of your lantern is out. Your score is 0.", readings: readings} =
               game(scene)

      assert {"Flames", 0} in readings
      assert :error = :boids.lookup(scene.space, id)
      assert within(500, fn -> boid(scene, :lantern).data.size == 0 end)
    end
  end
end
