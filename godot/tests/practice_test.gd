extends SceneTree
## Plays scripted input through the real scene and checks what happened:
##   godot --headless --path godot -s res://tests/practice_test.gd
## Add  -- --shots=<folder>  (without --headless) to save pictures as it goes.

const LIGHT := 1
const SKILL_Q := 1 << 5
const SKILL_E := 1 << 6

var main: Node
var shots := ""
var failures := 0
var log_states: Array[String] = []

var _press := 0
var _direction := Vector2.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	main = load("res://main.tscn").instantiate()
	main.scripted_input = _input_for
	root.add_child(main)
	_run.call_deferred()


func _input_for(_tick: int) -> Array:
	var me: Dictionary = main.fighters[0]
	var foe: Dictionary = main.fighters[1]
	var way := Vector2(foe.position.x - me.position.x, foe.position.z - me.position.z)
	var buttons := _press
	_press = 0
	return [_direction, View.yaw_of(way), buttons]


func me() -> Dictionary: return main.fighters[0]
func foe() -> Dictionary: return main.fighters[1]


func distance() -> float:
	return Vector2(foe().position.x - me().position.x, foe().position.z - me().position.z).length()


func wait(count: int) -> void:
	for i in count:
		await physics_frame


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func shot(shot_name: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(shot_name + ".png"))


## Press a button and wait until that move is running (or give up).
func press(button: int, move: String, limit := 40) -> bool:
	for i in limit:
		if i % 4 == 0:
			_press = button
		await physics_frame
		if me().move == move:
			return true
	return false


func _run() -> void:
	await wait(5)
	check("the Rust rules loaded two fighters", main.fighters.size() == 2)
	if main.fighters.size() != 2:
		quit(1)
		return
	check("slot 0 is Striker, slot 1 is Vex", me().robot == "striker" and foe().robot == "vex")
	await shot("1_start")

	# Run up to the dummy.
	var from: float = distance()
	_direction = Vector2(foe().position.x - me().position.x, foe().position.z - me().position.z).normalized()
	await wait(25)
	await shot("2_run")
	while distance() > 1.7:
		await physics_frame
	_direction = Vector2.ZERO
	check("running closes the distance", distance() < from - 4.0)
	await wait(12)

	# L L L L: four hits, the last one knocks down.
	var names: Array[String] = ["slash1", "slash2", "spinning_cut", "heavy_finisher"]
	for i in 4:
		check("L number %d starts %s" % [i + 1, names[i]], await press(LIGHT, names[i]))
		var before: int = foe().combo_hits
		for t in 24:
			await physics_frame
			if foe().combo_hits > before:
				break
		check("  and it hits (combo %d)" % foe().combo_hits, foe().combo_hits == i + 1)
		await wait(2)
		await shot("3_string_%d" % (i + 1))
	check("the finisher sends the dummy to the floor", foe().state in ["launched", "knockdown"])
	check("the hits did damage", foe().combo_damage > 300)
	for t in 60:
		await physics_frame
		if foe().state == "knockdown":
			break
	await wait(8)
	check("the dummy lies down", foe().state == "knockdown")
	await shot("4_knockdown")
	for t in 200:
		await physics_frame
		if foe().state == "free" and me().state == "free":
			break
	check("the dummy gets back up", foe().state == "free")

	# Q launches, E keeps the dummy in the air.
	_direction = Vector2(foe().position.x - me().position.x, foe().position.z - me().position.z).normalized()
	while distance() > 1.6:
		await physics_frame
	_direction = Vector2.ZERO
	await wait(10)
	check("Q starts Rising Blade", await press(SKILL_Q, "rising_blade", 60))
	var top := 0.0
	for t in 30:
		await physics_frame
		top = maxf(top, foe().position.y)
		if t == 8:
			await shot("5_launch")
	check("Q launches the dummy (%.2f m up)" % top, foe().state == "launched" and top > 0.9)
	await shot("6_air")
	check("E starts Razor Spin", await press(SKILL_E, "razor_spin", 60))
	var hits: int = foe().combo_hits
	for t in 26:
		await physics_frame
		if t == 12:
			await shot("7_juggle")
	check("E juggles the launched dummy (combo %d)" % foe().combo_hits, foe().combo_hits >= hits + 2)
	check("skills are on cooldown", me().cooldowns[0] > 0 and me().cooldowns[1] > 0)

	# Every state and move of both robots has sprites in all eight directions.
	for robot in ["striker", "vex"]:
		var sprites := SpriteSet.load_for(robot)
		var missing: Array[String] = []
		for clip in ["idle", "run", "jump", "guard", "charging", "skill_charging", "pursuit", "dodge", "block_stun", "guard_broken", "hit_stun", "launched", "knockdown", "get_up", "burst"]:
			if not sprites.has(clip):
				missing.append(clip)
		var file := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../assets/robots/%s.ron" % robot))
		var ids := RegEx.create_from_string("(?m)^\\s+id: \"([a-z0-9_]+)\", input")
		for m in ids.search_all(file):
			if not sprites.has("move/" + m.get_string(1)):
				missing.append(m.get_string(1))
		check("%s has sprites for every state and move %s" % [robot, missing], missing.is_empty())

	# An enemy out of view gets a marker (picture only).
	_direction = Vector2(-0.75, -0.65)
	await wait(170)
	_direction = Vector2.ZERO
	await wait(20)
	check("far away the dummy is %.1f m off" % distance(), distance() > 12.0)
	await shot("8_off_screen")
	print("%d failures" % failures)
	quit(1 if failures else 0)
