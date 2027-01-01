extends SceneTree
## How many pictures a second with ten fighters on screen. Takes about a minute; close other games first.
##   godot --path godot -s res://tests/speed.gd                 -- step_yard   (only the game, in this stage)
##
## "figures" is the drawing alone, all ten dodging and attacking without a pause, some of them in Overdrive.
## "game" is the real one with rules, arena and HUD: you against nine bots that fight back.
## Compare only numbers from the same PC and the same line. Needs a screen, so not --headless; its window stays outside.

const FigureFighter := preload("res://scripts/figure_fighter.gd")
const WARM_UP := 1.5 # seconds
const SECONDS := 5.0
const FIGURES := [["striker", "striker"], ["striker", "vex"], ["vex", "vex"], ["vex", "vex", "overdrive"]]
const GAMES := [["striker", "striker"], ["striker", "vex"], ["vex", "vex"]]
const PRESSES := [1 << 0, 1 << 0, 1 << 5, 1 << 3, 1 << 6, 1 << 1, 1 << 7, 1 << 8] # LMB LMB Q Shift E RMB R F

var _views: Array = []
var _tick := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.position = Vector2i(-6000, -6000)
	var stage := "".join(OS.get_cmdline_user_args())
	for mix: Array in FIGURES if stage.is_empty() else []:
		await _figures(mix)
	for mix: Array in GAMES:
		await _game(mix, stage)
	quit()


func _figures(mix: Array) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.look_at_from_position(Vector3(0, 6, 9), Vector3(0, 0.8, 0))
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, 30, 0)
	stage.add_child(sun)
	_views.clear()
	for i in 10:
		var f := {"robot": mix[i % 2], "state": "free", "move": "", "frame": 0, "startup": 5, "active": 20, "combo_hits": 0, "ticks": 0, "facing": i * 0.6, "grounded": true, "frozen": false,
			"overdrive": 300 if mix.size() > 2 else 0, "velocity": Vector3.ZERO, "position": Vector3.ZERO, "prev_position": Vector3.ZERO}
		var v := FigureFighter.new()
		stage.add_child(v)
		v.setup(f, Color.WHITE)
		v.position = Vector3((i % 5 - 2) * 1.8, 0, floorf(i / 5.0) * 2.0 - 1.0)
		_views.append([v, f, i * 3])
	physics_frame.connect(_next_tick)
	await _measure("figures", mix, func() -> void:
		for e: Array in _views:
			e[0].show_state(e[1], Engine.get_physics_interpolation_fraction(), 1.0))
	physics_frame.disconnect(_next_tick)
	stage.queue_free()
	await process_frame


func _next_tick() -> void:
	_tick += 1
	for e: Array in _views:
		var f: Dictionary = e[1]
		var t: int = (_tick + e[2]) % 60
		f.state = "dodge" if t < 23 else "attack" if t < 58 else "free"
		f.move = ("razor_spin" if f.robot == "striker" else "v_heel") if f.state == "attack" else ""
		f.frame = t - 22 if f.state == "attack" else 0
		f.velocity = Vector3(sin(f.facing), 0, cos(f.facing)) * (15.0 if f.state == "dodge" else 0.0)
		e[0].on_tick(f)


func _game(mix: Array, stage: String) -> void:
	var main: Node = load("res://main_3d.tscn").instantiate()
	if stage:
		main.arena = stage
	var robots := PackedStringArray()
	for i in 10:
		robots.append(mix[i % 2])
	main.robots = robots
	main.instant_cooldowns = true
	main.my_health_locked = true # nobody lies on the floor knocked out while it measures
	main.bot_health_locked = true
	main.scripted_input = func(tick: int) -> Array:
		return [Vector2.ZERO, tick * 0.02, PRESSES[(tick / 24) % PRESSES.size()] if tick % 24 < 2 else 0]
	root.add_child(main)
	await _measure("game", mix, func() -> void: pass)
	main.queue_free()
	await process_frame


func _measure(what: String, mix: Array, each_picture: Callable) -> void:
	var start := Time.get_ticks_usec()
	var last := start
	var took: Array[int] = []
	while last - start < (WARM_UP + SECONDS) * 1e6:
		await process_frame
		each_picture.call()
		var now := Time.get_ticks_usec()
		if now - start > WARM_UP * 1e6:
			took.append(now - last)
		last = now
	took.sort()
	var total := 0
	for t in took:
		total += t
	print("%-8s %-28s %4d pictures a second, 99 of 100 within %4.1f ms, slowest %4.1f ms" % [what, " + ".join(mix), roundi(took.size() * 1e6 / total), took[took.size() * 99 / 100] / 1000.0, took[-1] / 1000.0])
