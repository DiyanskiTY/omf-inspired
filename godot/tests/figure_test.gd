extends SceneTree
## Checks a converted 3D figure (tools/figures/export.py) against the rules and the drawing.
##   godot --headless --path godot -s res://tests/figure_test.gd

const FigureFighter := preload("res://scripts/figure_fighter.gd")
const ROBOTS := ["striker", "vex"]
const BLADE := 0.99 # metres from the hand to the tip, tools/sprites/fx.py
const FOREARM := 0.31 # metres, tools/sprites/poses.py
const TOE := Vector3(0, 0.16, -0.092) # of the sole, seen from the ankle, tools/sprites/poses.py
const HEEL := Vector3(0, -0.09, -0.092)

const WAY_BACK := 10 # ticks, the end of a move in which he returns to his stance
const ELBOW_SNAP := 0.10 # metres an elbow may move in a tick on top of what its hand does

## Once the last cut is done the sword goes the short way into his stance (docs/MOVES.md, rule 4): what it may swing
## on top of that, in degrees and seen from his hips, and how far the tip may climb again above where it hangs then.
const DETOUR := 90.0
const CLIMB := 0.5
const HANGING_TIP := 0.42

const HAT := [Vector2(0, 0.186), Vector2(0.15, 0.091), Vector2(0.30, 0.058)] # radius and height of its shell, tools/sprites/striker_look.py
const BRUSH := 4 # ticks in a row the sword or an arm may pass through its brim

## What Vex strikes with: the bone that arrives.
const HER_STRIKES := {"v_jab": "fingers.L", "v_elbow": "forearm.R", "v_kick": "foot.R", "v_heel": "foot.R",
	"v_body": "fingers.R", "v_knee": "shin.R", "v_heavy": "forearm.R", "v_heavy2": "fingers.R", "v_reach": "fingers.R",
	"v_air1": "fingers.L", "v_air2": "fingers.R", "v_axe": "foot.R", "v_axe_a": "foot.R",
	"v_stab": "blade.2", "v_palm": "fingers.R", "v_inner": "fingers.R", "v_blade": "blade.2", "v_cross": "blade.2", "v_blade_air": "blade.2", "v_overdrive": "fingers.R", "v_jam": "fingers.L", "v_od_finisher": "foot.R"}
const CAMERA := Vector3(-0.5, 5.9, -6.93) # scripts/chase_camera.gd: 8 m back, 30 degrees down, half a metre to her right
const SILK := 0.08 # metres round one strip of her sash and panels that count as covered: half its width and some swing
const KNEE_BACK := 30.0 # degrees
## Moving over the floor while every foot on it slips faster than this, in metres a tick, is gliding.
const GRIP := 0.015
## Metres a move may glide in all, and the dashes that travel faster than legs can step.
const GLIDES := 0.12
const HOPS := 0.20 # metres he may hop in a quick turn
const SKIMS := {"striker": ["razor_spin", "blade_storm"], "vex": ["v_phase", "v_overdrive", "v_od_finisher"]}
const KNEE_SNAP := 0.20 # metres a knee may move in a tick on top of what its foot does, while the feet are held
## Ticks of all his moves in which a leg, and the sheath, may still pass the swinging coat: in the fastest turns the
## cloth lags behind.
const COAT_LAGS := {"leg": 0.04, "sheath": 0.03}
const HER_DETOUR := 0.35 # metres a limb may go on top of the straight way back into her stance

## The moves that cut with a blade; what R of Striker sends off flies on its own.
const FLYING := ["sonic_blade", "sonic_blade_charged", "sonic_blade_air"]
const HER_BLADE := ["v_blade", "v_cross", "v_blade_air", "v_stab"]
const NEXT_TO := 1.5 # metres to an enemy in reach
const SIDES := 75 # degrees to each side the owner looks at: further round only the spins have to hit
const CHEST := 0.35 # metres round the middle of an enemy that are clearly body

var failures := 0
var _timing := {} # move -> [startup, active, whole length, hits] in the rules


func _initialize() -> void:
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _run() -> void:
	var asked := OS.get_cmdline_user_args() # `-- vex` tests one fighter only
	for robot: String in ROBOTS:
		if not asked.is_empty() and robot not in asked:
			continue
		var f := {"robot": robot, "state": "free", "move": "", "frame": 0, "startup": 0, "active": 0, "combo_hits": 0, "ticks": 0, "facing": 0.0, "grounded": true, "frozen": false,
			"velocity": Vector3.ZERO, "position": Vector3.ZERO, "prev_position": Vector3.ZERO}
		var v := FigureFighter.new()
		root.add_child(v)
		v.setup(f, Color.WHITE)
		await process_frame
		_moves_match_the_rules(robot, v)
		_states(robot, v, f)
		_jumps(robot, v, f)
		_stands_and_leaps(robot, v, f)
		if robot == "striker":
			_blade_follows_the_drawing(robot, v, f)
			_moves_look_right(robot, v, f)
			_moves_flow(robot, v, f)
			_elbows_do_not_snap(robot, v, f)
			_every_hit_has_its_cut(robot, v, f)
			_sword_goes_the_short_way(robot, v, f)
			_sweep_is_low_and_thrust_stands(robot, v, f)
			_strikes_end_on_the_floor(robot, v, f)
			_wears_the_hat(robot, v, f)
			_dashes(robot, v, f)
			_arms_trail(robot, v, f)
			_coat_gives_way(robot, v, f)
		else:
			_springs_to_her_feet(robot, v, f)
			_strikes_land(robot, v, f)
			_strikes_flow(robot, v, f)
			_strings_hang_together(robot, v, f)
			_fights_in_the_air(robot, v, f)
			_hands_are_ready(robot, v, f)
			_fist_can_be_seen(robot, v, f)
			_turns_over(robot, v, f)
			_slips_past(robot, v, f)
			_blade_comes_and_goes(robot, v, f)
			_stabs_with_both(robot, v, f)
			_pushes_twice(robot, v, f)
			_jams_both_arms(robot, v, f)
			_ends_on_one_knee(robot, v, f)
			_swipes_across(robot, v, f)
			_cuts_back_low(robot, v, f)
			await _overdrive_shows(robot, v, f)
			_hair_glows_after_a_skill(robot, v, f)
		_swords_hit_what_they_cross(robot, v, f)
		_takes_hits(robot, v, f)
		_reacts_to_the_blow(robot, v, f)
		_is_shocked(robot, v, f)
		_rolls_away(robot, v, f)
		_rolls_against_a_wall(robot, v, f)
		_feet_grip_the_floor(robot, v, f, 1.0)
		_feet_grip_the_floor(robot, v, f, -0.7)
		await _cloth_swings_and_rests(robot, v, f)
		await _ghosts_go_away(robot, v, f)
		_stands_while_holding(robot, v, f)
		_runs_every_way(robot, v, f)
		_runs_every_way(robot, v, f, true)
		_no_move_glides(robot, v, f)
		_arm_lights_up(robot, v, f)
	print("%d failures" % failures)
	quit(1 if failures else 0)


## Every move in the rules has a clip of exactly its length.
func _moves_match_the_rules(robot: String, v: FigureFighter) -> void:
	var text := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../assets/robots/%s.ron" % robot))
	var number := func(part: String, key: String) -> int:
		var found := RegEx.create_from_string("\\b%s:\\s*(\\d+)" % key).search(part)
		return int(found.get_string(1)) if found else 0
	var moves := text.split("id: \"").slice(1)
	_timing.clear()
	var wrong := []
	var count := 0
	for part in moves:
		if not "startup:" in part:
			continue
		count += 1
		var id := part.get_slice("\"", 0)
		var length: int = number.call(part, "startup") + number.call(part, "active") + number.call(part, "recovery")
		_timing[id] = [number.call(part, "startup"), number.call(part, "active"), length, maxi(number.call(part, "hits"), 1)]
		if v._info.clips.get("move_" + id, {}).get("ticks", -1) != length:
			wrong.append("%s (%d)" % [id, length])
	check("%s: the run is made for the walking speed in the rules" % robot, is_equal_approx(v._info.clips.run.speed, float(text.get_slice("walk_speed:", 1))))
	check("%s: all %d moves have a clip of the right length %s" % [robot, count, wrong], count > 10 and wrong.is_empty())


## While a move can hit, its blade passes in front; no move sinks into the floor, and each ends standing upright.
func _moves_look_right(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var behind := []
	var fallen := []
	var lowest := 9.0
	for id: String in _timing:
		var startup: int = _timing[id][0]
		var in_front := false
		for frame in range(1, _timing[id][2] + 1):
			_pose(v, f, "attack", id, frame)
			var tip := _bone(v, "sword") * Vector3(0, 0, BLADE)
			if frame > startup and frame <= startup + _timing[id][1] + 1:
				in_front = in_front or (tip.z > 1.0 and absf(tip.x) < tip.z)
			for bone in ["head", "pelvis", "forearm.R", "forearm.L", "shin.R", "shin.L"]:
				lowest = minf(lowest, _bone(v, bone).origin.y)
			for foot in ["foot.R", "foot.L"]:
				lowest = minf(lowest, (_bone(v, foot) * TOE).y)
		if not in_front:
			behind.append(id)
		if _bone(v, "root").basis.y.normalized().dot(Vector3.BACK) < 0.99:
			fallen.append(id)
	check("%s: the blade is in front while a move can hit %s" % [robot, behind], behind.is_empty())
	check("%s: every move ends upright and facing ahead %s" % [robot, fallen], fallen.is_empty())
	check("%s: no move sinks into the floor (down to %.1f cm)" % [robot, lowest * 100.0], lowest > -0.03)


## The body never turns so fast that the eye loses it, and no move stops dead.
func _moves_flow(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var fastest := 0.0
	var spinning := ""
	var longest := 0
	var standing := ""
	for id: String in _timing:
		var turned := Basis.IDENTITY
		var places: Array[Vector3] = []
		var still := 0
		for frame in range(1, _timing[id][2] + 1):
			_pose(v, f, "attack", id, frame)
			var now := _bone(v, "pelvis").basis.orthonormalized()
			var here: Array[Vector3] = [_bone(v, "sword") * Vector3(0, 0, BLADE)]
			for bone in ["head", "chest", "pelvis", "forearm.R", "forearm.L", "shin.R", "shin.L"]:
				here.append(_bone(v, bone).origin)
			if frame > 1:
				var turn := rad_to_deg((now * turned.inverse()).get_rotation_quaternion().get_angle())
				turn = minf(turn, 360.0 - turn)
				if turn > fastest:
					fastest = turn
					spinning = "%s, tick %d" % [id, frame]
				var moved := 0.0
				for i in here.size():
					moved = maxf(moved, here[i].distance_to(places[i]))
				still = still + 1 if moved < 0.006 else 0
				if still > longest:
					longest = still
					standing = "%s, tick %d" % [id, frame]
			turned = now
			places = here
	check("%s: the body turns at most %.0f degrees a tick (%s)" % [robot, fastest, spinning], fastest <= 51.0)
	check("%s: no move stands dead still for more than %d ticks (%s)" % [robot, longest, standing], longest <= 3)


## No elbow jumps to the other side of its arm while the hand hardly moves: not during a move,
## and on the way back to his stance in no move at all.
func _elbows_do_not_snap(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var snaps: Array[String] = []
	var worst := 0.0
	var floating: Array[String] = []
	var flips: Array[String] = []
	for id: String in _timing:
		var before := {}
		var most := 0.0
		var length: int = _timing[id][2]
		for frame in range(1, length + 1):
			_pose(v, f, "attack", id, frame)
			var chest := _bone(v, "chest").affine_inverse()
			for side: String in ["R", "L"]:
				var arm := chest * _bone(v, "forearm." + side)
				var hand := arm * Vector3(0, 0, -FOREARM)
				if before.has(side):
					var jump := arm.origin.distance_to(before[side][0]) - hand.distance_to(before[side][1])
					if frame > length - WAY_BACK:
						most = maxf(most, jump)
					if jump > ELBOW_SNAP:
						flips.append("%s.%s %.0f cm at tick %d" % [id, side, jump * 100.0, frame])
				before[side] = [arm.origin, hand]
			var below := _bone(v, "upper_arm.R").origin.y - _bone(v, "forearm.R").origin.y
			if frame > length - 8 and below < 0.10:
				floating.append("%s, tick %d" % [id, frame])
		if most > ELBOW_SNAP:
			snaps.append("%s %.0f cm" % [id, most * 100.0])
		worst = maxf(worst, most)
	check("%s: no elbow snaps on the way back to the stance (at most %.0f cm) %s" % [robot, worst * 100.0, snaps], snaps.is_empty())
	check("%s: no elbow flips over in the middle of a move %s" % [robot, flips], flips.is_empty())
	check("%s: after a strike the sword elbow comes down well below the shoulder %s" % [robot, floating], floating.is_empty())


## Moves with several hits: the blade is in front within two ticks of every single one.
func _every_hit_has_its_cut(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var missing := []
	var count := 0
	for id: String in _timing:
		var hits: int = _timing[id][3]
		if hits < 2:
			continue
		for hit in hits:
			count += 1
			var on: int = _timing[id][0] + 1 + hit * _timing[id][1] / hits
			var in_front := false
			for frame in range(on - 2, on + 3):
				_pose(v, f, "attack", id, frame)
				for part in [0.25, 0.5, 0.75, 1.0]: # the blade covers up to 90 degrees in a tick
					v.show_state(f, part, 1.0)
					var tip := _bone(v, "sword") * Vector3(0, 0, BLADE)
					in_front = in_front or (tip.z > 1.0 and absf(tip.x) < 0.5 * tip.z)
			if not in_front:
				missing.append("%s hit %d" % [id, hit + 1])
	check("%s: the blade passes in front on each of the %d hits of the spins %s" % [robot, count, missing], count > 10 and missing.is_empty())


## After the last cut: no flick, no twirl, no detour on the way into the stance.
func _sword_goes_the_short_way(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var wandering: Array[String] = []
	var most := 0.0
	var highest := 0.0
	for id: String in _timing:
		var done: int = _timing[id][0] + _timing[id][1]
		var from := float(done)
		for cut: Dictionary in v._info.trails["move_" + id].cuts:
			if cut.points[0][0] > done:
				wandering.append("%s draws a cut that hits nothing" % id)
			else:
				from = maxf(from, cut.points[-1][0])
		var first := Vector3.ZERO
		var last := Vector3.ZERO
		var swing := 0.0
		var climb := 0.0
		var lowest := 9.0
		for frame in range(ceili(from) + 1, _timing[id][2] + 1):
			_pose(v, f, "attack", id, frame)
			var sword := _bone(v, "sword")
			var tip := sword * Vector3(0, 0, BLADE)
			var now := (tip - sword.origin).normalized().rotated(Vector3.UP, -_heading(v, "pelvis"))
			lowest = minf(lowest, tip.y)
			climb = maxf(climb, tip.y - maxf(lowest, HANGING_TIP))
			if first == Vector3.ZERO:
				first = now
			else:
				swing += rad_to_deg(last.angle_to(now))
			last = now
		var detour := swing - rad_to_deg(first.angle_to(last))
		if detour > DETOUR or climb > CLIMB:
			wandering.append("%s swings %.0f degrees too far, tip up %.2f m" % [id, detour, climb])
		most = maxf(most, detour)
		highest = maxf(highest, climb)
	check("%s: after the last cut the sword goes the short way into his stance (at most %.0f degrees extra, tip up %.2f m) %s" % [robot, most, highest, wandering], wandering.is_empty())


## Whoever the drawn arc of a blade passes through is hit by the rules too, also to the side.
func _swords_hit_what_they_cross(robot: String, v: FigureFighter, _f: Dictionary) -> void:
	var enemy := _rules("striker")
	var tall := float(enemy.get_slice("height:", 1))
	var wide := float(enemy.get_slice("radius:", 1))
	var missed: Array[String] = []
	var crossed := 0
	var swings := _timing.keys().filter(func(id: String) -> bool: return id in HER_BLADE if robot == "vex" else id not in FLYING)
	for id: String in swings:
		var part := _rules(robot).get_slice("id: \"%s\"" % id, 1).get_slice("MoveDef(", 0)
		var ball := RegEx.create_from_string("hitbox: \\(forward: ([\\d.]+), up: ([\\d.]+), radius: ([\\d.]+), arc: ([\\d.]+)").search(part)
		var arc := float(ball.get_string(4)) if ball else 0.0
		for degrees in range(-180, 180, 5):
			if absi(degrees) > SIDES and arc < 180.0:
				continue
			var way := Vector3(sin(deg_to_rad(degrees)), 0, cos(deg_to_rad(degrees)))
			var through := false
			for cut: Dictionary in v._info.trails["move_" + id].cuts:
				for p: Array in cut.points:
					for i in 11: # from the tip in
						var spot := Vector3(p[1], p[2], p[3]).lerp(Vector3(p[4], p[5], p[6]), i / 10.0)
						through = through or (spot.y < tall and Vector2(spot.x - way.x * NEXT_TO, spot.z - way.z * NEXT_TO).length() < CHEST)
			if not through:
				continue
			crossed += 1
			var turn := deg_to_rad(clampf(degrees, -arc, arc))
			var at: Vector3 = Vector3(sin(turn), 0, cos(turn)) * float(ball.get_string(1)) + Vector3.UP * float(ball.get_string(2)) if ball else Vector3.ZERO
			var body := way * NEXT_TO + Vector3.UP * clampf(at.y, wide, tall - wide)
			if ball == null or at.distance_to(body) > float(ball.get_string(3)) + wide:
				missed.append("%s at %d" % [id, degrees])
	check("%s: whoever the blade passes through is hit, in all %d swings and up to %d degrees to the side (%d places, missed: %s)" % [robot, swings.size(), SIDES, crossed, missed], crossed > swings.size() * 5 and missed.is_empty())


## L L R: once he is down the blade never comes up again. Hold R: a thrust from a standing back foot, no kick.
func _sweep_is_low_and_thrust_stands(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var tip := 0.0
	for frame in range(6, _timing["sweep"][2] + 1):
		_pose(v, f, "attack", "sweep", frame)
		tip = maxf(tip, (_bone(v, "sword") * Vector3(0, 0, BLADE)).y)
	check("%s: L L R, the blade stays low from the sweep to his stance (at most %.2f m)" % [robot, tip], tip < 0.6)
	var foot := 0.0
	for frame in range(1, _timing["breaker"][2] + 1):
		_pose(v, f, "attack", "breaker", frame)
		foot = maxf(foot, (_bone(v, "foot.L") * TOE).y)
	check("%s: hold R, the back foot only steps and never kicks (toes at most %.0f cm up)" % [robot, foot * 100.0], foot < 0.10)


## One tick. `seconds`: how long it lasts for the soft change from one clip to the next; 1.0 skips that.
func _pose(v: FigureFighter, f: Dictionary, state: String, move := "", frame := 0, seconds := 1.0) -> void:
	f.state = state
	f.move = move
	f.frame = frame
	v.on_tick(f)
	v.show_state(f, 1.0, seconds)


func _bone(v: FigureFighter, bone: String) -> Transform3D:
	return v._skeleton.get_bone_global_pose(v._skeleton.find_bone(bone))


## Where a bone's front points, seen from above. The figures are drawn with y as the front.
func _heading(v: FigureFighter, bone: String) -> float:
	var front := _bone(v, bone).basis.y
	return atan2(front.x, front.z)


## The skeleton in Godot holds the blade where the drawing had it, tick by tick.
func _blade_follows_the_drawing(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var worst := 0.0
	var count := 0
	for clip: String in v._info.trails:
		var drawn: Array = []
		for cut: Dictionary in v._info.trails[clip].cuts:
			drawn.append_array(cut.points)
		for p: Array in drawn:
			if absf(p[0] - roundf(p[0])) > 0.01:
				continue
			_pose(v, f, "attack", clip.trim_prefix("move_"), roundi(p[0]) + 1)
			var sword := _bone(v, "sword")
			worst = maxf(worst, (sword * Vector3(0, 0, BLADE)).distance_to(Vector3(p[1], p[2], p[3])))
			count += 1
	check("%s: the blade is where it was drawn in %d frames (%.1f mm off at most)" % [robot, count, worst * 1000.0], count > 50 and worst < 0.005)


func _states(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var missing := []
	for state in ["guard", "block_stun", "dodge", "hit_stun", "guard_broken", "launched", "knockdown", "get_up", "charging", "skill_charging", "burst", "pursuit"]:
		_pose(v, f, state)
		if v.clip != state:
			missing.append(state)
	check("%s: every state has a clip %s" % [robot, missing], missing.is_empty())

	if robot == "striker":
		_pose(v, f, "free")
		var drop := {}
		for side: String in ["R", "L"]:
			drop[side] = -(_bone(v, "forearm." + side).basis * Vector3(0, 0, -FOREARM)).y
		check("%s: standing, both arms hang down: hands %.2f and %.2f m below the elbows" % [robot, drop.R, drop.L], v.clip == "idle" and minf(drop.R, drop.L) > 0.1)

	# Running sideways turns the hips, not the chest.
	var turns := {}
	for way: Vector3 in [Vector3(0, 0, 5), Vector3(-5, 0, 0)]:
		f.velocity = Vector3.ZERO
		_pose(v, f, "free")
		f.velocity = way
		for i in 5: _pose(v, f, "free")
		turns[way] = [_heading(v, "root"), _heading(v, "chest")]
	var hips := rad_to_deg(angle_difference(turns.values()[0][0], turns.values()[1][0]))
	var chest := rad_to_deg(angle_difference(turns.values()[0][1], turns.values()[1][1]))
	check("%s: running to the right turns the hips %d degrees and the chest %d" % [robot, roundi(hips), roundi(chest)], v.clip == "run" and absf(hips + 54.0) < 2.0 and absf(chest) < 2.0)

	# A fall turns the figure away from the attacker; the rules' facing stays.
	f.velocity = Vector3.ZERO
	_pose(v, f, "launched")
	v.take_hit({"position": Vector3(3, 0, 0)}, f)
	_pose(v, f, "launched")
	check("%s: a launched fighter falls away from the attacker" % robot, absf(angle_difference(v._shown_yaw, PI / 2.0)) < 0.01)


## Up with a knee bent, down with both legs reaching for the floor but the knees still soft (owner: not stiff), then the knees take the fall and the feet stay put.
func _jumps(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var rules := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../assets/robots/%s.ron" % robot))
	var number := func(what: String) -> float: return float(rules.get_slice(what + ": ", 1).get_slice(",", 0))
	var speed: float = number.call("jump_velocity")
	var gravity: float = number.call("gravity")
	var ticks := roundi(2.0 * speed / gravity * 60.0)
	f.velocity = Vector3.ZERO
	f.grounded = true
	for i in 20: _pose(v, f, "free")
	var bend := {}
	var least := {}
	var turned := 0.0
	var before := {}
	f.grounded = false
	for t in ticks + 1:
		f.velocity = Vector3(0, speed - gravity * t / 60.0, 0)
		_pose(v, f, "free")
		bend[t] = maxf(_knee(v, "R"), _knee(v, "L"))
		least[t] = minf(_knee(v, "R"), _knee(v, "L"))
		turned = maxf(turned, _elbow_jump(v, before) if t > 0 else 0.0)
	var falling := range(ticks * 3 / 4, ticks + 1).map(func(t: int) -> float: return bend[t])
	var stiffest := range(ticks * 3 / 4, ticks + 1).map(func(t: int) -> float: return least[t])
	check("%s: jumping, a knee is up at the top (%d degrees), in the last quarter both legs reach for the floor with soft knees (%d to %d degrees)" % [robot, bend[ticks / 2], stiffest.min(), falling.max()],
		v.clip == "jump" and bend[ticks / 2] > 60.0 and falling.max() < 50.0 and stiffest.min() > 25.0)
	var lowest := minf(_bone(v, "foot.R").origin.y, _bone(v, "foot.L").origin.y)

	f.grounded = true
	f.velocity = Vector3.ZERO
	var deepest := 0.0
	var slid := 0.0
	var stood := {}
	var took := 0
	for t in 30:
		_pose(v, f, "free")
		took += int(v.clip == "land")
		deepest = maxf(deepest, _knee(v, "L"))
		turned = maxf(turned, _elbow_jump(v, before))
		for side: String in ["R", "L"]:
			var at := _bone(v, "foot." + side).origin
			if t > 2 and stood.has(side):
				slid = maxf(slid, Vector2(at.x - stood[side].x, at.z - stood[side].z).length())
			elif t == 2:
				stood[side] = at
	check("%s: landing, the feet are %.2f m up, the knees give %d degrees for %d ticks, the feet slide %.1f cm" % [robot, lowest, deepest, took, slid * 100.0],
		took > 8 and v.clip == "idle" and deepest > 60.0 and slid < 0.03 and lowest > 0.0 and lowest < 0.16)
	check("%s: no elbow flips over in a jump or landing (%.0f cm)" % [robot, turned * 100.0], turned < ELBOW_SNAP)
	var drawn_for: Dictionary = v._info.clips.jump
	check("%s: the jump is drawn for the speed and gravity in the rules" % robot, drawn_for.speed == speed and drawn_for.gravity == gravity)


## The floor can end a strike in the air at any moment. The sword then swings home, it doesn't jump there.
func _strikes_end_on_the_floor(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var fastest := 0.0
	var where := ""
	for id: String in ["air1", "air2", "cross_slash"]:
		for cut_off: int in range(_timing[id][0] + _timing[id][1] + 1, _timing[id][2], 4):
			f.grounded = false
			for frame in range(1, cut_off + 1):
				_pose(v, f, "attack", id, frame)
			f.grounded = true
			f.velocity = Vector3.ZERO
			var blade := _bone(v, "sword").basis.z.normalized()
			f.state = "free"
			f.move = ""
			for t in 14:
				v.on_tick(f)
				v.show_state(f, 1.0, 1.0 / 60.0) # a tick long, _pose would skip the blend
				var now := _bone(v, "sword").basis.z.normalized()
				var angle := rad_to_deg(blade.angle_to(now))
				if angle > fastest:
					fastest = angle
					where = "%s stopped at tick %d" % [id, cut_off]
				blade = now
	check("%s: landing in the middle of a strike, the sword swings home at %.0f degrees a tick at most (%s)" % [robot, fastest, where], fastest < 50.0)


## Standing he is alive but stays on his feet. The leap after a launch is stretched out within three ticks and never a held pose.
func _stands_and_leaps(robot: String, v: FigureFighter, f: Dictionary) -> void:
	f.grounded = true
	f.velocity = Vector3.ZERO
	for i in 40: _pose(v, f, "free")
	var feet := [_bone(v, "foot.R").origin, _bone(v, "foot.L").origin]
	var slid := 0.0
	var low := INF
	var high := -INF
	var side := Vector2(INF, -INF)
	for t in int(v._info.clips.idle.ticks):
		_pose(v, f, "free")
		slid = maxf(slid, maxf(_bone(v, "foot.R").origin.distance_to(feet[0]), _bone(v, "foot.L").origin.distance_to(feet[1])))
		var hips := _bone(v, "pelvis").origin
		low = minf(low, hips.y)
		high = maxf(high, hips.y)
		side = Vector2(minf(side.x, hips.x), maxf(side.y, hips.x))
	check("%s: standing, the weight goes %.0f cm from side to side and %.0f cm up and down, the feet move %.1f cm" % [robot, (side.y - side.x) * 100.0, (high - low) * 100.0, slid * 100.0],
		slid < 0.01 and side.y - side.x > 0.05 and high - low > 0.02)

	f.grounded = false
	var before := {}
	var turned := 0.0
	var still := 0
	var longest := 0
	var foot := Vector3.INF
	var long_after_three := 0.0
	for t in 24:
		_pose(v, f, "pursuit")
		turned = maxf(turned, _elbow_jump(v, before) if t > 0 else 0.0)
		var at := _bone(v, "foot.R").origin
		still = still + 1 if at.distance_to(foot) < 0.0005 else 0
		longest = maxi(longest, still)
		foot = at
		if t == 3:
			long_after_three = _knee(v, "R")
	f.grounded = true
	check("%s: the leap after a launch, the pushing leg is stretched in three ticks (%d degrees), no elbow flips (%.0f cm), still for %d ticks at most" % [robot, long_after_three, turned * 100.0, longest],
		v.clip == "pursuit" and long_after_three < 40.0 and turned < ELBOW_SNAP and longest <= 3)


## Guarding, hit, thrown, down and up again, tick by tick as in a fight: nothing jerks, nothing stands dead still,
## nothing goes through the floor, and every reaction is over when the rules let him go.
func _takes_hits(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var sword := robot == "striker"
	var hands: Array = ["sword"] if sword else ["fingers.R", "fingers.L"]
	var tip := Vector3(0, 0, BLADE if sword else 0.0)
	var worst := {"turn": [0.0, ""], "blade": [0.0, ""], "elbow": [0.0, ""], "knee": [0.0, ""], "still": [0, ""], "deep": [9.0, ""], "stance": [0.0, ""], "rim": [9.0, ""], "hat": [0, ""]}
	var runs: Array = [["", [["guard", 60]]], ["", [["burst", 20]]], ["", [["guard_broken", 30]]], ["", [["guard_broken", 50]]]]
	for way: String in ["", "_2", "_back"]:
		for lasts: int in [8, 17, 26, 45]:
			runs.append([way, [["hit_stun", lasts]]])
		runs.append([way, [["hit_stun", 17], ["hit_stun", 20]]])
	for way: String in ["", "_2"]:
		for lasts: int in [6, 10, 18]:
			runs.append([way, [["guard", 10], ["block_stun", lasts], ["guard", 10]]])
	for up: float in [3.0, 5.0, 9.0]:
		runs.append(["", [["launched", up], ["knockdown", 50 if up < 4.0 else 30], ["get_up", 22]]])
	for run: Array in runs:
		f.velocity = Vector3.ZERO
		f.position = Vector3.ZERO
		f.prev_position = Vector3.ZERO
		f.grounded = true
		f.ticks = 0
		for i in 40: _pose(v, f, "free")
		var home := hands.map(func(bone: String) -> Vector3: return _bone(v, bone) * tip)
		v._blow = run[0]
		var story := "%s%s" % [run[1].map(func(s: Array) -> String: return "%s %d" % s), run[0]]
		var before := {}
		var knees := {}
		var was := [_bone(v, "pelvis").basis.orthonormalized(), _bone(v, hands[0]).basis.z.normalized()]
		var places: Array[Vector3] = []
		var still := 0
		var pierced := 0
		for part: Array in run[1] + [["free", 18]]:
			var flies: bool = part[0] == "launched"
			var speed: float = part[1] if flies else 0.0
			var height := 0.0
			var t := 0
			while height > 0.0 or t == 0 if flies else t < part[1]:
				f.state = part[0]
				f.ticks = 0 if flies or part[0] == "free" else part[1] - t
				f.combo_hits += 1 if t == 0 and part[0] in ["launched", "hit_stun"] else 0
				f.grounded = not flies
				f.velocity = Vector3(0, speed, 0)
				f.prev_position = Vector3(0, height, 0)
				if flies:
					speed -= 24.0 / 60.0
					height = maxf(height + speed / 60.0, 0.0)
				f.position = Vector3(0, height, 0)
				v.on_tick(f)
				v.show_state(f, 1.0, 1.0 / 60.0)
				t += 1
				var here := "%s, tick %d of %s" % [story, t, part[0]]
				var now := [_bone(v, "pelvis").basis.orthonormalized(), _bone(v, hands[0]).basis.z.normalized()]
				var turn := rad_to_deg((now[0] * was[0].inverse()).get_rotation_quaternion().get_angle())
				_note(worst.turn, minf(turn, 360.0 - turn), here)
				_note(worst.blade, rad_to_deg(now[1].angle_to(was[1])), here)
				was = now
				_note(worst.elbow, _elbow_jump(v, before), here)
				_note(worst.knee, _knee_jump(v, knees), here)
				var at: Array[Vector3] = []
				for bone: String in hands:
					at.append(_bone(v, bone) * tip)
				if sword:
					at.append(_bone(v, "sheath") * Vector3(0, 0, 0.92))
				else: # her fingertips and the points of her knees
					for side: String in ["R", "L"]:
						at.append(_bone(v, "tips." + side) * Vector3(0, 0, -0.04))
						at.append(_bone(v, "shin." + side) * Vector3(0, 0.075, 0))
				for bone: String in ["head", "chest", "pelvis", "forearm.R", "forearm.L", "shin.R", "shin.L"]:
					at.append(_bone(v, bone).origin)
				for foot: String in ["foot.R", "foot.L"]:
					at.append(_bone(v, foot) * TOE)
				var moved := INF if places.is_empty() else 0.0
				for i in places.size():
					moved = maxf(moved, at[i].distance_to(places[i]))
				still = still + 1 if moved < 0.0015 else 0
				places = at
				_note(worst.still, still, here)
				for p in at:
					_note(worst.deep, height + p.y, here, -1.0)
				if sword:
					_note(worst.rim, height + _hat_rim(v), here, -1.0)
					pierced = pierced + 1 if _through_the_hat(v) else 0
					_note(worst.hat, pierced, here)
				if part[0] == "free" and t == 1 and run[1][-1][0] != "guard":
					for i in hands.size():
						_note(worst.stance, at[i].distance_to(home[i]), here)
	f.velocity = Vector3.ZERO
	f.position = Vector3.ZERO
	f.prev_position = Vector3.ZERO
	f.grounded = true
	f.ticks = 0
	check("%s: hit, thrown or guarding, the body turns at most %.0f degrees a tick (%s)" % [robot, worst.turn[0], worst.turn[1]], worst.turn[0] < 50.0)
	check("%s: and no elbow flips (%.0f cm, %s)" % [robot, worst.elbow[0] * 100.0, worst.elbow[1]], worst.elbow[0] < ELBOW_SNAP)
	check("%s: and no knee flips (%.0f cm, %s)" % [robot, worst.knee[0] * 100.0, worst.knee[1]], worst.knee[0] < ELBOW_SNAP)
	check("%s: and he never stands dead still for more than %d ticks (%s)" % [robot, worst.still[0], worst.still[1]], worst.still[0] <= 3)
	check("%s: and nothing of him, hands, sword and sheath too, goes through the floor (%.1f cm, %s)" % [robot, worst.deep[0] * 100.0, worst.deep[1]], worst.deep[0] > -0.03)
	check("%s: when the rules let him go, his hands are back in his stance (%.0f cm off, %s)" % [robot, worst.stance[0] * 100.0, worst.stance[1]], worst.stance[0] < 0.25)
	if not sword:
		return
	check("%s: and the sword %.0f degrees a tick (%s)" % [robot, worst.blade[0], worst.blade[1]], worst.blade[0] < 60.0)
	check("%s: and his hat stays out of the floor (%.1f cm above it, %s)" % [robot, worst.rim[0] * 100.0, worst.rim[1]], worst.rim[0] > 0.0)
	check("%s: and sword and arms brush through its brim for %d ticks at most (%s)" % [robot, worst.hat[0], worst.hat[1]], worst.hat[0] <= BRUSH)


## A shock on his feet (a panel) and in the wire: stiff, arms wide, trembling, and back in his stance when it lets go.
func _is_shocked(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var worst := {"turn": [0.0, ""], "elbow": [0.0, ""], "knee": [0.0, ""], "still": [0, ""], "deep": [9.0, ""], "slip": [0.0, ""], "stance": [0.0, ""], "narrow": [9.0, ""], "low": [9.0, ""], "feet": [9.0, ""]}
	for lasts: int in [40, 26, 60]:
		_at_rest(v, f)
		var home := ["R", "L"].map(func(side: String) -> Vector3: return _hand_at(v, side))
		var before := {}
		var knees := {}
		var feet := {}
		_elbow_jump(v, before)
		_knee_jump(v, knees)
		_slip(v, feet)
		var was := _bone(v, "pelvis").basis.orthonormalized()
		var places: Array[Vector3] = []
		var still := 0
		for t in lasts + 10:
			f.state = "hit_stun" if t < lasts else "free"
			f.ticks = lasts - t if t < lasts else 0
			if t == 0: # as the game does it: the tick first, then what the arena did
				f.combo_hits += 1
			v.on_tick(f)
			if t == 0:
				v.take_shock({"burns": false, "knocked_out": false, "holds": lasts}, f, Vector3.ZERO)
			v.show_state(f, 1.0, 1.0 / 60.0)
			var here := "tick %d of %d" % [t + 1, lasts]
			var now := _bone(v, "pelvis").basis.orthonormalized()
			var turn := rad_to_deg((now * was.inverse()).get_rotation_quaternion().get_angle())
			_note(worst.turn, minf(turn, 360.0 - turn), here)
			was = now
			_note(worst.elbow, _elbow_jump(v, before), here)
			_note(worst.knee, _knee_jump(v, knees), here)
			_note(worst.slip, _slip(v, feet), here)
			var hands: Array[Vector3] = [_hand_at(v, "R"), _hand_at(v, "L")]
			var at: Array[Vector3] = hands + ([_bone(v, "head").origin, _bone(v, "pelvis").origin] as Array[Vector3])
			var moved := INF if places.is_empty() else 0.0
			for i in places.size():
				moved = maxf(moved, at[i].distance_to(places[i]))
			still = still + 1 if moved < 0.0015 else 0
			_note(worst.still, still, here)
			places = at
			for foot: String in ["foot.R", "foot.L"]:
				_note(worst.deep, (_bone(v, foot) * TOE).y, here, -1.0)
			if t in range(6, lasts - 16):
				_note(worst.narrow, hands[0].distance_to(hands[1]), here, -1.0)
				_note(worst.low, minf(hands[0].y, hands[1].y) - _bone(v, "chest").origin.y, here, -1.0)
			if t == lasts:
				for i in 2:
					_note(worst.stance, hands[i].distance_to(home[i]), here)
	check("%s: shocked, his arms are wide (%.2f m apart) and up (%.2f m above the middle of his chest) until it lets go" % [robot, worst.narrow[0], worst.low[0]], worst.narrow[0] > 0.9 and worst.low[0] > 0.0)
	check("%s: and he trembles (still for %d ticks at most, %s) but nothing flips (body %.0f degrees a tick, elbow %.0f cm at %s, knee %.0f cm)" % [robot, worst.still[0], worst.still[1], worst.turn[0], worst.elbow[0] * 100.0, worst.elbow[1], worst.knee[0] * 100.0],
		worst.still[0] <= 1 and worst.turn[0] < 50.0 and worst.elbow[0] < ELBOW_SNAP and worst.knee[0] < ELBOW_SNAP)
	check("%s: and his feet stay where they stand (%.1f cm a tick, %s) and out of the floor (%.1f cm)" % [robot, worst.slip[0] * 100.0, worst.slip[1], worst.deep[0] * 100.0], worst.slip[0] < 0.03 and worst.deep[0] > -0.03)
	check("%s: and when the rules let him go, his hands are back in his stance (%.0f cm off, %s)" % [robot, worst.stance[0] * 100.0, worst.stance[1]], worst.stance[0] < 0.25)

	_at_rest(v, f)
	f.state = "launched"
	f.grounded = false
	f.frozen = true
	f.position = Vector3(0, 0.6, 0)
	f.prev_position = f.position
	v.on_tick(f)
	v.take_shock({"burns": false, "knocked_out": false, "holds": 24}, f, Vector3(1, 0, 0))
	var clips := {}
	for t in 24:
		v.on_tick(f)
		v.show_state(f, 1.0, 1.0 / 60.0)
		clips[v.clip] = true
		for foot: String in ["foot.R", "foot.L"]:
			_note(worst.feet, (_bone(v, foot) * TOE).y, "tick %d" % t, -1.0)
	check("%s: in the wire he hangs with his back to it (%.0f degrees off), feet off the floor (%.0f cm)" % [robot, rad_to_deg(absf(angle_difference(v._shown_yaw, -PI / 2.0))), (worst.feet[0] + 0.6) * 100.0],
		clips.keys() == ["wired"] and absf(angle_difference(v._shown_yaw, -PI / 2.0)) < 0.01 and worst.feet[0] > -0.05)
	f.frozen = false
	v.on_tick(f)
	check("%s: and falls once it lets go" % robot, v._shock == "" and v.clip == "launched")
	f.grounded = true
	_at_rest(v, f)
	for i in 30:
		v.show_state(f, 1.0, 1.0 / 60.0)
	check("%s: and stops glowing" % robot, v._shock_glow == 0.0)


## Where the middle of a closed hand is.
func _hand_at(v: FigureFighter, side: String) -> Vector3:
	return _bone(v, "forearm." + side) * Vector3(0, 0, -FOREARM)


## Down on his back the hat lies over his face with its rim on the floor, in his moves nothing stays stuck in it.
func _wears_the_hat(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var worst := [0, ""]
	for move: String in _timing:
		var pierced := 0
		for frame in range(1, _timing[move][2] + 1):
			_pose(v, f, "attack", move, frame)
			pierced = pierced + 1 if _through_the_hat(v) else 0
			_note(worst, pierced, "%s, tick %d" % [move, frame])
	check("%s: in his moves sword and arms brush through the hat for %d ticks at most (%s)" % [robot, worst[0], worst[1]], worst[0] <= BRUSH)
	var rims: Array[float] = []
	var over: Array[float] = []
	for state: String in ["knockdown", "knocked_out"]:
		f.ticks = 30 if state == "knockdown" else 0
		for i in 20:
			_pose(v, f, state)
			f.ticks = maxi(f.ticks - 1, 0)
		rims.append(_hat_rim(v))
		over.append(rad_to_deg(_bone(v, "hat").basis.z.angle_to(_bone(v, "head").basis.z)))
	f.ticks = 0
	check("%s: on his back the hat lies over his face (tipped %d degrees), its rim on the floor (%.1f and %.1f cm)" % [robot, over.min(), rims[0] * 100.0, rims[1] * 100.0],
		over.min() > 30.0 and rims.min() > 0.0 and rims.max() < 0.08)


## How high the lowest point of the brim is.
func _hat_rim(v: FigureFighter) -> float:
	var hat := _bone(v, "hat")
	var low := INF
	for i in 24:
		low = minf(low, (hat * Vector3(cos(i * TAU / 24.0) * HAT[2].x, sin(i * TAU / 24.0) * HAT[2].x, HAT[2].y)).y)
	return low


## Whether sword, hilt or a forearm goes from one side of the hat to the other.
func _through_the_hat(v: FigureFighter) -> bool:
	var hat := _bone(v, "hat").affine_inverse()
	var sword := _bone(v, "sword")
	for line: Array in [[sword * Vector3(0, 0, -0.21), sword * Vector3(0, 0, BLADE)],
			[_bone(v, "forearm.R").origin, _bone(v, "forearm.R") * Vector3(0, 0, -FOREARM)], [_bone(v, "forearm.L").origin, _bone(v, "forearm.L") * Vector3(0, 0, -FOREARM)]]:
		var side := 0.0
		for i in 61:
			var p: Vector3 = hat * (line[0] as Vector3).lerp(line[1], i / 60.0)
			var r := Vector2(p.x, p.y).length()
			if r > HAT[2].x:
				side = 0.0
				continue
			var shell: float = remap(r, 0.0, HAT[1].x, HAT[0].y, HAT[1].y) if r < HAT[1].x else remap(r, HAT[1].x, HAT[2].x, HAT[1].y, HAT[2].y)
			var now := signf(p.z - shell)
			if side * now < 0.0:
				return true
			side = now
	return false


## The blow decides how he is thrown, the clip what he does in the air, and a guard is a shield.
func _reacts_to_the_blow(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var lean := {}
	for case: Array in [["right", Vector3(0, 0, 2), Vector3(-1, 0, 0)], ["left", Vector3(0, 0, 2), Vector3(1, 0, 0)], ["behind", Vector3(0, 0, -2), Vector3(1, 0, 0)]]:
		for i in 30: _pose(v, f, "free")
		var part := "pelvis" if case[0] == "behind" else "head"
		var from := _bone(v, part).origin
		f.ticks = 26
		f.state = "hit_stun"
		v.on_tick(f)
		v.feel_blow({"position": case[1]}, f, case[2])
		for t in 3:
			v.show_state(f, 1.0, 1.0)
			f.ticks -= 1
			v.on_tick(f)
		lean[case[0]] = _bone(v, part).origin - from
	check("%s: a blow throws his head the way the blade goes: %.0f cm to his right, %.0f to his left; from behind his hips fly %.0f forward" % [robot, -lean.right.x * 100.0, lean.left.x * 100.0, lean.behind.z * 100.0],
		lean.right.x < -0.1 and lean.left.x > 0.1 and lean.behind.z > 0.1 and v.clip == "hit_stun_back")

	f.ticks = 0
	for i in 30: _pose(v, f, "free")
	_pose(v, f, "guard")
	var feet := [_bone(v, "foot.R").origin, _bone(v, "foot.L").origin]
	var slid := 0.0
	var open := 0
	var sword := robot == "striker"
	for t in int(v._info.clips.guard.ticks):
		_pose(v, f, "guard")
		slid = maxf(slid, maxf(_bone(v, "foot.R").origin.distance_to(feet[0]), _bone(v, "foot.L").origin.distance_to(feet[1])))
		if not sword: # her forearms are crossed before her face, and the player sees both hands past her hair
			var fists := [_bone(v, "fingers.R").origin, _bone(v, "fingers.L").origin]
			var head := _bone(v, "head").origin
			if fists[0].x < fists[1].x + 0.05 or minf(fists[0].z, fists[1].z) < head.z + 0.1 or minf(fists[0].y, fists[1].y) < head.y - 0.1 or not (_in_sight(v, _bone(v, "tips.R").origin) and _in_sight(v, _bone(v, "tips.L").origin)):
				open += 1
			continue
		var hand := _bone(v, "sword").origin
		var tip := _bone(v, "sword") * Vector3(0, 0, BLADE)
		var chest := _bone(v, "chest").origin
		if hand.x > chest.x - 0.2 or tip.x < chest.x + 0.2 or minf(hand.z, tip.z) < chest.z:
			open += 1
	check("%s: guarding, his blade or her crossed arms are in front (%d ticks open) and his feet stay put (%.1f cm)" % [robot, open, slid * 100.0], open == 0 and slid < 0.01)

	var heights := func() -> Array:
		return [_bone(v, "sword").origin.y, (_bone(v, "sword") * Vector3(0, 0, BLADE)).y] if sword else [_bone(v, "fingers.R").origin.y, _bone(v, "fingers.L").origin.y]
	var top: Array = heights.call()
	var over := 0.0
	f.state = "free"
	for t in 24:
		v.on_tick(f)
		v.show_state(f, 1.0, 1.0 / 60.0)
		var now: Array = heights.call()
		over = maxf(over, maxf(now[0] - top[0], now[1] - top[1]))
	check("%s: letting go of the guard, sword or hands only come down (%.0f cm up) and he stands again" % [robot, over * 100.0], over < 0.03 and v.clip == "idle")

	f.grounded = false
	f.velocity = Vector3(0, 4, 0)
	_pose(v, f, "launched")
	var up := v.clip
	f.velocity = Vector3(0, -4, 0)
	_pose(v, f, "launched")
	var down := v.clip
	_pose(v, f, "knocked_out")
	var out := v.clip
	f.grounded = true
	f.velocity = Vector3.ZERO
	for t in 60: _pose(v, f, "knocked_out")
	var high := maxf(maxf(_bone(v, "head").origin.y, _bone(v, "chest").origin.y), _bone(v, "pelvis").origin.y)
	check("%s: thrown up he is loose, coming down he falls, knocked out he falls first and then lies flat (%.0f cm high)" % [robot, high * 100.0],
		[up, down, out, v.clip] == ["launched", "falling", "falling", "knocked_out"] and high < 0.35)
	for i in 30: _pose(v, f, "free")


## Up from the floor in one spring that could really happen: her shoulders stay down until her hips are high, her palms stay
## where they are until they have pushed her off, then she flies in an arc, and each foot comes down once, on its spot in
## her stance. Nothing holds her up that isn't there. Lying before that, her hair is spread over the floor, not in it.
func _springs_to_her_feet(robot: String, v: FigureFighter, f: Dictionary) -> void:
	f.grounded = true
	f.velocity = Vector3.ZERO
	v.take_hit({"position": Vector3(0, 0, 3)}, f)
	var palms: Array[Vector3] = []
	var landed: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var slid := {"palms": 0.0, "feet": 0.0}
	var bridge := 0.0
	var pushed := -1 # the tick on which both palms are off the floor
	var flight := 0
	var top := 0.0
	var fell := 0.0
	var looks := 0.0
	var wide := 0.0
	var deep := 9.0
	for part: Array in [["knockdown", 50], ["get_up", 22], ["free", 20]]:
		for t: int in part[1]:
			f.state = part[0]
			f.ticks = part[1] - t if part[0] != "free" else 0
			v.on_tick(f)
			v.show_state(f, 1.0, 1.0 / 60.0)
			if part[0] == "knockdown":
				if t == 20:
					var tips: Array[Vector3] = []
					for strip: Array in v._info.cloth.head:
						tips.append(v._skeleton.get_bone_global_pose(v._skeleton.find_bone(strip[1])).origin)
					for a in tips:
						deep = minf(deep, a.y)
						for b in tips:
							wide = maxf(wide, absf(a.x - b.x))
				continue
			var hands := [_bone(v, "fingers.L").origin, _bone(v, "fingers.R").origin]
			var feet := [_bone(v, "foot.L") * TOE, _bone(v, "foot.R") * TOE]
			var hips := _bone(v, "pelvis").origin.y
			var shoulders := (_bone(v, "upper_arm.L").origin.y + _bone(v, "upper_arm.R").origin.y) / 2.0
			if palms.is_empty():
				palms.assign(hands)
			if shoulders < 0.35:
				bridge = maxf(bridge, hips - shoulders)
			var here: bool = part[0] == "get_up"
			if here and pushed < 0:
				if minf(hands[0].y, hands[1].y) > palms[0].y + 0.025:
					pushed = t
				else:
					slid.palms = maxf(slid.palms, maxf(hands[0].distance_to(palms[0]), hands[1].distance_to(palms[1])))
			if pushed >= 0 and landed == [Vector3.INF, Vector3.INF]:
				top = maxf(top, hips + shoulders)
				fell = top - hips - shoulders
				if minf(feet[0].y, feet[1].y) > 0.02:
					flight += 1
			for i in 2:
				if pushed >= 0 and landed[i] == Vector3.INF and feet[i].y < 0.015:
					landed[i] = feet[i]
				elif landed[i] != Vector3.INF:
					slid.feet = maxf(slid.feet, feet[i].distance_to(landed[i]))
			if landed[0] != Vector3.INF:
				looks = maxf(looks, absf(rad_to_deg(_heading(v, "head"))))
	check("%s: she rolls onto her shoulders, hips %.0f cm above them, and pushes off with both palms (they slip %.1f cm, off at tick %d)" % [robot, bridge * 100.0, slid.palms * 100.0, pushed],
		bridge > 0.15 and slid.palms < 0.05 and pushed >= 2)
	check("%s: then she flies for %d ticks, up and %.0f cm down again" % [robot, flight, fell * 50.0], flight >= 4 and flight <= 9 and fell > 0.1)
	check("%s: and lands on her feet: each comes down once and stays (%.1f cm), and she looks at the enemy (%.0f degrees off)" % [robot, slid.feet * 100.0, looks],
		landed[0] != Vector3.INF and landed[1] != Vector3.INF and slid.feet < 0.04 and looks < 30.0)
	check("%s: lying down her hair is spread %.2f m wide over the floor, not in it (%.1f cm)" % [robot, wide, deep * 100.0], wide > 0.6 and deep > -0.02)


## Where a wrist is.
func _hand(v: FigureFighter, side: String) -> Vector3:
	return _bone(v, "forearm." + side) * Vector3(0, 0, -FOREARM)


## Rolling away on the floor, in eight directions, early and late, at the speed in the rules: over his palms or his feet, one
## flight, down on feet that stand, and he ends in his stance with his eyes on the aim.
func _rolls_away(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var rules := _rules(robot).get_slice("floor_roll: FloorRollDef(", 1).get_slice("),", 0)
	var number := func(name: String) -> float: return float(rules.get_slice(name + ": ", 1))
	var goes := int(number.call("ticks"))
	var ends := goes + int(number.call("recovery"))
	var worst := {"turn": [0.0, ""], "elbow": [0.0, ""], "knee": [0.0, ""], "still": [0, ""], "deep": [9.0, ""], "rim": [9.0, ""], "hat": [0, ""], "stance": [0.0, ""],
		"palms": [0.0, ""], "glide": [0.0, ""], "air": [0, ""], "off": [0.0, ""], "head": [0.0, ""]}
	var clips := {}
	for degrees in range(0, 360, 45):
		for lies: int in [int(number.call("after")), 45]:
			_at_rest(v, f)
			var home := [_hand(v, "R"), _hand(v, "L")]
			v._fall_yaw = 0.0
			for t in lies:
				f.ticks = 50 - t
				_go(v, f, "knockdown")
			var way := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(degrees))
			var elbows := {}
			var knees := {}
			var soles := {}
			var palms := []
			var was := _bone(v, "pelvis").basis.orthonormalized()
			var last := Vector3.ZERO
			var still := 0
			var pierced := 0
			var air := 0
			var glide := 0.0
			for frame in range(1, ends + 16):
				var rolls := frame <= ends
				f.ticks = frame if rolls else 0
				f.velocity = way * number.call("speed") if frame <= goes else Vector3.ZERO
				_go(v, f, "floor_roll" if rolls else "free")
				clips[v.clip] = true
				var here := "%d degrees after %d ticks, tick %d" % [degrees, lies, frame]
				var now := _bone(v, "pelvis").basis.orthonormalized()
				var turn := rad_to_deg((now * was.inverse()).get_rotation_quaternion().get_angle())
				_note(worst.turn, minf(turn, 360.0 - turn), here)
				was = now
				_note(worst.elbow, _elbow_jump(v, elbows), here)
				_note(worst.knee, _knee_jump(v, knees), here)
				still = still + 1 if _hand(v, "R").distance_to(last) < 0.0015 else 0
				last = _hand(v, "R")
				_note(worst.still, still, here)
				var low := 9.0
				for spot: Vector3 in [_bone(v, "head").origin, _bone(v, "chest").origin, _bone(v, "pelvis").origin, _bone(v, "shin.R").origin, _bone(v, "shin.L").origin, _hand(v, "R"), _hand(v, "L"),
						_bone(v, "foot.R") * TOE, _bone(v, "foot.L") * TOE, _bone(v, "foot.R") * HEEL, _bone(v, "foot.L") * HEEL]:
					low = minf(low, spot.y)
				_note(worst.deep, low, here, -1.0)
				air = air + 1 if low > 0.13 else 0 # a palm on the floor has its wrist up here
				_note(worst.air, air, here)
				if robot == "striker":
					_note(worst.rim, _hat_rim(v), here, -1.0)
					pierced = pierced + 1 if _through_the_hat(v) else 0
					_note(worst.hat, pierced, here)
				var on_floor := [v._skeleton.global_transform * _hand(v, "R"), v._skeleton.global_transform * _hand(v, "L")]
				if v.clip == "floor_roll" and frame in [5, 6, 7]:
					if frame > 5:
						_note(worst.palms, maxf(on_floor[0].distance_to(palms[0]), on_floor[1].distance_to(palms[1])), here)
				palms = on_floor
				var slip := _slip(v, soles)
				if slip > GRIP and frame > 1:
					glide += slip
				_note(worst.glide, glide, here)
				if frame == ends:
					_note(worst.off, rad_to_deg(absf(angle_difference(v._shown_yaw, f.facing))), here)
					_note(worst.head, rad_to_deg(absf(_heading(v, "head"))), here)
					for i in 2:
						_note(worst.stance, _hand(v, "RL"[i]).distance_to(home[i]), here)
	_at_rest(v, f)
	check("%s: rolling away on the floor, over the shoulders or on ahead, the body turns at most %.0f degrees a tick (%s)" % [robot, worst.turn[0], worst.turn[1]],
		clips.has("floor_roll") and clips.has("floor_roll_front") and worst.turn[0] < 50.0)
	check("%s: and no elbow (%.0f cm, %s) and no knee flips (%.0f cm, %s), and nothing stands still (%d ticks)" % [robot, worst.elbow[0] * 100.0, worst.elbow[1], worst.knee[0] * 100.0, worst.knee[1], worst.still[0]],
		worst.elbow[0] < ELBOW_SNAP and worst.knee[0] < KNEE_SNAP and worst.still[0] <= 3)
	check("%s: and nothing goes through the floor (%.1f cm, %s)" % [robot, worst.deep[0] * 100.0, worst.deep[1]], worst.deep[0] > -0.03)
	check("%s: the palms he goes over stay on their spot (%.0f cm a tick, %s), then he flies for %d ticks at most and no foot slides (%.0f cm, %s)" % [robot, worst.palms[0] * 100.0, worst.palms[1], worst.air[0], worst.glide[0] * 100.0, worst.glide[1]],
		worst.palms[0] < 0.07 and worst.air[0] >= 3 and worst.air[0] <= 9 and worst.glide[0] < GLIDES)
	check("%s: when the rules let him go he stands in his stance (hands %.0f cm off), turned to the aim (%.0f degrees off), and looks there (%.0f)" % [robot, worst.stance[0] * 100.0, worst.off[0], worst.head[0]],
		worst.stance[0] < 0.25 and worst.off[0] < 5.0 and worst.head[0] < 30.0)
	if robot == "striker":
		check("%s: his hat stays out of the floor (%.1f cm above it, %s) and nothing sticks in it" % [robot, worst.rim[0] * 100.0, worst.rim[1]], worst.rim[0] > 0.0 and worst.hat[0] <= BRUSH)


## Right at a wall the rules stop him at once: then he rolls over his shoulders on the spot, as he lies, instead of whirling round.
func _rolls_against_a_wall(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var off := 0.0
	var clips := {}
	for degrees in range(0, 360, 45):
		_at_rest(v, f)
		var lies := deg_to_rad(degrees)
		v._fall_yaw = lies
		for t in 20:
			f.ticks = 50 - t
			_go(v, f, "knockdown")
		for frame in range(1, 8): # after that he turns to the aim
			f.ticks = frame
			_go(v, f, "floor_roll")
			clips[v.clip] = true
			off = maxf(off, rad_to_deg(absf(angle_difference(v._yaw, lies))))
	_at_rest(v, f)
	check("%s: rolling right at a wall he keeps lying the way he lies (%.0f degrees off, %s)" % [robot, off, clips.keys()], off < 5.0 and clips.keys() == ["floor_roll"])


## Keeps the largest value seen, or the smallest with `sign` -1, and where it was.
func _note(best: Array, value: float, where: String, sign := 1.0) -> void:
	if value * sign > best[0] * sign:
		best[0] = value
		best[1] = where


## How far a knee is bent, 0 is straight.
func _knee(v: FigureFighter, side: String) -> float:
	var hip := _bone(v, "thigh." + side).origin
	var knee := _bone(v, "shin." + side).origin
	return rad_to_deg((knee - hip).angle_to(_bone(v, "foot." + side).origin - knee))


## How far, in degrees, a knee is bent the wrong way. A knee goes ahead of a leg that hangs down, on top of one held out
## ahead and towards the head when the foot points at the sky.
func _knee_to_the_back(v: FigureFighter, side: String) -> float:
	var hip := _bone(v, "thigh." + side).origin
	var line := (_bone(v, "foot." + side).origin - hip).normalized()
	var out := (_bone(v, "shin." + side).origin - hip).slide(line).normalized()
	var hips := _bone(v, "pelvis").basis
	var to_her_right := hips.y.cross(hips.z).normalized()
	return _knee(v, side) * maxf(-out.dot(to_her_right.cross(line)), 0.0)


## How much further an elbow went since the last look than the hand it belongs to.
func _elbow_jump(v: FigureFighter, before: Dictionary) -> float:
	var most := 0.0
	var chest := _bone(v, "chest").affine_inverse()
	for side: String in ["R", "L"]:
		var arm := chest * _bone(v, "forearm." + side)
		var hand := arm * Vector3(0, 0, -FOREARM)
		if before.has(side):
			most = maxf(most, arm.origin.distance_to(before[side][0]) - hand.distance_to(before[side][1]))
		before[side] = [arm.origin, hand]
	return most


## Shift: low over the floor and the right way up, turned the way he goes. Away from the enemy he keeps facing them.
func _dashes(robot: String, v: FigureFighter, f: Dictionary) -> void:
	for way: String in ["forward", "right", "back"]:
		var speed: Vector3 = {"forward": Vector3(0, 0, 16), "right": Vector3(-16, 0, 0), "back": Vector3(0, 0, -16)}[way]
		f.velocity = Vector3.ZERO
		_pose(v, f, "free")
		var lowest := 9.0
		var highest := 0.0
		var upright := 1.0
		var off := 0.0
		for tick in 24:
			f.velocity = speed if tick < 16 else Vector3.ZERO
			_pose(v, f, "dodge")
			for bone in ["head", "pelvis", "forearm.R", "forearm.L", "shin.R", "shin.L"]:
				lowest = minf(lowest, _bone(v, bone).origin.y)
			for foot in ["foot.R", "foot.L"]:
				lowest = minf(lowest, (_bone(v, foot) * TOE).y)
			upright = minf(upright, _bone(v, "head").origin.y - _bone(v, "pelvis").origin.y)
			if tick >= 5 and tick < 14:
				highest = maxf(highest, _bone(v, "head").origin.y)
				off = maxf(off, absf(angle_difference(v._yaw, 0.0 if way == "back" else atan2(speed.x, speed.z))))
				if way == "back":
					off = maxf(off, absf(_heading(v, "head")) - 0.6)
		var rest := absf(angle_difference(v._yaw, f.facing))
		check("%s: the dash %s stays low and above the floor (head %.2f m, lowest %.1f cm) and turns the right way" % [robot, way, highest, lowest * 100.0],
			lowest > -0.03 and highest < 1.3 and upright > 0.1 and off < 0.01 and rest < 0.2)


## Shift: his arms trail behind him until he has nearly stopped, elbows no higher than the shoulders. The right one goes back
## and not out to the side, and holds the sword turned round, blade up behind his back. Neither arm breaks: seen from his chest
## a forearm never folds backwards and no upper arm goes further back than a shoulder lets it (owner's word, DECISIONS #84 to #86).
func _arms_trail(robot: String, v: FigureFighter, f: Dictionary) -> void:
	for way: String in ["forward", "back"]:
		f.velocity = Vector3.ZERO
		_pose(v, f, "free")
		var ahead := [-INF, ""] # hand before shoulder
		var high := [-INF, ""] # elbow over shoulder
		var out := [-INF, ""] # sword hand further to his right than the shoulder
		var blade := [-INF, ""] # how far the sword is from pointing straight up, in degrees
		var ahead_tip := [-INF, ""] # its tip before the head
		var folds := [-INF, ""] # forearm folding backwards, 1 is straight back
		var behind := [-INF, ""] # upper arm behind the chest, in degrees
		var pierced := 0
		for tick in 24:
			f.velocity = Vector3(0, 0, 16.0 if way == "forward" else -16.0) if tick < 16 else Vector3.ZERO
			_pose(v, f, "dodge")
			pierced += int(_through_the_hat(v))
			var front := _bone(v, "chest").basis.y.normalized()
			for side: String in ["R", "L"]:
				var elbow := _bone(v, "forearm." + side).origin
				var upper := (elbow - _bone(v, "upper_arm." + side).origin).normalized()
				var fold := (_hand(v, side) - elbow).slide(upper).normalized()
				_note(folds, -fold.dot(front), "%s, tick %d" % [side, tick])
				_note(behind, rad_to_deg(asin(-upper.dot(front))), "%s, tick %d" % [side, tick])
			if tick < 3 or tick > 18:
				continue
			for side: String in ["R", "L"]:
				var shoulder := _bone(v, "upper_arm." + side).origin
				_note(ahead, _hand(v, side).z - shoulder.z, "%s, tick %d" % [side, tick])
				_note(high, _bone(v, "forearm." + side).origin.y - shoulder.y, "%s, tick %d" % [side, tick])
			if tick < 5 or tick > 15:
				continue
			var sword := _bone(v, "sword")
			_note(out, _bone(v, "upper_arm.R").origin.x - _hand(v, "R").x, "tick %d" % tick)
			_note(blade, rad_to_deg(sword.basis.z.angle_to(Vector3.UP)), "tick %d" % tick)
			_note(ahead_tip, (sword * Vector3(0, 0, BLADE)).z - _bone(v, "head").origin.z, "tick %d" % tick)
		check("%s: in the dash %s both hands stay behind his shoulders (%.2f m, %s), elbows at most %.2f m over them (%s)" % [robot, way, ahead[0], ahead[1], high[0], high[1]], ahead[0] < 0.0 and high[0] < 0.08)
		check("%s: in the dash %s no elbow bends the wrong way (%.2f, %s) and no upper arm goes too far back (%.0f degrees, %s)" % [robot, way, folds[0], folds[1], behind[0], behind[1]],
			folds[0] < 0.3 and behind[0] < 60.0)
		check("%s: in the dash %s the sword hand is at most %.2f m out to the side (%s), the blade is up behind his back (%.0f degrees from upright, %s, its tip %.2f m before his head, %s) and not through his hat (%d ticks)" % [robot, way, out[0], out[1], blade[0], blade[1], ahead_tip[0], ahead_tip[1], pierced],
			out[0] < 0.15 and blade[0] < 50.0 and ahead_tip[0] < 0.0 and pierced == 0)


## Vex stands with open hands, the left one ahead of her and out to the side, so it shows from behind.
func _hands_are_ready(robot: String, v: FigureFighter, f: Dictionary) -> void:
	f.velocity = Vector3.ZERO
	for i in 40: _pose(v, f, "free")
	var ahead := INF
	var open := {}
	for t in int(v._info.clips.idle.ticks):
		_pose(v, f, "free")
		ahead = minf(ahead, _bone(v, "fingers.L").origin.z - _bone(v, "chest").origin.z)
		for side: String in ["R", "L"]:
			open[side] = minf(open.get(side, INF), _open(v, side))
	var out := _bone(v, "fingers.L").origin.x - _bone(v, "head").origin.x
	check("%s: standing, the left hand waits %.2f m ahead of her and %.2f m to the side, open (%.1f), the right one loose (%.1f)" % [robot, ahead, out, open.L, open.R], v.clip == "idle" and ahead > 0.35 and out > 0.15 and open.L > 0.5 and open.R > -0.6)


## L: a fist nobody has time to see is no punch. It is closed before it arrives and stays closed until the arm is on its
## way back, then the fingers open slowly, also after the move is over. And it goes to the middle, not past the enemy.
func _fist_can_be_seen(robot: String, v: FigureFighter, f: Dictionary) -> void:
	for i in 40: _pose(v, f, "free")
	var before := _open(v, "L")
	var closed: Array[int] = []
	var fastest := 0.0
	var aside := 0.0
	for tick in range(1, _timing["v_jab"][2] + 16):
		if tick <= _timing["v_jab"][2]:
			_pose(v, f, "attack", "v_jab", tick, 1.0 / 60.0)
		else:
			_pose(v, f, "free", "", 0, 1.0 / 60.0)
		var now := _open(v, "L")
		if now < -0.8:
			closed.append(tick)
		if tick > _timing["v_jab"][0]:
			fastest = maxf(fastest, now - before)
			if tick <= _timing["v_jab"][0] + _timing["v_jab"][1]:
				aside = maxf(aside, absf(_bone(v, "fingers.L").origin.x))
		before = now
	var kept: bool = not closed.is_empty() and closed[0] <= 4 and closed[-1] >= 13 and closed.size() == closed[-1] - closed[0] + 1
	check("%s: in L the fist is closed from tick %s to %s, opens by at most %.2f a tick and strikes within %.2f m of the middle" % [robot, closed.front(), closed.back(), fastest, aside], kept and fastest < 0.2 and aside < 0.08)


## Q: once round, low, and off the floor from the moment she flies until the rules stop her.
func _slips_past(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var round := 0.0
	var fastest := 0.0
	var highest := 0.0
	var lowest := 9.0
	var flips := 0.0
	var elbows := {}
	var knees := {}
	var turned := 0.0
	for frame in range(1, _timing.v_phase[2] + 1):
		_pose(v, f, "attack", "v_phase", frame)
		var now := _heading(v, "pelvis")
		if frame > 1:
			round += angle_difference(turned, now)
			fastest = maxf(fastest, rad_to_deg(absf(angle_difference(turned, now))))
		turned = now
		if frame > 4 and frame <= _timing.v_phase[0] + 9: # as long as nothing can hit her
			highest = maxf(highest, _bone(v, "head").origin.y)
		if frame > 4:
			for foot: String in ["foot.R", "foot.L"]:
				lowest = minf(lowest, minf((_bone(v, foot) * TOE).y, (_bone(v, foot) * HEEL).y))
		flips = maxf(flips, maxf(_elbow_jump(v, elbows), _knee_jump(v, knees)))
	check("%s: Q turns her once round (%d degrees, at most %d a tick), her head stays below %.2f m and her feet clear the floor (%.1f cm)" % [robot, roundi(rad_to_deg(absf(round))), roundi(fastest), highest, lowest * 100.0],
		absf(absf(round) - TAU) < 0.1 and fastest < 51.0 and highest < 1.25 and lowest > 0.0 and flips < ELBOW_SNAP)


## Each blade is out on every tick on which it can hit, back inside when the move ends, and never seen in anything else.
func _blade_comes_and_goes(robot: String, v: FigureFighter, f: Dictionary) -> void:
	for blade: Array in [["blade.3", "forearm.R", HER_BLADE], ["left_blade.3", "forearm.L", ["v_stab"]]]:
		var out := func() -> float: return _bone(v, blade[0]).origin.distance_to(_bone(v, blade[1]).origin)
		for i in 40: _pose(v, f, "free")
		var inside: float = out.call()
		var short := 9.0
		var elsewhere: Array[String] = []
		for id: String in _timing:
			var bladed: bool = id in blade[2]
			for frame in range(1, _timing[id][2] + 1):
				_pose(v, f, "attack", id, frame)
				var now: float = out.call() - inside
				if bladed and frame > _timing[id][0] and frame <= _timing[id][0] + _timing[id][1]:
					short = minf(short, now)
				elif now > 0.02 and (not bladed or frame == _timing[id][2]) and id not in elsewhere:
					elsewhere.append(id)
		check("%s: %s is %.2f m out while %s can hit, and inside her arm otherwise %s" % [robot, blade[0], short, blade[2], elsewhere], short > 0.3 and elsewhere.is_empty())


## Q again: both blades go straight in at the height of a stomach, side by side, on every tick that hits. The fists are
## closed and turned to the sky, her hips are low, and at the end the forearms are turned back.
func _stabs_with_both(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var aside := 0.0
	var apart := Vector2(9, 0)
	var height := Vector2(9, 0)
	var palms := 1.0
	var open := -1.0
	var hips := 0.0
	var first: int = _timing.v_stab[0] + 1
	for frame in range(1, _timing.v_stab[2] + 1):
		_pose(v, f, "attack", "v_stab", frame)
		if frame < first or frame >= first + _timing.v_stab[1]:
			continue
		var tips: Array[Vector3] = []
		for arm: Array in [["blade.3", "R"], ["left_blade.3", "L"]]:
			var tip := _bone(v, arm[0]).origin
			var points := (tip - _bone(v, "forearm." + arm[1]).origin).normalized()
			aside = maxf(aside, rad_to_deg(points.angle_to(Vector3.BACK)))
			palms = minf(palms, -_bone(v, "wrist." + arm[1]).basis.y.normalized().y)
			open = maxf(open, _open(v, arm[1]))
			height = Vector2(minf(height.x, tip.y), maxf(height.y, tip.y))
			tips.append(tip)
		apart = Vector2(minf(apart.x, tips[0].distance_to(tips[1])), maxf(apart.y, tips[0].distance_to(tips[1])))
		hips = maxf(hips, _bone(v, "pelvis").origin.y)
	var turned := maxf(_bone(v, "wrist.R").basis.get_rotation_quaternion().angle_to(_bone(v, "forearm.R").basis.get_rotation_quaternion()),
		_bone(v, "wrist.L").basis.get_rotation_quaternion().angle_to(_bone(v, "forearm.L").basis.get_rotation_quaternion()))
	check("%s: Q again drives both blades straight ahead (at most %.0f degrees aside), %.2f to %.2f m high and %.2f to %.2f m apart, fists closed (%.1f) and turned to the sky (%.2f), hips at %.2f m; then her arms turn back (%.0f degrees left)" % [robot, aside, height.x, height.y, apart.x, apart.y, open, palms, hips, rad_to_deg(turned)],
		aside < 25.0 and height.x > 0.85 and height.y < 1.2 and apart.x > 0.3 and apart.y < 0.5 and open < -0.8 and palms > 0.75 and hips < 0.55 and turned < 0.05)


## E while her hair glows: the palm stays on them after the first blow, the left hand comes onto it while light runs up
## both arms, and with the second blow, without a new swing, her back pushes once more.
func _pushes_twice(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var first: int = _timing.v_inner[0] + 1
	var second: int = first + _timing.v_inner[1] / _timing.v_inner[3]
	for tick in 60:
		_go(v, f, "free")
	var nearest := 9.0 # how far ahead of her hips the palm stays between the blows
	var hips := 0.0
	var light: Array[float] = []
	var back: Array[float] = [] # how far ahead of her feet her chest is
	for frame in range(1, _timing.v_inner[2] + 1):
		_go(v, f, "attack", "v_inner", frame)
		if frame < first or frame > second:
			continue
		nearest = minf(nearest, _bone(v, "fingers.R").origin.z)
		hips = maxf(hips, _bone(v, "pelvis").origin.y)
		light.append(v._charge)
		back.append(_bone(v, "chest").origin.z)
	_pose(v, f, "attack", "v_inner", second)
	var hands := _bone(v, "fingers.R").origin.distance_to(_bone(v, "fingers.L").origin)
	var ring: Array = v._info.trails.move_v_inner.rings[1]
	var push: float = back[-1] - back.min()
	var grows := range(1, light.size()).all(func(i: int) -> bool: return light[i] >= light[i - 1])
	check("%s: in the glowing E the palm stays %.2f m ahead, the other hand comes onto it (%.2f m), and her back pushes %.2f m more for the second blow, hips at %.2f m" % [robot, nearest, hands, push, hips],
		nearest > 0.85 and hands < 0.2 and push > 0.1 and hips < 0.6)
	check("%s: light runs up both arms until it lands (%.0f%% to %.0f%%), and the second ring opens on that tick (%d)" % [robot, light[0] * 100.0, light[-1] * 100.0, ring[0] + 1],
		v._both_arms and grows and light[0] < 0.7 and light[-1] > 0.95 and roundi(ring[0]) + 1 == second)


## R, on the ground and in the air: one wide level swipe from her right to her left. She twists into it but never turns away.
## On the ground she doesn't leap: her hips stay low, her feet close to the floor, and the left one always in front.
func _swipes_across(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var narrowest := 999.0
	var steepest := 0.0
	var away := 0.0
	var backwards := 0
	var highest := 0.0
	var hips := 0.0
	var apart := 9.0
	for id: String in ["v_blade", "v_blade_air"]:
		for i in 40: _pose(v, f, "free")
		var heights: Array[float] = []
		var way := 0.0
		var last := 0.0
		for frame in range(1, _timing[id][2] + 1):
			_pose(v, f, "attack", id, frame)
			var ahead := _bone(v, "pelvis").basis.z
			away = maxf(away, absf(rad_to_deg(atan2(ahead.x, ahead.z))))
			if id == "v_blade":
				hips = maxf(hips, _bone(v, "pelvis").origin.y)
				for foot: String in ["foot.R", "foot.L"]:
					highest = maxf(highest, minf((_bone(v, foot) * TOE).y, (_bone(v, foot) * HEEL).y))
				apart = minf(apart, _bone(v, "foot.L").origin.z - _bone(v, "foot.R").origin.z)
			if frame < _timing[id][0] - 1 or frame > _timing[id][0] + _timing[id][1]:
				continue
			var tip := _bone(v, "blade.3").origin
			var now := atan2(tip.x, tip.z) # her left is +x
			if not heights.is_empty():
				backwards += int(angle_difference(last, now) < 0.0)
				way += rad_to_deg(angle_difference(last, now))
			last = now
			heights.append(tip.y)
		narrowest = minf(narrowest, way)
		steepest = maxf(steepest, heights.max() - heights.min())
	check("%s: R swipes %d degrees across from right to left, on the ground and in the air, nearly level (%.2f m), and she never turns away (%d degrees)" % [robot, roundi(narrowest), steepest, roundi(away)],
		narrowest > 120.0 and backwards == 0 and steepest < 0.15 and away < 75.0)
	check("%s: in R on the ground she doesn't leap (hips at most %.2f m up, feet %.0f cm) and her left foot stays in front (by at least %.2f m)" % [robot, hips, highest * 100.0, apart],
		hips < 0.80 and highest < 0.14 and apart > 0.3)


## R while she glows: the first cut is level at her chest from right to left, the second one comes back from left to right
## and passes in front of her at the height of a knee. She sinks for it over her left foot, without a leap or a turn away.
func _cuts_back_low(robot: String, v: FigureFighter, f: Dictionary) -> void:
	_at_rest(v, f)
	var first: int = _timing.v_cross[0] + 1
	var second: int = first + _timing.v_cross[1] / _timing.v_cross[3]
	var ways := [0.0, 0.0]
	var heights := [[], []]
	var hips := {}
	var away := 0.0
	var highest := 0.0
	var apart := 9.0
	var front := 999.0 # degrees off straight ahead when the second cut lands
	var last := 0.0
	for frame in range(1, _timing.v_cross[2] + 1):
		_pose(v, f, "attack", "v_cross", frame)
		var ahead := _bone(v, "pelvis").basis.z
		away = maxf(away, absf(rad_to_deg(atan2(ahead.x, ahead.z))))
		hips[frame] = _bone(v, "pelvis").origin.y
		for foot: String in ["foot.R", "foot.L"]:
			highest = maxf(highest, minf((_bone(v, foot) * TOE).y, (_bone(v, foot) * HEEL).y))
		apart = minf(apart, _bone(v, "foot.L").origin.z - _bone(v, "foot.R").origin.z)
		var tip := _bone(v, "blade.3").origin
		var now := atan2(tip.x, tip.z) # her left is +x
		var cut := 0 if frame >= first - 2 and frame <= first + 2 else 1 if frame >= second - 2 and frame <= second + 2 else -1
		if cut >= 0:
			if not heights[cut].is_empty():
				ways[cut] += rad_to_deg(angle_difference(last, now))
			heights[cut].append(tip.y)
		if frame == second:
			front = absf(rad_to_deg(now))
		last = now
	check("%s: R after a skill cuts %d degrees to her left at %.2f to %.2f m, then %d degrees back at %.2f to %.2f m, straight ahead to within %d as it hits" % [robot, roundi(ways[0]), heights[0].min(), heights[0].max(), roundi(-ways[1]), heights[1].min(), heights[1].max(), roundi(front)],
		ways[0] > 70.0 and heights[0].min() > 1.0 and ways[1] < -70.0 and heights[1].min() > 0.12 and heights[1].max() < 0.6 and front < 30.0)
	check("%s: she sinks for it (hips %.2f m up, then %.2f), never turns away (%d degrees) nor leaps (feet %.0f cm), and the left foot stays in front (by at least %.2f m)" % [robot, hips[first], hips[second], roundi(away), highest * 100.0, apart],
		hips[second] < hips[first] - 0.1 and away < 75.0 and highest < 0.14 and apart > 0.3)


## F while her hair glows: behind crossed forearms to them, the left fist into one shoulder as her left foot comes down, then
## the right one into the other with a turn of her hips; a ring each, and that foot stays where it is.
func _jams_both_arms(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var first: int = _timing.v_jam[0] + 1
	var second: int = first + _timing.v_jam[1] / _timing.v_jam[3]
	var rules := _rules(robot).get_slice("id: \"v_jam\"", 1).get_slice("MoveDef(", 0)
	var ball := RegEx.create_from_string("hitbox: \\(forward: ([\\d.]+), up: ([\\d.]+), radius: ([\\d.]+)").search(rules)
	var middle := Vector3(0, float(ball.get_string(2)), float(ball.get_string(1)))
	for tick in 60:
		_go(v, f, "free")
	var fists := [] # where each one is on its tick, and the other one
	var hips: Array[float] = []
	var off := 0.0
	var astray := 0.0
	var open := -1.0
	var hidden := 0
	var foot: Array[Vector3] = []
	var crossed := 9.0
	for frame in range(1, second + 4):
		_pose(v, f, "attack", "v_jam", frame)
		if frame <= 5:
			crossed = minf(crossed, _bone(v, "fingers.L").origin.x - _bone(v, "fingers.R").origin.x)
		if frame >= first:
			open = maxf(open, maxf(_open(v, "L"), _open(v, "R")))
		if frame >= first + 1:
			foot.append(_bone(v, "foot.L").origin)
		if frame == first or frame == second:
			var side := "L" if frame == first else "R"
			var fist := _bone(v, "fingers." + side).origin
			var ring: Array = v._info.trails.move_v_jam.rings[fists.size()]
			fists.append(fist)
			hips.append(_heading(v, "pelvis"))
			off = maxf(off, fist.distance_to(middle) / float(ball.get_string(3)))
			astray = maxf(astray, fist.distance_to(Vector3(ring[1], ring[2], ring[3])) + absf(roundi(ring[0]) + 1 - frame))
			hidden += int(not _in_sight(v, fist))
	var way: Array[Vector3] = [] # of the right fist home, seen from her hips; the left one is checked with her other strikes
	for frame in range(first + _timing.v_jam[1], _timing.v_jam[2] + 1):
		_pose(v, f, "attack", "v_jam", frame)
		way.append((_bone(v, "fingers.R").origin - _bone(v, "pelvis").origin).rotated(Vector3.UP, -_heading(v, "pelvis")))
	var detour := -way[0].distance_to(way[-1])
	for i in range(1, way.size()):
		detour += way[i].distance_to(way[i - 1])
	var stirs := foot.reduce(func(most: float, at: Vector3) -> float: return maxf(most, at.distance_to(foot[0])), 0.0) as float
	check("%s: F after a skill: forearms crossed (%.0f cm), then the left fist %.2f m to her left, the right one %.2f m to her right, both %.2f m high or more, closed and in sight, at most %.0f%% of the way to the edge" % [robot, -crossed * 100.0, fists[0].x, -fists[1].x, minf(fists[0].y, fists[1].y), off * 100.0],
		crossed < -0.1 and fists[0].x > 0.1 and fists[1].x < -0.1 and minf(fists[0].y, fists[1].y) > 1.3 and open < -0.8 and hidden == 0 and off < 0.8)
	check("%s: a ring opens at each fist (%.0f cm away), her hips turn %d degrees from one to the other, the left foot stands meanwhile (%.1f cm), and the right fist goes the short way home (%.2f m extra)" % [robot, astray * 100.0, roundi(rad_to_deg(angle_difference(hips[0], hips[1]))), stirs * 100.0, detour],
		astray < 0.2 and absf(rad_to_deg(angle_difference(hips[0], hips[1]))) > 60.0 and stirs < 0.06 and detour < HER_DETOUR)


## F again: one full turn in the air, then she kneels: the right knee on the floor, the left one up.
func _ends_on_one_knee(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var round := 0.0
	var turned := 0.0
	var clear := 9.0
	var kneels := 0
	for frame in range(1, _timing.v_od_finisher[2] + 1):
		_pose(v, f, "attack", "v_od_finisher", frame)
		var now := _heading(v, "pelvis")
		round += angle_difference(turned, now) if frame > 1 else 0.0
		turned = now
		if frame > _timing.v_od_finisher[0] and frame <= _timing.v_od_finisher[0] + 3:
			clear = minf(clear, minf((_bone(v, "foot.L") * TOE).y, (_bone(v, "foot.R") * TOE).y))
		var knee := _bone(v, "shin.R").origin.y
		kneels += int(knee > 0.02 and knee < 0.10 and _bone(v, "shin.L").origin.y > 0.35)
	check("%s: F again goes once round (%d degrees) with both feet %.2f m off the floor as it hits, and ends on one knee for %d ticks" % [robot, roundi(rad_to_deg(absf(round))), clear, kneels],
		absf(absf(round) - TAU) < 0.1 and clear > 0.15 and kneels >= 5)


## Overdrive: light runs up both arms in F, then her lights and the tips of her hair glow as long as the rules say, her
## strikes leave copies, and F again takes the light along until she has landed.
func _overdrive_shows(robot: String, v: FigureFighter, f: Dictionary) -> void:
	_at_rest(v, f)
	var dark := v._power
	var whole := int(_rules(robot).get_slice("overdrive: ", 1).get_slice(",", 0))
	var grows := true
	var last := -1.0
	var closed: Array[int] = []
	for frame in range(1, _timing.v_overdrive[2] + 1):
		f.overdrive = whole - frame + 1
		_go(v, f, "attack", "v_overdrive", frame)
		if frame <= _timing.v_overdrive[0]:
			grows = grows and v._both_arms and v._charge >= last
			last = v._charge
		if _open(v, "R") < -0.8:
			closed.append(frame)
	check("%s: in F light runs up both arms before the fist lands (%.0f%%), which is closed from tick %d to %d" % [robot, last * 100.0, closed[0], closed[-1]],
		grows and last == 1.0 and closed[0] <= 4 and closed[-1] >= 20 and closed.size() == closed[-1] - closed[0] + 1)
	var burning := 9.0
	var copies := []
	for left: int in [300, 0]: # the same strike with and without it
		f.overdrive = left
		for tick in 30:
			_go(v, f, "free")
		var seen := 0
		f.startup = _timing.v_jab[0]
		f.active = _timing.v_jab[1]
		for frame in range(1, _timing.v_jab[2] + 1):
			_go(v, f, "attack", "v_jab", frame)
			await process_frame
			seen = maxi(seen, v._ghosts.get_children().filter(func(copy: Node3D) -> bool: return copy.visible).size())
		copies.append(seen)
		if left > 0:
			burning = minf(v._power, v._skin.get_shader_parameter("burn"))
	check("%s: in Overdrive her lights burn (%.1f) and a strike leaves a copy, without it neither %s" % [robot, burning, copies],
		dark == 0.0 and burning >= 0.5 and copies[0] > 0 and copies[1] == 0 and v._power == 0.0 and v._skin.get_shader_parameter("burn") == 0.0)
	f.overdrive = 60
	for tick in 60:
		f.overdrive -= 1
		_go(v, f, "free")
	var ended := v._power
	f.overdrive = 300
	for tick in 30:
		_go(v, f, "free")
	f.overdrive = 0 # as the rules do on the first tick of it
	var lit := 1.0
	for frame in range(1, _timing.v_od_finisher[2] + 1):
		_go(v, f, "attack", "v_od_finisher", frame)
		if frame <= _timing.v_od_finisher[0] + _timing.v_od_finisher[1]:
			lit = minf(lit, v._power)
	check("%s: the glow is gone when Overdrive ends (%.2f), and in F again it stays until she lands and is out when she is up (%.2f)" % [robot, ended, v._power], ended == 0.0 and lit == 1.0 and v._power == 0.0)
	f.erase("overdrive")


## Every skill makes her hair glow as long as the rules say, but not her lights: those are for Overdrive and armour. A plain
## strike doesn't, and the skill that is empowered by it puts it out.
func _hair_glows_after_a_skill(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var stays := int(_rules(robot).get_slice("glow_ticks: ", 1).get_slice(",", 0))
	var glow := func() -> float: return v._skin.get_shader_parameter("power")
	f.glow = 0
	var go := func(state: String, id := "", frame := 0) -> void:
		f.glow = maxi(f.glow - 1, 0)
		if frame == 1 and id != "v_jab": # as the rules do it
			f.glow = 0 if id in ["v_stab", "v_inner", "v_cross", "v_jam", "v_od_finisher"] else stays
		_go(v, f, state, id, frame)
	var use := func(id: String, after: int) -> void:
		for frame in range(1, _timing[id][2] + 1):
			go.call("attack", id, frame)
		for tick in after:
			go.call("free")
	var wrong: Array[String] = []
	for id: String in ["v_phase", "v_palm", "v_blade", "v_blade_air"]:
		for tick in 300: go.call("free")
		var before: float = glow.call()
		use.call(id, stays - 60 - _timing[id][2])
		var burning: float = glow.call()
		var lights: float = v._skin.get_shader_parameter("burn")
		for tick in 65: go.call("free")
		if before != 0.0 or burning != 1.0 or lights != 0.0 or glow.call() != 0.0:
			wrong.append("%s %.2f %.2f %.2f %.2f" % [id, before, burning, lights, glow.call()])
	use.call("v_jab", 5)
	check("%s: after Q, E, R and R in the air her hair glows as long as in the rules (%d ticks), her lights stay off %s; after L it stays dark" % [robot, stays, wrong],
		stays > 0 and wrong.is_empty() and glow.call() == 0.0)
	for id: String in ["v_stab", "v_inner", "v_cross", "v_jam"]:
		use.call("v_phase", 0)
		var lit: float = glow.call()
		for frame in range(1, _timing[id][0] + _timing[id][1] * (_timing[id][3] - 1) / _timing[id][3] + 1):
			go.call("attack", id, frame)
		check("%s: %s takes the glow out of her hair (%.2f before, %.2f before the last hit)" % [robot, {"v_stab": "Q again", "v_inner": "E after a skill", "v_cross": "R after a skill", "v_jam": "F after a skill"}[id], lit, glow.call()], lit > 0.8 and glow.call() < 0.3)
		use.call(id, 0)
	use.call("v_palm", 0)
	f.overdrive = 300
	use.call("v_palm", 30)
	f.overdrive = 0
	use.call("v_od_finisher", 0)
	check("%s: after F again her hair is dark, also with a skill before it (%.2f)" % [robot, glow.call()], glow.call() == 0.0)
	f.erase("overdrive")
	f.erase("glow")


## How open a hand is. 1: fingers straight on from the arm, -1: a fist.
func _open(v: FigureFighter, side: String) -> float:
	return _bone(v, "tips." + side).basis.z.normalized().dot(_bone(v, "forearm." + side).basis.z.normalized())


## Shift: a roll low over the floor. Away from the enemy she goes back over her hands and never stops facing them.
## Both go round exactly once, with nothing in the floor and no limb flipping over.
func _turns_over(robot: String, v: FigureFighter, f: Dictionary) -> void:
	for way: String in ["forward", "right", "back"]:
		var speed: Vector3 = {"forward": Vector3(0, 0, 15), "right": Vector3(-15, 0, 0), "back": Vector3(0, 0, -15)}[way]
		f.velocity = Vector3.ZERO
		f.position = Vector3.ZERO
		for i in 20: _pose(v, f, "free")
		var lowest := 9.0
		var highest := 0.0
		var fastest := 0.0
		var flips := 0.0
		var round := 0.0
		var off := 0.0
		var before := {}
		var knees := {}
		var was := _bone(v, "pelvis").basis.orthonormalized()
		var stood := {}
		var slid := 0.0
		var props := 0
		for tick in 23:
			f.velocity = speed if tick < 15 else Vector3.ZERO
			f.position += f.velocity / 60.0
			_pose(v, f, "dodge")
			for bone in ["head", "pelvis", "forearm.R", "forearm.L", "shin.R", "shin.L", "fingers.R", "fingers.L"]:
				lowest = minf(lowest, _bone(v, bone).origin.y)
			for foot in ["foot.R", "foot.L"]:
				lowest = minf(lowest, (_bone(v, foot) * TOE).y)
			if tick >= 4 and tick < 11:
				highest = maxf(highest, _bone(v, "pelvis").origin.y)
			var now := _bone(v, "pelvis").basis.orthonormalized()
			var turn := (now * was.inverse()).get_rotation_quaternion()
			fastest = maxf(fastest, rad_to_deg(minf(turn.get_angle(), TAU - turn.get_angle())))
			round += rad_to_deg(wrapf(turn.get_angle(), -PI, PI)) * turn.get_axis().x
			was = now
			flips = maxf(flips, maxf(_elbow_jump(v, before) if tick > 0 else 0.0, _knee_jump(v, knees)))
			if tick >= 2 and tick < 15:
				off = maxf(off, absf(angle_difference(v._yaw, 0.0 if way == "back" else atan2(speed.x, speed.z))))
			for side: String in ["R", "L"]:
				var hand := _bone(v, "fingers." + side).origin
				if way == "back" and hand.y < 0.06:
					var at := f.position + hand as Vector3
					props += 1
					if stood.has(side):
						slid = maxf(slid, Vector2(at.x - stood[side].x, at.z - stood[side].z).length())
					stood[side] = at
		var home := _bone(v, "root").basis.y.normalized().dot(Vector3.BACK)
		check("%s: Shift %s, once round (%d degrees, at most %.0f a tick), nothing in the floor (lowest %.1f cm), hips at most %.2f m up, no limb flips (%.0f cm)" % [robot, way, roundi(absf(round)), fastest, lowest * 100.0, highest, flips * 100.0],
			absf(absf(round) - 360.0) < 30.0 and fastest < 50.0 and lowest > -0.03 and off < 0.01 and home > 0.99 and flips < ELBOW_SNAP and (highest < 0.75 or way == "back"))
		if way == "back":
			check("%s: she stands on both hands for %d ticks, and they stay on their spot (%.1f cm)" % [robot, props / 2, slid * 100.0], props >= 8 and slid < 0.02)
	f.position = Vector3.ZERO
	f.velocity = Vector3.ZERO


## On the first tick that hits, the fist, elbow, knee or foot is inside the ball the rules hit with. From the camera of the
## game it shows beside or above her: neither her head nor her body, hair or silk is in front of it.
func _strikes_land(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var rules := _rules(robot)
	var missing: Array[String] = []
	var hidden: Array[String] = []
	var unlit: Array[String] = []
	var worst := 0.0
	for id: String in HER_STRIKES:
		var part := rules.get_slice("id: \"%s\"" % id, 1).get_slice("MoveDef(", 0)
		var ball := RegEx.create_from_string("hitbox: \\(forward: ([\\d.]+), up: ([\\d.]+), radius: ([\\d.]+)").search(part)
		var first: int = _timing[id][0] + 1
		var seen := 0
		for frame in range(first, first + _timing[id][1]):
			_pose(v, f, "attack", id, frame)
			var limb := _bone(v, HER_STRIKES[id]).origin
			if frame == first:
				var off := limb.distance_to(Vector3(0, float(ball.get_string(2)), float(ball.get_string(1)))) / float(ball.get_string(3))
				worst = maxf(worst, off)
				if off > 1.0:
					missing.append("%s (%.2f)" % [id, off])
			seen += int(_in_sight(v, limb) and (id != "v_kick" or _in_sight(v, _bone(v, "thigh.R").origin.lerp(_bone(v, "shin.R").origin, 0.5)))) # all of the long leg
		if seen < 2:
			hidden.append("%s (%d ticks)" % [id, seen])
		var burns: Array = v._info.trails["move_" + id].get("burns", [0, 0])
		var armed := RegEx.create_from_string("\\barmor: true").search(part) != null # not `pierce_armor`
		if burns[1] != (first - 1 + _timing[id][1] if armed else 0):
			unlit.append(id)
	check("%s: all %d strikes arrive where the rules hit, on the first tick that hits (at most %.0f%% of the way to the edge) %s" % [robot, HER_STRIKES.size(), worst * 100.0, missing], missing.is_empty())
	check("%s: from behind each of them shows beside or above her while it hits %s" % [robot, hidden], hidden.is_empty())
	check("%s: her lights burn exactly as long as the rules give her armour %s" % [robot, unlit], unlit.is_empty())
	var astray := []
	for id: String in ["v_heavy2", "v_palm", "v_inner", "v_overdrive", "v_jam"]:
		var ring: Array = v._info.trails["move_" + id].rings[0]
		_pose(v, f, "attack", id, roundi(ring[0]) + 1)
		var hand := _bone(v, HER_STRIKES[id]).origin
		if id == "v_heavy2":
			hand = (hand + _bone(v, "fingers.L").origin) / 2.0
		if ring[0] != _timing[id][0] or hand.distance_to(Vector3(ring[1], ring[2], ring[3])) > 0.2:
			astray.append(id)
	check("%s: in R R, E and F the ring of light opens on the first tick that hits, where the hand lands %s" % [robot, astray], astray.is_empty())


## Nothing of her between the camera and this spot.
func _in_sight(v: FigureFighter, spot: Vector3) -> bool:
	var parts := [["head", "head", 0.11], ["chest", "pelvis", 0.14]]
	for strip: Array in v._info.cloth.head:
		parts.append([strip[0], strip[1], 0.04])
	for strip: Array in v._info.cloth.pelvis: # sash and panels hang in a curve, so bone by bone
		var bone := v._skeleton.find_bone(strip[1])
		while v._skeleton.get_bone_name(bone) != strip[0]:
			var above := v._skeleton.get_bone_parent(bone)
			parts.append([v._skeleton.get_bone_name(above), v._skeleton.get_bone_name(bone), SILK])
			bone = above
	for part: Array in parts:
		var near := Geometry3D.get_closest_points_between_segments(CAMERA, spot, _bone(v, part[0]).origin, _bone(v, part[1]).origin)
		if near[0].distance_to(near[1]) < part[2]:
			return false
	return true


## No limb flips over, nothing stops dead or goes into the floor, she turns no faster than the eye can follow,
## and after the hit the limb goes the short way back into her stance.
func _strikes_flow(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var fastest := 0.0
	var longest := 0
	var lowest := 9.0
	var flips := 0.0
	var fallen: Array[String] = []
	var wandering: Array[String] = []
	var broken: Array[String] = []
	var kick := 0.0
	var most := 0.0
	for id: String in HER_STRIKES:
		var places: Array[Vector3] = []
		var turned := Basis.IDENTITY
		var elbows := {}
		var knees := {}
		var still := 0
		var way: Array[Vector3] = []
		for frame in range(1, _timing[id][2] + 1):
			_pose(v, f, "attack", id, frame)
			var here: Array[Vector3] = []
			for bone in ["head", "chest", "pelvis", "forearm.R", "forearm.L", "shin.R", "shin.L", "fingers.R", "fingers.L"]:
				here.append(_bone(v, bone).origin)
				lowest = minf(lowest, here[-1].y)
			for foot in ["foot.R", "foot.L"]:
				lowest = minf(lowest, (_bone(v, foot) * TOE).y)
			flips = maxf(flips, maxf(_elbow_jump(v, elbows), _knee_jump(v, knees)))
			for side: String in ["R", "L"]:
				if _knee_to_the_back(v, side) > KNEE_BACK:
					broken.append("%s tick %d %s (%d)" % [id, frame, side, roundi(_knee_to_the_back(v, side))])
			if id == "v_kick" and frame > _timing[id][0] and frame <= _timing[id][0] + _timing[id][1]:
				kick = maxf(kick, _knee(v, "R"))
			var now := _bone(v, "pelvis").basis.orthonormalized()
			if frame > 1:
				var turn := rad_to_deg((now * turned.inverse()).get_rotation_quaternion().get_angle())
				fastest = maxf(fastest, minf(turn, 360.0 - turn))
				var moved := 0.0
				for i in here.size():
					moved = maxf(moved, here[i].distance_to(places[i]))
				still = still + 1 if moved < 0.006 else 0
				longest = maxi(longest, still)
			places = here
			turned = now
			if frame > _timing[id][0] + _timing[id][1]:
				way.append((_bone(v, HER_STRIKES[id]).origin - _bone(v, "pelvis").origin).rotated(Vector3.UP, -_heading(v, "pelvis")))
		if _bone(v, "root").basis.y.normalized().dot(Vector3.BACK) < 0.99:
			fallen.append(id)
		var went := 0.0
		for i in range(1, way.size()):
			went += way[i].distance_to(way[i - 1])
		var detour := went - way[0].distance_to(way[-1])
		most = maxf(most, detour)
		if detour > HER_DETOUR:
			wandering.append("%s %.2f m" % [id, detour])
	check("%s: her legs bend as legs do: a knee never goes to her back by more than %d degrees, and in L L L the leg is nearly straight as it hits (%d degrees) %s" % [robot, KNEE_BACK, roundi(kick), broken], broken.is_empty() and kick < 30.0)
	check("%s: striking she turns at most %.0f degrees a tick, stands still for at most %d ticks, no elbow or knee flips over (%.0f cm)" % [robot, fastest, longest, flips * 100.0], fastest <= 51.0 and longest <= 3 and flips < ELBOW_SNAP)
	check("%s: no strike sinks into the floor (lowest %.1f cm), and each ends upright and facing ahead %s" % [robot, lowest * 100.0, fallen], lowest > -0.03 and fallen.is_empty())
	check("%s: after a strike the limb goes the short way into her stance (at most %.2f m extra) %s" % [robot, most, wandering], wandering.is_empty())


## In the air: the fists are closed before they arrive and on all ticks that hit, the hooks come from either side, and
## near the end both legs reach for the floor.
## Landing can end a strike at any moment: every limb then goes home, none faster than it went in the strike itself.
func _fights_in_the_air(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var open := -1.0
	var comes_from := {}
	for id: String in ["v_air1", "v_air2"]:
		var side: String = HER_STRIKES[id].right(1)
		for frame in range(_timing[id][0] - 2, _timing[id][0] + _timing[id][1] + 1):
			_pose(v, f, "attack", id, frame)
			open = maxf(open, _open(v, side))
			if frame == _timing[id][0] - 2:
				comes_from[id] = _bone(v, HER_STRIKES[id]).origin.x
	check("%s: in the air both fists are closed from two ticks before they hit (%.1f), one comes from her left (%.2f m), the other from her right (%.2f m)" % [robot, open, comes_from.v_air1, comes_from.v_air2],
		open < -0.8 and comes_from.v_air1 > 0.35 and comes_from.v_air2 < -0.35)

	for id: String in ["v_axe", "v_axe_a"]:
		_swings_all_of_her(robot, id, v, f)

	var highest := 0.0
	var stiffest := 180.0
	var fastest := 0.0
	var where := ""
	var flips := 0.0
	var limbs := ["fingers.R", "fingers.L", "foot.R", "foot.L"]
	for id: String in ["v_air1", "v_air2", "v_axe", "v_axe_a"]:
		var striking := 0.0
		var was := {}
		for frame in range(1, _timing[id][2] + 1):
			_pose(v, f, "attack", id, frame)
			for bone: String in limbs:
				var at := _bone(v, bone).origin
				striking = maxf(striking, at.distance_to(was.get(bone, at)))
				was[bone] = at
		for side: String in ["R", "L"]:
			highest = maxf(highest, _bone(v, "foot." + side).origin.y)
			stiffest = minf(stiffest, _knee(v, side))
		for cut_off: int in range(_timing[id][0] + 1, _timing[id][2] + 1, 3):
			f.grounded = false
			for frame in range(1, cut_off + 1):
				_pose(v, f, "attack", id, frame)
			f.grounded = true
			f.velocity = Vector3.ZERO
			f.state = "free"
			f.move = ""
			var elbows := {}
			_elbow_jump(v, elbows)
			var places := {}
			for t in 16:
				for bone: String in limbs:
					var at := _bone(v, bone).origin
					var went := at.distance_to(places.get(bone, at)) / striking
					if went > fastest:
						fastest = went
						where = "%s stopped at tick %d, %s" % [id, cut_off, bone]
					places[bone] = at
				v.on_tick(f)
				v.show_state(f, 1.0, 1.0 / 60.0) # a tick long, _pose would skip the blend
				flips = maxf(flips, _elbow_jump(v, elbows))
	check("%s: at the end of each strike in the air both legs reach for the floor (%.2f m up) with soft knees (%d degrees)" % [robot, highest, stiffest], highest < 0.16 and stiffest > 20.0)
	check("%s: landing in the middle of one, hands and feet go home at %d%% of the speed of the strike at most (%s), no elbow flips over (%.0f cm)" % [robot, roundi(fastest * 100.0), where, flips * 100.0], fastest < 1.0 and flips < ELBOW_SNAP)


## Her kick in the air is swung like a bat: the leg waits low on her right, crosses the enemy flat from right to left and
## is never lifted over her head first. Hips and shoulders go round with it, she falls away from it, and lands deep.
func _swings_all_of_her(robot: String, id: String, v: FigureFighter, f: Dictionary) -> void:
	var hits: int = _timing[id][0]
	var feet: Array[Vector3] = []
	var top := -9.0
	var turned := {"pelvis": 0.0, "chest": 0.0}
	var was := {}
	var low := 9.0
	for frame in range(1, hits + _timing[id][1] + 1):
		_pose(v, f, "attack", id, frame)
		var foot := _bone(v, "foot.R").origin
		feet.append(foot)
		top = maxf(top, foot.y - _bone(v, "head").origin.y)
		if frame <= hits - 3:
			low = minf(low, foot.y - _bone(v, "pelvis").origin.y)
		for bone: String in turned:
			var now := _heading(v, bone)
			if frame > hits - 4:
				turned[bone] += rad_to_deg(angle_difference(was[bone], now))
			was[bone] = now
	_pose(v, f, "attack", id, hits + 2)
	var away := _bone(v, "pelvis").origin.x - _bone(v, "head").origin.x
	var from := feet[hits - 3]
	var to := feet[hits + 2]
	var flat := absf(feet[hits].y - feet[hits - 2].y)
	check("%s: %s starts low (%.2f m under her hips), goes flat (%.2f m) from her right (%.2f m) to her left (%.2f m), never up to her head (%.2f m)" % [robot, id, -low, flat, from.x, to.x, top],
		low < -0.5 and flat < 0.25 and from.x < -0.5 and to.x > 0.6 and top < -0.2)
	check("%s: %s turns her hips by %d and her shoulders by %d degrees, and her head goes the other way (%.2f m)" % [robot, id, turned.pelvis, turned.chest, away], turned.pelvis > 90.0 and turned.chest > 110.0 and away > 0.2)

	f.state = "free"
	f.move = ""
	v.on_tick(f)
	v.show_state(f, 1.0, 1.0)
	var deepest := 9.0
	for t in 40:
		v.on_tick(f)
		v.show_state(f, 1.0, 1.0 / 60.0)
		deepest = minf(deepest, _bone(v, "pelvis").origin.y)
	var stands := _bone(v, "pelvis").origin.y
	check("%s: %s ends deep in her knees (%.2f m, standing %.2f m)" % [robot, id, deepest, stands], deepest < stands - 0.18)


## Each strike of a string begins in the pose the one before it has when the rules let the string go on. The parts of her
## body that run ahead or trail behind differ a little; the game blends that away in three ticks.
func _strings_hang_together(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var rules := _rules(robot)
	var gap := 0.0
	var links := 0
	for id: String in HER_STRIKES:
		var before := rules.get_slice("id: \"%s\"" % id, 1).get_slice("startup:", 0).get_slice("after: Some(\"", 1).get_slice("\")", 0)
		if not HER_STRIKES.has(before):
			continue
		links += 1
		var on := int(rules.get_slice("id: \"%s\"" % before, 1).get_slice("chain_from: ", 1).get_slice(",", 0))
		var places := {}
		for look: Array in [[before, on + 1], [id, 1]]:
			_pose(v, f, "attack", look[0], look[1])
			for bone in ["head", "pelvis", "fingers.R", "fingers.L", "forearm.R", "forearm.L", "foot.R", "foot.L"]:
				var at := _bone(v, bone).origin
				gap = maxf(gap, at.distance_to(places.get(bone, at)))
				places[bone] = at
	check("%s: in all %d links of her strings one strike flows into the next (%.1f cm apart)" % [robot, links, gap * 100.0], links == 8 and gap < 0.20)


func _rules(robot: String) -> String:
	return FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../assets/robots/%s.ron" % robot))


## How much further a knee went since the last look than the foot it belongs to.
func _knee_jump(v: FigureFighter, before: Dictionary) -> float:
	var most := 0.0
	var hips := _bone(v, "pelvis").affine_inverse()
	for side: String in ["R", "L"]:
		var knee := hips * _bone(v, "shin." + side).origin
		var foot := hips * _bone(v, "foot." + side).origin
		if before.has(side):
			most = maxf(most, knee.distance_to(before[side][0]) - foot.distance_to(before[side][1]))
		before[side] = [knee, foot]
	return most


## Cloth and hair swing when the figure turns, and hang still again soon after.
func _cloth_swings_and_rests(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var tips: Array[int] = []
	for bone: String in v._info.cloth:
		for strip: Array in v._info.cloth[bone]:
			tips.append(v._skeleton.find_bone(strip[1]))
	var now: Array[Vector3] = []
	now.resize(tips.size())
	var look := func() -> void:
		for i in tips.size():
			now[i] = v._skeleton.get_bone_global_pose(tips[i]).origin
	v._skeleton.skeleton_updated.connect(look)
	f.position = Vector3.ZERO
	f.velocity = Vector3.ZERO
	f.frozen = true # the figure itself holds still
	_pose(v, f, "free")
	await create_timer(1.5).timeout
	var hanging := now.duplicate()
	f.facing += PI / 2.0
	var swing := 0.0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() < start + 300:
		_pose(v, f, "free")
		await process_frame
		for i in tips.size():
			swing = maxf(swing, now[i].distance_to(hanging[i]))
	await create_timer(1.5).timeout
	var shaking := 0.0
	var off := 0.0
	var before := now.duplicate()
	for frame in 10:
		await process_frame
		for i in tips.size():
			shaking = maxf(shaking, now[i].distance_to(before[i]))
			off = maxf(off, now[i].distance_to(hanging[i]))
	v._skeleton.skeleton_updated.disconnect(look)
	f.facing = 0.0
	f.frozen = false
	check("%s: the cloth swings %.0f cm on a quick turn, then hangs as before (%.1f cm off) without shaking (%.1f mm)" % [robot, swing * 100.0, off * 100.0, shaking * 1000.0],
		swing > 0.05 and off < 0.03 and shaking < 1.0e-3)


## No leg goes through his coat as it swings: it falls beside a leg that steps forward and lies over one that goes back.
## Nor does the sheath, which lies on top of it.
func _coat_gives_way(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var s := v._skeleton
	var folds: Array = v._info.cloth.pelvis.map(func(strip: Array) -> Array:
		var chain := [s.find_bone(strip[1])]
		while s.get_bone_name(chain[0]) != strip[0]:
			chain.push_front(s.get_bone_parent(chain[0]))
		return chain)
	var spot := func(bone: int) -> Vector3: return s.get_bone_global_pose(bone).origin
	var seen := {} # the coat as it swings can only be read while the skeleton is updated
	var look := func() -> void:
		seen.folds = folds.map(func(chain: Array) -> Array: return chain.map(spot))
		var hung := s.get_bone_global_pose(s.find_bone("sheath"))
		seen.sheath = range(6).map(func(i: int) -> Vector3: return hung * Vector3(0, -0.0035 * i * (5 - i), 0.184 * i)) # its bow, as drawn
		seen.legs = ["R", "L"].map(func(side: String) -> Array: return ["thigh.", "shin.", "foot."].map(func(bone: String) -> Vector3: return spot.call(s.find_bone(bone + side))))
	s.skeleton_updated.connect(look)
	s.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var rules := _rules(robot)
	var runs := [["stands", "free", "", 40, Vector3.ZERO], ["guard", "guard", "", 30, Vector3.ZERO], ["holds R", "charging", "", 30, Vector3.ZERO],
		["runs", "free", "", 60, Vector3(0, 0, 6)], ["runs back", "free", "", 60, Vector3(0, 0, -4.2)], ["runs left", "free", "", 60, Vector3(5, 0, 0)], ["runs right", "free", "", 60, Vector3(-5, 0, 0)],
		["dash", "dodge", "", 23, Vector3(0, 0, 14)], ["dash back", "dodge", "", 23, Vector3(0, 0, -14)]]
	for state: String in ["guard_broken", "hit_stun", "launched", "knockdown", "get_up", "burst"]:
		runs.append([state, state, "", 22, Vector3.ZERO])
	for id: String in _timing:
		var speed := rules.get_slice("id: \"%s\"" % id, 1).get_slice("id: \"", 0).get_slice("lunge: ", 1)
		runs.append([id, "attack", id, _timing[id][2], Vector3(0, 0, float(speed))])
	var through := {"leg": {}, "sheath": {}}
	var ticks := 0
	var covered := 0
	for run: Array in runs:
		if run[0] not in ["knockdown", "get_up"]: # those follow the launch before them, as in a fight
			_at_rest(v, f)
			for i in 20:
				_go(v, f, "free")
				s.advance(1.0 / 60.0)
				s.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON) # now, not at the end of the frame
		for tick in range(1, run[3] + 1):
			f.velocity = run[4] if run[1] != "attack" or tick <= _timing[run[2]][0] + _timing[run[2]][1] else Vector3(0, 0, maxf(f.velocity.z - 1.0, 0.0))
			f.ticks = tick
			_go(v, f, run[1], run[2], tick)
			s.advance(1.0 / 60.0)
			s.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON) # now, not at the end of the frame
			ticks += 1
			var parts := {"leg": [], "sheath": range(5).map(func(i: int) -> Array: return [seen.sheath[i], seen.sheath[i + 1]])}
			for leg: Array in seen.legs:
				parts.leg.append_array([[leg[0].lerp(leg[1], 0.25), leg[1]], [leg[1], leg[2]]])
			for what: String in parts:
				if _through_coat(seen.folds, parts[what]):
					through[what][run[0]] = through[what].get(run[0], 0) + 1
			if run[0] in ["stands", "guard"]:
				covered += _coat_before(seen.folds, seen.legs[1])
	s.skeleton_updated.disconnect(look)
	s.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	f.velocity = Vector3.ZERO
	check("%s: standing and guarding, none of his coat hangs before the leg in front (%d)" % [robot, covered], covered == 0)
	for what: String in through:
		var calm := runs.slice(0, 7).map(func(run: Array) -> String: return run[0]).filter(func(n: String) -> bool: return through[what].has(n))
		var all := 0
		for n: int in through[what].values():
			all += n
		check("%s: standing, guarding, holding R and running, no %s goes through his coat %s" % [robot, what, calm], calm.is_empty())
		check("%s: in all his moves a %s passes the coat in %d of %d ticks %s" % [robot, what, all, ticks, through[what]], ticks > 1000 and all < ticks * COAT_LAGS[what])


## Whether one of these lines passes the coat: two halves of five folds each, with cloth between neighbours.
func _through_coat(folds: Array, lines: Array) -> bool:
	for i in 10:
		if i % 5 == 4:
			continue
		var a: Array = folds[i]
		var b: Array = folds[i + 1]
		for j in 5:
			var ends := [a[j + 1], b[j + 1]] if j < 4 else [a[4].lerp(a[5], 0.5), b[4].lerp(b[5], 0.5)] # the hem is torn
			for line: Array in lines:
				if Geometry3D.segment_intersects_triangle(line[0], line[1], a[j], b[j], ends[0]) != null or Geometry3D.segment_intersects_triangle(line[0], line[1], b[j], ends[1], ends[0]) != null:
					return true
	return false


## How many spots of the coat hang in front of this leg, seen from the enemy. A corner beside his hip is not in front.
func _coat_before(folds: Array, leg: Array) -> int:
	var count := 0
	for fold: Array in folds:
		for at: Vector3 in fold.slice(1):
			for part: Array in [[leg[0], leg[1]], [leg[1], leg[2]]]:
				var near: Vector3 = Geometry3D.get_closest_point_to_segment(at, part[0], part[1])
				if absf(at.x - near.x) < 0.08 and absf(at.y - near.y) < 0.2 and at.z > near.z + 0.04:
					count += 1
	return count


## A spin or a dodge leaves copies behind, and a moment later none is left.
func _ghosts_go_away(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var seen := 0
	var shown := func() -> int:
		return v._ghosts.get_children().filter(func(copy: Node3D) -> bool: return copy.visible).size()
	f.startup = 5
	f.active = 20
	for frame in range(1, 26):
		if robot == "striker":
			_pose(v, f, "attack", "razor_spin", frame)
		else:
			f.velocity = Vector3(0, 0, 15)
			_pose(v, f, "dodge")
		await process_frame
		seen = maxi(seen, shown.call())
	f.velocity = Vector3.ZERO
	for tick in 20:
		_pose(v, f, "free")
	check("%s: a %s leaves %d ghost, and %d stay" % [robot, "spin" if robot == "striker" else "dodge", seen, shown.call()], seen == 1 and shown.call() == 0)


## Running at `pace` times walking speed: a foot on the floor stays on its spot, and nothing sinks in.
func _feet_grip_the_floor(robot: String, v: FigureFighter, f: Dictionary, pace: float) -> void:
	f.position = Vector3.ZERO
	f.velocity = Vector3.ZERO
	_pose(v, f, "free")
	f.velocity = Vector3(0, 0, v._info.clips.run.speed * pace)
	var slip := 0.0
	var lowest := 9.0
	var standing := 0
	var before := {}
	for tick in 120:
		f.position += f.velocity / 60.0
		_pose(v, f, "free")
		for foot: String in ["foot.R", "foot.L"]:
			var toe: Vector3 = f.position + _bone(v, foot) * TOE
			lowest = minf(lowest, toe.y)
			if before.has(foot) and maxf(toe.y, before[foot].y) < 0.01:
				standing += 1
				slip = maxf(slip, absf(toe.z - before[foot].z))
			before[foot] = toe
	check("%s: running at %d%% speed, a standing foot slips at most %.1f cm a tick (toe down to %.1f cm, %d of 240)" % [robot, roundi(pace * 100.0), slip * 100.0, lowest * 100.0, standing],
		v.clip == "run" and slip < 0.015 and lowest > -0.02 and standing > 40)


## Puts him at rest somewhere and forgets what he did before.
func _at_rest(v: FigureFighter, f: Dictionary) -> void:
	f.position = Vector3.ZERO
	f.prev_position = Vector3.ZERO
	f.velocity = Vector3.ZERO
	f.ticks = 0
	for i in 40:
		_pose(v, f, "free", "", 0, 1.0 / 60.0)


## One tick on, as the game does it: he moves, then he is drawn.
func _go(v: FigureFighter, f: Dictionary, state: String, move := "", frame := 0) -> void:
	f.prev_position = f.position
	f.position += f.velocity / 60.0
	_pose(v, f, state, move, frame, 1.0 / 60.0)


## How far the foot that holds best slips on the floor since the last look, in metres. Below 0: no foot is on the floor.
func _slip(v: FigureFighter, before: Dictionary) -> float:
	var best := -1.0
	for foot: String in ["foot.R", "foot.L"]:
		for end: Vector3 in [TOE, HEEL, Vector3(0, 0, HEEL.z)]: # he may turn on any spot of the sole
			var at: Vector3 = v._skeleton.global_transform * v._skeleton.get_bone_global_pose(v._skeleton.find_bone(foot)) * end
			var key := "%s %.2f" % [foot, end.y]
			if before.has(key) and maxf(at.y, before[key].y) < 0.012:
				var slip := Vector2(at.x - before[key].x, at.z - before[key].z).length()
				best = slip if best < 0.0 else minf(best, slip)
			before[key] = at
	return best


## Holding R he stands, as the rules say, also straight out of a run: one step into the pose, then no foot stirs. Turning
## to the aim he steps round and doesn't twist on the spot.
func _stands_while_holding(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var speed := float(_rules(robot).get_slice("charge_walk_speed:", 1))
	var fast := float(_rules(robot).get_slice(" walk_speed:", 1))
	var stirs := 0.0
	var high := 0.0
	var slips := 0.0
	var steps := 0
	for way in 8:
		_at_rest(v, f)
		f.velocity = Vector3.BACK.rotated(Vector3.UP, way * PI / 4.0) * fast
		for tick in 20:
			_go(v, f, "free")
		f.velocity = Vector3.ZERO
		var before := {}
		for tick in 60:
			f.ticks = mini(tick, 17)
			_go(v, f, "charging")
			if tick < 30:
				continue
			for foot: String in ["foot.R", "foot.L"]:
				var toe: Vector3 = _bone(v, foot) * TOE
				if before.has(foot):
					stirs = maxf(stirs, toe.distance_to(before[foot]))
				before[foot] = toe
				high = maxf(high, toe.y)
	_at_rest(v, f)
	var facing: float = f.facing
	var soles := {}
	var up := {"foot.R": false, "foot.L": false}
	for tick in 90:
		f.ticks = mini(tick, 17)
		if tick >= 30:
			f.prev_facing = f.facing
			f.facing += PI / 60.0
		_go(v, f, "charging")
		var slip := _slip(v, soles)
		if tick > 30:
			slips = maxf(slips, slip)
			for foot: String in up:
				var lifted: bool = (_bone(v, foot) * TOE).y > 0.03
				steps += int(lifted and not up[foot])
				up[foot] = lifted
	f.facing = facing
	f.prev_facing = facing
	check("%s: holding R he can't walk (%.1f m/s) and stands still, out of a run in all 8 directions too: no foot stirs more than %.2f cm a tick (toes %.1f cm up)" % [robot, speed, stirs * 100.0, high * 100.0],
		speed == 0.0 and stirs < 0.002 and high < 0.03)
	check("%s: holding R and turning half round in a second he takes %d steps, the foot that stands slips at most %.1f cm a tick" % [robot, steps, slips * 100.0], steps >= 2 and slips < 0.01)


## Running sideways and diagonally the feet grip the floor too, not only forwards and backwards. `slowed`: with slowed legs.
func _runs_every_way(robot: String, v: FigureFighter, f: Dictionary, slowed := false) -> void:
	var legs := float(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../assets/rules/combat.ron")).get_slice("slowed_walk:", 1)) if slowed else 1.0
	var rules := _rules(robot)
	var most := 0
	var worst := 0.0
	for way in 8:
		_at_rest(v, f)
		var speed := float(rules.get_slice(" walk_speed:", 1)) * (float(rules.get_slice("backpedal:", 1)) if way in [3, 4, 5] else 1.0) * legs
		f.velocity = Vector3.BACK.rotated(Vector3.UP, way * PI / 4.0) * speed
		var before := {}
		var slips := 0
		for tick in 90:
			_go(v, f, "free")
			var slip := _slip(v, before)
			if tick > (8 if slowed else 6): # the first steps go from his stance into the run
				slips += int(slip > GRIP)
				worst = maxf(worst, slip)
		most = maxi(most, slips)
	check("%s: %s, in all 8 directions a foot that stands slips on at most %d of 83 ticks (%.1f cm)" % [robot, "with slowed legs (%d%%)" % roundi(legs * 100.0) if slowed else "running", most, worst * 100.0], most <= 3 and worst < 0.04 and (legs > 0.2 and legs < 1.0 or not slowed))


## Every move on the ground, with the lunge the rules give it and from the pose it follows in the game: he never goes over
## the floor on feet that slide. Dashes too fast for legs skim over it on both feet; those are listed in SKIMS.
func _no_move_glides(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var moves := {}
	for part in _rules(robot).split("MoveDef(").slice(1):
		if not "air: true" in part:
			moves[part.get_slice("id: \"", 1).get_slice("\"", 0)] = part
	var gliding: Array[String] = []
	var skimming: Array[String] = []
	var most := 0.0
	var where := ""
	var snap := 0.0
	var snaps := ""
	for id: String in moves:
		_at_rest(v, f)
		if "input: Power" in moves[id]:
			for tick in 40:
				f.ticks = tick
				_go(v, f, "charging")
		var before := {}
		var string: Array[String] = [id]
		while "after: Some(" in moves[string[0]]:
			string.push_front(moves[string[0]].get_slice("after: Some(\"", 1).get_slice("\"", 0))
		for i in string.size() - 1:
			_play(v, f, moves[string[i]], string[i], int(moves[string[i]].get_slice("chain_from: ", 1).get_slice(",", 0)), before)
		var ways := _play(v, f, moves[id], id, _timing[id][2], before)
		if ways.x > most:
			most = ways.x
			where = id
		if ways.x > GLIDES:
			gliding.append("%s %.0f cm" % [id, ways.x * 100.0])
		if ways.y > HOPS:
			skimming.append(id)
		if ways.z > snap:
			snap = ways.z
			snaps = id
	f.position = Vector3.ZERO
	f.prev_position = Vector3.ZERO
	f.velocity = Vector3.ZERO
	check("%s: in none of %d moves on the ground his feet slide over the floor (at most %.0f cm, %s) %s" % [robot, moves.size(), most * 100.0, where, gliding], moves.size() > 8 and gliding.is_empty())
	check("%s: only the dashes too fast for legs skim over the floor: %s" % [robot, skimming], skimming == SKIMS[robot])
	check("%s: no knee snaps while the feet are held (%.0f cm, %s)" % [robot, snap * 100.0, snaps], snap < KNEE_SNAP)


## Plays a move up to a tick with its lunge. Returns how far he went on sliding feet, how far skimming over the floor, and the
## furthest a knee snapped.
func _play(v: FigureFighter, f: Dictionary, rules: String, id: String, to: int, before: Dictionary) -> Vector3:
	var fast := float(rules.get_slice("lunge: ", 1))
	var hitting := float(rules.get_slice("active_lunge: Some(", 1)) if "active_lunge" in rules else fast
	var brakes := float(_rules(f.robot).get_slice("friction:", 1)) * 2.0 / 60.0
	var ways := Vector3.ZERO
	var knees := {}
	for frame in range(1, to + 1):
		var speed: float = fast if frame <= _timing[id][0] else hitting if frame <= _timing[id][0] + _timing[id][1] else maxf(f.velocity.z - brakes, 0.0)
		f.velocity = Vector3(0, 0, speed)
		_go(v, f, "attack", id, frame)
		ways.z = maxf(ways.z, _knee_jump(v, knees))
		if speed <= 0.6:
			_slip(v, before)
			continue
		var slip := _slip(v, before)
		if slip > GRIP:
			ways.x += speed / 60.0
		elif slip < 0.0 and v._feet._feet.any(func(foot: RefCounted) -> bool: return foot.flies):
			ways.y += speed / 60.0
	return ways


## The longer she holds R, the further up her arm the light goes. It is full just as the rules let the strike go, and
## goes out again after it.
func _arm_lights_up(robot: String, v: FigureFighter, f: Dictionary) -> void:
	if robot != "vex":
		_pose(v, f, "charging")
		check("%s: only Vex's arm lights up" % robot, v._charge == 0.0)
		return
	var full := int(_rules(robot).get_slice("charge_ticks:", 1).get_slice(",", 0))
	_at_rest(v, f)
	var last := -1.0
	var grows := true
	for tick in full:
		f.ticks = tick
		_go(v, f, "charging")
		grows = grows and v._charge > last
		last = v._charge
	_go(v, f, "attack", "v_reach", _timing.v_reach[0] + 1)
	var striking := v._charge
	_go(v, f, "attack", "v_reach", _timing.v_reach[2])
	check("%s: holding R her arm gets brighter on every one of %d ticks (to %.0f%%), burns as the palm lands (%.0f%%) and is dark at the end (%.0f%%)" % [robot, full, last * 100.0, striking * 100.0, v._charge * 100.0],
		grows and last > 0.9 and striking == 1.0 and v._charge == 0.0)
