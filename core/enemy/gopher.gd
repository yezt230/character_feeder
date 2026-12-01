class_name Gopher
extends Draggable
## Stationary support enemy (gopher priest). Dragging, falling, eating, depth
## and protection come from Draggable; this class adds spellcasting.
##
## Its own state machine (SpellState: IDLE / SPELLCASTING) runs while it's
## GROUNDED. The SpellCastTimer toggles between the two. While spellcasting,
## its staff glows and every other Draggable inside its AuraField is protected:
## it can't be picked up, and shows its green bubble.
##
## Picking the gopher up interrupts the spell; it starts again from IDLE once
## it lands. The first time it's picked up, it leaves its hole behind.
##
## AuraField (Area2D, layer 7 "ProtectionAura") detects Draggable bodies
## (mask: layer 4). It always tracks who is in range; protection is only
## applied while spellcasting.

enum SpellState {
	IDLE,
	SPELLCASTING,
}

@export_group("Staff Glow")
@export var glow_fade_in_time: float = 0.3
@export var glow_fade_out_time: float = 0.1

@onready var gopher_animations: AnimationPlayer = $GopherAnimations
@onready var spell_cast_timer: Timer = $SpellCastTimer
@onready var staff_glow: CanvasItem = $Sprite2D/StaffGlow
@onready var sprite_2d = $Sprite2D

var spell_state: SpellState = SpellState.IDLE
var permanent_position : Vector2
var reset_scale : Vector2
var reset_skew : float
# Draggables currently inside the AuraField (protected only while spellcasting).
var _in_aura: Dictionary = {}
var _glow_tween: Tween
var _left_hole: bool = false


# ----------------------------
# DRAGGABLE HOOKS
# ----------------------------

func _on_ready():
	staff_glow.visible = false
	staff_glow.modulate.a = 0.0
	spell_cast_timer.stop()
	permanent_position = global_position
	reset_scale = sprite_2d.scale
	reset_skew = sprite_2d.skew
	print(reset_skew)


func _on_grabbed():
	spell_cast_timer.stop()
	_end_spell()
	_leave_hole_behind()
	gopher_animations.play("struggling")


func _on_falling():
	gopher_animations.play("struggling")


func _on_landed():
	# Always restart the spell cycle from IDLE.
	spell_state = SpellState.IDLE
	_enter_spell_state(spell_state)
	spell_cast_timer.start()
	poof_and_reposition()


func _on_eaten():
	_end_spell()


func get_state_text() -> String:
	if is_grounded():
		return SpellState.keys()[spell_state]
	return super()


func _exit_tree():
	unprotect_all()


# ----------------------------
# SPELL STATE MACHINE
# ----------------------------

func change_spell_state(new_state: SpellState):
	if not is_grounded() or spell_state == new_state:
		return
	_exit_spell_state(spell_state)
	spell_state = new_state
	_enter_spell_state(spell_state)


func _enter_spell_state(new_state: SpellState):
	match new_state:
		SpellState.IDLE:
			gopher_animations.play("idle")
			sprite_2d.scale = reset_scale
			sprite_2d.skew = reset_skew
		SpellState.SPELLCASTING:
			gopher_animations.play("summoning")
			set_staff_glow(true)
			protect_all()
	update_state_label()


func _exit_spell_state(old_state: SpellState):
	match old_state:
		SpellState.SPELLCASTING:
			set_staff_glow(false)
			unprotect_all()


# Stops any spell in progress (glow off, protection removed) without needing
# to be grounded, e.g. when picked up or eaten.
func _end_spell():
	if spell_state == SpellState.SPELLCASTING:
		_exit_spell_state(spell_state)
	spell_state = SpellState.IDLE


func _on_spell_cast_timer_timeout():
	if not is_grounded():
		return
	if spell_state == SpellState.IDLE:
		change_spell_state(SpellState.SPELLCASTING)
	else:
		change_spell_state(SpellState.IDLE)


# ----------------------------
# AURA
# ----------------------------

func _on_aura_field_body_entered(body: Node2D):
	var target := body as Draggable
	if target == null or target == self:
		return
	_in_aura[target] = true
	if spell_state == SpellState.SPELLCASTING:
		target.add_protector(self)


func _on_aura_field_body_exited(body: Node2D):
	var target := body as Draggable
	if target == null or target == self:
		return
	_in_aura.erase(target)
	if is_instance_valid(target):
		target.remove_protector(self)


# Protects everything currently in the aura (spell starts).
func protect_all():
	for target in _in_aura.keys():
		if is_instance_valid(target):
			target.add_protector(self)
		else:
			_in_aura.erase(target)


# Removes this gopher's protection from everything in the aura (spell ends).
func unprotect_all():
	for target in _in_aura.keys():
		if is_instance_valid(target):
			target.remove_protector(self)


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


# ----------------------------
# HOLE
# ----------------------------

# The hole sprites stay where the gopher came out of the ground, as scenery.
# Once they're no longer the gopher's children, tree order can't keep the
# gopher between them, so they get draw layers just around the gopher's depth
# at the hole: rear one layer below, front one layer above.
func _leave_hole_behind():
	if _left_hole:
		return
	_left_hole = true
	var hole_z := int(permanent_position.y + foot_offset)
	var hole_layers := {"HoleRearSprite": hole_z - 1, "HoleFrontSprite": hole_z + 1}
	for hole_name in hole_layers:
		var hole := get_node_or_null(hole_name) as Node2D
		if hole == null:
			continue
		hole.reparent(get_parent())
		hole.z_index = hole_layers[hole_name]


func poof_and_reposition():
	global_position = permanent_position
	# Sort at the hole's depth again (dragging set ground_y to the predator's
	# depth line), so the gopher draws between the rear and front hole sprites.
	ground_y = permanent_position.y + foot_offset
	apply_depth_scale()
	
