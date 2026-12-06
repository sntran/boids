defmodule PenguinTrek.Leader do
  @moduledoc """
  The leader. In the playground, you move it with the arrow keys. Here,
  your code moves it: the leader is a computer player. It goes to get
  each penguin that is far from it, on its side of the river. When all
  the penguins on its side are near it, it walks along its route to the
  nest.
  """
  @behaviour :gen_boid

  # The route: the places that the leader walks to, in their order. It
  # crosses the river on the lower bridge, and stops in the nest.
  @route [{78, 21}, {100, 21}, {112, 27}, {128, 34}, {145, 45}]

  # A penguin farther than 20 from the leader is far.
  @far 20.0
  # The river is near X 90.
  @river 90

  # The leader starts: its options. The key state is for this module:
  # the world, to find the penguins, and the places of the route that
  # are in front of the leader.
  @impl true
  def init({pos, world}) do
    {:ok,
     %{
       id: :leader,
       group: :leader,
       pos: pos,
       max_speed: 5.0,
       max_force: 40.0,
       perception: 15.0,
       grid: :land,
       rules: [],
       state: %{world: world, route: @route}
     }}
  end

  # Before the forces: go to the nearest penguin that is far, or to the
  # next place of the route.
  @impl true
  def handle_decide(_seen, %{pos: pos, state: state} = boid) do
    # The penguins on the way (not in the nest) on the side of the leader.
    far =
      for %{group: :penguins, pos: place} <- :boids.snapshot(state.world),
          side(place) == side(pos),
          :boids_vec.dist(place, pos) > @far,
          do: place

    # At the next place of the route, the place after it is the next one.
    route =
      case state.route do
        [next | rest] -> if :boids_vec.dist(pos, next) < 3.0, do: rest, else: state.route
        [] -> []
      end

    place =
      cond do
        far != [] -> Enum.min_by(far, &:boids_vec.dist(&1, pos))
        route != [] -> hd(route)
        true -> pos
      end

    rules = [{:arrive, 1.0, %{target: place, slow_radius: 3.0}}]
    {:ok, :boids_boid.update(%{boid | state: %{state | route: route}}, %{rules: rules})}
  end

  # The side of the river of a place.
  defp side({x, _}), do: if(x < @river, do: :west, else: :east)
end
