defmodule BoidsExamples.Fork.RockPatrolTest do
  # The fork of Rock Patrol, in Erlang and in Elixir: an edit of a weight
  # changes the ship, the keys turn and push the ship, a shot gives
  # points, and the last hit on the shield blows up the ship.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("rock-patrol"))[language]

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

  defp ship(scene) do
    {:ok, ship} = :boids.lookup(scene.space, :ship)
    ship
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "in #{language}, an edit of the weight of the engine changes the ship: it does not move" do
      from = if @language == "erlang", do: "{Engine, 1.0}", else: "{engine, 1.0}"
      assert code(@language) =~ from

      [moves, still] =
        for code <- [code(@language), String.replace(code(@language), from, String.replace(from, "1.0", "0.0"))] do
          scene = started(@language, code)
          start = ship(scene).pos
          Fork.input(scene, %{"keys" => ["up"]})
          Process.sleep(1500)
          later = ship(scene).pos
          :boids.stop_world(scene.space)
          :boids_vec.dist(start, later)
        end

      # In 1.5 seconds with the thrust of 32, the ship goes about 27.
      assert moves > 8.0 and still < 1.0, "#{@language}: #{moves} and #{still}"
    end

    test "in #{language}, the keys left and right turn the ship, and up pushes it to its direction" do
      scene = started(@language, code(@language))
      assert ship(scene).data.angle == 0.0
      Fork.input(scene, %{"keys" => ["left"]})
      assert within(1000, fn -> ship(scene).data.angle > 0.8 end)
      Fork.input(scene, %{"keys" => ["right"]})
      assert within(1000, fn -> ship(scene).data.angle < 0.3 end)
      Fork.input(scene, %{"keys" => []})
      Process.sleep(100)
      %{pos: start, data: %{angle: angle}} = ship(scene)
      Fork.input(scene, %{"keys" => ["up"]})
      Process.sleep(800)
      Fork.input(scene, %{"keys" => []})
      move = :boids_vec.sub(ship(scene).pos, start)
      assert :boids_vec.norm(move) > 3.0
      assert :boids_vec.dot(move, {:math.cos(angle), :math.sin(angle)}) > 0.9 * :boids_vec.norm(move)
    end

    test "in #{language}, a shot that hits a rock gives points to the score" do
      scene = started(@language, code(@language))
      assert reading(scene, "Score") == 0
      Fork.input(scene, %{"keys" => ["a"]})
      assert within(3000, fn -> group(scene, :shots) != [] end)
      assert within(4000, fn -> reading(scene, "Score") >= 10 end)
      assert reading(scene, "Best") >= reading(scene, "Score")
    end

    test "in #{language}, the last hit on the shield blows up the ship, and a new ship comes after 3 seconds" do
      {from, to} =
        if @language == "erlang",
          do: {"shield => 3, safe => 3.0,", "shield => 1, safe => 0.0,"},
          else: {"shield: 3,\n    safe: 3.0,", "shield: 1,\n    safe: 0.0,"}

      assert code(@language) =~ from
      scene = started(@language, String.replace(code(@language), from, to))
      assert reading(scene, "Shield") == 1
      [%{id: rock} | _] = group(scene, :rocks)
      :ok = :boids.update(scene.space, rock, %{pos: ship(scene).pos})
      assert within(1000, fn -> reading(scene, "Ships lost") == 1 end)
      assert reading(scene, "Shield") == 0 and view(scene).message =~ "blew up"
      # The ship goes into the group wreck at its next decide.
      assert within(500, fn -> group(scene, :pieces) != [] and ship(scene).group == :wreck end)
      assert within(4000, fn -> ship(scene).group == :ship end)
      assert reading(scene, "Shield") == 3 and reading(scene, "Score") == 0
    end
  end
end
