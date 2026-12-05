defmodule BoidsExamples.Fork.ExitPlanTest do
  # The fork of Exit Plan, in Erlang and in Elixir: an edit of a weight
  # changes the people, the keys and the pointer make the plan and sound
  # the alarm, and a level gives its stars.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("exit-plan"))[language]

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

  # Push a key, then release it: the game sees one press.
  defp press(scene, key) do
    Fork.input(scene, %{"keys" => [key]})
    Process.sleep(150)
    Fork.input(scene, %{"keys" => []})
    Process.sleep(100)
  end

  defp people(scene), do: for(%{group: :people} = row <- :boids.snapshot(scene.space), do: row)

  for language <- ["erlang", "elixir"] do
    @language language

    test "in #{language}, an edit of the weight of the rule of the doors changes the people: they stay in the hall" do
      {from, to} =
        if @language == "erlang",
          do: {"{ToDoor, 2.0}", "{ToDoor, 0.0}"},
          else: {"{to_door, 2.0}", "{to_door, 0.0}"}

      assert code(@language) =~ from

      [doors, none] =
        for code <- [code(@language), String.replace(code(@language), from, to)] do
          scene = started(@language, code)
          press(scene, "b")
          Process.sleep(8000)
          safe = reading(scene, "Safe")
          :boids.stop_world(scene.space)
          safe
        end

      # With the rule, people go out by the door. With no rule, no one finds it.
      assert doors >= 6 and none <= 2, "#{@language}: #{doors} and #{none}"
    end

    test "in #{language}, A puts a pillar at the pointer, an arrow puts a sign, and B sounds the alarm" do
      # The first level with one sign.
      from = if @language == "erlang", do: "signs => 0", else: "signs: 0"
      scene = started(@language, String.replace(code(@language), from, String.replace(from, "0", "1"), global: false))
      assert reading(scene, "Pillars") == "0 of 2"

      # With no pointer, A does nothing.
      press(scene, "a")
      assert reading(scene, "Pillars") == "0 of 2" and view(scene).error == nil

      Fork.input(scene, %{"point" => [80.0, 30.0]})
      press(scene, "a")
      assert within(1000, fn -> reading(scene, "Pillars") == "1 of 2" end)
      assert [%{pos: {80.0, 30.0}}] = :boids.obstacles(scene.space)
      assert [80.0, 30.0, "rock", 2.5] in view(scene).marks

      # A on the pillar removes it.
      press(scene, "a")
      assert within(1000, fn -> reading(scene, "Pillars") == "0 of 2" end)
      assert :boids.obstacles(scene.space) == []

      Fork.input(scene, %{"point" => [60.0, 20.0]})
      press(scene, "left")
      assert within(1000, fn -> reading(scene, "Signs") == "1 of 1" end)
      assert [53.0, 13.0, 67.0, 27.0, "warm", "←"] in view(scene).zones

      # Before the alarm, the people wait. After it, they walk to the door at the right.
      x = fn -> Enum.sum(for %{pos: {x, _}} <- people(scene), do: x) / length(people(scene)) end
      before = x.()
      Process.sleep(1000)
      assert abs(x.() - before) < 2.0
      press(scene, "b")
      assert within(1000, fn -> view(scene).message == "The alarm sounds. The people go out." end)
      Process.sleep(2000)
      assert x.() > before + 3.0
    end

    test "in #{language}, a level with all people out fast and safe gives 3 stars, and B starts the next level" do
      scene = started(@language, code(@language))
      assert reading(scene, "In the hall") == 36

      # Three people near the door, and the others go.
      [a, b, c | others] = people(scene)
      for %{id: id} <- others, do: :boids.remove(scene.space, id)
      for {%{id: id}, y} <- [{a, 31.0}, {b, 33.0}, {c, 35.0}], do: :boids.update(scene.space, id, %{pos: {104.0, y}})

      press(scene, "b")
      text = "3 of 3 stars. A safe and fast plan! Press B for the next level."
      assert within(5000, fn -> view(scene).message == text end)
      assert reading(scene, "Safe") == 3 and reading(scene, "In the hall") == 0 and reading(scene, "Hurt") == 0
      assert people(scene) == []

      press(scene, "b")
      assert within(1000, fn -> reading(scene, "Level") == 2 end)
      assert reading(scene, "In the hall") == 40 and length(people(scene)) == 40
      assert view(scene).message =~ "Level 2, The far door."
    end
  end
end
