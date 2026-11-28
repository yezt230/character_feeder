extends Control
## Lists the Tower Defense levels from a TDLevelCatalog. Locked levels are
## shown disabled; completed ones get a check mark.

@export var catalog: TDLevelCatalog

@onready var level_list: VBoxContainer = %LevelList
@onready var empty_label: Label = %EmptyLabel
@onready var back_button: Button = %BackButton


func _ready():
	back_button.pressed.connect(SceneManager.go_to_menu)
	build_list()


func build_list():
	for child in level_list.get_children():
		child.queue_free()

	var levels: Array[TDLevelEntry] = []
	if catalog != null:
		levels = catalog.levels
	empty_label.visible = levels.is_empty()

	for i in levels.size():
		var entry := levels[i]
		if entry == null:
			continue
		var button := Button.new()
		button.custom_minimum_size = Vector2(320, 52)
		button.add_theme_font_size_override("font_size", 24)
		var text := "%d. %s" % [i + 1, entry.display_name]
		if SaveData.is_td_level_completed(entry.id):
			text += "  ✓"
		button.text = text
		button.disabled = not catalog.is_unlocked(i) or entry.level_scene == null
		button.pressed.connect(SceneManager.start_td_level.bind(entry))
		level_list.add_child(button)

	var first_enabled := level_list.get_children().filter(func(b): return not b.disabled)
	if not first_enabled.is_empty():
		first_enabled[0].grab_focus()
	else:
		back_button.grab_focus()
