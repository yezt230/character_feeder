class_name TDLevelData
extends Resource
## The numbers for one Tower Defense level: lives and waves.
## Referenced by the level scene's TDLevel root (level_data).

@export var starting_lives: int = 5
@export var waves: Array[WaveData] = []

@export_group("Playfield Overrides")
## Walkable field height as a fraction of the screen. 0 = keep the Playfield's.
@export_range(0.0, 1.0, 0.01) var field_height_fraction: float = 0.0
