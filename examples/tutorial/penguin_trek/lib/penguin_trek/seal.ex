defmodule PenguinTrek.Seal do
  @moduledoc """
  A leopard seal. It swims on the grid of the sea, and hunts the
  penguins that it sees. It catches a penguin nearer than 2: it tells
  the game, which removes the penguin. Then the seal is full for 5
  seconds, and does not hunt.
  """
  @behaviour :gen_boid

  # The seal starts: its options. The key state is for this module: the
  # game to tell, and the seconds that the seal stays full.
  @impl true
  def init({pos, game}) do
    {:ok,
     %{
       group: :seals,
       pos: pos,
       vel: {0.0, 1.0},
       max_speed: 5.0,
       perception: 20.0,
       grid: :sea,
       rules: hunt(),
       state: %{game: game, full: 0.0}
     }}
  end

  # After the library found the neighbors: a seal that is not full
  # catches the nearest penguin nearer than 2. The seal sends a message
  # to the game, and it is full now.
  @impl true
  def handle_sense(%{neighbors: neighbors} = seen, %{state: %{full: full} = state} = boid) when full <= 0 do
    case for(%{group: :penguins, dist: dist, id: id} <- neighbors, dist < 2.0, do: id) do
      [penguin | _] ->
        send(state.game, {:caught, penguin})
        {:ok, seen, %{boid | state: %{state | full: 5.0}}}

      [] ->
        {:ok, seen, boid}
    end
  end

  def handle_sense(seen, boid), do: {:ok, seen, boid}

  # Before the forces: a full seal swims slowly, and does not hunt.
  @impl true
  def handle_decide(%{dt: dt}, %{state: %{full: full} = state} = boid) when full > 0 do
    rules = [{:walls, 1.0}, {:wander, 0.5}]
    {:ok, :boids_boid.update(%{boid | state: %{state | full: full - dt}}, %{rules: rules, max_speed: 2.0})}
  end

  def handle_decide(_seen, boid), do: {:ok, :boids_boid.update(boid, %{rules: hunt(), max_speed: 5.0})}

  # A question from another process: how many seconds the seal stays full.
  @impl true
  def handle_call(:full, _from, %{state: %{full: full}} = boid), do: {:reply, max(full, 0.0), boid}

  defp hunt do
    [{:pursue, 2.0, %{target: {:group, :penguins}}}, {:walls, 1.0}, {:wander, 0.5}]
  end
end
