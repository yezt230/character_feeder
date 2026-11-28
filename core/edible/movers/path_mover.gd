class_name PathMover
extends EdibleMover
## Follows a Path2D from its first point (A) to its last point (B). Reaching B
## calls edible.reach_goal(), which emits the Edible's `escaped` signal.
##
## Path points are where the animal's FEET go, so the path's Y positions set
## its depth (and size) as it moves. Path following ignores obstacles: keep
## paths clear of the predator's body when drawing them.

## What a dropped (not eaten) animal does to get back onto its path.
enum RejoinMode {
	## Walk to the nearest point on the path, then carry on from there.
	WALK_TO_NEAREST,
	## Teleport to the nearest point on the path.
	SNAP_TO_NEAREST,
	## Teleport back to the start of the path.
	RESTART_FROM_START,
}

@export var rejoin_mode: RejoinMode = RejoinMode.WALK_TO_NEAREST
## How close (in pixels) a rejoining animal must get before it's back on the path.
@export var rejoin_arrive_distance: float = 6.0
## If a rejoining animal is blocked this long, it snaps onto the path instead.
@export var rejoin_stuck_time: float = 1.0

## The path to follow. Set by whoever creates the mover (e.g. WaveSpawner).
var path: Path2D
## Distance travelled along the path, in path-local pixels.
var progress: float = 0.0

var _has_started: bool = false
var _rejoining: bool = false
var _stuck_timer: float = 0.0


## Global feet position at a distance along a path.
static func get_path_point(target_path: Path2D, distance: float) -> Vector2:
	if target_path == null or target_path.curve == null or target_path.curve.point_count == 0:
		return Vector2.ZERO
	return target_path.to_global(target_path.curve.sample_baked(distance, true))


func get_path_length() -> float:
	if path == null or path.curve == null:
		return 0.0
	return path.curve.get_baked_length()


func on_attached():
	assert(path != null, "PathMover needs a path before its Edible is added to the tree.")


func on_landed():
	if not _has_started:
		# First time on the ground: start at A.
		_has_started = true
		progress = 0.0
		_rejoining = false
	else:
		# Dropped back down after being dragged: find the way back to the path.
		match rejoin_mode:
			RejoinMode.WALK_TO_NEAREST:
				progress = _get_closest_progress()
				_rejoining = true
				_stuck_timer = 0.0
			RejoinMode.SNAP_TO_NEAREST:
				progress = _get_closest_progress()
				_rejoining = false
				edible.place_feet_at(get_path_point(path, progress))
			RejoinMode.RESTART_FROM_START:
				progress = 0.0
				_rejoining = false
				edible.place_feet_at(get_path_point(path, progress))

	edible.set_running(true)


func ground_process(delta: float):
	if path == null:
		return
	if not edible.is_running():
		edible.set_running(true)

	var speed := edible.get_walk_speed()

	if _rejoining:
		_walk_back_to_path(speed, delta)
		return

	progress += speed * delta
	if progress >= get_path_length():
		edible.reach_goal()
		return

	var target := get_path_point(path, progress)
	var dx := target.x - edible.global_position.x
	if absf(dx) > 0.01:
		edible.set_facing(int(signf(dx)))
	edible.place_feet_at(target)


func _walk_back_to_path(speed: float, delta: float):
	var target := get_path_point(path, progress)
	var to_target := target - edible.get_feet_position()

	if to_target.length() <= rejoin_arrive_distance:
		_rejoining = false
		edible.place_feet_at(target)
		return

	var step := to_target.limit_length(speed * delta)
	if absf(step.x) > 0.01:
		edible.set_facing(int(signf(step.x)))

	var blocked := edible.walk(step.x, step.y)
	if blocked == (Edible.BLOCKED_X | Edible.BLOCKED_DEPTH):
		_stuck_timer += delta
		if _stuck_timer >= rejoin_stuck_time:
			_rejoining = false
			edible.place_feet_at(target)
	else:
		_stuck_timer = 0.0


func _get_closest_progress() -> float:
	var local_feet := path.to_local(edible.get_feet_position())
	return path.curve.get_closest_offset(local_feet)
