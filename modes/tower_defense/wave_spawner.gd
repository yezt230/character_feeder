class_name WaveSpawner
extends Node
## Plays back a TDLevel's waves (its TDLevelData). Each SpawnGroup's enemies
## appear standing at the start of their path and follow it with a PathMover.
## A wave finishes once all its groups have spawned and no enemies are alive.

signal wave_started(wave_number: int, enemy_count: int)
signal wave_finished(wave_number: int)
signal all_waves_finished

enum Phase { IDLE, WAITING_TO_START, SPAWNING, WAITING_FOR_CLEAR, DONE }

@export var playfield: Playfield
## Spawned for enemy types that don't set their own edible_scene.
@export var default_edible_scene: PackedScene

var level: TDLevel
var waves: Array[WaveData] = []
var phase: Phase = Phase.IDLE
## Number of waves started so far (1 = first wave in progress).
var current_wave: int = 0
var alive_count: int = 0

var _timer: float = 0.0
var _runners: Array[GroupRunner] = []


# Tracks one SpawnGroup's progress during a wave.
class GroupRunner:
	var group: SpawnGroup
	var remaining: int
	var timer: float

	func _init(spawn_group: SpawnGroup):
		group = spawn_group
		remaining = spawn_group.count
		timer = spawn_group.start_delay


func start(target_level: TDLevel):
	level = target_level
	waves = level.level_data.waves
	current_wave = 0
	alive_count = 0
	if waves.is_empty():
		phase = Phase.DONE
		all_waves_finished.emit.call_deferred()
		return
	_queue_next_wave()


func stop():
	phase = Phase.IDLE


func get_wave_count() -> int:
	return waves.size()


func _process(delta):
	match phase:
		Phase.WAITING_TO_START:
			_timer -= delta
			if _timer <= 0.0:
				_begin_wave()

		Phase.SPAWNING:
			var any_left := false
			for runner in _runners:
				if runner.remaining <= 0:
					continue
				runner.timer -= delta
				while runner.timer <= 0.0 and runner.remaining > 0:
					_spawn(runner.group)
					runner.remaining -= 1
					runner.timer += maxf(runner.group.spawn_interval, 0.0)
				if runner.remaining > 0:
					any_left = true
			if not any_left:
				phase = Phase.WAITING_FOR_CLEAR

		Phase.WAITING_FOR_CLEAR:
			if alive_count <= 0:
				wave_finished.emit(current_wave)
				if current_wave >= waves.size():
					phase = Phase.DONE
					all_waves_finished.emit()
				else:
					_queue_next_wave()


func _queue_next_wave():
	var next_wave := waves[current_wave]
	_timer = next_wave.delay_before if next_wave != null else 0.0
	phase = Phase.WAITING_TO_START


func _begin_wave():
	var wave := waves[current_wave]
	current_wave += 1
	_runners.clear()
	var total := 0
	if wave != null:
		for group in wave.groups:
			if group == null or group.enemy_type == null or group.count <= 0:
				continue
			_runners.append(GroupRunner.new(group))
			total += group.count
	phase = Phase.SPAWNING
	wave_started.emit(current_wave, total)


func _spawn(group: SpawnGroup):
	var paths := level.get_paths()
	if group.path_index < 0 or group.path_index >= paths.size():
		push_error("Spawn group uses path_index %d, but the level has %d path(s)." % [group.path_index, paths.size()])
		return
	var path := paths[group.path_index]
	var enemy_type := group.enemy_type
	var scene := enemy_type.edible_scene if enemy_type.edible_scene != null else default_edible_scene

	var edible := playfield.spawn_edible(scene, PathMover.get_path_point(path, 0.0), func(e: Edible):
		var path_mover := PathMover.new()
		path_mover.path = path
		e.mover = path_mover
		e.enemy_type = enemy_type
		e.spawn_grounded = true
	)
	alive_count += 1
	# Covers eaten, escaped, and any other removal.
	edible.tree_exiting.connect(func(): alive_count -= 1)
