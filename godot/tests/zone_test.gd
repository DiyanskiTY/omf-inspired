extends SceneTree
## Checks zone mode in the real 3D game: chosen in the menu, a ring drawn exactly where the rules count, the arrow to it,
## score and words, going out and coming back, a match won and one lost, and nothing left of it afterwards.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/zone_test.gd
## Add  -- --shots=<folder>  (without --headless) to save pictures as it goes; the window stays outside of the screen.
## Add  -- --only=menu,out  for some of it: menu orbit practice_bay step_yard foundry arrow out win crowd stays.

const ZoneRing := preload("res://scripts/zone_ring.gd")
const Holds := ZoneRing.Holds
const FIVE := ["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]

var main: Node
var menu: Control
var hud: Control
var ring: Node3D
var shots := ""
var only: PackedStringArray = []
var failures := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
			root.position = Vector2i(-6000, -6000)
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	main = load("res://main_3d.tscn").instantiate()
	menu = main.get_node("Hud/MatchMenu")
	hud = main.get_node("Hud/Panel")
	ring = main.get_node("Zone")
	root.add_child(main)
	_run.call_deferred()


func me() -> Dictionary: return main.fighters[0]
func state() -> Dictionary: return main._host.match_state()
func zone() -> Dictionary: return main._host.zone()
func flat(at: Vector3) -> Vector2: return Vector2(at.x, at.z)
func to_ring() -> float: return flat(me().position).distance_to(zone().at) - zone().radius


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func wait(count: int) -> void:
	for i in count:
		await physics_frame


## Waits until `done` says so, at most this many ticks. False: it never did.
func until(done: Callable, ticks := 6000) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return false


## The same, but the game draws only one tick out of eight. What you press counts in all of them.
func soon(done: Callable, ticks := 20000) -> bool:
	for i in ticks:
		if i % 8 == 7:
			await physics_frame
		else:
			var input: Array = main.scripted_input.call(i)
			main._host.set_input(0, input[0], input[1], input[2])
			main._host.tick()
		if done.call():
			await wait(2)
			await process_frame
			return true
	return false


func shot(shot_name: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(shot_name + ".png"))


func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait(2)


func button(text: String) -> Button:
	for b: Button in menu.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func says(text: String) -> bool:
	return menu.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with(text))


func fits() -> bool:
	var needs := menu.get_combined_minimum_size()
	return needs.x <= hud.size.x and needs.y <= hud.size.y and menu.size == hud.size


## You, as the rules have you now: `soon` is ahead of what is drawn.
func now() -> Dictionary: return main._host.fighters()[0]


func _nothing(_tick: int) -> Array:
	return [Vector2.ZERO, main.camera.yaw, 0]


## Runs into the ring and stays in the middle of it.
func _to_the_ring(_tick: int) -> Array:
	var way: Vector2 = zone().at - flat(now().position)
	return [way.normalized() if way.length() > 0.5 else Vector2.ZERO, atan2(way.x, way.y) if way.length() > 0.5 else now().facing, 0]


## Runs just into it and stays at its edge, with the middle behind you.
func _just_in(_tick: int) -> Array:
	var way: Vector2 = zone().at - flat(now().position)
	return [way.normalized() if way.length() > zone().radius - 0.3 else Vector2.ZERO, atan2(-way.x, -way.y), 0]


## Walks into the closest enemy and does nothing else.
func _walk_in(_tick: int) -> Array:
	var foes: Array = main.fighters.filter(func(f: Dictionary) -> bool: return f.team == 1 and f.state != "knocked_out")
	foes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.position.distance_to(me().position) < b.position.distance_to(me().position))
	return [Vector2.ZERO if foes.is_empty() else flat(foes[0].position - me().position).limit_length(), 0.0, 0]


func start(per_side: int, input: Callable, bots := "Fight back") -> void:
	menu.close() # a match that is over opens it
	main.scripted_input = input
	main.start_fight(per_side, PackedStringArray(FIVE.slice(0, per_side * 2)), "zone")
	main._host.set_dummy_mode(bots)
	await wait(2)


func _run() -> void:
	await wait(5)
	main.scripted_input = _nothing # so the game never takes the real mouse
	var parts := {"menu": _menu_checks, "arrow": _arrow_checks, "out": _out_and_back, "win": _win_and_lose, "crowd": _crowd_checks, "stays": _nothing_stays}
	for id: String in ["orbit", "practice_bay", "step_yard", "foundry"]:
		parts[id] = _drawn_checks.bind(id)
	for part: String in parts:
		if only.is_empty() or part in only:
			seed(5) # the same matches every time, whatever ran before
			await parts[part].call()
	print("%d failures" % failures)
	quit(1 if failures else 0)


func _menu_checks() -> void:
	check("the menu says how rounds are won, which is what it starts with", button("Mode: Rounds") != null and says("Win rounds by knocking everybody out."))
	for i in 12: # by keys alone: up to the row with mode and stage, and along it
		var focus := root.gui_get_focus_owner() as Button
		if focus == button("Mode: Rounds"):
			break
		await key(KEY_LEFT if focus.text.begins_with("Stage") else KEY_UP)
	await key(KEY_ENTER)
	check("Enter on it goes on to Zone, and a line says how that is won", button("Mode: Zone") != null and says("Hold the ring") and fits())
	await shot("1_menu")
	await key(KEY_ENTER)
	check("and back to Rounds", button("Mode: Rounds") != null and says("Win rounds"))
	await key(KEY_ENTER)
	button("5v5").pressed.emit()
	await wait(2)
	check("it all fits with 5v5 too", fits())
	button("1v1").pressed.emit()
	button("Fight").pressed.emit()
	await wait(3)
	check("Fight starts a match for the ring", not menu.visible and main.in_match() and state().mode == "zone" and zone().name == "Middle" and ring.visible)
	check("in large letters it says what to do (%s)" % ", ".join(hud._words_now(me())), hud._words_now(me()) == PackedStringArray(["Hold the ring", "First to 40 points"]))
	await shot("2_countdown")
	await key(KEY_M)
	check("the menu remembers the mode", button("Mode: Zone") != null)
	await key(KEY_M)


## What is drawn for a place: the parts that can be seen, the points of their triangles and what colour they have.
func parts(at: Vector2) -> Dictionary:
	if not ring._places.has(at) or not ring._places[at].all.visible:
		return {}
	var out := {}
	var place: Dictionary = ring._places[at]
	for who: int in Holds.values():
		if place.lines[who].visible:
			out[who] = place.lines[who]
	for part: String in ["inside", "next"]:
		if place[part].visible:
			out[part] = place[part]
	return out


func furthest(part: MeshInstance3D, from: Vector2) -> float:
	var out := 0.0
	for p: Vector3 in part.mesh.get_faces():
		out = maxf(out, flat(p).distance_to(from))
	return out


## Bots fight for the ring in this stage while it moves on and on: what is drawn is what the rules count.
func _drawn_checks(id: String) -> void:
	main.arena = id
	await start(3, _nothing)
	var wrong := {}
	var seen := {}
	var places := {}
	var said_next := Vector2.INF
	var was_at: Vector2 = zone().at
	var inside_most := 0
	for tick in 500:
		var drawn_at: int = main.ticks
		await soon(func() -> bool: return main.ticks > drawn_at)
		if state().phase == "over":
			break
		if state().phase != "fight":
			continue
		var z: Dictionary = hud.zone
		if z.at != was_at:
			if z.at != said_next:
				wrong["moved somewhere else than said"] = true
			was_at = z.at
			continue # on the tick on which it moves the rules have counted at the old place
		said_next = z.get("next_at", said_next)
		var drawn := parts(z.at)
		var inside := [0, 0]
		for f: Dictionary in main.fighters:
			if flat(f.position).distance_to(z.at) < z.radius and f.state != "knocked_out":
				inside[f.team] += 1
		inside_most = maxi(inside_most, inside[0] + inside[1])
		var holds: int = Holds.NOBODY if inside[0] == inside[1] else Holds.MINE if inside[0] > inside[1] else Holds.THEIRS
		seen[holds] = true
		if Array(z.inside) != inside:
			wrong["counts %s, standing in it %s" % [z.inside, inside]] = true
		if drawn.keys() != [holds, "inside"]:
			wrong["drawn %s, holds %s" % [drawn.keys(), holds]] = true
		elif drawn.inside.material_override.albedo_color != Color(ZoneRing.color_of(holds), ZoneRing.FILLED) or drawn[holds].material_override.albedo_color != ZoneRing.color_of(holds):
			wrong["colour"] = true
		if z.has("next_at") != (z.left <= 300) or z.has("next_at") and parts(z.next_at).keys() != ["next"]:
			wrong["next place"] = true
		if ring.get_children().filter(func(n: Node3D) -> bool: return n.visible).size() != (2 if z.has("next_at") else 1):
			wrong["more than one ring"] = true
	check("%s: three ways to hold it, and each looks as the rules say (%s)" % [id, "right" if wrong.is_empty() else ", ".join(wrong.keys().slice(0, 4))], wrong.is_empty() and seen.size() == 3 and inside_most >= 3)
	places.clear()
	await start(1, _nothing, "Stand")
	for k in 60: # every place; whoever starts in one scores there, so now and then a match is over
		if k > 0:
			await soon(func() -> bool: return zone().has("next_at") or state().phase == "over")
			if zone().has("next_at") and not places.has(zone().next_name):
				await shot("3_%s_next_%s" % [id, zone().next_name])
			await soon(func() -> bool: return not zone().has("next_at") or state().phase == "over")
			if state().phase == "over":
				await start(1, _nothing, "Stand")
		if not places.has(hud.zone.name):
			places[hud.zone.name] = true
			_on_the_floor(id)
		if places.size() == 5:
			break
	check("%s: it has been everywhere (%s)" % [id, ", ".join(places.keys())], places.size() == 5)


## The ring of now is as large as the rules have it and lies on the floor that is there.
func _on_the_floor(id: String) -> void:
	var z: Dictionary = hud.zone
	var place: Dictionary = ring._places[z.at]
	var reach: Array = place.lines.map(func(l: MeshInstance3D) -> float: return furthest(l, z.at))
	var right: bool = absf(reach[Holds.NOBODY] - z.radius) < 0.001 and absf(reach[Holds.MINE] - z.radius) < 0.001 and absf(reach[Holds.THEIRS] - z.radius - ZoneRing.TOOTH) < 0.001 and absf(furthest(place.inside, z.at) - z.radius) < 0.001 and absf(furthest(place.next, z.at) - z.radius) < 0.001
	var off := 0.0
	for part: MeshInstance3D in place.lines + [place.inside, place.next]:
		var points := part.mesh.get_faces()
		for k in range(0, points.size(), 3):
			var middle := (points[k] + points[k + 1] + points[k + 2]) / 3.0
			off = maxf(off, absf(middle.y - main.get_node("Arena").floor_at(middle) - ZoneRing.HEIGHT))
	check("%s, %s: as wide as it counts, and on the floor (%.3f m off)" % [id, z.name, off], right and off < 0.002)


func _arrow_checks() -> void:
	main.arena = "orbit"
	await start(1, _nothing, "Stand")
	await until(func() -> bool: return state().phase == "fight")
	await process_frame
	check("the ring in front of you needs no arrow", not hud._placed.has(hud.RING))
	main.camera.yaw += PI
	await wait(3)
	await process_frame
	check("behind you it has one", hud._placed.has(hud.RING) and hud.size.x > hud._placed[hud.RING].end.x)
	var below: Rect2 = hud._placed.get(hud.RING, Rect2())
	check("which points back (%s)" % below.get_center(), below.get_center().y > hud.size.y * 0.6)
	await shot("4_arrow")
	await soon(func() -> bool: return zone().has("next_at"))
	check("the next place has an arrow of its own if you can't see it, or is in sight", hud.zone.has("next_at") and hud._placed.has(hud.NEXT_RING) == _out_of_sight(hud.zone.next_at))
	await shot("4b_next")
	main.scripted_input = _just_in
	await until(func() -> bool: return to_ring() < -0.2)
	await wait(30)
	main.camera.yaw = me().facing
	await wait(3)
	await process_frame
	check("in the ring there is none, also when its middle is behind you", to_ring() < 0.0 and _out_of_sight(hud.zone.at) and not hud._placed.has(hud.RING))
	main.scripted_input = _to_the_ring
	await until(func() -> bool: return hud.zone.holds == 0)
	await process_frame
	await shot("5_held")
	check("you hold it, and it says one in (%s)" % [hud.zone.inside], Array(hud.zone.inside) == [1, 0])


func _out_of_sight(at: Vector2) -> bool:
	return not Rect2(Vector2.ZERO, hud.size).grow(-6.0).has_point(hud.to_screen.call(Vector3(at.x, me().position.y, at.y)))


func _out_and_back() -> void:
	main.arena = "orbit"
	await start(3, _walk_in)
	check("you go out", await until(func() -> bool: return me().state == "knocked_out", 9000))
	await process_frame
	check("and it says when you come back (%s)" % hud.out_line, hud.out_line == "You are out. Back in 5")
	await wait(130)
	await process_frame
	check("the seconds go down while you watch a teammate (%s)" % hud.out_line, hud.out_line.begins_with("Back in 3. Watching ") and main.watched in [1, 2])
	await shot("6_out")
	var lay: Vector3 = me().position
	main.scripted_input = _nothing
	var slid := 0.0
	check("then you are back", await until(func() -> bool: return me().state != "knocked_out", 300))
	await process_frame
	var at_once: bool = main._views[0].clip == "idle" and main._views[0]._blend_left == 0.0
	for k in 6:
		await process_frame
		slid = maxf(slid, flat(main._views[0].position).distance_to(flat(me().position)))
	check("somewhere else, standing, without sliding there (%.1f m away, %.2f m off)" % [lay.distance_to(me().position), slid], lay.distance_to(me().position) > 3.0 and slid < 0.1 and at_once)
	# In the last seconds before it moves you come back looking at the next place.
	var goal := {"at": zone().get("next_at", zone().at)}
	check("camera and bars are yours, and you look at the ring, or at the next place once it is known", main.watched == 0 and hud.local_slot == 0 and main.camera._follow.distance_to(me().position) < 0.5 and absf(angle_difference(main.camera.yaw, _way(me(), goal))) < 0.05)
	check("nothing says you are out any more", hud.out_line.is_empty())
	var safe := func() -> bool: return hud._notes.any(func(n: Dictionary) -> bool: return n.slot == 0 and n.text == "Safe")
	check("SAFE stands there, and your bars are full", safe.call() and me().safe > 0 and me().health == 1.0 and me().armor == 1.0)
	await shot("7_back")
	var bright := {}
	while me().safe > 0:
		await process_frame
		bright[main._views[0]._skin.get_shader_parameter("flash")] = true
	check("as long as it lasts you blink (%s)" % [bright.keys()], bright.size() == 2)
	await wait(2)
	await process_frame
	check("and both end with the protection", not safe.call() and main._views[0]._skin.get_shader_parameter("flash") == 1.0)
	check("for the others as well", main.fighters.all(func(f: Dictionary) -> bool: return f.safe > 0 or not hud._notes.any(func(n: Dictionary) -> bool: return n.slot == f.slot and n.text == "Safe")))


func _way(f: Dictionary, z: Dictionary) -> float:
	var way: Vector2 = z.at - flat(f.position)
	return atan2(way.x, way.y)


func _win_and_lose() -> void:
	main.arena = "orbit"
	menu.where = "orbit"
	menu.mode = "zone"
	await start(1, _to_the_ring, "Stand")
	var half := await soon(func() -> bool: return state().points[0] >= 20)
	await shot("8_half")
	check("alone in the ring you score every second", half and state().points[1] == 0)
	check("40 points are the match", await soon(func() -> bool: return state().phase == "over") and state().winners == PackedInt32Array([0]) and state().points[0] == 40)
	check("and it says so", hud._words_now(me()) == PackedStringArray(["You win", ""]))
	await shot("9_you_win")
	await until(func() -> bool: return menu.visible, 300)
	await wait(1)
	check("the menu too, with the points", menu.visible and says("You win") and says("40 : %d" % state().points[1]) and fits())
	main.scripted_input = _nothing
	button("Again").pressed.emit()
	await wait(3)
	check("Again is for the ring again, from nothing", state().mode == "zone" and state().points == PackedInt32Array([0, 0]) and zone().name == "Middle")
	check("if you do nothing the bot wins", await soon(func() -> bool: return state().phase == "over") and state().winners == PackedInt32Array([1]) and state().points[1] == 40)
	await until(func() -> bool: return menu.visible, 300)
	check("and the menu says that", says("You lose") and says("%d : 40" % state().points[0]))
	menu.close()
	await start(1, _walk_in, "Stand") # side by side nobody gets further
	await soon(func() -> bool: return state().phase == "over" or state().phase == "fight" and state().clock < 300)
	await shot("10_hurry")
	await soon(func() -> bool: return state().phase == "over")
	check("after five minutes the time is up (%s)" % ", ".join(hud._words_now(me())), hud._words_now(me()) == PackedStringArray([hud.outcome(state().winners, 0, "You win", "You lose", "Drawn match"), "Time up"]) and state().points[0] < 40 and state().points[1] < 40 and hud._clock == 0)


## A 5v5 in every stage: score, words, bars and arrows never cover each other or leave the screen.
func _crowd_checks() -> void:
	var screen := Rect2(Vector2.ZERO, hud.size)
	var arrows := {}
	for id: String in ["orbit", "step_yard"]:
		main.arena = id
		await start(5, _walk_in)
		check("%s: arrows have room of their own beside the score" % id, not hud._free_area().grow_individual(hud.ARROW.x / 2.0, hud.ARROW.y / 2.0, hud.ARROW.x / 2.0, hud.ARROW.y / 2.0).intersects(hud._score_box()))
		var bad := 0
		var pictures := 0
		var was: Array[Rect2] = []
		for tick in 2400:
			await process_frame
			if hud.match_state.is_empty() or hud.zone.is_empty():
				continue
			var words: PackedStringArray = hud._words_now(main.fighters[hud.local_slot])
			var fixed: Array[Rect2] = [hud._score_box()]
			if words[0]:
				fixed.append(hud._words_box(words))
			if hud.out_line:
				fixed.append(hud._out_box())
				fixed.append_array(hud._panels(false).slice(0, 2).map(func(r: Rect2) -> Rect2: return r.intersection(screen))) # your bars and skills
			var ok := fixed.all(func(r: Rect2) -> bool: return screen.encloses(r))
			for i in fixed.size():
				for j in i:
					ok = ok and not fixed[i].intersects(fixed[j])
			var boxes: Array = hud._placed.values()
			for i in boxes.size():
				ok = ok and not was.any(func(r: Rect2) -> bool: return r.grow(-1.0).intersects(boxes[i]))
				for j in i:
					ok = ok and not boxes[i].grow(-1.0).intersects(boxes[j])
			for which: int in [hud.RING, hud.NEXT_RING]:
				if hud._placed.has(which):
					arrows[which] = true
					ok = ok and screen.encloses(hud._placed[which])
			was = fixed
			pictures += 1
			bad += 0 if ok else 1
			main.camera.yaw += 0.004 # so that every side is looked at
			if tick in [60, 500, 1100, 1700]:
				await shot("11_%s_5v5_%d" % [id, tick])
		check("%s, 5v5: score, words, bars and arrows keep clear of each other (%d of %d pictures don't)" % [id, bad, pictures], bad == 0 and pictures > 2000)
	check("with arrows to the ring and to the next place among them", arrows.size() == 2)
	check("the widest it can say fits into its box", ["Three marks next: 5", "One mark next: 5"].all(func(t: String) -> bool: return hud.REGULAR.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x <= hud._score_box().size.x))


func _nothing_stays() -> void:
	main.arena = "orbit"
	main.scripted_input = _nothing
	await start(1, _nothing)
	main._start_practice("", "orbit")
	await wait(3)
	await process_frame
	check("in practice there is no ring, arrow or score", hud.zone.is_empty() and ring.get_children().all(func(n: Node3D) -> bool: return not n.visible or n.is_queued_for_deletion()) and not hud._placed.has(hud.RING) and not main.in_match())
	main.start_fight(1, PackedStringArray(["striker", "vex"]))
	await until(func() -> bool: return state().phase == "fight")
	check("nor in a match of rounds", state().mode == "rounds" and hud.zone.is_empty() and ring.get_children().all(func(n: Node3D) -> bool: return not n.visible or n.is_queued_for_deletion()) and hud._words_now(me())[0] == "Fight" and state().to_win == 3)
