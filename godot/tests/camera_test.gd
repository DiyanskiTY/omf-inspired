extends SceneTree
## Checks the 3D test: camera, aim help and the count of unseen attacks.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/camera_test.gd
## (--fixed-fps runs the ticks as fast as the computer can.)
## Add  -- --shots=<folder>  (without --headless) to save pictures as it goes.

const AimHelp := preload("res://scripts/aim_help.gd")
const SurpriseCount := preload("res://scripts/surprise_count.gd")
const Hud := preload("res://scripts/hud.gd")

const LIGHT := 1
const HEAVY := 1 << 1
const DODGE := 1 << 3
const SKILL_Q := 1 << 5
const SKILL_E := 1 << 6
const SKILL_R := 1 << 7
const SKILL_F := 1 << 8

var main: Node
var shots := ""
var failures := 0

var _press := 0
var _stick := Vector2.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	main = load("res://main_3d.tscn").instantiate()
	main.scripted_input = _input_for
	root.add_child(main)
	_run.call_deferred()


func _input_for(_tick: int) -> Array:
	var buttons := _press
	_press = 0
	return [main.camera.to_world(_stick), main.camera.yaw, buttons]


func me() -> Dictionary: return main.fighters[0]
func foe() -> Dictionary: return main.fighters[1]


func yaw_to(f: Dictionary) -> float:
	return atan2(f.position.x - me().position.x, f.position.z - me().position.z)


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


func walk_up_to_foe(gap: float) -> void:
	main.camera.yaw = yaw_to(foe())
	_stick = Vector2(0, -1)
	for i in 240:
		main.camera.yaw = yaw_to(foe())
		await physics_frame
		if distance() < gap:
			break
	_stick = Vector2.ZERO
	await wait(12)


func _run() -> void:
	main.set_bot_mode("Stand")
	await wait(30)
	check("three enemies on the other team", main.fighters.size() == 4 and main.fighters.slice(1).all(func(f: Dictionary) -> bool: return f.team != me().team))
	await shot("1_start")
	await _device_checks()
	await _camera_checks()
	_aim_help_rules()
	_surprise_rules()
	await _combo_counter()
	await _juggle_checks()
	await _overdrive_checks()
	await _fight()
	print("%d failures" % failures)
	quit(1 if failures else 0)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _click(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = root.get_visible_rect().size / 2.0
	Input.parse_input_event(event)


## Real key and mouse events instead of scripted input.
func _device_checks() -> void:
	main.scripted_input = Callable()
	var from: Vector3 = me().position
	_key(KEY_W, true)
	await wait(20)
	_key(KEY_W, false)
	await wait(5)
	check("holding W walks forward", me().position.z > from.z + 1.0)
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await wait(4)
	check("a quick tap on Q starts the skill", me().state in ["attack", "skill_charging"])
	_click(MOUSE_BUTTON_WHEEL_DOWN, true)
	_key(KEY_UP, true)
	_key(KEY_T, true)
	await wait(2)
	check("wheel, Up and T change distance, tilt and aim help", main.camera.distance == 8.5 and main.camera.tilt_degrees == 31.0 and not main.aim_help.on)
	_click(MOUSE_BUTTON_WHEEL_UP, true)
	_key(KEY_DOWN, true)
	_key(KEY_T, false)
	_key(KEY_T, true)
	await wait(90)
	check("and back", main.camera.distance == 8.0 and main.camera.tilt_degrees == 30.0 and main.aim_help.on)
	check("skills start with a normal cooldown", me().cooldowns[0] > 0)
	_key(KEY_N, true)
	_key(KEY_N, false)
	await wait(3)
	check("N makes every skill ready at once", me().cooldowns[0] == 0)
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await wait(4)
	check("and it stays ready after using it", me().state in ["attack", "skill_charging"] and me().cooldowns[0] == 0)
	main.start_match()
	await wait(30)
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await wait(6)
	check("a new match (F8) keeps the switch on", me().state == "attack" and me().cooldowns[0] == 0)
	_key(KEY_N, true)
	_key(KEY_N, false)
	await wait(60)
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await wait(6)
	check("N again brings the normal cooldown back", me().state == "attack" and me().cooldowns[0] > 0)
	await wait(60)
	var ahead := func() -> float: return (main.camera.global_position - me().position).dot(Vector3(sin(me().facing), 0, cos(me().facing)))
	var aim: float = main.camera.yaw
	var before: Vector3 = me().position
	_key(KEY_V, true)
	_key(KEY_W, true)
	await wait(20)
	var in_front: float = ahead.call()
	check("holding V looks at his face, aim and W stay the same", in_front > 3.0 and main.camera.yaw == aim and (me().position - before).dot(Vector3(sin(aim), 0, cos(aim))) > 1.0)
	_key(KEY_V, false)
	_key(KEY_W, false)
	await wait(5)
	check("letting go of V goes back behind him", ahead.call() < -5.0)
	await _move_list_checks()
	# Without a window there is no mouse to capture. With one, keep your hands off
	# the real mouse while this runs: a click of yours counts too.
	if DisplayServer.get_name() != "headless":
		_click(MOUSE_BUTTON_LEFT, true)
		_click(MOUSE_BUTTON_LEFT, false)
		await wait(3)
		check("the first click only takes the mouse", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and me().state == "free")
		_click(MOUSE_BUTTON_LEFT, true)
		_click(MOUSE_BUTTON_LEFT, false)
		await wait(4)
		check("the next click attacks", me().state == "attack")
		var yaw: float = main.camera.yaw
		var motion := InputEventMouseMotion.new()
		motion.screen_relative = Vector2(50, 0)
		main._unhandled_input(motion)
		check("moving the mouse turns the view", angle_difference(yaw, main.camera.yaw) < -0.1)
		_key(KEY_ESCAPE, true)
		await wait(2)
		check("Esc gives the mouse back", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	main.scripted_input = _input_for
	main._host.reset()
	main._begin()
	await wait(20)


func _texts(node: Node) -> PackedStringArray:
	var texts: PackedStringArray = []
	for label: Label in node.find_children("*", "Label", true, false):
		texts.append(label.text)
	return texts


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)
	await wait(3)


## P shows the moves of the fighter you play; the fight waits meanwhile.
func _move_list_checks() -> void:
	var list: Control = main.get_node("Hud/MoveList")
	for robot: String in ["striker", "vex"]:
		main.robots[0] = robot
		main.start_match()
		main.set_bot_mode("Stand")
		await wait(10)
		main._mouse_held = HEAVY # held down while P is pressed
		await _tap(KEY_P)
		var ticks: int = main.ticks
		await wait(10)
		check("P opens %s's move list and the fight waits" % robot, list.visible and main.ticks == ticks and not main.get_node("Hud/Panel").visible)
		var texts := _texts(list)
		var data: Dictionary = main._host.move_list(robot)
		var all: bool = data.moves.size() > 15 and data.moves.all(func(m: Dictionary) -> bool: return m.name in texts and m.about in texts)
		check("it names and explains all %d moves of %s" % [data.moves.size(), data.name], all and (data.name + ": moves") in texts)
		check("the leap after a launch is only listed for who has it", ("Pursuit" in texts) == (robot == "striker"))
		var room: Vector2 = root.get_visible_rect().size
		var needs := list.get_combined_minimum_size()
		check("it fits on the screen (%s of %s)" % [needs, room], needs.x <= room.x and needs.y <= room.y and list.size == room)
		await shot("0_moves_" + robot)
		await _tap(KEY_ESCAPE if robot == "vex" else KEY_P)
		check("%s closes it and the fight goes on" % ("Esc" if robot == "vex" else "P"), not list.visible and main.ticks > ticks and main.get_node("Hud/Panel").visible)
		await wait(90)
		check("a button let go meanwhile does not stay held", me().state == "free")
	main.robots[0] = "striker"
	main.start_match()
	main.set_bot_mode("Stand")
	await wait(30)
	# The damage in the list is what a first, clean hit really does.
	main.scripted_input = _input_for
	await walk_up_to_foe(1.7)
	var listed: Dictionary = main._host.move_list("striker").moves[0]
	_press = LIGHT
	for i in 30:
		await physics_frame
		if foe().combo_hits > 0:
			break
	check("%s does the listed %d damage" % [listed.name, listed.damage], foe().combo_damage == listed.damage)
	main.scripted_input = Callable()
	await wait(60)


func _camera_checks() -> void:
	var cam: Camera3D = main.camera
	var from_fighter: Vector3 = cam.position - me().position
	check("the camera sits 8 m back and looks down 30 degrees", absf(from_fighter.y - (1.9 + 8.0 * sin(deg_to_rad(30.0)))) < 0.01 and absf(rad_to_deg(asin(cam.global_basis.z.y)) - 30.0) < 0.01)
	var middle: float = root.get_visible_rect().size.y / 2.0
	check("the fighter stands below the middle of the screen", cam.to_screen(me().position + Vector3.UP * 1.1).y > middle)
	var from: float = cam.yaw
	cam.turn(100.0)
	check("mouse to the right turns the view to the right", angle_difference(from, cam.yaw) < 0.0 and cam.to_world(Vector2(0, -1)).dot(cam.to_world(Vector2(1, 0))) < 0.001)

	# Up on the stick is away from the camera and right is right, whichever way it looks.
	for yaw in [0.0, 1.0, 2.5, -2.0]:
		cam.yaw = yaw
		cam.jump_to(me().position)
		var here: Vector2 = cam.to_screen(me().position)
		var ahead: Vector2 = cam.to_world(Vector2(0, -1))
		var right: Vector2 = cam.to_world(Vector2(1, 0))
		var up_ok: bool = cam.to_screen(me().position + Vector3(ahead.x, 0, ahead.y)).y < here.y
		var right_ok: bool = cam.to_screen(me().position + Vector3(right.x, 0, right.y)).x > here.x
		check("at yaw %.1f, W goes up the screen and D goes right" % yaw, up_ok and right_ok)

	# Fighters face where the camera looks.
	cam.yaw = 1.2
	await wait(20)
	check("the fighter turns to where the camera looks", absf(angle_difference(me().facing, 1.2)) < 0.01)

	# Enemies out of view: the marker points the way you would have to turn.
	cam.yaw = 0.0
	cam.jump_to(me().position)
	var size: Vector2 = root.get_visible_rect().size
	var behind: Vector2 = cam.to_screen(me().position + Vector3(0, 1, -9))
	check("an enemy behind the camera is marked at the bottom", behind.y > size.y and absf(behind.x - size.x / 2.0) < behind.y)
	var right_side: Vector2 = cam.to_screen(me().position + Vector3(-12, 1, -9))
	var left_side: Vector2 = cam.to_screen(me().position + Vector3(12, 1, -9))
	check("enemies back right and back left are marked on their own side", right_side.x > size.x and left_side.x < 0.0)

	# Three enemies close by: ease back, then slowly return.
	var here: Vector3 = me().position
	var crowd: Array[Vector3] = [here + Vector3(3, 0, 0), here + Vector3(-3, 0, 0), here + Vector3(0, 0, 3)]
	var pair: Array[Vector3] = [crowd[0], crowd[1]]
	cam.jump_to(here)
	for i in 60: cam.follow(here, pair, 1.0 / 60.0)
	check("two enemies close by do not move the camera back", cam.pulled_back < 0.01)
	for i in 15: cam.follow(here, crowd, 1.0 / 60.0)
	check("a crowd does not make it jump (%.2f m after 1/4 s)" % cam.pulled_back, cam.pulled_back < 0.8)
	for i in 240: cam.follow(here, crowd, 1.0 / 60.0)
	check("a crowd eases it back to about 10 m (%.1f m)" % (cam.distance + cam.pulled_back), absf(cam.distance + cam.pulled_back - 10.0) < 0.1)
	for i in 60: cam.follow(here, pair, 1.0 / 60.0)
	check("it returns slowly", cam.pulled_back > 0.8)
	cam.jump_to(here)


func _fighter(slot: int, team: int, at: Vector3, combo := 0, state := "free") -> Dictionary:
	return {"slot": slot, "team": team, "position": at, "combo_hits": combo, "state": state}


func _hit(attacker: int, defender: int, blocked := false) -> Dictionary:
	return {"attacker": attacker, "defender": defender, "blocked": blocked, "parried": false}


func _aim_help_rules() -> void:
	var ten := deg_to_rad(10.0)
	var at := func(degrees: float, metres: float) -> Vector3: return Vector3(sin(deg_to_rad(degrees)), 0, cos(deg_to_rad(degrees))) * metres
	var mine := _fighter(0, 0, Vector3.ZERO)
	var help := AimHelp.new()
	var scene := [mine, _fighter(1, 1, at.call(20, 2.0))]
	check("no help before you hit somebody", help.apply(0.0, 0, scene) == 0.0)
	help.note_hits([_hit(0, 1, true)] as Array[Dictionary], 0, 0.0, scene)
	check("a blocked hit gives no help", help.apply(0.0, 0, scene) == 0.0)
	scene[1].combo_hits = 1
	help.note_hits([_hit(0, 1)] as Array[Dictionary], 0, 0.0, scene)
	check("the enemy you are comboing is followed", absf(help.apply(0.0, 0, scene) - 2.0 * ten) < 0.001)
	help.on = false
	check("the off switch works", help.apply(0.0, 0, scene) == 0.0)
	help.on = true
	check("aiming far away from them is left alone", help.apply(-3.0 * ten, 0, scene) == -3.0 * ten)
	scene.append(_fighter(2, 1, at.call(-10, 2.0)))
	check("turning to another enemy wins", help.apply(-0.5 * ten, 0, scene) == -0.5 * ten)
	scene[1].position = at.call(20, 6.0)
	check("no help at a distance", help.apply(1.5 * ten, 0, scene) == 1.5 * ten)
	scene[1].position = at.call(20, 2.0)
	scene[1].state = "knockdown"
	check("no help once they are on the floor", help.apply(1.5 * ten, 0, scene) == 1.5 * ten)


func _surprise_rules() -> void:
	var visible := func(_f: Dictionary) -> bool: return true
	var hidden := func(_f: Dictionary) -> bool: return false
	var none: Array[Dictionary] = []
	var hit: Array[Dictionary] = [_hit(1, 0)]
	for case: Array in [[visible, 0, "seen"], [hidden, 1, "from off screen"]]:
		var count := SurpriseCount.new()
		var scene := [_fighter(0, 0, Vector3.ZERO), _fighter(1, 1, Vector3.ONE)]
		for i in 40: count.tick(0, scene, none, case[0])
		scene[0].combo_hits = 1
		count.tick(0, scene, hit, case[0])
		scene[0].combo_hits = 2
		count.tick(0, scene, hit, case[0])
		check("an attack %s counts once (%d caught, %d unseen)" % [case[2], count.caught, count.unseen], count.caught == 1 and count.unseen == case[1])


## The complaint behind the aim help: the view is a little off and the enemy
## drifts out of the combo. The camera stays 20 degrees off for the whole route.
## With several enemies the counter shows your longest combo, not the last one in the list.
func _combo_counter() -> void:
	var hud := Hud.new()
	hud.size = Vector2(960, 540)
	hud.to_screen = func(p: Vector3) -> Vector2: return Vector2(400.0 + p.x, 200.0)
	hud.fighters = [_fighter(0, 0, Vector3.ZERO), _fighter(1, 1, Vector3.ZERO, 5), _fighter(2, 1, Vector3.RIGHT, 1)]
	for f: Dictionary in hud.fighters:
		f.merge({"name": "x", "prev_position": f.position, "combo_damage": f.combo_hits * 100, "health": 1.0, "armor": 1.0, "stamina": 1.0, "cooldowns": [0, 0, 0, 0]})
	root.add_child(hud)
	hud.add_event({"kind": "hit", "counter": false, "combo_end": true, "defender": 0})
	await process_frame
	await process_frame
	check("a stray hit on a second enemy leaves the counter on your combo (%d hits, %d damage)" % [hud._combo.hits, hud._combo.damage], hud._combo.hits == 5 and hud._combo.damage == 500)
	check("an enemy ending their combo on you is not shown as yours", not hud._combo.end)
	hud.queue_free()


func _juggle_checks() -> void:
	for route: Array in [["L L Q L L L", [LIGHT, LIGHT, SKILL_Q, LIGHT, LIGHT, LIGHT], 6], ["L L Q Shift L E R", [LIGHT, LIGHT, SKILL_Q, DODGE, LIGHT, SKILL_E, SKILL_R], 8]]:
		for degrees: float in [-20.0, 20.0]:
			var without := await _route(route[1], degrees, false)
			var with := await _route(route[1], degrees, true)
			check("%s, view %d degrees off: %d hits without help, all %d with it" % [route[0], degrees, without, with], without < route[2] and with >= route[2])


## Plays a route on a standing dummy; returns the longest combo.
func _route(buttons: Array, degrees: float, help: bool) -> int:
	main._host.reset()
	main._begin()
	main.set_bot_mode("Stand")
	main.aim_help.on = help
	await walk_up_to_foe(1.7)
	main.camera.yaw = yaw_to(foe()) + deg_to_rad(degrees)
	var longest := 0
	for button: int in buttons:
		var last: String = me().move
		for i in 45:
			if i % 3 == 0:
				_press = button
			await physics_frame
			if (me().move != last and me().move != "") or (button == DODGE and me().state == "pursuit"):
				break
		longest = maxi(longest, foe().combo_hits)
		if help and button == SKILL_E:
			shot("2_juggle") # not awaited: a pause would break the combo
	for i in 40:
		await physics_frame
		longest = maxi(longest, foe().combo_hits)
	return longest


## The client sees how long Vex's Overdrive still lasts, to draw her glow: F starts it, F again ends it.
func _overdrive_checks() -> void:
	main.robots[0] = "vex"
	main.start_match()
	main.set_bot_mode("Stand")
	await wait(20)
	var before: int = me().overdrive
	_press = SKILL_F
	await wait(3)
	var whole: int = me().overdrive
	await wait(60)
	var left: int = me().overdrive
	_press = SKILL_F
	await wait(3)
	check("Overdrive: %d ticks before F, %d after it, %d a second later, %d in F again" % [before, whole, left, me().overdrive],
		before == 0 and whole > 400 and absi(whole - left - 60) <= 6 and me().overdrive == 0 and me().move == "v_od_finisher")
	main.robots[0] = "striker"
	main.start_match()


## Three bots attack a player who stands still.
func _fight() -> void:
	main._host.reset()
	main._begin()
	main.set_bot_mode("Fight back")
	var widest := 0.0
	for i in 600:
		await physics_frame
		widest = maxf(widest, main.camera.pulled_back)
		if i in [70, 130, 260]:
			await shot("3_fight_%d" % i)
	check("the bots attack (caught %d times, %d unseen)" % [main.surprises.caught, main.surprises.unseen], main.surprises.caught > 0)
	check("three bots close in make the camera ease back (%.1f m)" % widest, widest > 1.0)
