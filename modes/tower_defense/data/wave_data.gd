class_name WaveData
extends Resource
## One wave. It's finished when every group has spawned and no enemies are
## left alive; then the next wave's delay_before starts.

## Seconds to wait before this wave starts.
@export var delay_before: float = 3.0
@export var groups: Array[SpawnGroup] = []


func get_enemy_count() -> int:
	var total := 0
	for group in groups:
		if group != null:
			total += group.count
	return total
