# Penguin Trek, chapter 2: You lead.
#
# A second penguin: the leader. You move it with the arrow keys. Its
# rule is a function of yours: it reads the keys, and gives a push.
#
# Change a number, then press Run. For example, make the speed 12.

penguin = %{
  group: :penguins,
  pos: {80.0, 45.0},
  vel: {2.0, 0.0},
  max_speed: 4.0,
  rules: [{:wander, 1.0}]
}

# A rule of your own: a function of the boid, the boids that it sees,
# and what it knows (here, the keys that are down). It gives a push.
walk = fn %{vel: vel}, _near, %{keys: keys} ->
  x = if(:right in keys, do: 1.0, else: 0.0) - if(:left in keys, do: 1.0, else: 0.0)
  y = if(:up in keys, do: 1.0, else: 0.0) - if(:down in keys, do: 1.0, else: 0.0)
  # The arrows ask for a speed of 6 in their direction. No arrow: stop.
  want = :boids_vec.set_norm({x, y}, 6.0)
  # The push changes the velocity to what the arrows ask for.
  :boids_vec.scale(:boids_vec.sub(want, vel), 4.0)
end

# The leader. Its id is a name: the other parts of the script can find it.
leader = %{
  id: :leader,
  group: :leader,
  pos: {20.0, 45.0},
  max_speed: 6.0,
  max_force: 40.0,
  rules: [{walk, 1.0}]
}

%{
  box: {160, 90},
  wrap: true,
  ground: :snow,
  kinds: [
    %{name: :penguins, shape: :penguin, color: :ink, size: 2.0},
    # The leader is red, so that you can find it.
    %{name: :leader, shape: :penguin, color: :warm, size: 2.4}
  ],
  boids: [leader, penguin]
}
