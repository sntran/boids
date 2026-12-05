defmodule BoidsExamples.Fork.SwarmTableTest do
  # The fork of Swarm Table, in Erlang and in Elixir: an edit of a weight
  # changes the fall of the ball, the keys move the flippers and the
  # plunger, a message of the page (a press, a pull and a shake) moves a
  # flipper, launches the ball and nudges it, and the steps of the game
  # give points, a win and a loss.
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
      slope: {"[{Slope, 1.0} || M =:= play]", "[{Slope, 0.0} || M =:= play]"},
      one_hit: {"case H < 2 of", "case H < 0 of"},
      one_ball: {"balls => 3,", "balls => 1,"}
    },
    "elixir" => %{
      slope: {"do: [{slope, 1.0}]", "do: [{slope, 0.0}]"},
      one_hit: {"if h < 2,", "if h < 0,"},
      one_ball: {"balls: 3,", "balls: 1,"}
    }
  }

  # The angles of the flippers (at rest and up), and the nests.
  @left {-118 * :math.pi() / 180, -60 * :math.pi() / 180}
  @right {118 * :math.pi() / 180, 60 * :math.pi() / 180}
  @nests [{78.0, 74.0}, {78.0, 22.0}, {96.0, 48.0}]

  defp script(language), do: Fork.scripts(Game.find("swarm-table"))[language]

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
    case :boids.lookup(scene.space, id) do
      {:ok, boid} -> boid
      _ -> nil
    end
  end

  defp angle(scene, side), do: boid(scene, {:flipper, side}).data.angle

  defp near(a, b), do: abs(a - b) < 1.0e-6

  # Hold A, let go, and wait for the ball in play.
  defp launch(scene) do
    Fork.input(scene, %{"keys" => ["a"]})
    Process.sleep(300)
    Fork.input(scene, %{"keys" => []})
    assert within(1000, fn -> match?(%{data: %{mode: :play}}, boid(scene, :ball)) and game(scene).phase == :play end)
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "an edit of a weight changes the ball: with the slope 0, the ball does not fall, in #{language}" do
      [falls, stays] =
        for code <- [script(@language), edit(@language, :slope)] do
          scene = started(@language, code)
          launch(scene)
          :ok = :boids.update(scene.space, :ball, %{pos: {80.0, 45.0}, vel: {0.0, 0.0}})
          Process.sleep(1000)
          %{pos: {x, y}, data: %{mode: :play}} = boid(scene, :ball)
          :boids.stop_world(scene.space)
          assert y == 45.0
          80.0 - x
        end

      # The slope pulls the ball down the table (to -x) at 40 in a second
      # for each second: in 1 second, it falls 20 or more. With the slope
      # 0, nothing moves the ball.
      assert falls > 15.0 and stays < 1.0, "#{@language}: #{falls} and #{stays}"
    end

    test "the keys move the flippers and the plunger, and A launches the ball, in #{language}" do
      scene = started(@language, script(@language))
      {left_rest, left_up} = @left
      {right_rest, right_up} = @right
      assert within(1000, fn -> near(angle(scene, :left), left_rest) and near(angle(scene, :right), right_rest) end)
      Fork.input(scene, %{"keys" => ["left"]})
      assert within(1000, fn -> near(angle(scene, :left), left_up) end)
      assert near(angle(scene, :right), right_rest)
      Fork.input(scene, %{"keys" => ["right"]})
      assert within(1000, fn -> near(angle(scene, :left), left_rest) and near(angle(scene, :right), right_up) end)
      Fork.input(scene, %{"keys" => []})
      assert within(1000, fn -> near(angle(scene, :right), right_rest) end)
      # A pulls the plunger down for a second (3 at most), and the ball
      # goes with it. Its release launches the ball up the lane.
      %{pos: {knob, _}} = boid(scene, :plunger)
      assert near(knob, 3.4)
      Fork.input(scene, %{"keys" => ["a"]})
      assert within(2000, fn -> near(elem(boid(scene, :plunger).pos, 0), 0.4) end)
      assert within(1000, fn -> near(elem(boid(scene, :ball).pos, 0), 2.0) end)
      Fork.input(scene, %{"keys" => []})
      assert within(1000, fn -> match?(%{phase: :play, shot: {1, {:launch, 120.0}}}, game(scene)) end)
      assert within(1000, fn -> elem(boid(scene, :ball).pos, 0) > 30.0 end)
      assert near(elem(boid(scene, :plunger).pos, 0), 3.4)
    end

    test "a message of the page: a press moves a flipper, a pull launches the ball, and a shake nudges it, in #{language}" do
      scene = started(@language, script(@language))
      {left_rest, left_up} = @left
      {right_rest, _} = @right
      # A finger on the left half of the field (y over 45) holds the left
      # flipper until it goes up.
      down = %{"kind" => "press", "down" => true, "side" => "right", "point" => [30, 70], "id" => 7}
      Fork.input(scene, %{"events" => [down]})
      assert within(1000, fn -> near(angle(scene, :left), left_up) end)
      assert near(angle(scene, :right), right_rest)
      Fork.input(scene, %{"events" => [%{down | "down" => false}]})
      assert within(1000, fn -> near(angle(scene, :left), left_rest) end)
      # A pull down the table: the strength 0.6 pulls the plunger 1.8.
      # Its end with the strength 0.8 launches the ball at 45 + 75 * 0.8.
      pull = %{"kind" => "pull", "phase" => "move", "strength" => 0.6, "vector" => [-3, 0], "point" => [40, 45]}
      Fork.input(scene, %{"events" => [pull]})
      assert within(1000, fn -> near(elem(boid(scene, :plunger).pos, 0), 1.6) end)
      Fork.input(scene, %{"events" => [%{pull | "phase" => "end", "strength" => 0.8}]})
      assert within(1000, fn -> match?(%{phase: :play, shot: {1, {:launch, _}}}, game(scene)) end)
      {1, {:launch, speed}} = game(scene).shot
      assert near(speed, 105.0)
      assert within(1000, fn -> elem(boid(scene, :ball).pos, 0) > 20.0 end)
      # A shake of 0.5 nudges the ball up the table at 12 + 16 * 0.5.
      Fork.input(scene, %{"events" => [%{"kind" => "shake", "strength" => 0.5}]})
      assert within(1000, fn -> match?(%{shot: {2, {:nudge, {20.0, _}}}, tilt: false}, game(scene)) end)
      # A hard shake is a tilt: the flippers stay down.
      Fork.input(scene, %{"events" => [%{"kind" => "shake", "strength" => 0.95}]})
      assert within(1000, fn -> game(scene).tilt == true end)
      assert game(scene).message == "Tilt! The flippers stop until the ball drains."
      Fork.input(scene, %{"events" => [down]})
      Process.sleep(300)
      assert near(angle(scene, :left), left_rest)
    end

    test "the steps of the game: the ball opens the three nests, and you win, in #{language}" do
      scene = started(@language, edit(@language, :one_hit))
      # A nest is built when 6 of its 12 wasps or more are at home near it.
      assert within(3000, fn -> Enum.all?(game(scene).nests, fn {built, 0, false} -> built >= 6 end) end)
      launch(scene)

      for {nest, i} <- Enum.with_index(@nests) do
        assert within(3000, fn ->
                 Enum.at(game(scene).nests, i) |> elem(2) or
                   (:boids.update(scene.space, :ball, %{pos: nest, vel: {0.0, 0.0}}) && Process.sleep(100) && false)
               end),
               "nest #{i + 1}"
      end

      # The nests give 250 and 2,000 times the multiplier (1, then 2, then
      # 3), and the 3 balls 1,000 each: 10,500. The wasps that the ball
      # struck give 10 points each, times the multiplier.
      assert within(1000, fn -> game(scene).phase == :won end)
      %{score: score, message: message, readings: readings, mult: 4} = game(scene)
      assert score >= 10_500 and rem(score - 10_500, 10) == 0, "#{score}"
      assert message == "The three nests are open. You win, with #{score} points!"
      assert {"Nests open", "3 of 3"} in readings
      assert within(1000, fn -> boid(scene, :ball).data.mode == :gone end)
    end

    test "the steps of the game: the last ball drains, and you lose, in #{language}" do
      scene = started(@language, edit(@language, :one_ball))
      launch(scene)
      :ok = :boids.update(scene.space, :ball, %{pos: {3.0, 48.0}, vel: {-60.0, 0.0}})
      assert within(1000, fn -> game(scene).phase == :drain end)
      assert game(scene).message == "The ball drained. Balls left: 0."
      # The next ball comes 1.5 seconds after a drain, but there is none.
      assert within(3000, fn -> game(scene).phase == :over end)
      assert %{message: "All your balls drained. Your score is 0.", balls: 0, readings: readings} = game(scene)
      assert {"Balls", 0} in readings
      assert boid(scene, :ball).data.mode == :gone
    end
  end
end
