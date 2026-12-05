defmodule BoidsExamples.Fork.FlockLabTest do
  # The fork of Flock Lab, in Erlang and in Elixir: an edit of the
  # strength of a block changes the sheep, the keys choose the level and
  # show the program, and a level ends with a win and its stars, or with
  # a loss when the time is up.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("flock-lab"))[language]

  # The script with edits. Each text to change is in the script one time
  # only.
  defp edit(code, edits) do
    Enum.reduce(edits, code, fn {from, to}, code ->
      assert length(String.split(code, from)) == 2, "#{inspect(from)} is not in the script one time only"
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

  # The state of the game, as the step funs give it.
  defp game(scene) do
    [{:game, game}] = :ets.lookup(scene.session.table, :game)
    game
  end

  defp sheep(scene), do: for(%{group: :sheep} = b <- :boids.snapshot(scene.space), do: b)

  # A press of keys: the keys go down, then up.
  defp press(scene, keys) do
    Fork.input(scene, %{"keys" => keys})
    Process.sleep(250)
    Fork.input(scene, %{"keys" => []})
    Process.sleep(250)
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  @blocks %{"erlang" => "program => [{flag, 3}],", "elixir" => "program: [{:flag, 3}],"}

  test "an edit of the strength of the block flag changes the walk of the sheep to the pen" do
    for language <- ["erlang", "elixir"] do
      [strong, none] =
        for code <- [
              code(language),
              edit(code(language), [{@blocks[language], String.replace(@blocks[language], "3", "0")}])
            ] do
          scene = started(language, code)
          x0 = Enum.sum(for %{pos: {x, _}} <- sheep(scene), do: x) / 8
          Process.sleep(2000)
          x1 = Enum.sum(for %{pos: {x, _}} <- sheep(scene), do: x) / 8
          :boids.stop_world(scene.space)
          x1 - x0
        end

      # With the strength 3, the sheep walk about 13 to the pen at the
      # right in 2 seconds. With the strength 0, they stay where they are.
      assert strong > 10.0 and abs(none) < 1.0, "#{language}: #{strong} and #{none}"
    end
  end

  test "the keys choose a level, start it, and show the program" do
    for language <- ["erlang", "elixir"] do
      scene = started(language, code(language))
      assert game(scene).level == 1 and length(sheep(scene)) == 8

      # Right: the chosen level is 2. Level 1 continues.
      press(scene, ["right"])
      assert game(scene).chosen == 2 and game(scene).level == 1

      assert game(scene).message =~
               "Level 2: Strong and weak. Bring all the sheep to the pen, against the wind. A: start"

      # A: level 2 starts, with its pen low at the right.
      press(scene, ["a"])
      assert game(scene).level == 2 and game(scene).attempt == 1 and length(sheep(scene)) == 8
      assert game(scene).zones == [{136, 50, 158, 84, :cool, "Pen"}]

      # Left two times, then A: level 8, with the dog.
      press(scene, ["left"])
      press(scene, ["left"])
      press(scene, ["a"])
      assert game(scene).level == 8 and game(scene).attempt == 2 and :boids.count(scene.space) == 10 + 1
      assert [%{kind: :dog}] = for(%{group: :dog, data: data} <- :boids.snapshot(scene.space), do: data)

      # A: the same level again, with new boids.
      press(scene, ["a"])
      assert game(scene).level == 8 and game(scene).attempt == 3 and :boids.count(scene.space) == 11

      # B: the program, then the goal again.
      press(scene, ["b"])
      assert game(scene).message =~ "The program of level 8: behind 3. Number of blocks: 1."
      press(scene, ["b"])
      assert game(scene).message =~ "Level 8: The dog."
      :boids.stop_world(scene.space)
    end
  end

  test "all the sheep in the pen give a win with 3 stars, and a level ends when the time is up" do
    for {language, start, time} <- [
          {"erlang", {"start => {6, 12, 30, 78}", "start => {124, 130, 38, 52}"},
           {"time => 35, good => 22,", "time => 1, good => 22,"}},
          {"elixir", {"start: {6, 12, 30, 78}", "start: {124, 130, 38, 52}"},
           {"time: 35,\n    good: 22,", "time: 1,\n    good: 22,"}}
        ] do
      # The sheep start near the pen.
      scene = started(language, edit(code(language), [start]))
      assert within(6000, fn -> game(scene).result == :won end), language
      assert game(scene).penned == 8 and game(scene).stars == 3
      assert game(scene).message =~ "3 of 3 stars."
      assert {"Stars", 3} in game(scene).readings
      # The time of the world stops at the end.
      pos = for b <- sheep(scene), do: b.pos
      Process.sleep(300)
      assert pos == for(b <- sheep(scene), do: b.pos)
      # After a win, A starts the next level.
      assert game(scene).chosen == 2 and game(scene).message =~ "A: the next level."
      press(scene, ["a"])
      assert game(scene).level == 2 and game(scene).result == :running
      :boids.stop_world(scene.space)

      # A program with one more block than the level needs: 2 stars.
      from = @blocks[language]
      more = String.replace(from, "3}]", "3}, " <> if(language == "erlang", do: "{align, 1}]", else: "{:align, 1}]"))
      scene = started(language, edit(code(language), [start, {from, more}]))
      assert within(6000, fn -> game(scene).result == :won end), language
      assert game(scene).stars == 2 and game(scene).message =~ "2 of 3 stars. Use fewer blocks."
      :boids.stop_world(scene.space)

      # The time is up before the sheep come to the pen.
      scene = started(language, edit(code(language), [time]))
      assert within(3000, fn -> game(scene).result != :running end), language
      assert game(scene).result == "Time is up. 0 of 8 sheep are in the pen."
      assert game(scene).stars == 0 and game(scene).message =~ "Change the program, then press Run."
      # A: the level again.
      press(scene, ["a"])
      assert game(scene).result == :running and game(scene).attempt == 1
      :boids.stop_world(scene.space)
    end
  end
end
