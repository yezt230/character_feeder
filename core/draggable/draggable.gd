class_name Draggable
extends RigidBody2D
## Base class for anything the player can pick up and feed to the predator
## (Edible, Gopher, ...).
##
## Draggable owns everything every enemy shares: the DRAGGING / FALLING /
## GROUNDED / EATEN state machine, click-and-drag input, landing back on the
## field, pseudo-3D depth (draw order and optional scaling), sliding off
## obstacles, and protection (e.g. from a Gopher's aura).
##
## Subclasses add their own behaviour with their own state machine, which only
## runs while the Draggable is GROUNDED. They plug in through the hooks below
## (_on_ready, _on_grabbed, _on_falling, _on_landed, _ground_physics_process,
## _on_eaten, can_be_grabbed). Don't override _ready, _physics_process or
## _input in subclasses: Draggable needs them.
##
## Required children:
##   CollisionShape2D - body shape for falling physics (walls, obstacles).
##   DragArea         - Area2D that receives clicks (layer 5 "EdibleDrag").
##   EatenHurtbox     - Area2D touched by the predator's mouth (layer 3, mask 2).
## Optional children:
##   ProtectionBubble - Node2D shown while protected.
##   StateLabel       - Label showing the current state (debugging).

signal eaten
signal state_changed(new_state: State)

enum State {
	## On the field. The subclass's own behaviour runs here.
	GROUNDED,
	## Held by the player.
	DRAGGING,
	## Dropped, falling back to the field under physics.
	FALLING,
	## Fed to the predator (removed).
	EATEN,
	## Left play some other way, e.g. an Edible reaching the end of its path.
	REMOVED,
}

const DRAG_Z_INDEX: int = 4000

# ----------------------------
# PSEUDO-3D FIELD
# ----------------------------
# The walkable field (owned by the Playfield) is the full screen width and the
# bottom portion of the screen height. A Draggable's "depth" is the screen Y of
# its feet within that band: higher on screen = farther away, lower = closer.
# Its z_index follows its feet Y so closer things draw over farther ones.

@export_group("Depth")
## Scale all direct Node2D children with depth (smaller farther away).
## Off = always drawn at its authored size; depth still sets draw order.
@export var scale_with_depth: bool = true
## Visual scale at the back (top) of the field.
@export var far_scale: float = 0.55
## Visual scale at the front (bottom) of the field.
@export var near_scale: float = 1.1
## Distance from the body's origin down to its feet, at scale 1.
@export var foot_offset: float = 0.0
## How long the grow/shrink to the neutral depth takes when grabbed.
@export var grab_scale_duration: float = 0.5

@export_group("Spawning")
## Start standing on the ground, with global_position as the feet position,
## instead of falling in from above to a random spot on the field.
@export var spawn_grounded: bool = false

@export_group("Eating")
## Free the node when it's eaten. Turn off for things that come back
## (e.g. a Gopher respawning): it's hidden and taken out of play instead,
## until return_to_play() is called.
@export var free_when_eaten: bool = true

@export_group("Obstacles")
## Physics layers that count as solid obstacles (e.g. the predator's body).
## Falling Draggables collide with them through physics and slide off them.
@export_flags_2d_physics var obstacle_mask: int = 32
## Sideways speed at which a falling Draggable slides off the top of an
## obstacle, so nothing can sit on top of the predator.
@export var obstacle_slide_speed: float = 250.0

@export_group("Protection")
## How long the protection bubble takes to fade in/out.
@export var bubble_fade_time: float = 0.2

@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var drag_area: Area2D = $DragArea
@onready var hurtbox: Area2D = $EatenHurtbox
@onready var protection_bubble: Node2D = get_node_or_null("ProtectionBubble")
@onready var state_label: Label = get_node_or_null("StateLabel")

var state: State = State.FALLING
## The Playfield this lives in. Set before entering the tree, or found via the
## "playfield" group.
var playfield: Playfield

var drag_offset := Vector2.ZERO
## Feet Y of the spot on the field this stands on / will land on.
var ground_y: float
var depth_scale: float = 1.0
var depth_scale_tween: Tween
# Scale at the moment of grabbing, so the grabbed point stays under the cursor.
var grab_scale: float = 1.0

# Original transforms of depth-scaled children, so scaling is relative.
var _base_scales: Dictionary = {}
var _base_positions: Dictionary = {}

# Sources currently protecting this (e.g. Gopher auras). While any are active
# it can't be picked up. Keyed by source so overlapping auras stack.
var _protectors: Dictionary = {}
var _bubble_tween: Tween


func _ready():
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC

	if playfield == null:
		playfield = get_tree().get_first_node_in_group("playfield") as Playfield
	assert(playfield != null, "%s needs a Playfield in the scene." % name)
	playfield.register_draggable(self)

	for child in get_children():
		if child is Node2D:
			_base_scales[child] = child.scale
			_base_positions[child] = child.position

	drag_area.input_event.connect(_on_drag_area_input_event)
	hurtbox.area_entered.connect(_on_eaten_hurtbox_area_entered)
	if protection_bubble != null:
		protection_bubble.visible = false

	_on_ready()

	if spawn_grounded:
		ground_y = global_position.y
		state = State.GROUNDED
	else:
		var field := get_field_rect()
		ground_y = randf_range(field.position.y, field.end.y)
		state = State.FALLING
	apply_depth_scale()
	if spawn_grounded:
		set_feet_y(ground_y)

	_enter_state(state)


# ----------------------------
# HOOKS (override in subclasses)
# ----------------------------

## Setup, after Draggable is initialised and before the first state is entered.
func _on_ready():
	pass


## The player picked it up (entered DRAGGING).
func _on_grabbed():
	pass


## It started falling: dropped by the player, or spawned in the air.
func _on_falling():
	pass


## It arrived on the field (entered GROUNDED), including when spawned grounded.
## Start the subclass's own state machine here.
func _on_landed():
	pass


## Every physics frame while GROUNDED. Run the subclass's own behaviour here.
func _ground_physics_process(_delta: float):
	pass


## It's being fed to the predator, just before `eaten` is emitted and it's
## freed (or, with free_when_eaten off, hidden).
func _on_eaten():
	pass


## It was brought back with return_to_play() (after being eaten with
## free_when_eaten off). It's GROUNDED again; start its behaviour here.
func _on_returned_to_play():
	pass


## The player clicked it and it's allowed to be grabbed. By default it's
## picked up right away; override to require more first (e.g. the Gopher must
## be pulled out of its hole), then call _successfully_grabbed().
## drag_offset already holds the clicked point, so the same spot ends up under
## the cursor whenever the grab succeeds.
func _evaluate_grab_conditions():
	_successfully_grabbed()


## Starts dragging (enters DRAGGING).
func _successfully_grabbed():
	if is_gone() or state == State.DRAGGING:
		return
	change_state(State.DRAGGING)


## The left mouse button was released anywhere (before Draggable drops it,
## if it was being dragged). Use it to cancel a grab that's still in progress.
func _on_grab_released():
	pass


## Extra per-class rule for whether the player may pick it up right now.
## (Protection is already checked by Draggable.)
func can_be_grabbed() -> bool:
	return true


## Text for the optional StateLabel. Subclasses can include their own state.
func get_state_text() -> String:
	return State.keys()[state]


# ----------------------------
# STATE MACHINE
# ----------------------------

func change_state(new_state: State):
	if state == new_state or is_gone():
		return
	_exit_state(state)
	state = new_state
	_enter_state(state)
	state_changed.emit(state)


func is_gone() -> bool:
	return state == State.EATEN or state == State.REMOVED


func is_grounded() -> bool:
	return state == State.GROUNDED


## Takes it out of play without it being eaten (e.g. an Edible escaping).
func remove_from_play():
	change_state(State.REMOVED)


## Brings back something that was eaten with free_when_eaten off: shown again,
## collisions and clicks restored, and put straight into GROUNDED at its
## current position. Calls _on_returned_to_play() instead of _on_landed().
func return_to_play():
	if state != State.EATEN:
		return
	_set_in_play(true)
	state = State.GROUNDED
	freeze = true
	linear_velocity = Vector2.ZERO
	ground_y = get_feet_y()
	apply_depth_scale()
	_on_returned_to_play()
	update_state_label()
	state_changed.emit(state)


# Hides it and switches off its body, eaten hurtbox and clicks (or back on).
# Deferred, since being eaten happens during a physics callback.
func _set_in_play(on: bool):
	visible = on
	if not on:
		set_deferred("freeze", true)
		linear_velocity = Vector2.ZERO
	body_shape.set_deferred("disabled", not on)
	hurtbox.set_deferred("monitoring", on)
	drag_area.input_pickable = on


func _enter_state(new_state: State):
	match new_state:
		State.GROUNDED:
			# Grounded things are moved by code, not by physics.
			freeze = true
			linear_velocity = Vector2.ZERO
			z_index = int(ground_y)
			_on_landed()

		State.FALLING:
			freeze = false
			_on_falling()

		State.DRAGGING:
			freeze = true
			linear_velocity = Vector2.ZERO
			z_index = DRAG_Z_INDEX
			# Bring it to the neutral (predator) depth: it grows if it was
			# farther away, shrinks if it was closer. It will land at this depth.
			grab_scale = depth_scale
			ground_y = get_neutral_depth()
			stop_depth_scale_tween()
			depth_scale_tween = create_tween()
			depth_scale_tween.tween_method(set_depth_scale, depth_scale, get_scale_at(ground_y), grab_scale_duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_on_grabbed()

		State.EATEN:
			_on_eaten()
			eaten.emit()
			if free_when_eaten:
				queue_free()
			else:
				_set_in_play(false)

		State.REMOVED:
			queue_free()

	update_state_label()


func _exit_state(old_state: State):
	match old_state:
		State.DRAGGING:
			freeze = false
			z_index = int(ground_y)


func update_state_label():
	if state_label != null:
		state_label.text = get_state_text()


# ----------------------------
# INPUT
# ----------------------------

# Clicks are picked up by DragArea, not the physics body, so the grab area can
# be shaped independently of the body's collision shape.
func _on_drag_area_input_event(_viewport, event, _shape_idx):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if is_gone() or state == State.DRAGGING:
			return
		if is_protected() or not can_be_grabbed():
			return

		# The click is used by this Draggable, even if the grab completes later.
		get_viewport().set_input_as_handled()
		drag_offset = global_position - get_global_mouse_position()
		_evaluate_grab_conditions()


func _input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_on_grab_released()
		if state == State.DRAGGING:
			change_state(State.FALLING)


# ----------------------------
# PHYSICS
# ----------------------------

func _physics_process(delta):
	match state:
		State.GROUNDED:
			_ground_physics_process(delta)

		State.FALLING:
			slide_off_obstacles()
			# Land once the feet reach this spot on the field.
			if linear_velocity.y >= 0.0 and get_feet_y() >= ground_y:
				set_feet_y(ground_y)
				change_state(State.GROUNDED)

		State.DRAGGING:
			# Scale the grab offset with the body so the spot that was clicked
			# stays under the cursor while it grows/shrinks.
			global_position = get_global_mouse_position() + drag_offset * (depth_scale / grab_scale)


# True if the body shape, moved to the given body position, would overlap
# anything on obstacle_mask.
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


# If falling and resting on top of an obstacle, push sideways off the edge.
# Gravity alone can leave it balanced on a shallow curve.
func slide_off_obstacles():
	if obstacle_mask == 0:
		return

	# Probe just below for an obstacle surface it's standing on.
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body_shape.shape
	query.transform = body_shape.global_transform.translated(Vector2(0.0, 2.0))
	query.collision_mask = obstacle_mask
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	var contact := get_world_2d().direct_space_state.get_rest_info(query)
	if contact.is_empty():
		return

	# Normal points from the obstacle toward this body. Only react to surfaces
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

func _on_eaten_hurtbox_area_entered(_area: Area2D):
	change_state(State.EATEN)


# ----------------------------
# PROTECTION
# ----------------------------

## Starts protecting this from being picked up (shows the bubble, if any).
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
	if protection_bubble == null:
		return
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


# ----------------------------
# FIELD / PERSPECTIVE HELPERS
# ----------------------------

func get_field_rect() -> Rect2:
	return playfield.get_field_rect()


## 0 at the back of the field, 1 at the front.
func get_depth_t(feet_y: float) -> float:
	var field := get_field_rect()
	return clampf(inverse_lerp(field.position.y, field.end.y, feet_y), 0.0, 1.0)


func get_scale_at(feet_y: float) -> float:
	if not scale_with_depth:
		return 1.0
	return lerpf(far_scale, near_scale, get_depth_t(feet_y))


func get_neutral_depth() -> float:
	return playfield.get_neutral_depth()


## Snaps scale (if enabled) and draw order to the current ground depth.
func apply_depth_scale():
	set_depth_scale(get_scale_at(ground_y))
	# Closer things draw over farther ones (dragged ones draw on top of all).
	if state != State.DRAGGING:
		z_index = int(ground_y)


func set_depth_scale(value: float):
	depth_scale = value
	if not scale_with_depth:
		return
	for child in _base_scales:
		if is_instance_valid(child) and child.get_parent() == self:
			child.scale = _base_scales[child] * depth_scale
			child.position = _base_positions[child] * depth_scale


func stop_depth_scale_tween():
	if depth_scale_tween:
		depth_scale_tween.kill()


func get_feet_y() -> float:
	return global_position.y + foot_offset * depth_scale


func set_feet_y(feet_y: float):
	global_position.y = feet_y - foot_offset * depth_scale


func get_feet_position() -> Vector2:
	return Vector2(global_position.x, get_feet_y())
