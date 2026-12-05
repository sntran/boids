defmodule BoidsExamples.Fork.CrabCrossingTest do
  # The fork of Crab Crossing, in Erlang and in Elixir: an edit of a
  # weight changes the crabs of the computer, the keys move your crab in
  # the race, a fast fish sends a crab back to the beach, and the first
  # crab on the rocks wins the round.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # The script with a count of `count` seconds, not 3, and with each edit
  # `{from, to}`: each text must be in the script.
  defp code(language, count, edits \\ []) do
    first =
      if language == "erlang",
        do: {"CountTime = 3.0", "CountTime = #{count}"},
        else: {"count_time = 3.0", "count_time = #{count}"}

    Enum.reduce([first | edits], Fork.scripts(Game.find("crab-crossing"))[language], fn {from, to}, code ->
      assert code =~ from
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

  defp view(scene), do: Warden.read(scene.session.table)

  # A reading of the game, after the first step of the game.
  defp reading(scene, label) do
    assert within(2000, fn -> view(scene).readings != [] end)
    Enum.find_value(view(scene).readings, fn [name, value] -> if name == label, do: value end)
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp pos(scene, id) do
    {:ok, %{pos: pos}} = :boids.lookup(scene.space, id)
    pos
  end

  # True when the race runs, in 2 seconds at most (no message before the
  # first step of the game).
  defp racing(scene), do: within(2000, fn -> (view(scene).message || "") =~ "Go!" end)

  for language <- ["erlang", "elixir"] do
    @language language

    test "in #{language}, an edit of the weight of the legs changes the crabs of the computer: they do not move" do
      from = if @language == "erlang", do: "{Legs, 1.0}", else: "{legs, 1.0}"

      [walk, still] =
        for edits <- [[], [{from, String.replace(from, "1.0", "0.0")}]] do
          scene = started(@language, code(@language, 0.2, edits))
          assert racing(scene)
          Process.sleep(1500)
          far = Enum.max(for n <- [2, 3], do: elem(pos(scene, {:crab, n}), 0)) - 9.0
          :boids.stop_world(scene.space)
          far
        end

      # In 1.5 seconds at its speed of 7, a crab of the computer goes about
      # 10, or less when it waits for a fast school.
      assert walk > 3.0 and still < 1.0, "#{@language}: #{walk} and #{still}"
    end

    test "in #{language}, the keys move your crab in the race, and not in the count" do
      scene = started(@language, code(@language, 1.0))
      Fork.input(scene, %{"keys" => ["right", "up"]})
      Process.sleep(500)
      assert pos(scene, {:crab, 1}) == {9.0, 6.0}
      assert racing(scene)
      Process.sleep(500)
      {x, y} = pos(scene, {:crab, 1})
      assert x > 11.0 and y > 8.0
      Fork.input(scene, %{"keys" => ["left"]})
      assert within(1000, fn -> elem(pos(scene, {:crab, 1}), 0) < x end)
    end

    test "in #{language}, a fast fish that touches your crab sends it back to the beach" do
      scene = started(@language, code(@language, 0.2))
      assert racing(scene)
      [%{pos: {x, y}} | _] = for %{data: %{kind: :fast}} = fish <- :boids.snapshot(scene.space), do: fish
      :ok = :boids.update(scene.space, {:crab, 1}, %{pos: {x, y}})
      assert within(1000, fn -> reading(scene, "Hits") == 1 end)
      assert {9.0, _} = pos(scene, {:crab, 1})
      assert view(scene).message =~ "sent you back"
    end

    test "in #{language}, the first crab on the rocks wins the round, and a new round starts after the pause" do
      pause = if @language == "erlang", do: {"Pause = 5.0", "Pause = 1.0"}, else: {"pause = 5.0", "pause = 1.0"}
      scene = started(@language, code(@language, 1.0, [pause]))
      # In the count, your crab goes just before the rocks.
      :ok = :boids.update(scene.space, {:crab, 1}, %{pos: {139.5, 6.0}})
      Fork.input(scene, %{"keys" => ["right"]})
      assert within(2500, fn -> reading(scene, "Your wins") == 1 end)
      assert view(scene).message =~ "You win round 1"
      assert reading(scene, "Computer wins") == 0
      Fork.input(scene, %{"keys" => []})
      assert within(2000, fn -> reading(scene, "Round") == 2 end)
      assert within(500, fn -> pos(scene, {:crab, 1}) == {9.0, 6.0} end)
    end
  end
end
