class_name Gopher
extends Node2D
## Stationary support enemy. Its SpellCastTimer toggles it between IDLE and
## SPELLCASTING. While spellcasting, its staff glows and every animal inside its
## AuraField is protected: it can't be picked up, and shows a green bubble
## (see Edible.add_protector()).
##
## AuraField (Area2D, layer 7 "ProtectionAura") detects animals' bodies
## (mask: layer 4). It always tracks who is in range; protection is only
## applied while spellcasting.

@onready var gopher_animations = $GopherAnimations
@onready var state_label = $StateLabel
@onready var staff_glow: CanvasItem = $Sprite2D/StaffGlow

var mouse_is_over : bool = false

enum State {
	IDLE,
	SPELLCASTING,
	DRAGGING
}

@export_group("Depth")
## Distance from the gopher's origin down to where it meets the ground, in
## pixels. Its depth is the screen Y of that point. 0 = the origin (where its
## spawn Marker2D is) is the ground point.
@export var ground_offset: float = 0.0

@export_group("Staff Glow")
@export var glow_fade_in_time: float = 0.3
@export var glow_fade_out_time: float = 0.1

var current_state: State = State.IDLE

# Edibles currently inside the AuraField (protected only while spellcasting).
var _in_aura: Dictionary = {}
var _glow_tween: Tween


func _ready():
	staff_glow.visible = false
	staff_glow.modulate.a = 0.0
	apply_depth()


# Pseudo-3D draw order, using the same rule as the animals (Edible sets its
# z_index to its feet's screen Y). Wherever the path passes the gopher's X, the
# enemies walking it have their feet at the path's Y there, so a gopher whose
# Y is smaller than the path's (farther back) draws under them, and a gopher
# whose Y is larger (closer) draws over them. The predator and seat use the
# same scale, so the gopher sorts correctly against them too. Size is unchanged.
func apply_depth():
	z_index = int(global_position.y + ground_offset)


#func _process(delta):
	#state_label.text = State.keys()[current_state]


func _input(event):
	pass
	#if event is InputEventMouseButton:
		#if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
#
			#if current_state == State.DRAGGING:
				#change_state(State.FALLING)

# ----------------------------
# STATE MACHINE
# ----------------------------

func change_state(new_state: State):
	if current_state == new_state:
		return

	#if current_state == State.EATEN or current_state == State.ESCAPED:
		#return

	#exit_state(current_state)

	current_state = new_state
	enter_state(current_state)


func enter_state(state: State):
	state_label.text = str(state)
	match state:
		State.IDLE:
			# Grounded animals are moved by hand, not by physics.
			#freeze = true
			#linear_velocity = Vector2.ZERO
			gopher_animations.play("idle")

		State.SPELLCASTING:
			#freeze = true
			# Field movement drives the scale directly from here on.
			#stop_depth_scale_tween()
			gopher_animations.play("summoning")

		State.DRAGGING:
			return
			#freeze = false
			#edible_frame_controller.animal_in_air()

		State.DRAGGING:
			#freeze = true
			#linear_velocity = Vector2.ZERO
			#z_index = DRAG_Z_INDEX
			## Bring the animal to the neutral (predator) depth: it grows if it was
			## farther away, shrinks if it was closer. It will land at this depth.
			#grab_scale = depth_scale
			#ground_y = get_neutral_depth()
			#stop_depth_scale_tween()
			#depth_scale_tween = create_tween()
			#depth_scale_tween.tween_method(set_depth_scale, depth_scale, get_scale_at(ground_y), grab_scale_duration) \
				#.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			#edible_frame_controller.animal_dragging()
			#mover.on_grabbed()

		#State.EATEN:
			#eaten.emit()
			#queue_free()

		#State.ESCAPED:
			#escaped.emit()
			#queue_free()



func _exit_tree():
	unprotect_all()


func _on_spell_cast_timer_timeout():
	toggle_spellcasting_state()


func toggle_spellcasting_state():
	if current_state == State.IDLE:
		current_state = State.SPELLCASTING
		set_staff_glow(true)
		protect_all()
	else:
		current_state = State.IDLE
		set_staff_glow(false)
		unprotect_all()


# ----------------------------
# AURA
# ----------------------------

func _on_aura_field_body_entered(body: Node2D):
	var edible := body as Edible
	if edible == null:
		return
	_in_aura[edible] = true
	if current_state == State.SPELLCASTING:
		edible.add_protector(self)


func _on_aura_field_body_exited(body: Node2D):
	var edible := body as Edible
	if edible == null:
		return
	_in_aura.erase(edible)
	if is_instance_valid(edible):
		edible.remove_protector(self)


# Protects every animal currently in the aura (spell starts).
func protect_all():
	for edible in _in_aura.keys():
		if is_instance_valid(edible):
			edible.add_protector(self)
		else:
			_in_aura.erase(edible)


# Removes this gopher's protection from every animal in the aura (spell ends).
func unprotect_all():
	for edible in _in_aura.keys():
		if is_instance_valid(edible):
			edible.remove_protector(self)


# ----------------------------
# STAFF GLOW
# ----------------------------

func set_staff_glow(on: bool):
	if _glow_tween:
		_glow_tween.kill()
	_glow_tween = create_tween()
	if on:
		staff_glow.visible = true
		_glow_tween.tween_property(staff_glow, "modulate:a", 1.0, glow_fade_in_time)
	else:
		_glow_tween.tween_property(staff_glow, "modulate:a", 0.0, glow_fade_out_time)
		_glow_tween.tween_callback(staff_glow.hide)


func _on_grab_area_mouse_entered():
	mouse_is_over = true
	print("mouse entered")


func _on_grab_area_mouse_exited():
	mouse_is_over = false
	print("mouse exited")


func _on_grab_area_input_event(viewport, event, shape_idx):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:

			#if current_state == State.EATEN or current_state == State.ESCAPED:
				#return
#
			## Protected animals (e.g. inside a spellcasting Gopher's aura)
			## can't be picked up.
			#if is_protected():
				#return

			drag_offset = global_position - get_global_mouse_position()

			change_state(State.DRAGGING)

			get_viewport().set_input_as_handled()
