class_name MouseProgressRing
extends Node2D
## A ring drawn around the mouse cursor that fills clockwise from the top as a
## Timer runs: empty when it starts, a full circle when it times out.
## Show it with show() while the timer runs (e.g. the Gopher shows it while
## being pulled out of its hole) and hide() it otherwise.

## The timer whose progress is shown.
@export var timer: Timer
@export var radius: float = 26.0
@export var width: float = 6.0
@export var fill_color := Color(0.294, 0.626, 0.288, 0.949)
## Faint full circle behind the filling arc. Alpha 0 to hide it.
@export var track_color := Color(0.0, 0.0, 0.0, 0.0)
## Outline drawn around the arc so it reads on any background. Alpha 0 to hide it.
@export var outline_color := Color(0.149, 0.149, 0.149, 0.376)
@export var outline_width: float = 2.0

const POINT_COUNT := 64

## 0 = just started, 1 = complete.
var progress: float = 0.0


func _ready():
	# Ignore the parent's transform and draw above everything.
	top_level = true
	z_as_relative = false
	z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	visible = false


func _process(_delta):
	if not visible:
		return
	global_position = get_global_mouse_position()
	if timer != null and not timer.is_stopped() and timer.wait_time > 0.0:
		progress = clampf(1.0 - timer.time_left / timer.wait_time, 0.0, 1.0)
	else:
		progress = 0.0
	queue_redraw()


func _draw():
	var start := -PI / 2.0
	if track_color.a > 0.0:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, POINT_COUNT, track_color, width, true)
	if progress <= 0.0:
		return
	var end := start + TAU * progress
	var points := maxi(2, int(POINT_COUNT * progress))
	if outline_color.a > 0.0 and outline_width > 0.0:
		draw_arc(Vector2.ZERO, radius, start, end, points, outline_color, width + outline_width * 2.0, true)
	draw_arc(Vector2.ZERO, radius, start, end, points, fill_color, width, true)
