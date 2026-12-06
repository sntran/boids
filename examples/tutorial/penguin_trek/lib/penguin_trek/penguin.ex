defmodule PenguinTrek.Penguin do
  @moduledoc """
  A penguin. It follows the leader and the penguins near it, and it
  runs away from a seal. In the nest, it stays and rests.
  """
  @behaviour :gen_boid
  alias PenguinTrek.Ice

  # The penguin starts: its options. Its id is {:penguin, N}.
  @impl true
  def init({n, pos}) do
    {:ok,
     %{
       id: {:penguin, n},
       group: :penguins,
       pos: pos,
       vel: :boids_vec.random_unit(2),
       max_speed: 7.0,
       perception: 15.0,
       grid: :land,
       rules: rules()
     }}
  end

  # Before the forces of each step: a penguin that comes into the nest
  # goes into the group home, with the rules of a penguin that rests.
  @impl true
  def handle_decide(_seen, %{group: :penguins, pos: pos} = boid) do
    if Ice.in_nest?(pos) do
      {:ok, :boids_boid.update(boid, %{group: :home, rules: rest()})}
    else
      {:ok, boid}
    end
  end

  def handle_decide(_seen, boid), do: {:ok, boid}

  @doc "The rules of a penguin on the way, as in chapter 7."
  def rules do
    [
      {:avoid, 3.0},
      {:walls, 2.0, %{margin: 1.5}},
      {:separation, 2.0, %{radius: 3.0}},
      {:alignment, 0.5},
      {:cohesion, 0.5},
      {:leader, 1.5, %{target: {:group, :leader}, distance: 4.0, slow_radius: 4.0}},
      {:evade, 1.0, %{target: {:group, :seals}, radius: 5.0}},
      {:wander, 0.3}
    ]
  end

  @doc "The rules of a penguin in the nest: it stays in the nest, and rests."
  def rest do
    {x0, y0, x1, y1} = Ice.nest()

    [
      {:contain, 4.0, %{bounds: {{x0 + 2, y0 + 2}, {x1 - 2, y1 - 2}}, margin: 3.0}},
      {:separation, 2.0, %{radius: 2.5}},
      {:wander, 0.2}
    ]
  end
end
