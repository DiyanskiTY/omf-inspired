extends SceneTree
## Checks the 3D test: camera, arena, combos that follow the enemy and the count of unseen attacks.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/camera_test.gd
## (--fixed-fps runs the ticks as fast as the computer can.)
## Add  -- --shots=<folder>  (without --headless) to save pictures as it goes.

const SurpriseCount := preload("res://scripts/surprise_count.gd")
const Hud := preload("res://scripts/hud.gd")
const Bars := preload("res://scripts/bars.gd")
const Effects := preload("res://scripts/fight_effects.gd")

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
	await _arena_checks()
	await _every_arena()
	_surprise_rules()
	await _combo_counter()
	await _hud_everywhere()
	_bar_rules()
	_rival_rules()
	await _effect_checks()
	await _floor_roll_checks()
	await _juggle_checks()
	await _overdrive_checks()
	await _fight()
	await _crowd_checks()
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
	check("wheel, Up and T change distance, tilt and combo follow", main.camera.distance == 8.5 and main.camera.tilt_degrees == 31.0 and main.combo_follow)
	_click(MOUSE_BUTTON_WHEEL_UP, true)
	_key(KEY_DOWN, true)
	_key(KEY_T, false)
	_key(KEY_T, true)
	await wait(90)
	check("and back", main.camera.distance == 8.0 and main.camera.tilt_degrees == 30.0 and not main.combo_follow)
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
	await _practice_checks()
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


## The keys for the number of bots and for locking the bars.
func _practice_checks() -> void:
	main.my_health_locked = false # whatever the scene starts with
	main.bot_health_locked = false
	var usual: PackedStringArray = main.robots.duplicate()
	for count: int in [9, 1, 0, 3]:
		await _tap(KEY_0 + count as Key)
		var others: Array = main.fighters.slice(1)
		check("key %d: %d bots against you, a Vex first, then by turns" % [count, others.size()],
			others.size() == count and main._views.size() == count + 1 and main._hud.fighters.size() == count + 1
			and range(count).all(func(i: int) -> bool: return others[i].robot == ["vex", "striker"][i % 2] and others[i].team != me().team))
		await wait(20) # nothing may trip over somebody missing
		var room := root.get_visible_rect()
		var panels: Array[Rect2] = [main._hud._help_box(), main._hud._status_box()]
		var bars: Array[Rect2] = [Rect2(0, room.size.y - 54.0, 220, 54), Rect2(room.size.x - 156.0, room.size.y - 52.0, 156, 52), Rect2(room.size.x - 220.0, 0, 220, 48)]
		if count == 9:
			check("help %s and status %s fit on the screen, beside the large bars" % panels,
				panels.all(func(p: Rect2) -> bool: return room.encloses(p) and not bars.any(func(b: Rect2) -> bool: return b.intersects(p))))
	check("the same bots as before are back", main.robots == usual)

	# Unlocked, what a hit takes stays gone. Locked, hits land but take nothing.
	main.set_bot_mode("Stand")
	main.scripted_input = _input_for
	var slash := func() -> int:
		await walk_up_to_foe(1.7)
		_press = LIGHT
		var damage := 0
		for i in 60:
			await physics_frame
			damage = maxi(damage, foe().combo_damage)
		return damage
	var damage: int = await slash.call()
	check("unlocked, the bot's armor stays down after a hit (%.2f)" % foe().armor, damage > 0 and foe().armor < 1.0 and not foe().locked)
	await _tap(KEY_B)
	check("B fills their bars", main.fighters.slice(1).all(func(f: Dictionary) -> bool: return f.armor == 1.0 and f.health == 1.0 and f.locked) and not me().locked)
	damage = await slash.call()
	check("and then a hit still counts (%d damage) but takes nothing" % damage, damage > 0 and foe().armor == 1.0)
	await _tap(KEY_L)
	check("L locks yours, B's stay as they are", me().locked and foe().locked)
	main._host.reset()
	await _tap(KEY_2)
	check("reset and another number of bots keep both locks", main.fighters.size() == 3 and main.fighters.all(func(f: Dictionary) -> bool: return f.locked))
	main.set_bot_mode("Fight back")
	var worst := 1.0
	var most := 0
	for i in 600:
		await physics_frame
		worst = minf(worst, minf(me().armor, me().health))
		most = maxi(most, me().combo_damage)
	check("locked, two bots beat you up (%d damage in one combo) and your bars stay full" % most, most > 0 and worst == 1.0)
	await _tap(KEY_L)
	await _tap(KEY_B)
	check("L and B again unlock them", not main.fighters.any(func(f: Dictionary) -> bool: return f.locked))
	var out := false
	for i in 7200:
		await physics_frame
		out = me().state == "knocked_out"
		if out:
			break
	check("unlocked, they can knock you out", out and me().health == 0.0)
	await shot("0_knocked_out")
	await wait(150)
	check("and you come back with full bars", me().state != "knocked_out" and me().health > 0.5 and me().armor > 0.0)
	main.scripted_input = Callable()
	main.robots = usual
	main.start_match()
	main.set_bot_mode("Stand")
	await wait(30)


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


## Every arena is looks only, so it has to fit what the rules say and stay out of the camera's way.
func _every_arena() -> void:
	for a: Dictionary in main._menu.arenas:
		main.arena = a.id
		main.start_match()
		await wait(2)
		_walls_and_views(a.name)
	# The grey one: dark, and each side has its own colour and number of marks.
	main.arena = "practice_bay"
	main.start_match()
	var grey: Node3D = main.get_node("Arena")
	check("the grey floor is dark (%.0f of 255)" % (grey.PLATES[1].get_luminance() * 255.0), grey.PLATES.all(func(c: Color) -> bool: return c.get_luminance() < 0.25) and grey.LINE.get_luminance() < 0.4)
	var marks := {}
	for i in grey._walls.size():
		for m: MeshInstance3D in grey._walls[i].get_children():
			if m.material_override is StandardMaterial3D and m.material_override.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				var paint: PackedColorArray = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
				marks[grey.out[i].round()] = [paint.size() / 36 - 1, paint[0].to_html(false)] # boxes, one of them the band
	var numbers := marks.values().map(func(m: Array) -> int: return m[0])
	numbers.sort()
	check("and each of its sides has a colour and a number of its own (%s)" % [marks], numbers == [1, 2, 3, 4] and marks.values().map(func(m: Array) -> String: return m[1]).all(func(c: String) -> bool: return marks.values().filter(func(m: Array) -> bool: return m[1] == c).size() == 1))
	main.arena = "orbit"
	main.start_match()
	await wait(2)


func _walls_and_views(arena_name: String) -> void:
	var arena: Node3D = main.get_node("Arena")
	var half: Vector2 = main._host.arena_half_extents()
	var walls: Array[Dictionary] = main._host.arena_walls()
	var beyond := func(at: Vector3) -> float: # metres outside of the closest wall, minus = inside
		return walls.map(func(w: Dictionary) -> float: return Vector2(at.x, at.z).dot(w.out) - w.from_middle).max()
	var parts: Array = [] # [mesh in the scene, its triangles]
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		var faces := m.mesh.get_faces()
		for i in faces.size():
			faces[i] = m.global_transform * faces[i]
		var solid := TriangleMesh.new()
		if solid.create_from_faces(faces):
			parts.append([m, solid])
	var hit := func(from: Vector3, to: Vector3) -> Variant: # the nearest thing you can see on this line
		var nearest: Variant = null
		for p: Array in parts:
			var found: Dictionary = p[1].intersect_segment(from, to) if p[0].is_visible_in_tree() else {}
			if found and (nearest == null or from.distance_to(found.position) < from.distance_to(nearest)):
				nearest = found.position
		return nearest

	# The ground itself may hide something where it goes up and down: this says whether a spot is on it.
	var floor_at := func(at: Vector3) -> float: return main._host.floor_at(Vector2(at.x, at.z))
	var on_ground := func(at: Vector3) -> bool:
		return [Vector3.ZERO, Vector3(0.02, 0, 0), Vector3(-0.02, 0, 0), Vector3(0, 0, 0.02), Vector3(0, 0, -0.02)].any(func(by: Vector3) -> bool:
			return at.y < floor_at.call(at + by) + 0.1)
	var flat: bool = main._host.arena_parts().is_empty()

	# From the middle you see every wall, and floor up to every corner but none beyond.
	var cam: Camera3D = main.camera
	cam.look_at_from_position(Vector3(0, 1, 0), Vector3(0, 1, 5))
	arena._process(0.0)
	var fits := true
	for i in walls.size():
		var w: Dictionary = walls[i]
		var way: Vector3 = Vector3(w.out.x, 0, w.out.y) * w.from_middle
		var side := way.normalized().cross(Vector3.UP)
		for along: float in [-0.35, 0.1, 0.35]: # between two posts of the wire
			var at: Vector3 = Vector3.UP * (0.7 + arena._along_wall(i).x) + side * along * w.length
			var wall: Variant = hit.call(at + way * (0.0 if flat else 0.93), way * 1.2 + at) # a raised floor may be in between
			fits = fits and wall != null and wall.distance_to(way + at) < 0.05
		for along: float in [-0.52, -0.5, 0.0, 0.5, 0.52]: # the outer two are past the corners
			for far: float in [0.0, 0.5, 0.99, 0.999, 1.003]: # the last one is outside, but still over what the floor lies on
				var over: Vector3 = (way + side * along * w.length) * far
				over.y = floor_at.call(over) if beyond.call(over) < 0.0 else 0.0
				var off: float = 0.01 if arena.slope_at(over) == Vector2.ZERO else arena.STEP / 2.0 + 0.01 # steps instead of their slope
				var ground: Variant = hit.call(over + Vector3.UP * 0.4, over + Vector3.DOWN * (off + 0.01))
				fits = fits and (ground != null and absf(ground.y - over.y) < off) == (beyond.call(over) < 0.0)
	check("%s: floor and %d walls are where the rules have them (%.0f x %.0f m)" % [arena_name, walls.size(), half.x * 2.0, half.y * 2.0], fits)

	# Anywhere, looking anywhere, at every distance and tilt you can choose: nothing between the eye and the fight.
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var spot := func(height: float) -> Vector3:
		while true:
			var at := Vector3(dice.randf_range(-half.x, half.x) * 0.97, dice.randf_range(0.05, height), dice.randf_range(-half.y, half.y) * 0.97)
			if beyond.call(at) < -0.6:
				return at + Vector3.UP * floor_at.call(at)
		return Vector3.ZERO
	var before := [cam.yaw, cam.distance, cam.tilt_degrees]
	var blocked := 0
	var outside := 0
	var behind := [0, 0, 0] # a step hides your feet, your head, one of the spots
	for i in 1500:
		cam.yaw = dice.randf_range(-PI, PI)
		cam.distance = dice.randf_range(4.0, 14.0) + (cam.crowd_extra if i % 2 else 0.0)
		cam.tilt_degrees = dice.randf_range(10.0, 60.0)
		cam.from_front = i % 5 == 0
		var at: Vector3 = spot.call(0.05)
		if i % 3 == 0: # at each wall by turns, every other time in its corner, with the camera behind it: whatever stands outside is in between then
			var w: Dictionary = walls[(i / 6) % walls.size()]
			var there: Vector2 = (w.out * w.from_middle + w.out.orthogonal() * w.length * (0.5 if i % 6 else dice.randf_range(-0.5, 0.5))) * 0.95
			at = Vector3(there.x, 0.05 + main._host.floor_at(there), there.y)
			cam.yaw = atan2(-at.x, -at.z) + dice.randf_range(-0.8, 0.8)
			cam.from_front = false
		cam.jump_to(at)
		arena._process(0.0)
		outside += int(beyond.call(cam.position) > 0.0)
		var targets: Array[Vector3] = [at + Vector3.UP * 0.1, at + Vector3.UP * (2.1 if flat else 1.4), spot.call(4.0), spot.call(4.0)]
		for k in 4:
			var before_it: Variant = hit.call(cam.position, targets[k])
			if before_it != null and not flat and on_ground.call(before_it):
				behind[mini(k, 2)] += 1
			else:
				blocked += int(before_it != null)
	check("%s: no part of it ever hides the fight (camera behind a wall in %d of 1500 views, %d lines blocked)" % [arena_name, outside, blocked], outside > 300 and blocked == 0)
	if not flat:
		check("%s: a step hides your feet in %.1f%% of the views, from the shoulders up never (%d), somebody else in %.1f%%" % [arena_name, behind[0] / 15.0, behind[1], behind[2] / 30.0], behind[1] == 0 and behind[0] < 100)
	cam.yaw = before[0]
	cam.distance = before[1]
	cam.tilt_degrees = before[2]
	cam.from_front = false
	cam.jump_to(me().position)


## Orbit: painted for what the rules say, dark, and with a sign for each direction.
func _arena_checks() -> void:
	var arena: Node3D = main.get_node("Arena")
	var half: Vector2 = main._host.arena_half_extents()
	var walls: Array[Dictionary] = main._host.arena_walls()
	check("the game starts in Orbit, which has eight walls", main.arena == "orbit" and walls.size() == 8)
	var beyond := func(at: Vector3) -> float: # metres outside of the closest wall, minus = inside
		return walls.map(func(w: Dictionary) -> float: return Vector2(at.x, at.z).dot(w.out) - w.from_middle).max()

	# Fighters and attacks are the brightest things on screen (docs/ART.md).
	var paint: Image = arena.FLOOR.get_image()
	paint.decompress()
	paint.resize(256, 256, Image.INTERPOLATE_NEAREST)
	var bright := 0
	var sum := 0.0
	for x in 256:
		for y in 256:
			var light := paint.get_pixel(x, y).get_luminance()
			sum += light
			bright += int(light > 0.6)
	check("the floor is dark (%.0f of 255 on average) and has no bright spots" % (sum / 256.0 / 256.0 * 255.0), sum / 256.0 / 256.0 < 0.25 and bright == 0)

	check("the floor is painted for this size (%d pixels wide)" % arena.FLOOR.get_width(), absf(arena.FLOOR.get_width() / (half.x * 2.0) - 68.27) < 0.1)

	var lights: Image = arena.LIGHTS.get_image()
	lights.decompress()
	var painted := true
	for w in walls:
		for along: float in [-0.45, 0.07, 0.45]: # the violet line 0.6 m from the wall, beside its gaps
			var at: Vector2 = w.out * (w.from_middle - 0.59) + w.out.orthogonal() * along * w.length
			var pixel := Vector2i((at / half / 2.0 + Vector2(0.5, 0.5)) * lights.get_width())
			painted = painted and lights.get_pixelv(pixel).get_luminance() > 0.2
	check("and for these %d walls" % walls.size(), painted)

	# The light that runs into the middle stays in the channels painted for it.
	var big: Image = arena.FLOOR.get_image()
	big.decompress()
	var bright_at := func(at: Vector3) -> float:
		return big.get_pixelv(Vector2i((Vector2(at.x, at.z) / half / 2.0 + Vector2(0.5, 0.5)) * big.get_width())).get_luminance()
	var lanes: Array = arena.find_children("*", "MeshInstance3D", false, false).filter(func(m: MeshInstance3D) -> bool: return m.material_override == arena._lanes)
	var ends: PackedVector3Array = lanes[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var in_channel := lanes.size() == 1 and ends.size() == walls.size() * 6
	for k in range(0, ends.size(), 6):
		var from := (ends[k] + ends[k + 5]) / 2.0
		var to := (ends[k + 1] + ends[k + 2]) / 2.0
		var side := (to - from).normalized().cross(Vector3.UP) * 0.27
		in_channel = in_channel and from.length() > main._host.core().radius and absf(beyond.call(to) + 1.1) < 0.01
		for f in 20:
			var at := from.lerp(to, 0.1 + f * 0.04) # behind the ring of glass, before the border
			if at.length() > 10.2:
				in_channel = in_channel and bright_at.call(at) < 0.12 and bright_at.call(at + side) > 0.15 and bright_at.call(at - side) > 0.15
	check("light runs into the middle in the channels that are painted for it", in_channel)

	# Four sides have a sign, each another one, in the floor and above the wall.
	var signs := {}
	var plain := 0
	for i in walls.size():
		var out := Vector3(walls[i].out.x, 0, walls[i].out.y)
		var sum_here := 0.0
		for f in 400:
			sum_here += bright_at.call(out * 13.6 + Vector3(f % 20 - 9.5, 0, f / 20 - 9.5) * 0.25) / 400.0
		var crest: Array = arena._walls[i].get_children().filter(func(m: Node) -> bool: return m is MeshInstance3D and m.material_override == arena._crowd)
		if crest.size() == 1 and sum_here > 0.20:
			signs[crest[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()] = out.round()
		elif crest.is_empty() and sum_here < 0.17:
			plain += 1
	check("four sides have a sign of their own, in the floor and on the wall (%s), four have none" % [signs.values()], signs.size() == 4 and plain == walls.size() - 4)

	# Run from the start to the wall behind you.
	main.camera.yaw = PI
	_stick = Vector2(0, -1)
	await wait(360)
	_stick = Vector2.ZERO
	check("you can run to a wall 18.5 m from the middle, no further (%.1f)" % -me().position.z, half == Vector2(18.5, 18.5) and absf(-me().position.z - (half.y - me().radius)) < 0.01)
	var count := arena.find_children("*", "", true, false).size()
	main.start_match()
	await wait(2)
	check("a new match does not build it a second time", arena.find_children("*", "", true, false).size() == count)


func _fighter(slot: int, team: int, at: Vector3, combo := 0, state := "free") -> Dictionary:
	return {"slot": slot, "team": team, "position": at, "combo_hits": combo, "state": state}


func _hit(attacker: int, defender: int, blocked := false) -> Dictionary:
	return {"attacker": attacker, "defender": defender, "blocked": blocked}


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


## With several enemies the counter shows your longest combo, not the last one in the list.
func _combo_counter() -> void:
	var hud := Hud.new()
	hud.size = Vector2(960, 540)
	hud.to_screen = func(p: Vector3) -> Vector2: return Vector2(400.0 + p.x, 200.0)
	hud.fighters = [_fighter(0, 0, Vector3.ZERO), _fighter(1, 1, Vector3.ZERO, 5), _fighter(2, 1, Vector3.RIGHT, 1)]
	for f: Dictionary in hud.fighters:
		f.merge({"name": "x", "prev_position": f.position, "combo_damage": f.combo_hits * 100, "health": 1.0, "armor": 1.0, "stamina": 1.0, "cooldowns": [0, 0, 0, 0], "empowered": [0, 0, 0, 0]})
	root.add_child(hud)
	hud.add_event({"kind": "hit", "counter": false, "combo_end": true, "attacker": 1, "defender": 0})
	await process_frame
	await process_frame
	check("a stray hit on a second enemy leaves the counter on your combo (%d hits, %d damage)" % [hud._combo.hits, hud._combo.damage], hud._combo.hits == 5 and hud._combo.damage == 500)
	check("an enemy ending their combo on you is not shown as yours", not hud._combo.end)
	hud.fighters[0].combo_target = 1
	hud.add_event({"kind": "hit", "counter": false, "combo_end": false, "attacker": 0, "defender": 2})
	await process_frame
	check("a swing that also hits somebody else leaves the large bar on your combo", hud._rival == 1)
	hud.queue_free()


## Bars make room for each other, and what a combo took stays pale until it is over.
func _bar_rules() -> void:
	var bars := Bars.new()
	var head := Rect2(Vector2(300, 200), Bars.SMALL)
	var counter := Rect2(330, 205, 62, 30)
	var wanted := {}
	for slot in 9:
		wanted[slot] = head
	var at := {}
	for i in 30:
		at = bars.make_room(wanted, [counter], Rect2(0, 0, 960, 540), 1.0 / 60.0)
	var furthest := 0.0
	for slot: int in at:
		furthest = maxf(furthest, at[slot].position.distance_to(head.position))
	check("nine bars above one spot: %d cover each other or the combo counter, the furthest is %d points away" % [_covered(at, [counter]), furthest], _covered(at, [counter]) == 0 and furthest < 100.0)
	for i in 90:
		at = bars.make_room({0: head}, [], Rect2(0, 0, 960, 540), 1.0 / 60.0)
	check("alone again, a bar comes back to its head", at[0].position.distance_to(head.position) <= 1.0)

	var pale := func(state: String, combo: int, seconds: float) -> float:
		for i in roundi(seconds * 60.0):
			bars.remember([{"slot": 1, "health": 0.4, "armor": 0.0, "combo_hits": combo, "state": state}], 1.0 / 60.0)
		return bars._lost[1].health
	bars.remember([{"slot": 1, "health": 1.0, "armor": 0.0, "combo_hits": 0, "state": "free"}], 0.0)
	var during: float = pale.call("hit_stun", 3, 3.0)
	var just_after: float = pale.call("free", 0, 0.2)
	var later: float = pale.call("free", 0, 1.5)
	check("what a combo took stays pale while it lasts (%.1f) and goes afterwards (%.1f, then %.1f)" % [during, just_after, later], during == 1.0 and just_after == 1.0 and is_equal_approx(later, 0.4))


## Two enemies side by side at every place of the screen, both with a word and one in a combo.
func _hud_everywhere() -> void:
	var hud := Hud.new()
	hud.size = Vector2(960, 540)
	hud.status = "Bots 9   Your health unlocked   Theirs unlocked   Cooldowns instant   Combo follow off\nCamera 16.0 m, 30 deg   Mouse 100%   Caught by 100 attacks, 100 from off screen"
	var heads := [Vector2(480, 300), Vector2.ZERO, Vector2.ZERO]
	hud.to_screen = func(p: Vector3) -> Vector2: return heads[roundi(p.x)] + Vector2(0.0, (2.15 - p.y) * 45.0)
	for slot in 3:
		var f := _fighter(slot, mini(slot, 1), Vector3(slot, 0, 0), 14 if slot == 1 else 0)
		f.merge({"name": "x", "prev_position": f.position, "combo_damage": 1234, "health": 0.5, "armor": 0.3, "stamina": 1.0, "cooldowns": [0, 300, 0, 0], "empowered": [0, 0, 0, 0]})
		hud.fighters.append(f)
	root.add_child(hud)
	hud.set_process(false) # nothing gets older
	hud.add_event({"kind": "hit", "counter": true, "combo_end": true, "attacker": 0, "defender": 1})
	hud.add_event({"kind": "note", "note": "Perfect dodge", "slot": 2})
	hud._delta = 1.0 / 60.0
	var places := 0
	var covered: Array[Vector2] = []
	var outside: Array[Vector2] = []
	for y in range(8, 540, 28):
		for x in range(10, 960, 47):
			heads[1] = Vector2(x, y)
			heads[2] = Vector2(x + 36, y + 6)
			hud.queue_redraw()
			await process_frame
			var all := {}
			for box: Rect2 in hud._placed.values() + hud._words + ([hud._combo.box] if hud._combo_shows() else []):
				all[all.size()] = box
			places += 1
			if _covered(all, hud._panels(true)) > 0:
				covered.append(heads[1])
			if all.values().any(func(b: Rect2) -> bool: return not Rect2(0, 0, 960, 540).encloses(b)):
				outside.append(heads[1])
	check("bars, words, arrows and the combo counter at %d places of the screen: %d times something is covered, %d times it leaves the screen %s" % [places, covered.size(), outside.size(), (covered + outside).slice(0, 4)], covered.is_empty() and outside.is_empty())
	hud.queue_free()


## How many pairs of these cover each other, or one of `fixed`, by more than a point (they are drawn on whole ones).
func _covered(at: Dictionary, fixed: Array = []) -> int:
	var count := 0
	var all: Array = at.values()
	for i in all.size():
		for other: Rect2 in all.slice(i + 1) + fixed:
			var over: Vector2 = all[i].intersection(other).size
			if over.x > 1.0 and over.y > 1.0:
				count += 1
	return count


## Whose large bar is up in the corner: the one you hit last. Somebody else who hits you has to wait.
func _rival_rules() -> void:
	var hud := Hud.new()
	hud.to_screen = func(_p: Vector3) -> Vector2: return Vector2.ZERO
	hud.fighters = [{}, {}, {}]
	hud._bars = Bars.new()
	var blow := func(attacker: int, defender: int, seconds_later: float) -> int:
		hud._rival_age += seconds_later
		hud.add_event({"kind": "hit", "counter": false, "combo_end": false, "attacker": attacker, "defender": defender})
		return hud._rival
	var seen := [blow.call(0, 1, 0.0), blow.call(2, 0, 0.5), blow.call(2, 0, 2.0), blow.call(0, 1, 0.1), blow.call(1, 2, 9.0)]
	check("the large bar shows who you hit, then who hits you if you hit nobody for 2 s %s" % [seen], seen == [1, 1, 2, 1, 1])
	hud.free()


## Presses buttons and returns the most pieces of each kind that were in the air at once over the next ticks.
func _pieces_after(buttons: Array, ticks := 24) -> Array[int]:
	var most: Array[int] = []
	most.resize(Effects.Kind.size())
	for button: int in buttons:
		_press = button
		for i in ticks:
			await physics_frame
			for kind: int in Effects.Kind.values():
				most[kind] = maxi(most[kind], main._effects.count(kind))
	return most


## A blade leaves a line, a fist a star, a guard a hexagon; afterwards nothing stays behind.
func _effect_checks() -> void:
	const K := Effects.Kind
	var usual: PackedStringArray = main.robots.duplicate()
	for case: Array in [["striker", "Stand", LIGHT, K.CUT, [K.RAY, K.SHIELD]], ["striker", "Guard", LIGHT, K.SHIELD, [K.RAY, K.CUT]],
			["vex", "Stand", LIGHT, K.RAY, [K.CUT, K.SHIELD]], ["vex", "Stand", SKILL_R, K.CUT, [K.RAY, K.SHIELD]]]:
		main.robots = PackedStringArray([case[0], "striker"])
		main.start_match()
		main.set_bot_mode(case[1])
		await walk_up_to_foe(1.7)
		var most := await _pieces_after([case[2]])
		await wait(70)
		var left := 0
		for kind: int in K.values():
			left += main._effects.count(kind)
		check("%s, button %d, enemy: %s: a %s and sparks, nothing else that means something, %d pieces left later" % [case[0], case[2], case[1], K.find_key(case[3]), left],
			most[case[3]] > 0 and most[K.SPARK] > 0 and most[case[4][0]] + most[case[4][1]] == 0 and left == 0)

	# The flying blade: where the rules have it, as wide, and the enemy's looks different.
	main.robots = PackedStringArray(["striker", "striker"])
	main.start_match()
	main.set_bot_mode("Stand")
	await wait(10)
	_press = SKILL_R
	var flying: Array = []
	for i in 40:
		await physics_frame
		flying = main._host.projectiles()
		if not flying.is_empty():
			break
	check("R sends one blade", flying.size() == 1)
	if flying.size() == 1:
		var fx: Node3D = main._effects
		fx.show_projectiles(flying, 1.0, 0)
		var mine: Mesh = fx._waves[0].mesh
		var off: float = fx._waves[0].position.distance_to(flying[0].position)
		var ahead: float = fx._waves[0].basis.z.normalized().dot(flying[0].velocity.normalized())
		fx.show_projectiles(flying, 1.0, 1)
		check("the blade is drawn where the rules have it (%.2f m off), points the way it flies, and an enemy's is another one" % off,
			off < 0.01 and ahead > 0.99 and fx._waves[0].visible and fx._waves[0].mesh != mine)
		fx.show_projectiles([], 1.0, 0)
		check("and gone with it", not fx._waves[0].visible and not fx._lights[0].visible)

	# Breaking out: the ring is as wide as the push.
	main.start_match()
	main.set_bot_mode("Escape (burst / tech)")
	await walk_up_to_foe(1.7)
	var ring := 0.0
	var fell := 0.0
	main._views[0]._fall_yaw = main.fighters[0].facing + 2.0 # as if somebody else had hit you before
	for i in 100:
		if i % 18 == 0:
			_press = LIGHT
		await physics_frame
		for p: Effects.Piece in main._effects._pieces:
			if p.kind == K.RING:
				ring = p.way.y
		if main.fighters[0].state == "knockdown":
			var there: Vector3 = main.fighters[1].position - main.fighters[0].position
			fell = 180.0 - rad_to_deg(absf(angle_difference(main._views[0]._fall_yaw, atan2(there.x, there.z))))
	check("breaking out opens a ring as wide as it pushes (%.1f m)" % ring, is_equal_approx(ring, 3.0))
	check("whoever was hitting them is knocked down and falls away from them (%d degrees)" % fell, fell > 175.0)
	main._effects.add_note({"note": "Floor bounce", "position": Vector3.ZERO}, Effects.BLOCK)
	main.start_match()
	check("a new match starts with a clean floor", main._effects.count(K.CRACK) == 0)
	main.robots = usual
	main.start_match()


## Nine enemies close in: every one has a bar or an arrow, and none covers another.
## Knocked down by an enemy who stays next to you: Shift rolls you away, for nothing.
func _floor_roll_checks() -> void:
	var usual: PackedStringArray = main.robots
	for robot: String in ["striker", "vex"]:
		main.robots = PackedStringArray([robot, "striker"])
		main.start_match()
		main.set_bot_mode("Stand")
		await walk_up_to_foe(1.5)
		for button: int in [LIGHT, LIGHT, HEAVY]:
			main._host.set_input(1, Vector2.ZERO, yaw_to(foe()) + PI, button)
			await wait(14)
		for i in 60:
			if me().state == "knockdown":
				break
			await physics_frame
		var down: bool = me().state == "knockdown"
		await wait(20)
		var stamina: float = me().stamina
		var from := distance()
		_press = DODGE
		var clips := {}
		var hittable := 0
		for i in 45:
			await physics_frame
			if me().state == "floor_roll":
				clips[main._views[0].clip] = true
				hittable += 0 if me().invulnerable else 1
		check("%s: knocked down, Shift rolls you from %.1f to %.1f m away from the enemy (drawn as %s), costs nothing, and only the last %d ticks can be hit" % [robot, from, distance(), clips.keys(), hittable],
			down and distance() > from + 3.5 and me().stamina >= stamina and clips.keys() == ["floor_roll"] and me().state == "free" and hittable > 0 and hittable < 10)
	main.robots = usual
	main.start_match()


func _crowd_checks() -> void:
	var usual: PackedStringArray = main.robots.duplicate()
	main.robots = PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"])
	main.start_match()
	main.set_bot_mode("Fight back")
	var usual_distance: float = main.camera.distance
	main.camera.distance = 14.0 # as far as the wheel goes: there the heads are closest together
	await wait(60)
	var placed: Dictionary
	var pictures := 0
	var bad := 0
	var would_be := 0
	var complete := true
	for i in 300:
		await process_frame
		placed = main._hud._placed
		pictures += 1
		bad += 1 if _covered(placed) > 0 else 0
		var heads := {}
		for f: Dictionary in main.fighters.slice(1):
			heads[f.slot] = Rect2(main.camera.to_screen(f.position + Vector3.UP * 2.15) - Vector2(Bars.SMALL.x / 2.0, 11.0), Bars.SMALL)
		would_be += 1 if _covered(heads) > 0 else 0
		complete = complete and placed.size() == 9 and not placed.has(0)
	check("ten fighters: all nine others have a bar or an arrow, you have none above your head", complete)
	check("their bars and arrows cover each other in %d of %d pictures, right above the heads it would be %d" % [bad, pictures, would_be], bad < pictures / 20 and would_be > pictures / 3)
	main.camera.distance = usual_distance
	main.robots = usual
	main.start_match()


## Aim for the first hit, then look somewhere else for the rest of it. T off: every attack goes where you look, and the
## hits are wide enough for an aim that is roughly right.
func _juggle_checks() -> void:
	for route: Array in [["L L Q L L L", [LIGHT, LIGHT, SKILL_Q, LIGHT, LIGHT, LIGHT], 6], ["L L Q Shift L E R", [LIGHT, LIGHT, SKILL_Q, DODGE, LIGHT, SKILL_E, SKILL_R], 8]]:
		for degrees: float in [-90.0, 90.0, 180.0]:
			var without := await _route(route[1], degrees, false)
			var with := await _route(route[1], degrees, true)
			check("%s, view %d degrees off: %d hits with T off, all %d with it on" % [route[0], degrees, without, with], without < route[2] and with >= route[2])
	for route: Array in [["striker", "L L L L", [LIGHT, LIGHT, LIGHT, LIGHT], 4], ["striker", "L L Q L L L L", [LIGHT, LIGHT, SKILL_Q, LIGHT, LIGHT, LIGHT, LIGHT], 7], ["striker", "L L Q Shift L E R", [LIGHT, LIGHT, SKILL_Q, DODGE, LIGHT, SKILL_E, HEAVY], 8], ["vex", "L L L R", [LIGHT, LIGHT, LIGHT, HEAVY], 4], ["vex", "L L R, R skill", [LIGHT, LIGHT, HEAVY, SKILL_R], 4],
			["vex", "L R, Q, R skill, L L R", [LIGHT, HEAVY, SKILL_Q, SKILL_R, LIGHT, LIGHT, HEAVY], 7], ["vex", "E, L L R, R skill, L L L R", [SKILL_E, LIGHT, LIGHT, HEAVY, SKILL_R, LIGHT, LIGHT, LIGHT, HEAVY], 10]]:
		if main.robots[0] != route[0]:
			main.robots[0] = route[0]
			main.start_match()
			await wait(20)
		for degrees: float in [-30.0, 30.0]:
			var own := await _route(route[2], degrees, false, 15)
			check("%s %s with your own aim, a quarter second late and %d degrees past them: %d of %d hits" % [route[0], route[1], degrees, own, route[3]], own >= route[3])


## Plays a route on a standing dummy; returns the longest combo. With `late` the mouse goes with the enemy all the time,
## that many ticks late and `degrees` past them.
func _route(buttons: Array, degrees: float, follow: bool, late := 0) -> int:
	main._host.reset()
	main._begin()
	main.set_bot_mode("Stand")
	if main.combo_follow != follow:
		_key(KEY_T, true)
		_key(KEY_T, false)
	await walk_up_to_foe(1.7)
	var longest := 0
	var seen: Array[float] = []
	var aim := func() -> void:
		seen.append(yaw_to(foe()))
		main.camera.yaw = seen[maxi(0, seen.size() - 1 - late)] + deg_to_rad(degrees)
	for button: int in buttons:
		var last: String = me().move
		for i in 45:
			if i % 3 == 0 and (longest > 0 or me().move == ""): # the first one not twice, or L R would become L L
				_press = button
			if late > 0:
				aim.call()
			await physics_frame
			if longest == 0 and foe().combo_hits > 0:
				longest = 1
				if late == 0:
					aim.call()
			if longest > 0 and ((me().move != last and me().move != "") or (button == DODGE and me().state == "pursuit")):
				break
		longest = maxi(longest, foe().combo_hits)
		if follow and button == SKILL_E:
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
	main.start_match()
	main.set_bot_mode("Stand")
	await wait(20)
	var seen := [] # move, glow and empowered keys before Q, after it, and in Q again
	for again in 3:
		seen.append([me().move, me().glow, Array(me().empowered)])
		_press = SKILL_Q
		await wait(12)
	seen.append([me().move, me().glow, Array(me().empowered)])
	check("Q lights the glow, Q again is the stab and puts it out %s" % [seen],
		seen[0] == ["", 0, [0, 0, 0, 0]] and seen[1][0] == "v_phase" and seen[1][1] > 200 and seen[1][2] == [1, 1, 1, 1]
		and seen[2][0] == "v_stab" and seen[2].slice(1) == [0, [0, 0, 0, 0]] and seen[3][0] == "v_stab")

	# E after another skill: twice the palm, both bars lose the same, and the second blow comes out of their back.
	const K := Effects.Kind
	main.start_match()
	main.set_bot_mode("Stand")
	await walk_up_to_foe(1.7)
	await _pieces_after([SKILL_R], 26)
	var bars := func() -> Vector2: return Vector2(foe().health, foe().armor) * Vector2(1550.0, 900.0) # Striker's
	var full: Vector2 = bars.call()
	_press = SKILL_E
	var out := [] # tick and how far behind the middle of him
	var pushed := ""
	for i in 40:
		await physics_frame
		pushed = me().move if me().move else pushed
		for p: Effects.Piece in main._effects._pieces:
			if p.kind == K.PULSE and out.is_empty():
				var away: Vector3 = (foe().position - me().position) * Vector3(1, 0, 1)
				out = [me().frame, (p.at - foe().position).dot(away.normalized())]
	var lost: Vector2 = full - bars.call()
	check("E while her hair glows takes %.0f of his health and %.0f of his armor, and its second blow comes out of his back %s" % [lost.x, lost.y, out],
		pushed == "v_inner" and lost.x > 100.0 and absf(lost.x - lost.y) < 1.5 and out.size() == 2 and out[0] >= 13 and out[1] > 0.3)

	# R after another skill: two cuts, and the word stays over him and sparks fly from his knees as long as his legs are slow.
	main.start_match()
	main.set_bot_mode("Stand")
	await walk_up_to_foe(1.7)
	await _pieces_after([SKILL_E], 26)
	_press = SKILL_R
	await wait(6)
	var cut: String = me().move
	var slow := [0, 0] # ticks with slow legs, and those of them without the word
	var after := -1 # ticks the word stays when they are well again
	var knees := 0
	for i in 260:
		await physics_frame
		var word: bool = main._hud._notes.any(func(n: Dictionary) -> bool: return n.text == "Slowed" and n.slot == foe().slot)
		if foe().slowed > 0:
			slow[0] += 1
			slow[1] += int(not word)
			for p: Effects.Piece in main._effects._pieces:
				knees += int(p.kind == K.SPARK and p.age < 0.02 and absf(p.at.y - foe().position.y - Effects.KNEE) < 0.15)
		elif slow[0] > 0 and word:
			after = i
	check("R while her hair glows slows his legs for %d ticks, %d of them without the word over him, with %d sparks from his knees, and then the word goes" % [slow[0], slow[1], knees],
		cut == "v_cross" and slow[0] >= 120 and slow[1] <= 2 and knees >= 30 and after > 0 and after < 255)

	# F after another skill: his arms are jammed. The word stays over him and sparks fly from his shoulders as long.
	main.start_match()
	main.set_bot_mode("Stand")
	await walk_up_to_foe(1.7)
	await _pieces_after([SKILL_E], 26)
	_press = SKILL_F
	await wait(6)
	cut = me().move
	var long: int = me().overdrive
	var jam := [0, 0]
	after = -1
	var shoulders := 0
	for i in 320:
		await physics_frame
		var word: bool = main._hud._notes.any(func(n: Dictionary) -> bool: return n.text == "Jammed" and n.slot == foe().slot)
		if foe().jammed > 0:
			jam[0] += 1
			jam[1] += int(not word)
			for p: Effects.Piece in main._effects._pieces:
				shoulders += int(p.kind == K.SPARK and p.age < 0.02 and absf(p.at.y - foe().position.y - Effects.SHOULDER.y * foe().height) < 0.15)
		elif jam[0] > 0 and word:
			after = i
	check("F while her hair glows jams his arms for %d ticks, %d of them without the word over him, with %d sparks from his shoulders, then the word goes; her Overdrive lasts %d ticks" % [jam[0], jam[1], shoulders, long],
		cut == "v_jam" and jam[0] >= 180 and jam[1] <= 2 and shoulders >= 30 and after > 0 and after < 315 and long > 580)

	await _thrown_body()
	main.robots[0] = "striker"
	main.start_match()


## F again throws them so hard that their body knocks down one of their team who stands 5 m behind them.
func _thrown_body() -> void:
	const K := Effects.Kind
	var usual: PackedStringArray = main.robots.duplicate()
	main.robots = PackedStringArray(["vex", "striker", "striker", "striker", "striker"])
	main.start_match()
	main.set_bot_mode("Stand")
	await wait(20)
	var line: Vector3 = (foe().position - main.fighters[4].position).normalized()
	_stick = Vector2(0, -1)
	for i in 300:
		var way: Vector3 = foe().position + line * 1.5 - me().position
		main.camera.yaw = atan2(way.x, way.z)
		if way.length() < 0.15:
			break
		await physics_frame
	_stick = Vector2.ZERO
	main.camera.yaw = yaw_to(foe())
	await wait(12)
	_press = SKILL_F
	await wait(45)
	main.camera.yaw = yaw_to(foe())
	var from: Vector3 = foe().position
	_press = SKILL_F
	var down := {} # slot -> tick
	var streaks := 0
	var stars := 0
	var falls := 180.0 # degrees between where his feet point and where the body came from
	for i in 70:
		await physics_frame
		for f: Dictionary in main.fighters:
			if f.state in ["launched", "knockdown"] and not down.has(f.slot):
				down[f.slot] = i
				if f.slot == 4:
					falls = rad_to_deg(absf(angle_difference(main._views[4]._fall_yaw, atan2(line.x, line.z))))
		for p: Effects.Piece in main._effects._pieces:
			if p.age < 0.02:
				streaks += int(p.kind == K.CUT)
				stars += int(p.kind == K.RAY and (p.at - main.fighters[4].position).length() < 2.2)
	var far: float = foe().position.distance_to(from)
	check("F again throws him %.1f m, past streaks (%d), and his body knocks down the one behind him %s, with a star (%d), who falls away from it (%d degrees off)" % [far, streaks, down, stars, falls],
		far > 5.0 and down.size() == 2 and down.has(4) and down[4] > down[1] and streaks >= 20 and stars >= 6 and falls < 20.0)
	main.robots = usual
	main.start_match()


## Three bots attack a player who stands still.
func _fight() -> void:
	main._host.reset()
	main._begin()
	main.set_bot_mode("Fight back")
	var widest := 0.0
	var skills := {}
	var moves := {}
	for robot: String in ["striker", "vex"]:
		for m: Dictionary in main._host.move_list(robot).moves:
			moves[m.id] = m.skill
	for i in 1200:
		await physics_frame
		widest = maxf(widest, main.camera.pulled_back)
		for f: Dictionary in main.fighters.slice(1):
			if moves.get(f.move, false):
				skills[f.move] = true
		if i in [70, 130, 260]:
			await shot("3_fight_%d" % i)
	check("the bots attack (caught %d times, %d unseen)" % [main.surprises.caught, main.surprises.unseen], main.surprises.caught > 0)
	check("they use their skills: %s" % ", ".join(skills.keys()), skills.size() >= 4)
	check("three bots close in make the camera ease back (%.1f m)" % widest, widest > 1.0)
