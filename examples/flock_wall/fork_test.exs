defmodule BoidsExamples.Fork.FlockWallTest do
  # The fork of Flock Wall, in Erlang and in Elixir: an edit of a weight
  # changes the birds, the keys move the paddle, a message of the page (a
  # tap, a flick and the tilt) launches the ball, curves it and moves the
  # paddle, and the steps of the game give points, a win and a loss.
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
      arrive: {"(_, Pt) -> [{arrive, 3.0,", "(_, Pt) -> [{arrive, 0.0,"},
      two_levels:
        {~s|Levels = [{"Ridge", list_to_tuple(Ridge), 60.0, {6.0, 10.0}, {0.0, 1.0}, 0.0, 0.0, 60.0},
          {"Skein", list_to_tuple(Skein), 58.0, {12.0, 9.0}, {3.0, 6.0}, 0.0, 0.0, 64.0},
          {"Wheel", list_to_tuple(Disk(0.0, 3)), 58.0, {14.0, 11.0}, {4.0, 7.0}, 0.3, 0.0, 68.0},
          {"Twins", list_to_tuple(Twins), 56.0, {8.0, 10.0}, {2.0, 6.0}, -0.5, 0.4, 72.0}],|,
         ~s|Levels = [{"Ridge", {{0.0, 0.0, 0.0, 0.0}}, 60.0, {0.0, 10.0}, {0.0, 1.0}, 0.0, 0.0, 60.0},
          {"Skein", {{0.0, 0.0, 0.0, 0.0}}, 58.0, {0.0, 9.0}, {0.0, 6.0}, 0.0, 0.0, 64.0}],|},
      one_ball: {"balls => 3,", "balls => 1,"}
    },
    "elixir" => %{
      arrive: {"[{:arrive, 3.0,", "[{:arrive, 0.0,"},
      two_levels: {~s|levels = [
  {"Ridge", List.to_tuple(ridge), 60.0, {6.0, 10.0}, {0.0, 1.0}, 0.0, 0.0, 60.0},
  {"Skein", List.to_tuple(skein), 58.0, {12.0, 9.0}, {3.0, 6.0}, 0.0, 0.0, 64.0},
  {"Wheel", List.to_tuple(disk.(0.0, 3)), 58.0, {14.0, 11.0}, {4.0, 7.0}, 0.3, 0.0, 68.0},
  {"Twins", List.to_tuple(twins), 56.0, {8.0, 10.0}, {2.0, 6.0}, -0.5, 0.4, 72.0}
]|, ~s|levels = [
  {"Ridge", {{0.0, 0.0, 0.0, 0.0}}, 60.0, {0.0, 10.0}, {0.0, 1.0}, 0.0, 0.0, 60.0},
  {"Skein", {{0.0, 0.0, 0.0, 0.0}}, 58.0, {0.0, 9.0}, {0.0, 6.0}, 0.0, 0.0, 64.0}
]|},
      one_ball: {"balls: 3,", "balls: 1,"}
    }
  }

  defp script(language), do: Fork.scripts(Game.find("flock-wall"))[language]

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

  defp birds(scene), do: for(%{group: :birds} = b <- :boids.snapshot(scene.space), do: b)

  defp launch(scene) do
    Fork.input(scene, %{"keys" => ["a"]})
    assert within(1000, fn -> boid(scene, :ball) != nil end)
    Fork.input(scene, %{"keys" => []})
  end

  # The ball goes to a point 4 under a bird, up at its speed, until the
  # bird has the hits.
  defp hit(scene, id, hits) do
    assert within(4000, fn ->
             case boid(scene, id) do
               %{data: %{hits: ^hits}} ->
                 true

               %{pos: {x, y}} ->
                 :boids.update(scene.space, :ball, %{pos: {x, y - 4.0}, vel: {0.0, 60.0}})
                 Process.sleep(80)
                 false

               nil ->
                 hits == 2
             end
           end),
           "#{inspect(id)}: #{hits} hits"
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "an edit of a weight changes the birds: with arrive 0, the birds do not come to the wall, in #{language}" do
      [holds, stays] =
        for code <- [script(@language), edit(@language, :arrive)] do
          scene = started(@language, code)
          Process.sleep(2500)
          ys = for %{pos: {_, y}} <- birds(scene), do: abs(y - 60.0)
          :boids.stop_world(scene.space)
          assert length(ys) == 24
          Enum.sum(ys) / 24
        end

      # The birds start in the sky, at a height from 94 to 98. With arrive
      # 3, they fly to their places in the wall (the wall is 60 high, and
      # its two lines 2.7 from its middle). With arrive 0, they stay there.
      assert holds < 6.0 and stays > 25.0, "#{@language}: #{holds} and #{stays}"
    end

    test "the arrows move the paddle, in #{language}" do
      scene = started(@language, script(@language))
      %{pos: {x0, y0}} = boid(scene, :paddle)
      Fork.input(scene, %{"keys" => ["right"]})
      Process.sleep(500)
      %{pos: {x1, y1}} = boid(scene, :paddle)
      Fork.input(scene, %{"keys" => []})
      # The arrows move the target of the paddle at 100 in a second.
      assert x1 - x0 > 30.0 and y1 == y0 and y0 == 5.0, "#{inspect({x0, y0})} to #{inspect({x1, y1})}"
      assert x1 <= 150.0
    end

    test "a message of the page: a tap launches the ball, a flick curves it, and the tilt moves the paddle, in #{language}" do
      scene = started(@language, script(@language))
      assert boid(scene, :ball) == nil
      flick = %{"kind" => "flick", "velocity" => [200, 0], "speed" => 200, "point" => [80, 5]}
      tap = %{"kind" => "tap", "count" => 1, "point" => [80, 40], "side" => "left"}
      Fork.input(scene, %{"events" => [tap, flick]})
      assert within(1000, fn -> boid(scene, :ball) != nil end)
      # A flick of 200 to +x, just after the ball left the paddle: the
      # spin is -1.5 * 200 / 300 = -1 (the ball turns to +x), and the kind
      # of the ball is curl.
      assert within(1000, fn -> match?(%{spin: {1, _}}, game(scene)) end)
      {1, spin} = game(scene).spin
      assert abs(spin + 1.0) < 1.0e-9
      assert within(1000, fn -> match?(%{data: %{kind: :curl, size: 1}}, boid(scene, :ball)) end)
      # The tilt of a phone with motion: the place 80 + 92 * 0.5 = 126.
      Fork.input(scene, %{"sense" => %{"tilt" => [0.5, 0.0, "motion"], "device" => "phone", "motion" => "on"}})
      assert within(1000, fn -> abs(elem(boid(scene, :paddle).pos, 0) - 126.0) < 0.5 end)
    end

    test "the steps of the game: two hits on each bird of two walls give points, then you win, in #{language}" do
      scene = started(@language, edit(@language, :two_levels))
      assert within(3000, fn -> match?([%{data: %{mode: :hold}}], birds(scene)) end)
      launch(scene)
      hit(scene, {:bird, 0}, 1)
      hit(scene, {:bird, 0}, 2)
      # A hit gives 10 points, and a bird that flies away 25.
      assert within(1000, fn -> game(scene).phase == :clear end)
      assert %{score: 35, birds: birds} = game(scene)
      assert birds == %{}
      # The next level comes 3 seconds later, with points two times more.
      assert within(4000, fn -> game(scene).phase == :play and game(scene).level == 2 end)
      assert within(3000, fn -> match?([%{id: {:bird, 1}, data: %{mode: :hold}}], birds(scene)) end)
      launch(scene)
      hit(scene, {:bird, 1}, 1)
      hit(scene, {:bird, 1}, 2)
      assert within(1000, fn -> game(scene).phase == :won end)
      assert %{score: 105, message: "All the walls are gone, with 105 points. You win!"} = game(scene)
    end

    test "the steps of the game: the last ball goes under the paddle, and you lose, in #{language}" do
      scene = started(@language, edit(@language, :one_ball))
      launch(scene)
      :ok = :boids.update(scene.space, :ball, %{pos: {20.0, 3.0}, vel: {0.0, -60.0}})
      assert within(1000, fn -> game(scene).phase == :over end)
      assert %{message: "All your balls are lost. Your score is 0.", balls: 0, readings: readings} = game(scene)
      assert {"Balls", 0} in readings
      assert boid(scene, :ball) == nil
    end
  end
end
