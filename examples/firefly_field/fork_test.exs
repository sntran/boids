defmodule BoidsExamples.Fork.FireflyFieldTest do
  # The fork of Firefly Field, in Erlang and in Elixir: an edit of a
  # weight changes the fireflies, the keys move the lantern, and the steps
  # of the game count the flashes of the field, end a level, and make the
  # dawn.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # Start a fork in a process of its own, as the socket of a page does.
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
  defp reading(scene, label), do: Enum.find_value(view(scene).readings, fn [l, v] -> if l == label, do: v end)

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  # The lantern: the first mark of the game.
  defp lantern(scene) do
    assert within(1000, fn -> view(scene).marks != [] end)
    [[x, y, "gold", _] | _] = view(scene).marks
    {x, y}
  end

  defp center(scene) do
    rows = :boids.snapshot(scene.space)
    :boids_vec.scale(Enum.reduce(rows, {0.0, 0.0}, &:boids_vec.add(&1.pos, &2)), 1 / length(rows))
  end

  defp script(language), do: Fork.scripts(Game.find("firefly-field"))[language]

  defp edit(code, from, to) do
    assert code =~ from
    String.replace(code, from, to)
  end

  for language <- ["erlang", "elixir"] do
    @language language
    @lantern if language == "erlang", do: "{Lantern, 1.6}", else: "{lantern, 1.6}"

    test "#{language}: an edit of a weight changes the fireflies: with lantern 0, they do not follow the lantern" do
      still = edit(script(@language), @lantern, String.replace(@lantern, "1.6", "0.0"))

      # Four fields at one time: one with the lantern, and three with no
      # lantern.
      tasks =
        for code <- [script(@language), still, still, still] do
          scene = started(@language, code)
          # All the fireflies come into the light of the lantern.
          {x, y} = lantern(scene)

          for {%{id: id}, n} <- Enum.with_index(:boids.snapshot(scene.space)) do
            :boids.update(scene.space, id, %{pos: {x + rem(n, 4) * 1.5 - 2, y + div(n, 4) * 1.5 - 2}, vel: {0.0, 0.0}})
          end

          Task.async(fn ->
            Process.sleep(300)
            Fork.input(scene, %{"keys" => [if(x > 80, do: "left", else: "right")]})
            Process.sleep(10_000)
            # The distance from the fireflies to the lantern, as a part of
            # the distance that the lantern went.
            lantern = lantern(scene)
            far = :boids_vec.dist(center(scene), lantern) / :boids_vec.dist({x, y}, lantern)
            :boids.stop_world(scene.space)
            far
          end)
        end

      [follow | others] = Task.await_many(tasks, 20_000)
      stay = Enum.sum(others) / 3

      # In 10 seconds the lantern goes about 50 units. The fireflies that
      # follow it stay in its light, 0.31 to 0.36 of that distance from it
      # (16 to 18 units). The others stay behind, but not at one distance:
      # in the light, the home of a firefly goes with it, so a group that
      # wanders in the direction of the lantern goes with it until the
      # light leaves it (0.53 to 1.21 of that distance). So the test takes
      # the mean of three fields. In 6 seconds the two distances were too
      # near: a group 15.7 away failed in CI.
      assert follow < 0.45 and stay > follow + 0.1, "#{@language}: #{follow} and #{stay}"
    end

    test "#{language}: the arrows move the lantern, A makes it fast, and a new point of the pointer takes it there" do
      scene = started(@language, script(@language))

      [slow, fast] =
        for keys <- [["up"], ["down", "a"]] do
          {_, y0} = lantern(scene)
          Fork.input(scene, %{"keys" => keys})
          Process.sleep(1000)
          {_, y1} = lantern(scene)
          abs(y1 - y0)
        end

      Fork.input(scene, %{"keys" => []})
      assert slow > 3.5 and fast > 2 * slow, "#{@language}: #{slow} and #{fast}"
      {x, y} = lantern(scene)
      Fork.input(scene, %{"point" => [x + 4, y]})
      assert within(2000, fn -> lantern(scene) == {x + 4, y} end)
    end

    test "#{language}: fireflies with the same clock flash together, and three flashes of all end the level" do
      code =
        if @language == "erlang",
          do:
            edit(
              script(@language),
              "clock => rand:uniform(), period => 2.0 * F * (0.97 + rand:uniform() * 0.06),",
              "clock => 0.5, period => 2.0,"
            ),
          else:
            script(@language)
            |> edit("clock: :rand.uniform(),", "clock: 0.5,")
            |> edit("period: 2.0 * f * (0.97 + :rand.uniform() * 0.06),", "period: 2.0,")

      scene = started(@language, code)

      assert within(10_000, fn ->
               (view(scene).message || "") =~ "All 12 fireflies flashed together, three times in a row"
             end)

      assert reading(scene, "Last flash") == "12 of 12" and reading(scene, "Best") == "12 of 12"

      # B starts the next level: three groups.
      Fork.input(scene, %{"keys" => ["b"]})
      assert within(2000, fn -> reading(scene, "Level") == 2 end)
      Fork.input(scene, %{"keys" => []})
      assert reading(scene, "Groups") == 3 and :boids.count(scene.space) == 18
    end

    test "#{language}: at the dawn the night ends, and B tries the same level again" do
      dawn = if @language == "erlang", do: "dawn => 90,", else: "dawn: 90,"
      scene = started(@language, edit(script(@language), dawn, String.replace(dawn, "90", "3")))
      assert within(2000, fn -> reading(scene, "Dawn in") in ["3 s", "2 s"] end)
      assert within(4000, fn -> (view(scene).message || "") =~ "The dawn came." end)
      assert reading(scene, "Dawn in") == "0 s"
      Fork.input(scene, %{"keys" => ["b"]})
      assert within(2000, fn -> reading(scene, "Dawn in") == "3 s" end)
      Fork.input(scene, %{"keys" => []})
      assert reading(scene, "Level") == 1 and view(scene).message =~ "Level 1 of 5"
    end
  end
end
