defmodule BoidsExamples.Fork.LastSeenTest do
  # The fork of Last Seen, in Erlang and in Elixir: an edit of a weight
  # changes the thief, the keys move the thief and steal, a witness tells
  # the police, and a level ends with an escape or a catch.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("last-seen"))[language]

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

  defp thief(scene) do
    {:ok, thief} = :boids.lookup(scene.space, :thief)
    thief
  end

  # A press of keys: the keys go down, then up.
  defp press(scene, keys) do
    Fork.input(scene, %{"keys" => keys})
    Process.sleep(200)
    Fork.input(scene, %{"keys" => []})
    Process.sleep(200)
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  test "an edit of the weight of the rule of the thief changes the thief" do
    for {language, from, to} <- [
          {"erlang", "{Legs, 1.0}]", "{Legs, 0.0}]"},
          {"elixir", "{legs, 1.0}]", "{legs, 0.0}]"}
        ] do
      [walks, still] =
        for code <- [code(language), edit(code(language), [{from, to}])] do
          scene = started(language, code)
          {x0, _} = thief(scene).pos
          Fork.input(scene, %{"keys" => ["right"]})
          Process.sleep(1500)
          {x1, _} = thief(scene).pos
          :boids.stop_world(scene.space)
          x1 - x0
        end

      # At its walk of 3.8, the thief goes about 5 in 1.5 seconds.
      assert walks > 3.0 and abs(still) < 0.5, "#{language}: #{walks} and #{still}"
    end
  end

  test "the arrows move the thief, A makes it run, B steals a purse of a stall, and B at the Coats stall gives a new coat" do
    for {language, start} <- [
          {"erlang", {"Start = {8.0, 45.0},", "Start = {38.0, 17.5},"}},
          {"elixir", {"start = {8.0, 45.0}", "start = {38.0, 17.5}"}}
        ] do
      scene = started(language, code(language))
      {x0, y0} = thief(scene).pos
      Fork.input(scene, %{"keys" => ["up"]})
      Process.sleep(800)
      {x1, y1} = thief(scene).pos
      assert y1 - y0 > 1.5 and abs(x1 - x0) < 0.5, "#{language}: #{inspect({x0, y0})} to #{inspect({x1, y1})}"
      refute thief(scene).data.running
      Fork.input(scene, %{"keys" => ["right", "a"]})
      assert within(1500, fn -> thief(scene).data.running end), language
      # B far from a purse: nothing to steal.
      press(scene, ["b"])
      assert game(scene).loot == 0
      assert game(scene).message =~ "No purse is near you."
      :boids.stop_world(scene.space)

      # The thief stops next to the stall Fish, which has a purse.
      scene = started(language, edit(code(language), [start]))
      Process.sleep(300)
      press(scene, ["b"])
      assert game(scene).loot == 1 and game(scene).theft_at > 0
      assert {"Loot", "1 of 3"} in game(scene).readings
      # The thief shows the theft to the boids that see it.
      assert within(1000, fn -> thief(scene).data.theft_at == game(scene).theft_at end)
      :boids.stop_world(scene.space)

      # B at the Coats stall: a new coat, one time only in level 1.
      {from, _} = start
      scene = started(language, edit(code(language), [{from, String.replace(from, "{8.0, 45.0}", "{80.0, 15.5}")}]))
      Process.sleep(300)
      press(scene, ["b"])
      assert game(scene).coat == :green and game(scene).changes == 0
      assert within(1000, fn -> thief(scene).data.kind == :green end)
      press(scene, ["b"])
      assert game(scene).coat == :green and game(scene).message =~ "You have no more new coats."
      :boids.stop_world(scene.space)
    end
  end

  test "a citizen that sees the thief run tells the police, and an officer gets the sighting" do
    for {language, from, to} <- [
          {"erlang", "#{"#"}{citizens => 34,", "#{"#"}{citizens => 90,"},
          {"elixir", "citizens: 34,", "citizens: 90,"}
        ] do
      scene = started(language, edit(code(language), [{from, to}]))
      Fork.input(scene, %{"keys" => ["right", "a"]})
      assert within(9000, fn -> game(scene).sightings != [] end), language
      [{_id, {x, y}, :red, _time} | _] = game(scene).sightings
      assert {:red, _} = game(scene).wanted
      assert game(scene).message =~ "The police look for a red coat."
      # The radio gives the sighting to one officer, and the page marks it.
      assert [[_ | _]] = Map.values(game(scene).radio)
      assert within(1500, fn -> Enum.any?(game(scene).marks, &match?({^x, ^y, :warm, _}, &1)) end)
      :boids.stop_world(scene.space)
    end
  end

  test "the thief in a gate with the loot escapes, B starts the next level, and an officer catches the thief" do
    for {language, need, post} <- [
          {"erlang", {"need => 3,", "need => 0,"},
           {"officers => [{120, 45}, {60, 10}, {100, 80}],", "officers => [{20, 45}],"}},
          {"elixir", {"need: 3,", "need: 0,"}, {"officers: [{120, 45}, {60, 10}, {100, 80}],", "officers: [{20, 45}],"}}
        ] do
      scene = started(language, edit(code(language), [need]))
      Fork.input(scene, %{"keys" => ["left"]})
      assert within(3000, fn -> game(scene).state == :escaped end), language
      assert game(scene).message =~ "You escaped in"
      # The time of the world stops at the end.
      pos = thief(scene).pos
      Process.sleep(300)
      assert thief(scene).pos == pos
      # B: the next level, with its citizens and officers.
      press(scene, ["b"])
      assert within(2000, fn -> game(scene).level == 2 end), language
      assert game(scene).state == :sneaking and :boids.count(scene.space) == 30 + 4 + 1
      assert thief(scene).pos == {8.0, 45.0}
      :boids.stop_world(scene.space)

      # An officer near the start sees the thief run, chases it and
      # catches it.
      scene = started(language, edit(code(language), [post]))
      Fork.input(scene, %{"keys" => ["right", "a"]})
      assert within(5000, fn -> game(scene).state == :caught end), language
      assert game(scene).message =~ "An officer caught you."
      :boids.stop_world(scene.space)
    end
  end
end
