extends Node3D
## The 3D game (DECISIONS #53): one player and bots, seen from the raised camera, in
## a match or in practice. Robots without a 3D figure yet are grey stand-ins.
##
## The rules run in Rust (`SimHost`, see rust/src/lib.rs). Each physics tick
## (60 Hz) this script hands over the local input, advances the match by one
## tick and passes the result to the views. Nothing here decides an outcome.

const FigureFighter := preload("res://scripts/figure_fighter.gd")
const GreyFighter := preload("res://scripts/grey_fighter.gd")
const SurpriseCount := preload("res://scripts/surprise_count.gd")
const ArenaBase := preload("res://scripts/arena_base.gd")
const Loudness := preload("res://scripts/loudness.gd")
const GreyArena := preload("res://scripts/grey_arena.gd")
## Who draws which arena; whatever is not in here yet is grey.
const LOOKS := {"orbit": preload("res://scripts/orbit_arena.gd"), "foundry": preload("res://scripts/foundry_arena.gd")}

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
## Ticks you see whoever went out lie there before the view goes on to a teammate, and before the menu says how a
## match ended.
const WATCH_AFTER := 90
const MENU_AFTER := 150
## Seconds the spectators cheer after a knockout and after a round.
const KNOCKOUT_CHEER := 2.0
const ROUND_CHEER := 3.0
const ROSTER := ["striker", "vex"] ## bots take turns, so the first one is a Vex
const HELP := "WASD move   Mouse turn and aim   LMB light   RMB heavy (hold = power)   Space jump   Shift dodge   Ctrl guard   Q E R F skills\nF2 bots: %s   1 to 9 how many (0 none)   L lock your health   B lock the bots' health   K floor hazards\nF3 reset   F8 change fighter   P move list   N instant cooldowns   F11 fullscreen   Esc free the mouse   H hide help   M menu\nWheel distance   Up / Down tilt   - / + mouse speed   T combos follow the enemy   hold V see his face"

@export_range(0.0, 0.5) var shake_metres := 0.08
@export var robots: PackedStringArray = ["striker", "vex", "striker", "vex"]
@export var bot_mode := "Fight back"
## A file in assets/arenas; the menu changes it.
@export var arena := "orbit"
## Skills are ready again at once, for trying them out.
@export var instant_cooldowns := false
## Hits land as always, but health and armor stay full. Unlocked, what a hit takes stays gone until a knockout.
@export var my_health_locked := false
@export var bot_health_locked := false
## Panels, core and fire of the floor glow and then hurt. In a match they always do.
@export var floor_hazards := false
## Your attacks turn to the enemy you are comboing (a rule, see ComboFocus in crates/sim). Off: they go where you aim.
@export var combo_follow := false

## Tests set this to play scripted input: func(tick) -> [direction, aim_yaw, buttons].
var scripted_input: Callable

var fighters: Array = []
var ticks := 0
## Whom camera and bars follow: you, or once you are out of the round one of your team who is not.
var watched := LOCAL_SLOT
var surprises := SurpriseCount.new()

var _host: Node
## One per fighter, FigureFighter or GreyFighter: both show the same things.
var _views: Array[Node3D] = []
## Pressed since the last tick, so a very short tap counts.
var _pressed := 0
var _mouse_held := 0
var _shake := 0.0
## How the match stands (`SimHost.match_state`); practice has no rounds.
var _match := {"phase": "practice", "round": 0, "mode": "practice"}
## Ticks for which the one on show has been out, and since the match ended.
var _out_for := 0
var _over_for := 0
## Who hangs on the wire of a wall: slot -> ticks left.
var _on_wire := {}
## Draws the arena (`LOOKS`).
var _arena: ArenaBase
## Whether this arena has panels, a core or a fire to switch on.
var _has_hazards := false

@onready var camera: Camera3D = $Camera
@onready var _effects: Node3D = $Effects
@onready var _sounds: Node3D = $Sounds
@onready var _panels: Node3D = $Panels
@onready var _core: MeshInstance3D = $Core
@onready var _fire: Node3D = $Fire
@onready var _zone: Node3D = $Zone
@onready var _aim_line: MeshInstance3D = $AimLine
@onready var _hud: Control = $Hud/Panel
@onready var _move_list: Control = $Hud/MoveList
@onready var _menu: Control = $Hud/MatchMenu


func _ready() -> void:
	get_window().title = "omf-inspired (3D test)"
	Loudness.remember()
	_hud.to_screen = camera.to_screen
	for page: Control in [_move_list, _menu]:
		page.visibility_changed.connect(func() -> void: _hud.visible = not (_move_list.visible or _menu.visible))
	_menu.roster = ROSTER
	_menu.visibility_changed.connect(_free_mouse_for_menu)
	_menu.fight_chosen.connect(func(per_side: int, picks: PackedStringArray, where: String, mode: String) -> void:
		_go_to(where)
		start_fight(per_side, picks, mode))
	_menu.practice_chosen.connect(_start_practice)
	_menu.music_tried.connect(_sounds.music.let_hear)
	if not ClassDB.class_exists("SimHost"):
		_stop("The Rust part is not built yet.\nClose Godot, run  cargo build  in the folder  godot/rust , then open the project again.")
		return
	_host = ClassDB.instantiate("SimHost")
	add_child(_host)
	_menu.arenas = _host.arenas(_assets())
	_menu.where = arena
	start_match()
	if not scripted_input.is_valid():
		_process(0.0) # behind the menu everybody stands there already
		_open_menu()


## Practice: you against `robots`. Nobody wins, and there are keys for trying things out.
func start_match() -> void:
	_start(robots, PackedInt32Array(), 0, "")


## The next match is in this arena, "" = any of them.
func _go_to(where: String) -> void:
	arena = where if where else _menu.arenas.pick_random().id


## `robot`: whom to play, "" = the same as before.
func _start_practice(robot: String, where: String) -> void:
	_go_to(where)
	if robot:
		robots[LOCAL_SLOT] = robot
	start_match()


## A match with this many on each side, in "rounds" or for the "zone". `picks`: who fights in each slot, your team first;
## "" = left to chance.
func start_fight(per_side: int, picks: PackedStringArray, mode := "rounds") -> void:
	var line_up := PackedStringArray()
	var teams := PackedInt32Array()
	for slot in per_side * 2:
		line_up.append(picks[slot] if picks[slot] else ROSTER.pick_random())
		teams.append(slot / per_side)
	_start(line_up, teams, randi(), mode)


func _assets() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../assets").simplify_path()


## `teams`: one number for each fighter, none = practice. `chance` decides what the bots leave to it.
func _start(line_up: PackedStringArray, teams: PackedInt32Array, chance: int, mode: String) -> void:
	var problem: String = _host.start(_assets(), line_up, arena, teams, chance, mode)
	if not problem.is_empty():
		_stop(problem)
		return
	_match = _host.match_state()
	_hud.match_state = {} # nothing to say before the first tick
	_over_for = 0
	_host.set_dummy_mode("Fight back" if in_match() else bot_mode)
	_host.set_instant_cooldowns(instant_cooldowns and not in_match())
	_host.set_panels(floor_hazards)
	_host.set_refill(false)
	_host.set_combo_follow(LOCAL_SLOT, combo_follow)
	_hud.dummy_mode = bot_mode
	_show_help()
	_draw_arena()
	_has_hazards = not (_host.panels().is_empty() and _host.core().is_empty() and _host.fire().is_empty())
	fighters = _host.fighters()
	_lock_health()
	for v in _views:
		v.queue_free()
	_views.clear()
	for f: Dictionary in fighters:
		var color: Color = View.ME if f.slot == LOCAL_SLOT else View.team_color(f, fighters[LOCAL_SLOT].team)
		var v: Node3D = FigureFighter.new() if FigureFighter.exists_for(f.robot) else GreyFighter.new()
		$Fighters.add_child(v)
		v.ground = _arena if _arena.has_levels() else null
		if v is FigureFighter:
			v.setup(f, color, 0 if f.team == fighters[LOCAL_SLOT].team else 1, f.slot == LOCAL_SLOT)
			v.stepped.connect(_sounds.bodies.step.bind(f.slot))
		else:
			v.setup(f, color)
		_views.append(v)
	_begin()


func _show_help() -> void:
	_hud.help = "" if in_match() else HELP


## The arena stays as it is while it is the same one.
func _draw_arena() -> void:
	var look: GDScript = LOOKS.get(arena, GreyArena)
	if _arena == null or _arena.get_script() != look:
		if _arena:
			remove_child(_arena)
			_arena.queue_free()
		_arena = look.new()
		_arena.name = "Arena"
		add_child(_arena)
		_arena.light($Environment.environment, $Sun)
	_arena.setup(_host.arena_half_extents(), _host.arena_walls(), _host.arena_wired(), _host.arena_parts(), _host.floor_at)
	camera.floor_at = _host.floor_at if _arena.has_levels() else Callable()
	_effects.floor_at = _arena.floor_at if _arena.has_levels() else Callable()
	_aim_line.floor_at = _effects.floor_at
	_zone.floor_at = _effects.floor_at
	_sounds.enter(arena)


## Somebody can win, so it is not practice.
func in_match() -> bool:
	return _match.phase != "practice"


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
		_host.set_bars_locked(f.slot, not in_match() and (my_health_locked if f.slot == LOCAL_SLOT else bot_health_locked))


func _stop(problem: String) -> void:
	push_error(problem)
	_hud.problem = problem
	set_physics_process(false)
	set_process(false)


## Everybody is back at the start: a new match, a new round or a reset.
func _begin() -> void:
	fighters = _host.fighters()
	for i in _views.size():
		_views[i].on_tick(fighters[i])
		_views[i].start_over(fighters[i])
	_effects.clear()
	_sounds.clear()
	_on_wire.clear()
	_show_floor()
	_arena.calm_down()
	_hud.start_over()
	surprises = SurpriseCount.new()
	_show(LOCAL_SLOT)


## Camera and bars go to this fighter.
func _show(slot: int) -> void:
	watched = slot
	_sounds.watched = slot
	_out_for = 0
	_hud.local_slot = slot
	camera.yaw = fighters[slot].facing
	camera.jump_to(fighters[slot].position)


## They were out and are back somewhere else (zone mode), so nothing slides there from where they lay.
func _come_back(slot: int) -> void:
	_views[slot].start_over(fighters[slot])
	if slot == LOCAL_SLOT:
		_show(slot)


## Once you are out: the next one of your team who is not, or the one before.
func _watch_next(step: int) -> void:
	for i in range(1, fighters.size()):
		var slot := posmod(watched + i * step, fighters.size())
		if fighters[slot].team == fighters[LOCAL_SLOT].team and fighters[slot].state != "knocked_out":
			_show(slot)
			return


func _is_out() -> bool:
	return in_match() and fighters[LOCAL_SLOT].state == "knocked_out"


## What follows from how the match stands, once a tick.
func _follow_match() -> void:
	var before := _match
	_match = _host.match_state()
	_hud.match_state = _match
	if before.round > 0 and _match.round != before.round:
		_begin()
	elif before.phase == "fight" and _match.phase != "fight": # the round is decided
		_arena.cheer(fighters[watched].position, ROUND_CHEER)
	if _match.phase == "fight" and _is_out():
		_out_for = _out_for + 1 if fighters[watched].state == "knocked_out" else 0
		if _out_for >= WATCH_AFTER:
			_watch_next(1)
	_over_for = _over_for + 1 if _match.phase == "over" else 0
	if _over_for == MENU_AFTER:
		_open_menu()


func _physics_process(_delta: float) -> void:
	var input: Array = scripted_input.call(ticks) if scripted_input.is_valid() else _read_devices()
	_pressed = 0
	_host.set_input(LOCAL_SLOT, input[0], input[1], input[2])
	_host.tick()
	ticks += 1
	var before := fighters
	fighters = _host.fighters()
	for i in _views.size():
		_views[i].on_tick(fighters[i])
		if _match.mode == "zone" and before[i].state == "knocked_out" and fighters[i].state != "knocked_out":
			_come_back(i)
	var hits: Array[Dictionary] = []
	for event: Dictionary in _host.take_events():
		_hud.add_event(event)
		if event.get("knocked_out", false):
			_arena.cheer(event.position, KNOCKOUT_CHEER)
		if event.kind == "hit":
			hits.append(event)
			_show_hit(event)
		elif event.kind == "shock":
			_show_shock(event)
		else:
			_effects.add_note(event, _effects.BLOCK if fighters[event.slot].team == fighters[LOCAL_SLOT].team else _effects.ENEMY_WAVE)
			_sounds.add_note(event, fighters)
			if event.note == "Break out":
				_throw_from(event)
	_show_floor()
	_effects.over_floor(_panels.live, _core.live, _fire.live)
	for slot: int in _on_wire.keys():
		_arena.blaze(_on_wire[slot].wall, fighters[slot].position)
		_on_wire[slot].left -= 1
		if _on_wire[slot].left <= 0:
			_on_wire.erase(slot)
	_effects.on_tick(fighters)
	_sounds.on_tick(fighters, func(f: Dictionary) -> bool: return _views[f.slot] is FigureFighter and _views[f.slot].is_blunt(),
		func(f: Dictionary) -> String: return _views[f.slot].clip if _views[f.slot] is FigureFighter else "", _host.projectiles())
	surprises.tick(LOCAL_SLOT, fighters, hits, func(f: Dictionary) -> bool: return camera.from_front or camera.is_position_in_frustum(f.position + Vector3.UP))
	_follow_match()
	_sounds.stage.on_tick(fighters, _host.panels(), _host.core(), _host.fire(), _hud.zone, _match)


## What glows or hurts in it now.
func _show_floor() -> void:
	_panels.on_tick(_host.panels())
	_core.on_tick(_host.core())
	_fire.on_tick(_host.fire(), _effects.floor_at)
	_hud.zone = _host.zone()
	_zone.on_tick(_hud.zone, fighters[LOCAL_SLOT].team)
	_arena.on_tick(_host.core(), _host.fire())


func _show_hit(event: Dictionary) -> void:
	var attacker := _views[event.attacker]
	if event.get("body", -1) >= 0: # not she herself, but whoever she threw
		var body: Dictionary = fighters[event.body]
		var on: Vector3 = (body.velocity * Vector3(1, 0, 1)).normalized()
		_effects.add_hit(event, on, true, body, fighters[event.defender])
		_sounds.add_hit(event, true, body, fighters[event.defender])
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
	_sounds.add_hit(event, blunt, fighters[event.attacker], fighters[event.defender])
	_feel_hit(event, fighters[event.attacker], way)


## The arena has shocked or burned somebody: its floor, or the wire on one of the walls.
func _show_shock(event: Dictionary) -> void:
	var to_wire: Vector3 = _arena.out[event.wall] if event.wall >= 0 else Vector3.ZERO
	_effects.add_shock(event, to_wire)
	_sounds.add_shock(event, fighters)
	_views[event.slot].take_shock(event, fighters[event.slot], to_wire)
	if event.wall >= 0:
		_on_wire[event.slot] = {"wall": event.wall, "left": event.holds}
	if event.slot == watched:
		_shake = 1.0


## Whoever is hit flinches or falls away from `from`, the way the blow went.
func _feel_hit(event: Dictionary, from: Dictionary, way: Vector3) -> void:
	if _views[event.defender] is FigureFighter:
		_views[event.defender].feel_blow(from, fighters[event.defender], way)
	if not event.blocked:
		_views[event.defender].take_hit(from, fighters[event.defender])
	if watched in [event.attacker, event.defender]:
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
	_sounds.listen(_views[watched].position, camera.global_basis)
	_effects.show_projectiles(_host.projectiles(), fraction, fighters[LOCAL_SLOT].team)
	_effects.show_pieces(delta, camera)
	_aim_line.lay(_views[watched].position, camera.yaw if watched == LOCAL_SLOT else fighters[watched].facing)
	_hud.fraction = fraction
	_hud.fighters = fighters
	_aim_line.visible = not in_match() or fighters[watched].state != "knocked_out"
	_hud.out_line = _out_line()
	_hud.status = "" if in_match() else "Bots %d   Your health %s   Theirs %s   Skills %s   Floor hazards %s   Follow %s\nCamera %.1f m, %d deg   Mouse %d%%   Caught by %d attacks, %d from off screen" % [
		fighters.size() - 1, "locked" if my_health_locked else "unlocked", "locked" if bot_health_locked else "unlocked",
		"instant" if instant_cooldowns else "normal", "none" if not _has_hazards else "on" if floor_hazards else "off", "on" if combo_follow else "off",
		camera.distance + camera.pulled_back, camera.tilt_degrees, roundi(camera.mouse_speed / 0.004 * 100.0), surprises.caught, surprises.unseen]


## What stands at the bottom while you are out.
func _out_line() -> String:
	if not _is_out() or _match.phase != "fight":
		return ""
	var back := "Back in %d" % ceili(fighters[LOCAL_SLOT].back_in / 60.0) if fighters[LOCAL_SLOT].back_in > 0 else ""
	if watched == LOCAL_SLOT:
		return "You are out" + (". " + back if back else "")
	return "%s. Watching %s   Click: next" % [back if back else "You are out", fighters[watched].name] # no room for both


func _move_camera(delta: float) -> void:
	var enemies: Array[Vector3] = []
	for i in _views.size():
		if fighters[i].team != fighters[LOCAL_SLOT].team and fighters[i].state != "knocked_out":
			enemies.append(_views[i].position)
	_shake = maxf(_shake - delta * 4.0, 0.0)
	var t := Time.get_ticks_msec() * 0.05
	var shake := Vector3(sin(t * 1.3), sin(t * 1.7 + 1.0), 0.0) * _shake * _shake * shake_metres
	camera.from_front = Input.is_physical_key_pressed(KEY_V)
	camera.follow(_views[watched].position, enemies, delta, shake)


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
	elif _is_out():
		if event.button_index in MOUSE:
			_watch_next(1 if event.button_index == MOUSE_BUTTON_LEFT else -1)
	else:
		var button: int = MOUSE.get(event.button_index, 0)
		_mouse_held |= button
		_pressed |= button


func _hotkey(key: Key) -> void:
	if not in_match():
		_practice_key(key)
	match key:
		KEY_ESCAPE: _free_mouse()
		KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		KEY_H: _hud.show_help = not _hud.show_help
		KEY_M: _open_menu()
		KEY_P: _open_move_list()
		KEY_T:
			combo_follow = not combo_follow
			_host.set_combo_follow(LOCAL_SLOT, combo_follow)


## Keys for trying things out, off in a match.
func _practice_key(key: Key) -> void:
	if key >= KEY_0 and key <= KEY_9:
		set_bot_count(key - KEY_0)
	match key:
		KEY_F2:
			bot_mode = _host.next_dummy_mode()
			_hud.dummy_mode = bot_mode
		KEY_F3:
			_host.reset()
			_begin()
		KEY_F8:
			robots[LOCAL_SLOT] = "vex" if robots[LOCAL_SLOT] == "striker" else "striker"
			start_match()
		KEY_N:
			instant_cooldowns = not instant_cooldowns
			_host.set_instant_cooldowns(instant_cooldowns)
		KEY_K:
			if not _has_hazards:
				return
			floor_hazards = not floor_hazards
			_host.set_panels(floor_hazards)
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
		_move_list.open(_host.move_list(fighters[LOCAL_SLOT].robot))


## The menu closes itself and says what was chosen. After the end of a match it says how that went.
func _open_menu() -> void:
	if _match.phase != "over":
		_menu.open()
		return
	var team: int = fighters[LOCAL_SLOT].team
	var score: PackedInt32Array = _match.points if _match.mode == "zone" else _match.wins
	var mine := 0
	var theirs := 0
	for i: int in _match.teams.size():
		if _match.teams[i] == team:
			mine = score[i]
		else:
			theirs = maxi(theirs, score[i])
	_menu.open_result(_hud.outcome(_match.winners, team, "You win", "You lose", "Drawn match"), "%d : %d" % [mine, theirs])


func _free_mouse_for_menu() -> void:
	_free_mouse()
	if not _menu.visible and not scripted_input.is_valid():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
