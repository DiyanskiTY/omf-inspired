extends Node2D
## Everything painted on the floor under the fighters: shadows, team rings,
## the aim arrow, the height line of a launched fighter and warning lines for
## shots that come from off screen.

const RING := 0.62
const SHADOW := 0.42

var fighters: Array = []
var projectiles: Array = []
var fraction := 1.0
var local_slot := 0


func _draw() -> void:
	if fighters.is_empty():
		return
	var squash := View.ground_squash()
	var me: Dictionary = fighters[local_slot]
	var view := get_viewport_rect().size
	var seen := Rect2(get_viewport().get_camera_2d().get_screen_center_position() - view / 2.0, view)
	for p: Dictionary in projectiles:
		if p.team != me.team and not seen.has_point(View.point(p.position)):
			var end: Vector3 = p.position + p.velocity * (p.ticks_left / 60.0)
			_dashed(View.ground(p.position), View.ground(end), Color(View.FOE, 0.55))
	for f: Dictionary in fighters:
		var p: Vector3 = f.prev_position.lerp(f.position, fraction)
		var at := View.ground(p).round()
		var fade := clampf(1.0 - p.y * 0.12, 0.5, 1.0)
		draw_set_transform(at, 0.0, Vector2(1.0, squash))
		var r := SHADOW * View.PIXELS_PER_METRE * fade
		draw_circle(Vector2.ZERO, r, Color(0.02, 0.03, 0.05, 0.42))
		draw_circle(Vector2.ZERO, r * 0.66, Color(0.02, 0.03, 0.05, 0.35))
		var mine: bool = f.slot == local_slot
		var color := View.ME if mine else View.team_color(f, me.team)
		var ring := RING * View.PIXELS_PER_METRE
		draw_arc(Vector2.ZERO, ring, 0.0, TAU, 48, Color(color, 0.95 if mine else 0.7), 2.0 if mine else 1.3)
		if mine:
			var aim := Vector2(sin(f.facing), cos(f.facing))
			var side := aim.orthogonal() * ring * 0.26
			draw_colored_polygon(
				PackedVector2Array([aim * ring * 1.45, aim * ring * 1.1 + side, aim * ring * 1.1 - side]),
				Color("e6f6fa"))
		draw_set_transform(Vector2.ZERO)
		if p.y > 0.5:
			_dashed(at, at - Vector2(0.0, View.lift(p.y) - 4.0), Color("e0a090", 0.8), 3.0)


func _dashed(from: Vector2, to: Vector2, color: Color, dash := 6.0) -> void:
	draw_dashed_line(from.round(), to.round(), color, 1.0, dash)
