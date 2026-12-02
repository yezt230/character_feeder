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
## The gopher clings to the ground, so it's plucked rather than simply picked
## up: the player clicks it, keeps holding, drags the mouse out of its
## DragArea, and keeps it held out there until DragReleaseTimer finishes. Only
## then is it dragged like any other Draggable (see PluckState).
##
## Picking the gopher up interrupts the spell; it starts again from IDLE once
## it lands. The first time it's picked up, it leaves its hole behind.
##
## AuraField (Area2D, layer 7 "ProtectionAura") detects Draggable bodies
## (mask: layer 4). It always tracks who is in range; protection is only
## applied while spellcasting.

## His behaviour while on the ground.
enum SpellState {
	IDLE,
	SPELLCASTING,
	## Climbing back out of his hole after being eaten ("respawning"
	## animation). Can't cast or be plucked; becomes IDLE when it finishes.
	RESPAWNING,
}

## Progress of the player pulling the gopher out of its hole.
enum PluckState {
	## Not being pulled.
	NONE,
	## Clicked and held, mouse still inside DragArea.
	HOLDING,
	## Held with the mouse outside DragArea; DragReleaseTimer is running.
	PULLING,
}

@export_group("Staff Glow")
@export var glow_fade_in_time: float = 0.3
@export var glow_fade_out_time: float = 0.1

@onready var gopher_animations: AnimationPlayer = $GopherAnimations
@onready var spell_cast_timer: Timer = $SpellCastTimer
@onready var staff_glow: CanvasItem = $Sprite2D/StaffGlow
@onready var hands_sprite : Sprite2D= $HandsOverHoleSprite
@onready var drag_release_timer: Timer = $Timers/DragReleaseTimer
@onready var respawn_timer: Timer = $Timers/RespawnTimer
@onready var pluck_progress_ring: MouseProgressRing = $PluckProgressRing
@onready var sweat_drops: Node2D = $SweatDrops
@onready var beaver_sprite = $Sprite2D
@onready var pluck_audio = $PluckAudio

var spell_state: SpellState = SpellState.IDLE
var permanent_position : Vector2
var reset_scale : Vector2
var reset_skew : float
var pluck_state: PluckState = PluckState.NONE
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
	reset_scale = beaver_sprite.scale
	reset_skew = beaver_sprite.skew
	print(reset_skew)


func _on_grabbed():
	spell_cast_timer.stop()
	_end_spell()
	_leave_hole_behind()
	_reset_sprite_transform()
	gopher_animations.play("dragging")


func _on_falling():
	_reset_sprite_transform()
	gopher_animations.play("dragging")


func _on_landed():
	# Always restart the spell cycle from IDLE.
	spell_state = SpellState.IDLE
	_enter_spell_state(spell_state)
	spell_cast_timer.paused = false
	spell_cast_timer.start()
	poof_and_reposition()


func _on_eaten():
	_end_spell()
	spell_cast_timer.stop()
	change_pluck_state(PluckState.NONE)
	# Draggable hides him (free_when_eaten is off); he comes back after
	# RespawnTimer, climbing out of his hole.
	respawn_timer.start()


func _on_returned_to_play():
	change_spell_state(SpellState.RESPAWNING)


## Can't be plucked while climbing back out of his hole.
func can_be_grabbed() -> bool:
	return spell_state != SpellState.RESPAWNING


# Label shows the most specific state: being pulled (HOLDING / PULLING),
# then the spell state on the ground, then Draggable's (DRAGGING, FALLING...).
func get_state_text() -> String:
	if pluck_state != PluckState.NONE:
		return PluckState.keys()[pluck_state]
	if is_grounded():
		return SpellState.keys()[spell_state]
	return super()


func _exit_tree():
	unprotect_all()


func _process(_delta):
	_update_reveal_origin()


# The reveal shader (core/effects/reveal.gdshader) on the sprite measures its
# cut line from the gopher's origin, i.e. his hole. Keep it told where that is.
func _update_reveal_origin():
	var reveal_material := beaver_sprite.material as ShaderMaterial
	if reveal_material != null:
		reveal_material.set_shader_parameter("reveal_origin_y", global_position.y)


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
			_reset_sprite_transform()
			gopher_animations.play("idle")
		SpellState.SPELLCASTING:
			gopher_animations.play("summoning")
			set_staff_glow(true)
			protect_all()
		SpellState.RESPAWNING:
			spell_cast_timer.stop()
			_reset_sprite_transform()
			gopher_animations.play("respawning")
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
	if not is_grounded() or spell_state == SpellState.RESPAWNING:
		return
	if spell_state == SpellState.IDLE:
		change_spell_state(SpellState.SPELLCASTING)
	else:
		change_spell_state(SpellState.IDLE)


# ----------------------------
# RESPAWNING
# ----------------------------

func _on_respawn_timer_timeout():
	# Back at his hole, then climb out.
	poof_and_reposition()
	return_to_play()


func _on_gopher_animations_animation_finished(anim_name: StringName):
	if anim_name == &"respawning" and spell_state == SpellState.RESPAWNING:
		change_spell_state(SpellState.IDLE)
		spell_cast_timer.paused = false
		spell_cast_timer.start()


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
	

# ----------------------------
# PLUCKING (pulling the gopher out of its hole)
# ----------------------------

# Draggable calls this when the gopher is clicked and may be grabbed.
func _evaluate_grab_conditions():
	# Only a gopher standing on the ground clings to it; one that's falling
	# can be caught straight away.
	if not is_grounded():
		_successfully_grabbed()
		return
	change_pluck_state(PluckState.HOLDING)


# Mouse button released anywhere: letting go before the timer finishes fails.
func _on_grab_released():
	change_pluck_state(PluckState.NONE)


func _on_drag_area_mouse_exited():
	if pluck_state == PluckState.HOLDING:
		change_pluck_state(PluckState.PULLING)


func _on_drag_area_mouse_entered():
	# Must stay outside the whole time: coming back in resets the pull.
	if pluck_state == PluckState.PULLING:
		change_pluck_state(PluckState.HOLDING)


func _on_drag_release_timer_timeout():
	if pluck_state != PluckState.PULLING:
		return
	# Conditions may have changed during the pull (e.g. another gopher's aura).
	if is_grounded() and not is_protected() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		# Plucked: start dragging first, so leaving PULLING doesn't resume the
		# ground behaviour (he keeps struggling while carried).
		_successfully_grabbed()
	change_pluck_state(PluckState.NONE)


func change_pluck_state(new_state: PluckState):
	if pluck_state == new_state:
		return
	_exit_pluck_state(pluck_state)
	pluck_state = new_state
	_enter_pluck_state(pluck_state)


func _enter_pluck_state(new_state: PluckState):
	match new_state:
		PluckState.PULLING:
			# He can't cast while being pulled on: end any spell and hold the
			# spell timer so it can't switch the animation mid-pull.
			spell_cast_timer.paused = true
			_end_spell()
			_reset_sprite_transform()
			gopher_animations.play("struggling")
			hands_sprite.visible = true
			drag_release_timer.start()
			# Ring around the cursor fills up as DragReleaseTimer runs.
			pluck_progress_ring.show()
			set_sweating(true)
	update_state_label()


func _exit_pluck_state(old_state: PluckState):
	match old_state:
		PluckState.PULLING:
			drag_release_timer.stop()
			pluck_progress_ring.hide()
			set_sweating(false)
			hands_sprite.visible = false
			pluck_audio.play()
			# Pull abandoned while still in the hole: back to normal. (After a
			# successful pluck he's already DRAGGING, so this is skipped.)
			if is_grounded():
				_resume_after_pull()


# Cartoon sweat drops off the top-left of his head while being pulled on.
# SweatDrops holds one CPUParticles2D per drop (up, up-left, left), so the
# three are always spread evenly across the arc; each emits one drop per
# second, and restarting them together keeps them in sync.
# Stopping lets drops already in the air finish fading out.
func set_sweating(on: bool):
	for emitter in sweat_drops.get_children():
		if emitter is CPUParticles2D or emitter is GPUParticles2D:
			if on:
				emitter.restart()
			emitter.emitting = on


# Restarts the spell cycle from IDLE after a pull that didn't succeed.
func _resume_after_pull():
	spell_state = SpellState.IDLE
	_enter_spell_state(spell_state)
	spell_cast_timer.paused = false
	spell_cast_timer.start()


# Undo scale/skew left on the sprite by the idle (squash) and summoning (sway)
# animations, for animations that don't key them (e.g. "struggling").
func _reset_sprite_transform():
	beaver_sprite.scale = reset_scale
	beaver_sprite.skew = reset_skew
