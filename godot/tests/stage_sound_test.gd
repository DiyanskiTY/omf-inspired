extends "res://tests/sound_test.gd"
## Checks what the stage and the tournament sound like, in the real 3D game: warnings, the floor going off, whoever it gets,
## the horn, the ring of zone mode, who watches, and the buttons of the menu (docs/SOUND.md). A warning only for who stands
## in it, nothing twice, nothing that goes on.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/stage_sound_test.gd

const Stage := preload("res://scripts/stage_sounds.gd")

## What the rules said after each tick, for working out afterwards what should have been heard.
var seen: Array[Dictionary] = []


func _run() -> void:
	_begin()
	main._menu.close()
	_buses()
	await _a_match()
	await _the_foundry()
	await _how_near()
	await _the_ring()
	await _what_it_does()
	await _who_watches()
	await _one_at_a_time()
	await _a_crowded_match()
	await _nothing_stays_of_it()
	await _buttons()
	print("%d failures" % failures)
	quit(1 if failures else 0)


func tell(list: Array) -> Array: return list.map(func(h: Dictionary) -> String: return "%d %s %.0f" % [h.tick, h.sound, h.db])
func stage(start: String) -> Array: return staged.filter(func(h: Dictionary) -> bool: return h.sound.begins_with(start))


func _buses() -> void:
	var to := func(bus: StringName) -> StringName: return AudioServer.get_bus_send(AudioServer.get_bus_index(bus))
	check("what the stage says goes through the slider of the fight, the crowd has its own", to.call(&"Stage") == &"Fight" and to.call(&"Crowd") == &"Master" and Loudness.SLIDERS.crowd[1] == &"Crowd")


## Runs this many ticks and writes down what the rules say. `steer` sets what you press.
func _watch(ticks: int, steer: Callable) -> void:
	for i in ticks:
		steer.call()
		await physics_frame
		seen.append({"tick": main.ticks, "panels": main._host.panels(), "core": main._host.core(), "fire": main._host.fire(), "zone": main._host.zone(),
			"phase": main._match.phase, "mode": main._match.mode, "round": main._match.round, "me": main.fighters[main.watched].duplicate()})


## To the closest enemy, and light all the time.
func _hunt() -> void:
	var way := Vector3.INF
	for f: Dictionary in main.fighters:
		if f.team != me().team and f.state != "knocked_out" and f.position.distance_to(me().position) < way.length():
			way = (f.position - me().position) * Vector3(1, 0, 1)
	if way != Vector3.INF:
		want[1] = atan2(way.x, way.z)
		want[0] = Vector2(way.x, way.z).normalized() if way.length() > 1.4 else Vector2.ZERO
	want[2] = LMB if main.ticks % 18 < 2 else 0


## How far you are from the edge of what glows, worked out by trying places on it.
func _away(what: String, s: Dictionary) -> float:
	var at := Vector2(s.me.position.x, s.me.position.z)
	var best := INF
	match what:
		"panel":
			for middle: Vector2 in s.panels.lit:
				for i in 180:
					best = minf(best, 0.0 if at.distance_to(middle) <= s.panels.tile * 1.5 else at.distance_to(middle + Vector2.from_angle(i * TAU / 180.0) * s.panels.tile * 1.5))
		"core":
			best = maxf(0.0, at.length() - s.core.radius)
		"fire":
			for i in 121:
				var angle: float = s.fire.middles[s.fire.arc] + (i / 120.0 - 0.5) * s.fire.wide
				for k in 17:
					best = minf(best, at.distance_to(Vector2(sin(angle), cos(angle)) * lerpf(s.fire.from, s.fire.to, k / 16.0)))
	return best


## What should have been heard of the floor: [tick, sound]. Within a hand's breadth of a border either is right: `may`.
func _floor_due() -> Dictionary:
	var due := []
	var may := []
	for what: String in ["panel", "core", "fire"]:
		var warned := false
		var went := false
		for s in seen:
			var state: Dictionary = s[what + "s"] if what == "panel" else s[what]
			var lit: bool = not state.get("lit", PackedVector2Array()).is_empty() if what == "panel" else state.get("lit", false)
			if not lit:
				warned = false
				went = false
				continue
			if state.left == 0 and not went:
				went = true
				var away := _away(what, s)
				if shocks.any(func(e: Dictionary) -> bool: return e.tick == s.tick and e.mine and not e.knocked_out):
					continue
				if absf(away - 3.0) < 0.15:
					may.append([s.tick, what + "_goes"])
				elif away < 3.0:
					due.append([s.tick, what + "_goes"])
			elif state.left >= 15 and not warned and s.me.state != "knocked_out":
				var away := _away(what, s)
				if away < 0.85:
					warned = true
					due.append([s.tick, what + "_warns"])
				elif away < 1.15 and staged.any(func(h: Dictionary) -> bool: return h.tick == s.tick and h.sound == what + "_warns"):
					warned = true
					may.append([s.tick, what + "_warns"])
	return {"due": due, "may": may}


func _compare(where: String, kinds: Array, least: int) -> void:
	var heard_now := staged.filter(func(h: Dictionary) -> bool: return h.sound.get_slice("_", 0) in ["panel", "core", "fire"]).map(func(h: Dictionary) -> Array: return [h.tick, h.sound])
	var should := _floor_due()
	var missing: Array = should.due.filter(func(d: Array) -> bool: return d not in heard_now)
	var too_much := heard_now.filter(func(h: Array) -> bool: return h not in should.due and h not in should.may or heard_now.count(h) > 1)
	check("%s: %d signs of the floor, each once and when it is due; missing %s, too much %s" % [where, heard_now.size(), missing, too_much], missing.is_empty() and too_much.is_empty() and heard_now.size() >= least)
	for kind: String in kinds:
		check("%s: among them %s (%d)" % [where, kind, stage(kind).size()], stage(kind).size() > 0)
	var loud := staged.filter(func(h: Dictionary) -> bool: return h.sound.ends_with("_warns") and h.rank != Desk.Rank.MINE or h.sound.ends_with("_goes") and h.rank != Desk.Rank.LEAST)
	check("%s: a warning never gives way, going off does first %s" % [where, tell(loud)], loud.is_empty())


## Every shock and burn of the rules is heard on its tick: yours in full, what the others get once and faint.
func _shocks_fit(where: String) -> void:
	var wrong := []
	var ticks := {}
	for e in shocks:
		ticks.get_or_add(e.tick, []).append(e)
	for tick: int in ticks:
		var due := []
		var others := false
		var mine := 0
		for e: Dictionary in ticks[tick]:
			if e.knocked_out:
				continue
			var what: String = "wire" if e.wall >= 0 else "burn" if e.burns else "shock"
			if e.mine:
				due.append([what, 0.0 if mine == 0 else -4.0])
				mine += 1
			elif not others:
				others = true
				due.append([what, -12.0])
		var does := heard.filter(func(h: Dictionary) -> bool: return h.tick == tick and h.sound in ["shock", "wire", "burn"]).map(func(h: Dictionary) -> Array: return [h.sound, h.db])
		due.sort()
		does.sort()
		if due != does:
			wrong.append([tick, due, does])
	var more := heard.filter(func(h: Dictionary) -> bool: return h.sound in ["shock", "wire", "burn"] and h.tick not in ticks)
	check("%s: %d shocks, each is heard as it happens %s %s" % [where, shocks.size(), wrong, tell(more)], wrong.is_empty() and more.is_empty() and shocks.size() > 0)


## The horn: at "Fight", and after the last blow and the cheer of a match. The end of a round has none.
func _horn_fits(where: String) -> Array:
	var due := []
	for i in range(1, seen.size()):
		if seen[i - 1].phase == "countdown" and seen[i].phase == "fight":
			due.append([seen[i].tick, "horn_fight"])
		elif seen[i - 1].phase == "fight" and seen[i].phase == "over" and seen[i].tick + 75 <= seen[-1].tick:
			due.append([seen[i].tick + 75, "horn_over"])
	var does := stage("horn").map(func(h: Dictionary) -> Array: return [h.tick, h.sound])
	check("%s: the horn at \"Fight\", and 75 ticks after the end of the match (%s, %s)" % [where, due, does],
		due == does and stage("horn").all(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.MINE and h.db == 0.0 and h.bus == &"Stage"))
	return due.map(func(d: Array) -> String: return d[1])


## They cheer 20 ticks after every knockout and every end of a round, once the blow is over. Whoever goes down while they still
## do has had it, unless that one counts for more; and there is no cheer without a reason.
func _cheers_fit(where: String) -> void:
	var reasons := knockouts.map(func(k: Dictionary) -> Array: return [k.tick + 20, 0.0 if k.mine else -5.0])
	for i in range(1, seen.size()):
		if seen[i - 1].phase == "fight" and seen[i].phase != "fight":
			reasons.append([seen[i].tick + 20, 3.0])
	reasons = reasons.filter(func(r: Array) -> bool: return r[0] <= seen[-1].tick)
	var cheers := stage("crowd").map(func(h: Dictionary) -> Array: return [h.tick, h.db])
	var wrong := []
	for r: Array in reasons:
		if not cheers.any(func(c: Array) -> bool: return c[0] <= r[0] and c[0] > r[0] - 60 and c[1] >= r[1]):
			wrong.append(["no cheer", r])
	for i in cheers.size():
		if not reasons.any(func(r: Array) -> bool: return r[1] == cheers[i][1] and r[0] >= cheers[i][0] and r[0] < cheers[i][0] + 20) \
				or not reasons.any(func(r: Array) -> bool: return r[0] == cheers[i][0]):
			wrong.append(["for nothing", cheers[i]])
		if i > 0 and cheers[i][0] - cheers[i - 1][0] < 60 and cheers[i][1] <= cheers[i - 1][1]:
			wrong.append(["on top of another", cheers[i]])
	check("%s: %d knockouts, %d reasons to cheer, %d cheers, each 20 ticks later %s" % [where, knockouts.size(), reasons.size(), cheers.size(), wrong], wrong.is_empty() and cheers.size() >= 2)
	check("%s: nothing takes its voice from a cheer" % where, stage("crowd").all(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.MINE and h.bus == &"Crowd"))


## A whole match of 1v1 in Orbit, with its panels, its core and its rounds.
func _a_match() -> void:
	main._go_to("orbit")
	seed(7)
	main.start_fight(1, PackedStringArray(["striker", "vex"]))
	forget()
	seen.clear()
	var over := [0]
	while over[0] < 90 and seen.size() < 9000:
		await _watch(1, _hunt)
		over[0] += int(main._match.phase == "over")
	_compare("a match in Orbit (%d s)" % (seen.size() / 60), ["panel_warns", "panel_goes", "core"], 6)
	_shocks_fit("Orbit")
	var blown := _horn_fits("Orbit")
	check("one horn for each \"Fight\" and one for the end of the match (%s)" % [blown], blown.count("horn_over") == 1 and blown[-1] == "horn_over" and blown.count("horn_fight") >= 3 and blown.size() == blown.count("horn_fight") + 1)
	_cheers_fit("Orbit")
	check("and nothing of zone mode", stage("ring").is_empty())


## In the pit of the Foundry, always to the arc that is next: by turns onto its grate, and two metres away from it.
func _the_foundry() -> void:
	main.floor_hazards = true
	main._start_practice("striker", "foundry")
	await practice(["striker", "vex"], "Stand", 99.0)
	main.my_health_locked = true
	main._lock_health()
	forget()
	seen.clear()
	var go := func() -> void:
		var fire: Dictionary = main._host.fire()
		var at := Vector2(me().position.x, me().position.z)
		var ahead := clampf(angle_difference(atan2(at.x, at.y), fire.middles[fire.arc]), -0.6, 0.6)
		var angle := atan2(at.x, at.y) + ahead
		var far := 5.2 if absf(ahead) > 0.3 or seen.size() / 300 % 2 else 7.5
		var to := Vector2(sin(angle), cos(angle)) * far - at
		want = [to.normalized() if to.length() > 0.15 else Vector2.ZERO, 0.0, 0]
	await _watch(3300, go)
	_compare("the Foundry", ["fire_warns", "fire_goes"], 8)
	_shocks_fit("the Foundry")
	check("in practice there is no horn, and nobody else says anything %s" % [tell(stage("horn") + stage("ring"))], stage("horn").is_empty() and stage("ring").is_empty())
	main.my_health_locked = false
	main.floor_hazards = false


## How near is near: 300 places all over the stage for each of the three, asked directly and compared with trying out points.
## Warned up to a metre away, not in the last 15 ticks and not when knocked out; going off up to three, and from its closest point.
func _how_near() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 11
	for what: String in ["core", "panel", "fire"]:
		main._start_practice("striker", "foundry" if what == "fire" else "orbit")
		await practice(["striker", "vex"])
		var wrong := []
		var said := {"warns": 0, "goes": 0}
		for i in 300:
			var spot := Vector2.from_angle(chance.randf() * TAU) * sqrt(chance.randf()) * 13.0
			var left: int = [75, 15, 14, 1, 0, 0][i % 6]
			var out := i % 12 in [1, 5]
			var s := {"panels": {}, "core": {}, "fire": {}}
			match what:
				"core": s.core = main._host.core().merged({"lit": true, "left": left}, true)
				"panel": s.panels = main._host.panels().merged({"lit": PackedVector2Array([Vector2(8, 3), Vector2(-4, -7), Vector2(1, 2)]), "left": left}, true)
				"fire": s.fire = main._host.fire().merged({"lit": true, "left": left, "arc": i / 6 % 4}, true)
			s.me = me().merged({"position": Vector3(spot.x, me().position.y, spot.y), "state": "knocked_out" if out else "free"}, true)
			var away := _away(what, s)
			var within := 3.0 if left == 0 else 1.0
			if absf(away - within) < 0.1:
				continue
			desk.silence()
			sounds.stage.clear()
			staged.clear()
			sounds.stage.on_tick([s.me], s.panels, s.core, s.fire, {}, main._match)
			var due := [] if away > within or left in [14, 1] or left > 0 and out else [what + ("_goes" if left == 0 else "_warns")]
			var does := staged.map(func(h: Dictionary) -> String: return h.sound)
			var from := 0.0
			if does:
				said[does[0].get_slice("_", 1)] += 1
				var newest: RefCounted = desk._voices.reduce(func(a: RefCounted, b: RefCounted) -> RefCounted: return a if a.ticket > b.ticket else b)
				from = Vector2(newest.player.position.x, newest.player.position.z).distance_to(spot)
			if due != does or does and absf(from - away) > 0.1:
				wrong.append([spot, left, out, away, from, due, does])
		check("%s: at 300 places all over the stage you hear of it where you should (%s) %s" % [what, said, wrong.slice(0, 3)], wrong.is_empty() and said.warns >= 6 and said.goes >= 12)
	desk.silence()
	sounds.clear()


## Zone mode: who has the ring, once they have held it for a second, and where it goes.
func _the_ring() -> void:
	main._go_to("orbit")
	seed(5)
	main.start_fight(1, PackedStringArray(["striker", "vex"]), "zone")
	forget()
	seen.clear()
	await _watch(4300, _hunt)
	var due := []
	var named := -1
	var long := 0
	for i in seen.size():
		if seen[i].phase != "fight":
			continue
		var now: Dictionary = seen[i].zone
		long = long + 1 if i > 0 and seen[i - 1].phase == "fight" and seen[i - 1].zone.holds == now.holds else 1
		if now.has("next_at") and not seen[i - 1].zone.has("next_at"):
			due.append([seen[i].tick, "ring_moves"])
		if now.holds >= 0 and now.holds != named and long == 60:
			named = now.holds
			due.append([seen[i].tick, "ring_ours" if named == me().team else "ring_theirs"])
	var does := stage("ring").map(func(h: Dictionary) -> Array: return [h.tick, h.sound])
	var kinds := {}
	for d: Array in due:
		kinds[d[1]] = kinds.get(d[1], 0) + 1
	check("the ring: %s; due %s, heard %s" % [kinds, due, does], due == does and kinds.size() == 3)
	var changes := range(1, seen.size()).filter(func(i: int) -> bool: return seen[i].zone.holds != seen[i - 1].zone.holds).size()
	check("not with every step in and out of it (%d changes, %d signs)" % [changes, does.size()], does.size() < changes)
	_horn_fits("zone mode")
	_cheers_fit("zone mode")


func _shock(slot: int, more := {}) -> void:
	var event := {"slot": slot, "position": main.fighters[slot].position, "wall": -1, "holds": 40, "burns": false, "damage": 90.0, "knocked_out": false}
	event.merge(more, true)
	main._show_shock(event)


## Wire, floor and fire each have their own; a knockout is one sound.
func _what_it_does() -> void:
	main._go_to("orbit")
	await practice(["striker", "vex", "vex", "vex"])
	var said := {}
	for how: Array in [["floor", 0, {}], ["fire", 0, {"burns": true}], ["wire", 0, {"wall": 0}], ["others", 2, {}], ["both others", 2, {}], ["out", 0, {"knocked_out": true}]]:
		forget()
		_shock(how[1], how[2])
		if how[0] == "both others":
			_shock(3)
		said[how[0]] = heard.map(func(h: Dictionary) -> Array: return [h.sound, h.db, h.rank, h.bus])
		await wait(2)
	var full := [0.0, Desk.Rank.MINE, &"Blows"]
	var faint := [["shock", -12.0, Desk.Rank.OTHERS, &"Blows"]]
	check("the floor shocks, the fire burns, the wire holds, each with its own sound, and what others get is faint and only one (%s)" % [said],
		said.floor == [["shock"] + full] and said.fire == [["burn"] + full] and said.wire == [["wire"] + full] and said.others == faint and said["both others"] == faint)
	check("a knockout by the floor is one sound", said.out == [["knockout_steel", 0.0, Desk.Rank.MINE, &"Knockout"]])
	forget()
	_shock(0)
	await wait(2)
	_shock(0)
	check("the next tick is another shock, as loud (%s)" % [tell(heard)], heard.size() == 2 and heard[1].db == 0.0)
	await wait(2)


## The same crowd in both painted stages, none in the grey ones. They cheer for every knockout, less for one of others.
func _who_watches() -> void:
	for where: String in ["orbit", "foundry", "practice_bay", "step_yard"]:
		main._start_practice("striker", where)
		await practice(["striker", "vex", "vex"])
		var said := []
		for mine: bool in [false, true]:
			await wait(90)
			forget()
			var on: int = main.ticks
			sounds._knock_out(foe(), foe().position, mine)
			await wait(40)
			said.append(staged.map(func(h: Dictionary) -> Array: return [h.sound, h.db, h.tick - on]))
		check("%s: they cheer for a knockout of others and for yours, once the blow is over (%s)" % [where, said],
			said == ([[["crowd_orbit", -5.0, 21]], [["crowd_orbit", 0.0, 21]]] if where in ["orbit", "foundry"] else [[], []]))
	main._go_to("orbit")


## Several knockouts close together: one cheer, unless yours comes on top of one for others.
func _one_at_a_time() -> void:
	await practice(["striker", "vex"])
	for plan: Array in [[{0: true, 10: true, 30: true, 55: true}, [[21, 0.0]]], [{0: true, 30: true, 60: true}, [[21, 0.0], [81, 0.0]]], [{0: false, 10: true}, [[21, 0.0]]], [{0: false, 30: true}, [[21, -5.0], [51, 0.0]]], [{0: true, 30: false}, [[21, 0.0]]]]:
		await wait(90)
		forget()
		var began: int = main.ticks
		while main.ticks < began + 200:
			if main.ticks - began in plan[0]:
				sounds.stage.knocked_out(plan[0][main.ticks - began])
			await physics_frame
		var when := stage("crowd").map(func(h: Dictionary) -> Array: return [h.tick - began, h.db])
		check("knockouts at %s (true: yours): cheers at %s" % [plan[0], when], when == plan[1])


## A 5v5 for the ring, in which somebody goes down all the time.
func _a_crowded_match() -> void:
	main._go_to("foundry")
	seed(7)
	main.start_fight(5, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]), "zone")
	forget()
	seen.clear()
	await _watch(2700, _hunt)
	_cheers_fit("5v5 in the Foundry")
	check("among them some of others and some of yours", knockouts.any(func(k: Dictionary) -> bool: return k.mine) and knockouts.any(func(k: Dictionary) -> bool: return not k.mine))
	main._go_to("orbit")


## A new start: no horn that was still to come, no cheer, and they may cheer again at once.
func _nothing_stays_of_it() -> void:
	for what: String in ["F3", "bots", "match"]:
		await practice(["striker", "vex"])
		for sound: String in ["horn_over", "crowd_orbit", "core_goes"]:
			desk.play(sound, me().position, &"Stage", Desk.Rank.MINE)
		sounds.stage._horn_at = sounds.stage._tick + 10
		sounds.stage._cheer_at = sounds.stage._tick + 10
		sounds.stage._cheered = sounds.stage._tick
		var was: int = desk.busy()
		match what:
			"F3": await tap(KEY_F3)
			"bots": main.set_bot_count(3)
			"match": main.start_fight(1, PackedStringArray(["striker", "vex"]))
		forget()
		var left: int = desk.busy()
		await wait(20)
		var later := tell(staged)
		sounds.stage.knocked_out(true)
		await wait(25)
		check("%s: %d sounds before, %d right after, no horn and no cheer later %s, and the next knockout has its cheer (%s)" % [what, was, left, later, tell(staged)],
			was >= 3 and left == 0 and later.is_empty() and staged.size() == 1 and staged[0].sound == "crowd_orbit")
	main.set_bot_count(1)


## The menu: a click for what you press, another one for going back, a heavy one for a fight. Going from one to the next is silent.
func _buttons() -> void:
	var menu: Control = main._menu
	var click: AudioStreamPlayer = menu._click
	var press := func(text: String) -> String:
		for b: Button in menu.find_children("*", "Button", true, false):
			if b.text.begins_with(text):
				click.stream = null
				b.pressed.emit()
				return click.stream.resource_path.get_file().get_slice(".", 0) if click.stream else "nothing"
		return "no button"
	menu.open()
	click.stop()
	for b: Button in menu.find_children("*", "Button", true, false):
		b.mouse_entered.emit()
		b.grab_focus()
	check("going over the buttons is silent", not click.playing and click.bus == &"Menu")
	var said := {}
	for text: String in ["2v2", "Mode", "Stage", "You", "Sound", "Voice", "Back", "Fight"]:
		said[text] = press.call(text)
	var clicks: Array = ["2v2", "Mode", "Stage", "You", "Sound", "Voice"].map(func(t: String) -> String: return said[t])
	check("every button clicks, back and the start of a fight have their own (%s)" % [said], clicks.all(func(c: String) -> bool: return c == "menu_press_1") and said.Back == "menu_back_1" and said.Fight == "menu_fight_1")
	click.stop()
	menu._sound("fight")
	check("it can be heard although the menu is closed", not menu.visible and click.playing and click.can_process())
	menu.open()
	click.stop()
	check("practice starts like a fight", press.call("Practice") == "menu_fight_1")
