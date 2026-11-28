extends Node
## Global (autoload) scene switching between the main menu and game modes.

const TD_MODE_SCENE := "res://modes/tower_defense/tower_defense.tscn"
const TD_LEVEL_SELECT_SCENE := "res://modes/tower_defense/level_select/level_select.tscn"

## The Tower Defense level being played. Survives restart_mode(), so Retry
## replays the same level.
var current_td_level: TDLevelEntry


func go_to_menu():
	current_td_level = null
	_change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func start_mode(mode_scene: PackedScene):
	current_td_level = null
	get_tree().paused = false
	get_tree().change_scene_to_packed(mode_scene)


func restart_mode():
	get_tree().paused = false
	get_tree().reload_current_scene()


func go_to_td_level_select():
	current_td_level = null
	_change_scene_to_file(TD_LEVEL_SELECT_SCENE)


func start_td_level(entry: TDLevelEntry):
	current_td_level = entry
	_change_scene_to_file(TD_MODE_SCENE)


func _change_scene_to_file(path: String):
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
