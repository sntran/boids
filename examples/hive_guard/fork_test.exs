defmodule BoidsExamples.Fork.HiveGuardTest do
  # The fork of Hive Guard, in Erlang and in Elixir: an edit of a weight
  # changes the beetles, the keys place the bees, a bee stings a beetle,
  # and a beetle at the hive takes its last life.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # The script, with the first wave after 0.2 second, not 8 seconds.
  defp code(language) do
    code = Fork.scripts(Game.find("hive-guard"))[language]
    from = if language == "erlang", do: "countdown => 8.0, wave => 0", else: "countdown: 8.0,"
    assert code =~ from
    String.replace(code, from, String.replace(from, "8.0", "0.2"))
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

  defp group(scene, group), do: for(%{group: ^group} = row <- :boids.snapshot(scene.space), do: row)

  # The distance from a point to the path of the beetles.
  defp off_path({x, y}) do
    path = [{0, 72}, {40, 72}, {40, 22}, {85, 22}, {85, 70}, {125, 70}, {125, 40}, {150, 40}]

    path
    |> Enum.zip(tl(path))
    |> Enum.map(fn {{x1, y1}, {x2, y2}} ->
      {cx, cy} = {min(max(x, min(x1, x2)), max(x1, x2)), min(max(y, min(y1, y2)), max(y1, y2))}
      :boids_vec.dist({x, y}, {cx, cy})
    end)
    |> Enum.min()
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "in #{language}, an edit of the weight of follow changes the beetles: they leave the path" do
      {from, to} =
        if @language == "erlang",
          do: {"{follow, 2.0,", "{follow, 0.0,"},
          else: {"{:follow, 2.0,", "{:follow, 0.0,"}

      assert code(@language) =~ from

      [path, straight] =
        for code <- [code(@language), String.replace(code(@language), from, to)] do
          scene = started(@language, code)
          # No bee: the beetles walk with no sting. The first beetle goes
          # just before the first bend of the path, (40, 72).
          for %{id: id} <- group(scene, :guards), do: :boids.remove(scene.space, id)
          assert within(2000, fn -> group(scene, :beetles) != [] end)
          [%{id: id} | _] = group(scene, :beetles)
          :ok = :boids.update(scene.space, id, %{pos: {36.0, 72.0}, vel: {8.5, 0.0}})
          Process.sleep(2500)
          {:ok, %{pos: pos}} = :boids.lookup(scene.space, id)
          :boids.stop_world(scene.space)
          off_path(pos)
        end

      assert path < 4.0 and straight > 7.0, "#{@language}: #{path} and #{straight}"
    end

    test "in #{language}, A and B at the pointer place a scout and a soldier for their nectar" do
      scene = started(@language, code(@language))
      assert reading(scene, "Nectar") == 80

      for {key, point, kind, nectar} <- [{"a", [60.0, 30.0], :scouts, 55}, {"b", [100.0, 60.0], :soldiers, 5}] do
        Fork.input(scene, %{"point" => point})
        Fork.input(scene, %{"keys" => [key]})
        assert within(1000, fn -> reading(scene, "Nectar") == nectar end)
        Fork.input(scene, %{"keys" => []})

        assert Enum.any?(
                 group(scene, :guards),
                 &(&1.data.kind == kind and :boids_vec.dist(&1.pos, List.to_tuple(point)) < 3)
               )
      end

      # A third bee needs more nectar.
      Fork.input(scene, %{"point" => [80.0, 40.0]})
      Fork.input(scene, %{"keys" => ["a"]})
      Process.sleep(300)
      assert reading(scene, "Nectar") == 5 and length(group(scene, :guards)) == 3
    end

    test "in #{language}, a bee stings a beetle for nectar, and a beetle at the hive takes its last life" do
      code = String.replace(code(@language), ~r/lives => 10|lives: 10/, "\\0 - 9")
      scene = started(@language, code)

      # The free scout at the first bend stings the beetles: a killed
      # beetle gives 4 nectar. The scout is at its post at once.
      for %{id: id} <- group(scene, :guards), do: :boids.update(scene.space, id, %{pos: {44.0, 66.0}})
      assert within(12_000, fn -> reading(scene, "Nectar") > 80 end)
      assert reading(scene, "Hive") == 1

      [beetle | _] = group(scene, :beetles)
      :ok = :boids.update(scene.space, beetle.id, %{pos: {150.0, 40.0}})
      assert within(1000, fn -> view(scene).message == "The hive fell. It stopped 0 waves." end)
      assert reading(scene, "Hive") == 0
      assert within(1000, fn -> group(scene, :beetles) == [] end)
    end
  end
end
