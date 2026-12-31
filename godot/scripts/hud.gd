extends Control
## Bars, combo counter, skill slots, markers for enemies off screen and the
## practice help. Reads snapshots only.

const Bars := preload("res://scripts/bars.gd")
const REGULAR := preload("res://fonts/Silkscreen-Regular.ttf")
const BOLD := preload("res://fonts/Silkscreen-Bold.ttf")
const INK := Bars.INK
const PANEL := Color("1c2028")
const EDGE := Color("3a414d")
const ARROW := Vector2(30.0, 38.0) ## room for an arrow and its distance
const TEXT := Color("e8ecee")
## The enemy you fight keeps their large bar this long after the last blow between you, in seconds.
const RIVAL_STAYS := 6.0
## Another one who hits you takes the place only if you haven't hit anybody for this long.
const RIVAL_HOLDS := 2.0
## A word above a head (COUNTER) can be read this long, in seconds, then it fades.
const WORD_STAYS := 0.9
const WORD_FADES := 0.3
const WORD := 16 ## font size; 8 is too small to catch in a fight
const GOLD := Color("f0d9a0")
const LOCKED := "health locked" ## next to a name whose bars stay full
## The panels in the corners reach this far off the screen, so whatever gets pushed away comes inwards.
const OUTSIDE := 200.0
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

var _bars := Bars.new()
var _marks := Bars.new() ## the same for the arrows round the edge
var _placed := {} ## slot -> where its small bar or arrow ended up in the last picture
var _words: Array[Rect2] = [] ## where the words ended up
var _rival := -1
var _rival_age := 0.0
var _delta := 0.0
var _notes: Array[Dictionary] = []
var _combo := {"hits": 0, "damage": 0, "age": 9.0, "box": Rect2(), "end": false}


func add_event(event: Dictionary) -> void:
	if event.kind == "note":
		_note(event.note, event.slot)
	else:
		if event.counter:
			_note("Counter", event.defender)
		if event.attacker == local_slot or event.defender == local_slot and (_rival < 0 or _rival_age > RIVAL_HOLDS):
			_rival = event.defender if event.attacker == local_slot else event.attacker
			_rival_age = 0.0
		if event.combo_end and event.defender != local_slot:
			_combo.end = true


## A word at the fighter it happened to. Two at once stand above each other.
func _note(text: String, slot: int) -> void:
	var line := 0
	for n in _notes:
		if n.slot == slot and n.age < WORD_STAYS:
			line = maxi(line, n.line + 1)
	_notes.append({"text": text, "slot": slot, "age": 0.0, "line": line})


## A word that stays as long as this is called for it.
func _keep_note(text: String, slot: int) -> void:
	for n in _notes:
		if n.slot == slot and n.text == text:
			n.age = 0.0
			return
	_note(text, slot)


func _process(delta: float) -> void:
	for n in _notes:
		n.age += delta
	for f in fighters:
		if f.get("slowed", 0) > 0:
			_keep_note("Slowed", f.slot)
		if f.get("jammed", 0) > 0:
			_keep_note("Jammed", f.slot)
	_notes = _notes.filter(func(n: Dictionary) -> bool: return n.age < WORD_STAYS + WORD_FADES)
	_combo.age += delta
	_rival_age += delta
	# A wide swing hits several at once: the large bar shows the one your combo is on.
	var target: int = fighters[local_slot].get("combo_target", -1) if local_slot < fighters.size() else -1
	if target >= 0:
		_rival = target
		_rival_age = 0.0
	if _rival_age > RIVAL_STAYS or _rival >= fighters.size():
		_rival = -1
	_bars.remember(fighters, delta)
	_delta = delta
	queue_redraw()


func _draw() -> void:
	if not problem.is_empty():
		_write(problem, Vector2(size.x / 2.0, size.y / 2.0 - 20.0), TEXT, REGULAR, 8, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if fighters.is_empty():
		return
	var me: Dictionary = fighters[local_slot]
	var longest := {"combo_hits": 0}
	var heads := {}
	var arrows := {}
	var places := {} # slot -> where its bar or arrow wants to be
	var foes := fighters.filter(func(f: Dictionary) -> bool: return f.team != me.team)
	for f: Dictionary in fighters:
		var p: Vector3 = f.prev_position.lerp(f.position, fraction)
		heads[f.slot] = to_screen.call(p + Vector3.UP * 2.15)
		var chest: Vector2 = to_screen.call(p + Vector3.UP)
		if f.team != me.team and not Rect2(Vector2.ZERO, size).grow(-6.0).has_point(chest):
			arrows[f.slot] = _to_edge(chest)
			places[f.slot] = Rect2(arrows[f.slot][0] - ARROW / 2.0, ARROW)
		elif f.slot != local_slot: # your own bars are the large ones; one above your head would cover the enemy
			places[f.slot] = Rect2(heads[f.slot] - Vector2(Bars.SMALL.x / 2.0, 11.0), Bars.SMALL)
		if f.team != me.team and not arrows.has(f.slot) and f.combo_hits > longest.combo_hits:
			longest = f
	var rival: Dictionary = fighters[_rival] if _rival >= 0 else foes[0] if foes.size() == 1 else {}
	var inside := Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
	var taken := _panels(not rival.is_empty())
	_track_combo(longest, heads.get(longest.get("slot", -1), Vector2.ZERO), taken, inside)
	var counter: Array[Rect2] = []
	if _combo_shows():
		counter.append(_combo.box)
	taken.append_array(counter)
	var round_the_edge := _marks.make_room(_only(places, arrows.keys()), counter, _free_area().grow_individual(ARROW.x / 2.0, ARROW.y / 2.0, ARROW.x / 2.0, ARROW.y / 2.0), _delta)
	taken.append_array(round_the_edge.values())
	var on_screen := places.keys().filter(func(slot: int) -> bool: return not arrows.has(slot))
	var small := _bars.make_room(_only(places, on_screen), taken, inside, _delta)
	_placed = small.merged(round_the_edge)
	for slot: int in arrows:
		_off_screen(fighters[slot], me, round_the_edge[slot].get_center(), arrows[slot][1])
	for slot: int in on_screen:
		_bars.draw_small(self, small[slot], fighters[slot], fighters[slot].team != me.team, slot == _rival and foes.size() > 1, heads[slot])
	_draw_combo()
	taken.append_array(small.values())
	_words = []
	for n in _notes:
		if n.slot >= fighters.size() or arrows.has(n.slot):
			continue
		var away: float = n.age * 14.0 + n.line * 15.0
		var room := Vector2(REGULAR.get_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, WORD).x, 12.0)
		var middle: Vector2
		if small.has(n.slot):
			middle = small[n.slot].get_center() - Vector2(0.0, 14.0 + away)
		else: # yours goes below your feet: above your head it would cover the enemy
			var f: Dictionary = fighters[n.slot]
			middle = to_screen.call(f.prev_position.lerp(f.position, fraction)) + Vector2(0.0, 42.0 + away)
		var box := Bars.clear_of(Rect2(middle - room / 2.0, room), taken, inside)
		taken.append(box)
		_words.append(box)
		_write(n.text, box.position + Vector2(0.0, 11.0), Color(GOLD, 1.0 - maxf(0.0, n.age - WORD_STAYS) / WORD_FADES), REGULAR, WORD)
	_own_bars(me)
	if rival:
		_rival_bars(rival)
	_skills(me)
	# The floor and the wall behind these have a pattern.
	if show_help:
		draw_rect(_help_box(), Color(INK, 0.6))
		_write(help % dummy_mode, Vector2(10.0, 14.0), Color("a9b2bd"))
	if status:
		draw_rect(_status_box(), Color(INK, 0.6))
		_write(status, Vector2(size.x / 2.0, size.y - 26.0), Color("a9b2bd"), REGULAR, 8, HORIZONTAL_ALIGNMENT_CENTER)


func _help_box() -> Rect2:
	return Rect2(4.0, 4.0, REGULAR.get_multiline_string_size(help % dummy_mode, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 12.0, 4.0 + 12.0 * help.split("\n").size())


func _status_box() -> Rect2:
	var wide := REGULAR.get_multiline_string_size(status, HORIZONTAL_ALIGNMENT_CENTER, -1, 8).x + 12.0
	return Rect2((size.x - wide) / 2.0, size.y - 36.0, wide, 27.0)


## What always stays where it is: nothing that belongs to a fighter may get under these.
func _panels(with_rival: bool) -> Array[Rect2]:
	var out: Array[Rect2] = [
		Rect2(0.0, size.y - 54.0, 220.0, 54.0).grow_individual(OUTSIDE, 0.0, 0.0, OUTSIDE), # your bars
		Rect2(size.x - 156.0, size.y - 52.0, 156.0, 52.0).grow_individual(0.0, 0.0, OUTSIDE, OUTSIDE), # your skills
	]
	if with_rival:
		out.append(Rect2(size.x - 220.0, 0.0, 220.0, 48.0).grow_individual(0.0, OUTSIDE, OUTSIDE, 0.0))
	if show_help:
		out.append(_help_box().grow_individual(OUTSIDE, OUTSIDE, 0.0, 2.0))
	if status:
		out.append(_status_box().grow_individual(0.0, 2.0, 0.0, OUTSIDE))
	return out


## `f` is the enemy on screen with the most hits taken.
func _track_combo(f: Dictionary, head: Vector2, panels: Array[Rect2], inside: Rect2) -> void:
	if f.combo_hits > 0:
		if f.combo_hits < _combo.hits:
			_combo.end = false
		_combo.hits = f.combo_hits
		_combo.damage = f.combo_damage
		_combo.age = 0.0
		var room := Rect2(head + Vector2(32.0, 0.0), Vector2.ZERO)
		for line: Array in _combo_lines():
			room = room.expand(room.position + line[1] + Vector2(REGULAR.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[2]).x, 2.0))
		_combo.box = Bars.clear_of(room, panels, inside)
	elif _combo.age > 1.0:
		_combo.hits = 0
		_combo.end = false


func _combo_shows() -> bool:
	return _combo.hits > 0 and _combo.age <= 1.0


## The lines of the counter: [text, start of its baseline, font size, colour].
func _combo_lines() -> Array:
	var number := str(_combo.hits)
	var lines := [
		[number, Vector2(0.0, 16.0), 24, GOLD],
		["hit" if _combo.hits == 1 else "hits", Vector2(REGULAR.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 4.0, 16.0), 8, TEXT],
		[str(_combo.damage), Vector2(1.0, 30.0), 16, Color("f0a878")],
	]
	if _combo.end:
		lines.append(["Combo end", Vector2(1.0, 40.0), 8, TEXT])
	return lines


func _draw_combo() -> void:
	if not _combo_shows():
		return
	var fade := 1.0 - maxf(0.0, _combo.age - 0.6) / 0.4
	for line: Array in _combo_lines():
		_write(line[0], _combo.box.position + line[1], Color(line[3], fade), REGULAR, line[2])


static func _only(of: Dictionary, keys: Array) -> Dictionary:
	var out := {}
	for key: Variant in keys:
		out[key] = of[key]
	return out


func _own_bars(me: Dictionary) -> void:
	var at := Vector2(14.0, size.y - 40.0)
	var wide := _write(me.name, at + Vector2(0.0, -4.0), TEXT, BOLD)
	if me.get("locked", false):
		_write(LOCKED, at + Vector2(wide + 8.0, -4.0), GOLD)
	var low: bool = me.health < Bars.LOW and me.state != "knocked_out" and Time.get_ticks_msec() % 600 < 300
	_bars.draw_large(self, at, 200.0, me, Bars.HEALTH.lightened(0.5) if low else Bars.HEALTH, false, true)


## The enemy you fight, up in the other corner.
func _rival_bars(f: Dictionary) -> void:
	var at := Vector2(size.x - 214.0, 24.0)
	var wide := BOLD.get_string_size(f.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	_write(f.name, Vector2(size.x - 14.0 - wide, at.y - 5.0), TEXT, BOLD)
	if f.get("locked", false):
		_write(LOCKED, Vector2(size.x - 22.0 - wide - REGULAR.get_string_size(LOCKED, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, at.y - 5.0), GOLD)
	_bars.draw_large(self, at, 200.0, f, Bars.FOE_HEALTH, true, false)


func _skills(me: Dictionary) -> void:
	var jammed: int = me.get("jammed", 0)
	for i in 4:
		var box := Rect2(size.x - 14.0 - (4 - i) * 34.0, size.y - 46.0, 30.0, 30.0)
		draw_rect(box.grow(1.0), INK)
		draw_rect(box, PANEL)
		# A key that is empowered now works even if its normal skill is not ready.
		var special: bool = me.empowered[i] > 0
		var left: int = 0 if special else maxi(me.cooldowns[i], jammed)
		draw_rect(box, GOLD if special else EDGE if left > 0 else Color("8fd0e0"), false, 2.0 if special else 1.0)
		if left == 0:
			_write("QERF"[i], box.position + Vector2(15.0, 20.0), TEXT, BOLD, 16, HORIZONTAL_ALIGNMENT_CENTER)
		else: # how long it takes counts more than the letter
			_write("QERF"[i], box.position + Vector2(15.0, 9.0), Color("a9b2bd"), BOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)
			_write(str(ceili(left / 60.0)), box.position + Vector2(15.0, 24.0), GOLD, REGULAR, 16, HORIZONTAL_ALIGNMENT_CENTER)
		if jammed > 0: # whatever the cooldown says
			draw_rect(box, View.FOE, false, 2.0)
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				draw_line(box.get_center() + corner * 15.0, box.get_center() + corner * 9.0, View.FOE, 2.0)


## Where arrows may be: clear of the help text and the enemy's bars above, and of your bars and skills below.
func _free_area() -> Rect2:
	return Rect2(26.0, 70.0, size.x - 52.0, size.y - 70.0 - 90.0)


## Where on the edge a point off the screen is, and which way: [place, direction].
func _to_edge(at: Vector2) -> Array:
	var middle := _free_area().get_center()
	var way := at - middle
	var room := _free_area().size / 2.0
	var reach := minf(room.x / maxf(absf(way.x), 0.01), room.y / maxf(absf(way.y), 0.01))
	return [(middle + way * reach).round(), way.normalized()]


## A marker pointing at an enemy you can't see.
func _off_screen(f: Dictionary, me: Dictionary, spot: Vector2, way: Vector2) -> void:
	draw_circle(spot, 11.0, View.FOE)
	draw_circle(spot, 9.0, Color("16181d"))
	var side := way.orthogonal() * 5.0
	draw_colored_polygon(PackedVector2Array([spot + way * 20.0, spot + way * 12.0 + side, spot + way * 12.0 - side]), View.FOE)
	_write(String(f.name).left(1), spot + Vector2(0.0, 4.0), TEXT, BOLD, 8, HORIZONTAL_ALIGNMENT_CENTER)
	var metres := Vector2(f.position.x - me.position.x, f.position.z - me.position.z).length()
	_write("%d m" % roundi(metres), spot + Vector2(0.0, 20.0 if way.y < 0.5 else -14.0), Color("f0c8bc"), REGULAR, 8, HORIZONTAL_ALIGNMENT_CENTER)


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
