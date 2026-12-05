defmodule BoidsExamples.Fork.DeepReefTest do
  # The fork of Deep Reef, in Erlang and in Elixir: an edit of a weight
  # changes the fish, the keys move the predator, and the predator catches
  # a fish that is alone.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("deep-reef"))[language]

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

  defp fish(scene), do: for(%{group: :fish} = row <- :boids.snapshot(scene.space), do: row)

  for language <- ["erlang", "elixir"] do
    @language language

    test "in #{language}, an edit of the weight of evade changes the fish: the predator splits a school" do
      {from, to} =
        if @language == "erlang",
          do: {"{evade, 3.2,", "{evade, 0.0,"},
          else: {"{:evade, 3.2,", "{:evade, 0.0,"}

      assert code(@language) =~ from

      [split, still] =
        for code <- [code(@language), String.replace(code(@language), from, to)] do
          scene = started(@language, code)
          # The predator goes into the middle of the school at {20, 45}.
          school = for %{id: id, pos: pos} <- fish(scene), :boids_vec.dist(pos, {20, 45}) < 5, do: id
          assert length(school) == 10
          :ok = :boids.update(scene.space, :predator, %{pos: {20.0, 45.0}, vel: {0.0, 0.0}})
          Process.sleep(1000)
          points = for id <- school, {:ok, %{pos: pos}} <- [:boids.lookup(scene.space, id)], do: pos
          :boids.stop_world(scene.space)
          # The spread of the school: the mean distance of its fish from its center.
          center = :boids_vec.scale(Enum.reduce(points, {0.0, 0.0}, &:boids_vec.add/2), 1 / length(points))
          Enum.sum(Enum.map(points, &:boids_vec.dist(&1, center))) / length(points)
        end

      # With evade, the fish go away from the predator, each to its side.
      assert split > still + 1.5, "#{@language}: #{split} and #{still}"
    end

    test "in #{language}, the arrows move the predator, and A makes it faster" do
      scene = started(@language, code(@language))

      [swim, burst] =
        for keys <- [["left"], ["left", "a"]] do
          :ok = :boids.update(scene.space, :predator, %{pos: {150.0, 82.0}, vel: {0.0, 0.0}})
          Fork.input(scene, %{"keys" => keys})
          Process.sleep(1000)
          Fork.input(scene, %{"keys" => []})
          {:ok, %{pos: {x, y}}} = :boids.lookup(scene.space, :predator)
          assert abs(y - 82.0) < 1.0
          150.0 - x
        end

      # About 7.5 in a second, and about 14 with a burst.
      assert swim > 4.0 and burst > swim + 2.0, "#{@language}: #{swim} and #{burst}"
      assert reading(scene, "Stamina") < 100
    end

    test "in #{language}, the predator catches a fish that is alone, and the hunt ends after its time" do
      scene = started(@language, String.replace(code(@language), ~r/seconds = 90|Seconds = 90/, "\\0 - 87"))
      [alone | others] = fish(scene)
      for %{id: id} <- others, do: :boids.remove(scene.space, id)

      # The predator goes to the fish until it catches it: a fish with no
      # fish near it is caught at the first try.
      assert within(2000, fn ->
               case :boids.lookup(scene.space, alone.id) do
                 {:ok, %{pos: pos}} -> :boids.update(scene.space, :predator, %{pos: pos}) && false
                 :error -> true
               end
             end)

      assert within(1000, fn -> reading(scene, "Caught") == 1 end)
      assert reading(scene, "Misses") == 0
      assert within(3000, fn -> view(scene).message =~ "The time is over. You caught 1 fish" end)
      assert reading(scene, "Time") == 0
    end
  end
end
