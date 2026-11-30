class_name Gopher
extends Node2D

@onready var gopher_animations = $GopherAnimations
@onready var state_label = $StateLabel

enum State {
	IDLE,
	SPELLCASTING
}

var current_state: State = State.IDLE


func _process(delta):
	state_label.text = State.keys()[current_state]


func _on_spell_cast_timer_timeout():
	toggle_spellcasting_state()


func toggle_spellcasting_state():
	if current_state == State.IDLE:
		gopher_animations.play("summoning")
		current_state = State.SPELLCASTING
	else:
		gopher_animations.play("idle")
		current_state = State.IDLE
