extends SceneTree
## Plays some presses in the real game and saves what it looks like as one sheet of pictures.
##   godot --path godot --fixed-fps 60 -s res://tests/look.gd -- "lmb lmb q"
##
## Presses: lmb rmb q e r f shift space ctrl. `q*20` holds for 20 ticks, a number alone waits that many.
## Without a wait, the next press comes 12 ticks later (the rules keep it until the move allows it).
## After the presses:
##   --robot=vex      who plays (default striker)
##   --enemy=vex      who gets hit (default striker); several: --enemy=striker,vex
##   --beside=60      the enemy stands this many degrees to the left of where you aim (minus = right)
##   --off=90         after the first hit you look this many degrees past the enemy
##   --follow         combos follow the enemy, as after T
##   --front          seen from the front, as with the V key
##   --far            nobody in reach, to see a move that misses
##   --row            one of their team stands 5 m behind the enemy
##   --foe            pictures of the enemy you hit, as you see him
##   --hurt           the same from behind him: what it looks like when it happens to you
##   --bots=Guard     what the enemy does (default Stand); breaking out is "--bots=Escape (burst / tech)"
##   --arena=orbit    where: a file in assets/arenas (default orbit)
##   --go=w           holds a direction as well: w a s d (dashes, running)
##   --every=2        ticks between two pictures (default 3)
##   --out=C:/x.png   where to save (default target/look/<presses>.png)
## Needs a screen, so not --headless; its window stays outside of it.

const BUTTONS := {"lmb": 1 << 0, "rmb": 1 << 1, "space": 1 << 2, "shift": 1 << 3, "ctrl": 1 << 4, "q": 1 << 5, "e": 1 << 6, "r": 1 << 7, "f": 1 << 8}
const GAP := 12
const REACH := 1.5 # metres to the enemy at the first press
const COLUMNS := 6
const PICTURE := Vector2i(300, 300)
const LONGEST := 360 # ticks

var main: Node
var _presses: Array[Vector3i] = [] # button bits, first tick, last tick
var _stick := Vector2.ZERO
var _clock := -1 # ticks since the first press, -1 before it
var _end := 0 # a wait at the end goes on this long


func _initialize() -> void:
	var options := {"robot": "striker", "every": "3"}
	var words := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			options[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			words += a.to_lower() + " "
	if not _read_presses(words):
		quit(2)
		return
	if not options.has("out"):
		var file: String = words.strip_edges().replace("*", "x").replace(" ", "_") + ("_front" if options.has("front") else "") + ("_foe" if options.has("foe") else "") + ("_row" if options.has("row") else "") + ("_hurt" if options.has("hurt") else "") + ("_beside" + options.beside if options.has("beside") else "") + ("_off" + options.off if options.has("off") else "")
		options.out = ProjectSettings.globalize_path("res://").path_join("../target/look/%s_%s.png" % [options.robot, file]).simplify_path()
	root.position = Vector2i(-6000, -6000)
	main = load("res://main_3d.tscn").instantiate()
	main.robots = PackedStringArray([options.robot]) + options.get("enemy", "striker" + ",striker".repeat(3 if options.has("row") else 0)).split(",")
	main.bot_mode = options.get("bots", "Stand")
	main.arena = options.get("arena", main.arena)
	main.scripted_input = _input_for
	main.combo_follow = options.has("follow")
	root.add_child(main)
	_run.call_deferred(options)


func _read_presses(words: String) -> bool:
	var at := 0
	for word in words.split(" ", false):
		if word.is_valid_int():
			at += int(word) - (0 if _presses.is_empty() else GAP)
			continue
		var button := word.get_slice("*", 0)
		if not BUTTONS.has(button):
			printerr("Unknown press '%s'. Use: %s" % [word, " ".join(BUTTONS.keys())])
			return false
		var ticks := int(word.get_slice("*", 1)) if "*" in word else 1
		_presses.append(Vector3i(BUTTONS[button], at, at + ticks - 1))
		at += ticks - 1 + GAP
	_end = at
	if _presses.is_empty():
		printerr("Say what to press, for example: -- \"lmb lmb q\"")
	return not _presses.is_empty()


func _input_for(_tick: int) -> Array:
	var buttons := 0
	if _clock >= 0:
		for p in _presses:
			if _clock >= p.y and _clock <= p.z:
				buttons |= p.x
		_clock += 1
	return [main.camera.to_world(_stick), main.camera.yaw, buttons]


func _towards_foe() -> Vector3:
	var way: Vector3 = main.fighters[1].position - main.fighters[0].position
	main.camera.yaw = atan2(way.x, way.z)
	return way


func _run(options: Dictionary) -> void:
	if main.fighters.is_empty():
		quit(1)
		return
	if options.has("front"):
		var key := InputEventKey.new()
		key.physical_keycode = KEY_V
		key.pressed = true
		Input.parse_input_event(key)
	_stick = Vector2(0, -1)
	if options.has("row"): # to the spot from which the enemy hides the other one
		var line: Vector3 = (main.fighters[1].position - main.fighters[4].position).normalized()
		while true:
			var way: Vector3 = main.fighters[1].position + line * REACH - main.fighters[0].position
			if way.length() < 0.15:
				break
			main.camera.yaw = atan2(way.x, way.z)
			await physics_frame
	while not options.has("far") and _towards_foe().length() > REACH:
		await physics_frame
	_stick = Vector2.ZERO
	for i in 30:
		_towards_foe()
		await physics_frame
	if options.has("beside"):
		main.camera.yaw -= deg_to_rad(float(options.beside))
		await create_timer(0.3).timeout

	var looks_away := options.has("off")
	if options.has("go"):
		_stick = {"w": Vector2(0, -1), "a": Vector2(-1, 0), "s": Vector2(0, 1), "d": Vector2(1, 0)}[options.go]
	var shown := 1 if options.has("foe") or options.has("hurt") else 0
	var eyes: Camera3D = main.camera
	if options.has("hurt"):
		eyes = main.camera.duplicate()
		eyes.from_front = options.has("front")
		main.add_child(eyes)
		eyes.make_current()
		eyes.yaw = main.fighters[1].facing
		eyes.jump_to(main.fighters[1].position)
	_clock = 0
	var pictures: Array[Image] = []
	var every := maxi(int(options.every), 1)
	var idle := 0
	while _clock < LONGEST and (idle < 12 or _clock < _end):
		await process_frame
		if options.has("hurt"):
			eyes.follow(main.fighters[1].position, [] as Array[Vector3], 1.0 / 60.0)
		await RenderingServer.frame_post_draw
		var me: Dictionary = main.fighters[0]
		if looks_away and main.fighters[1].combo_hits > 0:
			looks_away = false
			_towards_foe()
			main.camera.yaw += deg_to_rad(float(options.off))
		var resting := func(f: Dictionary) -> bool: return f.state in ["free", "guard"] and f.grounded
		idle = idle + 1 if resting.call(me) and resting.call(main.fighters[shown]) and _clock > _presses[-1].z else 0
		if main.ticks % every:
			continue
		var middle: Vector2 = eyes.unproject_position(main.fighters[shown].position + Vector3.UP)
		var screen := root.get_texture().get_image()
		screen.convert(Image.FORMAT_RGB8)
		var corner := (Vector2i(middle) - PICTURE / 2).clamp(Vector2i.ZERO, screen.get_size() - PICTURE)
		pictures.append(screen.get_region(Rect2i(corner, PICTURE)))
		var what: String = "%s %d" % [me.move, me.frame] if me.move else str(me.state)
		print("picture %d: tick %d, %s, enemy %s" % [pictures.size(), _clock, what, main.fighters[1].state])

	var sheet := Image.create_empty(COLUMNS * PICTURE.x, ceili(pictures.size() / float(COLUMNS)) * PICTURE.y, false, Image.FORMAT_RGB8)
	for i in pictures.size():
		sheet.blit_rect(pictures[i], Rect2i(Vector2i.ZERO, PICTURE), Vector2i(i % COLUMNS, i / COLUMNS) * PICTURE)
	DirAccess.make_dir_recursive_absolute(options.out.get_base_dir())
	var saved := sheet.save_png(options.out)
	print("saved " + options.out if saved == OK else "could not save " + options.out)
	quit(0 if saved == OK else 1)
