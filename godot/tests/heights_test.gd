extends SceneTree
## Checks raised and sunken floors in the real 3D game, on the stage "Step Yard": that they are drawn where the rules
## have them, and that figures, rings, effects, the aim line and the camera go up and down with them.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/heights_test.gd

const FigureFighter := preload("res://scripts/figure_fighter.gd")
const ArenaBase := preload("res://scripts/arena_base.gd")
const Effects := preload("res://scripts/fight_effects.gd")
const Feet := preload("res://scripts/feet.gd")

const CLIMB := 0.35 # as in the rules
const FOREARM := 0.31 # metres to the hand
const SOLES: Array[Vector3] = [Feet.TOE, Feet.HEEL]

var main: Node
var arena: ArenaBase
var failures := 0
var dice := RandomNumberGenerator.new()

var _way := Vector2.ZERO
var _aim := 0.0


func _initialize() -> void:
	main = load("res://main_3d.tscn").instantiate()
	main.arena = "step_yard"
	main.robots = PackedStringArray(["striker", "vex"])
	main.bot_mode = "Stand"
	main.scripted_input = func(_tick: int) -> Array: return [_way, _aim, 0]
	root.add_child(main)
	_run.call_deferred()


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _run() -> void:
	arena = main.get_node("Arena")
	dice.seed = 5
	await physics_frame
	_floors_are_drawn([-0.9, 0.0, 0.6, 1.2])
	_steps_have_sides_and_lines()
	_the_deeper_the_darker()
	_marks_lie_there()
	for robot: String in ["striker", "vex"]:
		var f := {"robot": robot, "state": "free", "move": "", "frame": 0, "startup": 0, "active": 0, "combo_hits": 0, "ticks": 0, "facing": 0.0, "grounded": true, "frozen": false,
			"velocity": Vector3.ZERO, "position": Vector3.ZERO, "prev_position": Vector3.ZERO}
		var v := FigureFighter.new()
		root.add_child(v)
		v.setup(f, Color.WHITE)
		v.ground = arena
		_stands_on_steps(robot, v, f)
		_runs_over_steps(robot, v, f)
		_lies_on_steps(robot, v, f)
		_lies_at_an_edge(robot, v, f)
		_ring_lies_there(robot, v, f)
		v.queue_free()
	_effects_know_the_floor()
	_aim_line_lies_there()
	await _camera_follows()
	await _bots_fight_there()
	check("every fighter is drawn on the floors of this stage", main._views.all(func(v: Node3D) -> bool: return v.ground == arena))
	await _a_round_pit()
	# The same walls with nothing raised between them: all of it goes.
	arena.setup(main._host.arena_half_extents(), main._host.arena_walls(), main._host.arena_wired())
	check("another stage with the same walls is built anew", not arena.has_levels() and arena._levels.size() == 1 and arena.floor_at(Vector3(-13.5, 0, 0)) == 0.0)
	print("%d failures" % failures)
	quit(1 if failures else 0)


# ---------------------------------------------------------------- what is drawn

func rules_at(at: Vector3) -> float:
	return main._host.floor_at(Vector2(at.x, at.z))


## Metres inside of the closest wall.
func room_at(at: Vector3) -> float:
	return arena._rules.map(func(w: Dictionary) -> float: return w.from_middle - Vector2(at.x, at.z).dot(w.out)).min()


## Corners and colours of all triangles of the floor, its sides and its lines: [a, b, c, colour, glows]. Metal that runs
## over the floor has no colour and is left out.
func triangles() -> Array:
	var all := []
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", false, false):
		if m.mesh is not ArrayMesh or m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] == null:
			continue
		var data := m.mesh.surface_get_arrays(0)
		var corners: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var glows: bool = m.material_override is StandardMaterial3D and m.material_override.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		for i in range(0, corners.size(), 3):
			all.append([corners[i], corners[i + 1], corners[i + 2], data[Mesh.ARRAY_COLOR][i], glows])
	return all


## The same in the Foundry, whose pit has 24 edges and is painted.
func _a_round_pit() -> void:
	var yard := arena
	main.arena = "foundry"
	main.start_match()
	await physics_frame
	arena = main.get_node("Arena")
	print("      in the Foundry:")
	_floors_are_drawn([-0.9, 0.0])
	_steps_have_sides_and_lines()
	var light := {}
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", false, false):
		if m.material_override is ShaderMaterial and m.material_override.get_shader_parameter("picture") == arena.FLOOR:
			var data := m.mesh.surface_get_arrays(0)
			for i: int in data[Mesh.ARRAY_VERTEX].size():
				light[snappedf(data[Mesh.ARRAY_VERTEX][i].y, 0.1)] = snappedf(data[Mesh.ARRAY_COLOR][i].r, 0.01)
	check("the pit is darker than the floor around it (%s)" % light, light.get(-0.9, 9.0) < 0.8 and light.get(0.0, 0.0) == 1.0 and light.values().max() == 1.0 and light.values().min() == light[-0.9])
	main.arena = "step_yard"
	main.start_match()
	await physics_frame
	arena = main.get_node("Arena")
	check("and back in Step Yard it is as before", arena != yard and arena.get_script() == load("res://scripts/grey_arena.gd") and arena.has_levels())


## Seen from straight above, what is drawn is as high as the rules say, everywhere.
func _floors_are_drawn(heights: Array) -> void:
	var solid := TriangleMesh.new()
	var faces := PackedVector3Array()
	for t: Array in triangles():
		faces.append_array(t.slice(0, 3))
	solid.create_from_faces(faces)
	var worst := 0.0
	var slope := 0.0
	var levels := {}
	var on_stairs := 0
	for i in 6000:
		var at := Vector3(dice.randf_range(-19.9, 19.9), 3.0, dice.randf_range(-19.9, 19.9))
		if i % 3 == 0: # more of them round the edges
			var part: Dictionary = main._host.arena_parts().pick_random()
			var on: Vector2 = part.corners[i % part.corners.size()].lerp(part.corners[(i + 1) % part.corners.size()], dice.randf())
			at = Vector3(on.x + dice.randf_range(-0.5, 0.5), 3.0, on.y + dice.randf_range(-0.5, 0.5))
		if room_at(at) < 0.05:
			continue
		var found := solid.intersect_segment(at, at + Vector3.DOWN * 5.0)
		var height: float = found.position.y if found else -9.0
		var near_edge := [Vector3(0.01, 0, 0), Vector3(-0.01, 0, 0), Vector3(0, 0, 0.01), Vector3(0, 0, -0.01)].any(func(by: Vector3) -> bool: return absf(arena.floor_at(at + by) - arena.floor_at(at)) > 0.001)
		if near_edge:
			continue
		worst = maxf(worst, absf(height - arena.floor_at(at)))
		slope = maxf(slope, absf(rules_at(at) - arena.floor_at(at)))
		on_stairs += int(arena.slope_at(at) != Vector2.ZERO)
		levels[snappedf(rules_at(at), 0.1)] = true
	check("the floor is drawn as high as the rules have it (off by %.1f cm; on stairs, at %d spots, the steps by %.1f cm)" % [worst * 100.0, on_stairs, slope * 100.0],
		worst < 0.012 and slope < ArenaBase.STEP / 2.0 + 0.01 and on_stairs > 150 and heights.all(func(h: float) -> bool: return levels.has(snappedf(h, 0.1))))


## Wherever the floor jumps there is an upright side that looks down the step, and a line along the edge above it.
func _steps_have_sides_and_lines() -> void:
	var sides := []
	var lines := []
	var wrong := 0
	for t: Array in triangles():
		var out: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
		var middle: Vector3 = (t[0] + t[1] + t[2]) / 3.0
		if room_at(middle) < 0.03 or maxf(t[0].y, maxf(t[1].y, t[2].y)) - minf(t[0].y, minf(t[1].y, t[2].y)) < 0.011 and absf(out.y) < 0.9 or out.y < -0.9:
			continue # of a wall, or of the thin marks in the floor
		if maxf(t[0].y, maxf(t[1].y, t[2].y)) < -0.95:
			continue # of what carries the floor, below all of it
		if t[4]:
			lines.append(t)
		elif absf(out.y) < 0.1:
			sides.append(t)
			wrong += int(arena.floor_at(middle + out * 0.02) >= arena.floor_at(middle - out * 0.02))
		else:
			wrong += int(out.y < 0.9)
	check("every floor looks up and every side of a step down that step (%d sides)" % sides.size(), wrong == 0 and sides.size() > 150)

	var solid := TriangleMesh.new()
	var faces := PackedVector3Array()
	for t: Array in sides:
		faces.append_array(t.slice(0, 3))
	solid.create_from_faces(faces)
	var above := TriangleMesh.new()
	faces.clear()
	for t: Array in lines:
		faces.append_array(t.slice(0, 3))
	above.create_from_faces(faces)
	var seen := 0
	var open := 0
	var unmarked := 0
	var marked_wrong := 0
	for part: Dictionary in main._host.arena_parts():
		for i: int in part.corners.size():
			var a: Vector2 = part.corners[i]
			var b: Vector2 = part.corners[(i + 1) % part.corners.size()]
			for k in 24:
				var on := a.lerp(b, (k + 0.5) / 24.0)
				var at := Vector3(on.x, 0, on.y)
				var out := Vector3((b - a).orthogonal().x, 0, (b - a).orthogonal().y).normalized()
				if room_at(at) < 0.2:
					continue
				var one := arena.floor_at(at + out * 0.03)
				var other := arena.floor_at(at - out * 0.03)
				if absf(one - other) < 0.03:
					continue
				var down := out if one < other else -out
				var high := maxf(one, other)
				for height: float in [0.1, 0.5, 0.9]:
					var y := lerpf(minf(one, other), high, height)
					seen += 1
					open += int(solid.intersect_segment(at + down * 0.03 + Vector3.UP * y, at - down * 0.03 + Vector3.UP * y).is_empty())
				var line := above.intersect_segment(at - down * 0.07 + Vector3.UP * (high + 0.02), at - down * 0.07 + Vector3.UP * (high - 0.02))
				if absf(one - other) > CLIMB:
					unmarked += int(line.is_empty())
				else:
					marked_wrong += int(not line.is_empty())
	check("no step is open at its side (%d of %d)" % [open, seen], open == 0 and seen > 500)
	check("every edge you can't walk up has its clear line, the others don't (%d, %d wrong)" % [unmarked, marked_wrong], unmarked == 0 and marked_wrong == 0)
	# Clear are the lines of those edges, faint the ones between the steps of stairs.
	var clear := 0
	var faint := 0
	var wrong_tone := 0
	for t: Array in lines:
		var middle: Vector3 = (t[0] + t[1] + t[2]) / 3.0
		if t[0].y != t[1].y or t[1].y != t[2].y:
			continue # seen from below, only the clear ones have that
		var drop := 0.0
		for k in 8:
			drop = maxf(drop, middle.y - arena.floor_at(middle + Vector3(0.12, 0, 0).rotated(Vector3.UP, k * PI / 4.0)))
		var tone: Color = arena.EDGE if drop > CLIMB else arena.SMALL_EDGE
		clear += int(drop > CLIMB)
		faint += int(drop <= CLIMB)
		wrong_tone += int(not _same(t[3], tone))
	check("it is clear where the floor drops too far to walk up again (%d pieces) and faint on stairs (%d), %d wrong" % [clear, faint, wrong_tone], wrong_tone == 0 and clear > 50 and faint > 50)


## The marks of the four directions lie on the floor there is, and no floor goes on beyond a wall.
func _marks_lie_there() -> void:
	var marks := [0, 0, 0, 0]
	var off := 0.0
	var beyond := 0.0
	for t: Array in triangles():
		for quarter in 4:
			if absf(t[0].y - t[1].y) + absf(t[1].y - t[2].y) < 0.001 and _same(t[3], arena.QUARTERS[quarter].darkened(0.5)) and (t[2] - t[0]).cross(t[1] - t[0]).y > 0.0:
				marks[quarter] += 1
				for corner: Vector3 in t.slice(0, 3):
					off = maxf(off, absf(corner.y - arena.floor_at(corner) - 0.005))
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", false, false):
		if m.material_override is ShaderMaterial and m.mesh is ArrayMesh:
			for corner: Vector3 in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				beyond = maxf(beyond, -room_at(corner))
	check("the marks before each wall (%s) lie on its floor (off by %.1f cm), and no floor goes on beyond a wall (%.1f cm)" % [marks, off * 100.0, beyond * 100.0],
		marks == [2, 4, 6, 8] and off < 0.002 and beyond < 0.01)


## A mesh keeps colours in 8 bits.
func _same(a: Color, b: Color) -> bool:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) < 0.006


func _the_deeper_the_darker() -> void:
	var light := {}
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", false, false):
		if m.material_override is ShaderMaterial and m.mesh is ArrayMesh:
			var brightest: float = m.material_override.get_shader_parameter("brightest")
			var data := m.mesh.surface_get_arrays(0)
			for i: int in data[Mesh.ARRAY_VERTEX].size():
				light[snappedf(data[Mesh.ARRAY_VERTEX][i].y, 0.1)] = data[Mesh.ARRAY_COLOR][i].r * brightest
	var heights := [-0.9, 0.0, 0.6, 1.2]
	var shown: Array = heights.map(func(h: float) -> float: return light.get(snappedf(h, 0.1), 0.0))
	check("the higher a floor the lighter it is (%s at %s m), and none is bright" % [shown.map(func(l: float) -> String: return "%.2f" % l), heights],
		range(3).all(func(i: int) -> bool: return shown[i + 1] > shown[i] * 1.12) and absf(shown[1] - 1.0) < 0.02 and arena.PLATES[1].get_luminance() * shown[3] < 0.3)


# ---------------------------------------------------------------- figures

## Drawn once a tick, as the game does it.
func _go(v: FigureFighter, f: Dictionary, state: String, ticks := 0) -> void:
	f.prev_position = f.position
	f.position += f.velocity / 60.0
	f.position.y = rules_at(f.position)
	f.state = state
	f.ticks = ticks
	v.on_tick(f)
	v.show_state(f, 1.0, 1.0 / 60.0)


func _put(v: FigureFighter, f: Dictionary, at: Vector2, facing: float) -> void:
	f.position = Vector3(at.x, main._host.floor_at(at), at.y)
	f.velocity = Vector3.ZERO
	f.facing = facing
	f.state = "free"
	v.on_tick(f)
	v.start_over(f)
	for i in 40:
		_go(v, f, "free")


func _bone(v: FigureFighter, bone: String) -> Transform3D:
	return v._skeleton.global_transform * v._skeleton.get_bone_global_pose(v._skeleton.find_bone(bone))


## How far each sole is above the floor drawn below it (its lower end, and that is over the upper step of two).
func _soles(v: FigureFighter) -> Array[float]:
	var above: Array[float] = []
	for foot: String in ["foot.R", "foot.L"]:
		var ends: Array[Vector3] = [_bone(v, foot) * SOLES[0], _bone(v, foot) * SOLES[1]]
		above.append(minf(ends[0].y, ends[1].y) - maxf(arena.floor_at(ends[0]), arena.floor_at(ends[1])))
	return above


## A spot on each of the stairs, this far down them.
func _on_stairs(far: float) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for stairs in arena._flights:
		spots.append(stairs.top + stairs.down * stairs.long * far)
	return spots


## Standing, guarding or aiming in any direction, both feet are on a step, not in it and not over it.
func _stands_on_steps(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var low := 9.0
	var high := -9.0
	var poses := 0
	for far: float in [0.3, 0.5, 0.65]:
		for at in _on_stairs(far):
			for way in 6:
				_put(v, f, at, way * PI / 3.0)
				for state: String in ["free", "guard"]:
					for i in 30:
						_go(v, f, state)
					poses += 1
					for sole in _soles(v):
						low = minf(low, sole)
						high = maxf(high, sole)
	check("%s: standing and guarding on stairs, in %d poses, both feet are on a step (%.1f to %.1f cm above it)" % [robot, poses, low * 100.0, high * 100.0], low > -0.02 and high < 0.04)


## Running up and down, the foot that is down is on a step and stays there.
func _runs_over_steps(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var lowest := 9.0
	var deep := 0
	var all := 0
	var steady := 0
	var slip := 0.0
	var slips := 0
	var jumps := 0.0
	for stairs in arena._flights:
		for way: float in [1.0, -1.0]:
			var on := Vector3(stairs.down.x, 0, stairs.down.y) * way
			_put(v, f, stairs.top + stairs.down * (stairs.long if way < 0.0 else 0.0) - Vector2(on.x, on.z) * 2.0, atan2(on.x, on.z))
			f.velocity = on * v._info.clips.run.speed
			var before := {}
			var was: Array[float] = []
			for tick in 10: # already running when the stairs begin
				_go(v, f, "free")
			for tick in roundi((stairs.long + 1.6) / f.velocity.length() * 60.0):
				_go(v, f, "free")
				var soles := _soles(v)
				var steps: Array[float] = [v._feet._feet[0].floor_there, v._feet._feet[1].floor_there]
				for k in 2 if was else 0:
					jumps = maxf(jumps, absf(steps[k] - was[k]))
				was = steps
				for k in 2:
					all += 1
					deep += int(soles[k] < -0.04)
					lowest = minf(lowest, soles[k])
					var toe: Vector3 = _bone(v, ["foot.R", "foot.L"][k]) * Feet.TOE
					var over := toe.y - arena.floor_at(toe)
					if before.has(k) and maxf(absf(over), absf(before[k][1])) < 0.01:
						steady += 1
						var slid := Vector2(toe.x - before[k][0].x, toe.z - before[k][0].z).length()
						slips += int(slid > 0.025)
						slip = maxf(slip, slid)
					before[k] = [toe, over]
			f.velocity = Vector3.ZERO
	check("%s: running up and down stairs the feet go into a step at %d of %d looks (%.1f cm), a standing one slips at %d of %d (%.1f cm at most), none jumps to the next step (%.1f cm a tick)" % [robot, deep, all, lowest * 100.0, slips, steady, slip * 100.0, jumps * 100.0],
		jumps < 0.13 and deep < all / 25.0 and lowest > -0.12 and steady > 60 and slips < steady / 25.0 and slip < 0.08)


## Lying on stairs, or low over them, the body follows the slope and nothing of it is deep in a step.
func _lies_on_steps(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var joints := {"pelvis": 0.0, "chest": 0.0, "head": 0.0, "shin.R": 0.0, "shin.L": 0.0, "foot.R": 0.0, "foot.L": 0.0, "forearm.R": -FOREARM, "forearm.L": -FOREARM}
	var lowest := {}
	var highest := 0.0
	for state: String in ["knockdown", "dodge"]:
		lowest[state] = 9.0
		for at: Vector2 in _on_stairs(0.05) + _on_stairs(0.5) + _on_stairs(0.95) + _on_stairs(1.2):
			for way in 4:
				_put(v, f, at, way * PI / 2.0)
				var on := Vector3(sin(f.facing), 0, cos(f.facing))
				v.take_hit({"position": f.position + on}, f)
				for tick in 40:
					f.velocity = on * 0.2 if state == "dodge" else Vector3.ZERO # hardly from the spot, or he leaves the stairs
					_go(v, f, state, 40 - tick)
					if tick < 15:
						continue
					for bone: String in joints:
						var there := _bone(v, bone) * Vector3(0, 0, joints[bone])
						lowest[state] = minf(lowest[state], there.y - arena.floor_at(there))
					if state == "knockdown":
						highest = maxf(highest, _bone(v, "chest").origin.y - rules_at(_bone(v, "chest").origin))
	check("%s: lying on stairs nothing of the body is in them (lowest joint %.1f cm above the steps, dodging %.1f), and nobody hovers (chest at most %.0f cm)" % [robot, lowest.knockdown * 100.0, lowest.dodge * 100.0, highest * 100.0],
		lowest.knockdown > 0.0 and lowest.dodge > 0.0 and highest < 0.5)


## Right above or below an edge the body lies flat: it doesn't lean into the depth or up the side.
func _lies_at_an_edge(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var leans := 0.0
	for at: Vector2 in [Vector2(-16.6, 3.0), Vector2(-17.5, 3.0), Vector2(0.0, 5.4), Vector2(0.0, 6.5)]: # platform and pit, both sides
		for way in 4:
			_put(v, f, at, way * PI / 2.0)
			for tick in 30:
				_go(v, f, "knockdown", 40 - tick)
			leans = maxf(leans, absf(v._figure.rotation.x) + absf(v._figure.rotation.z) + absf(v._figure.position.y))
	check("%s: at a high edge the body lies flat (%.3f)" % [robot, leans], leans < 0.001)


## The ring under a fighter lies on the floor below him, also while he is in the air, and over the edges of the steps.
func _ring_lies_there(robot: String, v: FigureFighter, f: Dictionary) -> void:
	var worst := 0.0
	for at: Vector2 in [Vector2(0, 0), Vector2(-13.5, 2), Vector2(12, 5), Vector2(18, 0), Vector2(0, 12)]:
		_put(v, f, at, 0.0)
		f.position.y += 1.0
		f.prev_position = f.position
		f.grounded = false
		v.show_state(f, 1.0, 1.0 / 60.0)
		f.grounded = true
		worst = maxf(worst, absf(v._ring.global_position.y - rules_at(f.position) - 0.03))
	var low := 9.0
	var high := -9.0
	for at in _on_stairs(0.5):
		_put(v, f, at, 0.0)
		for k in 16:
			var on: Vector3 = v._ring.global_transform * (Vector3(0.76, 0, 0).rotated(Vector3.UP, TAU * k / 16.0))
			low = minf(low, on.y - rules_at(on))
			high = maxf(high, on.y - rules_at(on))
	check("%s: the ring lies on every floor (off by %.1f cm), on stairs %.1f to %.1f cm over the slope" % [robot, worst * 100.0, low * 100.0, high * 100.0], worst < 0.005 and low > 0.05 and high < 0.18)


# ---------------------------------------------------------------- effects, aim line, camera

## Marks, dust, rings, sparks and the light under a flying blade are on the floor where they happen.
func _effects_know_the_floor() -> void:
	var fx: Node3D = main._effects
	var worst := 0.0
	var fallen := 0.0
	var whirls := 0
	for at: Vector2 in [Vector2(0, 0), Vector2(-13.5, 2), Vector2(12, 5), Vector2(18, 0), Vector2(0, 12)]:
		var on := Vector3(at.x, main._host.floor_at(at), at.y)
		fx.clear()
		fx.add_note({"note": "Floor bounce", "position": on, "slot": 0}, Effects.BLOCK)
		for p: Effects.Piece in fx._pieces:
			if p.kind == Effects.Kind.CRACK:
				worst = maxf(worst, absf(p.at.y - on.y - Effects.FLOOR))
		fx.clear()
		fx.add_note({"note": "Break out", "position": on + Vector3.UP, "slot": 0, "reach": 3.0}, Effects.BLOCK)
		for p: Effects.Piece in fx._pieces:
			if p.kind == Effects.Kind.RING: # drawn where `floor_there` says
				worst = maxf(worst, absf(p.floor_there - on.y - Effects.FLOOR))
		fx.clear()
		fx._sparks(on + Vector3.UP * 0.4, Vector3.DOWN * 3.0, 0.5, 30, Effects.HIT)
		for i in 12:
			fx.show_pieces(1.0 / 60.0, main.camera)
			for p: Effects.Piece in fx._pieces:
				fallen = minf(fallen, p.at.y - on.y)
		fx.show_projectiles([{"team": 0, "velocity": Vector3(20, 0, 0), "position": on + Vector3.UP, "prev_position": on + Vector3.UP, "radius": 0.5}], 1.0, 0)
		worst = maxf(worst, absf(fx._lights[0].position.y - on.y - Effects.FLOOR))
		# A body thrown hard whirls up dust below itself.
		fx.clear()
		fx._ticks = 0
		fx._rushes_by({"position": on + Vector3.UP * 1.5, "height": 2.0}, Vector3.RIGHT)
		for p: Effects.Piece in fx._pieces:
			if p.kind == Effects.Kind.DUST:
				worst = maxf(worst, absf(p.at.y - on.y - 0.08))
		# So does a heavy blow to somebody who stands, on every floor.
		fx.clear()
		var to := {"position": on, "radius": 0.45, "armor": 0.0}
		fx.add_hit({"position": on + Vector3.UP, "blocked": false, "counter": false, "damage": 200, "heavy": true, "guard_broken": false, "knocked_out": false, "defender": 1},
			Vector3.RIGHT, false, {"position": on + Vector3.BACK}, to)
		whirls += int(fx._pieces.any(func(p: Effects.Piece) -> bool: return p.kind == Effects.Kind.DUST and absf(p.at.y - on.y) < 0.1))
	fx.clear()
	fx.show_projectiles([], 1.0, 0)
	check("a heavy blow whirls up dust on every floor (%d of 5)" % whirls, whirls == 5)
	check("marks, rings, dust and the light of a flying blade lie on every floor (off by %.1f cm), and no spark falls through it (%.1f cm)" % [worst * 100.0, fallen * 100.0], worst < 0.09 and fallen > -0.01)


## The line goes up and down with the floor.
func _aim_line_lies_there() -> void:
	var line: MeshInstance3D = main._aim_line
	var worst := 0.0
	var most := 0
	for i in 200:
		var from := Vector3(dice.randf_range(-19, 19), 0, dice.randf_range(-19, 19))
		line.lay(from, dice.randf_range(-PI, PI))
		var corners: PackedVector3Array = line.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		most = maxi(most, corners.size() / 6)
		for k in range(0, corners.size(), 6):
			var near := (corners[k] + corners[k + 5]) / 2.0
			var far := (corners[k + 1] + corners[k + 2]) / 2.0
			for n in 9: # up to half a piece from its ends the next floor may begin
				var at := near.lerp(far, (n + 0.5) / 9.0)
				if minf(at.distance_to(near), at.distance_to(far)) > 0.065 and room_at(at) > 0.0:
					worst = maxf(worst, absf(at.y - arena.floor_at(at) - line.ABOVE))
	check("the aim line lies on the floor, over edges and stairs too (off by %.1f cm, at most %d pieces)" % [worst * 100.0, most], worst < 0.001 and most > 12)


func _walk_to(x: float, z: float) -> void:
	for i in 600:
		var way := Vector2(x - main.fighters[0].position.x, z - main.fighters[0].position.z)
		if way.length() < 0.25:
			break
		_way = way.normalized()
		await physics_frame
	_way = Vector2.ZERO


## Up the stairs, over an edge and into the pit: the picture stays the same on every floor, and nothing jerks.
func _camera_follows() -> void:
	main._host.reset()
	main._begin()
	main.camera.yaw = 0.0
	await _walk_to(0, -10)
	for i in 90:
		await physics_frame
	var cam: Camera3D = main.camera
	var on_screen := func() -> Vector2: return cam.to_screen(main._views[0].position)
	var flat: Vector2 = on_screen.call()
	var ups: Array[float] = []
	var watch := func() -> void: ups.append(cam.position.y)
	physics_frame.connect(watch)
	var shifts: Array[float] = []
	for leg: Array in [[[-13.5, -9.5], [-13.5, 0.0]], [[-11.5, 3.5], [-7.0, 3.5]], [[-7.0, 0.0], [0.5, 0.5]], [[0.5, 9.0]]]:
		for to: Array in leg:
			await _walk_to(to[0], to[1])
		if leg.size() == 1: # out of the pit only by its stairs or with a jump
			break
		for i in 90:
			await physics_frame
		shifts.append(on_screen.call().distance_to(flat))
	physics_frame.disconnect(watch)
	var jerk := 0.0
	var speed := 0.0
	for i in range(2, ups.size()):
		speed = maxf(speed, absf(ups[i] - ups[i - 1]) * 60.0)
		jerk = maxf(jerk, absf(ups[i] - 2.0 * ups[i - 1] + ups[i - 2]) * 60.0)
	check("on the platform, below it and in the pit you see yourself at the same place (%s points off)" % [shifts.map(func(s: float) -> String: return "%.1f" % s)], shifts.size() == 3 and shifts.all(func(s: float) -> bool: return s < 3.0))
	check("and on the way the picture never jerks (at most %.1f m/s up or down, %.2f more from one tick to the next)" % [speed, jerk], speed < 8.0 and jerk < 1.1)
	check("the pit's side stops you", main.fighters[0].position.z < 6.0 and main.fighters[0].position.y < -0.8)
	# However you turn the camera, it stays above every floor.
	var lowest := 9.0
	for i in 2000:
		cam.yaw = dice.randf_range(-PI, PI)
		cam.distance = dice.randf_range(4.0, 14.0)
		cam.tilt_degrees = 10.0
		cam.from_front = i % 2 == 0
		var at := Vector3(dice.randf_range(-19, 19), 0, dice.randf_range(-19, 19))
		cam.jump_to(at + Vector3.UP * rules_at(at))
		if room_at(cam.position) > 0.0:
			lowest = minf(lowest, cam.position.y - rules_at(cam.position))
	cam.from_front = false
	cam.distance = 8.0
	cam.tilt_degrees = 30.0
	check("the camera is never in a step (%.2f m over the floor at least)" % lowest, lowest > 0.45)


## Ten fighters for a while: they use stairs and jump up, and nobody is drawn below the floor.
func _bots_fight_there() -> void:
	main.start_rounds(5, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]))
	main._host.set_refill(true)
	var heights := {}
	var lowest := 9.0
	var on_stairs := 0
	for i in 1500:
		await physics_frame
		for v: Node3D in main._views:
			heights[snappedf(rules_at(v.position), 0.3)] = true
			lowest = minf(lowest, v.position.y - rules_at(v.position))
			on_stairs += int(arena.slope_at(v.position) != Vector2.ZERO)
	check("ten fighters are at home there: on %d heights, %d times on stairs, never below the floor (%.1f cm)" % [heights.size(), on_stairs, lowest * 100.0], heights.size() >= 3 and on_stairs > 100 and lowest > -0.12)
