class_name Edible
extends RigidBody2D

signal eaten
## Emitted when the animal reaches its goal and leaves (e.g. the end of a
## Tower Defense path). Movers trigger this through reach_goal().
signal escaped

## walk() result flags: which axes of the step were blocked.
const BLOCKED_X := 1
const BLOCKED_DEPTH := 2

@onready var edible_frame_controller = $EdibleFrameController
@onready var state_label = $StateLabel
@onready var sprite: Sprite2D = $Sprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var hurtbox: Area2D = $EatenHurtbox
@onready var drag_area: Area2D = $DragArea
@onready var protection_bubble: Node2D = $ProtectionBubble

enum State {
	RESTING,
	RUNNING,
	FALLING,
	DRAGGING,
	EATEN,
	ESCAPED
}

# ----------------------------
# PSEUDO-3D FIELD
# ----------------------------
# The walkable field (owned by the Playfield) is the full screen width and the
# bottom portion of the screen height. An animal's "depth" is the screen Y of
# its feet within that band: higher on screen = farther away (smaller, slower),
# lower = closer.
## Visual scale at the back (top) of the field.
@export var far_scale: float = 0.55
## Visual scale at the front (bottom) of the field.
@export var near_scale: float = 1.1
## Distance from the body's origin down to the animal's feet, at scale 1.
@export var foot_offset: float = 66.0
## On-screen walking speed at scale 1 (farther animals move slower).
@export var walk_speed: float = 150.0

## Physics layers that block animals while they walk on the field (e.g. the
## predator's body). Falling animals collide with these through normal physics;
## walking animals are moved by hand, so they test for them before each step.
@export_flags_2d_physics var obstacle_mask: int = 32
## Sideways speed at which a falling animal slides off the top of an obstacle,
## so animals can never sit on top of the predator.
@export var obstacle_slide_speed: float = 250.0

## How long the protection bubble takes to fade in/out.
@export var bubble_fade_time: float = 0.2

## How long the grow/shrink to the neutral depth takes when grabbed.
@export var grab_scale_duration: float = 0.5

const DRAG_Z_INDEX: int = 4000

var current_state: State = State.FALLING
var drag_offset := Vector2.ZERO

# Feet Y of the spot on the field this animal stands on / will land on.
var ground_y: float
var depth_scale: float = 1.0
var depth_scale_tween: Tween
# Scale at the moment of grabbing, so the grabbed point stays under the cursor.
var grab_scale: float = 1.0

## The Playfield this animal lives in. Set by Playfield.spawn_edible().
var playfield: Playfield

# --- Spawn configuration: set these before the Edible enters the tree
# (e.g. in the setup callable passed to Playfield.spawn_edible()). ---

## Ground movement. If left empty, the scene's "Mover" child is used
## (a WanderMover by default). Setting one replaces that child.
var mover: EdibleMover
## Optional enemy data (animal, speed, etc.). Used by Tower Defense.
var enemy_type: EnemyType
## Start standing on the ground, with global_position as the feet position,
## instead of falling in from above.
var spawn_grounded: bool = false
## Multiplies walk_speed. Set from enemy_type if there is one.
var speed_multiplier: float = 1.0

# Original transforms of scaled children, so perspective scaling is relative.
var base_sprite_scale: Vector2
var base_shape_scale: Vector2
var base_shape_position: Vector2
var base_hurtbox_scale: Vector2
var base_drag_area_scale: Vector2
var base_bubble_scale: Vector2

# Sources currently protecting this animal (e.g. Gopher auras). While any are
# active it can't be picked up. Keyed by source so overlapping auras stack.
var _protectors: Dictionary = {}
var _bubble_tween: Tween


func _ready():
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC

	if playfield == null:
		playfield = get_tree().get_first_node_in_group("playfield")
		assert(playfield != null, "Edible needs a Playfield; spawn it with Playfield.spawn_edible().")

	base_sprite_scale = sprite.scale
	base_shape_scale = body_shape.scale
	base_shape_position = body_shape.position
	base_hurtbox_scale = hurtbox.scale
	base_drag_area_scale = drag_area.scale
	base_bubble_scale = protection_bubble.scale

	_apply_enemy_type()
	_setup_mover()

	if spawn_grounded:
		# Spawned standing: the spawn position is where the feet go.
		ground_y = global_position.y
		current_state = State.RESTING
	else:
		# Pick a random spot on the field to land on.
		var field := get_field_rect()
		ground_y = randf_range(field.position.y, field.end.y)
		current_state = State.FALLING
	apply_depth_scale()
	if spawn_grounded:
		set_feet_y(ground_y)

	enter_state(current_state)
	if spawn_grounded:
		mover.on_landed()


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
	return current_state == State.RUNNING


## Switches between the RUNNING and RESTING ground states (ignored off the ground).
func set_running(running: bool):
	if current_state != State.RESTING and current_state != State.RUNNING:
		return
	change_state(State.RUNNING if running else State.RESTING)


## Current on-screen walking speed, including perspective.
func get_walk_speed() -> float:
	return walk_speed * speed_multiplier * depth_scale


func set_facing(direction: int):
	edible_frame_controller.set_facing_direction(direction)


func get_feet_position() -> Vector2:
	return Vector2(global_position.x, get_feet_y())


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


# ----------------------------
# PROTECTION
# ----------------------------

## Starts protecting this animal from being picked up (shows the bubble).
## `source` is whoever protects it, e.g. a Gopher; call remove_protector()
## with the same source to end it.
func add_protector(source: Object):
	if _protectors.has(source):
		return
	_protectors[source] = true
	if _protectors.size() == 1:
		_fade_bubble(true)


func remove_protector(source: Object):
	if not _protectors.erase(source):
		return
	if _protectors.is_empty():
		_fade_bubble(false)


func is_protected() -> bool:
	return not _protectors.is_empty()


func _fade_bubble(on: bool):
	if _bubble_tween:
		_bubble_tween.kill()
	_bubble_tween = create_tween()
	if on:
		if not protection_bubble.visible:
			protection_bubble.modulate.a = 0.0
			protection_bubble.visible = true
		_bubble_tween.tween_property(protection_bubble, "modulate:a", 1.0, bubble_fade_time)
	else:
		_bubble_tween.tween_property(protection_bubble, "modulate:a", 0.0, bubble_fade_time)
		_bubble_tween.tween_callback(protection_bubble.hide)


## Leaves the playfield having reached its goal; emits `escaped`.
func reach_goal():
	change_state(State.ESCAPED)


# ----------------------------
# FIELD / PERSPECTIVE HELPERS
# ----------------------------

func get_field_rect() -> Rect2:
	return playfield.get_field_rect()


# 0 at the back of the field, 1 at the front.
func get_depth_t(feet_y: float) -> float:
	var field := get_field_rect()
	return clampf(inverse_lerp(field.position.y, field.end.y, feet_y), 0.0, 1.0)


func get_scale_at(feet_y: float) -> float:
	return lerpf(far_scale, near_scale, get_depth_t(feet_y))


func get_neutral_depth() -> float:
	return playfield.get_neutral_depth()


# Snaps the visual scale to match the current ground depth.
func apply_depth_scale():
	set_depth_scale(get_scale_at(ground_y))

	# Closer animals draw over farther ones (dragged ones draw on top of all).
	if current_state != State.DRAGGING:
		z_index = int(ground_y)


func set_depth_scale(value: float):
	depth_scale = value
	sprite.scale = base_sprite_scale * depth_scale
	body_shape.scale = base_shape_scale * depth_scale
	body_shape.position = base_shape_position * depth_scale
	hurtbox.scale = base_hurtbox_scale * depth_scale
	drag_area.scale = base_drag_area_scale * depth_scale
	protection_bubble.scale = base_bubble_scale * depth_scale


func stop_depth_scale_tween():
	if depth_scale_tween:
		depth_scale_tween.kill()


func get_feet_y() -> float:
	return global_position.y + foot_offset * depth_scale


func set_feet_y(feet_y: float):
	global_position.y = feet_y - foot_offset * depth_scale


# ----------------------------
# STATE MACHINE
# ----------------------------

func change_state(new_state: State):
	if current_state == new_state:
		return

	if current_state == State.EATEN or current_state == State.ESCAPED:
		return

	exit_state(current_state)

	current_state = new_state
	enter_state(current_state)


func enter_state(state: State):
	state_label.text = str(state)
	match state:
		State.RESTING:
			# Grounded animals are moved by hand, not by physics.
			freeze = true
			linear_velocity = Vector2.ZERO
			edible_frame_controller.animal_on_ground()

		State.RUNNING:
			freeze = true
			# Field movement drives the scale directly from here on.
			stop_depth_scale_tween()
			edible_frame_controller.animal_running()

		State.FALLING:
			freeze = false
			edible_frame_controller.animal_in_air()

		State.DRAGGING:
			freeze = true
			linear_velocity = Vector2.ZERO
			z_index = DRAG_Z_INDEX
			# Bring the animal to the neutral (predator) depth: it grows if it was
			# farther away, shrinks if it was closer. It will land at this depth.
			grab_scale = depth_scale
			ground_y = get_neutral_depth()
			stop_depth_scale_tween()
			depth_scale_tween = create_tween()
			depth_scale_tween.tween_method(set_depth_scale, depth_scale, get_scale_at(ground_y), grab_scale_duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			edible_frame_controller.animal_dragging()
			mover.on_grabbed()

		State.EATEN:
			eaten.emit()
			queue_free()

		State.ESCAPED:
			escaped.emit()
			queue_free()


func exit_state(state: State):
	match state:
		State.DRAGGING:
			freeze = false
			z_index = int(ground_y)


# ----------------------------
# INPUT
# ----------------------------

# Clicks are picked up by DragArea, not the physics body, so the grab area
# can be shaped independently of the floor/wall collision shape.
func _on_drag_area_input_event(_viewport, event, _shape_idx):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:

			if current_state == State.EATEN or current_state == State.ESCAPED:
				return

			# Protected animals (e.g. inside a spellcasting Gopher's aura)
			# can't be picked up.
			if is_protected():
				return

			drag_offset = global_position - get_global_mouse_position()

			change_state(State.DRAGGING)

			get_viewport().set_input_as_handled()


func _input(event):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:

			if current_state == State.DRAGGING:
				change_state(State.FALLING)


# ----------------------------
# PHYSICS
# ----------------------------

func _physics_process(delta):
	match current_state:
		State.RESTING:
			set_feet_y(ground_y)
			mover.ground_process(delta)

		State.RUNNING:
			mover.ground_process(delta)

		State.FALLING:
			slide_off_obstacles()

			# Land once the feet reach this animal's spot on the field.
			if linear_velocity.y >= 0.0 and get_feet_y() >= ground_y:
				set_feet_y(ground_y)
				change_state(State.RESTING)
				mover.on_landed()

		State.DRAGGING:
			# Scale the grab offset with the animal so the spot that was clicked
			# stays under the cursor while it grows/shrinks.
			global_position = get_global_mouse_position() + drag_offset * (depth_scale / grab_scale)

		State.EATEN, State.ESCAPED:
			pass


# True if this animal's body shape, moved to the given body position, would
# overlap anything on obstacle_mask.
func is_blocked_at(body_position: Vector2) -> bool:
	if obstacle_mask == 0:
		return false
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body_shape.shape
	query.transform = body_shape.global_transform.translated(body_position - global_position)
	query.collision_mask = obstacle_mask
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


# If this falling animal is resting on top of an obstacle, push it sideways off
# the edge. Gravity alone can leave it balanced on a shallow curve.
func slide_off_obstacles():
	if obstacle_mask == 0:
		return

	# Probe just below the animal for an obstacle surface it's standing on.
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body_shape.shape
	query.transform = body_shape.global_transform.translated(Vector2(0.0, 2.0))
	query.collision_mask = obstacle_mask
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	var contact := get_world_2d().direct_space_state.get_rest_info(query)
	if contact.is_empty():
		return

	# Normal points from the obstacle toward the animal. Only react to surfaces
	# underneath it, not obstacles it is falling past on the side.
	var normal: Vector2 = contact.normal
	if normal.y > -0.1:
		return

	# Slide down the slope; at the very top, slide away from the contact point.
	var direction := signf(normal.x)
	if absf(normal.x) < 0.05:
		direction = signf(global_position.x - contact.point.x)
	if direction == 0.0:
		direction = [-1.0, 1.0].pick_random()

	if linear_velocity.x * direction < obstacle_slide_speed:
		linear_velocity.x = direction * obstacle_slide_speed


# ----------------------------
# EATING
# ----------------------------

func _on_eaten_hurtbox_area_entered(area):
	change_state(State.EATEN)
