class_name WanderMover
extends EdibleMover
## Free-roaming movement: every so often the animal either rests or runs off in
## a random direction, bouncing off obstacles and the edges of the field.

## Seconds between decisions to rest or run.
@export var decision_interval: float = 0.75
## Chance of running (vs resting) at each decision.
@export_range(0.0, 1.0, 0.05) var run_chance: float = 0.5
## Max vertical component of a run heading, relative to horizontal (0 = flat).
@export_range(0.0, 1.0, 0.05) var max_vertical_ratio: float = 0.6
## Depth movement appears slower on screen than sideways movement.
@export_range(0.0, 1.0, 0.05) var vertical_speed_factor: float = 0.5

var run_direction: int = 1
var vertical_direction: float = 0.0
var _decision_timer: float = 0.0


func on_landed():
	_decision_timer = decision_interval


func ground_process(delta: float):
	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = decision_interval
		if randf() <= run_chance:
			start_run()
		else:
			edible.set_running(false)

	if not edible.is_running():
		return

	var speed := edible.get_walk_speed()
	var blocked := edible.walk(
		run_direction * speed * delta,
		vertical_direction * speed * vertical_speed_factor * delta
	)
	if blocked & Edible.BLOCKED_X:
		run_direction = -run_direction
		edible.set_facing(run_direction)
	if blocked & Edible.BLOCKED_DEPTH:
		vertical_direction = -vertical_direction


# Picks a new heading (also when already running).
func start_run():
	run_direction = [-1, 1].pick_random()
	vertical_direction = randf_range(-max_vertical_ratio, max_vertical_ratio)
	edible.set_facing(run_direction)
	edible.set_running(true)
