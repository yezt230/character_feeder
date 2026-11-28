extends GameMode
## Tower Defense level runner. The rules here are shared by every level:
## enemies follow paths from A to B; feed them to the predator before they get
## there. Each one that reaches B costs lives (EnemyType.lives_cost). Clear
## every wave to win; run out of lives to lose.
##
## The level itself (paths, waves, enemies, lives) comes from a TDLevel scene,
## normally chosen in the level select and handed over by SceneManager.

## Level to run when this scene is played directly (Run Current Scene / F6),
## for testing. Ignored when a level was picked in the level select.
@export var test_level_scene: PackedScene

@onready var wave_spawner: WaveSpawner = $WaveSpawner
@onready var level_label: Label = %LevelLabel
@onready var wave_label: Label = %WaveLabel
@onready var lives_label: Label = %LivesLabel
@onready var score_label: Label = %ScoreLabel
@onready var wave_banner: Label = %WaveBanner
@onready var end_panel: Control = %EndPanel
@onready var end_label: Label = %EndLabel

var level: TDLevel
var level_entry: TDLevelEntry
var lives: int = 0
var score: int = 0
var game_over: bool = false
var banner_tween: Tween


func _start_mode():
	end_panel.visible = false
	wave_banner.modulate.a = 0.0

	level_entry = SceneManager.current_td_level
	var level_scene: PackedScene = level_entry.level_scene if level_entry != null else test_level_scene
	if level_scene == null:
		_fail_to_load("No level selected.")
		return

	var instance := level_scene.instantiate()
	level = instance as TDLevel
	if level == null:
		instance.free()
		_fail_to_load("The level scene's root must use td_level.gd (TDLevel).")
		return
	if level.level_data == null:
		_fail_to_load("This level has no level_data.")
		level.free()
		return

	_load_level()

	wave_spawner.wave_started.connect(_on_wave_started)
	wave_spawner.all_waves_finished.connect(_on_all_waves_finished)
	wave_spawner.start(level)
	update_hud()


func _load_level():
	var data := level.level_data
	if data.field_height_fraction > 0.0:
		playfield.field_height_fraction = data.field_height_fraction

	playfield.add_level(level)

	var predator_spot := level.get_predator_spot()
	if predator_spot != null:
		playfield.move_predator_to(predator_spot.global_position)

	lives = data.starting_lives
	score = 0
	level_label.text = level_entry.display_name if level_entry != null else String(level.name)


func _fail_to_load(message: String):
	push_error("Tower Defense: " + message)
	game_over = true
	level_label.text = ""
	end_label.text = message
	end_panel.visible = true


# ----------------------------
# RULES
# ----------------------------

func _on_edible_eaten(edible: Edible):
	if game_over:
		return
	score += edible.enemy_type.score_value if edible.enemy_type != null else 1
	update_hud()


func _on_edible_escaped(edible: Edible):
	if game_over:
		return
	lives -= edible.enemy_type.lives_cost if edible.enemy_type != null else 1
	update_hud()
	if lives <= 0:
		end_game(false)


func _on_wave_started(wave_number: int, _enemy_count: int):
	update_hud()
	show_banner("Wave %d" % wave_number)


func _on_all_waves_finished():
	end_game(true)


func end_game(won: bool):
	if game_over:
		return
	game_over = true
	wave_spawner.stop()
	if won:
		if level_entry != null:
			SaveData.mark_td_level_completed(level_entry.id)
	else:
		playfield.clear_edibles()
	end_label.text = "Level complete!" if won else "Game over"
	end_panel.visible = true


# ----------------------------
# HUD
# ----------------------------

func update_hud():
	wave_label.text = "Wave %d / %d" % [wave_spawner.current_wave, wave_spawner.get_wave_count()]
	lives_label.text = "Lives: %d" % maxi(lives, 0)
	score_label.text = "Score: %d" % score


func show_banner(text: String):
	wave_banner.text = text
	if banner_tween:
		banner_tween.kill()
	banner_tween = create_tween()
	banner_tween.tween_property(wave_banner, "modulate:a", 1.0, 0.25)
	banner_tween.tween_interval(1.2)
	banner_tween.tween_property(wave_banner, "modulate:a", 0.0, 0.5)


func back_to_level_select():
	SceneManager.go_to_td_level_select()
