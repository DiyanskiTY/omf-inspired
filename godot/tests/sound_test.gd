extends SceneTree
## Checks what a blow sounds like, in the real 3D game: that the right sound starts on the tick on which the rules say
## somebody is hit, that it starts once, and that nothing is left of it in the next match (docs/SOUND.md).
## It can't hear: whether anything sounds good, only a player can say. Voices, steps and the like: body_sound_test.gd. Stages, horn and crowd: stage_sound_test.gd.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/sound_test.gd

const Desk := preload("res://scripts/sound_desk.gd")
const Loudness := preload("res://scripts/loudness.gd")
const LMB := 1 << 0
const RMB := 1 << 1
const JUMP := 1 << 2
const DODGE := 1 << 3
const GUARD := 1 << 4
const Q := 1 << 5
const E := 1 << 6
const R := 1 << 7
const F := 1 << 8
const SIZES := ["light", "medium", "heavy", "crushing"]
## Moves that strike more than once, and how many swings you hear of them (Blade Storm is too fast for one each).
const SWINGS := {"rising_spin": 3, "razor_spin": 4, "razor_spin_air": 3, "blade_storm": 4, "v_inner": 2, "v_cross": 2, "v_jam": 2, "v_phase": 0}
## What a skill sounds like by itself: as it starts, as it lets go, and on top of its last blow.
const SKILLS := {
	"rising_blade": ["skill_rise", "", ""], "rising_spin": ["skill_rise", "", ""], "razor_spin": ["skill_whirl", "", ""], "razor_spin_air": ["skill_whirl", "", ""],
	"sonic_blade": ["", "skill_wave_small", ""], "sonic_blade_air": ["", "skill_wave_small", ""], "sonic_blade_charged": ["", "skill_wave_big", ""],
	"blade_storm": ["skill_storm", "", ""],
	"v_phase": ["skill_slip", "", ""], "v_stab": ["skill_slide", "", ""], "v_palm": ["", "skill_pulse", ""], "v_inner": ["", "skill_pulse", "hit_inside"],
	"v_blade": ["skill_slide", "", ""], "v_blade_air": ["skill_slide", "", ""], "v_cross": ["skill_slide", "", "hit_joint"],
	"v_overdrive": ["skill_overdrive", "skill_pulse", ""], "v_jam": ["skill_overdrive", "skill_pulse", "hit_joint"], "v_od_finisher": ["skill_slip", "skill_pulse", ""],
}
const NOTES := {"Perfect dodge": "perfect_dodge", "Break out": "break_out", "Tech": "tech", "Wall bounce": "wall_bounce"}
const BLADES := ["v_stab", "v_blade", "v_cross", "v_blade_air"] ## what Vex does not strike with fist or foot

var main: Node
var sounds: Node3D
var desk: Node3D
var want := [Vector2.ZERO, 0.0, 0]
var heard: Array[Dictionary] = [] ## every sound that started: its name, when and how
var bodily: Array[Dictionary] = [] ## the same for what is no blow: cries, steps, dashes, what is broken or lit (body_sound_test.gd)
var staged: Array[Dictionary] = [] ## and for the floor, horn, ring and crowd (stage_sound_test.gd)
var knockouts: Array[Dictionary] = [] ## every knockout: on which tick, and whether in your own fight
var shocks: Array[Dictionary] = [] ## every shock and burn the rules reported, on which tick
var blows: Array[Dictionary] = [] ## every hit the rules reported, on which tick
var notes: Array[Dictionary] = [] ## every note of the rules
var heads: Array[float] = [] ## how loud the blows are as a whole, tick by tick
var moves: Array[Dictionary] = [] ## every move you made: when it began, and the tick on which it could hit first
var states := {}
var downs := 0 ## how often somebody hit the floor
var starts := {} ## every sound Godot was told to play: whether it ran by the end of that tick
var failures := 0


## Stands between the game and its sounds and writes down what the rules report, then passes it on.
class Ear:
	extends "res://scripts/fight_sounds.gd"
	var test: SceneTree
	var armor := {} ## what each had left

	func add_note(event: Dictionary, fighters: Array) -> void:
		var all := event.duplicate()
		all.merge({"tick": test.main.ticks, "mine": event.slot == watched or fighters[watched].combo_target == event.slot})
		test.notes.append(all)
		super.add_note(event, fighters)

	func add_hit(event: Dictionary, blunt: bool, from: Dictionary, to: Dictionary) -> void:
		var all := event.duplicate()
		all.merge({"tick": test.main.ticks, "blunt": blunt, "left": to.armor, "robot": to.robot, "by": from.robot,
			"into": from.frame - from.startup - 1, "active": from.active, "had": armor.get(event.defender, to.armor), "count": to.combo_hits})
		if not event.blocked and not event.knocked_out:
			armor[event.defender] = to.armor
		test.blows.append(all)
		super.add_hit(event, blunt, from, to)

	func add_shock(event: Dictionary, fighters: Array) -> void:
		var all := event.duplicate()
		all.merge({"tick": test.main.ticks, "mine": event.slot == watched or fighters[watched].combo_target == event.slot})
		test.shocks.append(all)
		super.add_shock(event, fighters)

	func _knock_out(who: Dictionary, at: Vector3, mine: bool) -> void:
		test.knockouts.append({"tick": test.main.ticks, "mine": mine})
		super._knock_out(who, at, mine)

	func on_tick(fighters: Array, is_blunt: Callable, clip_of: Callable, blades: Array) -> void:
		var me: Dictionary = fighters[0]
		if me.state == "attack":
			if test.moves.is_empty() or test.moves[-1].move != me.move or test.moves[-1].frame > me.frame or test.moves[-1].tick < test.main.ticks - 1:
				test.moves.append({"move": me.move, "from": me.frame, "began": test.main.ticks, "startup": me.startup, "hits": 0})
			test.moves[-1].frame = me.frame
			test.moves[-1].tick = test.main.ticks
			if me.frame == me.startup + 1 and test.moves[-1].hits == 0:
				test.moves[-1].hits = test.main.ticks
		for f: Dictionary in fighters:
			if f.state == "knockdown" and test.states.get(f.slot, "") != "knockdown":
				test.downs += 1
			test.states[f.slot] = f.state
			armor[f.slot] = f.armor
		super.on_tick(fighters, is_blunt, clip_of, blades)
		test.heads.append(test.loud_bus(&"Blows"))


func _initialize() -> void:
	Loudness.file = "" # as loud as it gets, whatever is set on this PC
	main = load("res://main_3d.tscn").instantiate()
	main.scripted_input = func(_tick: int) -> Array: return want
	main.robots = PackedStringArray(["striker", "vex"])
	main.bot_mode = "Stand"
	sounds = main.get_node("Sounds")
	sounds.set_script(Ear)
	sounds.test = self
	root.add_child(main)
	_run.call_deferred()


func me() -> Dictionary: return main.fighters[0]
func foe() -> Dictionary: return main.fighters[1]
func swings() -> Array: return heard.filter(func(h: Dictionary) -> bool: return h.sound.begins_with("swing"))
## Everything that is an answer to what the rules report: not what a move sounds like by itself, nor the tick of the rhythm.
func but_swings() -> Array: return heard.filter(func(h: Dictionary) -> bool: return h.sound.get_slice("_", 0) not in ["swing", "skill"] and h.sound != "perfect_cancel")
func names() -> Array: return but_swings().map(func(h: Dictionary) -> String: return h.sound)
func only(start: String) -> Array: return heard.filter(func(h: Dictionary) -> bool: return h.sound.begins_with(start))
func at_tick(tick: int) -> Array: return but_swings().filter(func(h: Dictionary) -> bool: return h.tick == tick).map(func(h: Dictionary) -> String: return h.sound)
func body_of(robot: String) -> String: return "steel" if robot == "striker" else "shell"
func loud_bus(bus: StringName) -> float: return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus))


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func wait(count: int) -> void:
	for i in count:
		await physics_frame


func until(done: Callable, ticks := 900) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return false


func tap(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
	await wait(3)


## After each tick: has every sound that was started on it really begun? If some begin a tick late, a blow comes apart.
func _look_who_runs() -> void:
	for v: RefCounted in desk._voices:
		if v.player.has_stream_playback():
			var playback: AudioStreamPlayback = v.player.get_stream_playback()
			if playback not in starts:
				# a short one can be over by now: then it is not at its beginning any more
				starts[playback] = playback.is_playing() or playback.get_playback_position() > 0.0


func forget() -> void:
	heard.clear()
	bodily.clear()
	staged.clear()
	shocks.clear()
	knockouts.clear()
	blows.clear()
	notes.clear()
	moves.clear()
	downs = 0


## A new practice, you right in front of the enemy and looking at them.
func practice(robots: Array, mode := "Stand", near := 1.5) -> void:
	main.robots = PackedStringArray(robots)
	main.set_bot_mode(mode)
	if main.bot_mode != mode:
		check("there is a mode " + mode, false)
	main.start_match()
	want = [Vector2.ZERO, 0.0, 0]
	await wait(2)
	await until(func() -> bool:
		var way: Vector3 = (foe().position - me().position) * Vector3(1, 0, 1)
		want[1] = atan2(way.x, way.z)
		want[0] = Vector2(way.x, way.z).normalized() if way.length() > near else Vector2.ZERO
		return way.length() <= near)
	await wait(20)
	forget()


## Presses buttons one after the other (negative: wait that long) and goes on until everybody stands again.
func play(presses: Array) -> void:
	for p: Variant in presses:
		var buttons: int = p[0] if p is Array else p
		if buttons < 0:
			await wait(-buttons)
			continue
		want[2] = buttons
		await wait(p[1] if p is Array else 2)
		want[2] = 0
		await wait(10)
	await until(func() -> bool: return me().state == "free" and foe().state in ["free", "guard"] and me().grounded, 300)
	await wait(5)


func _begin() -> void:
	seed(7)
	desk = sounds.get_node("Desk")
	desk.started.connect(func(sound: String, rank: int, decibels: float, bus: StringName) -> void:
		var all := {"sound": sound, "rank": rank, "db": decibels, "bus": bus, "tick": main.ticks}
		(bodily if bus == &"Bodies" else staged if bus in [&"Stage", &"Crowd"] else heard).append(all))
	process_frame.connect(_look_who_runs)


func _run() -> void:
	_begin()
	_everything_has_a_sound()
	_the_tables()
	await _a_light_blow()
	await _every_move()
	await _swings()
	await _blocked()
	await _guard_breaks()
	await _armor_goes()
	await _knocked_out()
	await _what_others_do()
	await _thrown_and_shocked()
	_who_goes_first()
	await _room_for_yours()
	await _where_you_hear_from()
	await _skills_cut_short()
	await _moments()
	await _a_whole_fight()
	_sliders()
	await _nothing_stays()
	await _the_floor()
	await _five_against_five()
	print("%d failures" % failures)
	quit(1 if failures else 0)


## Whatever the game can ask for is there, for every fighter in the roster and every stage.
func _everything_has_a_sound() -> void:
	var missing := []
	var needed := ["guard_broken", "hit_counter", "hit_armored", "perfect_cancel"] + NOTES.values()
	needed.append_array(["limp", "fizzle", "works_again", "overdrive_beats", "power_ends", "glow_ends", "blade_flies"])
	needed.append_array(["shock", "wire", "burn", "menu_press", "menu_back", "menu_fight", "horn_fight", "horn_over", "ring_ours", "ring_theirs", "ring_moves"])
	for what: String in ["panel", "core", "fire"]:
		needed.append_array([what + "_warns", what + "_goes"])
	for robot: String in main.ROSTER:
		var about: Dictionary = sounds._file(robot)
		if not FileAccess.file_exists("res://sounds/fighters/%s.json" % robot):
			missing.append(robot + ".json")
		for skin: String in ["plates", "bare"]:
			needed.append_array(["body_%s_%s_small" % [about.body, skin], "body_%s_%s_big" % [about.body, skin]])
		needed.append_array(["armor_gone_" + about.body, "knockout_" + about.body])
		needed.append_array(["dash_" + about.body, "jump_" + about.body])
		for way: String in Loudness.VOICES:
			needed.append_array(["%s_%s_pain" % [way, about.voice], "%s_%s_agony" % [way, about.voice]])
		for floor_is: String in ["stone", "steel"]:
			needed.append_array(["step_%s_%s" % [floor_is, about.body], "stomp_%s_%s" % [floor_is, about.body]])
		var moves := []
		for move: Dictionary in main._host.move_list(robot).moves:
			moves.append(move.id)
		for move: String in about.skills:
			for when: String in about.skills[move]:
				needed.append(about.skills[move][when][0])
				if when not in ["starts", "lets_go", "last"] or when == "last" and about.get("blows", {}).get(move, 1) < 2:
					missing.append("%s: %s has no %s" % [robot, move, when])
		for move: String in about.skills.keys() + about.sizes.keys() + about.get("blows", {}).keys() + about.get("last", {}).keys():
			if move not in moves:
				missing.append("%s has no move %s" % [robot, move])
	for weapon: String in ["blade", "blunt"]:
		needed.append_array(["strike_%s_small" % weapon, "strike_%s_big" % weapon, "block_" + weapon])
		needed.append_array(["swing_%s_small" % weapon, "swing_%s_big" % weapon])
	for size: String in SIZES:
		needed.append("punch_" + size)
	for stage: Dictionary in main._host.arenas(main._assets()):
		sounds.enter(stage.id)
		needed.append_array(["fall_%s_hard" % sounds.floor_of, "fall_%s_soft" % sounds.floor_of, "roll_" + sounds.floor_of])
		if main.LOOKS.get(stage.id, null): # a stage that is painted has somebody who watches
			needed.append(sounds.stage.crowd)
	sounds.enter(main.arena)
	for sound: String in needed:
		if not desk.has(sound):
			missing.append(sound)
		elif sound.get_slice("_", 0) not in ["punch", "horn", "ring", "menu"] and desk._takes[sound].size() < 3:
			missing.append("%s has fewer than 3 takes" % sound)
	check("everything the game can ask for has a sound %s" % [missing], missing.is_empty())
	var idle: Array = desk._takes.keys().filter(func(sound: String) -> bool: return sound not in needed)
	check("and there is no sound that nobody asks for %s" % [idle], idle.is_empty())


## What the files in sounds/fighters say about the moves is what the rules say: each one has a size, and how often it strikes.
func _the_tables() -> void:
	var wrong := []
	var several := 0
	for robot: String in main.ROSTER:
		var about: Dictionary = sounds._file(robot)
		for part: String in FileAccess.get_file_as_string("res://../assets/robots/%s.ron" % robot).split("            id: \"").slice(1):
			var move := part.get_slice("\"", 0)
			var times := 1
			for line in part.split("\n"):
				if line.strip_edges().begins_with("hits: "):
					times = int(line.strip_edges().trim_prefix("hits: ").get_slice(",", 0))
			if "no_hit: true" in part:
				times = 0
			several += int(times != 1)
			if move not in about.sizes or about.get("blows", {}).get(move, 1) != times or (times > 1) != (move in about.get("last", {})):
				wrong.append([move, times])
	check("every move has a size and as many swings as the rules let it hit (%d with more than one or none) %s" % [several, wrong], wrong.is_empty() and several == SWINGS.size())


## Striker's L on Vex: blade, white shell with its armor on, a light punch. All on the tick of the hit, each once.
func _a_light_blow() -> void:
	await practice(["striker", "vex"])
	await play([LMB])
	check("L hits once", blows.size() == 1 and not blows[0].blocked)
	check("and is three sounds on that tick and nothing else: blade, body, weight (%s)" % [names()],
		names() == ["strike_blade_small", "punch_light", "body_shell_plates_small"] and but_swings().all(func(h: Dictionary) -> bool: return h.tick == blows[0].tick))
	check("after one swing that began 6 ticks before (%s)" % [swings()], swings().size() == 1 and swings()[0].sound == "swing_blade_small" and swings()[0].tick == blows[0].tick - 6)
	check("at full loudness, as your own blow", heard.all(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.MINE and h.bus == &"Blows"))
	await practice(["vex", "striker"])
	await play([LMB])
	check("Vex's L is a fist on steel (%s)" % [names()], names() == ["strike_blunt_small", "punch_light", "body_steel_plates_small"])
	await practice(["vex", "striker"])
	await play([R])
	check("and her R a blade, and heavy (%s)" % [names()], names().slice(0, 3) == ["strike_blade_big", "punch_heavy", "body_steel_plates_big"])
	for robot: String in ["striker", "vex"]:
		await practice([robot, "striker"])
		await play([[RMB, 40]])
		check("%s's held heavy is as heavy as it gets (%s)" % [robot, only("punch")], only("punch").size() == 1 and only("punch")[0].sound == "punch_crushing")


## All strikes and skills of both on somebody who stands there. Every hit has to sound like its move, not more, not less.
## And every move has its swings, loudest on the tick before the rules can hit, whether it hits or not.
func _every_move() -> void:
	main.my_health_locked = true
	main.bot_health_locked = true
	var strings := {
		"striker": [[LMB, LMB, LMB, LMB], [RMB], [LMB, RMB], [LMB, LMB, RMB], [[RMB, 30]], [Q], [[Q, 20]], [E], [R], [[R, 20]], [F], [JUMP, E], [JUMP, R]],
		"vex": [[LMB, LMB, LMB, RMB], [RMB, RMB], [LMB, RMB], [LMB, LMB, RMB], [[RMB, 40]], [LMB, RMB, Q, Q], [E], [LMB, R], [R, E], [E, -20, R], [Q, F], [F, -60, F], [JUMP, R]],
	}
	for robot: String in strings:
		var wrong := []
		var swung_wrong := []
		var skills_wrong := []
		var skilled := {}
		var did := {}
		var heaviest := {}
		var falls_wrong := []
		var all_downs := 0
		for presses: Array in strings[robot]:
			await practice([robot, "vex" if robot == "striker" else "striker"])
			await play(presses)
			var about: Dictionary = sounds._file(robot)
			var hit_ticks := {}
			for b in blows:
				hit_ticks[b.tick] = true
				heaviest[b.move] = maxi(heaviest.get(b.move, 0), _size_of(b))
				var does := at_tick(b.tick).filter(func(s: String) -> bool: return not s.begins_with("fall"))
				if does != _due(b):
					wrong.append([b.move, does, _due(b)])
			for m in moves:
				did[m.move] = true
				if not _swings_fit(m, about):
					swung_wrong.append([m, swings()])
				if not _skill_fits(m):
					skills_wrong.append([m, only("skill")])
				skilled[m.move] = m.move in SKILLS
			for h in swings():
				if not moves.any(func(m: Dictionary) -> bool: return h.tick >= m.began and h.tick <= m.tick):
					swung_wrong.append(["a swing out of nothing", h])
			for h in but_swings():
				if h.tick not in hit_ticks and not h.sound.begins_with("fall") and h.sound not in NOTES.values():
					wrong.append(["out of nothing", h.sound])
			if only("fall").size() != downs:
				falls_wrong.append([presses, only("fall").size(), downs])
			all_downs += downs
		check("%s: every hit of %d moves has its three sounds, and nothing sounds without a hit %s" % [robot, heaviest.size(), wrong.slice(0, 4)],
			wrong.is_empty() and heaviest.size() >= 11)
		check("%s: %d moves, each swings in time for its blows, a fist as a fist and a blade as a blade %s" % [robot, did.size(), swung_wrong.slice(0, 2)],
			swung_wrong.is_empty() and did.size() >= 11)
		var all: Array = SKILLS.keys().filter(func(move: String) -> bool: return move.begins_with("v_") == (robot == "vex"))
		check("%s: each of %d skills has its own sound, as it starts or as it lets go, and no strike has one %s" % [robot, skilled.values().count(true), skills_wrong.slice(0, 2)],
			skills_wrong.is_empty() and skilled.values().count(true) == all.size())
		var end := "blade_storm" if robot == "striker" else "v_jam"
		check("%s: the last blow of the ultimate is as heavy as it gets (%s)" % [robot, end], heaviest.get(end, 0) == 3)
		check("%s: whoever goes down is heard once as they land (%d times) %s" % [robot, all_downs, falls_wrong], falls_wrong.is_empty() and all_downs >= 3)
	main.my_health_locked = false
	main.bot_health_locked = false


## What a hit in your own fight has to sound like, worked out from what the rules said.
func _due(b: Dictionary) -> Array:
	var weapon := "blunt" if b.blunt else "blade"
	if b.blocked:
		return ["block_" + weapon]
	if b.knocked_out:
		return ["knockout_" + body_of(b.robot)]
	var size := _size_of(b)
	var layers := "big" if size >= 2 else "small"
	var due := ["strike_%s_%s" % [weapon, layers]]
	if b.armored:
		due.append("hit_armored")
	else:
		due.append_array(["punch_" + SIZES[size], "body_%s_%s_%s" % [body_of(b.robot), "plates" if b.had > 0.0 else "bare", layers]])
	if b.guard_broken:
		due.append("guard_broken")
	if b.counter:
		due.append("hit_counter")
	if _was_last(b) and SKILLS[b.move][2] and not b.armored:
		due.append(SKILLS[b.move][2])
	return due


func _was_last(b: Dictionary) -> bool:
	var times: int = SWINGS.get(b.move, 1) if b.move != "blade_storm" else 8
	return times > 1 and b.body < 0 and b.into >= ceili((times - 1) * b.active / float(times))


func _size_of(b: Dictionary) -> int:
	if b.guard_broken or b.body >= 0:
		return 3
	var about: Dictionary = sounds._file(b.by)
	return about.last[b.move] if _was_last(b) else about.sizes[b.move]


## The sound of a skill itself, on its tick, once; nothing for a strike.
func _skill_fits(m: Dictionary) -> bool:
	var due := []
	if m.move in SKILLS:
		if SKILLS[m.move][0]:
			due.append([SKILLS[m.move][0], m.began])
		if SKILLS[m.move][1] and m.hits:
			due.append([SKILLS[m.move][1], m.hits])
	return only("skill").filter(func(h: Dictionary) -> bool: return h.tick >= m.began and h.tick <= m.tick).map(func(h: Dictionary) -> Array: return [h.sound, h.tick]) == due


## The swings of one move of yours: how many, which, and when. A move that was cut short may have fewer.
func _swings_fit(m: Dictionary, about: Dictionary) -> bool:
	var mine := swings().filter(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.MINE and h.tick >= m.began and h.tick <= m.tick)
	var times: int = SWINGS.get(m.move, 1)
	if times == 0 or m.hits == 0:
		return mine.size() <= times
	var layers := "big" if about.sizes[m.move] >= 2 else "small"
	var wanted: int = maxi(m.hits - (9 if layers == "big" else 6), m.began)
	if mine.is_empty() or mine[0].tick != wanted or mine[0].sound != "swing_%s_%s" % ["blunt" if m.move.begins_with("v_") and m.move not in BLADES else "blade", layers]:
		return false
	return mine.size() == times or m.frame < m.startup + 20 and mine.size() < times


## Missed, hit before you strike, and what the others swing.
func _swings() -> void:
	await practice(["striker", "vex"], "Stand", 99.0)
	await play([[RMB, 2]])
	check("a miss: the swing and nothing else (%s, %s)" % [swings().map(func(h: Dictionary) -> String: return h.sound), names()],
		blows.is_empty() and heard.size() == 1 and heard[0].sound == "swing_blade_big" and heard[0].tick == moves[0].began + 15 - 9 - moves[0].from)
	# Q is out after 5 ticks, a big swing wants 9 before the blow: then it starts inside the file.
	forget()
	want[2] = Q
	await wait(2)
	want[2] = 0
	await until(func() -> bool: return swings().size() > 0, 60)
	var voice: RefCounted = desk._voices.filter(func(v: RefCounted) -> bool: return v.until > desk._tick and v.sound.begins_with("swing"))[0]
	await physics_frame
	var into: float = voice.player.get_playback_position()
	check("a strike that is out sooner than its swing takes: it starts %.3f s into it" % into, into >= 4.0 / 60.0 - 0.001 and into < 4.0 / 60.0 + 0.1)
	await play([])
	# You start R, and are hit out of it.
	for how: String in ["hit", "free", "missed"]:
		await practice(["striker", "vex"], "Stand", 99.0)
		var f: Dictionary = main.fighters[0].duplicate()
		f.merge({"state": "attack", "move": "heavy_slash", "startup": 14, "active": 4}, true)
		var blunt := func(_f: Dictionary) -> bool: return false
		sounds._acts.clear()
		for frame in range(1, 12 if how != "missed" else 20):
			f.frame = frame
			sounds._act(f, main.fighters, blunt)
		var before: int = desk.busy()
		f.state = "hit_stun" if how != "free" else "free"
		sounds._act(f, main.fighters, blunt)
		var still: int = desk.busy()
		for i in 6:
			desk.on_tick()
		check("%s: %d swing, %d right after, so nothing is cut off, %d a tenth of a second later" % [{"hit": "hit before you strike", "free": "broken off", "missed": "hit after it is out"}[how], before, still, desk.busy()],
			before == 1 and still == 1 and desk.busy() == (1 if how == "missed" else 0))
		sounds.clear()
	# Two others, close and far, at you and away from you.
	var loud := {}
	for how: String in ["at you", "away", "far", "friend"]:
		await practice(["striker", "vex"], "Stand", 99.0)
		var f: Dictionary = main.fighters[1].duplicate()
		f.merge({"state": "attack", "move": "v_kick", "startup": 9, "active": 4, "frame": 4, "facing": 0.0 if how != "away" else PI}, true)
		f.position = me().position - Vector3(0, 0, 2.0 if how != "far" else 8.0)
		f.team = me().team if how == "friend" else foe().team
		forget()
		sounds._act(f, main.fighters, func(_f: Dictionary) -> bool: return true)
		loud[how] = heard[0].db if heard.size() == 1 and heard[0].rank == Desk.Rank.OTHERS and heard[0].sound == "swing_blunt_small" else INF
	check("what swings at you is louder than what doesn't (%s)" % [loud], loud == {"at you": -3.0, "away": -12.0, "far": -12.0, "friend": -12.0})
	sounds.clear()


## A block is one short clack, and never anything of a hit.
func _blocked() -> void:
	for robot: String in ["striker", "vex"]:
		await practice([robot, "striker"], "Guard")
		await play([LMB, LMB, LMB])
		var clack := "block_blade" if robot == "striker" else "block_blunt"
		check("%s into a guard: %d blows, each one %s and nothing else (%s)" % [robot, blows.size(), clack, names()],
			blows.size() >= 2 and blows.all(func(b: Dictionary) -> bool: return b.blocked and at_tick(b.tick) == [clack]) and but_swings().size() == blows.size())


func _guard_breaks() -> void:
	for robot: String in ["striker", "vex"]:
		await practice([robot, "vex"], "Guard")
		await play([[RMB, 40]])
		check("%s breaks a guard: the heaviest blow, and the tone that says strike now (%s)" % [robot, names()],
			blows.size() == 1 and blows[0].guard_broken and at_tick(blows[0].tick).has("guard_broken") and at_tick(blows[0].tick).has("punch_crushing")
			and only("guard_broken").size() == 1 and only("block").is_empty())
	var event := blows[0].duplicate()
	event.move = "v_jab"
	forget()
	sounds.add_hit(event, true, main.fighters[0], main.fighters[1])
	check("whatever breaks it, also a light strike (%s)" % [names()], names().has("punch_crushing"))


## Plates as long as there is armor, the blow that takes the last of it breaks them, and then the body itself.
func _armor_goes() -> void:
	await practice(["vex", "striker"])
	for i in 12:
		if foe().armor <= 0.0 and only("body_steel_bare").size() > 1:
			break
		await play([LMB, LMB, LMB])
		await close_in()
	var had := 1.0
	var wrong := []
	var gone := 0
	for b in blows:
		var does := at_tick(b.tick)
		var skin := "plates" if had > 0.0 else "bare"
		if not does.any(func(s: String) -> bool: return s.begins_with("body_steel_" + skin)):
			wrong.append([had, does])
		var breaks: bool = had > 0.0 and b.left <= 0.0
		if only("armor_gone_steel").any(func(h: Dictionary) -> bool: return h.tick == b.tick + 4) != breaks or does.has("armor_gone_steel"):
			wrong.append([had, b.left, does])
		gone += int(breaks)
		had = b.left
	check("armor: plates, then they break once, 4 ticks after the blow that took the last of it, then the body without them %s" % [wrong], wrong.is_empty() and gone == 1 and only("armor_gone").size() == 1)
	var event := blows[0].duplicate()
	for what: String in ["tick", "blunt", "left", "robot", "by", "into", "active"]:
		event.erase(what)
	var last_of_it := func(attacker: int, defender: int, more := {}) -> void:
		forget()
		var e := event.duplicate()
		e.merge({"attacker": attacker, "defender": defender}, true)
		e.merge(more, true)
		sounds._armor[defender] = 50.0
		var to: Dictionary = main.fighters[defender].duplicate()
		to.armor = 0.0
		sounds.add_hit(e, true, main.fighters[attacker], to)
	await practice(["vex", "striker", "striker", "striker"])
	last_of_it.call(2, 1)
	await wait(8)
	var others := only("armor_gone").size()
	last_of_it.call(0, 1, {"guard_broken": true})
	await wait(8)
	check("that of others is not heard, and a broken guard has its own sound", others == 0 and only("armor_gone").is_empty() and only("guard_broken").size() == 1)
	last_of_it.call(0, 1)
	sounds.clear()
	await wait(8)
	var later := only("armor_gone").size()
	last_of_it.call(0, 1)
	await wait(2)
	var out: Array = main.fighters.duplicate()
	out[1] = out[1].duplicate()
	out[1].state = "knocked_out"
	sounds._break_armor(out)
	await wait(8)
	check("nor after a new start, nor if they are knocked out meanwhile", later == 0 and only("armor_gone").is_empty())


func close_in() -> void:
	await until(func() -> bool:
		var way: Vector3 = (foe().position - me().position) * Vector3(1, 0, 1)
		want[1] = atan2(way.x, way.z)
		want[0] = Vector2(way.x, way.z).normalized() if way.length() > 1.5 else Vector2.ZERO
		return way.length() <= 1.5)
	await wait(10)


## A knockout is one blow in one piece. Everything else steps back for it, but is not cut off.
func _knocked_out() -> void:
	await practice(["striker", "vex"])
	heads.clear()
	for i in 30:
		if only("knockout").size():
			break
		for p in [LMB, LMB]:
			want[2] = p
			await wait(2)
			want[2] = 0
			await until(func() -> bool: return only("knockout").size() > 0, 10)
		if only("knockout").is_empty():
			await play([])
			await close_in()
	var last: Dictionary = blows[-1]
	check("the last blow knocks them out: one sound of its own on that tick, past all the others (%s)" % [at_tick(last.tick)],
		last.knocked_out and at_tick(last.tick) == ["knockout_shell"] and only("knockout")[0].bus == &"Knockout" and only("knockout")[0].rank == Desk.Rank.MINE)
	check("the swing that led to it is still there", swings().size() > 0 and desk._voices.any(func(v: RefCounted) -> bool: return v.until > desk._tick and v.sound.begins_with("swing")))
	await wait(Desk.GOES + Desk.STAYS + Desk.RETURNS + 4)
	var step := 0.0
	for i in heads.size() - 1:
		step = maxf(step, absf(heads[i + 1] - heads[i]))
	check("every other blow steps back to a third, a little each tick, and comes back (%.2f, at most %.2f a tick, %.2f)" % [heads.min(), step, heads[-1]],
		is_equal_approx(heads.min(), Desk.STEPS_BACK) and step < 0.2 and is_equal_approx(heads[-1], 1.0) and is_equal_approx(loud_bus(&"Knockout"), 1.0))


## One swing that hits three is one blow, and what two others do to each other is quieter and has no deep punch.
func _what_others_do() -> void:
	await practice(["striker", "vex", "striker", "vex"])
	await play([LMB])
	var event := blows[0].duplicate()
	for what: String in ["tick", "blunt", "left", "robot", "by", "into", "active"]:
		event.erase(what)
	forget()
	for slot in [1, 2, 3]:
		event.defender = slot
		sounds.add_hit(event, false, main.fighters[0], main.fighters[slot])
	check("one swing that hits three: one blade, one punch, three bodies (%s)" % [names()], only("strike").size() == 1 and only("punch").size() == 1 and only("body").size() == 3)
	check("the second and third body a little quieter", only("body")[0].db > only("body")[1].db and is_equal_approx(only("body")[1].db, only("body")[2].db))
	await wait(2)
	forget()
	event.attacker = 2
	event.defender = 1
	sounds.add_hit(event, false, main.fighters[2], main.fighters[1])
	check("what two others do to each other: blade and body, no punch, quieter (%s)" % [names()],
		names() == ["strike_blade_small", "body_shell_plates_small"] and heard.all(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.OTHERS and h.db <= -9.0))
	await wait(2)
	forget()
	for way: Array in [[0, 1], [2, 0]]: # you hit somebody and are hit by another one
		event.attacker = way[0]
		event.defender = way[1]
		sounds.add_hit(event, false, main.fighters[way[0]], main.fighters[way[1]])
	var punches: Array = desk._voices.filter(func(v: RefCounted) -> bool: return v.until > desk._tick and v.sound.begins_with("punch") and v.fades_from > desk._tick)
	check("only one deep punch at a time (%d of %d)" % [punches.size(), only("punch").size()], punches.size() == 1 and only("punch").size() == 2)
	event.attacker = 2
	event.defender = 1
	event.knocked_out = true
	await wait(2)
	forget()
	sounds.add_hit(event, false, main.fighters[2], main.fighters[1])
	var theirs := names()
	await wait(4)
	check("and for their knockout your fight does not step back", theirs == ["knockout_shell"] and heard[0].db <= -9.0 and is_equal_approx(loud_bus(&"Blows"), 1.0))


## Vex throws somebody into the one behind them: that is a blow of its own, as heavy as it gets. And whoever the arena
## knocks out sounds like anybody else who is knocked out.
func _thrown_and_shocked() -> void:
	await practice(["vex", "striker", "striker", "striker", "striker"], "Stand", 99.0)
	await play([F, -60]) # far from anybody, only for the Overdrive
	var line: Vector3 = (main.fighters[1].position - main.fighters[4].position).normalized()
	await until(func() -> bool:
		var way: Vector3 = main.fighters[1].position + line * 1.5 - me().position
		want[0] = Vector2(way.x, way.z).normalized() if way.length() > 0.15 else Vector2.ZERO
		want[1] = atan2(-line.x, -line.z)
		return way.length() <= 0.15)
	await wait(10)
	forget()
	await play([F, -60])
	var thrown := blows.filter(func(b: Dictionary) -> bool: return b.get("body", -1) >= 0)
	check("a thrown body strikes as heavily as it gets, and blunt (%d, %s)" % [thrown.size(), names()],
		thrown.size() >= 1 and at_tick(thrown[0].tick).slice(0, 2) == ["strike_blunt_big", "punch_crushing"])
	await practice(["striker", "vex"])
	main._show_shock({"slot": 1, "position": foe().position, "wall": -1, "holds": 0, "burns": false, "damage": 90.0, "knocked_out": true})
	var said := names()
	await wait(4)
	check("knocked out by the arena: the same sound, but nothing steps back, because it was not your fight (%s)" % [said],
		said == ["knockout_shell"] and heard[0].rank == Desk.Rank.OTHERS and is_equal_approx(loud_bus(&"Blows"), 1.0))
	forget()
	main._show_shock({"slot": 0, "position": me().position, "wall": -1, "holds": 0, "burns": false, "damage": 90.0, "knocked_out": true})
	said = names()
	await wait(Desk.GOES + 2)
	check("yourself: as loud as it gets", said == ["knockout_steel"] and heard[0].rank == Desk.Rank.MINE and is_equal_approx(loud_bus(&"Blows"), Desk.STEPS_BACK))


## All voices busy: yours take one from the others, never the other way round.
func _who_goes_first() -> void:
	sounds.clear()
	forget()
	for i in 40:
		desk.play("knockout_steel", Vector3.ZERO, &"Blows", Desk.Rank.OTHERS)
	check("never more than %d at once (%d)" % [Desk.MOST, desk.busy()], desk.busy() == Desk.MOST)
	forget()
	for i in Desk.MOST:
		desk.play("knockout_shell", Vector3.ZERO, &"Blows", Desk.Rank.MINE)
	check("yours always get a voice", heard.size() == Desk.MOST and desk.busy() == Desk.MOST)
	forget()
	desk.play("knockout_steel", Vector3.ZERO, &"Blows", Desk.Rank.OTHERS)
	check("and the others don't take one of yours", heard.is_empty())
	sounds.clear()
	var voice: RefCounted = desk._voices[0]
	desk.play("block_blade", Vector3.ZERO, &"Blows", Desk.Rank.OTHERS, -9.0)
	var others := [voice.player.volume_db, voice.player.max_db, voice.player.attenuation_filter_cutoff_hz]
	sounds.clear()
	desk.play("block_blade", Vector3.ZERO, &"Blows", Desk.Rank.MINE, 4.0)
	check("others stay quieter right beside you too, and duller; yours stay sharp (%s)" % [others],
		others[0] == -9.0 and others[1] == -9.0 and others[2] < 10000.0 and voice.player.max_db == 4.0 and voice.player.attenuation_filter_cutoff_hz > 20000.0)
	sounds.clear()
	var twice := 0
	var last: AudioStream = null
	for i in 40:
		sounds.clear()
		desk.play("block_blade", Vector3.ZERO, &"Blows", Desk.Rank.MINE)
		twice += int(voice.player.stream == last)
		last = voice.player.stream
	check("the same take never twice in a row (%d of 40)" % twice, twice == 0)
	sounds.clear()


## Ten fighters must not turn to mud: what others do has no long tail, and older blows make room for a new one of yours.
func _room_for_yours() -> void:
	sounds.clear()
	var at: Vector3 = me().position
	var loud := func(name: String) -> float:
		for v: RefCounted in desk._voices:
			if v.sound == name and v.until > desk._tick:
				return v.player.volume_db
		return -INF
	desk.play("body_steel_plates_big", at, &"Blows", Desk.Rank.MINE)
	desk.play("body_shell_plates_big", at, &"Blows", Desk.Rank.OTHERS, -12.0)
	desk.play("knockout_shell", at, &"Knockout", Desk.Rank.OTHERS, -12.0)
	var heads := []
	for i in 32:
		if i in [9, 14, 24, 31]:
			heads.append([loud.call("body_steel_plates_big"), loud.call("body_shell_plates_big"), loud.call("knockout_shell")])
		desk.on_tick()
	check("what others do fades after 9 ticks and is gone soon, yours and a knockout stay (%s)" % [heads],
		heads == [[0.0, -12.0, -12.0], [0.0, -22.0, -12.0], [0.0, -42.0, -12.0], [-INF, -INF, -12.0]])
	sounds.clear()
	await practice(["striker", "vex"])
	desk.play("body_steel_plates_big", at, &"Blows", Desk.Rank.MINE)
	desk.play("swing_blunt_big", at, &"Blows", Desk.Rank.OTHERS, -3.0)
	desk.on_tick()
	var event := {"attacker": 0, "defender": 1, "position": at, "blocked": false, "knocked_out": false, "guard_broken": false, "armored": false, "counter": false, "move": "slash1", "heavy": false}
	sounds.add_hit(event, false, main.fighters[0], main.fighters[1])
	event.merge({"attacker": 1, "defender": 0, "move": "v_jab"}, true) # and you are hit on the same tick
	sounds.add_hit(event, true, main.fighters[1], main.fighters[0])
	for i in 5:
		desk.on_tick()
	check("your next blow: the tail of the last one sinks, the new one and a swing at you don't (%.0f, %.1f, %.0f dB)" % [loud.call("body_steel_plates_big"), loud.call("body_shell_plates_small"), loud.call("swing_blunt_big")],
		loud.call("body_steel_plates_big") == -10.0 and is_equal_approx(loud.call("body_shell_plates_small"), -1.8) and loud.call("swing_blunt_big") == -3.0)
	sounds.clear()
	await practice(["striker", "vex", "striker"])
	desk.play("body_steel_plates_big", at, &"Blows", Desk.Rank.MINE)
	desk.on_tick()
	event.merge({"attacker": 2, "defender": 1, "move": "slash1"}, true)
	sounds.add_hit(event, false, main.fighters[2], main.fighters[1])
	for i in 5:
		desk.on_tick()
	check("but yours does not sink for a blow of others", loud.call("body_steel_plates_big") == 0.0)
	sounds.clear()


## You hear from where your fighter stands, and what is left on the screen is left in the ear.
func _where_you_hear_from() -> void:
	await practice(["striker", "vex"])
	var right := true
	for turn in 8:
		main.camera.yaw = turn * TAU / 8.0
		await process_frame
		await process_frame
		var ears: AudioListener3D = sounds._ears
		var away: Vector3 = ears.global_position - me().position
		right = right and ears.is_current() and Vector2(away.x, away.z).length() < 0.3 and away.y > 1.0 and away.y < 2.0
		right = right and ears.global_basis.x.dot((main.camera.global_basis.x * Vector3(1, 0, 1)).normalized()) > 0.999
		right = right and ears.global_basis.y.dot(Vector3.UP) > 0.999
	check("you hear from your fighter, turned the way the camera looks", right)


## The blade that goes round in E stops with the move, but not as if cut off.
func _skills_cut_short() -> void:
	await practice(["striker", "vex"], "Stand", 99.0)
	var f: Dictionary = main.fighters[0].duplicate()
	f.merge({"state": "attack", "move": "razor_spin", "startup": 5, "active": 20}, true)
	var blunt := func(_f: Dictionary) -> bool: return false
	for how: String in ["hit", "goes on into Q"]:
		sounds.clear()
		f.merge({"state": "attack", "move": "razor_spin", "startup": 5}, true)
		for frame in range(1, 10):
			f.frame = frame
			sounds._act(f, main.fighters, blunt)
			desk.on_tick()
		var whirl: RefCounted = desk._voices.filter(func(v: RefCounted) -> bool: return v.sound == "skill_whirl" and v.until > desk._tick)[0]
		f.merge({"state": "hit_stun"} if how == "hit" else {"move": "rising_blade", "frame": 1}, true)
		sounds._act(f, main.fighters, blunt)
		var loud := []
		for i in 6:
			loud.append(whirl.player.volume_db if whirl.until > desk._tick else -INF)
			desk.on_tick()
		check("E, then %s: the whirl sinks within a tenth of a second (%s)" % [how, loud], loud == [0.0, -8.0, -16.0, -24.0, -32.0, -40.0] and whirl.until <= desk._tick)
	sounds.clear()


## What is no blow, each once as the rules report it.
func _moments() -> void:
	await practice(["striker", "vex"])
	var event := {"kind": "note", "slot": 1, "position": foe().position, "reach": 3.0}
	var wrong := []
	for note: String in NOTES.keys() + ["Floor bounce", "Perfect cancel"]:
		event.note = note
		for slot in [0, 1]:
			event.slot = slot
			forget()
			sounds.add_note(event, main.fighters)
			var due: String = "fall_stone_hard" if note == "Floor bounce" else NOTES.get(note, "perfect_cancel")
			var mine: bool = slot == 0 or note == "Break out" # it throws you off
			if note == "Perfect cancel" and slot == 1:
				if not heard.is_empty():
					wrong.append([note, heard])
			elif heard.size() != 1 or heard[0].sound != due or heard[0].rank != (Desk.Rank.MINE if mine else Desk.Rank.OTHERS) or heard[0].db != (0.0 if mine else -12.0):
				wrong.append([note, slot, heard])
	# What lies on top of a blow: only in your own fight, and nothing snaps in somebody who takes it and goes on.
	var hit := {"attacker": 1, "defender": 0, "position": me().position, "blocked": false, "knocked_out": false, "guard_broken": false, "armored": false, "counter": true, "move": "v_cross", "heavy": true}
	var cuts: Dictionary = foe().duplicate()
	cuts.merge({"move": "v_cross", "startup": 8, "active": 16, "frame": 17}, true)
	for how: Array in [[false, 0, ["hit_counter", "hit_joint"]], [true, 0, ["hit_armored", "hit_counter"]], [false, 2, []], [true, 2, ["hit_armored"]]]:
		hit.armored = how[0]
		hit.defender = how[1]
		forget()
		sounds.add_hit(hit, false, cuts, me())
		if only("hit").map(func(h: Dictionary) -> String: return h.sound) != how[2]:
			wrong.append([how, only("hit")])
	event.note = "Break out"
	event.position = me().position + Vector3(9, 0, 0)
	forget()
	sounds.add_note(event, main.fighters)
	if heard[0].rank != Desk.Rank.OTHERS:
		wrong.append(["far away", heard])
	check("every note has its sound, yours loud, others quieter, your own rhythm only for you; a counter and a joint only in your own fight %s" % [wrong], wrong.is_empty())
	sounds.clear()
	# The real ones, as far as they can be played: E, then L as soon as it lands, is a perfect cancel; a heavy from the air a floor bounce.
	await practice(["striker", "vex"])
	want[2] = LMB
	await until(func() -> bool: return blows.size() > 0, 60)
	want[2] = 0
	await wait(1)
	want[2] = LMB
	await wait(2)
	want[2] = 0
	await play([])
	check("L, and L again right as it lands: the edge ticks (%s)" % [only("perfect").size()],
		notes.filter(func(n: Dictionary) -> bool: return n.note == "Perfect cancel").size() == 1 and only("perfect_cancel").size() == 1)
	check("and no word says so", not main.get_node("Hud/Panel")._notes.any(func(n: Dictionary) -> bool: return "erfect" in n.text))
	await practice(["striker", "vex"])
	await play([Q, JUMP, RMB])
	var bounces := notes.filter(func(n: Dictionary) -> bool: return n.note == "Floor bounce")
	check("Q, jump, R: they bounce off the floor, and you hear it on that tick (%d)" % bounces.size(), bounces.size() == 1 and at_tick(bounces[0].tick).has("fall_stone_hard"))
	# Held heavy again and again drives them along until there is a wall behind them.
	await practice(["striker", "vex"])
	var wall := func() -> Array: return notes.filter(func(n: Dictionary) -> bool: return n.note == "Wall bounce")
	for i in 9:
		if wall.call().is_empty():
			await close_in()
			await play([[RMB, 30]])
	check("thrown into a wall: one slam, on the tick on which they come off it (%s)" % [wall.call().map(func(n: Dictionary) -> Array: return at_tick(n.tick))],
		wall.call().size() == 1 and at_tick(wall.call()[0].tick).count("wall_bounce") == 1 and only("wall_bounce").size() == 1)


## Real fights, one against one, in which you strike, wait, dodge late and take hits: whatever the rules report sounds as it
## should, all of it and nothing else.
func _a_whole_fight() -> void:
	var seen := {"armored": 0, "counter": 0, "blocked": 0, "armor": 0}
	var wrong := []
	var hits := 0
	for robots: Array in [["striker", "vex"], ["vex", "striker"]]:
		for mode: String in ["Fight back", "Escape (burst / tech)"]:
			await practice(robots, mode)
			main.my_health_locked = false
			var breaks := [] # [on which tick, whose armor]
			for i in 1500:
				var way: Vector3 = (foe().position - me().position) * Vector3(1, 0, 1)
				want[1] = atan2(way.x, way.z)
				want[0] = Vector2(way.x, way.z).normalized() if way.length() > 1.4 else Vector2.ZERO
				want[2] = LMB if i % 18 < 2 else 0
				if i % 500 > 200: # now you wait for them to strike, and go through it with her armoured R or dodge at the last moment
					want[2] = 0
					var comes: int = foe().startup - foe().frame if foe().state == "attack" and way.length() < 2.8 else -1
					if robots[0] == "vex" and i % 500 < 350 and comes >= 3:
						want[2] = RMB
					elif comes == 1:
						want[0] = Vector2(way.z, -way.x).normalized()
						want[2] = DODGE
				forget()
				await physics_frame
				var due := []
				for b in blows:
					hits += 1
					for what: String in ["armored", "counter", "blocked"]:
						seen[what] += int(b[what])
					due.append_array(_due(b))
					if b.had > 0.0 and b.left <= 0.0 and not b.blocked and not b.knocked_out and not b.guard_broken:
						breaks.append([main.ticks + 4, b.defender])
						seen.armor += 1
				for soon: Array in breaks:
					if soon[0] == main.ticks and main.fighters[soon[1]].state != "knocked_out":
						due.append("armor_gone_" + body_of(main.fighters[soon[1]].robot))
				for n in notes:
					seen[n.note] = seen.get(n.note, 0) + 1
					if n.note in NOTES:
						due.append(NOTES[n.note])
				var does := names().filter(func(s: String) -> bool: return not s.begins_with("fall"))
				due.sort()
				does.sort()
				if due != does:
					wrong.append([robots[0], mode, due, does])
	check("a hundred seconds of fights: %d hits and every moment between them sound as they should %s" % [hits, wrong.slice(0, 3)], wrong.is_empty() and hits > 60)
	check("among them %s" % [seen], ["armored", "counter", "blocked", "armor", "Perfect dodge", "Break out", "Tech"].all(func(what: String) -> bool: return seen.get(what, 0) > 0))


## Each slider has its own bus. What steps back for a knockout is another one, so what was set stays.
func _sliders() -> void:
	sounds.clear()
	check("all as loud as it gets at first", is_equal_approx(loud_bus(&"Master"), 1.0) and is_equal_approx(loud_bus(&"Fight"), 1.0))
	Loudness.choose("fight", 0.5)
	desk.step_back()
	for i in 60:
		desk.on_tick()
	check("half the way is a quarter of the power, also after a knockout (%.2f)" % loud_bus(&"Fight"), is_equal_approx(loud_bus(&"Fight"), 0.25) and is_equal_approx(loud_bus(&"Blows"), 1.0) and is_equal_approx(loud_bus(&"Bodies"), 1.0))
	check("every blow goes through it, every step and every warning", [&"Blows", &"Knockout", &"Bodies", &"Stage"].all(func(bus: StringName) -> bool: return AudioServer.get_bus_send(AudioServer.get_bus_index(bus)) == &"Fight"))
	Loudness.choose("fight", 0.0)
	check("crowd and menu don't", [&"Crowd", &"Menu"].all(func(bus: StringName) -> bool: return AudioServer.get_bus_send(AudioServer.get_bus_index(bus)) == &"Master"))
	check("nothing is silence", AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Fight")))
	Loudness.choose("fight", 1.0)
	check("and back", not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Fight")) and is_equal_approx(loud_bus(&"Fight"), 1.0))


## F3, another number of bots, a match: silence, also in the middle of a knockout.
func _nothing_stays() -> void:
	for what: String in ["F3", "bots", "match"]:
		await practice(["striker", "vex"])
		want[2] = LMB
		await until(func() -> bool: return blows.size() > 0)
		want[2] = 0
		desk.play("knockout_shell", Vector3.ZERO, &"Knockout", Desk.Rank.MINE)
		desk.step_back()
		desk.on_tick()
		desk.on_tick()
		var was: int = desk.busy()
		match what:
			"F3": await tap(KEY_F3)
			"bots": main.set_bot_count(3)
			"match": main.start_fight(1, PackedStringArray(["striker", "vex"]))
		check("%s: %d sounds before, nothing afterwards" % [what, was],
			was >= 4 and desk.busy() == 0 and sounds._acts.is_empty() and is_equal_approx(loud_bus(&"Blows"), 1.0) and desk._voices.all(func(v: RefCounted) -> bool: return not v.player.playing))
	main.set_bot_count(1)


## The Foundry is of steel, all the others of stone.
func _the_floor() -> void:
	for stage: String in ["foundry", "orbit"]:
		main._start_practice("striker", stage)
		await practice(["striker", "vex"])
		await play([LMB, LMB, RMB])
		await close_in()
		await play([[RMB, 30]])
		var floor_is := "steel" if stage == "foundry" else "stone"
		var falls := only("fall").map(func(h: Dictionary) -> String: return h.sound)
		check("%s: they come down on %s, softly when tripped and hard after a power attack (%s)" % [stage, floor_is, falls],
			falls == ["fall_%s_soft" % floor_is, "fall_%s_hard" % floor_is])


## A real 5v5 between bots: what you do and what is done to you is always there, and it never gets too much.
func _five_against_five() -> void:
	main.start_fight(5, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]))
	main._host.set_dummy_mode("Fight back")
	forget()
	starts.clear()
	var most := 0
	var wrong := []
	var mine := 0
	var theirs := 0 # blows after you are out, by or on whom you watch
	for i in 7200:
		want[1] = me().facing
		want[2] = LMB if i % 20 < 2 else 0
		if i > 1200: # from now on you don't defend yourself, until you are out and watch somebody else
			want[2] = 0
			if theirs >= 10:
				break
		if foe().state != "knocked_out" and main.watched == 0:
			var near := foe()
			for f: Dictionary in main.fighters:
				if f.team != me().team and f.state != "knocked_out" and f.position.distance_to(me().position) < near.position.distance_to(me().position):
					near = f
			var way: Vector3 = near.position - me().position
			want[1] = atan2(way.x, way.z)
			want[0] = Vector2(way.x, way.z).normalized() if way.length() > 1.4 else Vector2.ZERO
		blows.clear()
		heard.clear()
		var watched: int = main.watched
		await physics_frame
		most = maxi(most, desk.busy())
		var swings := {}
		for b in blows:
			if watched in [b.attacker, b.defender]:
				mine += 1
				theirs += int(watched != 0)
				swings[b.attacker] = true
				var kind := "block" if b.blocked else "knockout" if b.knocked_out else "body"
				if heard.filter(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.MINE and h.sound.begins_with(kind)).is_empty():
					wrong.append([kind, names()])
		if only("punch").size() > swings.size():
			wrong.append(["punch", names()])
		for h in heard:
			if h.rank == Desk.Rank.OTHERS and h.sound.begins_with("punch"):
				wrong.append(["others punch", names()])
	check("5v5: all %d blows by you or on you are heard, and once you are out the %d of whom you watch, no deep punch of others %s" % [mine, theirs, wrong.slice(0, 3)],
		wrong.is_empty() and mine >= 25 and theirs >= 10)
	check("each of the %d sounds began on its own tick, so no blow comes apart (%d late)" % [starts.size(), starts.values().count(false)],
		starts.size() > 100 and not starts.values().has(false))
	check("and never more than %d sounds at once (%d)" % [Desk.MOST, most], most <= Desk.MOST and most > 5)
