extends Node2D
## Practice test: the local fighter and one dummy in the Practice Bay.
##
## The rules run in Rust (`SimHost`, see rust/src/lib.rs). Each physics tick
## (60 Hz) this script hands over the local input, advances the match by one
## tick and passes the result to the views. Nothing here decides an outcome.

## Bits of `sim::Buttons`.
const LIGHT := 1 << 0
const HEAVY := 1 << 1
const JUMP := 1 << 2
const DODGE := 1 << 3
const GUARD := 1 << 4
const SKILLS := [1 << 5, 1 << 6, 1 << 7, 1 << 8]

const LOCAL_SLOT := 0
## The mouse points at about chest height, not at the floor.
const AIM_HEIGHT := 0.9

## How far the camera moves ahead towards the mouse (0 = not at all).
@export_range(0.0, 0.6) var camera_lead := 0.28
@export_range(1.0, 20.0) var camera_speed := 7.0
@export_range(0.0, 8.0) var shake_pixels := 3.0
@export var robots: PackedStringArray = ["striker", "vex"]

## Tests set this to play scripted input: func(tick) -> [direction, aim_yaw, buttons].
var scripted_input: Callable

var fighters: Array = []
var ticks := 0

var _host: Node
var _views: Array[FighterView] = []
var _pressed := 0
var _shake := 0.0
var _mouse_seen := false

@onready var _marks: Node2D = $Marks
@onready var _effects: Node2D = $Effects
@onready var _camera: Camera2D = $Camera
@onready var _hud: Control = $Hud/Panel


func _ready() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	if not ClassDB.class_exists("SimHost"):
		_hud.problem = "The Rust part is not built yet.\nClose Godot, run  cargo build  in the folder  godot/rust , then open the project again."
		set_physics_process(false)
		set_process(false)
		return
	_host = ClassDB.instantiate("SimHost")
	add_child(_host)
	start_match()


func start_match() -> void:
	var assets := ProjectSettings.globalize_path("res://").path_join("../assets").simplify_path()
	var problem: String = _host.start(assets, robots)
	_hud.problem = problem
	if not problem.is_empty():
		push_error(problem)
		set_physics_process(false)
		return
	for v in _views:
		v.queue_free()
	_views.clear()
	for robot in robots:
		var v := FighterView.new()
		$Fighters.add_child(v)
		v.setup(robot)
		_views.append(v)
	_hud.dummy_mode = "Stand"
	fighters = _host.fighters()
	_camera.position = View.ground(fighters[LOCAL_SLOT].position)


func _physics_process(_delta: float) -> void:
	var input: Array = scripted_input.call(ticks) if scripted_input.is_valid() else _read_devices()
	_pressed = 0
	_host.set_input(LOCAL_SLOT, input[0], input[1], input[2])
	_host.tick()
	ticks += 1
	fighters = _host.fighters()
	for i in _views.size():
		_views[i].on_tick(fighters[i])
	for event: Dictionary in _host.take_events():
		_hud.add_event(event)
		if event.kind == "hit":
			_effects.add_hit(event)
			if not event.blocked and not event.parried:
				_views[event.defender].take_hit(fighters[event.attacker], fighters[event.defender])
			if LOCAL_SLOT in [event.attacker, event.defender]:
				_shake = minf(_shake + (0.25 if event.blocked else 0.9 if event.heavy else 0.45), 1.0)
	var flying: Array = _host.projectiles()
	_marks.projectiles = flying
	_effects.projectiles = flying


func _process(delta: float) -> void:
	if fighters.is_empty():
		return
	var fraction := Engine.get_physics_interpolation_fraction()
	for i in _views.size():
		_views[i].show_state(fighters[i], fraction)
	for view: Node in [_marks, _effects, _hud]:
		view.fraction = fraction
	_marks.fighters = fighters
	_marks.queue_redraw()
	_hud.fighters = fighters
	_move_camera(delta, fraction)


func _move_camera(delta: float, fraction: float) -> void:
	var me: Dictionary = fighters[LOCAL_SLOT]
	var goal := View.ground(me.prev_position.lerp(me.position, fraction))
	if _mouse_seen:
		var half := get_viewport_rect().size / 2.0
		goal += (get_viewport().get_mouse_position() - half).clamp(-half, half) * camera_lead
	_camera.position = _camera.position.lerp(goal, 1.0 - exp(-camera_speed * delta))
	_shake = maxf(_shake - delta * 4.0, 0.0)
	var t := Time.get_ticks_msec() * 0.05
	_camera.offset = Vector2(sin(t * 1.3), sin(t * 1.7 + 1.0)) * _shake * _shake * shake_pixels


## Presses are remembered until the next tick, so a very short tap counts.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_seen = true
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_pressed |= LIGHT
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_pressed |= HEAVY
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE: _pressed |= JUMP
			KEY_SHIFT: _pressed |= DODGE
			KEY_CTRL, KEY_C: _pressed |= GUARD
			KEY_Q: _pressed |= SKILLS[0]
			KEY_E: _pressed |= SKILLS[1]
			KEY_R: _pressed |= SKILLS[2]
			KEY_F: _pressed |= SKILLS[3]
			KEY_F2: _hud.dummy_mode = _host.next_dummy_mode()
			KEY_F3: _host.reset()
			KEY_F8:
				robots.reverse()
				start_match()
			KEY_F11: _toggle_fullscreen()
			KEY_H: _hud.show_help = not _hud.show_help


func _read_devices() -> Array:
	var key := func(code: Key) -> float: return 1.0 if Input.is_physical_key_pressed(code) else 0.0
	# x = right, y = towards the viewer: the sim's x and z.
	var direction := Vector2(key.call(KEY_D) - key.call(KEY_A), key.call(KEY_S) - key.call(KEY_W)).limit_length()
	var held := _pressed
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		held |= LIGHT
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		held |= HEAVY
	var keys := {KEY_SPACE: JUMP, KEY_SHIFT: DODGE, KEY_CTRL: GUARD, KEY_C: GUARD, KEY_Q: SKILLS[0], KEY_E: SKILLS[1], KEY_R: SKILLS[2], KEY_F: SKILLS[3]}
	for code: Key in keys:
		if Input.is_physical_key_pressed(code):
			held |= keys[code]
	var me: Dictionary = fighters[LOCAL_SLOT]
	var target := View.unproject(get_global_mouse_position(), AIM_HEIGHT)
	var way := Vector2(target.x - me.position.x, target.z - me.position.z)
	var yaw: float = View.yaw_of(way) if way.length() > 0.15 else float(me.facing)
	return [direction, yaw, held]


func _toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
