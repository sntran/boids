defmodule BoidsExamples.Fork.TagYardTest do
  # The fork of Tag Yard, in Erlang and in Elixir: an edit of a weight
  # changes the runners, the keys move you, and the steps of the game
  # count the tags, ring the bell and start a round of the other mode.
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

  # True when the test is true in the time, at most.
  defp within(ms, test), do: Enum.any?(1..div(ms, 20), fn _ -> test.() or (Process.sleep(20) && false) end)

  defp script(language), do: Fork.scripts(Game.find("tag-yard"))[language]

  defp edit(code, from, to) do
    assert code =~ from
    String.replace(code, from, to, global: false)
  end

  # A child by its name, a child that is not you, and the runners that
  # can be tagged.
  defp child(scene, name), do: Enum.find(:boids.snapshot(scene.space), &(&1.data.name == name))

  defp other(scene, test),
    do: Enum.find(:boids.snapshot(scene.space), &(&1.data.name != "You" and test.(&1.data)))

  defp runners(scene),
    do:
      Enum.filter(
        :boids.snapshot(scene.space),
        &(&1.data.name != "You" and &1.data.role == :runner and not &1.data.immune)
      )

  defp put(scene, %{id: id}, pos), do: :boids.update(scene.space, id, %{pos: pos, vel: {0.0, 0.0}})
  defp dist(scene, a, b), do: :boids_vec.dist(child(scene, a).pos, child(scene, b).pos)

  for language <- ["erlang", "elixir"] do
    @language language

    test "#{language}: an edit of a weight changes the runners: with escape 0, a runner does not flee from it" do
      from = if @language == "erlang", do: "{Escape, 2.0}", else: "{escape, 2.0}"

      [flees, stays] =
        for weight <- ["2.0", "0.0"] do
          scene = started(@language, edit(script(@language), from, String.replace(from, "2.0", weight)))
          assert within(1000, fn -> reading(scene, "It now") not in [nil, "nobody"] end)

          # You are it, and you stand still: four runners 6 units away.
          # The other "it" goes far away.
          you = child(scene, "You")
          :boids.update(scene.space, you.id, %{data: %{you.data | role: :it}})
          assert within(1000, fn -> reading(scene, "It now") =~ "You" end)

          for k <- :boids.snapshot(scene.space),
              k.data.name != "You",
              k.data.role == :it,
              do: put(scene, k, {150.0, 80.0})

          runners = scene |> runners() |> Enum.take(4)
          put(scene, you, {80.0, 45.0})

          for {r, k} <- Enum.with_index(runners),
              do:
                put(
                  scene,
                  r,
                  {80 + 6 * :math.cos((2 * k + 1) * :math.pi() / 4), 45 + 6 * :math.sin((2 * k + 1) * :math.pi() / 4)}
                )

          Process.sleep(1500)
          away = Enum.sum(for r <- runners, do: dist(scene, "You", r.data.name) - 6.0) / 4
          :boids.stop_world(scene.space)
          away
        end

      # In 1.5 seconds a runner that flees goes about 10 units away (at 16
      # it stops). With no escape, it only wanders: about 5 units at most,
      # to any side, so the mean of four runners is near 0.
      assert flees > 8.0 and stays < 5.0, "#{@language}: #{flees} and #{stays}"
    end

    test "#{language}: the arrows move you, and A makes you sprint while you have stamina" do
      scene = started(@language, script(@language))
      you = child(scene, "You")

      [run, sprint] =
        for keys <- [["right"], ["right", "a"]] do
          put(scene, you, {60.0, 45.0})
          Fork.input(scene, %{"keys" => keys})
          Process.sleep(1000)
          x = child(scene, "You").pos |> elem(0)
          Fork.input(scene, %{"keys" => []})
          x - 60.0
        end

      assert child(scene, "You").data.stamina < 85
      Fork.input(scene, %{"keys" => ["up"]})
      {_, y0} = child(scene, "You").pos
      Process.sleep(500)
      assert elem(child(scene, "You").pos, 1) > y0 + 2.0
      assert run > 5.0 and sprint > 1.25 * run, "#{@language}: #{run} and #{sprint}"
    end

    test "#{language}: it tags you, you tag a runner and get a point" do
      scene = started(@language, script(@language))
      assert within(1000, fn -> reading(scene, "It now") not in [nil, "nobody"] end)

      # "It" touches you: you are it.
      it = other(scene, &(&1.role == :it))
      put(scene, child(scene, "You"), {80.0, 45.0})
      put(scene, it, {81.5, 45.0})
      assert within(1000, fn -> reading(scene, "It now") == "You" end)
      assert message(scene) =~ "You are it! Touch another child. #{it.data.name} tagged You."

      # You touch a runner that can be tagged: it is it, and you have a tag.
      runner = other(scene, &(&1.role == :runner and &1.immune == false))
      you = child(scene, "You")
      put(scene, runner, :boids_vec.add(you.pos, {1.5, 0.0}))
      assert within(1000, fn -> reading(scene, "Your score") == "1 tags" end)
      assert reading(scene, "It now") == runner.data.name
      assert message(scene) =~ "You tagged #{runner.data.name}."
    end

    test "#{language}: the bell ends the round, and B starts a round of Freeze with three children that are it" do
      from = if @language == "erlang", do: "classic => 90", else: "classic: 90"
      scene = started(@language, edit(script(@language), from, String.replace(from, "90", "3")))
      assert within(6000, fn -> message(scene) =~ "The bell rang" end)
      assert message(scene) =~ "Press B for a round of the other mode."
      %{pos: pos} = child(scene, "Ana")
      Process.sleep(300)
      assert child(scene, "Ana").pos == pos

      Fork.input(scene, %{"keys" => ["b"]})
      assert within(2000, fn -> reading(scene, "Mode") == "Freeze" end)
      Fork.input(scene, %{"keys" => []})
      assert within(1000, fn -> length(String.split(reading(scene, "It now"), " and ")) == 3 end)
      assert reading(scene, "Your score") == "0 rescues"
      assert :boids.count(scene.space) == 15
      Process.sleep(300)
      assert child(scene, "Ana").pos != pos
    end
  end
end
