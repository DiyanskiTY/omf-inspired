extends Node3D
## A fighter drawn as its real 3D figure. Shows what the rules say, decides nothing.
##
## `figures/<robot>.glb` and `.json` come from tools/figures/export.py. Clips
## are timed in ticks of the rules, so a swing lands on the tick that hits.

## A foot has come down on the floor (for its sound).
signal stepped

const FOLDER := "res://figures/"
const FigureShader := preload("res://figures/figure.gdshader")
const OutlineShader := preload("res://figures/outline.gdshader")
const TrailShader := preload("res://figures/trail.gdshader")
const Ghosts := preload("res://scripts/ghosts.gd")
const Feet := preload("res://scripts/feet.gd")
const ArenaBase := preload("res://scripts/arena_base.gd")

## Slower than this he stands, in metres per second.
const RUNS_FROM := 0.8
## Seconds in which one clip flows into the next: into an attack, back to standing or running, anything else.
const INTO_ATTACK := 0.05
const INTO_REST := 0.15
const INTO_OTHER := 0.06
## A blow snaps him out of whatever he did; tipping over into a fall is soft.
const INTO_BLOW := 0.035
const INTO_FALL := 0.12
## Up with the blade: quick, but the eye can follow it.
const INTO_GUARD := 0.10
## Out of a kick the floor cuts short: the leg has a long way home.
const INTO_KNEES := 0.12
## How far a bone may carry on the way it was moving when the clip changes, in radians or metres.
const CARRY_ON := 2.0
## Running sideways: how much of the way the hips turn. The chest stays on the aim, the legs go all the way.
const HIPS_TURN := 0.6
## In these his feet hold the floor and step after his body.
const STANDING := ["free", "guard", "charging", "skill_charging", "attack"]
const FALLING := ["launched", "knockdown", "get_up", "knocked_out"]
## Rolling away on the floor: the ticks in which he turns from the way he rolls to the aim, and from when his feet stand.
const ROLL_TURNS := {"floor_roll": [7.0, 15.0], "floor_roll_front": [14.0, 24.0]}
const ROLL_STANDS := 14.0
## These last as long as the rules say. A clip with a `fit` is stretched in its middle to end together with them.
const COUNTED := ["block_stun", "hit_stun", "guard_broken", "knockdown", "get_up"]
## Coming down faster than this he falls back first, in metres per second.
const FALLS_FROM := 2.5
## An attacker further round than this (cosine) hits him in the back.
const BEHIND := -0.35
const SHAKING := ["hit_stun", "launched", "guard_broken", "block_stun"]
## A shock: how blue-white the body gets, and seconds until that has gone.
const SHOCK_GLOWS := 0.75
const SHOCK_FADES := 0.3
const ELECTRIC := Color(0.50, 0.86, 1.0)
const FIERY := Color(1.0, 0.42, 0.10)
const SAFE_BLINKS := 1.4 ## just back after a knockout, and nobody can hit him yet
const BURN_GLOWS := 0.5 ## less, or he is lost among the flames
## Blade trail: how much of the blade it covers, and ticks to fade.
const TRAIL_WIDTH := 0.55
const TRAIL_FADE := 4.5
## The wide faint arc behind it: ticks it stays, and how much of the blade it covers.
const ARC_STAYS := 12.0
const ARC_WIDTH := 0.8
## A ring of light where both palms land: how wide it opens, how thick it starts, ticks until it is gone.
const RING_OPENS := 0.62
const RING_THICK := 0.16
const RING_STAYS := 12.0
## Ticks in which her lights flare up and go down again, around the ticks in which they burn.
const FLARE := 3.0
## Ticks in which a charged arm goes dark again after its strike, and seconds when she lets go early.
const ARM_FADES := 14.0
const ARM_LETS_GO := 0.2
## Overdrive: how brightly the lights burn all the time (1 is as in a strike with armour), seconds until they do, and
## the last ticks of it, in which they go down again.
const POWER_BURNS := 0.6
const POWER_COMES := 0.25
const POWER_ENDS := 40.0
## A dodge going further away from the aim than this (cosine) glides back facing the enemy.
const BACK := -0.5
## Moves and states that leave fading copies behind, and ticks between two copies.
const GHOSTLY := ["razor_spin", "razor_spin_air", "rising_blade", "rising_spin", "blade_storm", "dodge", "floor_roll", "pursuit", "v_phase", "v_od_finisher"]
const GHOST_EVERY := 4
const MY_GHOSTS := 3
## How cloth swings, by the bone it hangs on: pull back to its drawn place, how much a swing dies down, thickness in
## metres, how much of his way the air around it goes along. Less than 1: it trails behind while he moves. At 1 it would
## only feel him turn and bend. Last, how many bones from the top don't swing. A figure's own file may say it differently
## (`swing`).
const CLOTH := {"pelvis": [5.0, 0.42, 0.03, 0.7, 0], "chest": [4.5, 0.40, 0.03, 0.7, 0], "head": [9.0, 0.50, 0.02, 0.7, 0]}
## What cloth can't swing through: bone, radius, length, from the bone along its own z (all metres).
const BODY := [["pelvis", 0.13, 0.30, 0.02], ["thigh.R", 0.085, 0.44, -0.22], ["thigh.L", 0.085, 0.44, -0.22],
	["shin.R", 0.06, 0.42, -0.21], ["shin.L", 0.06, 0.42, -0.21], ["chest", 0.09, 0.44, 0.23]]
## Which of those stop it, by the bone it hangs on. A scarf is too close to swing clear of anything.
const STOPPED_BY := {"pelvis": [0, 1, 2, 3, 4], "chest": [], "head": [0, 5]}

## The ring under him is flat; how quickly it and whoever lies there follow the slope of stairs.
const RING_FLAT := 0.15
const SLANTS := 14.0
## Lying down he rests on the floor this far ahead and behind, and to both sides, metres. A floor that is much higher or
## lower there is another one, beyond an edge.
const LIES_LONG := 0.8
const LIES_WIDE := 0.65
const OTHER_FLOOR := 0.5

## Says how high the floor is drawn; none = flat, at 0.
var ground: ArenaBase
## The clip on show and how far into it, in ticks.
var clip := ""
var shown_ticks := 0.0

var _info: Dictionary
var _figure: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _skin := ShaderMaterial.new()
var _outline := ShaderMaterial.new()
var _trail := ImmediateMesh.new()
var _arc := ImmediateMesh.new()
var _ghosts: Ghosts
var _feet := Feet.new()
var _springs := SpringBoneSimulator3D.new()
var _airs := {} # the air around each cloth: node -> how much of his way it goes along
var _ring := MeshInstance3D.new()
var _slope := Vector2.ZERO # of the floor below him, metres up for each along x and z
var _tilt := Vector2.ZERO # lying on it: along his body and across
var _rests := 0.0 # and how much higher, metres

var _state := ""
var _frame := 0
var _combo_hits := 0
var _flash := 0
## What the shock that holds him looks like: "shocked" on his feet, "wired" on a wall, "" for none.
var _shock := ""
var _shock_glow := 0.0
var _burns := false ## it was fire: he flinches as from a blow
## Ticks the rules leave him in a counted state, and how many it had at its start.
var _left := 0
var _lasts := 0
## Which way the last blow drove him: "" to his right, "_2" to his left, "_back" from behind.
var _blow := ""
var _ticks := 0.0
var _prev_ticks := 0.0
var _prev_clip := ""

var _yaw := 0.0
var _prev_yaw := 0.0
var _shown_yaw := 0.0
## How far the striking arm is lit: 0 to 1 while a fighter charges.
var _charge := 0.0
## The other arm burns with it.
var _both_arms := false
## Ticks of Overdrive left in the rules, and how much of its glow is on: 0 to 1.
var _overdrive := 0
var _power := 0.0
## Ticks for which her hair still glows after a skill: in the rules, as drawn, and how much it does now.
var _lit := 0.0
var _embers := 0.0
var _ember_glow := 0.0
## Left over from a sudden turn (a fall, a dodge); fades out.
var _yaw_shift := 0.0
## Towards whoever hit last: a falling fighter falls away from them, while its
## facing in the rules stays as it was.
var _fall_yaw := 0.0
## How he lies while he rolls away on the floor: feet first, or over his shoulders with the feet behind him.
var _roll_yaw := 0.0
var _roll := "floor_roll"
var _hips := 0.0

## The pose at the last change of clip and how it was moving (per second), to flow out of.
var _old_turns: Array[Quaternion] = []
var _old_places: Array[Vector3] = []
var _turning: Array[Vector3] = []
var _moving: Array[Vector3] = []
## What is still left between that pose and the new clip, as it was at its start.
var _turns_off: Array[Vector3] = []
var _places_off: Array[Vector3] = []
var _blend := 0.0
var _blend_left := 0.0
## Put somewhere else: feet and cloth must not follow from the old place.
var _moved := false


static func exists_for(robot: String) -> bool:
	return ResourceLoader.exists(FOLDER + robot + ".glb")


## `look` picks the colours: 0 for the local team, 1 for the others. Your own fighter leaves clearer ghosts.
func setup(f: Dictionary, team_color: Color, look := 0, mine := false) -> void:
	_info = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + f.robot + ".json"))
	_figure = load(FOLDER + f.robot + ".glb").instantiate()
	add_child(_figure)
	_skeleton = _figure.find_children("*", "Skeleton3D", true, false)[0]
	_feet.setup(_skeleton)
	_feet.came_down.connect(stepped.emit)
	_player = _figure.find_children("*", "AnimationPlayer", true, false)[0]
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var palette: String = _info.palettes.keys()[look]
	_paint(_info.palettes[palette])
	_add_trail(_info.trail_colors[palette])
	_add_ring(team_color)
	_add_springs()
	_ghosts = Ghosts.new()
	add_child(_ghosts)
	_ghosts.setup(FOLDER + f.robot + ".glb", _skeleton, team_color, MY_GHOSTS if mine else 1, 0.5 if mine else 0.25)
	_fall_yaw = f.facing
	_shown_yaw = f.facing
	on_tick(f)


## Once per sim tick.
func on_tick(f: Dictionary) -> void:
	var left: int = f.ticks if f.state in COUNTED else 0
	var began: bool = f.state != _state or f.combo_hits > _combo_hits or f.frame < _frame or left > _left
	_left = left
	_lasts = left if began else _lasts
	_state = f.state
	_frame = f.frame
	_combo_hits = f.combo_hits
	_flash = maxi(_flash - 1, 0)
	if _shock == "shocked" and (f.state != "hit_stun" or began) or _shock == "wired" and not f.frozen:
		_shock = ""
	_burns = _burns and _state == "hit_stun" and not began
	if _state == "floor_roll" and began:
		_choose_roll(_flat_speed(f))
	_face(_yaw_for(f), began)
	_prev_ticks = _ticks
	if not f.frozen or _shock == "wired":
		_ticks = _fitted() if _lasts > 0 and _info.clips[clip].has("fit") else _ticks + _pace(f)
	if _state == "attack":
		_ticks = maxf(f.frame - 1.0, 0.0)
	var next := _clip_for(f)
	if began or next != clip:
		_keep_pose()
		clip = next
		_ticks = _ticks if _state == "attack" else 0.0
		_prev_ticks = _ticks
		_blend = _blend_into(began)
		_blend_left = _blend
	if clip == "jump" and _info.clips.jump.has("speed"):
		_ticks = _jump_tick(f)
		_prev_ticks = _ticks if began or _prev_clip != clip else _prev_ticks
	_prev_clip = clip
	_ghosts.on_tick()
	_overdrive = f.get("overdrive", 0)
	_lit = f.get("glow", 0)
	var leaves: bool = _state == "attack" and _overdrive > 0 or (f.move if _state == "attack" else _state) in GHOSTLY
	if leaves and not f.frozen and _strikes(f) and roundi(_ticks) % GHOST_EVERY == 0:
		_ghosts.leave()


func take_hit(from: Dictionary, me: Dictionary) -> void:
	_flash = 3
	var way := Vector2(from.position.x - me.position.x, from.position.z - me.position.z)
	_fall_yaw = atan2(way.x, way.y) if way.length() > 0.05 else float(me.facing)
	if _state in FALLING:
		_face(_fall_yaw, true)


## The arena has shocked him: a panel under his feet (`to_wire` zero), or the wire on the wall in that direction. Or it
## has burned him.
func take_shock(event: Dictionary, me: Dictionary, to_wire: Vector3) -> void:
	_flash = 3
	_shock_glow = BURN_GLOWS if event.burns else SHOCK_GLOWS
	for paint: ShaderMaterial in [_skin, _outline]:
		paint.set_shader_parameter("shocked_by", FIERY if event.burns else ELECTRIC)
	if to_wire or event.knocked_out:
		_fall_yaw = atan2(-to_wire.x, -to_wire.z) if to_wire else float(me.facing)
		_face(_fall_yaw, true)
	if event.holds == 0:
		return
	_burns = event.burns
	_shock = "" if _burns else "wired" if to_wire else "shocked"
	_blow = ""
	clip = _clip_for(me)
	_prev_clip = clip
	_ticks = 0.0
	_prev_ticks = 0.0


## Back at the start: nothing of what he just did goes along. After `on_tick`.
func start_over(f: Dictionary) -> void:
	_moved = true
	_blend_left = 0.0
	_yaw = _yaw_for(f)
	_prev_yaw = _yaw
	_yaw_shift = 0.0
	_fall_yaw = f.facing
	_flash = 0
	_shock = ""
	_shock_glow = 0.0
	_burns = false
	_ghosts.clear()


## Before `take_hit`, for blocked blows too: `way` is where the blade was going. He is thrown the same way.
func feel_blow(from: Dictionary, me: Dictionary, way: Vector3) -> void:
	var ahead := Vector3(sin(me.facing), 0.0, cos(me.facing))
	var side := way.dot(ahead.cross(Vector3.UP))
	var there: Vector3 = from.position - me.position
	if there.dot(ahead) < BEHIND * there.length():
		_blow = "_back"
	elif absf(side) > 0.3:
		_blow = "" if side > 0.0 else "_2"
	else: # straight on: the other way than last time
		_blow = "_2" if _blow.is_empty() else ""
	if _state in ["hit_stun", "block_stun"]:
		clip = _clip_for(me)
		_prev_clip = clip


## Not yet recovering from an attack or braking after a dash.
func _strikes(f: Dictionary) -> bool:
	return f.frame <= f.startup + f.active if _state == "attack" else _flat_speed(f).length() > 0.1


## Every drawn frame. `fraction` blends the last two ticks.
func show_state(f: Dictionary, fraction: float, delta: float) -> void:
	position = f.prev_position.lerp(f.position, fraction)
	if _moved or f.prev_position.distance_to(f.position) > 1.0:
		_springs.reset()
		_feet.reset()
		_moved = false
	for air: Node3D in _airs:
		air.position = position * _airs[air]
	_stand_on(f, delta)
	_yaw_shift *= exp(-20.0 * delta)
	_shown_yaw = lerp_angle(_prev_yaw, _yaw, fraction) + _yaw_shift
	_figure.rotation.y = _shown_yaw
	_figure.position.x = 0.0
	if f.frozen and _state in SHAKING:
		_figure.position.x = 0.02 if Engine.get_process_frames() % 4 < 2 else -0.02
	var safe: int = f.get("safe", 0)
	_skin.set_shader_parameter("flash", 1.7 if _flash > 0 else SAFE_BLINKS if safe % 20 > 10 else 1.0)

	shown_ticks = lerpf(_prev_ticks, _ticks, fraction)
	var length: float = _info.clips[clip].ticks
	shown_ticks = fposmod(shown_ticks, length) if _info.clips[clip].loop else clampf(shown_ticks, 0.0, length)
	_player.assigned_animation = clip
	_player.seek(shown_ticks / 60.0, true)
	_hips = lerpf(_hips, _hips_for(f), 1.0 - exp(-14.0 * delta))
	_turn_hips()
	_flow_from_old_pose(delta)
	var stands := _state in STANDING or _state == "floor_roll" and shown_ticks > ROLL_STANDS
	_feet.ground = ground
	_feet.hold(delta, f.grounded and stands and clip != "run", f.grounded and not _lies(f))
	_glow(delta)
	_draw_trail()
	_light_the_arm(delta)
	_show_shock(delta)


## The ring lies on the floor below him, slanted on stairs. Low over them, or lying there, so does he.
func _stand_on(f: Dictionary, delta: float) -> void:
	var slope: Vector2 = ground.slope_at(position) if ground else Vector2.ZERO
	_slope = _slope.lerp(slope, 1.0 - exp(-SLANTS * delta))
	_ring.position.y = (ground.lies_at(position) if ground else 0.0) + 0.03 - position.y
	_ring.basis = Basis(Quaternion(Vector3.UP, Vector3(-_slope.x, 1.0, -_slope.y).normalized())) * Basis.from_scale(Vector3(1.0, RING_FLAT, 1.0))
	var tilt := Vector2.ZERO
	var rests := 0.0
	if ground and f.grounded and _lies(f):
		var ahead := Vector3(sin(_shown_yaw), 0, cos(_shown_yaw)) * LIES_LONG
		var left := Vector3(cos(_shown_yaw), 0, -sin(_shown_yaw)) * LIES_WIDE
		var up := [ahead, -ahead, left, -left].map(func(by: Vector3) -> float:
			var there := ground.lies_at(position + by) - position.y
			return there if absf(there) < OTHER_FLOOR else 0.0)
		tilt = Vector2(-atan2(up[0] - up[1], LIES_LONG * 2.0), atan2(up[2] - up[3], LIES_WIDE * 2.0))
		rests = maxf(maxf(ground.lies_at(position) - position.y, 0.0), maxf(up[0] + up[1], up[2] + up[3]) / 2.0)
	var on := 1.0 - exp(-SLANTS * delta)
	_tilt = _tilt.lerp(tilt, on)
	_rests = lerpf(_rests, rests, on)
	_figure.rotation.x = _tilt.x
	_figure.rotation.z = _tilt.y
	_figure.position.y = _rests


## On the floor with more than his feet.
func _lies(f: Dictionary) -> bool:
	return f.state in FALLING or f.state in ["floor_roll", "dodge"]


func _clip_for(f: Dictionary) -> String:
	if _info.clips.has(_shock):
		return _shock
	var wanted: String = f.state
	match f.state:
		"attack": wanted = "move_" + String(f.move)
		"hit_stun", "block_stun": wanted = f.state + _blow
		"launched": wanted = _in_the_air(f)
		"knocked_out": wanted = "knocked_out" if f.grounded else _in_the_air(f)
		"dodge": wanted = "dodge_back" if _glides_back(f) else "dodge"
		"floor_roll": wanted = _roll
		"free": wanted = "jump" if not f.grounded else "run" if _flat_speed(f).length() > RUNS_FROM else _after()
	for name: String in [wanted, f.state, "knockdown" if f.state == "knocked_out" else "idle"]:
		if _info.clips.has(name):
			return name
	return "idle"


func _in_the_air(f: Dictionary) -> String:
	return "falling" if f.velocity.y < -FALLS_FROM else "launched"


func _blend_into(began: bool) -> float:
	if _state == "attack":
		return INTO_ATTACK
	if clip in ["idle", "run"]:
		return INTO_REST
	if clip == "falling":
		return INTO_FALL
	if clip == "land" and _prev_clip.begins_with("move_"):
		return INTO_KNEES
	if clip == "guard":
		return INTO_GUARD
	return INTO_BLOW if began and (_state in SHAKING or _state == "burst") else INTO_OTHER


## How far into a clip that has to end with its state: its first and last ticks at normal speed, the middle as it fits.
## When there is little time everything is quicker, so the middle never rushes by at more than twice its speed.
func _fitted() -> float:
	var length: float = _info.clips[clip].ticks
	var first: float = _info.clips[clip].fit[0]
	var last: float = _info.clips[clip].fit[1]
	var squeeze := minf(_lasts / (first + last + (length - first - last) / 2.0), 1.0)
	var gone := float(_lasts - _left)
	if gone < first * squeeze:
		return gone / squeeze
	if _left < last * squeeze:
		return length - _left / squeeze
	return remap(gone, first * squeeze, _lasts - last * squeeze, first, length - last)


## Standing: first the knees take the fall after a jump, or the sword comes down out of the guard. A strike that the floor
## cuts short goes straight into his stance: with the knees on top, the sword would whirl round on its way. Vex has no
## sword, and after her swinging kick all her weight comes down.
func _after() -> String:
	var wanted: String = {"jump": "land", "move_v_axe": "land", "move_v_axe_a": "land", "guard": "guard_down", "block_stun": "guard_down", "block_stun_2": "guard_down"}.get(clip, clip)
	if wanted in ["land", "guard_down"] and _info.clips.has(wanted) and (wanted != clip or _ticks < _info.clips[clip].ticks):
		return wanted
	return "idle"


## The jump is drawn against his speed up or down, so he stretches his legs for the floor however he got into the air.
func _jump_tick(f: Dictionary) -> float:
	return clampf((_info.clips.jump.speed - f.velocity.y) / _info.clips.jump.gravity * 60.0, 0.0, _info.clips.jump.ticks)


## A dodge turns him the way he goes, and back to the aim while he brakes.
func _yaw_for(f: Dictionary) -> float:
	if f.state in FALLING:
		return _fall_yaw
	if f.state == "floor_roll":
		return lerp_angle(_roll_yaw, f.facing, smoothstep(ROLL_TURNS[_roll][0], ROLL_TURNS[_roll][1], f.ticks))
	if f.state != "dodge" or _glides_back(f):
		return f.facing
	var way := _flat_speed(f)
	return atan2(way.x, way.y) if way.length() > 0.1 else lerp_angle(_yaw, f.facing, 0.3)


## On his back he goes the way his feet point, or over his shoulders; to the side the shoulders are closer.
## Pushed against a wall he goes nowhere, and rolls over his shoulders the way he lies.
func _choose_roll(way: Vector2) -> void:
	if way.length() < 0.05:
		way = -Vector2(sin(_yaw), cos(_yaw))
	var ahead := way.dot(Vector2(sin(_yaw), cos(_yaw))) > 0.3 * way.length()
	_roll = "floor_roll_front" if ahead else "floor_roll"
	_roll_yaw = atan2(way.x, way.y) if ahead else atan2(-way.x, -way.y)


func _glides_back(f: Dictionary) -> bool:
	var way := _flat_speed(f)
	if way.length() < 0.1: # braking: as it began
		return clip == "dodge_back"
	return _info.clips.has("dodge_back") and way.normalized().dot(Vector2(sin(f.facing), cos(f.facing))) < BACK


func _face(yaw: float, sudden: bool) -> void:
	_prev_yaw = yaw if sudden else _yaw
	_yaw = yaw
	if sudden:
		_yaw_shift = angle_difference(yaw, _shown_yaw)


static func _flat_speed(f: Dictionary) -> Vector2:
	return Vector2(f.velocity.x, f.velocity.z)


## Clip ticks per tick of the rules. The run keeps step with the ground, so the feet don't slide.
func _pace(f: Dictionary) -> float:
	if clip != "run":
		return 1.0
	return _flat_speed(f).length() / _info.clips.run.speed * (-1.0 if _runs_backwards(f) else 1.0)


## Backwards is the same run played in reverse.
static func _runs_backwards(f: Dictionary) -> bool:
	var way := _flat_speed(f)
	return f.state == "free" and way.dot(Vector2(sin(f.facing), cos(f.facing))) < -0.3 * way.length()


func _hips_for(f: Dictionary) -> float:
	if clip != "run":
		return 0.0
	var way := _flat_speed(f) * (-1.0 if _runs_backwards(f) else 1.0)
	return angle_difference(f.facing, atan2(way.x, way.y)) * HIPS_TURN


func _turn_hips() -> void:
	if absf(_hips) < 0.01:
		return
	var root := _skeleton.find_bone("root")
	var pelvis := _skeleton.find_bone("pelvis")
	var chest := _skeleton.find_bone("chest")
	var root_turn := Quaternion(Vector3.UP, _hips) * _skeleton.get_bone_pose_rotation(root)
	_skeleton.set_bone_pose_rotation(root, root_turn)
	var below := root_turn * _skeleton.get_bone_pose_rotation(pelvis)
	_skeleton.set_bone_pose_rotation(chest, below.inverse() * Quaternion(Vector3.UP, -_hips) * below * _skeleton.get_bone_pose_rotation(chest))
	_feet.turn_legs(_hips / HIPS_TURN - _hips)


## Remembers the pose on show and how fast each bone moves in it.
func _keep_pose() -> void:
	_feet.undo()
	var count := _skeleton.get_bone_count()
	for kept: Array in [_old_turns, _old_places, _turning, _moving]:
		kept.resize(count)
	for i in count:
		_old_turns[i] = _skeleton.get_bone_pose_rotation(i)
		_old_places[i] = _skeleton.get_bone_pose_position(i)
	_turning.fill(Vector3.ZERO)
	_moving.fill(Vector3.ZERO)
	_turns_off.clear()
	if clip.is_empty() or shown_ticks < 1.0:
		return
	var before: Array[Transform3D] = []
	_player.seek((shown_ticks - 1.0) / 60.0, true)
	for i in count:
		before.append(_skeleton.get_bone_pose(i))
	_player.seek(shown_ticks / 60.0, true)
	for i in count:
		_turning[i] = _as_vector(_skeleton.get_bone_pose_rotation(i) * before[i].basis.get_rotation_quaternion().inverse()) * 60.0
		_moving[i] = (_skeleton.get_bone_pose_position(i) - before[i].origin) * 60.0


## Out of the old pose into the new clip. Every bone first carries on the way it was moving, so nothing stops dead.
func _flow_from_old_pose(delta: float) -> void:
	_blend_left = maxf(_blend_left - delta, 0.0)
	if _blend_left == 0.0:
		return
	var count := _old_turns.size()
	if _turns_off.is_empty():
		_turns_off.resize(count)
		_places_off.resize(count)
		for i in count:
			_turns_off[i] = _as_vector(_old_turns[i] * _skeleton.get_bone_pose_rotation(i).inverse())
			_places_off[i] = _old_places[i] - _skeleton.get_bone_pose_position(i)
			_turning[i] = _turning[i].limit_length(CARRY_ON / _blend)
			_moving[i] = _moving[i].limit_length(CARRY_ON / _blend)
	var gone := _blend - _blend_left
	var left := _blend_left / _blend
	var old := left * left * (3.0 - 2.0 * left)
	var on := gone * left * left
	for i in count:
		var off := _turns_off[i] * old + _turning[i] * on
		var angle := off.length()
		if angle > 0.0001:
			_skeleton.set_bone_pose_rotation(i, Quaternion(off / angle, angle) * _skeleton.get_bone_pose_rotation(i))
		_skeleton.set_bone_pose_position(i, _skeleton.get_bone_pose_position(i) + _places_off[i] * old + _moving[i] * on)


## A turn as its axis, as long as its angle, the short way round.
static func _as_vector(turn: Quaternion) -> Vector3:
	var short := turn if turn.w >= 0.0 else -turn
	return short.get_axis() * short.get_angle() if short.w < 0.9999999 else Vector3.ZERO


## Which way the blade moves right now, in the arena. Zero when it isn't cutting.
func cut_way() -> Vector3:
	for cut: Dictionary in _info.trails.get(clip, {}).get("cuts", []):
		var points: Array = cut.points
		if _ticks < points[0][0] - 1.0 or _ticks > points[-1][0]:
			continue
		var i := clampi(roundi((_ticks - points[0][0]) / (points[1][0] - points[0][0])), 2, points.size() - 3)
		var from: Array = points[i - 2]
		var to: Array = points[i + 2]
		return _figure.global_basis * Vector3(to[1] - from[1], to[2] - from[2], to[3] - from[3]).normalized()
	return Vector3.ZERO


## Strikes with a fist, an elbow, a knee or a foot, not with a blade.
func is_blunt() -> bool:
	return _info.trails.get(clip, {}).get("blunt", false)


## Metres between two blades that strike together, 0 for a single one.
func blades_apart() -> float:
	return _info.trails.get(clip, {}).get("apart", 0.0)


## The streak the blade leaves over its last few ticks, and the wide faint arc that stays behind it.
func _draw_trail() -> void:
	_trail.clear_surfaces()
	_arc.clear_surfaces()
	var path: Dictionary = _info.trails.get(clip, {})
	_burn(path.get("burns", []))
	if path.is_empty():
		return
	for cut: Dictionary in path.cuts:
		_draw_cut(cut.points, path.span, cut.stays)
		_draw_arc(cut.points)
	for ring: Array in path.get("rings", []):
		_draw_ring(Vector3(ring[1], ring[2], ring[3]), (shown_ticks - ring[0]) / RING_STAYS, ring[4] if ring.size() > 4 else 1.0)


## Her lights and the line round her armour burn from the first of these ticks to the second, and all through Overdrive.
func _burn(ticks: Array) -> void:
	var how := 0.0
	if not ticks.is_empty():
		how = clampf(minf(shown_ticks - ticks[0], ticks[1] - shown_ticks) / FLARE, 0.0, 1.0)
	how = maxf(how, _power * POWER_BURNS)
	_skin.set_shader_parameter("burn", how)
	_outline.set_shader_parameter("burn", how)


## As long as Overdrive lasts her lights stay on and the tips of her hair glow. The strike that ends it takes them along.
## Any other skill makes her hair glow too, as long as the rules say: the next skill is an empowered one, and that puts it out.
## In the rules it glows from the press, here from the moment her strike lands. The lights and the copies stay the sign of Overdrive.
func _glow(delta: float) -> void:
	var path: Dictionary = _info.trails.get(clip, {})
	var out: Array = path.get("fades", [])
	if out.is_empty():
		_power = move_toward(_power, clampf(_overdrive / POWER_ENDS, 0.0, 1.0), delta / POWER_COMES)
	else:
		_power = clampf((out[1] - shown_ticks) / (out[1] - out[0]), 0.0, 1.0)
	_embers = _lit if shown_ticks >= path.get("kindles", 0.0) else minf(_embers, _lit)
	_ember_glow = move_toward(_ember_glow, minf(_embers / POWER_ENDS, 1.0), delta / POWER_COMES)
	_skin.set_shader_parameter("power", maxf(_power, _ember_glow))


## The longer she holds, the further up her arm it burns and the brighter. Her strike takes the light along.
func _light_the_arm(delta: float) -> void:
	var path: Dictionary = _info.trails.get(clip, {})
	var until: float = path.get("arm", -1.0)
	var both: Array = path.get("arms", [])
	_both_arms = not both.is_empty() or _both_arms and _charge > 0.0 and until < 0.0 and _state != "charging"
	if _state == "charging" and _info.clips.charging.lights:
		_charge = shown_ticks / _info.clips.charging.ticks
	elif not both.is_empty():
		_charge = clampf(minf((shown_ticks - both[0]) / (both[1] - both[0]), 1.0 - (shown_ticks - both[2]) / ARM_FADES), 0.0, 1.0)
	elif until >= 0.0:
		_charge = clampf(1.0 - (shown_ticks - until) / ARM_FADES, 0.0, 1.0)
	else:
		_charge = maxf(_charge - delta / ARM_LETS_GO, 0.0)
	for paint: ShaderMaterial in [_skin, _outline]:
		paint.set_shader_parameter("charge", _charge)
		paint.set_shader_parameter("charge_left", _charge if _both_arms else 0.0)


## Blue-white all over while a shock holds him, orange while he burns, and it fades when that lets go. Steady, because a body that flickers hurts the eyes.
func _show_shock(delta: float) -> void:
	if _shock or _burns:
		_shock_glow = BURN_GLOWS if _burns else SHOCK_GLOWS
	else:
		_shock_glow = maxf(_shock_glow - delta / SHOCK_FADES, 0.0)
	for paint: ShaderMaterial in [_skin, _outline]:
		paint.set_shader_parameter("shock", _shock_glow)


## `age` runs from 0 to 1. It opens fast, slows down and fades, with a wide faint one inside it.
func _draw_ring(center: Vector3, age: float, large: float) -> void:
	if age < 0.0 or age >= 1.0:
		return
	var size := large * (0.12 + RING_OPENS * (1.0 - pow(1.0 - age, 3.0)))
	for mesh: ImmediateMesh in [_trail, _arc]:
		var inner := size - RING_THICK * (1.0 - 0.6 * age) if mesh == _trail else size * 0.4
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 41:
			var way := Vector3(cos(TAU * i / 40.0), sin(TAU * i / 40.0), 0.0)
			mesh.surface_set_uv(Vector2(0.0, 1.0 - age))
			mesh.surface_add_vertex(center + way * size)
			mesh.surface_set_uv(Vector2(1.0, 1.0 - age))
			mesh.surface_add_vertex(center + way * inner)
		mesh.surface_end()


## One cut: [tick, tip x y z, inner x y z] for evenly spaced ticks. It `stays` for some ticks before it fades.
func _draw_cut(points: Array, span: float, stays: float) -> void:
	var now := minf(shown_ticks, maxf(points[-1][0], shown_ticks - stays))
	var end := minf(now, points[-1][0])
	var fade := 1.0 - (now - end) / TRAIL_FADE
	var gap: float = points[1][0] - points[0][0]
	var first := maxi(ceili((now - span - points[0][0]) / gap), 0)
	var last := floori((end - points[0][0]) / gap + 0.01)
	if fade <= 0.0 or last - first < 1:
		return
	_trail.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(first, last + 1):
		var p: Array = points[i]
		var age := float(i - first) / (last - first)
		var tip := Vector3(p[1], p[2], p[3])
		_trail.surface_set_uv(Vector2(0.0, age))
		_trail.surface_add_vertex(tip)
		_trail.surface_set_uv(Vector2(1.0, age))
		_trail.surface_add_vertex(tip.lerp(Vector3(p[4], p[5], p[6]), TRAIL_WIDTH * pow(age, 1.1) * fade))
	_trail.surface_end()


## The same way of the blade, wider and fainter: every spot fades by itself.
func _draw_arc(points: Array) -> void:
	var gap: float = points[1][0] - points[0][0]
	var first := maxi(ceili((shown_ticks - ARC_STAYS - points[0][0]) / gap), 0)
	var last := mini(floori((shown_ticks - points[0][0]) / gap + 0.01), points.size() - 1)
	if last - first < 2:
		return
	_arc.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(first, last + 1):
		var p: Array = points[i]
		var fresh: float = 1.0 - (shown_ticks - p[0]) / ARC_STAYS
		var tip := Vector3(p[1], p[2], p[3])
		_arc.surface_set_uv(Vector2(0.0, fresh))
		_arc.surface_add_vertex(tip)
		_arc.surface_set_uv(Vector2(1.0, fresh))
		_arc.surface_add_vertex(tip.lerp(Vector3(p[4], p[5], p[6]), ARC_WIDTH))
	_arc.surface_end()


func _paint(palette: Array) -> void:
	var tones := Image.create_empty(8, palette.size(), false, Image.FORMAT_RGB8)
	var surface := PackedVector2Array()
	for y in palette.size():
		surface.append(Vector2(palette[y].shine, palette[y].glow))
		for x in 8:
			tones.set_pixel(x, y, Color(palette[y].tones[x]))
	_outline.shader = OutlineShader
	_skin.shader = FigureShader
	_skin.next_pass = _outline
	for material: ShaderMaterial in [_skin, _outline]:
		material.set_shader_parameter("surface", surface)
		material.set_shader_parameter("tones", ImageTexture.create_from_image(tones))
	for part: MeshInstance3D in _figure.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _skin


func _add_trail(colors: Array) -> void:
	_outline.set_shader_parameter("light", Color(colors[1]))
	_skin.set_shader_parameter("gold", Color(colors[1]))
	for mesh: ImmediateMesh in [_arc, _trail]:
		var streak := MeshInstance3D.new()
		var paint := ShaderMaterial.new()
		paint.shader = TrailShader
		for i in 3:
			paint.set_shader_parameter(["outer", "middle", "core"][i], Color(colors[i]))
		paint.set_shader_parameter("faint", mesh == _arc)
		paint.render_priority = 0 if mesh == _arc else 1
		streak.mesh = mesh
		streak.material_override = paint
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_figure.add_child(streak)


## Coat and scarf swing after the body by themselves, and come back to where they are drawn.
func _add_springs() -> void:
	_skeleton.add_child(_springs)
	var own: Dictionary = _info.get("swing", {"cloth": {}, "body": {}})
	var limbs: Array[NodePath] = []
	for part: Array in BODY:
		var limb := SpringBoneCollisionCapsule3D.new()
		_springs.add_child(limb)
		limbs.append(_springs.get_path_to(limb))
		limb.bone_name = part[0]
		limb.radius = own.body.get(part[0].get_slice(".", 0), part[1])
		limb.height = part[2]
		limb.position_offset = Vector3(0, 0, part[3])
		limb.rotation_offset = Quaternion(Vector3.RIGHT, PI / 2.0) # a capsule stands along y, a bone along z
	for bone: String in _info.cloth:
		var feel: Array = own.cloth.get(bone, CLOTH[bone])
		var air := Node3D.new()
		air.top_level = true
		add_child(air)
		_airs[air] = feel[3]
		for strip: Array in _info.cloth[bone]:
			var i := _springs.setting_count
			_springs.setting_count = i + 1
			_springs.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
			_springs.set_center_node(i, _springs.get_path_to(air))
			var first := _skeleton.find_bone(strip[0])
			for held: int in feel[4]:
				first = _skeleton.get_bone_children(first)[0]
			_springs.set_root_bone_name(i, _skeleton.get_bone_name(first))
			_springs.set_end_bone_name(i, strip[1])
			_springs.set_stiffness(i, feel[0])
			_springs.set_drag(i, feel[1])
			_springs.set_radius(i, feel[2])
			_springs.set_enable_all_child_collisions(i, false)
			_springs.set_collision_count(i, STOPPED_BY[bone].size())
			for c: int in STOPPED_BY[bone].size():
				_springs.set_collision_path(i, c, limbs[STOPPED_BY[bone][c]])


func _add_ring(color: Color) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.8
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.mesh = torus
	_ring.material_override = paint
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
