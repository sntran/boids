defmodule BoidsExamples.Fork.QuietHerdTest do
  # The fork of Quiet Herd, in Erlang and in Elixir: an edit of a weight
  # changes the fox, the keys move the fox, and the game ends with a win
  # (the far side) or a loss (a guard at the fox).
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("quiet-herd"))[language]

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

  # The state of the game, as the step funs give it.
  defp game(scene) do
    [{:game, game}] = :ets.lookup(scene.session.table, :game)
    game
  end

  defp fox(scene) do
    {:ok, fox} = :boids.lookup(scene.space, :fox)
    fox
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  test "an edit of the weight of the rule of the fox changes the fox" do
    for {language, from, to} <- [
          {"erlang", "rules => [{Legs, 1.0}]", "rules => [{Legs, 0.0}]"},
          {"elixir", "rules: [{legs, 1.0}]", "rules: [{legs, 0.0}]"}
        ] do
      assert code(language) =~ from

      [walks, still] =
        for code <- [code(language), String.replace(code(language), from, to)] do
          scene = started(language, code)
          {x0, _} = fox(scene).pos
          Fork.input(scene, %{"keys" => ["right"]})
          Process.sleep(1500)
          {x1, _} = fox(scene).pos
          :boids.stop_world(scene.space)
          x1 - x0
        end

      # At its walk of 5, the fox goes about 7 in 1.5 seconds.
      assert walks > 4.0 and abs(still) < 0.5, "#{language}: #{walks} and #{still}"
    end
  end

  test "the arrows move the fox, and A makes it run" do
    for language <- ["erlang", "elixir"] do
      scene = started(language, code(language))
      {x0, y0} = fox(scene).pos
      Fork.input(scene, %{"keys" => ["up"]})
      Process.sleep(800)
      {x1, y1} = fox(scene).pos
      assert y1 - y0 > 2.0 and abs(x1 - x0) < 0.5, "#{language}: #{inspect({x0, y0})} to #{inspect({x1, y1})}"
      refute fox(scene).data.running
      Fork.input(scene, %{"keys" => ["right", "a"]})
      assert within(1500, fn -> fox(scene).data.running end), language
      Process.sleep(300)
      {x2, _} = fox(scene).pos
      assert x2 > x1 + 2.0
      :boids.stop_world(scene.space)
    end
  end

  test "the fox at the far side wins, B starts the next field, and a guard at the fox catches it" do
    for {language, goal, post} <- [
          {"erlang", {"Goal = 152,", "Goal = 20,"}, {"guards => [{146, 45}", "guards => [{11, 45}"}},
          {"elixir", {"goal = 152", "goal = 20"}, {"guards: [{146, 45}", "guards: [{11, 45}"}}
        ] do
      {from, to} = goal
      assert code(language) =~ from
      scene = started(language, String.replace(code(language), from, to))
      assert game(scene).field == 1 and game(scene).state == :sneaking
      Fork.input(scene, %{"keys" => ["right"]})
      assert within(5000, fn -> game(scene).state == :done end), language
      assert game(scene).message =~ "The fox crossed field 1 in"
      # The time of the world stops at the end.
      {x, _} = fox(scene).pos
      Process.sleep(300)
      assert fox(scene).pos |> elem(0) == x
      # B: the next field, with more deer and guards (and the fox at the start).
      Fork.input(scene, %{"keys" => ["b"]})
      assert within(2000, fn -> game(scene).field == 2 end), language
      assert game(scene).state == :sneaking and :boids.count(scene.space) == 32 + 3 + 1
      assert fox(scene).pos == {6.0, 45.0}
      :boids.stop_world(scene.space)

      # A guard that rests 5 from the fox sees it, hunts it and catches it.
      {from, to} = post
      assert code(language) =~ from
      scene = started(language, String.replace(code(language), from, to))
      assert within(4000, fn -> game(scene).state == :caught end), language
      assert game(scene).message =~ "A guard caught the fox."
      :boids.stop_world(scene.space)
    end
  end
end
