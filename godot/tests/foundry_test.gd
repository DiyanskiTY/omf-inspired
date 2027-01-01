extends SceneTree
## Checks the stage "Foundry" in the real 3D game (DECISIONS #105, #106): that fire is drawn exactly where and when it
## burns, that whoever is burned looks like it, that the metal in the floor tells where it comes next, and that floor and
## walls are painted for what the rules say. That its levels are drawn right is checked in heights_test.gd, and that
## nothing hides the fight in camera_test.gd.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/foundry_test.gd

const JUMP := 1 << 2
const WARNS := 75 ## ticks it glows before it burns (assets/arenas/foundry.ron)
const BURNS := 150
const EVERY := 300
const HURTS := 90
const STUNS := 40

var main: Node
var arena: Node3D
var effects: Node3D
var hud: Control
var want := [Vector2.ZERO, 0.0, 0]
var failures := 0
var dice := RandomNumberGenerator.new()


func _initialize() -> void:
	main = load("res://main_3d.tscn").instantiate()
	main.arena = "foundry"
	main.robots = PackedStringArray(["striker", "vex"])
	main.bot_mode = "Stand"
	main.scripted_input = func(_tick: int) -> Array: return want
	effects = main.get_node("Effects")
	hud = main.get_node("Hud/Panel")
	root.add_child(main)
	_run.call_deferred()


func me() -> Dictionary: return main.fighters[0]
func fire() -> Dictionary: return main._host.fire()
func burns() -> bool: return fire().lit and fire().left == 0


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func wait(count: int) -> void:
	for i in count:
		await physics_frame


func until(done: Callable, ticks := 1500) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return false


func tap(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
	await wait(3)


## This far from the middle, in this direction.
func at(far: float, turn: float) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, turn) * far


## The way there on one floor: round the pit, or round inside of it, and never over its edge.
func way_to(f: Dictionary, far: float, turn: float) -> Vector2:
	var spot: Vector3 = f.position * Vector3(1, 0, 1)
	var here := atan2(spot.x, spot.z)
	var round_it := angle_difference(here, turn)
	var to := at(far, turn)
	if absf(round_it) * far > 0.8:
		var lane := maxf(far, 9.6) if far > 8.0 else minf(far, 5.0)
		to = at(lane, here + signf(round_it) * 0.12)
	var way := (to - spot).normalized()
	return Vector2(way.x, way.z)


func go(far: float, turn: float, near := 0.15) -> void:
	await until(func() -> bool:
		var there: bool = (at(far, turn) - me().position * Vector3(1, 0, 1)).length() <= near
		want[0] = Vector2.ZERO if there else way_to(me(), far, turn)
		return there)


func _run() -> void:
	seed(7)
	dice.seed = 3
	await wait(2)
	arena = main.get_node("Arena")
	_painted_for_the_rules()
	_signs_are_the_same()
	_works_stay_outside()
	await _key_checks()
	await _metal_tells_where()
	_fire_lies_on_the_floor()
	await _drawn_is_what_burns()
	for robot: String in ["striker", "vex"]:
		await _stands_in_it(robot)
		await _jumps_over_it(robot)
	await _spectators_cheer()
	await _match_checks()
	print("%d failures" % failures)
	quit(1 if failures else 0)


# ---------------------------------------------------------------- what is painted and built

## How bright the floor is painted here; less than 0 = see-through.
func painted(spot: Vector3) -> float:
	var half: Vector2 = main._host.arena_half_extents()
	var image := _floor_image()
	var color := image.get_pixelv(Vector2i((Vector2(spot.x, spot.z) / half / 2.0 + Vector2(0.5, 0.5)) * image.get_width()))
	return color.get_luminance() if color.a > 0.5 else -1.0


var _image: Image


func _floor_image() -> Image:
	if _image == null:
		_image = arena.FLOOR.get_image()
		_image.decompress()
	return _image


func _painted_for_the_rules() -> void:
	var half: Vector2 = main._host.arena_half_extents()
	var walls: Array[Dictionary] = main._host.arena_walls()
	check("the Foundry has 24 walls and its own drawing", walls.size() == 24 and arena.get_script().resource_path.ends_with("foundry_arena.gd"))
	check("the floor is painted for this size (%d pixels wide)" % arena.FLOOR.get_width(), absf(arena.FLOOR.get_width() / (half.x * 2.0) - 68.27) < 0.1)
	check("and the wall for these walls (%d pixels)" % arena.WALL.get_width(), absf(arena.WALL.get_width() / walls[0].length - 68.0) < 0.3)
	var sum := 0.0
	var bright := 0
	var holes := 0
	var holes_elsewhere := 0
	for i in 20000:
		var spot := Vector3(dice.randf_range(-half.x, half.x), 0, dice.randf_range(-half.y, half.y))
		var light := painted(spot)
		sum += maxf(light, 0.0) / 20000.0
		bright += int(light > 0.6)
		if light < 0.0:
			holes += 1
			holes_elsewhere += int(spot.length() < 2.1 or spot.length() > 2.6)
	check("the floor is dark (%.0f of 255 on average) and has no bright spots" % (sum * 255.0), sum < 0.25 and bright == 0)
	check("you look down at the metal only through the ring of slots round the hub (%d of 20000 spots)" % holes, holes > 20 and holes_elsewhere == 0)

	# A bright edge of iron right at the grate, on both floors, and a channel to the middle of each arc.
	var now := fire()
	var edged := true
	var ends := true
	var channels := true
	for i in now.middles.size():
		for along in range(-9, 10):
			var turn: float = now.middles[i] + along / 20.0 * now.wide
			edged = edged and painted(at(now.to + 0.025, turn)) > 0.3 and painted(at(now.from - 0.025, turn)) > 0.3
		var strips: Array = arena.find_children("*", "MeshInstance3D", false, false).filter(func(m: MeshInstance3D) -> bool: return m.material_override == arena._metal[i])
		var in_floor: Array = strips.filter(func(m: MeshInstance3D) -> bool: return m.get_aabb().position.y > 0.0)
		channels = channels and strips.size() == 2 and in_floor.size() == 1 # the other one leads from its ladle to the wall
		for m: MeshInstance3D in in_floor:
			var points: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var metres: PackedVector2Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			for k in points.size():
				var side: float = points[k].dot(at(1.0, now.middles[i] + PI / 2.0))
				var far: float = points[k].dot(at(1.0, now.middles[i]))
				ends = ends and absf(absf(side) - arena.CHANNEL_WIDE / 2.0) < 0.001 and minf(absf(far - half.x), absf(far - now.to - 0.55)) < 0.001
				ends = ends and absf(far - (half.x - metres[k].x)) < 0.001 and points[k].y < 0.01
		channels = channels and painted(at(now.to + 0.3, now.middles[i])) < 0.06 # between two teeth, so the metal flows up to the iron
		for k in 20:
			var far: float = lerpf(now.to + 0.7, half.x - 0.5, k / 19.0)
			var middle := at(far, now.middles[i])
			var beside := at(0.34, now.middles[i] + PI / 2.0)
			channels = channels and painted(middle) < 0.06 and painted(middle + beside) > painted(middle) + 0.05 and painted(middle - beside) > painted(middle) + 0.05
	check("iron edges the grate on both sides, exactly where it ends", edged)
	check("a channel is painted from the wall to the middle of each arc", channels)
	check("and the metal lies in it, from the wall to the iron round the grate", ends)


## How well a sign fits what is painted in the floor in this direction: how much brighter it is on it than beside it.
func _fits(which: int, quarter: int) -> float:
	var on := Vector2.ZERO
	var off := Vector2.ZERO
	var shapes: Array[PackedVector2Array] = arena._drawn(which)
	var ahead := at(1.0, quarter * PI / 2.0)
	var right := ahead.cross(Vector3.UP)
	for x in range(-20, 21):
		for y in range(-20, 21):
			var p := Vector2(x, y) / 20.0
			var light := painted(ahead * (11.25 + p.y * 1.55) + right * p.x * 1.55)
			if shapes.any(func(s: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, s)):
				on += Vector2(light, 1)
			else:
				off += Vector2(light, 1)
	return on.x / on.y - off.x / off.y


## The sign above a wall lies in the floor before it too, the right way round for whoever looks there.
func _signs_are_the_same() -> void:
	var table := []
	var same := true
	for quarter in 4:
		var fits: Array = range(4).map(func(which: int) -> float: return _fits(which, quarter))
		table.append(fits.map(func(f: float) -> String: return "%.2f" % f))
		same = same and fits[quarter] > 0.08 and range(4).all(func(which: int) -> bool: return which == quarter or fits[which] < fits[quarter] * 0.75)
	check("each direction has its own sign in the floor, the one that stands above its wall (%s)" % [table], same)
	var crests := {}
	for i in arena._walls.size():
		for m: Node in arena._walls[i].get_children():
			if m is MeshInstance3D and m.material_override == arena._crowd:
				var points: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				crests[roundi(atan2(arena.out[i].x, arena.out[i].z) / (PI / 2.0)) & 3] = points.size()
	check("four of the 24 walls have a sign, each another one (%s)" % [crests], crests.size() == 4 and crests.keys().all(func(k: int) -> bool: return crests.values().count(crests[k]) == 1))


## Ladles, hammers and gears move, so none of them may ever come near: the camera gets as far as 16 m behind a wall.
func _works_stay_outside() -> void:
	var nearest := INF
	var points := {}
	for part: Node3D in arena._ladles + arena._streams + arena._gears + arena._hammers:
		for m: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			points[m.mesh] = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in 60:
		arena._front.fill(1.0 if i < 30 else 0.0)
		arena._process(1.0 / 9.0)
		for part: Node3D in arena._ladles + arena._streams + arena._gears + arena._hammers:
			for m: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
				for p: Vector3 in points[m.mesh]:
					p = m.global_transform * p
					nearest = minf(nearest, Vector2(p.x, p.z).length())
	arena.calm_down()
	arena._process(5.0)
	check("nothing that moves comes closer than the camera can go (%.1f m from the middle)" % nearest, nearest > arena._corner + 16.0)
	check("four ladles, four streams, three hammers and two gears", [arena._ladles, arena._streams, arena._hammers, arena._gears].map(func(l: Array) -> int: return l.size()) == [4, 4, 3, 2])


# ---------------------------------------------------------------- when it burns

func flames_shown() -> int:
	return main._fire._flames.filter(func(m: MeshInstance3D) -> bool: return m.visible).size()


func _key_checks() -> void:
	await wait(EVERY + 50)
	check("practice starts without fire", not main.floor_hazards and not fire().lit and "Floor hazards off" in hud.status and flames_shown() == 0)
	await tap(KEY_K)
	check("K switches it on, and the help says so", main.floor_hazards and "Floor hazards on" in hud.status and "K floor hazards" in hud.help)
	check("and the first arc begins to glow", await until(func() -> bool: return fire().lit, EVERY + 5) and fire().left > 0 and flames_shown() == 0)
	check("then it burns", await until(burns, WARNS + 5) and flames_shown() == 1)
	main._host.reset()
	main._begin()
	check("F3 puts it out", not fire().lit and flames_shown() == 0 and main._fire.live.is_empty())
	await tap(KEY_3)
	check("another number of bots keeps the switch on", main.fighters.size() == 4 and await until(func() -> bool: return fire().lit))
	await tap(KEY_K)
	check("K again puts it out", not fire().lit and not main.floor_hazards and flames_shown() == 0)
	await wait(EVERY + 50)
	check("and none comes back", not fire().lit)
	main.set_bot_count(0)


## Bright metal reaches the grate just as it begins to glow there, and nowhere else.
func _metal_tells_where() -> void:
	main.floor_hazards = true
	main._host.set_panels(true)
	main._host.reset()
	main._begin()
	var wrong := []
	var order := []
	var runs := 0
	var poured := 0
	var ended := 1000
	var long: float = main._host.arena_half_extents().x - fire().to - 0.55
	for t in EVERY * 5:
		await physics_frame
		var now := fire()
		if now.lit and now.left == WARNS and (order.is_empty() or order[-1] != now.arc):
			order.append(now.arc)
		ended = 0 if now.lit else ended + 1
		for i in 4:
			var comes: bool = i == now.arc and not now.lit and now.next < 75
			var here: bool = i == now.arc and now.lit
			var front: float = arena._metal[i].get_shader_parameter("front")
			var back: float = arena._metal[i].get_shader_parameter("back")
			var ok := false
			if here:
				ok = absf(front - long) < 0.001 and back == 0.0
			elif comes:
				ok = front > 0.0 and front < long and back == 0.0 and absf(front / long - (1.0 - now.next / 75.0)) < 0.02
				runs += 1
			elif ended < 31: # it runs dry
				ok = front == 0.0 or back > 0.0 and back < front
			else:
				ok = front == 0.0 and not arena._streams[i].visible and arena._tipped[i] == 0.0
			if here and now.left < WARNS - 5: # the ladle has tipped by then
				ok = ok and arena._streams[i].visible and arena._tipped[i] == 1.0 and arena._ladles[i].rotation.x < -0.5
				poured += 1
			if not ok:
				wrong.append([t, i, front, back, now.next, now.left])
	check("the arcs burn one after the other, all the way round (%s)" % [order], order.size() == 5 and order[4] == order[0] and range(4).all(func(k: int) -> bool: return order.has(k) and order[k + 1] == (order[k] + 1) % 4))
	check("its ladle pours and bright metal runs to the next arc while it is dark, gets there as it glows, and runs dry after (%d and %d ticks, %s)" % [runs, poured, wrong.slice(0, 3)], wrong.is_empty() and runs >= 74 * 4 and poured > 800)
	var apart := INF
	for i in 4: # the ladle is over the channel it feeds
		var ladle: Vector3 = arena._ladles[i].global_position
		apart = minf(apart, (ladle * Vector3(1, 0, 1)).normalized().dot(at(1.0, fire().middles[i])))
	check("each ladle hangs behind the wall over its own channel", apart > 0.9999)
	await until(func() -> bool: return fire().lit)
	await wait(20)
	main._host.reset()
	main._begin()
	await wait(40)
	check("F3 stops the metal", arena._front == PackedFloat32Array([0, 0, 0, 0]) and arena._streams.all(func(s: Node3D) -> bool: return not s.visible))


## Whether this spot of the floor is under the grate that burns now, as it is drawn.
func _drawn_at(spot: Vector3) -> bool:
	for m: Node in main._fire.get_children():
		if m is MeshInstance3D and m.material_override in main._fire._grates and m.material_override.get_shader_parameter("live") > 0.0:
			var corners: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0, corners.size(), 3):
				if Geometry2D.point_is_inside_triangle(Vector2(spot.x, spot.z), Vector2(corners[i].x, corners[i].z), Vector2(corners[i + 1].x, corners[i + 1].z), Vector2(corners[i + 2].x, corners[i + 2].z)):
					return true
	return false


## Within two centimetres of its edge both are fine: the drawn arc is made of straight pieces.
func _well_on(spot: Vector3) -> bool:
	return [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK].all(func(way: Vector3) -> bool: return _drawn_at(spot + way * 0.02))


func _close_to(spot: Vector3) -> bool:
	return _drawn_at(spot) or [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK].any(func(way: Vector3) -> bool: return _drawn_at(spot + way * 0.02))


## The grate lies on both floors and goes up the step between them, and the flames begin there.
func _fire_lies_on_the_floor() -> void:
	var apart := 0.0
	var levels := {}
	var bottoms := 0.0
	for m: Node in main._fire.get_children():
		var data: Array = m.mesh.surface_get_arrays(0)
		var corners: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		for i in range(0, corners.size(), 3):
			var middle := (corners[i] + corners[i + 1] + corners[i + 2]) / 3.0
			if m.material_override in main._fire._grates:
				if (corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).normalized().dot(Vector3.UP) ** 2 > 0.5: # not the step
					levels[snappedf(middle.y, 0.1)] = true
					apart = maxf(apart, absf(middle.y - main._host.floor_at(Vector2(middle.x, middle.z))))
			else:
				for k in 3:
					if data[Mesh.ARRAY_TEX_UV][i + k].y == 0.0:
						bottoms = maxf(bottoms, absf(corners[i + k].y - main._host.floor_at(Vector2(corners[i + k].x, corners[i + k].z))))
	check("the grate lies on the floor up here and in the pit (%.3f m above it at most, at %s m)" % [apart, levels.keys()], apart < 0.01 and levels.size() == 2)
	check("and the flames begin there (%.3f m)" % bottoms, bottoms < 0.01)


## Ten fighters who keep walking in and out of the ring where it burns, on both floors.
func _drawn_is_what_burns() -> void:
	main.set_bot_count(9)
	main._host.set_dummy_mode("Stand")
	var low: Array = main.fighters.filter(func(f: Dictionary) -> bool: return f.position.y < -0.4).map(func(f: Dictionary) -> int: return f.slot) # who starts in the pit
	var goals := {}
	var times := {}
	var glows := 0
	var live := 0
	var grown := []
	var hit := {}
	var burned := Vector2i.ZERO # on the upper floor, and below
	var beside := []
	var spared := []
	var twice := 0
	var wrong_look := [] # drawn burning while it does not, or the other way round
	for t in EVERY * 9:
		for f: Dictionary in main.fighters:
			if not goals.has(f.slot) or t % 50 == f.slot * 5:
				var now := fire()
				goals[f.slot] = [dice.randf_range(5.8, 7.9) if f.slot in low else dice.randf_range(8.2, 10.0), now.middles[now.arc] + dice.randf_range(-0.55, 0.55) * now.wide]
			var to := way_to(f, goals[f.slot][0], goals[f.slot][1])
			if f.slot == 0:
				want = [to, atan2(to.x, to.y), 0]
			else:
				main._host.set_input(f.slot, to, atan2(to.x, to.y), 0)
		var before: Array = main.fighters.map(func(f: Dictionary) -> int: return effects._shocked[f.slot][0] if effects.is_burning(f.slot) else 0)
		await physics_frame
		var now := fire()
		var looks: Array = main._fire._grates.map(func(g: ShaderMaterial) -> bool: return g.get_shader_parameter("live") > 0.0)
		if range(looks.size()).any(func(i: int) -> bool: return looks[i] != (i == now.arc and burns()) or main._fire._flames[i].visible != looks[i]):
			wrong_look.append([t, now.arc, now.left, looks])
		if not now.lit:
			if live:
				times[Vector2i(glows, live)] = true
			glows = 0
			live = 0
			hit.clear()
			continue
		var on: bool = now.left == 0
		live += int(on)
		glows += int(not on)
		if not on:
			grown.append(main._fire._grates[now.arc].get_shader_parameter("grown"))
		for f: Dictionary in main.fighters:
			var came: bool = effects.is_burning(f.slot) and effects._shocked[f.slot][0] > before[f.slot]
			if came:
				burned += Vector2i(0, 1) if f.position.y < -0.4 else Vector2i(1, 0)
				twice += int(hit.has(f.slot))
				hit[f.slot] = true
				if not on or not _close_to(f.position):
					beside.append([t, f.slot, f.position])
			elif on and not hit.has(f.slot) and f.state in ["free", "guard"] and _well_on(f.position):
				spared.append([t, f.slot, f.position])
	want = [Vector2.ZERO, 0.0, 0]
	check("each arc glows for %d ticks and then burns for %d (%s)" % [WARNS, BURNS, times.keys()], times.keys() == [Vector2i(WARNS, BURNS)])
	check("grate and flames burn on exactly the ticks on which the rules do (%s)" % [wrong_look.slice(0, 3)], wrong_look.is_empty())
	check("the glow grows all the time and is nearly full as it goes off (%.2f to %.2f)" % [grown[0], grown[WARNS - 1]], grown[0] < 0.02 and grown[WARNS - 1] > 0.98 and range(1, WARNS).all(func(k: int) -> bool: return grown[k] > grown[k - 1]))
	check("whoever is burned stands on the drawn grate of that arc (%d above, %d below, %s beside it)" % [burned.x, burned.y, beside.slice(0, 3)], burned.x >= 15 and burned.y >= 15 and beside.is_empty())
	check("nobody stands in the drawn fire unhurt (%s), and it burns everybody once (%d twice)" % [spared.slice(0, 3), twice], spared.is_empty() and twice == 0)


## On the upper floor, this far from the middle, before the arc that burns after the next one, looking in. That leaves
## time to get there. Returns where that arc is.
func _before_an_arc(far: float) -> float:
	await until(func() -> bool: return not fire().lit)
	_arc = (fire().arc + 1) % 4
	var turn: float = fire().middles[_arc]
	await go(far, turn)
	want[1] = turn + PI
	main.camera.yaw = turn + PI
	return turn


var _arc := 0


func _stands_in_it(robot: String) -> void:
	main.robots = PackedStringArray([robot])
	main.start_match()
	main._host.set_panels(true)
	var turn: float = await _before_an_arc(11.0)
	await go(8.4, turn)
	await until(func() -> bool: return fire().arc == _arc and fire().lit and fire().left == 1)
	var full: float = me().armor
	await wait(1)
	var view: Node = main._views[0]
	var words: Array = hud._notes.filter(func(n: Dictionary) -> bool: return n.slot == 0).map(func(n: Dictionary) -> String: return n.text)
	check("%s in it is burned for %d, and BURNED stands there (%s)" % [robot, me().combo_damage, words], me().combo_damage == HURTS and me().armor < full and words == ["Burned"])
	check("%s flinches as from a blow, orange all over, in flames" % robot, me().state == "hit_stun" and view.clip.begins_with("hit") and view._shock == "" and view._shock_glow > 0.0 and view._skin.get_shader_parameter("shocked_by") == view.FIERY and effects.is_burning(0) and not effects.is_shocked(0))
	var held := 0
	var flames := 0
	while me().state == "hit_stun" and held < 200:
		held += 1
		flames += int(effects._pieces.any(func(p: Object) -> bool: return p.kind == effects.Kind.FLAME))
		await physics_frame
	check("%s can act again after %d ticks, and flames lick up him until then (%d)" % [robot, held, flames], held in range(STUNS - 1, STUNS + 2) and flames >= held - 2)
	want[0] = Vector2(sin(turn), cos(turn))
	await until(func() -> bool: return not fire().lit)
	want[0] = Vector2.ZERO
	await wait(60)
	check("and nothing of it is left", not effects.is_burning(0) and view._shock_glow == 0.0 and not view._burns and flames_shown() == 0
		and not effects._pieces.any(func(p: Object) -> bool: return p.kind in [effects.Kind.FLAME, effects.Kind.SPARK]))


## The flames are drawn as tall as what you have to jump over.
func _jumps_over_it(robot: String) -> void:
	var top := -INF
	for m: MeshInstance3D in main._fire._flames:
		for p: Vector3 in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			top = maxf(top, p.y)
	check("the flames are drawn %.2f m high, as in the rules" % top, absf(top - fire().high) < 0.001)
	var turn: float = await _before_an_arc(12.5)
	await until(func() -> bool: return fire().arc == _arc and burns())
	await wait(20)
	var full: float = me().armor
	want[0] = -Vector2(sin(turn), cos(turn))
	var lowest := INF # feet over the grate
	for i in 90:
		var far: float = (me().position * Vector3(1, 0, 1)).length()
		want[2] = JUMP if far < 10.2 else 0
		await physics_frame
		if _drawn_at(me().position):
			lowest = minf(lowest, me().position.y)
		if far < 6.0:
			break
	want = [Vector2.ZERO, turn + PI, 0]
	check("%s runs up and jumps over it into the pit unhurt, feet %.2f m high over the grate" % [robot, lowest], burns() and fire().arc == _arc and me().armor == full and lowest > fire().high and lowest < 2.0 and (me().position * Vector3(1, 0, 1)).length() < 6.1)
	await wait(40)


# ---------------------------------------------------------------- who watches, and matches

func _spectators_cheer() -> void:
	var eyes := {}
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", false, false):
		if m.material_override == arena._crowd:
			for p: Vector3 in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				eyes[int(fposmod(atan2(p.x, p.z) / TAU, 1.0) * 8.0)] = true
	check("robots at work stand all round", eyes.size() == 8)
	arena.cheer(Vector3(3, 0, 0), 2.0)
	await wait(5)
	check("and their eyes light up for something worth it", arena._crowd.get_shader_parameter("cheer") > 0.9)
	await wait(130)
	check("for two seconds", arena._crowd.get_shader_parameter("cheer") == 0.0)


func _match_checks() -> void:
	main.floor_hazards = false
	main.start_rounds(3, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex"]))
	want = [Vector2.ZERO, main.camera.yaw, 0]
	await wait(60)
	check("nothing glows before Fight", main._host.match_state().phase == "countdown" and not fire().lit)
	await tap(KEY_K)
	check("in a match K does nothing", not main.floor_hazards)
	await until(func() -> bool: return main._host.match_state().phase == "fight")
	var ticks := [0]
	check("but there the fire always comes, %d ticks after Fight" % EVERY, await until(func() -> bool: ticks[0] += 1; return fire().lit) and absi(ticks[0] - EVERY) <= 3)
	check("and burns", await until(burns, WARNS + 2) and flames_shown() == 1)
	main.start_rounds(1, PackedStringArray(["striker", "vex"]))
	check("a new match starts without", not fire().lit and flames_shown() == 0 and main._fire.live.is_empty() and arena._front == PackedFloat32Array([0, 0, 0, 0]))
	var parts := arena.find_children("*", "", true, false).size()
	main.start_rounds(1, PackedStringArray(["striker", "vex"]))
	await wait(2)
	check("and does not build it a second time", arena == main.get_node("Arena") and arena.find_children("*", "", true, false).size() == parts)
	main.arena = "orbit"
	main.start_match()
	await wait(3)
	check("in Orbit there is no grate", fire().is_empty() and main._fire.get_child_count() == 0)
