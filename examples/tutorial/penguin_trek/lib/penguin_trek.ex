defmodule PenguinTrek do
  @moduledoc """
  Penguin Trek as a program. This process starts the world and the
  boids, and keeps the score: the steps of the game in the playground
  are its work here. The seals tell it when they catch a penguin.

      {:ok, game} = PenguinTrek.start_link()
      PenguinTrek.score(game)
  """
  use GenServer
  alias PenguinTrek.{Ice, Leader, Penguin, Seal}

  # The game reads the world 5 times in a second.
  @tick 200
  # The penguins in the nest to win.
  @goal 12

  @doc """
  Start a game. The options are `penguins` (how many, default 20),
  `seals` (the places of the seals, default one in each part of the
  river), and `night` (the seconds of the game, default 180).
  """
  def start_link(options \\ []), do: GenServer.start_link(__MODULE__, options)

  @doc """
  The score: the penguins in the nest, the penguins lost, the time, the
  message, and `over` at the end of the game.
  """
  def score(game), do: GenServer.call(game, :score)

  @doc "The world of the game, for the functions of the library."
  def world(game), do: GenServer.call(game, :world)

  @impl true
  def init(options) do
    {width, height} = Ice.box()
    {:ok, world} = :boids.start_world(bounds: {{0, 0}, {width, height}})
    :ok = :boids.set_grid(world, :land, Ice.land())
    :ok = :boids.set_grid(world, :sea, Ice.sea())

    # A rock stops each boid: a terrain that is blocked.
    for {{x, y, radius}, n} <- Enum.with_index(Ice.rocks()) do
      :ok = :boids.set_obstacle(world, {:rock, n}, {x, y}, radius, %{blocked: true})
    end

    count = Keyword.get(options, :penguins, 20)
    seals = Keyword.get(options, :seals, [{87.5, 80.0}, {92.5, 45.0}, {87.5, 10.0}])
    # The leader gets the world, to find the penguins.
    {:ok, _} = :gen_boid.start(world, Leader, {{20.0, 45.0}, world})

    for n <- 1..count//1 do
      {:ok, _} = :gen_boid.start(world, Penguin, {n, {10 + :rand.uniform() * 60, 10 + :rand.uniform() * 70}})
    end

    # Each seal gets this process: it sends a message here when it
    # catches a penguin.
    for pos <- seals, do: {:ok, _} = :gen_boid.start(world, Seal, {pos, self()})

    Process.send_after(self(), :tick, @tick)
    start = System.monotonic_time(:millisecond)
    night = Keyword.get(options, :night, 180)
    game = %{world: world, count: count, night: night, start: start, safe: 0, lost: 0, time: 0, over: false}
    {:ok, Map.put(game, :message, message(game))}
  end

  @impl true
  def handle_call(:score, _from, game), do: {:reply, Map.take(game, [:safe, :lost, :time, :message, :over]), game}
  def handle_call(:world, _from, game), do: {:reply, game.world, game}

  # A seal caught a penguin: remove it from the world. Two seals can
  # catch the same penguin, but the world removes it one time.
  @impl true
  def handle_info({:caught, penguin}, game) do
    case :boids.remove(game.world, penguin) do
      :ok -> {:noreply, %{game | lost: game.lost + 1}}
      {:error, _} -> {:noreply, game}
    end
  end

  # A tick: count the penguins in the nest. The game ends when no
  # penguin is on the way, or at the night. Then the score stops.
  def handle_info(:tick, %{over: true} = game), do: {:noreply, game}

  def handle_info(:tick, game) do
    Process.send_after(self(), :tick, @tick)
    safe = Enum.count(:boids.snapshot(game.world), &(&1.group == :home))
    time = div(System.monotonic_time(:millisecond) - game.start, 1000)
    over = game.count - safe - game.lost == 0 or time >= game.night
    game = %{game | safe: safe, time: time, over: over}
    {:noreply, %{game | message: message(game)}}
  end

  @impl true
  def terminate(_reason, game), do: :boids.stop_world(game.world)

  defp message(%{over: false} = game), do: "The night comes in #{game.night - game.time} seconds."
  defp message(%{safe: safe}) when safe >= @goal, do: "#{safe} penguins are in the nest. You win!"
  defp message(%{safe: safe}), do: "Only #{safe} penguins are in the nest. Change the code, and try again."
end
