extends Control
## Bars, combo counter, skill slots, markers for enemies off screen and the
## practice help. Reads snapshots only.

const REGULAR := preload("res://fonts/Silkscreen-Regular.ttf")
const BOLD := preload("res://fonts/Silkscreen-Bold.ttf")
const INK := Color("0a0b10")
const PANEL := Color("1c2028")
const EDGE := Color("3a414d")
const TEXT := Color("e8ecee")
const HELP := "WASD move   Mouse aim   LMB light   RMB heavy (hold = power)   Space jump   Shift dodge   Ctrl guard   Q E R F skills\nF2 dummy: %s   F3 reset   F8 swap fighters   F11 fullscreen   H hide help"

var fighters: Array = []
var local_slot := 0
var fraction := 1.0
var problem := ""
var dummy_mode := "Stand"
var show_help := true
var help := HELP
## Extra line at the bottom.
var status := ""
## Where a point of the arena is drawn: func(Vector3) -> Vector2. The 2D view is
## the default; the 3D view hands in its camera.
var to_screen := func(p: Vector3) -> Vector2: return get_viewport().get_canvas_transform() * View.point(p)

var _notes: Array[Dictionary] = []
var _combo := {"hits": 0, "damage": 0, "age": 9.0, "at": Vector2.ZERO, "end": false}


func add_event(event: Dictionary) -> void:
	if event.kind == "note":
		_notes.append({"text": event.note, "at": event.position, "age": 0.0})
	else:
		if event.counter:
			_notes.append({"text": "Counter", "at": event.position, "age": 0.0})
		if event.combo_end and event.defender != local_slot:
			_combo.end = true


func _process(delta: float) -> void:
	for n in _notes:
		n.age += delta
	_notes = _notes.filter(func(n: Dictionary) -> bool: return n.age < 0.9)
	_combo.age += delta
	queue_redraw()


func _draw() -> void:
	if not problem.is_empty():
		_write(problem, Vector2(size.x / 2.0, size.y / 2.0 - 20.0), TEXT, REGULAR, 8, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if fighters.is_empty():
		return
	var me: Dictionary = fighters[local_slot]
	var longest := {"combo_hits": 0}
	var longest_head := Vector2.ZERO
	for f: Dictionary in fighters:
		var p: Vector3 = f.prev_position.lerp(f.position, fraction)
		var head: Vector2 = to_screen.call(p + Vector3.UP * 2.15)
		var chest: Vector2 = to_screen.call(p + Vector3.UP)
		if f.team != me.team and not Rect2(Vector2.ZERO, size).grow(-6.0).has_point(chest):
			_off_screen(f, me, chest)
			continue
		_small_bars(head, f, View.team_color(f, me.team))
		if f.team != me.team and f.combo_hits > longest.combo_hits:
			longest = f
			longest_head = head
	_track_combo(longest, longest_head)
	_draw_combo()
	for n in _notes:
		var at: Vector2 = to_screen.call(n.at) - Vector2(0.0, 34.0 + n.age * 18.0)
		_write(n.text, at, Color("f0d9a0", 1.0 - maxf(0.0, n.age - 0.6) / 0.3), BOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)
	_own_bars(me)
	_skills(me)
	if show_help:
		_write(help % dummy_mode, Vector2(10.0, 14.0), Color("a9b2bd"))
	_write(status, Vector2(size.x / 2.0, size.y - 26.0), Color("a9b2bd"), REGULAR, 8, HORIZONTAL_ALIGNMENT_CENTER)


## `f` is the enemy on screen with the most hits taken.
func _track_combo(f: Dictionary, head: Vector2) -> void:
	if f.combo_hits > 0:
		if f.combo_hits < _combo.hits:
			_combo.end = false
		_combo.hits = f.combo_hits
		_combo.damage = f.combo_damage
		_combo.age = 0.0
		_combo.at = head + Vector2(34.0, 16.0)
	elif _combo.age > 1.0:
		_combo.hits = 0
		_combo.end = false


func _draw_combo() -> void:
	if _combo.hits < 1 or _combo.age > 1.0:
		return
	var fade := 1.0 - maxf(0.0, _combo.age - 0.6) / 0.4
	var at: Vector2 = _combo.at
	var width := _write(str(_combo.hits), at, Color("f0d9a0", fade), REGULAR, 16)
	_write("hit" if _combo.hits == 1 else "hits", at + Vector2(width + 4.0, 0.0), Color("d8dcde", fade))
	_write(str(_combo.damage), at + Vector2(1.0, 11.0), Color("e08a5a", fade))
	if _combo.end:
		_write("Combo end", at + Vector2(1.0, 21.0), Color("a9b2bd", fade))


func _small_bars(at: Vector2, f: Dictionary, _color: Color) -> void:
	var foe: bool = f.team != fighters[local_slot].team
	var corner := (at - Vector2(19.0, 8.0)).round()
	draw_rect(Rect2(corner - Vector2.ONE, Vector2(40.0, 8.0)), INK)
	_bar(corner, Vector2(38.0, 2.0), f.armor, Color("86a9c0"))
	_bar(corner + Vector2(0.0, 3.0), Vector2(38.0, 3.0), f.health, Color("b5413a") if foe else Color("5f9e6a"))


func _own_bars(me: Dictionary) -> void:
	var at := Vector2(14.0, size.y - 38.0)
	_write(me.name, at + Vector2(0.0, -4.0), TEXT, BOLD)
	draw_rect(Rect2(at - Vector2.ONE, Vector2(182.0, 25.0)), INK)
	_bar(at, Vector2(180.0, 5.0), me.armor, Color("86a9c0"))
	_bar(at + Vector2(0.0, 7.0), Vector2(180.0, 9.0), me.health, Color("5f9e6a"))
	_bar(at + Vector2(0.0, 18.0), Vector2(180.0, 5.0), me.stamina, Color("c9a552"))


func _skills(me: Dictionary) -> void:
	for i in 4:
		var box := Rect2(size.x - 14.0 - (4 - i) * 34.0, size.y - 46.0, 30.0, 30.0)
		draw_rect(box.grow(1.0), INK)
		draw_rect(box, PANEL)
		var left: int = me.cooldowns[i]
		draw_rect(box, EDGE if left > 0 else Color("8fd0e0"), false, 1.0)
		_write("QERF"[i], box.position + Vector2(15.0, 19.0), Color("6a727d") if left > 0 else TEXT, BOLD, 16 if left == 0 else 8, HORIZONTAL_ALIGNMENT_CENTER)
		if left > 0:
			_write(str(ceili(left / 60.0)), box.position + Vector2(15.0, 10.0), Color("f0d9a0"), BOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)


## A marker on the screen edge pointing at an enemy you can't see.
func _off_screen(f: Dictionary, me: Dictionary, at: Vector2) -> void:
	# Stay clear of the help text above and the bars and skills below.
	var free_area := Rect2(26.0, 44.0, size.x - 52.0, size.y - 44.0 - 84.0)
	var middle := free_area.get_center()
	var way := at - middle
	var room := free_area.size / 2.0
	var reach := minf(room.x / maxf(absf(way.x), 0.01), room.y / maxf(absf(way.y), 0.01))
	var spot := (middle + way * reach).round()
	way = way.normalized()
	draw_circle(spot, 11.0, View.FOE)
	draw_circle(spot, 9.0, Color("16181d"))
	var side := way.orthogonal() * 5.0
	draw_colored_polygon(PackedVector2Array([spot + way * 20.0, spot + way * 12.0 + side, spot + way * 12.0 - side]), View.FOE)
	_write(String(f.name).left(1), spot + Vector2(0.0, 4.0), TEXT, BOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)
	var metres := Vector2(f.position.x - me.position.x, f.position.z - me.position.z).length()
	_write("%d m" % roundi(metres), spot + Vector2(0.0, 22.0), Color("f0c8bc"), REGULAR, 8, HORIZONTAL_ALIGNMENT_CENTER)


func _bar(at: Vector2, area: Vector2, amount: float, color: Color) -> void:
	draw_rect(Rect2(at, area), Color("1e2430"))
	draw_rect(Rect2(at, Vector2(roundf(area.x * clampf(amount, 0.0, 1.0)), area.y)), color)


## Outlined text; returns its width. `at` is the baseline.
func _write(text: String, at: Vector2, color: Color, font: Font = REGULAR, font_size := 8, align := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	var width := 0.0
	var y := at.y
	for line in text.split("\n"):
		var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		width = maxf(width, w)
		var from := Vector2(at.x - (w / 2.0 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0), y).round()
		draw_string_outline(font, from, line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2, Color(INK, color.a))
		draw_string(font, from, line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		y += font_size + 4.0
	return width
