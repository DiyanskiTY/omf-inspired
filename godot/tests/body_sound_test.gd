extends "res://tests/sound_test.gd"
## Checks what a body sounds like that is not being struck, in the real 3D game: cries, steps, dashes, jumps, what is
## broken or lit, and the flying blade (docs/SOUND.md). Blows: sound_test.gd, whose tools it uses.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/body_sound_test.gd

const Bodies := preload("res://scripts/body_sounds.gd")
const UP := 0.02 ## a foot that was up this far has to be heard when it comes down, metres
const FREE := ["free", "guard"]
## All a body can be heard doing. Anything else would be a voice nobody asked for (#118).
const KNOWN := ["step", "stomp", "roll", "jump", "dash", "limp", "fizzle", "works", "overdrive", "power", "glow", "blade"]


func cries() -> Array: return bodily.filter(func(h: Dictionary) -> bool: return h.sound.get_slice("_", 0) not in KNOWN)
func body(start: String) -> Array: return bodily.filter(func(h: Dictionary) -> bool: return h.sound.begins_with(start))
func tell(list: Array) -> Array: return list.map(func(h: Dictionary) -> String: return "%d %s %.0f" % [h.tick, h.sound, h.db])
func all_clips(robot: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://figures/%s.json" % robot)).clips


func _run() -> void:
	_begin()
	_the_files()
	await _running()
	await _standing()
	await _jumping()
	await _dashing()
	await _lying_and_up()
	await _holding_is_silent()
	await _who_is_hit()
	await _tenth_hit()
	await _not_often()
	await _no_cry()
	await _either_voice()
	await _all_step_back()
	await _broken()
	await _lit()
	await _flying()
	await _who_is_near()
	await _steps_give_way()
	await _nothing_stays_of_it()
	await _ten_of_them()
	sounds.clear()
	await wait(3)
	OS.delay_msec(200) # the last sounds let go of their files by the clock, not by the ticks
	await wait(3)
	print("%d failures" % failures)
	quit(1 if failures else 0)


## One voice that sounds now, or null.
func voice(start: String) -> RefCounted:
	for v: RefCounted in desk._voices:
		if v.until > desk._tick and v.sound.begins_with(start):
			return v
	return null


func _the_files() -> void:
	var wrong := []
	for robot: String in main.ROSTER:
		var about: Dictionary = sounds.about(robot)
		for clip: String in about.touches:
			var last := 0
			for touch: Array in about.touches[clip]:
				if touch[1] not in ["step", "stomp", "roll"] or touch[0] < last + (4 if last else 1) or touch[0] > all_clips(robot)[clip].ticks:
					wrong.append([robot, clip, touch])
				last = touch[0]
	for floor_is: String in ["stone", "steel"]:
		for of: String in ["steel", "shell"]:
			if desk._takes["step_%s_%s" % [floor_is, of]].size() < 5:
				wrong.append("steps on " + floor_is)
	check("steps have at least 5 takes, and what touches the floor does so within its movement %s" % [wrong], wrong.is_empty())


## How far the feet of a fighter are above the floor as they are drawn: the lower one of toe and heel, for both.
func _feet_up(slot: int) -> Array:
	var skeleton: Skeleton3D = main._views[slot]._skeleton
	return ["R", "L"].map(func(side: String) -> float:
		var foot := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("foot." + side))
		var ends := [foot * Vector3(0, 0.16, -0.092), foot * Vector3(0, -0.09, -0.092)]
		return ends.map(func(p: Vector3) -> float: return p.y - (main._arena.floor_at(p) if main._arena.has_levels() else 0.0)).min())


## Goes this way for some ticks. Gives back the ticks on which a foot can be seen to come down, and for how many ticks they
## had been walking by then.
func _seen(way: Vector2, ticks: int) -> Array:
	var down := []
	var was := [0.0, 0.0]
	var walked := 0
	want[0] = way
	for i in ticks:
		await physics_frame
		await process_frame
		walked = walked + 1 if me().state == "free" and Vector2(me().velocity.x, me().velocity.z).length() > 2.0 else 0
		var up := _feet_up(0)
		for side in 2:
			if up[side] > UP:
				was[side] = maxf(was[side], up[side])
			elif up[side] < 0.012 and was[side] > 0.0:
				down.append([main.ticks, walked])
				was[side] = 0.0
	want[0] = Vector2.ZERO
	return down


## Every foot that comes down while you really walk is heard as it does, whichever way you go, very faintly. Nothing else is.
func _running() -> void:
	for robot: String in ["striker", "vex"]:
		var wrong := []
		var heard_steps := 0
		for turn in 8:
			await practice([robot, "striker"], "Stand", 99.0)
			want[1] = 0.0
			await wait(20)
			forget()
			var down := await _seen(Vector2(0, 1).rotated(turn * TAU / 8.0), 90)
			var steps := body("step").filter(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.LEAST and h.db == -12.0)
			heard_steps += steps.size()
			for d: Array in down:
				if d[1] > 16 and not steps.any(func(h: Dictionary) -> bool: return absi(h.tick - d[0]) <= 1):
					wrong.append(["not heard", turn, d])
			for h: Dictionary in steps:
				if h.tick <= down[-1][0] and not down.any(func(d: Array) -> bool: return absi(h.tick - d[0]) <= 1 and d[1] >= 14):
					wrong.append(["nobody walked", turn, h.tick])
			if steps.size() < 3 or steps.size() > 8 or steps.size() != bodily.size():
				wrong.append([turn, tell(bodily)])
		check("%s walks in eight directions: %d footfalls, each as the foot comes down, 12 dB fainter than they are made, and nothing else %s" % [robot, heard_steps, wrong.slice(0, 3)], wrong.is_empty())
	# As fast as he runs: one every 16 ticks.
	await practice(["striker", "vex"], "Stand", 99.0)
	await _seen(Vector2(sin(want[1]), cos(want[1])), 100)
	var full := body("step").filter(func(h: Dictionary) -> bool: return h.db == -12.0).map(func(h: Dictionary) -> int: return h.tick)
	var apart := range(2, 5).map(func(i: int) -> int: return full[i] - full[i - 1])
	check("at full speed one step every 16 ticks (%s)" % [apart], apart.all(func(a: int) -> bool: return absi(a - 16) <= 1))
	for stage: String in ["foundry", "step_yard", "orbit"]:
		main._start_practice("striker", stage)
		await practice(["striker", "vex"], "Stand", 99.0)
		await _seen(Vector2(0, 1), 90)
		var on := "steel" if stage == "foundry" else "stone"
		check("%s: steps on %s (%s)" % [stage, on, body("step").size()], body("step").size() >= 3 and body("step").all(func(h: Dictionary) -> bool: return h.sound == "step_%s_steel" % on))


## Standing, guarding, looking round and a small step aside: nothing. That is what the owner called crazy (#117).
func _standing() -> void:
	for robot: String in ["striker", "vex"]:
		await practice([robot, "striker"])
		await wait(30)
		forget()
		await wait(120)
		var still := tell(bodily)
		want[2] = GUARD
		await wait(60)
		want[2] = 0
		await wait(30)
		check("%s stands and guards without a sound (%s, %s)" % [robot, still, tell(bodily)], bodily.is_empty())
		var turned := []
		for how: float in [0.15, 0.8, -3.0, 12.0]: # radians a second, for a second
			for i in 60:
				want[1] += how / 60.0
				await physics_frame
			await wait(20)
			turned.append(bodily.size())
		for i in 90: # a mouse that never rests
			want[1] += 0.12 * sin(i * 0.7)
			await physics_frame
		check("turns with the mouse, slowly, fast and to and fro, without a step (%s, %s)" % [turned, tell(bodily)], bodily.is_empty())
		for way: Vector2 in [Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1)]:
			want[0] = way
			await wait(10)
			want[0] = Vector2.ZERO
			await wait(30)
		check("and steps a little aside without one (%s)" % [tell(bodily)], bodily.is_empty())


func _jumping() -> void:
	for robot: String in ["striker", "vex"]:
		await practice([robot, "striker"], "Stand", 99.0)
		await wait(30)
		forget()
		want[2] = JUMP
		await until(func() -> bool: return not me().grounded, 20)
		var off: int = main.ticks
		want[2] = 0
		await until(func() -> bool: return me().grounded, 120)
		var on: int = main.ticks
		await wait(30)
		var of := body_of(robot)
		var does := bodily.filter(func(h: Dictionary) -> bool: return h.tick < on + 8).map(func(h: Dictionary) -> Array: return [h.sound, h.tick])
		check("%s jumps and lands, each heard once on its tick, and no foot on top of it (%s)" % [robot, does], does == [["jump_" + of, off], ["stomp_stone_" + of, on]])
		check("the landing at full loudness (%.1f dB)" % body("stomp")[0].db, body("stomp")[0].db > -0.5)
	# Thrown to the floor is a fall and no landing on your feet.
	await practice(["striker", "vex"])
	want[2] = LMB
	await wait(2)
	want[2] = 0
	await wait(10)
	want[2] = RMB
	await until(func() -> bool: return foe().state == "launched", 60)
	want[2] = 0
	await until(func() -> bool: return foe().state == "knockdown", 120)
	await wait(5)
	var fell: bool = foe().state == "knockdown"
	check("whoever is thrown to the floor does not land on their feet (%s)" % [tell(body("stomp"))], fell and not body("stomp").any(func(h: Dictionary) -> bool: return h.sound.ends_with("shell")))
	# A small hop is a small landing.
	var f: Dictionary = me().duplicate()
	var was := f.duplicate()
	was.merge({"grounded": false, "velocity": Vector3(0, -4, 0)}, true)
	forget()
	sounds.bodies._now = [f]
	sounds.bodies._move(f, was, func(_f: Dictionary) -> String: return "")
	check("from half as high only half as loud (%s)" % [tell(bodily)], bodily.size() == 1 and absf(bodily[0].db + 6.0) < 0.1)
	sounds.clear()


## Shift: one rush of air on its tick, then whatever of them touches the floor, but no feet.
func _dashing() -> void:
	# What touches it after how many ticks: Vex's hands and back, as drawn.
	var rolls := {"striker": {"ahead": [], "back": []}, "vex": {"ahead": [[4, "step"], [8, "roll"]], "back": [[5, "stomp"]]}}
	for robot: String in rolls:
		for way: String in rolls[robot]:
			await practice([robot, "striker"], "Stand", 99.0)
			await wait(30)
			forget()
			want[0] = Vector2(sin(want[1]), cos(want[1])) * (1.0 if way == "ahead" else -1.0)
			want[2] = DODGE
			await until(func() -> bool: return me().state == "dodge", 10)
			var began: int = main.ticks
			want[2] = 0
			want[0] = Vector2.ZERO
			await until(func() -> bool: return me().state != "dodge", 60)
			await wait(20)
			var dashes := body("dash")
			var right: bool = dashes.size() == 1 and dashes[0].tick == began and dashes[0].sound == "dash_" + body_of(robot) and dashes[0].db == 0.0
			var due: Array = rolls[robot][way].map(func(t: Array) -> Array: return [t[1], began + t[0] - 1])
			var touched := bodily.slice(1).map(func(h: Dictionary) -> Array: return [h.sound.get_slice("_", 0), h.tick])
			check("%s dashes %s: air, %s, and no feet (%s)" % [robot, way, due, tell(bodily)], right and touched == due)
	await practice(["striker", "vex"])
	for p in [LMB, LMB, Q]:
		want[2] = p
		await wait(2)
		want[2] = 0
		await wait(10)
	await until(func() -> bool: return foe().state == "launched", 60)
	forget()
	want[2] = DODGE
	await until(func() -> bool: return me().state == "pursuit", 45)
	var leaps: bool = me().state == "pursuit"
	await play([])
	check("the leap after a launch is a dash too (%s)" % [tell(body("dash"))], leaps and body("dash").size() == 1 and body("dash")[0].db == 1.0)


## Down on the floor: rolling away, and getting up.
func _lying_and_up() -> void:
	for robot: String in ["striker", "vex"]:
		for way: String in ["up", "back", "ahead"]:
			await practice([robot, "striker"])
			main._host.set_dummy_mode("Stand")
			# Knocked down by the other one, who is made to hold heavy.
			await _knock_me_down()
			var lay: int = main.ticks
			forget()
			if way != "up":
				var feet: float = me().facing
				want[0] = Vector2(sin(feet), cos(feet)) * (1.0 if way == "ahead" else -1.0)
				await wait(14)
				want[2] = DODGE
			await until(func() -> bool: return me().state in (["get_up"] if way == "up" else ["floor_roll"]), 120)
			want = [Vector2.ZERO, want[1], 0]
			await until(func() -> bool: return me().state in FREE, 120)
			var mine := bodily.filter(func(h: Dictionary) -> bool: return h.db > -6.0 and h.tick > lay)
			var kinds := mine.map(func(h: Dictionary) -> String: return h.sound.get_slice("_", 0))
			if way == "up":
				check("%s gets up without a sound (%s)" % [robot, tell(mine)], mine.is_empty())
			else:
				check("%s rolls %s on the floor: off and over the back, and no feet (%s)" % [robot, way, tell(mine)], kinds.count("dash") == 1 and kinds.count("roll") == 1 and not kinds.has("stomp") and kinds.count("step") == int(robot == "vex"))


## You are knocked down by a real bot.
func _knock_me_down() -> void:
	main._host.set_dummy_mode("Fight back")
	await until(func() -> bool: return me().state == "knockdown", 3600)
	main._host.set_dummy_mode("Stand")


## Holding a blow back has no sound at all, whoever does it ("its too much", the owner, #117).
func _holding_is_silent() -> void:
	check("there is no sound for it any more", desk._takes.keys().filter(func(n: String) -> bool: return n.begins_with("charge")).is_empty())
	for robot: String in ["striker", "vex"]:
		for what: Array in [[RMB, "charging", "heavy"]] + ([[R, "skill_charging", "R"], [Q, "skill_charging", "Q"]] if robot == "striker" else []):
			await practice([robot, "striker"], "Stand", 99.0)
			await wait(10)
			forget()
			want[2] = what[0]
			await until(func() -> bool: return me().state == what[1], 20)
			var held := 0
			while me().state == what[1] and held < 60:
				held += 1
				await physics_frame
			want[2] = 0
			var before := heard.filter(func(h: Dictionary) -> bool: return h.tick < main.ticks)
			check("%s holds %s for %d ticks: nothing (%s, %s)" % [robot, what[2], held, tell(bodily), tell(before)], held >= 8 and bodily.is_empty() and before.is_empty())
			await play([])


## What is wrong with the cries so far: each needs its blow, the first or a tenth of a combo, on the right tick, and as loud as
## it should be.
func _wrong_cries() -> Array:
	var wrong := []
	for h in cries():
		var size: String = h.sound.get_slice("_", 2)
		var why := blows.filter(func(b: Dictionary) -> bool: return not b.blocked and not b.armored and not b.knocked_out and h.sound.begins_with("%s_%s_" % [Loudness.voice, b.robot]) \
			and (size == "pain" and b.count == 1 and h.tick == b.tick + 3 or size == "agony" and b.count % 10 == 0 and h.tick == b.tick + 4))
		if why.is_empty() or h.db != -4.0 or h.rank != Desk.Rank.MINE or h.bus != &"Bodies":
			wrong.append(tell([h]))
	return wrong


## "only when getting hit, not on skills or anything else" (the owner, #119): one cry at the first hit, whatever strikes, and
## none of whoever strikes.
func _who_is_hit() -> void:
	var files := []
	for file in DirAccess.get_files_at("res://sounds/fight"):
		if file.contains("effort") or file.contains("death"):
			files.append(file)
	check("there is no file for any other voice %s" % [files], files.is_empty())
	check("and the help names no key for it", not main.get_node("Hud/Panel").help.to_lower().contains("voice"))
	var strings := {
		"striker": [[LMB, LMB, LMB, LMB], [RMB], [LMB, LMB, RMB], [[RMB, 30]], [Q], [[Q, 20]], [E], [F]],
		"vex": [[LMB, LMB, LMB, RMB], [RMB, RMB], [LMB, LMB, RMB], [[RMB, 40]], [LMB, RMB, Q, Q], [R, E], [F, -60, F]],
	}
	main.bot_health_locked = true
	for robot: String in strings:
		var other := "vex" if robot == "striker" else "striker"
		var wrong := []
		var hits := 0
		for presses: Array in strings[robot]:
			await practice([robot, other])
			await play(presses)
			await wait(8)
			hits += blows.size()
			if cries().size() != 1 or cries()[0].sound != "machine_%s_pain" % other or cries()[0].tick != blows[0].tick + 3 or _wrong_cries().size():
				wrong.append([presses, tell(cries())])
		check("%s strikes %d times in %d strings: %s cries out once in each, at the first hit %s" % [robot, hits, strings[robot].size(), other, wrong], wrong.is_empty() and hits >= 15)
		var misses := []
		for presses: Array in strings[robot]:
			await practice([robot, other], "Stand", 99.0)
			want[1] += PI
			await play(presses)
			await wait(8)
			misses.append_array(tell(cries()))
			misses.append_array(blows)
		check("and with the same strings into the air nobody does %s" % [misses], misses.is_empty())
	# You are the one who is hit, and break out of it.
	await practice(["vex", "striker"], "Fight back")
	sounds.clear()
	main.my_health_locked = true
	main._lock_health()
	var burst := false
	for i in 40:
		if burst:
			break
		await until(func() -> bool: return me().state in ["hit_stun", "launched"] and me().combo_hits >= 3, 900)
		want[2] = GUARD
		await wait(3)
		want[2] = 0
		burst = me().state == "burst"
	await wait(400)
	var mine := cries().filter(func(h: Dictionary) -> bool: return h.sound.begins_with("machine_vex"))
	check("you cry out too when they hit you, but not as you break out (%s) %s" % [tell(cries()), _wrong_cries()], burst and mine.size() >= 1 and _wrong_cries().is_empty() and only("break_out").size() >= 1)
	main.my_health_locked = false
	main._lock_health()


## The tenth hit of a combo is a worse one, for both of them, and it does not wait for the pause to be over.
func _tenth_hit() -> void:
	main.bot_health_locked = true
	for how: Array in [["vex", "striker", [LMB, LMB, E, LMB, LMB, RMB, R, LMB, LMB, LMB, RMB]], ["striker", "vex", [LMB, LMB, F, LMB, LMB]]]:
		await practice([how[0], how[1]])
		await play(how[2])
		await wait(8)
		var counts := blows.map(func(b: Dictionary) -> int: return b.count)
		var said := cries().map(func(h: Dictionary) -> String: return h.sound.get_slice("_", 2))
		check("%s in a combo of %d: at the first hit, and worse at the tenth (%s) %s" % [how[1], counts.max(), tell(cries()), _wrong_cries()], counts.has(10) and said == ["pain", "agony"] and _wrong_cries().is_empty())
	main.bot_health_locked = false
	# And each tenth after that, also if two hits come at once.
	var said := {}
	for from: int in range(0, 32):
		for more: int in [1, 2]:
			var who: Dictionary = foe().duplicate()
			who.combo_hits = from + more
			sounds.bodies._soon.clear()
			sounds.bodies._cried.clear()
			sounds.bodies.hurt(who, from)
			if sounds.bodies._soon.size():
				said[[from, more]] = sounds.bodies._soon[1][1]
	check("then at every tenth (%s)" % [said], said == {[0, 1]: "pain", [0, 2]: "pain", [8, 2]: "agony", [9, 1]: "agony", [9, 2]: "agony", [18, 2]: "agony", [19, 1]: "agony", [19, 2]: "agony", [28, 2]: "agony", [29, 1]: "agony", [29, 2]: "agony"})
	sounds.clear()


## "dont play them often": after a cry the same fighter is silent at first hits for five seconds.
func _not_often() -> void:
	await practice(["striker", "vex"])
	main.bot_health_locked = true
	var told := []
	for i in 3:
		if i == 2:
			await until(func() -> bool: return main.ticks >= cries()[0].tick + 300, 400)
		await play([LMB])
		await close_in()
		await wait(8)
		told.append(cries().size())
	var opened := blows.filter(func(b: Dictionary) -> bool: return b.count == 1).size()
	check("three times a new combo, the second one too soon after the first (%s, %s)" % [told, tell(cries())], opened == 3 and told == [1, 1, 2] and _wrong_cries().is_empty())
	var who: Dictionary = me().duplicate()
	who.combo_hits = 1
	sounds.bodies.hurt(who, 0)
	check("each has a pause of their own", sounds.bodies._soon.has(0))
	main.bot_health_locked = false
	# How often that is in a real fight of 30 seconds.
	await practice(["striker", "vex"], "Fight back")
	sounds.clear()
	main.my_health_locked = true
	main.bot_health_locked = true
	main._lock_health()
	for i in 90:
		await play([LMB, LMB, RMB] if i % 2 else [LMB, LMB, LMB])
		await close_in()
		if main.ticks > 0 and blows.size() and main.ticks - blows[0].tick > 1800:
			break
	var long: float = (main.ticks - blows[0].tick) / 60.0
	check("in %.0f seconds and %d blows %d cries %s" % [long, blows.size(), cries().size(), _wrong_cries()], blows.size() > 30 and cries().size() >= 3 and cries().size() <= long / 2.5 + 2 and _wrong_cries().is_empty())
	main.my_health_locked = false
	main.bot_health_locked = false
	main._lock_health()


## Who is hit and does not cry out, and who is none of your business.
func _no_cry() -> void:
	await practice(["striker", "vex"], "Guard")
	await play([LMB, LMB, LMB])
	check("not behind a guard (%s)" % [tell(cries())], blows.size() >= 2 and cries().is_empty())
	await practice(["striker", "vex", "striker", "vex"])
	await play([LMB])
	var event := blows[0].duplicate()
	for what: String in ["tick", "blunt", "left", "robot", "by", "into", "active", "had", "count"]:
		event.erase(what)
	var said := {}
	for how: String in ["armored", "three at once", "others", "blocked"]:
		sounds.clear()
		forget()
		event.armored = how == "armored"
		event.blocked = how == "blocked"
		event.attacker = 2 if how == "others" else 0
		for slot: int in [1, 3, 2] if how == "three at once" else [1]:
			event.defender = slot
			var to: Dictionary = main.fighters[slot].duplicate()
			to.combo_hits = 1
			sounds.add_hit(event, false, main.fighters[event.attacker], to)
		await wait(8)
		said[how] = cries().size()
	check("not in super armour, one for a swing on three, none when others fight (%s)" % [said], said == {"armored": 0, "three at once": 1, "others": 0, "blocked": 0})
	# The floor shocks you: that is a hit too.
	await practice(["striker", "vex"])
	var shocked: Array = main.fighters.duplicate(true)
	shocked[0].combo_hits = 1
	for i in 2:
		sounds.add_shock({"slot": 0, "position": me().position, "wall": -1, "holds": 24, "burns": false, "damage": 90.0, "knocked_out": false}, shocked)
		await wait(8)
	check("shocked by the floor you cry out, once (%s)" % [tell(cries())], cries().size() == 1 and cries()[0].sound == "machine_striker_pain")
	# Knocked out before it comes: a knockout is one sound.
	sounds.clear()
	forget()
	var dead: Dictionary = foe().duplicate()
	dead.merge({"combo_hits": 1}, true)
	sounds.bodies.hurt(dead, 0)
	dead.state = "knocked_out"
	sounds.bodies._now = [me(), dead]
	sounds.bodies._tick += 10
	sounds.bodies._cry()
	check("not if that blow was their last (%s)" % [tell(cries())], cries().is_empty() and sounds.bodies._soon.is_empty())
	sounds.clear()


## The other voice, chosen on the page "Sound": the same rules, other files, for both fighters.
func _either_voice() -> void:
	check("the machine is what you hear until you choose", Loudness.voice == "machine" and Loudness.VOICES.keys() == ["machine", "throat"])
	main.bot_health_locked = true
	for way: String in ["throat", "machine"]:
		Loudness.choose_voice(way)
		for how: Array in [["vex", "striker", [LMB, LMB, E, LMB, LMB, RMB, R, LMB, LMB, LMB, RMB]], ["striker", "vex", [LMB, LMB, F]]]:
			await practice([how[0], how[1]])
			await play(how[2])
			await wait(8)
			check("%s cries out with the voice you chose (%s) %s" % [how[1], tell(cries()), _wrong_cries()],
				cries().map(func(h: Dictionary) -> String: return h.sound) == ["%s_%s_pain" % [way, how[1]], "%s_%s_agony" % [way, how[1]]] and _wrong_cries().is_empty())
	main.bot_health_locked = false


## A knockout is one sound, nobody breathes their last on top of it, and steps make room for it as blows do.
func _all_step_back() -> void:
	for robots: Array in [["striker", "vex"], ["vex", "striker"]]:
		await practice(robots)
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
		await wait(10)
		var last: int = only("knockout")[0].tick
		check("%s goes down with one sound and no last breath (%s)" % [robots[1], tell(cries())], only("knockout").size() == 1 and cries().size() >= 1 and cries().all(func(h: Dictionary) -> bool: return h.tick < last))
		check("steps step back with the blows (%.2f)" % loud_bus(&"Bodies"), is_equal_approx(loud_bus(&"Bodies"), loud_bus(&"Blows")) and loud_bus(&"Bodies") < 0.6)
		await wait(40)
		check("and come back", is_equal_approx(loud_bus(&"Bodies"), 1.0))


## Slowed legs and jammed arms, by Vex's own skills; and you hear when yours are whole again.
func _broken() -> void:
	await practice(["vex", "striker"])
	await play([Q])
	await close_in()
	await play([R])
	check("her glowing R has slowed his legs (%d ticks)" % foe().slowed, foe().slowed > 0)
	main._host.set_dummy_mode("Walk")
	forget()
	await until(func() -> bool: return foe().slowed == 0, 400)
	check("the dummy only creeps, so you hear nothing of it (%s)" % [tell(bodily)], bodily.is_empty())
	var slow := {}
	for left: int in [50, 0]: # as somebody runs who wants to get away
		var legs: Dictionary = foe().duplicate()
		legs.merge({"state": "free", "slowed": left, "velocity": Vector3(0, 0, 3.6)}, true)
		forget()
		for i in 6:
			sounds.bodies._now = [me(), legs]
			sounds.bodies._walked[1] = 99
			sounds.bodies.step(1)
		slow[left] = [body("step").size(), body("limp").size(), body("limp").all(func(h: Dictionary) -> bool: return h.db == -6.0)]
	check("on slow legs every second step gives way, and no more once they are whole (%s)" % [slow], slow == {50: [6, 3, true], 0: [6, 0, true]})
	sounds.clear()
	await practice(["vex", "striker"])
	await play([Q])
	await close_in()
	await play([F])
	forget()
	var had: int = foe().jammed
	await until(func() -> bool: return foe().jammed == 0, 400)
	check("jammed arms spit sparks, every 32 ticks of %d (%d)" % [had, body("fizzle").size()], had > 100 and absi(body("fizzle").size() - had / 32) <= 1)
	var f: Dictionary = me().duplicate()
	var was := f.duplicate()
	sounds.bodies._now = main.fighters
	for part: String in ["slowed", "jammed"]:
		f = me().duplicate()
		was = f.duplicate()
		was[part] = 1
		f[part] = 0
		forget()
		sounds.bodies._parts(f, was)
		var mine := tell(bodily)
		f.state = "knocked_out"
		sounds.bodies._parts(f, was)
		check("yours %s no longer: it locks back in, but not as you go down (%s)" % [part, mine], mine.size() == 1 and body("works_again").size() == 1)
	sounds.clear()


## Overdrive beats as long as it lasts, faster at the end, and runs down; not if F has used it up.
func _lit() -> void:
	await practice(["vex", "striker"], "Stand", 99.0)
	await play([F])
	await until(func() -> bool: return me().overdrive == 0, 700)
	await wait(3)
	var beats := body("overdrive_beats").map(func(h: Dictionary) -> int: return h.tick)
	var apart := range(1, beats.size()).map(func(i: int) -> int: return beats[i] - beats[i - 1])
	check("Overdrive beats, faster in its last two seconds, then runs down (%s)" % [apart],
		beats.size() >= 10 and apart.slice(0, 5).all(func(a: int) -> bool: return a == 48) and apart.slice(-3).all(func(a: int) -> bool: return a == 28) and body("power_ends").size() == 1 and body("glow_ends").is_empty())
	await practice(["vex", "striker"], "Stand", 99.0)
	await play([F, -60, F])
	await wait(20)
	check("F again uses it up: nothing runs down (%d beats)" % body("overdrive_beats").size(), me().overdrive == 0 and body("power_ends").is_empty())
	await practice(["vex", "striker"], "Stand", 99.0)
	await play([Q])
	await until(func() -> bool: return me().glow == 0, 400)
	await wait(2)
	check("the glow goes out unused (%s)" % [tell(body("glow"))], body("glow_ends").size() == 1)
	await practice(["vex", "striker"], "Stand", 99.0)
	await play([Q, E])
	await wait(300)
	check("used up it does not (%s)" % [tell(body("glow"))], body("glow_ends").is_empty())


## Striker's blade sounds from where it is for as long as it flies.
func _flying() -> void:
	await practice(["striker", "vex"], "Stand", 99.0)
	want[1] += PI # away from everybody, all the way
	await wait(30)
	forget()
	want[2] = R
	await wait(2)
	want[2] = 0
	await until(func() -> bool: return main._host.projectiles().size() > 0, 60)
	var began: int = main.ticks
	var v := voice("blade_flies")
	var with_it := v != null
	var flew := 0
	while main._host.projectiles().size() > 0 and v != null:
		with_it = with_it and v.player.position.distance_to(main._host.projectiles()[0].position) < 0.01 and v.until > desk._tick
		flew += 1
		await physics_frame
	check("it sounds from the tick it leaves and goes along (%d ticks)" % flew, with_it and flew > 20 and body("blade_flies").size() == 1 and body("blade_flies")[0].tick == began)
	await wait(6)
	check("and is over with it", voice("blade_flies") == null and sounds.bodies._blades.is_empty())
	var loud := {}
	for how: String in ["at you", "past you", "a friend's", "yours", "slow and big"]:
		sounds.clear()
		forget()
		sounds.bodies._now = main.fighters
		var ahead := Vector3(0, 0, 1)
		var blade := {"owner": 0 if how == "yours" else 1, "team": me().team if how in ["a friend's", "yours"] else foe().team, "ticks_left": 20, "radius": 0.95 if "big" in how else 0.6,
			"position": me().position - ahead * 5.0 + Vector3.UP, "velocity": ahead * 20.0 if how != "past you" else Vector3(20, 0, 0)}
		sounds.bodies._fly([blade])
		loud[how] = [bodily[0].db, bodily[0].rank, voice("blade_flies").player.pitch_scale > 0.9]
	check("one that comes at you is the loudest (%s)" % [loud], loud == {"at you": [0.0, Desk.Rank.MINE, true], "past you": [-12.0, Desk.Rank.OTHERS, true], "a friend's": [-12.0, Desk.Rank.OTHERS, true], "yours": [-3.0, Desk.Rank.MINE, true], "slow and big": [0.0, Desk.Rank.MINE, false]})
	sounds.clear()


## Steps and dashes of others: only close by, and quieter than yours.
func _who_is_near() -> void:
	await practice(["striker", "vex"], "Stand", 99.0)
	var loud := {}
	for far: float in [3.0, 5.9, 6.1, 12.0]:
		var f: Dictionary = foe().duplicate()
		f.position = me().position + Vector3(far, 0, 0)
		sounds.bodies._now = [me(), f]
		forget()
		sounds.bodies._walked[1] = 99
		sounds.bodies.step(1)
		sounds.bodies._quietly(f, "dash_shell", 0.0, Bodies.DASH_OF_OTHERS)
		loud[far] = bodily.map(func(h: Dictionary) -> float: return h.db)
	check("others within 6 metres, quieter (%s)" % [loud], loud == {3.0: [-19.0, -8.0], 5.9: [-19.0, -8.0], 6.1: [], 12.0: []})
	# Only walking: 15 ticks of it, faster than 2 metres a second, and nothing but that.
	var walks := {}
	for how: Array in [["walks", 3.0, 15], ["has just begun", 3.0, 14], ["creeps", 1.9, 60], ["attack", 6.0, 60], ["dodge", 6.0, 60], ["get_up", 6.0, 60], ["launched", 6.0, 60], ["knockdown", 6.0, 60], ["in the air", 6.0, 60]]:
		var f: Dictionary = me().duplicate()
		f.merge({"state": how[0] if how[0] in ["attack", "dodge", "get_up", "launched", "knockdown"] else "free", "grounded": how[0] != "in the air", "velocity": Vector3(0, 0, -how[1])}, true)
		sounds.bodies._now = [f]
		sounds.bodies._walked.clear()
		for i in how[2]:
			sounds.bodies._walk(f)
		forget()
		sounds.bodies.step(0)
		walks[how[0]] = bodily.size()
	check("feet are heard only from somebody who really walks (%s)" % [walks], walks.values() == [1, 0, 0, 0, 0, 0, 0, 0, 0])
	sounds.clear()


## A step never takes the voice of anything else, and is the first to give up its own.
func _steps_give_way() -> void:
	sounds.clear()
	for i in Desk.MOST - 1:
		desk.play("knockout_steel", Vector3.ZERO, &"Blows", Desk.Rank.OTHERS)
	desk.play("step_stone_steel", Vector3.ZERO, &"Bodies", Desk.Rank.LEAST)
	forget()
	desk.play("body_steel_plates_big", Vector3.ZERO, &"Blows", Desk.Rank.OTHERS)
	var gone: bool = voice("step") == null and heard.size() == 1 and desk._voices.filter(func(v: RefCounted) -> bool: return v.sound == "knockout_steel").size() == Desk.MOST - 1
	desk.play("step_stone_steel", Vector3.ZERO, &"Bodies", Desk.Rank.LEAST)
	check("steps are the first to give way, and take nothing from others", gone and bodily.is_empty())
	sounds.clear()


## F3, other bots, a match: no step and no blade from before.
func _nothing_stays_of_it() -> void:
	for what: String in ["F3", "bots", "match"]:
		await practice(["striker", "vex"], "Stand", 99.0)
		want[0] = Vector2(0, -1)
		await wait(40)
		want[2] = R
		await wait(2)
		want = [Vector2.ZERO, want[1], 0]
		await until(func() -> bool: return sounds.bodies._blades.size() > 0, 60)
		sounds.bodies._soon[1] = [main.ticks, "pain"]
		sounds.bodies._cried[1] = main.ticks
		var had: bool = sounds.bodies._blades.size() == 1 and sounds.bodies._steps.size() > 0 and desk.busy() > 0
		match what:
			"F3": main._practice_key(KEY_F3)
			"bots": main.set_bot_count(3)
			"match": main.start_fight(1, PackedStringArray(["striker", "vex"]))
		var bodies: RefCounted = sounds.bodies
		var clean: bool = desk.busy() == 0 and bodies._walked.is_empty() and bodies._soon.is_empty() and bodies._cried.is_empty() and bodies._blades.is_empty() and bodies._steps.is_empty()
		forget()
		await wait(6)
		check("%s: nothing is left of steps, a cry and a blade that flew (%s)" % [what, tell(body("blade") + cries())], had and clean and body("blade").is_empty() and cries().is_empty())
	main.set_bot_count(1)


## A real 5v5: only you and whoever you hit cry out, and seldom; steps of a few, and your blows are still all there.
func _ten_of_them() -> void:
	main.start_fight(5, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]))
	main._host.set_dummy_mode("Fight back")
	forget()
	var most := 0
	var crowd := []
	var wrong := []
	var mine := 0
	var steps := 0
	var cried := 0
	for i in 2400:
		want[2] = LMB if i % 20 < 2 else RMB if i % 160 < 30 else 0
		if me().state != "knocked_out":
			var near := foe()
			for f: Dictionary in main.fighters:
				if f.team != me().team and f.state != "knocked_out" and f.position.distance_to(me().position) < near.position.distance_to(me().position):
					near = f
			var way: Vector3 = near.position - me().position
			want[1] = atan2(way.x, way.z)
			want[0] = Vector2(way.x, way.z).normalized() if way.length() > 1.4 else Vector2.ZERO
		forget()
		var watched: int = main.watched
		await physics_frame
		if desk.busy() > most:
			most = desk.busy()
			crowd = desk._voices.filter(func(v: RefCounted) -> bool: return v.until > desk._tick).map(func(v: RefCounted) -> String: return v.sound)
		for b in blows:
			if watched in [b.attacker, b.defender]:
				mine += 1
				var kind := "block" if b.blocked else "knockout" if b.knocked_out else "hit_armored" if b.armored else "body"
				if blows.any(func(other: Dictionary) -> bool: return other != b and other.attacker == b.attacker and not other.blocked) and b.blocked:
					continue # one swing on two: the clack only if it met the guard first
				if not heard.any(func(h: Dictionary) -> bool: return h.rank == Desk.Rank.MINE and h.sound.begins_with(kind)):
					wrong.append(["a blow is missing", names()])
		steps += body("step").size()
		for h in cries():
			cried += 1
			if h.rank != Desk.Rank.MINE or not h.sound.begins_with("machine"):
				wrong.append(tell([h]))
	check("5v5: %d blows of yours all there, %d cries, %d steps %s" % [mine, cried, steps, wrong.slice(0, 3)], wrong.is_empty() and mine >= 15 and cried in range(2, 16) and steps in range(5, 150))
	print(crowd)
	check("never more than %d sounds at once (%d)" % [Desk.MOST, most], most <= Desk.MOST)
