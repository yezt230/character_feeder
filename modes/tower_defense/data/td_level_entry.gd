class_name TDLevelEntry
extends Resource
## A level as listed in the level select (see TDLevelCatalog).

## Stable id used for save data. Don't change it once players have progress.
@export var id: StringName
@export var display_name: String = "Level"
## The level scene (root: TDLevel).
@export var level_scene: PackedScene
## Playable without completing the previous level.
@export var unlocked_by_default: bool = false
