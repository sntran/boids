defmodule BoidsExamples.Fork.AntTrailTest do
  # The fork of Ant Trail, in Erlang and in Elixir: an edit of a weight
  # changes the ants, the keys and the pointer put food and rocks and
  # send rain, and the steps of the game give the food, keep the scent
  # and count the food at the nest.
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
  defp reading(scene, label), do: Enum.find_value(view(scene).readings || [], fn [l, v] -> if l == label, do: v end)
  defp message(scene), do: view(scene).message || ""
  defp marks(scene, color), do: Enum.filter(view(scene).marks, fn [_, _, c, _] -> c == color end)

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp script(language), do: Fork.scripts(Game.find("ant-trail"))[language]
  defp put(scene, id, pos), do: :boids.update(scene.space, id, %{pos: pos, vel: {0.0, 0.0}})
  defp ant(scene, id), do: Enum.find(:boids.snapshot(scene.space), &(&1.id == id))
  defp press(scene, keys), do: Fork.input(scene, %{"keys" => keys})

  for language <- ["erlang", "elixir"] do
    @language language

    test "#{language}: an edit of a weight changes the ants: with to food 0, the ants do not go to the food that they see" do
      from = if @language == "erlang", do: "{ToFood, 3.0}", else: "{to_food, 3.0}"
      code = script(@language)
      assert code =~ from

      [goes, stays] =
        for code <- [code, String.replace(code, from, String.replace(from, "3.0", "0.0"))] do
          scene = started(@language, code)
          assert within(1000, fn -> reading(scene, "Food left") == 80 end)

          # Six ants on a circle of 7 units round the pile at {55, 62}: the
          # ants see the pile (at 8 or nearer). After 0.8 second, the mean
          # distance of the ants to the pile. (Later, an ant with food
          # leaves scent near the pile, and the other ants follow it.)
          ids = for {%{id: id}, k} <- Enum.with_index(Enum.take(:boids.snapshot(scene.space), 6)), do: {id, k}

          for {id, k} <- ids,
              do: put(scene, id, {55 + 7 * :math.cos(k * :math.pi() / 3), 62 + 7 * :math.sin(k * :math.pi() / 3)})

          Process.sleep(800)
          mean = Enum.sum(for {id, _} <- ids, do: :boids_vec.dist(ant(scene, id).pos, {55.0, 62.0})) / 6
          :boids.stop_world(scene.space)
          mean
        end

      assert goes < 3.0 and stays > 4.5, "#{@language}: #{goes} and #{stays}"
    end

    test "#{language}: A puts food at the pointer, B puts a rock on it, and an arrow sends rain" do
      scene = started(@language, script(@language))
      assert within(1000, fn -> reading(scene, "Food left") == 80 end)

      Fork.input(scene, %{"point" => [100.0, 30.0]})
      press(scene, ["a"])
      assert within(1000, fn -> reading(scene, "Food left") == 120 end)
      assert [100.0, 30.0, "leaf", 3.0] in marks(scene, "leaf")
      press(scene, [])

      # A rock on the pile: the food under it goes.
      Fork.input(scene, %{"point" => [100.0, 31.0]})
      press(scene, ["b"])
      assert within(1000, fn -> reading(scene, "Food left") == 80 end)
      assert [%{pos: {100.0, 31.0}}] = :boids.obstacles(scene.space)
      press(scene, [])

      press(scene, ["up"])
      assert within(1000, fn -> message(scene) == "The rain washed the scent away." end)
    end

    test "#{language}: an ant takes a piece of food, leaves scent on its way home, and the rain washes the scent away" do
      scene = started(@language, script(@language))
      assert within(1000, fn -> reading(scene, "Food left") == 80 end)

      # An ant at the pile asks for a piece, and the game gives it.
      [%{id: id} | _] = :boids.snapshot(scene.space)
      put(scene, id, {55.0, 62.0})
      assert within(1000, fn -> ant(scene, id).data.mode == :carry end)
      assert within(1000, fn -> reading(scene, "Food left") == 79 and reading(scene, "With food") >= 1 end)

      # On its way home, it marks the ground.
      assert within(3000, fn -> length(marks(scene, "plum")) >= 10 end)
      assert within(10_000, fn -> reading(scene, "Home") >= 1 end)
      assert reading(scene, "Trip") =~ ~r/^\d+ units$/

      press(scene, ["left"])
      assert within(1000, fn -> marks(scene, "plum") == [] end)
      assert message(scene) == "The rain washed the scent away."
    end
  end
end
