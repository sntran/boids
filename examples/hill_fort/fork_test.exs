defmodule BoidsExamples.Fork.HillFortTest do
  # The fork of Hill Fort, in Erlang and in Elixir: an edit of a weight
  # changes the boids, the keys move the tank of the player, and the steps
  # of the game give a win and a loss.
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
      lead: {"(lead, F) -> [Flow(3.0, F)", "(lead, F) -> [Flow(0.0, F)"},
      plan:
        {"Plan = [[ram, ram], [ram, flank, flank], [hunt, ram, flank], [flank, hunt, ram, flank], [ram, hunt, flank, hunt]],",
         "Plan = [[ram]],"},
      weak: {"armor => 3, tanks => 3, safe => 2.0", "armor => 1, tanks => 1, safe => 0.0"}
    },
    "elixir" => %{
      lead: {":lead, f ->\n    [flow.(3.0, f)", ":lead, f ->\n    [flow.(0.0, f)"},
      plan:
        {"plan = [\n  [:ram, :ram],\n  [:ram, :flank, :flank],\n  [:hunt, :ram, :flank],\n  [:flank, :hunt, :ram, :flank],\n  [:ram, :hunt, :flank, :hunt]\n]",
         "plan = [[:ram]]"},
      weak: {"armor: 3,\n    tanks: 3,\n    safe: 2.0,", "armor: 1,\n    tanks: 1,\n    safe: 0.0,"}
    }
  }

  defp script(language), do: Fork.scripts(Game.find("hill-fort"))[language]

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

  defp enemies(scene), do: for(%{group: :enemies, id: id} <- :boids.snapshot(scene.space), do: id)

  for language <- ["erlang", "elixir"] do
    @language language

    test "an edit of a weight changes the boids: a leader with flow 0 does not go to the fort, in #{language}" do
      [goes, stays] =
        for code <- [script(@language), edit(@language, :lead)] do
          scene = started(@language, code)
          assert within(3000, fn -> length(enemies(scene)) == 3 end)
          # The leader alone: the 2 tanks behind it push it with its rule
          # separation.
          for k <- [1, 2], do: :ok = :boids.remove(scene.space, {:enemy, 1, k})
          %{pos: start} = boid(scene, {:enemy, 1, 0})
          Process.sleep(2000)
          %{pos: later} = boid(scene, {:enemy, 1, 0})
          :boids.stop_world(scene.space)
          :boids_vec.dist(start, later)
        end

      # In 2 seconds at its speed of 7, the leader goes about 12 on the
      # field. With flow 0, it keeps the speed of its start (1), and goes 2.
      assert goes > 8.0 and stays < 2.6, "#{@language}: #{goes} and #{stays}"
    end

    test "the keys drive and turn the tank of the player, in #{language}" do
      scene = started(@language, script(@language))
      %{pos: {x0, y0}, data: %{heading: +0.0}} = boid(scene, :player)
      Fork.input(scene, %{"keys" => ["up"]})
      Process.sleep(1000)
      %{pos: {x1, y1}} = boid(scene, :player)
      Fork.input(scene, %{"keys" => ["left"]})
      Process.sleep(500)
      Fork.input(scene, %{"keys" => []})
      Process.sleep(100)
      %{pos: {x2, _}, data: %{heading: heading, angle: angle}} = boid(scene, :player)
      # Forward at 11 in a second: to the east (the heading 0). Left turns
      # it at 2.8 in a second, and it stops with no key.
      assert x1 - x0 > 6.0 and abs(y1 - y0) < 1.0, "#{inspect({x0, y0})} to #{inspect({x1, y1})}"
      assert heading > 0.8 and heading < 2.2 and angle == heading
      assert abs(x2 - x1) < 3.0
    end

    test "the steps of the game: no squad is left in the last wave, and you win, in #{language}" do
      scene = started(@language, edit(@language, :plan))
      # The step that adds the squad writes the state of the game at its end.
      assert within(3000, fn -> length(enemies(scene)) == 3 and game(scene).queue == [] end)
      assert %{phase: :play, wave: 1, queue: [], waves: []} = game(scene)
      assert map_size(game(scene).squads) == 1
      for id <- enemies(scene), do: :ok = :boids.remove(scene.space, id)
      assert within(2000, fn -> game(scene).phase == :won end)
      assert %{message: "All the waves are gone. You win!", squads: squads, readings: readings} = game(scene)
      assert squads == %{} and {"Enemy", 0} in readings and {"Wave", 1} in readings
    end

    test "the steps of the game: a shell of the enemy hits the last tank, and you lose, in #{language}" do
      scene = started(@language, edit(@language, :weak))
      assert within(3000, fn -> {:enemy, 1, 0} in enemies(scene) end)
      # The tank of the player goes 10 in front of the first squad.
      %{pos: {x, y}} = boid(scene, {:enemy, 1, 0})
      :ok = :boids.update(scene.space, :player, %{pos: {x - 10.0, y}})
      assert within(4000, fn -> game(scene).phase == :lost end)
      assert %{message: "No tanks are left.", armor: 0, tanks: 0, readings: readings} = game(scene)
      assert {"Tanks", 0} in readings and {"Fort", 12} in readings
      assert within(1000, fn -> boid(scene, :player).group == :wreck end)
    end
  end
end
