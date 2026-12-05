defmodule BoidsExamples.Fork.ArkArenaTest do
  # The fork of Ark Arena, in Erlang and in Elixir: an edit of a weight
  # changes the boids, the left stick (the keys W, A, S and D) moves the
  # rover, a shake sends a shockwave, and the steps of the game give a win
  # and a loss.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  # The edits of the scripts: a text, and the text that replaces it.
  @edits %{
    "erlang" => %{
      pursue:
        {~S"(grunts) -> [{pursue, 3.0, #{target => {boid, rover}}}",
         ~S"(grunts) -> [{pursue, 0.0, #{target => {boid, rover}}}"},
      plan: {"Plan = [{[{grunts, 4}, {grunts, 4}, {grunts, 5}], 5},", "Plan = [{[{grunts, 1}], 0}], _ = [{[], 5},"},
      weak: {"hull => 3, blasts => 3, safe => 2.0", "hull => 1, blasts => 3, safe => 0.0"}
    },
    "elixir" => %{
      pursue: {":grunts ->\n    [\n      {:pursue, 3.0,", ":grunts ->\n    [\n      {:pursue, 0.0,"},
      plan: {"plan = [\n  {[grunts: 4, grunts: 4, grunts: 5], 5},", "plan = [{[grunts: 1], 0}]\n_ = [\n  {[], 5},"},
      weak: {"hull: 3,\n    blasts: 3,\n    safe: 2.0,", "hull: 1,\n    blasts: 3,\n    safe: 0.0,"}
    }
  }

  defp script(language), do: Fork.scripts(Game.find("ark-arena"))[language]

  defp edit(language, name) do
    {from, to} = @edits[language][name]
    code = script(language)
    assert code =~ from, "#{language}: #{name}"
    String.replace(code, from, to)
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

  defp game(scene) do
    [{:game, game}] = :ets.lookup(scene.session.table, :game)
    game
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp boid(scene, id) do
    {:ok, boid} = :boids.lookup(scene.space, id)
    boid
  end

  defp group(scene, name), do: for(%{group: ^name, id: id} <- :boids.snapshot(scene.space), do: id)

  # The values of the sticks, as the page sends them: [x, y, down].
  defp sticks(left, right) do
    %{"sense" => %{"sticks" => [left, right], "device" => "computer", "motion" => "wait"}}
  end

  # The grunts of the first pack, at places near each other, with no speed.
  defp place(scene, grunts, {x, y}) do
    spots = [{-2.0, -2.0}, {2.0, -2.0}, {-2.0, 2.0}, {2.0, 2.0}]

    for {id, {dx, dy}} <- Enum.zip(grunts, spots),
        do: :ok = :boids.update(scene.space, id, %{pos: {x + dx, y + dy}, vel: {0.0, 0.0}})
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "an edit of a weight changes the boids: grunts with pursue 0 do not go to the rover, in #{language}" do
      [goes, stays] =
        for code <- [script(@language), edit(@language, :pursue)] do
          scene = started(@language, code)
          assert within(5000, fn -> length(group(scene, :grunts)) == 4 end)
          # No goat, so the grunts have no other target.
          for id <- group(scene, :goats), do: :ok = :boids.remove(scene.space, id)
          grunts = group(scene, :grunts)
          :ok = :boids.update(scene.space, :rover, %{pos: {120.0, 45.0}})
          place(scene, grunts, {40.0, 45.0})

          far = fn ->
            Enum.sum(for id <- grunts, do: :boids_vec.dist(boid(scene, id).pos, boid(scene, :rover).pos)) / 4
          end

          start = far.()
          Process.sleep(1500)
          later = far.()
          :boids.stop_world(scene.space)
          start - later
        end

      # In 1.5 seconds at a speed of 10, a grunt that hunts the rover comes
      # about 10 nearer. With pursue 0, cohesion and separation move it a
      # little only.
      assert goes > 6.0 and abs(stays) < 2.0, "#{@language}: #{goes} and #{stays}"
    end

    test "the left stick (the key W) moves the rover up, and it stops when the stick is at rest, in #{language}" do
      scene = started(@language, script(@language))
      %{pos: {x0, y0}} = boid(scene, :rover)
      Fork.input(scene, sticks([0.0, -1.0, false], [0.0, 0.0, false]))
      Process.sleep(1000)
      %{pos: {x1, y1}} = boid(scene, :rover)
      Fork.input(scene, sticks([0.0, 0.0, false], [0.0, 0.0, false]))
      Process.sleep(500)
      %{pos: {_, y2}, vel: {vx, vy}} = boid(scene, :rover)
      # Up at 20 in a second: the rover goes about 18 in the first second.
      assert y0 - y1 > 12.0 and abs(x1 - x0) < 1.0, "#{inspect({x0, y0})} to #{inspect({x1, y1})}"
      assert abs(y2 - y1) < 6.0 and abs(vx) + abs(vy) < 1.0
    end

    test "a shake of the page sends a shockwave, and the shockwave breaks the grunts near the rover, in #{language}" do
      scene = started(@language, script(@language))
      assert within(5000, fn -> length(group(scene, :grunts)) == 4 end)
      place(scene, group(scene, :grunts), {80.0, 35.0})

      Fork.input(
        scene,
        Map.put(sticks([0.0, 0.0, false], [0.0, 0.0, false]), "events", [%{"kind" => "shake", "strength" => 0.5}])
      )

      assert within(1000, fn -> group(scene, :shockwaves) != [] end)
      # A shake of the strength 0.5 gives a ring with a radius of 20; the
      # grunts are 10 to 14 from the rover.
      assert within(2000, fn -> game(scene).kills == 4 end)
      assert %{blasts: 2, score: 40, readings: readings} = game(scene)
      assert {"Shockwaves", 2} in readings and {"Score", 40} in readings
      assert within(1500, fn -> group(scene, :shockwaves) == [] end)
    end

    test "the steps of the game: no horde is left after the last wave, and you win, in #{language}" do
      scene = started(@language, edit(@language, :plan))
      assert group(scene, :goats) == []
      assert within(5000, fn -> length(group(scene, :grunts)) == 1 end)
      assert %{phase: :play, wave: 1, queue: []} = game(scene)
      [id] = group(scene, :grunts)
      :ok = :boids.remove(scene.space, id)
      assert within(2000, fn -> game(scene).phase == :won end)

      assert %{
               message: "You won: the arena is clear after all the waves. Score 0, with 0 goats saved.",
               readings: readings
             } = game(scene)

      assert {"Wave", "1 of 1"} in readings
    end

    test "the steps of the game: a grunt touches the rover with its last hull, and you lose, in #{language}" do
      scene = started(@language, edit(@language, :weak))
      assert within(5000, fn -> length(group(scene, :grunts)) == 4 end)
      [id | _] = group(scene, :grunts)
      %{pos: {x, y}} = boid(scene, :rover)
      :ok = :boids.update(scene.space, id, %{pos: {x + 1.0, y}, vel: {0.0, 0.0}})
      assert within(2000, fn -> game(scene).phase == :lost end)
      assert %{hull: 0, message: "The hordes broke your rover in wave 1 of 6." <> _, readings: readings} = game(scene)
      assert {"Hull", 0} in readings
      # The world stops.
      %{pos: p} = boid(scene, :rover)
      Process.sleep(300)
      assert boid(scene, :rover).pos == p
    end
  end
end
