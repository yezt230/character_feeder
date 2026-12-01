class_name Edible
extends Draggable
## A running animal. Dragging, falling, eating, depth and protection come from
## Draggable; this class adds walking on the field.
##
## Its own state machine (GroundState: RESTING / RUNNING) runs while it's
## GROUNDED, driven by its mover (see core/edible/movers/).

## Emitted when the animal reaches its goal and leaves (e.g. the end of a
## Tower Defense path). Movers trigger this through reach_goal().
signal escaped

## walk() result flags: which axes of the step were blocked.
const BLOCKED_X := 1
const BLOCKED_DEPTH := 2

enum GroundState {
	RESTING,
	RUNNING,
}

## On-screen walking speed at scale 1 (farther animals move slower).
@export var walk_speed: float = 150.0

@onready var edible_frame_controller = $EdibleFrameController
@onready var sprite: Sprite2D = $Sprite2D

var ground_state: GroundState = GroundState.RESTING

# --- Spawn configuration: set these before the Edible enters the tree
# (e.g. in the setup callable passed to Playfield.spawn_edible()). ---

## Ground movement. If left empty, the scene's "Mover" child is used
## (a WanderMover by default). Setting one replaces that child.
var mover: EdibleMover
## Optional enemy data (animal, speed, etc.). Used by Tower Defense.
var enemy_type: EnemyType
## Multiplies walk_speed. Set from enemy_type if there is one.
var speed_multiplier: float = 1.0


# ----------------------------
# DRAGGABLE HOOKS
# ----------------------------

func _on_ready():
	_apply_enemy_type()
	_setup_mover()


func _on_grabbed():
	edible_frame_controller.animal_dragging()
	mover.on_grabbed()


func _on_falling():
	edible_frame_controller.animal_in_air()


func _on_landed():
	# Always restart the ground behaviour from RESTING.
	ground_state = GroundState.RESTING
	_enter_ground_state(ground_state)
	mover.on_landed()


func _ground_physics_process(delta: float):
	if ground_state == GroundState.RESTING:
		set_feet_y(ground_y)
	mover.ground_process(delta)


func get_state_text() -> String:
	if is_grounded():
		return GroundState.keys()[ground_state]
	return super()


# ----------------------------
# GROUND STATE MACHINE
# ----------------------------

func change_ground_state(new_state: GroundState):
	if not is_grounded() or ground_state == new_state:
		return
	ground_state = new_state
	_enter_ground_state(ground_state)


func _enter_ground_state(new_state: GroundState):
	match new_state:
		GroundState.RESTING:
			edible_frame_controller.animal_on_ground()
		GroundState.RUNNING:
			# Field movement drives the scale directly from here on.
			stop_depth_scale_tween()
			edible_frame_controller.animal_running()
	update_state_label()


# ----------------------------
# SETUP
# ----------------------------

func _apply_enemy_type():
	if enemy_type == null:
		return
	speed_multiplier = enemy_type.speed_multiplier
	if enemy_type.animal != EnemyType.RANDOM_ANIMAL:
		edible_frame_controller.set_animal(enemy_type.animal)


# Uses the assigned mover if there is one (replacing the scene's default
# "Mover" child), otherwise the default child, otherwise a new WanderMover.
func _setup_mover():
	var default_mover := get_node_or_null("Mover") as EdibleMover
	if mover == null:
		mover = default_mover
	elif default_mover != null and default_mover != mover:
		remove_child(default_mover)
		default_mover.queue_free()

	if mover == null:
		mover = WanderMover.new()
	if mover.get_parent() == null:
		mover.name = "Mover"
		add_child(mover)

	mover.edible = self
	mover.on_attached()


# ----------------------------
# MOVER API
# ----------------------------
# Used by EdibleMover subclasses to drive the animal while it's on the ground.

func is_running() -> bool:
	return is_grounded() and ground_state == GroundState.RUNNING


## Switches between RESTING and RUNNING (ignored when not on the ground).
func set_running(running: bool):
	change_ground_state(GroundState.RUNNING if running else GroundState.RESTING)


## Current on-screen walking speed, including perspective.
func get_walk_speed() -> float:
	return walk_speed * speed_multiplier * depth_scale


func set_facing(direction: int):
	edible_frame_controller.set_facing_direction(direction)


## Puts the feet exactly at a global point (depth follows the point's Y).
## No obstacle or field checks: use walk() for free movement.
func place_feet_at(feet_position: Vector2):
	global_position.x = feet_position.x
	ground_y = feet_position.y
	apply_depth_scale()
	set_feet_y(ground_y)


## Moves by a sideways step and a depth step (change in feet Y), stopping at
## obstacles, the front/back of the field and the screen edges.
## Returns BLOCKED_X / BLOCKED_DEPTH flags for whichever parts were blocked.
func walk(step_x: float, step_depth: float) -> int:
	var blocked := 0
	var field := get_field_rect()

	# Obstacles (e.g. the predator's body) block like walls.
	# If it's already overlapping one, let it walk free instead of jittering.
	var check_obstacles := not is_blocked_at(global_position)

	if check_obstacles and is_blocked_at(global_position + Vector2(step_x, 0.0)):
		blocked |= BLOCKED_X
	else:
		global_position.x += step_x

	if check_obstacles and is_blocked_at(global_position + Vector2(0.0, step_depth)):
		blocked |= BLOCKED_DEPTH
	else:
		ground_y += step_depth

	# Front/back edges of the field.
	if (ground_y <= field.position.y and step_depth < 0.0) or (ground_y >= field.end.y and step_depth > 0.0):
		blocked |= BLOCKED_DEPTH
	ground_y = clampf(ground_y, field.position.y, field.end.y)

	apply_depth_scale()
	set_feet_y(ground_y)

	# Left/right edges of the screen.
	var half_width := sprite.get_rect().size.x * 0.5 * sprite.scale.x
	var min_x := field.position.x + half_width
	var max_x := field.end.x - half_width
	if (global_position.x <= min_x and step_x < 0.0) or (global_position.x >= max_x and step_x > 0.0):
		blocked |= BLOCKED_X
	global_position.x = clampf(global_position.x, min_x, max_x)

	return blocked


## Leaves the playfield having reached its goal; emits `escaped`.
func reach_goal():
	if is_gone():
		return
	escaped.emit()
	remove_from_play()
