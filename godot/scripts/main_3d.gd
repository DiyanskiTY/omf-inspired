extends Node3D
## 3D test (DECISIONS #53): one player against three bots, seen from the raised
## camera. Robots without a 3D figure yet are grey stand-ins.
##
## The rules run in Rust (`SimHost`, see rust/src/lib.rs). Each physics tick
## (60 Hz) this script hands over the local input, advances the match by one
## tick and passes the result to the views. Nothing here decides an outcome.

const FigureFighter := preload("res://scripts/figure_fighter.gd")
const GreyFighter := preload("res://scripts/grey_fighter.gd")
const SurpriseCount := preload("res://scripts/surprise_count.gd")

## Bits of `sim::Buttons`.
const LIGHT := 1 << 0
const HEAVY := 1 << 1
const JUMP := 1 << 2
const DODGE := 1 << 3
const GUARD := 1 << 4
const KEYS := {KEY_SPACE: JUMP, KEY_SHIFT: DODGE, KEY_CTRL: GUARD, KEY_C: GUARD, KEY_Q: 1 << 5, KEY_E: 1 << 6, KEY_R: 1 << 7, KEY_F: 1 << 8}
const MOUSE := {MOUSE_BUTTON_LEFT: LIGHT, MOUSE_BUTTON_RIGHT: HEAVY}

const LOCAL_SLOT := 0
const MOST_BOTS := 9 ## 5v5 is the largest match
const ROSTER := ["striker", "vex"] ## bots take turns, so the first one is a Vex
const HELP := "WASD move   Mouse turn and aim   LMB light   RMB heavy (hold = power)   Space jump   Shift dodge   Ctrl guard   Q E R F skills\nF2 bots: %s   1 to 9 how many (0 none)   L lock your health   B lock the bots' health\nF3 reset   F8 change fighter   P move list   N instant cooldowns   F11 fullscreen   Esc free the mouse   H hide help\nWheel distance   Up / Down tilt   - / + mouse speed   T combos follow the enemy   hold V see his face"

@export_range(0.0, 0.5) var shake_metres := 0.08
@export var robots: PackedStringArray = ["striker", "vex", "striker", "vex"]
@export var bot_mode := "Fight back"
## A file in assets/arenas; $Arena draws it.
@export var arena := "orbit"
## Skills are ready again at once, for trying them out.
@export var instant_cooldowns := false
## Hits land as always, but health and armor stay full. Unlocked, what a hit takes stays gone until a knockout.
@export var my_health_locked := false
@export var bot_health_locked := false
## Your attacks turn to the enemy you are comboing (a rule, see ComboFocus in crates/sim). Off: they go where you aim.
@export var combo_follow := false

## Tests set this to play scripted input: func(tick) -> [direction, aim_yaw, buttons].
var scripted_input: Callable

var fighters: Array = []
var ticks := 0
var surprises := SurpriseCount.new()

var _host: Node
## One per fighter, FigureFighter or GreyFighter: both show the same things.
var _views: Array[Node3D] = []
## Pressed since the last tick, so a very short tap counts.
var _pressed := 0
var _mouse_held := 0
var _shake := 0.0

@onready var camera: Camera3D = $Camera
@onready var _effects: Node3D = $Effects
@onready var _aim_line: Node3D = $AimLine
@onready var _hud: Control = $Hud/Panel
@onready var _move_list: Control = $Hud/MoveList


func _ready() -> void:
	get_window().title = "omf-inspired (3D test)"
	_hud.to_screen = camera.to_screen
	_hud.help = HELP
	_move_list.visibility_changed.connect(func() -> void: _hud.visible = not _move_list.visible)
	if not ClassDB.class_exists("SimHost"):
		_stop("The Rust part is not built yet.\nClose Godot, run  cargo build  in the folder  godot/rust , then open the project again.")
		return
	_host = ClassDB.instantiate("SimHost")
	add_child(_host)
	start_match()
	if not scripted_input.is_valid():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func start_match() -> void:
	var assets := ProjectSettings.globalize_path("res://").path_join("../assets").simplify_path()
	var problem: String = _host.start(assets, robots, arena)
	if not problem.is_empty():
		_stop(problem)
		return
	_host.set_dummy_mode(bot_mode)
	_host.set_instant_cooldowns(instant_cooldowns)
	_host.set_refill(false)
	_host.set_combo_follow(LOCAL_SLOT, combo_follow)
	_hud.dummy_mode = bot_mode
	$Arena.setup(_host.arena_half_extents())
	fighters = _host.fighters()
	_lock_health()
	for v in _views:
		v.queue_free()
	_views.clear()
	for f: Dictionary in fighters:
		var color: Color = View.ME if f.slot == LOCAL_SLOT else View.team_color(f, fighters[LOCAL_SLOT].team)
		var v: Node3D = FigureFighter.new() if FigureFighter.exists_for(f.robot) else GreyFighter.new()
		$Fighters.add_child(v)
		if v is FigureFighter:
			v.setup(f, color, 0 if f.team == fighters[LOCAL_SLOT].team else 1, f.slot == LOCAL_SLOT)
		else:
			v.setup(f, color)
		_views.append(v)
	_begin()


func set_bot_mode(mode: String) -> void:
	if _host.set_dummy_mode(mode):
		bot_mode = mode
		_hud.dummy_mode = mode


## A new match with this many bots, 0 to 9. Who you play and all switches stay.
func set_bot_count(count: int) -> void:
	var had := robots.size()
	robots.resize(clampi(count, 0, MOST_BOTS) + 1)
	for slot in range(had, robots.size()):
		robots[slot] = ROSTER[slot % ROSTER.size()]
	start_match()


func _lock_health() -> void:
	for f: Dictionary in fighters:
		_host.set_bars_locked(f.slot, my_health_locked if f.slot == LOCAL_SLOT else bot_health_locked)


func _stop(problem: String) -> void:
	push_error(problem)
	_hud.problem = problem
	set_physics_process(false)
	set_process(false)


func _begin() -> void:
	fighters = _host.fighters()
	_effects.clear()
	surprises = SurpriseCount.new()
	camera.yaw = fighters[LOCAL_SLOT].facing
	camera.jump_to(fighters[LOCAL_SLOT].position)


func _physics_process(_delta: float) -> void:
	var input: Array = scripted_input.call(ticks) if scripted_input.is_valid() else _read_devices()
	_pressed = 0
	_host.set_input(LOCAL_SLOT, input[0], input[1], input[2])
	_host.tick()
	ticks += 1
	fighters = _host.fighters()
	for i in _views.size():
		_views[i].on_tick(fighters[i])
	var hits: Array[Dictionary] = []
	for event: Dictionary in _host.take_events():
		_hud.add_event(event)
		if event.kind == "hit":
			hits.append(event)
			_show_hit(event)
		else:
			_effects.add_note(event, _effects.BLOCK if fighters[event.slot].team == fighters[LOCAL_SLOT].team else _effects.ENEMY_WAVE)
			if event.note == "Break out":
				_throw_from(event)
	_effects.on_tick(fighters)
	surprises.tick(LOCAL_SLOT, fighters, hits, func(f: Dictionary) -> bool: return camera.from_front or camera.is_position_in_frustum(f.position + Vector3.UP))


func _show_hit(event: Dictionary) -> void:
	var attacker := _views[event.attacker]
	if event.get("body", -1) >= 0: # not she herself, but whoever she threw
		var body: Dictionary = fighters[event.body]
		var on: Vector3 = (body.velocity * Vector3(1, 0, 1)).normalized()
		_effects.add_hit(event, on, true, body, fighters[event.defender])
		_feel_hit(event, body, on)
		return
	var way: Vector3 = attacker.cut_way() if attacker is FigureFighter else Vector3.ZERO
	var blunt: bool = attacker is FigureFighter and attacker.is_blunt()
	var apart: float = attacker.blades_apart() if attacker is FigureFighter else 0.0
	var cut := way
	if way.is_zero_approx() or apart > 0.0: # a fist, two blades or a flying one: straight on
		way = (fighters[event.defender].position - fighters[event.attacker].position).normalized()
		cut = way if blunt or apart > 0.0 else way.cross(Vector3.UP).normalized() # it flies flat and cuts from side to side
	_effects.add_hit(event, cut, blunt, fighters[event.attacker], fighters[event.defender], apart)
	_feel_hit(event, fighters[event.attacker], way)


## Whoever is hit flinches or falls away from `from`, the way the blow went.
func _feel_hit(event: Dictionary, from: Dictionary, way: Vector3) -> void:
	if _views[event.defender] is FigureFighter:
		_views[event.defender].feel_blow(from, fighters[event.defender], way)
	if not event.blocked:
		_views[event.defender].take_hit(from, fighters[event.defender])
	if LOCAL_SLOT in [event.attacker, event.defender]:
		_shake = minf(_shake + (0.25 if event.blocked else 0.9 if event.heavy else 0.45), 1.0)


## Whoever stood too close to somebody breaking out falls away from them.
func _throw_from(event: Dictionary) -> void:
	for i in _views.size():
		var near: bool = fighters[i].position.distance_to(event.position) < event.reach + 1.0
		if near and fighters[i].state == "launched" and fighters[i].team != fighters[event.slot].team:
			_views[i].take_hit(fighters[event.slot], fighters[i])


func _process(delta: float) -> void:
	var fraction := Engine.get_physics_interpolation_fraction()
	for i in _views.size():
		_views[i].show_state(fighters[i], fraction, delta)
	_move_camera(delta)
	_effects.show_projectiles(_host.projectiles(), fraction, fighters[LOCAL_SLOT].team)
	_effects.show_pieces(delta, camera)
	_aim_line.position = Vector3(_views[LOCAL_SLOT].position.x, 0.02, _views[LOCAL_SLOT].position.z)
	_aim_line.rotation.y = camera.yaw
	_hud.fraction = fraction
	_hud.fighters = fighters
	_hud.status = "Bots %d   Your health %s   Theirs %s   Cooldowns %s   Combo follow %s\nCamera %.1f m, %d deg   Mouse %d%%   Caught by %d attacks, %d from off screen" % [
		fighters.size() - 1, "locked" if my_health_locked else "unlocked", "locked" if bot_health_locked else "unlocked",
		"instant" if instant_cooldowns else "normal", "on" if combo_follow else "off",
		camera.distance + camera.pulled_back, camera.tilt_degrees, roundi(camera.mouse_speed / 0.004 * 100.0), surprises.caught, surprises.unseen]


func _move_camera(delta: float) -> void:
	var enemies: Array[Vector3] = []
	for i in _views.size():
		if fighters[i].team != fighters[LOCAL_SLOT].team and fighters[i].state != "knocked_out":
			enemies.append(_views[i].position)
	_shake = maxf(_shake - delta * 4.0, 0.0)
	var t := Time.get_ticks_msec() * 0.05
	var shake := Vector3(sin(t * 1.3), sin(t * 1.7 + 1.0), 0.0) * _shake * _shake * shake_metres
	camera.from_front = Input.is_physical_key_pressed(KEY_V)
	camera.follow(_views[LOCAL_SLOT].position, enemies, delta, shake)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_free_mouse()


func _free_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_mouse_held = 0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			camera.turn(event.screen_relative.x)
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventKey and event.pressed:
		if not event.echo:
			_pressed |= KEYS.get(event.physical_keycode, 0)
			_hotkey(event.physical_keycode)
		_tune(event.physical_keycode)


func _mouse_button(event: InputEventMouseButton) -> void:
	if not event.pressed:
		_mouse_held &= ~int(MOUSE.get(event.button_index, 0))
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
		camera.distance = maxf(camera.distance - 0.5, 4.0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		camera.distance = minf(camera.distance + 0.5, 14.0)
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# This click only takes the mouse back.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		var button: int = MOUSE.get(event.button_index, 0)
		_mouse_held |= button
		_pressed |= button


func _hotkey(key: Key) -> void:
	if key >= KEY_0 and key <= KEY_9:
		set_bot_count(key - KEY_0)
	match key:
		KEY_ESCAPE: _free_mouse()
		KEY_F2:
			bot_mode = _host.next_dummy_mode()
			_hud.dummy_mode = bot_mode
		KEY_F3:
			_host.reset()
			_begin()
		KEY_F8:
			robots[LOCAL_SLOT] = "vex" if robots[LOCAL_SLOT] == "striker" else "striker"
			start_match()
		KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		KEY_H: _hud.show_help = not _hud.show_help
		KEY_P: _open_move_list()
		KEY_T:
			combo_follow = not combo_follow
			_host.set_combo_follow(LOCAL_SLOT, combo_follow)
		KEY_N:
			instant_cooldowns = not instant_cooldowns
			_host.set_instant_cooldowns(instant_cooldowns)
		KEY_L:
			my_health_locked = not my_health_locked
			_lock_health()
		KEY_B:
			bot_health_locked = not bot_health_locked
			_lock_health()


## Shows the moves of your own fighter; the list closes itself.
func _open_move_list() -> void:
	if not fighters.is_empty():
		_mouse_held = 0 # letting go of a button goes unheard while it is open
		_move_list.open(_host.move_list(robots[LOCAL_SLOT]))


## Camera numbers to try while playing; the current ones are on screen.
func _tune(key: Key) -> void:
	match key:
		KEY_UP: camera.tilt_degrees = minf(camera.tilt_degrees + 1.0, 60.0)
		KEY_DOWN: camera.tilt_degrees = maxf(camera.tilt_degrees - 1.0, 10.0)
		KEY_EQUAL, KEY_KP_ADD: camera.mouse_speed = minf(camera.mouse_speed + 0.0004, 0.012)
		KEY_MINUS, KEY_KP_SUBTRACT: camera.mouse_speed = maxf(camera.mouse_speed - 0.0004, 0.0004)


func _read_devices() -> Array:
	var key := func(code: Key) -> float: return 1.0 if Input.is_physical_key_pressed(code) else 0.0
	var stick := Vector2(key.call(KEY_D) - key.call(KEY_A), key.call(KEY_S) - key.call(KEY_W)).limit_length()
	var held := _pressed | _mouse_held
	for code: Key in KEYS:
		if Input.is_physical_key_pressed(code):
			held |= KEYS[code]
	return [camera.to_world(stick), camera.yaw, held]
