defmodule BoidsExamples.Fork.DucklingLineTest do
  # The fork of Duckling Line, in Erlang and in Elixir: an edit of a
  # weight changes the ducklings, the keys move the mother, and the steps
  # of the game make the line, its breaks, the nest and the next pond.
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
  defp pos(scene, id), do: elem(:boids.lookup(scene.space, id), 1).pos

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  # The script of a language, with one duckling on the first pond.
  defp script(language) do
    code = Fork.scripts(Game.find("duckling-line"))[language]
    from = if language == "erlang", do: "ducklings => 5,", else: "ducklings: 5,"
    assert code =~ from
    String.replace(code, from, String.replace(from, "5", "1"), global: false)
  end

  # The duckling comes near the mother, behind her, and joins her line.
  defp join(scene) do
    {x, y} = pos(scene, :mother)
    :boids.update(scene.space, {:duckling, 0}, %{pos: {x - 3.0, y + 0.5}, vel: {0.0, 0.0}})
    assert within(3000, fn -> :boids.related(scene.space, {:duckling, 0}, :follows) == [:mother] end)
    :boids.update(scene.space, {:duckling, 0}, %{vel: {0.0, 0.0}})
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "#{language}: an edit of a weight changes the ducklings: with leader 0, a duckling of the line does not follow" do
      from = if @language == "erlang", do: "{leader, 2.0,", else: "{:leader, 2.0,"
      code = script(@language)
      assert code =~ from

      [follows, stays] =
        for code <- [code, String.replace(code, from, String.replace(from, "2.0", "0.0"))] do
          scene = started(@language, code)
          join(scene)
          {x0, _} = pos(scene, {:duckling, 0})
          Fork.input(scene, %{"keys" => ["right"]})
          Process.sleep(2000)
          {x1, _} = pos(scene, {:duckling, 0})
          :boids.stop_world(scene.space)
          x1 - x0
        end

      # In 2 seconds the mother swims about 11 units to the right.
      assert follows > 4.0 and abs(stays) < 1.0, "#{@language}: #{follows} and #{stays}"
    end

    test "#{language}: the keys move the mother, and A makes her hurry" do
      scene = started(@language, script(@language))

      [swim, hurry] =
        for keys <- [["right"], ["right", "a"]] do
          {x0, _} = pos(scene, :mother)
          Fork.input(scene, %{"keys" => keys})
          Process.sleep(1000)
          {x1, _} = pos(scene, :mother)
          x1 - x0
        end

      Fork.input(scene, %{"keys" => ["up"]})
      {_, y0} = pos(scene, :mother)
      Process.sleep(500)
      assert elem(pos(scene, :mother), 1) > y0 + 1.5
      assert swim > 3.5 and hurry > 1.5 * swim, "#{@language}: #{swim} and #{hurry}"
    end

    test "#{language}: a duckling joins the line, a line too slow breaks, and all the ducklings in the nest end the pond" do
      scene = started(@language, script(@language))
      assert within(1000, fn -> reading(scene, "Lost") == 1 end)
      join(scene)
      assert within(1000, fn -> reading(scene, "In the line") == 1 and reading(scene, "Lost") == 0 end)

      # The mother hurries away: after 2 seconds too far, the duckling
      # leaves the line, and the game counts a break.
      Fork.input(scene, %{"keys" => ["right", "a"]})
      assert within(10_000, fn -> reading(scene, "Breaks") == 1 end)
      Fork.input(scene, %{"keys" => []})
      assert :boids.related(scene.space, {:duckling, 0}, :follows) == []
      assert within(1000, fn -> reading(scene, "Lost") == 1 end)

      # Again in the line, then into the nest: the duckling is safe, and
      # the pond is done, with 2 stars (the line broke one time).
      join(scene)
      :boids.update(scene.space, {:duckling, 0}, %{pos: {147.0, 45.0}})
      assert within(2000, fn -> reading(scene, "Safe") == "1 of 1" end)
      assert view(scene).message =~ "All the ducklings are safe in"
      assert view(scene).message =~ "2 of 3 stars"
      assert :boids.related(scene.space, {:duckling, 0}, :follows) == []

      # B starts the next pond: its ducklings, its pike and its nest.
      Fork.input(scene, %{"keys" => ["b"]})
      assert within(2000, fn -> reading(scene, "Pond") == 2 end)
      Fork.input(scene, %{"keys" => []})
      assert reading(scene, "Safe") == "0 of 7"
      assert view(scene).zones == [[138, 62, 156, 86, "gold", "Nest"]]
      assert length(:boids.obstacles(scene.space)) == 7
      assert :boids.count(scene.space) == 1 + 7 + 1
    end
  end
end
