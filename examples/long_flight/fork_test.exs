defmodule BoidsExamples.Fork.LongFlightTest do
  # The fork of Long Flight, in Erlang and in Elixir: an edit of a weight
  # changes the flock, the keys take a card and fly to the next land, and
  # a land ends with safe birds (a card) or with no bird (the run is over).
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("long-flight"))[language]

  # The script with one edit. The text to change is in the script one
  # time only.
  defp edit(code, from, to) do
    assert length(String.split(code, from)) == 2, "#{inspect(from)} is not in the script one time only"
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

  # The state of the game, as the step funs give it.
  defp game(scene) do
    [{:game, game}] = :ets.lookup(scene.session.table, :game)
    game
  end

  defp birds(scene), do: for(%{group: :birds} = b <- :boids.snapshot(scene.space), do: b)

  # A press of keys: the keys go down, then up.
  defp press(scene, keys) do
    Fork.input(scene, %{"keys" => keys})
    Process.sleep(250)
    Fork.input(scene, %{"keys" => []})
    Process.sleep(250)
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  test "an edit of the weight of the rule to the exit changes the speed of the flock" do
    for {language, from, to} <- [
          {"erlang", "rules => [{flow, 1.0,", "rules => [{flow, 0.0,"},
          {"elixir", "    {:flow, 1.0,", "    {:flow, 0.0,"}
        ] do
      # The means of three flocks at one time: with no force to the exit,
      # each flock takes a direction of its own.
      [fast, slow] =
        for code <- [code(language), edit(code(language), from, to)] do
          tasks =
            for _ <- 1..3 do
              scene = started(language, code)

              Task.async(fn ->
                Process.sleep(1500)
                speeds = for %{vel: {vx, _}} <- birds(scene), do: vx
                # The site has a limit of the scenes at one time.
                :ok = Scene.stop(scene)
                Enum.sum(speeds) / length(speeds)
              end)
            end

          Enum.sum(Task.await_many(tasks)) / 3
        end

      # The birds start at 5 to the exit. With the rule to the exit, they
      # fly to the exit at about 7. With no force to the exit, at about 5.
      assert fast > 6.0 and fast - slow > 1.0, "#{language}: #{fast} and #{slow}"
    end
  end

  test "the keys take one card, put the last rule first, and fly to the next land" do
    for {language, from, to} <- [{"erlang", "Exit = 150,", "Exit = 30,"}, {"elixir", "exit = 150", "exit = 30"}] do
      scene = started(language, edit(code(language), from, to))
      assert game(scene).phase == :flying and game(scene).land == 1
      # All the birds come to the exit near the start: the land is done.
      assert within(6000, fn -> game(scene).phase == :choosing end), language
      assert game(scene).safe == 30 and game(scene).lost == 0
      assert game(scene).message =~ "Land 1 is done: 30 birds are safe"
      assert :boids.count(scene.space) == 0

      # The deck has no rule for the rocks: the offer has that card.
      titles = for {title, _} <- game(scene).offer, do: title
      assert length(titles) == 3 and "Avoid the rocks" in titles
      k = Enum.find_index(titles, &(&1 == "Avoid the rocks")) + 1
      press(scene, [Enum.at(["left", "up", "right"], k - 1)])
      assert game(scene).picked == k

      assert [:flow, :separation, :alignment, :cohesion, :avoid] ==
               for({name, _, _} <- game(scene).deck.rules, do: name)

      # One card for each land only.
      press(scene, [Enum.at(["left", "up", "right"], rem(k, 3))])
      assert length(game(scene).deck.rules) == 5 and game(scene).picked == k

      # B: the last rule goes first. A: the next land, with the safe birds.
      press(scene, ["b"])

      assert [:avoid, :flow, :separation, :alignment, :cohesion] ==
               for({name, _, _} <- game(scene).deck.rules, do: name)

      press(scene, ["a"])
      assert game(scene).phase == :flying and game(scene).land == 2 and game(scene).alive == 30
      assert game(scene).message =~ "The rules, the first first: avoid, flow"
      assert length(birds(scene)) == 30 and :boids.count(scene.space) == 30 + 2
      :boids.stop_world(scene.space)
    end
  end

  test "after the time of a land, the birds that stay are lost, and A starts the run again" do
    for {language, from, to} <- [{"erlang", "Time = 90.0,", "Time = 1.0,"}, {"elixir", "time = 90.0", "time = 1.0"}] do
      scene = started(language, edit(code(language), from, to))
      assert within(4000, fn -> game(scene).phase == :over end), language
      assert game(scene).lost == 30 and game(scene).safe == 0
      assert game(scene).message =~ "The run is over in land 1"
      # The hawks go at the end of the land.
      assert :boids.count(scene.space) == 0
      assert game(scene).readings == [{"Land", 1}, {"Birds", 0}, {"Safe", 0}, {"Lost", 30}, {"Seconds", 0}]

      press(scene, ["a"])
      assert game(scene).phase == :flying and game(scene).land == 1 and game(scene).lost == 0
      assert length(birds(scene)) == 30
      :boids.stop_world(scene.space)
    end
  end
end
