class_name EdibleMover
extends Node
## Base class for how an Edible moves while it's on the ground.
##
## The Edible owns everything shared by every mode (dragging, falling, eating,
## depth scaling, obstacles) and hands ground movement to its mover. Swap the
## mover to change how animals behave without touching edible.gd:
##   WanderMover - free roaming (Free Play)
##   PathMover   - follow a Path2D from A to B (Tower Defense)
##
## The mover is a child of the Edible, named "Mover". Override the hooks below.

## The Edible this mover drives. Set by the Edible before any hook is called.
var edible: Edible


## Called once, after the Edible is ready.
func on_attached():
	pass


## Called whenever the animal arrives on the ground: when it lands after being
## dropped or spawned in the air, and right away if it was spawned grounded.
func on_landed():
	pass


## Called when the player picks the animal up.
func on_grabbed():
	pass


## Called every physics frame while the animal is on the ground
## (RESTING or RUNNING). Move it with edible.walk() or edible.place_feet_at().
func ground_process(_delta: float):
	pass
