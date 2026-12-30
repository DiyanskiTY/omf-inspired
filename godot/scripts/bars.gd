extends RefCounted
## Health bars. What a combo takes stays as a thin pale line until the combo is over, and what stands above a
## head makes room for its neighbours. Knows no rules: everything comes from the fighters' snapshots.

const INK := Color("0a0b10")
const EMPTY := Color("1e2430")
const LOST := Color("dcbfb6")
const ARMOR := Color("86a9c0")
const HEALTH := Color("5f9e6a")
const FOE_HEALTH := Color("c8463c")
const STAMINA := Color("c9a552")
const LOW := 0.25 ## of the health; below it your own bar blinks

## Seconds after the last blow until the pale part goes, and how fast (whole bars a second).
const LOST_STAYS := 0.35
const LOST_GOES := 0.9
## How fast a bar comes back to its head, per second.
const COMES_BACK := 6.0
## Nine on one spot need about this many; usually one or two are enough.
const ROUNDS := 40
## The room a small one takes: the bar and a point at each end.
const SMALL := Vector2(50.0, 10.0)
const POINT := 5.0

## slot -> {health, armor: what the pale part still shows, calm: seconds since the last blow}
var _lost := {}
## Any key -> how far it is pushed away from where it wants to be. The next picture starts from there, so
## nothing jumps.
var _pushed := {}


## Every drawn frame.
func remember(fighters: Array, delta: float) -> void:
	for f: Dictionary in fighters:
		var had: Dictionary = _lost.get_or_add(f.slot, {"health": f.health, "armor": f.armor, "calm": 0.0})
		var comboed: bool = (f.combo_hits > 0 or f.state in ["knockdown", "launched"]) and f.state != "knocked_out"
		had.calm = 0.0 if comboed else had.calm + delta
		for bar: String in ["health", "armor"]:
			var goes := LOST_GOES * delta if had.calm > LOST_STAYS else 0.0
			had[bar] = maxf(f[bar], had[bar] - goes)


## Where each of `wanted` (key -> Rect2) goes so that none covers another. `fixed` ones don't move.
func make_room(wanted: Dictionary, fixed: Array[Rect2], inside: Rect2, delta: float) -> Dictionary:
	var at := {}
	for key: Variant in wanted:
		at[key] = wanted[key]
		at[key].position += _pushed.get(key, Vector2.ZERO) * exp(-COMES_BACK * delta)
	var wedged := not _spread(at, fixed, inside)
	for key: Variant in at if wedged else {}: # one that is stuck between two others jumps clear of all
		var others := fixed.duplicate()
		for other: Variant in at:
			if not is_same(other, key):
				others.append(at[other])
		if others.any(func(o: Rect2) -> bool: return _apart(o, at[key]) != Vector2.ZERO):
			at[key] = clear_of(at[key], others, inside)
	_pushed = {}
	for key: Variant in at:
		_pushed[key] = at[key].position - wanted[key].position
		at[key].position = at[key].position.round()
	return at


## Pushes them apart, the shortest way each, until none covers another. False: some still do.
func _spread(at: Dictionary, fixed: Array[Rect2], inside: Rect2) -> bool:
	var keys := at.keys()
	for round_ in ROUNDS:
		var moved := false
		for i in keys.size():
			for j in range(i + 1, keys.size()):
				var way := _apart(at[keys[i]], at[keys[j]])
				if way:
					moved = true
					at[keys[i]].position -= way / 2.0
					at[keys[j]].position += way / 2.0
			for block in fixed:
				var way := _apart(block, at[keys[i]])
				moved = moved or way != Vector2.ZERO
				at[keys[i]].position += way
			var kept: Vector2 = at[keys[i]].position.clamp(inside.position, inside.end - at[keys[i]].size)
			moved = moved or kept != at[keys[i]].position
			at[keys[i]].position = kept
		if not moved:
			return true
	return false


## Where `box` goes to be clear of `blocks`: straight up, or straight down when there is no room above.
static func clear_of(box: Rect2, blocks: Array[Rect2], inside: Rect2) -> Rect2:
	var start := Rect2(box.position.clamp(inside.position, inside.end - box.size), box.size)
	for up: bool in [true, false]:
		var at := start
		var moved := true
		while moved: # always the same way, so it ends
			moved = false
			for block in blocks:
				if at.intersects(block):
					at.position.y = block.position.y - at.size.y - 1.0 if up else block.end.y + 1.0
					moved = true
		if inside.encloses(at):
			return at
	return start


## The shortest way `b` has to go to be clear of `a`, or zero.
static func _apart(a: Rect2, b: Rect2) -> Vector2:
	var overlap := a.intersection(b).size
	if overlap.x <= 0.0 or overlap.y <= 0.0:
		return Vector2.ZERO
	var way := b.get_center() - a.get_center()
	if overlap.y <= overlap.x:
		return Vector2(0.0, overlap.y + 0.5) * (1.0 if way.y > 0.0 else -1.0)
	return Vector2(overlap.x + 0.5, 0.0) * (1.0 if way.x > 0.0 else -1.0)


## Above a head. An enemy's has pointed ends, so the sides differ by more than colour. `chosen`: the one
## whose large bar is up in the corner. `head` is where the line to its owner ends when it was pushed away.
func draw_small(on: CanvasItem, box: Rect2, f: Dictionary, foe: bool, chosen: bool, head: Vector2) -> void:
	var foot := Vector2(clampf(head.x, box.position.x + 4.0, box.end.x - 4.0), box.end.y)
	if foot.distance_to(head) > 14.0 and head.y > foot.y:
		on.draw_line(foot, head, Color(FOE_HEALTH if foe else HEALTH, 0.7), 1.0)
	var frame := Color("e8ecee") if chosen else INK
	var bar := box.grow_individual(-POINT, 0.0, -POINT, 0.0)
	on.draw_rect(bar, frame)
	if foe:
		for side: float in [-1.0, 1.0]:
			var middle := bar.get_center() + Vector2(side * bar.size.x / 2.0, 0.0)
			for layer: Array in [[POINT, frame], [POINT - 1.5, FOE_HEALTH]]: # red ones: black can't be seen on the dark floor
				on.draw_colored_polygon(PackedVector2Array([middle + Vector2(0.0, -layer[0]), middle + Vector2(side * layer[0], 0.0), middle + Vector2(0.0, layer[0])]), layer[1])
	var inner := bar.grow(-1.0)
	_bar(on, Rect2(inner.position, Vector2(inner.size.x, 3.0)), f.armor, _lost.get(f.slot, f).armor, ARMOR)
	_bar(on, Rect2(inner.position + Vector2(0.0, 4.0), Vector2(inner.size.x, 4.0)), f.health, _lost.get(f.slot, f).health, FOE_HEALTH if foe else HEALTH)


## A large one: armour above health. Your own also shows stamina. `mirrored` ones empty towards the right.
func draw_large(on: CanvasItem, at: Vector2, width: float, f: Dictionary, color: Color, mirrored: bool, stamina: bool) -> void:
	on.draw_rect(Rect2(at - Vector2.ONE, Vector2(width + 2.0, 27.0 if stamina else 20.0)), INK)
	_bar(on, Rect2(at, Vector2(width, 6.0)), f.armor, _lost.get(f.slot, f).armor, ARMOR, mirrored, 4)
	_bar(on, Rect2(at + Vector2(0.0, 7.0), Vector2(width, 11.0)), f.health, _lost.get(f.slot, f).health, color, mirrored, 4)
	if stamina:
		_bar(on, Rect2(at + Vector2(0.0, 19.0), Vector2(width, 6.0)), f.stamina, 0.0, STAMINA, mirrored, 4)


## `parts`: thin lines that split it, so an amount can be read. What is lost is only a line, because it is
## brighter than what is left: as tall as the bar, it made a nearly empty one look full.
func _bar(on: CanvasItem, area: Rect2, amount: float, had: float, color: Color, mirrored := false, parts := 1) -> void:
	on.draw_rect(area, EMPTY)
	for layer: Array in [[had, LOST, ceilf(area.size.y / 3.0)], [amount, color, area.size.y]]:
		var wide := roundf(area.size.x * clampf(layer[0], 0.0, 1.0))
		if wide > 0.0:
			var from := Vector2(area.size.x - wide if mirrored else 0.0, floorf((area.size.y - layer[2]) / 2.0))
			on.draw_rect(Rect2(area.position + from, Vector2(wide, layer[2])), layer[1])
	if parts > 1:
		var lit := roundf(area.size.x * clampf(amount, 0.0, 1.0)) # a light upper edge
		on.draw_rect(Rect2(area.position + Vector2(area.size.x - lit if mirrored else 0.0, 0.0), Vector2(lit, 1.0)), color.lightened(0.35))
	for i in range(1, parts):
		on.draw_rect(Rect2(area.position + Vector2(roundf(area.size.x * i / parts), 0.0), Vector2(1.0, area.size.y)), Color(INK, 0.75))
