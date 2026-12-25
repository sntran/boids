defmodule BoidsExamples.Fork.LivingLandTest do
  # The fork of Living Land, in Erlang and in Elixir: an edit of a gene
  # changes the grazers, the keys change the land, and the animals eat,
  # have young and die.
  use ExUnit.Case, async: false
  alias BoidsExamples.{Fork, Game, Scene}
  alias BoidsExamples.Fork.Warden
  alias BoidsExamples.Scenes.Playground

  setup do
    before = System.get_env("BOIDS_FORKS")
    System.put_env("BOIDS_FORKS", "code")
    on_exit(fn -> if before, do: System.put_env("BOIDS_FORKS", before), else: System.delete_env("BOIDS_FORKS") end)
  end

  defp code(language), do: Fork.scripts(Game.find("living-land"))[language]

  # The script with no growth of food.
  defp no_growth(language) do
    from = if language == "erlang", do: "rate => 6.0", else: "rate: 6.0"
    assert code(language) =~ from
    String.replace(code(language), from, String.replace(from, "6.0", "0.0"))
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

  # Push a key, then release it: the game sees one press.
  defp press(scene, key) do
    Fork.input(scene, %{"keys" => [key]})
    Process.sleep(150)
    Fork.input(scene, %{"keys" => []})
    Process.sleep(100)
  end

  defp group(scene, group), do: for(%{group: ^group} = row <- :boids.snapshot(scene.space), do: row)

  # The boid whose nearest other boid of the list is the farthest.
  defp farthest(rows, others) do
    Enum.max_by(rows, fn %{pos: pos} -> Enum.min(for other <- others, do: :boids_vec.dist(pos, other.pos)) end)
  end

  # Keep only the boids of these ids.
  defp keep(scene, ids) do
    for %{id: id} <- :boids.snapshot(scene.space), id not in ids, do: :boids.remove(scene.space, id)
  end

  # A count of the message: born, eaten or starved.
  defp tally(scene, name) do
    assert within(2000, fn -> view(scene).message =~ name end)
    [_, n] = Regex.run(~r/#{name} (\d+)/, view(scene).message)
    String.to_integer(n)
  end

  defp energy(scene, id, e) do
    {:ok, %{data: data}} = :boids.lookup(scene.space, id)
    :ok = :boids.update(scene.space, id, %{data: %{data | energy: e}})
  end

  for language <- ["erlang", "elixir"] do
    @language language

    test "in #{language}, an edit of the gene of the food changes the grazers: a grazer does not go to the food" do
      {from, to} =
        if @language == "erlang",
          do: {"food => {1.5,", "food => {0.0,"},
          else: {"food: {1.5,", "food: {0.0,"}

      assert no_growth(@language) =~ from

      [forage, none] =
        for code <- [no_growth(@language), String.replace(no_growth(@language), from, to)] do
          scene = started(@language, code)
          # One grazer that walks up, and one food 5 units to its right.
          [grazer | _] = group(scene, :grazers)
          [food | _] = group(scene, :food)
          keep(scene, [grazer.id, food.id])
          :ok = :boids.update(scene.space, grazer.id, %{pos: {70.0, 40.0}, vel: {0.0, 4.0}})
          :ok = :boids.update(scene.space, food.id, %{pos: {75.0, 40.0}})

          # The nearest distance of the grazer to the food in 2 seconds.
          nearest =
            for _ <- 1..40, reduce: 5.0 do
              d ->
                Process.sleep(50)
                {:ok, %{pos: pos}} = :boids.lookup(scene.space, grazer.id)
                min(d, :boids_vec.dist(pos, {75.0, 40.0}))
            end

          eaten = :boids.lookup(scene.space, food.id) == :error
          :boids.stop_world(scene.space)
          {nearest, eaten}
        end

      # With the gene, the grazer goes to the food and eats it.
      assert match?({d, true} when d <= 1.5, forage) and match?({d, false} when d > 3.0, none),
             "#{@language}: #{inspect(forage)} and #{inspect(none)}"
    end

    test "in #{language}, the keys change the food, start a drought, put a rock, and add animals" do
      scene = started(@language, code(@language))
      assert reading(scene, "Food rate") == "6 a second"

      press(scene, "up")
      assert within(1000, fn -> reading(scene, "Food rate") == "8 a second" end)

      for _ <- 1..2, do: press(scene, "down")
      assert within(1000, fn -> reading(scene, "Food rate") == "4 a second" end)

      # The new animals are founders: the generation 0. With no hunter on
      # the land, no new grazer is eaten before the count.
      for %{id: id} <- group(scene, :hunters), do: :ok = :boids.remove(scene.space, id)
      before = for %{id: id} <- :boids.snapshot(scene.space), do: id
      new = fn group -> length(for %{id: id, data: %{gen: 0}} <- group(scene, group), id not in before, do: id) end
      press(scene, "a")
      assert within(1000, fn -> new.(:grazers) == 5 end), "new grazers: #{new.(:grazers)}"
      press(scene, "b")
      assert within(1000, fn -> new.(:hunters) == 3 end), "new hunters: #{new.(:hunters)}"

      # A rock at the pointer: the food under it goes.
      [food | _] = group(scene, :food)
      {x, y} = food.pos
      Fork.input(scene, %{"point" => [x, y]})
      press(scene, "right")
      assert within(1000, fn -> :boids.obstacles(scene.space) != [] end)
      assert [%{pos: {^x, ^y}, radius: 5.0}] = :boids.obstacles(scene.space)
      assert :boids.lookup(scene.space, food.id) == :error
      assert [Float.round(x, 1), Float.round(y, 1), "rock", 5.0] in view(scene).marks

      # In a drought, no food grows.
      press(scene, "left")
      assert within(1000, fn -> reading(scene, "Food rate") =~ "drought" end)
      food = length(group(scene, :food))
      Process.sleep(1500)
      assert length(group(scene, :food)) <= food
    end

    test "in #{language}, a hunter eats a grazer, a grazer has a young with changed genes, and a grazer with no energy dies" do
      scene = started(@language, no_growth(@language))
      # The animals start at random places. The two grazers are far from
      # the hunters: a hunter beside one of them eats it before the first
      # count of the test. They are also far from each other: the hunter
      # does not see the grazer b when it eats the grazer a.
      [hunter | _] = hunters = group(scene, :hunters)
      a = farthest(group(scene, :grazers), hunters)
      b = farthest(group(scene, :grazers), [a | hunters])
      keep(scene, [a.id, b.id, hunter.id])
      [eaten, starved] = for name <- ["eaten", "starved"], do: tally(scene, name)

      # The hunter touches the grazer a, and eats it.
      assert within(2000, fn ->
               case :boids.lookup(scene.space, a.id) do
                 {:ok, %{pos: pos}} -> :boids.update(scene.space, hunter.id, %{pos: pos}) && false
                 :error -> true
               end
             end)

      # The game removes the grazer, then gives its energy to the hunter.
      assert within(1000, fn ->
               match?({:ok, %{data: %{energy: e}}} when e > 100, :boids.lookup(scene.space, hunter.id))
             end)

      assert within(2000, fn -> tally(scene, "eaten") == eaten + 1 end)
      # After its meal, the hunter can have a young too.
      for %{id: id} <- group(scene, :hunters), do: :boids.remove(scene.space, id)

      # The grazer b with much energy has a young, and gives it half of its
      # energy. The game adds the young, then changes the parent.
      energy(scene, b.id, 95.0)
      parent = fn -> elem(:boids.lookup(scene.space, b.id), 1).data end
      assert within(1000, fn -> length(group(scene, :grazers)) == 2 and parent.().energy < 50 end)
      [young] = for %{data: %{gen: 1}} = row <- group(scene, :grazers), do: row
      parent = parent.()
      assert young.data.energy < 50
      assert young.data.genes != parent.genes
      assert young.data.genes.speed >= 3.0 and young.data.genes.speed <= 16.0
      assert abs(young.data.genes.speed - parent.genes.speed) <= 0.08 * 13 + 0.001
      assert within(2000, fn -> reading(scene, "Generation") == 1 end)

      # The young with no energy dies.
      energy(scene, young.id, 0.01)
      assert within(1000, fn -> :boids.lookup(scene.space, young.id) == :error end)
      assert within(2000, fn -> tally(scene, "starved") == starved + 1 end)
    end
  end
end
