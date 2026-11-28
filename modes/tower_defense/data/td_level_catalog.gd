class_name TDLevelCatalog
extends Resource
## The ordered list of Tower Defense levels shown in the level select.
## Each level unlocks when the one before it is completed.

@export var levels: Array[TDLevelEntry] = []


func is_unlocked(index: int) -> bool:
	if index < 0 or index >= levels.size():
		return false
	if index == 0 or levels[index].unlocked_by_default:
		return true
	return SaveData.is_td_level_completed(levels[index - 1].id)
