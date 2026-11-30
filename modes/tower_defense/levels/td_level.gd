@tool
class_name TDLevel
extends Node2D
## Root of every Tower Defense level scene. Start a level from
## td_level_template.tscn (Scene > New Inherited Scene, or duplicate it).
##
## Children:
##   Paths          - one or more Path2D nodes. First point = start (A),
##                    last point = end (B). Points mark the animals' FEET, so
##                    keep them inside the walkable field at the bottom of the
##                    screen. SpawnGroup.path_index picks a path by order.
##   PredatorSpot   - optional Marker2D. If present, the predator and its seat
##                    are moved here (place it where the predator's origin goes).
##   Decor          - optional level-specific scenery, drawn under the predator.
##
## The waves, enemies and lives live in level_data (a TDLevelData resource).

@export var level_data: TDLevelData:
	set(value):
		level_data = value
		update_configuration_warnings()

@export_group("In-Game Path")
## Draw each path as a trail while playing.
@export var show_paths_in_game: bool = true
@export var path_color := Color(0.55, 0.4, 0.25, 0.45)
## Trail width at the front of the field (nearest the screen bottom).
@export var path_width: float = 40.0
@export var gopher_scene : PackedScene
## Trail width at the back of the field, relative to path_width. Match the
## Edible's far_scale / near_scale so the trail shrinks with the animals.
@export_range(0.0, 1.0, 0.01) var path_far_width_ratio: float = 0.5

@export_group("Editor Preview")
## Draw A/B markers on each path in the editor.
@export var show_path_markers: bool = true
## Field height used for the editor warning about paths leaving the walkable
## field, when level_data doesn't override it. Match the Playfield's value.
@export_range(0.05, 1.0, 0.01) var preview_field_height_fraction: float = 0.3

const MARKER_RADIUS := 10.0
@onready var gopher_anchors = $GopherAnchors


func get_paths() -> Array[Path2D]:
	var result: Array[Path2D] = []
	var paths_node := get_node_or_null("Paths")
	if paths_node == null:
		return result
	for child in paths_node.get_children():
		if child is Path2D:
			result.append(child)
	return result


func get_predator_spot() -> Marker2D:
	return get_node_or_null("PredatorSpot") as Marker2D


func _ready():
	if not Engine.is_editor_hint() and show_paths_in_game:
		draw_paths()
		
	spawn_gophers()


# ----------------------------
# IN-GAME PATH TRAILS
# ----------------------------

## Adds a Line2D trail under each path (narrower toward the back of the field).
func draw_paths():
	var playfield := get_tree().get_first_node_in_group("playfield") as Playfield
	for path in get_paths():
		var curve := path.curve
		if curve == null or curve.point_count < 2:
			continue
		var line := Line2D.new()
		line.name = "Trail"
		line.default_color = path_color
		line.width = path_width
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.antialiased = true

		var points := curve.get_baked_points()
		line.points = points
		if playfield != null:
			line.width_curve = _make_depth_width_curve(path, points, playfield.get_field_rect())
		path.add_child(line)


# Width along the trail follows each point's depth in the field.
func _make_depth_width_curve(path: Path2D, points: PackedVector2Array, field: Rect2) -> Curve:
	var width_curve := Curve.new()
	var total_length := 0.0
	for i in range(1, points.size()):
		total_length += points[i - 1].distance_to(points[i])
	if total_length <= 0.0:
		return null

	var travelled := 0.0
	var last_added := -INF
	for i in points.size():
		if i > 0:
			travelled += points[i - 1].distance_to(points[i])
		# Sample roughly every 20 px (plus the last point) to keep the curve small.
		if travelled - last_added < 20.0 and i != points.size() - 1:
			continue
		last_added = travelled
		var depth_t := clampf(inverse_lerp(field.position.y, field.end.y, path.to_global(points[i]).y), 0.0, 1.0)
		var ratio := lerpf(path_far_width_ratio, 1.0, depth_t)
		width_curve.add_point(Vector2(travelled / total_length, ratio))
	return width_curve


# ----------------------------
# EDITOR SUPPORT
# ----------------------------

func _process(_delta):
	if Engine.is_editor_hint():
		queue_redraw()


func _draw():
	if not Engine.is_editor_hint() or not show_path_markers:
		return
	var font := ThemeDB.fallback_font
	var paths := get_paths()
	for i in paths.size():
		var curve := paths[i].curve
		if curve == null or curve.point_count < 2:
			continue
		var start := to_local(paths[i].to_global(curve.get_point_position(0)))
		var end := to_local(paths[i].to_global(curve.get_point_position(curve.point_count - 1)))
		draw_circle(start, MARKER_RADIUS, Color(0.2, 0.85, 0.3))
		draw_circle(end, MARKER_RADIUS, Color(0.9, 0.25, 0.25))
		draw_string(font, start + Vector2(12, -12), "A%d" % i, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		draw_string(font, end + Vector2(12, -12), "B%d" % i, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var paths := get_paths()

	if get_node_or_null("Paths") == null:
		warnings.append("Add a child Node2D named \"Paths\" holding the level's Path2D nodes.")
	elif paths.is_empty():
		warnings.append("\"Paths\" has no Path2D children. Enemies need at least one path.")

	var viewport_height: float = ProjectSettings.get_setting("display/window/size/viewport_height", 648)
	var fraction := preview_field_height_fraction
	if level_data != null and level_data.field_height_fraction > 0.0:
		fraction = level_data.field_height_fraction
	var field_top := viewport_height * (1.0 - fraction)

	for i in paths.size():
		var curve := paths[i].curve
		if curve == null or curve.point_count < 2:
			warnings.append("Path %d (%s) needs at least 2 points." % [i, paths[i].name])
			continue
		for p in curve.point_count:
			var y := paths[i].to_global(curve.get_point_position(p)).y
			if y < field_top or y > viewport_height:
				warnings.append("Path %d (%s) leaves the walkable field (feet Y %.0f-%.0f)." % [i, paths[i].name, field_top, viewport_height])
				break

	if level_data == null:
		warnings.append("Assign a TDLevelData resource to level_data.")
	else:
		if level_data.waves.is_empty():
			warnings.append("level_data has no waves.")
		for w in level_data.waves.size():
			var wave := level_data.waves[w]
			if wave == null:
				warnings.append("Wave %d is empty." % (w + 1))
				continue
			for group in wave.groups:
				if group == null:
					continue
				if group.enemy_type == null:
					warnings.append("Wave %d has a spawn group with no enemy_type." % (w + 1))
				if group.path_index < 0 or group.path_index >= paths.size():
					warnings.append("Wave %d uses path_index %d, but the level has %d path(s)." % [w + 1, group.path_index, paths.size()])

	return warnings
	
	
func spawn_gophers():
	for child in gopher_anchors.get_children():
		print("gopher made")
		var marker := child as Marker2D
		if marker == null:
			continue
			
		var gopher := gopher_scene.instantiate() as Gopher
		gopher.position = to_local(marker.global_position)
		add_child(gopher)
