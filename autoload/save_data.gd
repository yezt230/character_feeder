extends Node
## Global (autoload) player progress, saved to user://save.cfg.

const SAVE_PATH := "user://save.cfg"
const TD_COMPLETED_SECTION := "td_completed"

var _completed_td_levels: Dictionary = {}


func _ready():
	load_save()


func is_td_level_completed(level_id: StringName) -> bool:
	return _completed_td_levels.has(level_id)


func mark_td_level_completed(level_id: StringName):
	if level_id == &"":
		push_warning("Tower Defense level has no id; its completion won't be saved.")
		return
	_completed_td_levels[level_id] = true
	save()


func load_save():
	_completed_td_levels.clear()
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	if config.has_section(TD_COMPLETED_SECTION):
		for key in config.get_section_keys(TD_COMPLETED_SECTION):
			_completed_td_levels[StringName(key)] = true


func save():
	var config := ConfigFile.new()
	for level_id in _completed_td_levels:
		config.set_value(TD_COMPLETED_SECTION, String(level_id), true)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_error("Could not save progress (error %d)." % error)
