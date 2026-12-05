defmodule BoidsExamples.Fork.CaterpillarDropTest do
  # The fork of Caterpillar Drop, in Erlang and in Elixir: an edit of a
  # weight changes the chain, the keys move the gardener, a drop that
  # hits the last segment clears the garden, and a bite takes the last
  # life.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("caterpillar-drop"))[language]

  # The script with a text changed: the text must be in the script.
  defp edit(code, from, to) do
    assert code =~ from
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

  defp view(scene), do: Warden.read(scene.session.table)

  # A reading of the game, after the first step of the game.
  defp reading(scene, label) do
    assert within(2000, fn -> view(scene).readings != [] end)
    Enum.find_value(view(scene).readings, fn [name, value] -> if name == label, do: value end)
  end

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp pos(scene, id) do
    {:ok, %{pos: pos}} = :boids.lookup(scene.space, id)
    pos
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "in #{language}, an edit of the weight of leader changes the chain: it breaks at the turn of the head" do
      from = if @language == "erlang", do: "{leader, 10.0,", else: "{:leader, 10.0,"

      [tight, broken] =
        for code <- [code(@language), edit(code(@language), from, String.replace(from, "10.0", "0.0"))] do
          scene = started(@language, code)
          # The chain of 10 goes 110 to the right: its head turns at the
          # side of the garden after about 0.6 second.
          for n <- 0..9 do
            {x, y} = pos(scene, {:seg, 1, 1, n})
            :ok = :boids.update(scene.space, {:seg, 1, 1, n}, %{pos: {x + 110.0, y}})
          end

          Process.sleep(2500)
          distance = :boids_vec.dist(pos(scene, {:seg, 1, 1, 0}), pos(scene, {:seg, 1, 1, 1}))
          :boids.stop_world(scene.space)
          distance
        end

      # With leader, the second segment stays about 3 behind the head.
      assert tight < 6.0 and broken > 10.0, "#{@language}: #{tight} and #{broken}"
    end

    test "in #{language}, the keys move the gardener in its bed" do
      scene = started(@language, code(@language))
      {x, y} = pos(scene, :gardener)
      Fork.input(scene, %{"keys" => ["right", "up"]})
      Process.sleep(600)
      Fork.input(scene, %{"keys" => []})
      {x1, y1} = pos(scene, :gardener)
      assert x1 > x + 5.0 and y1 > y + 5.0 and y1 <= 20.0
      Fork.input(scene, %{"keys" => ["left"]})
      assert within(1000, fn -> elem(pos(scene, :gardener), 0) < x1 - 5.0 end)
    end

    test "in #{language}, a drop that hits the last segment clears the garden, and B starts the next garden" do
      code = if @language == "erlang", do: "[{10, left, 0}]", else: "[{10, :left, 0}]"
      scene = started(@language, edit(code(@language), code, String.replace(code, "10", "1")))
      assert reading(scene, "Segments") == 1
      Fork.input(scene, %{"keys" => ["a"]})

      # The head goes again and again just above the gardener, into the
      # way of the drops.
      assert within(3000, fn ->
               {x, y} = pos(scene, :gardener)
               :boids.update(scene.space, {:seg, 1, 1, 0}, %{pos: {x, y + 9.0}, vel: {0.0, 0.0}})
               reading(scene, "Score") == 50
             end)

      assert within(500, fn -> view(scene).message =~ "clear" and reading(scene, "Segments") == 0 end)
      assert reading(scene, "Garden") == "1 of 5"
      Fork.input(scene, %{"keys" => ["b"]})
      assert within(1000, fn -> reading(scene, "Garden") == "2 of 5" end)
      Fork.input(scene, %{"keys" => []})
      assert within(1000, fn -> reading(scene, "Segments") == 12 end)
      assert reading(scene, "Score") == 50
    end

    test "in #{language}, a head that touches the gardener takes the last life, and B starts a new game" do
      {from, to} =
        if @language == "erlang", do: {"lives => 3,", "lives => 1,"}, else: {"    lives: 3,\n", "    lives: 1,\n"}

      scene = started(@language, edit(code(@language), from, to))
      assert reading(scene, "Lives") == 1
      :ok = :boids.update(scene.space, {:seg, 1, 1, 0}, %{pos: pos(scene, :gardener)})
      assert within(1000, fn -> reading(scene, "Lives") == 0 end)
      assert view(scene).message =~ "last life"
      Fork.input(scene, %{"keys" => ["b"]})
      assert within(1000, fn -> reading(scene, "Lives") == 3 end)
      assert reading(scene, "Garden") == "1 of 5" and reading(scene, "Score") == 0
    end
  end
end
