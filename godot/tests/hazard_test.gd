extends SceneTree
## Checks what hurts in the arena, in the real 3D game: the wire on the walls and the panels in the floor (DECISIONS #97).
## What is drawn has to be what shocks, and whoever is shocked has to look like it.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/hazard_test.gd
## Add  -- --shots=<folder>  (without --headless) to save pictures as it goes.

const OrbitArena := preload("res://scripts/orbit_arena.gd")
const HEAVY := 1 << 1
const WARNS := 75 ## ticks a panel glows before it shocks (assets/arenas/orbit.ron)
const SHOCKS := 30
const HANGS := 24 ## ticks somebody hangs on the wire
const STUNS := 40
const WIRE_DAMAGE := 90

var main: Node
var arena: Node3D
var effects: Node3D
var hud: Control
var want := [Vector2.ZERO, 0.0, 0]
var shots := ""
var failures := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	main = load("res://main_3d.tscn").instantiate()
	main.scripted_input = func(_tick: int) -> Array: return want
	effects = main.get_node("Effects")
	hud = main.get_node("Hud/Panel")
	root.add_child(main)
	_run.call_deferred()


func me() -> Dictionary: return main.fighters[0]
func foe() -> Dictionary: return main.fighters[1]
func panels() -> Dictionary: return main._host.panels()
func core() -> Dictionary: return main._host.core()
func words(slot: int) -> Array: return hud._notes.filter(func(n: Dictionary) -> bool: return n.slot == slot and n.age < hud.WORD_STAYS).map(func(n: Dictionary) -> String: return n.text)


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func wait(count: int) -> void:
	for i in count:
		await physics_frame


func until(done: Callable, ticks := 900) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return false


func shot(shot_name: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(shot_name + ".png"))


func tap(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
	await wait(3)


func look_at_foe() -> void:
	var way: Vector3 = foe().position - me().position
	main.camera.yaw = atan2(way.x, way.z)
	want[1] = main.camera.yaw


func go(to: Vector3, near := 0.15) -> void:
	await until(func() -> bool:
		var way: Vector3 = (to - me().position) * Vector3(1, 0, 1)
		want[0] = Vector2(way.x, way.z).normalized() if way.length() > near else Vector2.ZERO
		return way.length() <= near)


func _run() -> void:
	seed(7)
	arena = main.get_node("Arena") # Orbit, as at the start
	main.my_health_locked = true
	main.bot_health_locked = true
	_wire_is_drawn()
	_order_is_right()
	await _key_checks()
	await _light_tells_when()
	await _spectators_cheer()
	await _drawn_is_what_shocks()
	await _stands_on_a_panel()
	await _thrown_into_the_wire(["vex", "striker"], 0)
	await _thrown_into_the_wire(["striker", "vex"], 1) # a slanted one
	await _match_checks()
	print("%d failures" % failures)
	quit(1 if failures else 0)


## The corners of everything drawn with the live wire's paint below this node.
func _wire_points(under: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for m: MeshInstance3D in under.find_children("*", "MeshInstance3D", true, false):
		var paint := m.material_override if m.material_override else m.get_surface_override_material(0)
		if paint == null and m.mesh.get_surface_count():
			paint = m.mesh.surface_get_material(0)
		if paint is ShaderMaterial and paint.shader == OrbitArena.WIRE:
			for p: Vector3 in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				points.append(m.global_transform * p)
	return points


func _wire_is_drawn() -> void:
	var walls: Array[Dictionary] = main._host.arena_walls()
	var all_along := walls.size() == 8
	for i in walls.size():
		var points := _wire_points(arena._walls[i])
		var out := Vector3(walls[i].out.x, 0, walls[i].out.y)
		var side := out.cross(Vector3.UP)
		var from := INF
		var to := -INF
		for p in points:
			from = minf(from, p.dot(side))
			to = maxf(to, p.dot(side))
			var inside: float = walls[i].from_middle - p.dot(out)
			all_along = all_along and inside > 0.0 and inside < 0.5 and p.y > 0.3 and p.y < 2.1
		all_along = all_along and points.size() > 0 and absf(to - from - walls[i].length) < 0.001
	check("a wire runs along the whole of each wall, just inside of it, from the knees to over the head", all_along)
	for w in arena._walls:
		w.visible = false
	var strips := 0
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", false, false):
		strips += 1 if m.is_visible_in_tree() and not _wire_points_of(m).is_empty() else 0
	check("and a strip on the floor below it stays when the wall hides (%d)" % strips, strips == walls.size())
	var bare := OrbitArena.new()
	root.add_child(bare)
	bare.setup(main._host.arena_half_extents(), walls)
	check("an arena without a wire in its rules shows none", _wire_points(bare).is_empty())
	bare.free()


## Sky, glass and panels are see-through, so the order decides what covers what: a panel must not vanish over a pane.
func _order_is_right() -> void:
	var order := {}
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		if m.material_override is ShaderMaterial:
			order[m.material_override.shader] = m.material_override.render_priority
	var core: int = main._core._paint.render_priority
	check("the stars are drawn first, then the glass, the core and the panels", order[OrbitArena.SPACE] < order[OrbitArena.GLASS] and order[OrbitArena.GLASS] < core and core < main._panels._paint.render_priority)
	check("and the light in the floor between glass and panels", order[OrbitArena.GLASS] < order[OrbitArena.LANES] and order[OrbitArena.LANES] < main._panels._paint.render_priority)


func _wire_points_of(m: MeshInstance3D) -> PackedVector3Array:
	var holder := Node3D.new()
	var copy := m.duplicate()
	holder.add_child(copy)
	root.add_child(holder)
	var points := _wire_points(holder)
	holder.free()
	return points


## K, in practice.
func _key_checks() -> void:
	main.set_bot_mode("Stand")
	await wait(400)
	check("practice starts without panels that shock", not main.floor_hazards and panels().lit.is_empty() and "Floor hazards off" in hud.status)
	await tap(KEY_K)
	check("K switches them on, and the help says so", main.floor_hazards and "Floor hazards on" in hud.status and "K floor hazards" in hud.help)
	var came: bool = await until(func() -> bool: return not panels().lit.is_empty())
	check("and one lights up near everybody (%d for %d fighters)" % [panels().lit.size(), main.fighters.size()], came and panels().lit.size() == main.fighters.size())
	check("the core charges too, later", not core().lit and await until(func() -> bool: return core().lit, 1000) and main._core.visible)
	var drawn := [main._core._paint.get_shader_parameter("radius"), main._core.mesh.size.x / 2.0, main._core.mesh.size.y / 2.0]
	check("it is drawn as far as it shocks (%.1f m)" % drawn[0], drawn.all(func(far: float) -> bool: return is_equal_approx(far, core().radius)))
	main._host.reset()
	main._begin()
	check("F3 puts the core out", not core().lit and not main._core.visible)
	check("F3 puts them out", panels().lit.is_empty() and not main._panels._shown.any(func(m: Node3D) -> bool: return m.visible))
	await tap(KEY_2)
	check("another number of bots keeps the switch on", await until(func() -> bool: return not panels().lit.is_empty()))
	await tap(KEY_K)
	check("K again puts them out", panels().lit.is_empty() and not main.floor_hazards)
	await wait(400)
	check("and none comes back", panels().lit.is_empty() and not main._panels._shown.any(func(m: Node3D) -> bool: return m.visible))


func _lanes(what: String) -> float: return arena._lanes.get_shader_parameter(what)


## The light in the floor runs into the middle, faster before the core charges, and is gone while it shocks.
func _light_tells_when() -> void:
	main.set_bot_count(0)
	want[0] = Vector2.ZERO
	var step := func() -> float: # metres it runs in one tick
		var before: float = _lanes("gone")
		await wait(1)
		return fposmod(_lanes("gone") - before, arena.LIGHTS_APART)
	await wait(5)
	var calm: float = await step.call()
	check("with the floor switched off the light runs calmly (%.1f m/s)" % (calm * 60.0), absf(calm * 60.0 - arena.LIGHTS_CALM) < 0.01 and _lanes("near") == 0.0 and _lanes("power") == 1.0)
	await tap(KEY_K)
	var wrong := []
	var last := 0.0
	var fastest := 0.0
	var seen := {}
	for t in 2400:
		var ran: float = await step.call()
		var now := core()
		var near := _lanes("near")
		var phase := "shocks" if now.lit and now.left == 0 else "charges" if now.lit else "soon" if now.next < arena.HURRY else "rests"
		var fits: bool = {
			"rests": near == 0.0 and _lanes("power") == 1.0,
			"soon": near >= last and near < 1.0 and _lanes("power") == 1.0,
			"charges": near == 1.0 and _lanes("power") == 1.0,
			"shocks": _lanes("power") == 0.0,
		}[phase]
		if not fits:
			wrong.append([t, phase, near])
		seen[phase] = seen.get(phase, 0) + 1
		last = near
		fastest = maxf(fastest, ran * 60.0)
	check("it gets faster in the last 5 seconds before the core charges, up to %.0f m/s, and is dark while it shocks (%s, %s)" % [fastest, seen, wrong.slice(0, 3)], wrong.is_empty() and absf(fastest - arena.LIGHTS_FAST) < 0.01 and seen.size() == 4 and seen.soon >= 2 * arena.HURRY - 2)
	await until(func() -> bool: return core().next == 60)
	main._host.reset()
	main._begin()
	check("F3 calms it", _lanes("near") == 0.0)
	await tap(KEY_K)


func _spectators_cheer() -> void:
	var shown := func(what: String) -> float: return arena._crowd.get_shader_parameter(what) if arena._crowd.get_shader_parameter(what) != null else 0.0
	await wait(2)
	check("the spectators are quiet", shown.call("cheer") == 0.0)
	arena.cheer(Vector3(-5, 0, 0), 2.0)
	await wait(2)
	check("a cheer starts at the seats closest to where it happened", shown.call("cheer") == 1.0 and shown.call("reach") < 0.05 and is_equal_approx(fposmod(shown.call("from"), 1.0), 0.75))
	await wait(40)
	check("and has gone all round in less than a second", shown.call("reach") > 0.5)
	await wait(90)
	check("after 2 seconds it is over", shown.call("cheer") == 0.0)
	arena.cheer(Vector3.ZERO, 2.0)
	await wait(5)
	main._begin()
	await wait(1)
	check("and so it is as soon as everybody is back at the start", shown.call("cheer") == 0.0)


## Whether this spot of the floor is on the core, as it is drawn.
func _on_drawn_core(spot: Vector3, spare := 0.0) -> bool:
	return main._core.visible and Vector2(spot.x, spot.z).length() < main._core._paint.get_shader_parameter("radius") + spare


## Whether this spot of the floor is under a panel, as it is drawn.
func _drawn_at(spot: Vector3) -> bool:
	for m: MeshInstance3D in main._panels._shown:
		if not m.visible:
			continue
		var p: Vector3 = m.global_transform.affine_inverse() * spot
		var corners: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, corners.size(), 3):
			for off: Vector2 in [Vector2(0.003, 0.002), Vector2(-0.003, -0.002)]: # the line between two triangles belongs to neither
				if Geometry2D.point_is_inside_triangle(Vector2(p.x, p.z) + off, Vector2(corners[i].x, corners[i].z), Vector2(corners[i + 1].x, corners[i + 1].z), Vector2(corners[i + 2].x, corners[i + 2].z)):
					return true
	return false


## Not just within a hair of the edge: a centimetre to each side is still on it.
func _well_on(spot: Vector3) -> bool:
	return [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK].all(func(way: Vector3) -> bool: return _drawn_at(spot + way * 0.01))


## Many waves with ten fighters, half of the time standing about and half of it fighting.
func _drawn_is_what_shocks() -> void:
	main.floor_hazards = true
	main.set_bot_count(9)
	var waves := 0
	var core_times := {}
	var core_ticks := Vector2i.ZERO # it warned, and it shocked
	var filled := []
	var on_core := {} # whom it has shocked this time
	var core_caught := 0
	var core_wrong := []
	var caught := 0
	var beside := []
	var spared := []
	var times := {}
	var hit := {}
	var glows := 0
	var shocks := 0
	for t in 3600:
		if t == 1800:
			main.set_bot_mode("Fight back")
		if t % 45 == 0:
			want = [Vector2.from_angle(randf() * TAU), main.camera.yaw, 0]
		for f: Dictionary in main.fighters.slice(1) if t > 600 and t < 1200 else []: # before the first time the core goes off
			var from := Vector2(f.position.x, f.position.z)
			if from.length() > 1.4 + f.slot * 0.65: # the last of them stays just outside
				main._host.set_input(f.slot, -from.normalized(), f.facing, 0)
		var shocked: Array = main.fighters.map(func(f: Dictionary) -> bool: return effects.is_shocked(f.slot))
		await physics_frame
		var middle: bool = core().lit
		var paint: ShaderMaterial = main._core._paint
		var blue: bool = middle and paint.get_shader_parameter("live") > 0.0
		if middle:
			core_ticks += Vector2i(0, 1) if blue else Vector2i(1, 0)
			filled.append(paint.get_shader_parameter("grown"))
			if not main._core.visible or blue != (core().left == 0):
				core_wrong.append([t, "drawn otherwise"])
		elif core_ticks:
			core_times[core_ticks] = true
			core_ticks = Vector2i.ZERO
			on_core.clear()
		for f: Dictionary in main.fighters if blue else []:
			var came: bool = effects.is_shocked(f.slot) and not shocked[f.slot] and effects._shocked[f.slot][1] == Vector3.ZERO
			if came and _on_drawn_core(f.position):
				core_caught += 1
				on_core[f.slot] = true
				shocked[f.slot] = true # not by a panel
			elif _on_drawn_core(f.position, -0.01) and f.grounded and f.state in ["free", "guard"] and not on_core.has(f.slot):
				core_wrong.append([t, f.slot, f.state])
		var now := panels()
		if now.lit.is_empty():
			if shocks:
				times[Vector2i(glows, shocks)] = true
				waves += 1
			glows = 0
			shocks = 0
			hit.clear()
			continue
		glows += 1 if now.left > 0 else 0
		shocks += 1 if now.left == 0 else 0
		for f: Dictionary in main.fighters:
			var drawn := _drawn_at(f.position)
			if effects.is_shocked(f.slot) and not shocked[f.slot] and effects._shocked[f.slot][1] == Vector3.ZERO:
				hit[f.slot] = true
				caught += 1
				if not drawn or now.left > 0:
					beside.append([t, f.slot, f.position])
			if now.left == 0 and drawn and f.grounded and _well_on(f.position) and f.state in ["free", "guard"] and not hit.has(f.slot) and not effects.is_shocked(f.slot):
				spared.append([t, f.slot, f.state])
	main.set_bot_mode("Stand")
	want[0] = Vector2.ZERO
	check("each panel glows for %d ticks and then shocks for %d (%s, %d waves)" % [WARNS, SHOCKS, times.keys(), waves], waves >= 8 and times.keys() == [Vector2i(WARNS, SHOCKS)])
	check("whoever is shocked stands on a panel that is drawn, while it is blue (%d shocks, %s beside it)" % [caught, beside.slice(0, 3)], caught >= 10 and beside.is_empty())
	check("and nobody stands on a drawn blue one unhurt (%s)" % [spared.slice(0, 3)], spared.is_empty())
	check("the core warns and shocks for as long as the rules say (%s)" % [core_times.keys()], core_times.keys() == [Vector2i(core().warn, core().live)])
	check("it fills up while it warns, and is full as it shocks", filled[0] == 0.0 and filled[core().warn - 1] > 0.98 and filled[core().warn] == 1.0)
	check("everybody who stands on the drawn blue core is shocked, once (%d shocks, %s)" % [core_caught, core_wrong.slice(0, 3)], core_caught >= 8 and core_wrong.is_empty())


func _stands_on_a_panel() -> void:
	main.robots = PackedStringArray(["striker", "vex"])
	main.start_match()
	await until(func() -> bool: return not panels().lit.is_empty())
	var middle: Vector2 = panels().lit[0]
	await go(Vector3(middle.x, 0, middle.y), 0.3)
	await until(func() -> bool: return panels().left < 25)
	await shot("1_warning")
	var held := 0
	var clips := {}
	var bolts := 0
	check("it shocks whoever stays on it", await until(func() -> bool: return effects.is_shocked(0), 120))
	check("SHOCKED stands there (%s) and the armor takes it" % [words(0)], words(0) == ["Shocked"])
	for i in 90:
		held += 1 if me().state == "hit_stun" else 0
		if me().state == "hit_stun":
			clips[main._views[0].clip] = true
			bolts += 1 if effects._pieces.any(func(p: Object) -> bool: return p.kind == effects.Kind.BOLT) else 0
		if i == 8:
			await shot("2_on_a_panel")
		await physics_frame
	check("he stands stiff in lightning until he can act again (%d ticks, %s, bolts on %d)" % [held, clips.keys(), bolts], held in range(STUNS - 1, STUNS + 2) and clips.keys() == ["shocked"] and bolts >= held - 3)
	await wait(60)
	check("then nothing of it is left", not effects.is_shocked(0) and main._views[0]._shock == "" and main._views[0]._shock_glow == 0.0 and main._views[0].clip == "idle"
		and not effects._pieces.any(func(p: Object) -> bool: return p.kind == effects.Kind.BOLT))
	main.floor_hazards = false
	main._host.set_panels(false)


## Heavy held at an enemy who has this wall behind them.
func _thrown_into_the_wire(robots: Array, number: int) -> void:
	main.robots = PackedStringArray(robots)
	main.start_match()
	main.set_bot_mode("Fight back") # the bot comes along
	var its: Dictionary = main._host.arena_walls()[number]
	var out := Vector3(its.out.x, 0, its.out.y)
	var side := Vector3.UP.cross(out)
	var yaw := atan2(out.x, out.z)
	main.camera.yaw = yaw
	want = [Vector2.ZERO, yaw, 0]
	var wall: float = its.from_middle
	await go(side * 4.0 + out * (wall - 1.1))
	await until(func() -> bool: return foe().position.dot(out) > wall - 2.0 and foe().state == "free" and foe().grounded, 3000)
	main.set_bot_mode("Stand")
	await until(func() -> bool: return me().state == "free" and foe().state == "free" and me().combo_hits == 0, 300)
	var there: Vector3 = foe().position
	var around := side * (1.6 if (me().position - there).dot(side) > 0.0 else -1.6)
	await go(there + around + out * 0.3)
	await go(there + around - out * 1.4)
	await go(there - out * 1.5)
	look_at_foe()
	await wait(20)
	var to_wall: float = wall - foe().position.dot(out)
	check("%s stands with wall %d %.1f m behind them" % [robots[1], number, to_wall], to_wall < 2.6)
	want[2] = HEAVY
	await wait(40)
	want[2] = 0
	var before := [0]
	var shocked: bool = await until(func() -> bool:
		if not effects.is_shocked(1):
			before[0] = foe().combo_damage
		return effects.is_shocked(1), 90)
	check("%s throws %s into the wire (%d damage so far)" % [robots[0], robots[1], before[0]], shocked and before[0] > 0)
	if not shocked:
		return
	var at: Vector3 = foe().position
	var hangs := 0
	var clips := {}
	var stirs := 0.0
	var leans := false # the other one stands so close that they push each other a little
	var blazes := true
	var took: int = foe().combo_damage - before[0]
	check("it counts as another hit of the combo and does more damage (%d)" % took, foe().combo_hits == 2 and took > WIRE_DAMAGE / 2 and took <= WIRE_DAMAGE * 1.1)
	check("the word is SHOCKED, not WALL BOUNCE too (%s)" % [words(1)], words(1) == ["Shocked"])
	while foe().frozen and hangs < 200:
		hangs += 1
		clips[main._views[1].clip] = true
		stirs = maxf(stirs, at.distance_to(foe().position))
		leans = leans or (foe().position - me().position).slide(Vector3.UP).length() < me().radius * 2.0 + 0.05
		blazes = blazes and range(8).all(func(w: int) -> bool: return (arena._blaze[w] > 0.9) == (w == number))
		if hangs == 12: # turned round by then, also without a flight before it
			await shot("3_%s_in_the_wire" % robots[1])
			check("they face away from the wall", absf(angle_difference(main._views[1]._shown_yaw, yaw + PI)) < 0.05)
			var hands: Array = ["forearm.R", "forearm.L"].map(func(b: String) -> Vector3: return _bone_at(1, b, Vector3(0, 0, -0.3)))
			var chest := _bone_at(1, "chest")
			var wide: Array = hands.map(func(h: Vector3) -> float: return (h - chest).dot(side))
			check("arms wide and up (%.2f and %.2f m to the side)" % [absf(wide[0]), absf(wide[1])],
				wide[0] * wide[1] < 0.0 and minf(absf(wide[0]), absf(wide[1])) > 0.3 and hands.all(func(h: Vector3) -> bool: return h.y > chest.y - 0.1))
		await physics_frame
	check("they hang there for %d ticks and don't move (%.2f m, %s), and the wire of that wall blazes, no other" % [hangs, stirs, clips.keys()], absi(hangs - HANGS) <= 1 and stirs < (0.1 if leans else 0.01) and clips.keys() == ["wired"] and blazes)
	var back := 0.0
	for i in 60:
		await physics_frame
		back = maxf(back, (at - foe().position).dot(out))
	check("then they come off the wall (%.1f m)" % back, back > 0.3)
	await wait(90)
	check("and nothing of it is left", not effects.is_shocked(1) and main._views[1]._shock_glow == 0.0 and arena._blaze[number] == 0.0 and main._on_wire.is_empty())


func _bone_at(slot: int, bone: String, on_it := Vector3.ZERO) -> Vector3:
	var s: Skeleton3D = main._views[slot]._skeleton
	var i := s.find_bone(bone)
	if i < 0:
		check("the figure has a bone %s" % bone, false)
		return Vector3.ZERO
	return s.global_transform * s.get_bone_global_pose(i) * on_it


## A match always has them; the key does nothing there.
func _match_checks() -> void:
	main.start_rounds(5, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]))
	want = [Vector2(sin(main.camera.yaw), cos(main.camera.yaw)), main.camera.yaw, 0]
	await wait(60)
	check("nothing glows before Fight", main._host.match_state().phase == "countdown" and panels().lit.is_empty())
	await tap(KEY_K)
	check("in a match K does nothing", not main.floor_hazards)
	var came: bool = await until(func() -> bool: return not panels().lit.is_empty())
	var out: int = main.fighters.filter(func(f: Dictionary) -> bool: return f.state == "knocked_out").size()
	check("but there panels always come, one for everybody or a few less in a crowd (%d)" % panels().lit.size(), came and panels().lit.size() in range(6, 11 - out))
	check("and the core charges too", not core().lit and await until(func() -> bool: return core().lit, 1000) and main._core.visible)
	main.start_rounds(1, PackedStringArray(["striker", "vex"]))
	check("a new match starts with a dark core", not core().lit and not main._core.visible and main._core.live == 0.0)
	main.start_rounds(5, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]))
	await until(func() -> bool: return panels().left == 12)
	await shot("4_match_warning")
	await wait(16)
	await shot("5_match_shock")
