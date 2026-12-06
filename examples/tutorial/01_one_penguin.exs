# Penguin Trek, chapter 1: One penguin.
#
# This script makes a world with one penguin in it. The penguin is a
# boid: a thing that moves by its rules. Its only rule is wander: walk,
# and change the direction a little at a time.
#
# Change a number, then press Run. For example, make max_speed 12.

# The penguin: its group, where it starts, how fast it can walk, and
# its rules.
penguin = %{
  group: :penguins,
  pos: {80.0, 45.0},
  vel: {2.0, 0.0},
  max_speed: 4.0,
  rules: [{:wander, 1.0}]
}

# The value of the script is the world of the game.
%{
  # The world is 160 wide and 90 high.
  box: {160, 90},
  # A penguin that walks off one side comes back at the other side.
  wrap: true,
  ground: :snow,
  # How the page draws each group of boids.
  kinds: [%{name: :penguins, shape: :penguin, color: :ink, size: 2.0}],
  boids: [penguin]
}
