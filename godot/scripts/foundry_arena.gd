extends "res://scripts/painted_arena.gd"
## "Foundry", the arena of the robots (DECISIONS #106): a turntable in a ring of iron teeth, in a hall where metal is
## poured. Looks only: walls, pit, stairs and fire come from the rules (DECISIONS #105), and nothing here can be touched.
##
## The metal tells where it burns next: a ladle behind the wall begins to pour, and bright metal runs through the channel
## in the floor and reaches the grate just as that begins to glow. Each of the four directions has a sign, in the floor
## and on its wall, and something else behind it: hammers, furnaces, a crane, gears. The robots who work here stop and
## look up after a knockout: their eyes light up.
##
## Floor and wall are painted by tools/arenas/foundry.py, the fire is drawn by floor_fire.gd, the rest is built here.

const FLOOR: Texture2D = preload("res://arenas/foundry_floor.png")
const WALL: Texture2D = preload("res://arenas/foundry_wall.png")
const PAINTED := preload("res://arenas/painted.gdshader")
const MOLTEN := preload("res://arenas/molten.gdshader")
const CHANNEL := preload("res://arenas/channel.gdshader")

const IRON := Color("857c70")
const PLATE := Color("4b433d")
const SHADE := Color("2c2725")
const SOOT := Color("1b1716")
const RUST := Color("5e3a29")
const EDGE := Color("cbbfac")
const SMALL_EDGE := Color("6d665c")
const LIT := Color("ecc98c") ## the signs on the walls
const EYES: Array[Color] = [Color("d8a75a"), Color("c98f45"), Color("dccfae")]
const GLOWS: Array[Color] = [Color("4a1407"), Color("8a2c0c"), Color("c4591a"), Color("e8a04a")] ## from dull to bright

enum Sign {HAMMER, FLAME, HOOK, GEAR} ## at +z, +x, -z and -x, in the floor too

## The channels, as tools/arenas/foundry.py paints them: to the middle of each arc that burns, from the walls to the ring
## of iron round the grate (degrees, and metres from the middle).
const CHANNELS: Array[float] = [45.0, 135.0, 225.0, 315.0]
const CHANNEL_ENDS := 9.35
const CHANNEL_WIDE := 0.42
const COMES := 75.0 ## ticks the bright metal takes to the grate: as long as it is dark between two fires
const RUNS_DRY := 30.0 ## ticks until the last of it is gone
const CREEPS := 0.25 ## metres a second
const RUNS := 4.0
const TILTS := 2.5 ## how fast a ladle tips, 1 = all the way in a second
const TILT := 0.6 ## radians

const BEHIND := 18.0 ## metres from the corners to who works there; the camera comes as far as 16
const WORKERS := 8 ## side by side in a group
const FAR := 47.0 ## metres to what stands behind the signs
const HALL := 66.0 ## and to the end of the hall
const BELOW := -11.0 ## the lake of metal

var _stands := 0.0 ## metres from the middle to who works there
var _metal: Array[ShaderMaterial] = [] ## in each channel
var _gone := PackedFloat32Array() ## metres it has run
var _front := PackedFloat32Array() ## how far the bright metal has come
var _back := PackedFloat32Array() ## and where it ends
var _ladles: Array[Node3D] = []
var _streams: Array[Node3D] = []
var _tipped := PackedFloat32Array() ## 0 = a ladle hangs upright, 1 = it pours
var _gears: Array[Node3D] = []
var _hammers: Array[Node3D] = []
var _clock := 0.0


func _process(delta: float) -> void:
	super(delta)
	_clock += delta
	for i in _metal.size():
		var bright := _front[i] > 0.0
		_gone[i] += (RUNS if bright else CREEPS) * delta
		_metal[i].set_shader_parameter("gone", _gone[i])
		_tipped[i] = move_toward(_tipped[i], 1.0 if bright and _back[i] == 0.0 else 0.0, TILTS * delta)
		_ladles[i].rotation.x = -TILT * _tipped[i]
		var pours := clampf(_tipped[i] * 2.0 - 1.0, 0.0, 1.0)
		_streams[i].visible = pours > 0.0
		_streams[i].scale = Vector3(maxf(pours, 0.01), 1.0, maxf(pours, 0.01))
	for i in _gears.size(): # the small one goes round faster, the other way
		_gears[i].rotation.z = _clock * (0.10 if i == 0 else -0.15)
	for i in _hammers.size(): # slowly up, fast down
		var turn := fposmod(_clock / 4.2 + i * 0.37, 1.0)
		_hammers[i].position.y = 2.5 * (turn / 0.8 if turn < 0.8 else maxf(1.0 - pow((turn - 0.8) / 0.06, 2.0), 0.0))


## The metal is on its way while it is dark before a fire, and lies in the channel as long as that burns.
func on_tick(_core: Dictionary, fire: Dictionary) -> void:
	for i in _metal.size():
		var long := _long()
		if fire.get("arc", -1) == i and (fire.lit or fire.next < COMES):
			_front[i] = long if fire.lit else maxf(1.0 - fire.next / COMES, 0.01) * long
			_back[i] = 0.0
		elif _front[i] > 0.0:
			_back[i] += long / RUNS_DRY
			if _back[i] >= _front[i]:
				_front[i] = 0.0
				_back[i] = 0.0
		_metal[i].set_shader_parameter("front", _front[i])
		_metal[i].set_shader_parameter("back", _back[i])


func calm_down() -> void:
	super()
	_front.fill(0.0)
	_back.fill(0.0)
	_tipped.fill(0.0)


func light(air: Environment, sun: DirectionalLight3D) -> void:
	air.background_color = Color("150b08")
	air.ambient_light_color = Color("8f8a88")
	air.ambient_light_energy = 0.66
	sun.light_color = Color("ece6e0")


## Metres of a channel in the floor.
func _long() -> float:
	return _half.x - CHANNEL_ENDS


func _floor() -> void:
	for list: Variant in [_metal, _ladles, _streams, _gears, _hammers]:
		list.clear()
	for list: PackedFloat32Array in [_gone, _front, _back, _tipped]:
		list.resize(CHANNELS.size())
		list.fill(0.0)
	var paint := _shader(PAINTED)
	paint.set_shader_parameter("picture", FLOOR)
	paint.set_shader_parameter("size", _half * 2.0)
	_floors(paint, func(height: float) -> Color: return Color.WHITE * _light_at(height))
	_begin()
	_sides(func(high: float, low: float) -> Color: return Color(PLATE * _light_at((high + low) / 2.0), 1.0), EDGE, SMALL_EDGE)
	_finish(self)
	var lake := _shader(MOLTEN)
	lake.set_shader_parameter("scale", 1.1)
	lake.set_shader_parameter("bright", 0.75)
	_sheet(-3.6, lake)
	for i in CHANNELS.size():
		_metal.append(_shader(CHANNEL))
		_metal[i].render_priority = -1 # below rings and dust
		var turned := Basis(Vector3.UP, deg_to_rad(CHANNELS[i]))
		_strip(i, turned * Vector3(0, 0.005, _half.x), turned * Vector3(0, 0.005, CHANNEL_ENDS), CHANNEL_WIDE, 0.0)


## The deeper the darker.
func _light_at(height: float) -> float:
	return 1.0 + 0.3 * height


## A strip of metal from here to there; `at` = metres from the wall where it begins.
func _strip(channel: int, from: Vector3, to: Vector3, wide: float, at: float) -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	strip.set_normal(Vector3.UP)
	var side := (to - from).cross(Vector3.UP).normalized() * wide / 2.0
	var long := from.distance_to(to)
	for corner: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, -1), Vector2(1, 1), Vector2(0, 1)]:
		strip.set_uv(Vector2(at + corner.x * long, corner.y))
		strip.set_uv2(Vector2(channel, 0))
		strip.add_vertex(from.lerp(to, corner.x) + side * corner.y)
	_show(strip.commit(), _metal[channel], Transform3D.IDENTITY)


func _wall_paint(pieces: int) -> Material:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = WALL
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	paint.uv1_scale.x = pieces
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	return paint


func _on_wall(i: int, length: float, _pieces: int) -> void:
	_box(Vector3(0, WALL_HEIGHT + 0.07, 0.14), Vector3(length + _longer(0.3), 0.14, 0.40), IRON)
	for end: float in [-0.5, 0.5]: # half a post on each side of a joint
		_box(Vector3(end * length, 0.65, 0.16), Vector3(0.36, 1.50, 0.36), PLATE)
		_box(Vector3(end * length, 1.45, 0.16), Vector3(0.46, 0.10, 0.46), IRON.darkened(0.1))
	for turn in CHANNELS: # where the metal comes in
		if out[i].dot(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(turn))) > 0.999:
			_box(Vector3(0, 0.37, 0.02), Vector3(1.10, 0.94, 0.056), IRON.darkened(0.25))
			_box(Vector3(0, 0.25, 0.02), Vector3(0.66, 0.70, 0.062), SOOT)
			_box(Vector3(0, -0.02, 0.02), Vector3(0.44, 0.16, 0.068), GLOWS[1], Basis.IDENTITY, _glow)
	var which := _quarter(i)
	if which >= 0:
		_crest(which, _drawn(which), LIT, IRON, PLATE, Color("14100f"))


func _surround() -> void:
	_stands = _corner + BEHIND
	_begin()
	_platform()
	_workers()
	_hall()
	_finish(self)
	_drop_hammers(Basis.IDENTITY)
	_furnaces(Basis(Vector3.UP, PI / 2.0))
	_crane(Basis(Vector3.UP, PI))
	_gearwheels(Basis(Vector3.UP, -PI / 2.0))
	for i in CHANNELS.size():
		_ladle(i, Basis(Vector3.UP, deg_to_rad(CHANNELS[i])))
	var lake := _shader(MOLTEN)
	lake.set_shader_parameter("scale", 0.16)
	lake.set_shader_parameter("bright", 0.55) # what shocks and burns is brighter
	var all := PlaneMesh.new()
	all.size = Vector2.ONE * HALL * 2.0
	_show(all, lake, Transform3D(Basis.IDENTITY, Vector3.UP * BELOW))


## What the floor lies on.
func _platform() -> void:
	for i in out.size():
		var turned := _towards(i)
		var far: float = _rules[i].from_middle
		_box(turned * Vector3(0, -1.5, far + 0.35), Vector3(_rules[i].length + _longer(0.65), 2.9, 0.6), SHADE, turned)
		_box(turned * Vector3(0, -0.5, far + 0.7), Vector3(_rules[i].length + _longer(0.8), 0.3, 0.2), PLATE, turned)
		if i % 2:
			_box(turned * Vector3(0, BELOW / 2.0 - 1.0, far + 0.5), Vector3(1.3, -BELOW, 1.3), SHADE, turned)
	_post(Vector3(0, BELOW, 0), 5.5, 4.2, -BELOW - 4.0, 12, SHADE) # ends below the metal you see through the slots


## The robots who work here stand on two gangways, in groups between the signs and the ladles.
func _workers() -> void:
	var dice := _dice(5)
	for group in 8:
		var turned := Basis(Vector3.UP, deg_to_rad(90.0 * (group / 2) + (27.0 if group % 2 else 63.0)))
		for row in 2:
			var far := _stands + row * 3.2
			var deck := -1.9 + row * 1.9
			var wide := far * 0.37
			_box(turned * Vector3(0, deck - 0.15, far + 0.4), Vector3(wide, 0.3, 2.2), PLATE, turned)
			_box(turned * Vector3(0, deck - 0.7, far - 0.5), Vector3(wide, 0.5, 0.2), SHADE.lightened(0.1), turned)
			_box(turned * Vector3(0, deck + 0.85, far - 0.6), Vector3(wide, 0.08, 0.08), IRON, turned)
			for k in 5:
				_box(turned * Vector3((k / 4.0 - 0.5) * (wide - 0.3), deck + 0.4, far - 0.6), Vector3(0.08, 0.9, 0.08), IRON.darkened(0.2), turned)
				if k % 2 == 0:
					_box(turned * Vector3((k / 4.0 - 0.5) * (wide - 0.6), (deck + BELOW) / 2.0, far + 0.6), Vector3(0.5, deck - BELOW, 0.5), SHADE, turned)
			for k in WORKERS:
				_worker(turned * Vector3((k - (WORKERS - 1) / 2.0) / WORKERS * (wide - 0.6), deck, far + dice.randf_range(0.0, 0.5)), dice, turned)


func _worker(at: Vector3, dice: RandomNumberGenerator, turned: Basis) -> void:
	var size := dice.randf_range(0.85, 1.2)
	var color: Color = [PLATE, IRON.darkened(0.35), RUST, SHADE.lightened(0.15)][dice.randi() % 4]
	var turn := turned * Basis(Vector3.UP, dice.randf_range(-0.25, 0.25))
	_box(at + turn * Vector3(0, 0.42, 0) * size, Vector3(0.55, 0.84, 0.4) * size, color.darkened(0.3), turn)
	_box(at + turn * Vector3(0, 1.18, 0) * size, Vector3(0.95, 0.76, 0.55) * size, color, turn)
	for side: float in [-1.0, 1.0]:
		_box(at + turn * Vector3(side * 0.62, 1.02, -0.05) * size, Vector3(0.26, 0.95, 0.34) * size, color.darkened(0.15), turn)
	_box(at + turn * Vector3(0, 1.74, -0.04) * size, Vector3(0.46, 0.36, 0.42) * size, color.lightened(0.12), turn)
	_window(at + turn * Vector3(0, 1.75, -0.26) * size, Vector2(0.40, 0.17) * size, EYES[dice.randi() % EYES.size()], dice.randf(), turn)


## Columns, beams and the far wall with its small furnaces.
func _hall() -> void:
	for k in 16:
		var turned := Basis(Vector3.UP, TAU * (k + 0.5) / 16.0)
		var wide := TAU * HALL / 16.0 * 1.02
		_box(turned * Vector3(0, 12, HALL), Vector3(wide, 46, 1.0), SOOT, turned)
		_box(turned * Vector3(wide / 2.0, 12, HALL - 1.5), Vector3(2.4, 46, 2.4), SHADE, turned)
		_box(turned * Vector3(0, 5.4, HALL - 1.0), Vector3(wide, 0.8, 1.2), SHADE.lightened(0.05), turned)
		_box(turned * Vector3(0, 14.0, HALL - 1.0), Vector3(wide, 1.2, 1.2), SHADE.lightened(0.05), turned)
		for x: float in [-0.27, 0.0, 0.27]:
			_box(turned * Vector3(x * wide, -2.0, HALL - 0.7), Vector3(4.4, 5.6, 0.5), SHADE.lightened(0.04), turned)
			_box(turned * Vector3(x * wide, -2.2, HALL - 1.0), Vector3(3.0, 3.8, 0.2), GLOWS[0], turned, _glow)
			_box(turned * Vector3(x * wide, -3.5, HALL - 1.2), Vector3(3.0, 1.2, 0.2), GLOWS[1], turned, _glow)


## Where the hammer is: three of them, each over an anvil with a hot piece on it.
func _drop_hammers(turned: Basis) -> void:
	_begin()
	for k in 3:
		var x := (k - 1) * 9.5
		for side: float in [-2.5, 2.5]:
			_box(turned * Vector3(x + side, -2.5, FAR), Vector3(1.0, 17, 1.6), PLATE, turned)
		_box(turned * Vector3(x, 4.6, FAR), Vector3(7.4, 1.6, 2.2), PLATE.lightened(0.08), turned)
		_box(turned * Vector3(x, -7.6, FAR), Vector3(4.6, 7.4, 3.4), SHADE.lightened(0.08), turned)
		_box(turned * Vector3(x, -3.75, FAR), Vector3(2.4, 0.3, 1.6), GLOWS[2], turned, _glow)
	_finish(self)
	for k in 3:
		var hammer := Node3D.new()
		add_child(hammer)
		_hammers.append(hammer)
		_begin()
		_box(turned * Vector3((k - 1) * 9.5, -2.2, FAR), Vector3(3.7, 2.8, 2.4), IRON.darkened(0.2), turned)
		_box(turned * Vector3((k - 1) * 9.5, -2.9, FAR - 1.3), Vector3(3.7, 0.3, 0.1), IRON, turned)
		_box(turned * Vector3((k - 1) * 9.5, 2.0, FAR), Vector3(0.9, 5.8, 0.9), IRON.darkened(0.35), turned)
		_finish(hammer)


## Where the flame is: three furnaces with open mouths.
func _furnaces(turned: Basis) -> void:
	_begin()
	_box(turned * Vector3(0, -3.0, FAR + 3.0), Vector3(36, 18, 3.0), SHADE.lightened(0.05), turned)
	for k in 3:
		var x := (k - 1) * 11.0
		_box(turned * Vector3(x, -1.5, FAR + 1.2), Vector3(8.6, 9.4, 1.0), PLATE, turned)
		for step: Array in [[6.4, 6.4, 0, 0.0], [5.4, 5.0, 1, -0.5], [4.2, 3.2, 2, -1.1], [2.8, 1.5, 3, -1.7]]: # wide, high, how bright, lower
			_box(turned * Vector3(x, -1.6 + step[3], FAR + 0.72 - step[2] * 0.06), Vector3(step[0], step[1], 0.06), GLOWS[step[2]], turned, _glow)
		for bar: float in [-2.2, 0.0, 2.2]:
			_box(turned * Vector3(x + bar, -1.5, FAR + 0.3), Vector3(0.4, 7.0, 0.3), SOOT, turned)
		_post(turned * Vector3(x + 5.5, -6.0, FAR + 1.5), 0.9, 0.9, 20.0, 9, SHADE.lightened(0.12))
	_finish(self)


## Where the hook is: a crane, and the crucibles it carries.
func _crane(turned: Basis) -> void:
	_begin()
	for y: float in [4.0, 5.2]:
		_box(turned * Vector3(0, y, FAR), Vector3(44, 0.5, 1.4), PLATE.lightened(0.05), turned)
	for k in 12:
		_box(turned * Vector3((k - 5.5) * 3.7, 4.6, FAR - 0.5), Vector3(0.3, 1.5, 0.3), PLATE, turned * Basis(Vector3.BACK, 0.6 if k % 2 else -0.6))
	_box(turned * Vector3(0, 3.2, FAR), Vector3(4.6, 1.3, 2.6), RUST.lightened(0.08), turned)
	var middle := Vector3(0, -1.6, FAR)
	_pipe(turned * (middle + Vector3(0, 4.4, 0)), turned * (middle + Vector3(0, 1.6, 0)), 0.34, IRON)
	var before := Vector3.ZERO
	for k in 13: # the bow, open to one side
		var a := lerpf(-3.14, 1.75, k / 12.0)
		var at := middle + Vector3(-sin(a) * 1.7, -cos(a) * 1.7, 0)
		if k:
			_pipe(turned * before, turned * at, 0.34 + 0.2 * sin(PI * k / 12.0), IRON)
		before = at
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var at := Vector3(side * (9.0 + k * 7.0), BELOW, FAR + k * 1.5)
			_post(turned * at, 2.6, 2.6, 5.2, 10, SHADE.lightened(0.06))
			_post(turned * (at + Vector3.UP * 5.2), 2.1, 3.0, 4.6, 12, PLATE.lightened(0.05 * k))
			_post(turned * (at + Vector3.UP * 9.6), 3.2, 3.2, 0.5, 12, IRON.darkened(0.2))
	_finish(self)


## Where the gear is: two that turn into each other.
func _gearwheels(turned: Basis) -> void:
	_begin()
	_box(turned * Vector3(0, -2.0, FAR + 2.0), Vector3(30, 20, 1.0), SHADE, turned)
	for x: float in [-14.0, 14.0]:
		_box(turned * Vector3(x, -2.0, FAR), Vector3(1.6, 20, 2.4), PLATE, turned)
	_finish(self)
	for wheel: Array in [[Vector3(-4.0, -2.4, FAR), 6.0, 24], [Vector3(5.0, 1.0, FAR), 4.0, 16]]: # where, how large, teeth
		var node := Node3D.new()
		node.transform = Transform3D(turned, turned * wheel[0])
		add_child(node)
		_gears.append(node)
		_begin()
		var r: float = wheel[1]
		var far := 0.0
		for ring: Array in [[r * 0.90, PLATE.lightened(0.06)], [r * 0.72, SOOT], [r * 0.34, IRON.darkened(0.2)], [r * 0.14, SOOT]]:
			_disc(Vector3(0, 0, -far), ring[0], ring[1], Vector3.FORWARD, 32, _lit)
			far += 0.05
		for k in 6:
			var spoke := Basis(Vector3.BACK, TAU * k / 6.0)
			_box(spoke * Vector3(0, r * 0.52, -0.12), Vector3(r * 0.16, r * 0.5, 0.1), PLATE.lightened(0.06), spoke)
		for k: int in wheel[2]:
			var tooth := Basis(Vector3.BACK, TAU * k / wheel[2])
			_box(tooth * Vector3(0, r * 0.95, 0), Vector3(TAU * r / wheel[2] * 0.5, r * 0.18, 0.3), IRON.darkened(0.12), tooth)
		_finish(node)


## A ladle that pours into the gutter that leads to its channel.
func _ladle(i: int, turned: Basis) -> void:
	var far := _stands + 4.0
	var lip := far - 2.7 # where the stream falls
	_begin()
	for x: float in [-3.1, 3.1]:
		_box(turned * Vector3(x, 1.2, far), Vector3(0.7, 24, 0.7), PLATE, turned)
	_box(turned * Vector3(0, 5.6, far), Vector3(7.6, 1.0, 1.2), PLATE.lightened(0.08), turned)
	_box(turned * Vector3(0, -3.3, (lip + _half.x) / 2.0 + 0.6), Vector3(1.9, 0.5, lip - _half.x), SHADE.lightened(0.1), turned)
	for x: float in [-0.85, 0.85]:
		_box(turned * Vector3(x, -2.9, (lip + _half.x) / 2.0 + 0.6), Vector3(0.2, 0.6, lip - _half.x), PLATE, turned)
	_finish(self)
	_strip(i, turned * Vector3(0, -3.03, lip + 0.9), turned * Vector3(0, -3.03, _half.x + 0.7), 1.5, _half.x - lip)
	var ladle := Node3D.new()
	ladle.transform = Transform3D(turned, turned * Vector3(0, 1.3, far))
	add_child(ladle)
	_begin()
	_post(Vector3(0, -2.2, 0), 1.6, 2.3, 4.0, 12, PLATE)
	for y: float in [-0.9, 0.9]:
		_post(Vector3(0, y, 0), 2.15 + 0.17 * y, 2.2 + 0.17 * y, 0.35, 12, IRON.darkened(0.15))
	_post(Vector3(0, 1.8, 0), 2.45, 2.45, 0.3, 12, IRON)
	for pool: Array in [[2.15, GLOWS[0]], [2.0, GLOWS[1]], [1.5, GLOWS[2]]]: # open at the top, full of metal
		var corners: Array[Vector3] = []
		for k in 12:
			corners.append(Vector3(0, 2.13 - pool[0] * 0.01, 0) + Vector3(-sin(TAU * k / 12.0), 0, cos(TAU * k / 12.0)) * pool[0])
		_face(_glow, corners, pool[1])
	_box(Vector3(0, 1.75, -2.5), Vector3(0.9, 0.35, 0.9), IRON)
	for x: float in [-2.6, 2.6]:
		_box(Vector3(x, 0.3, 0), Vector3(1.0, 0.6, 0.6), IRON.darkened(0.3))
	_finish(ladle)
	var tips := Node3D.new() # so that it tips about its own axis, whichever way it faces
	_ladles.append(tips)
	for part in ladle.get_children():
		ladle.remove_child(part)
		tips.add_child(part)
	ladle.add_child(tips)
	var stream := Node3D.new()
	stream.transform = Transform3D(turned, turned * Vector3(0, 0, lip))
	add_child(stream)
	_begin()
	_box(Vector3(0, -0.9, 0), Vector3(0.62, 4.4, 0.3), GLOWS[2], Basis.IDENTITY, _glow)
	_box(Vector3(0, -0.9, -0.05), Vector3(0.26, 4.4, 0.3), GLOWS[3], Basis.IDENTITY, _glow)
	var pours := Node3D.new()
	stream.add_child(pours)
	_finish(pours)
	_streams.append(pours)


## A sign as flat shapes without dents, x to the right and y up, 1 = its rim. The same ones as in foundry.py.
func _drawn(which: int) -> Array[PackedVector2Array]:
	var shapes: Array[PackedVector2Array] = []
	var bar := func(left: float, right: float, low: float, high: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(left, low), Vector2(left, high), Vector2(right, high), Vector2(right, low)])
	match which:
		Sign.HAMMER:
			shapes.append(bar.call(-0.78, 0.78, 0.18, 0.86))
			shapes.append(bar.call(-0.17, 0.17, -0.98, 0.18))
		Sign.FLAME: # three tongues: foot, lowest, how tall, how wide, how far it leans
			for tongue: Array in [[0.0, -0.98, 1.96, 0.42, 0.18], [-0.36, -0.92, 1.24, 0.26, -0.26], [0.38, -0.92, 0.92, 0.26, 0.40]]:
				var end := func(up: float, side: float) -> Vector2:
					return Vector2(tongue[0] + tongue[4] * up * up + side * tongue[3] * 2.6 * sqrt(up) * (1.0 - up), tongue[1] + tongue[2] * up)
				for k in 12:
					var low := pow(k / 12.0, 1.5)
					var high := pow((k + 1) / 12.0, 1.5)
					shapes.append(PackedVector2Array([end.call(low, -1.0), end.call(high, -1.0), end.call(high, 1.0), end.call(low, 1.0)]))
		Sign.HOOK:
			for k in 16:
				var bow := PackedVector2Array()
				for corner: Array in [[k, 0.34], [k, 0.64], [k + 1, 0.64], [k + 1, 0.34]]:
					var a := lerpf(-1.75, 2.9, corner[0] / 16.0)
					bow.append(Vector2(sin(a), -cos(a)) * corner[1] + Vector2(0, -0.34))
				shapes.append(bow)
			shapes.append(bar.call(-0.09, 0.21, 0.18, 0.62))
			shapes.append(bar.call(-0.36, 0.48, 0.62, 0.90))
		Sign.GEAR:
			for k in 24:
				var a := TAU * k / 24.0
				var b := TAU * (k + 1) / 24.0
				shapes.append(PackedVector2Array([Vector2.from_angle(a) * 0.34, Vector2.from_angle(a) * 0.74, Vector2.from_angle(b) * 0.74, Vector2.from_angle(b) * 0.34]))
			for k in 8:
				var a := TAU * k / 8.0
				shapes.append(PackedVector2Array([Vector2.from_angle(a - 0.21) * 0.72, Vector2.from_angle(a - 0.16), Vector2.from_angle(a + 0.16), Vector2.from_angle(a + 0.21) * 0.72]))
	return shapes
