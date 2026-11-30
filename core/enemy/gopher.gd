class_name Gopher
extends Node2D
## Stationary support enemy. Its SpellCastTimer toggles it between IDLE and
## SPELLCASTING. While spellcasting, its staff glows and every animal whose feet
## are inside its aura is protected: it can't be picked up, and shows a green
## bubble (see Edible.add_protector()).

@onready var gopher_animations = $GopherAnimations
@onready var state_label = $StateLabel
@onready var staff_glow: CanvasItem = $Sprite2D/StaffGlow

enum State {
	IDLE,
	SPELLCASTING
}

@export_group("Aura")
## Sideways radius of the protective aura, in screen pixels, measured from the
## gopher's origin (its feet).
@export var aura_radius: float = 260.0
## The aura is an ellipse on the ground: its depth (vertical) radius is
## aura_radius times this, matching the field's perspective.
@export_range(0.1, 1.0, 0.05) var aura_depth_ratio: float = 0.5
@export var glow_fade_in_time: float = 0.3
@export var glow_fade_out_time: float = 0.1

var current_state: State = State.IDLE
var playfield: Playfield

# Edibles currently protected by this gopher.
var _protected: Dictionary = {}
var _glow_tween: Tween


func _ready():
	playfield = get_tree().get_first_node_in_group("playfield") as Playfield
	staff_glow.visible = false
	staff_glow.modulate.a = 0.0


func _process(delta):
	state_label.text = State.keys()[current_state]


func _physics_process(_delta):
	if current_state == State.SPELLCASTING:
		update_aura()


func _exit_tree():
	release_all()


func _on_spell_cast_timer_timeout():
	toggle_spellcasting_state()


func toggle_spellcasting_state():
	if current_state == State.IDLE:
		gopher_animations.play("summoning")
		current_state = State.SPELLCASTING
		set_staff_glow(true)
		update_aura()
	else:
		gopher_animations.play("idle")
		current_state = State.IDLE
		set_staff_glow(false)
		release_all()


# ----------------------------
# AURA
# ----------------------------

## True if a global ground point (e.g. an animal's feet) is inside the aura.
func is_in_aura(point: Vector2) -> bool:
	var offset := point - global_position
	var depth_radius := aura_radius * aura_depth_ratio
	return pow(offset.x / aura_radius, 2.0) + pow(offset.y / depth_radius, 2.0) <= 1.0


# Protects edibles that entered the aura and releases ones that left it.
func update_aura():
	if playfield == null:
		return

	var in_range := {}
	for edible in playfield.get_edibles():
		if is_in_aura(edible.get_feet_position()):
			in_range[edible] = true

	for edible in _protected.keys():
		if not in_range.has(edible):
			if is_instance_valid(edible):
				edible.remove_protector(self)
			_protected.erase(edible)

	for edible in in_range:
		if not _protected.has(edible):
			edible.add_protector(self)
			_protected[edible] = true


func release_all():
	for edible in _protected:
		if is_instance_valid(edible):
			edible.remove_protector(self)
	_protected.clear()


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
