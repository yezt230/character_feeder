class_name EnemyType
extends Resource
## One kind of Tower Defense enemy. Make one .tres per enemy
## (see modes/tower_defense/enemies/) and reference it from SpawnGroups.

const RANDOM_ANIMAL := "random"

@export var display_name: String = "Enemy"
## Which animal sprite set to use (see edible_frame_controller.gd).
@export_enum("random", "rabbit", "raccoon", "beaver") var animal: String = RANDOM_ANIMAL
## Multiplies the Edible's walk_speed.
@export var speed_multiplier: float = 1.0
## Lives lost when this enemy reaches the end of its path.
#DEBUG: change back to 1 or anything
@export var lives_cost: int = 0
## Points for feeding this enemy to the predator.
@export var score_value: int = 1
## Edible scene to spawn. Leave empty to use the WaveSpawner's default
## (res://core/edible/edible.tscn). Use an inherited Edible scene for enemies
## that need different visuals or collision.
@export var edible_scene: PackedScene
