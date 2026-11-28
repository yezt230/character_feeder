class_name SpawnGroup
extends Resource
## A batch of identical enemies within a wave. All groups in a wave run at
## the same time, each on its own schedule.

@export var enemy_type: EnemyType
@export var count: int = 5
## Seconds between each enemy in this group.
@export var spawn_interval: float = 1.0
## Seconds after the wave starts before this group's first enemy.
@export var start_delay: float = 0.0
## Which path (index among the level's Paths children, in order) to walk.
@export var path_index: int = 0
