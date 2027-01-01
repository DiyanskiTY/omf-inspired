extends "res://scripts/painted_arena.gd"
## "Orbit", the arena of the aliens (DECISIONS #72, #102): dark stone and bronze round a ring of glass, in the middle
## of a ring of spectators, stars below. Looks only: where the walls are and how many comes from the rules (eight,
## DECISIONS #99), and nothing here can be touched.
##
## You can tell where you look: each of the four directions has a sign, in the floor and on its wall, and something else
## behind it. Light runs along the lines in the floor into the middle, faster before that charges, and the spectators
## light up after a knockout.
##
## Floor and wall are painted by tools/arenas/orbit.py, the rest is built here.

const FLOOR: Texture2D = preload("res://arenas/orbit_floor.png")
const LIGHTS: Texture2D = preload("res://arenas/orbit_lights.png")
const WALL: Texture2D = preload("res://arenas/orbit_wall.png")
const GLASS := preload("res://arenas/glass.gdshader")
const SPACE := preload("res://arenas/space.gdshader")
const PLANET := preload("res://arenas/planet.gdshader")
const LANES := preload("res://arenas/lanes.gdshader")

const BRONZE := Color("b3a58d")
const STONE := Color("74685a")
const SHADE := Color("4e453c")
const VIOLET := Color("9a78d8")
const PALE := Color("e6dcf6")
const WINDOWS: Array[Color] = [Color("c9b6f2"), Color("8f78d0"), Color("e6d7b8")]

## The lines from the corners to the middle, as tools/arenas/orbit.py paints them: from the ring round the core to the
## border at the foot of the walls (metres from the middle, metres from the walls).
const LINES_END := 7.35
const BORDER := 1.1
const LANE_WIDE := 0.20
const LIGHTS_APART := 7.0
const LIGHTS_CALM := 3.0 ## metres a second
const LIGHTS_FAST := 12.0
const HURRY := 300.0 ## ticks before the core charges in which they get faster

enum Sign {SUN, STONES, MOON, EYE} ## at +z, +x, -z and -x, in the floor too

const BEHIND := 23.0 ## metres from the corners to the ring of spectators; the camera comes as far as 16
const SEAT_ROWS := 5

var _stands := 0.0 ## metres from the middle to the ring of spectators
var _lanes: ShaderMaterial
var _hurry := 0.0 ## 0 = the core rests, 1 = it charges
var _gone := 0.0 ## metres the lights in the floor have run


func _process(delta: float) -> void:
	super(delta)
	_gone = fmod(_gone + lerpf(LIGHTS_CALM, LIGHTS_FAST, _hurry) * delta, LIGHTS_APART)
	_lanes.set_shader_parameter("gone", _gone)


## The lights in the floor tell when it charges, and are used up while it shocks.
func on_tick(core: Dictionary, _fire: Dictionary) -> void:
	var charges: bool = core.get("lit", false) and core.left > 0
	var shocks: bool = core.get("lit", false) and core.left == 0
	_hurry = 0.0 if shocks or core.is_empty() else 1.0 if charges else clampf(1.0 - core.next / HURRY, 0.0, 1.0)
	_lanes.set_shader_parameter("near", _hurry)
	_lanes.set_shader_parameter("power", 0.0 if shocks else 1.0)


func light(air: Environment, sun: DirectionalLight3D) -> void:
	air.background_color = Color(0.034, 0.022, 0.04)
	air.ambient_light_color = Color(0.525, 0.51, 0.557)
	air.ambient_light_energy = 0.62
	sun.light_color = Color(0.957, 0.933, 0.894)


func _floor() -> void:
	_lanes = _shader(LANES)
	_lanes.render_priority = -1 # over the glass, like the core
	_lanes.set_shader_parameter("apart", LIGHTS_APART)
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = FLOOR
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC # nearest flickers far away; up close a pixel of paint is a pixel on screen
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	paint.alpha_scissor_threshold = 0.25 # thin frames between two panes still show far away
	paint.emission_enabled = true
	paint.emission_texture = LIGHTS
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	_sheet(0.0, paint)
	var glass := _shader(GLASS)
	glass.render_priority = -2 # see _sky
	_sheet(-0.04, glass)
	_light_lanes()


func _wall_paint(pieces: int) -> Material:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = WALL
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	paint.uv1_scale.x = pieces
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	return paint


func _on_wall(i: int, length: float, pieces: int) -> void:
	_box(Vector3(0, WALL_HEIGHT + 0.09, 0.16), Vector3(length + _longer(0.3), 0.18, 0.44), BRONZE)
	_box(Vector3(0, 0.77, 0.0), Vector3(length, 0.13, 0.02), VIOLET, Basis.IDENTITY, _glow)
	for k in pieces + 1:
		_rib(Vector3((float(k) / pieces - 0.5) * length, 0, 0.3))
	var which := _quarter(i)
	if which >= 0:
		_crest(which, _drawn(which), WINDOWS[2] if which == Sign.SUN else WINDOWS[0], BRONZE, SHADE, Color("15110f"))


func _surround() -> void:
	_stands = _corner + BEHIND
	_sky()
	_begin()
	_platform()
	_spectators()
	_judges()
	_belt_of_stones()
	_finish(self)


func _sky() -> void:
	var space := SphereMesh.new()
	space.radius = 1500.0
	space.height = 3000.0
	var stars := _shader(SPACE)
	stars.render_priority = -3 # behind the glass, which is behind everything that lies on the floor
	_show(space, stars, Transform3D.IDENTITY)
	# So low that the top of the picture, just below the horizon, still shows it.
	var planet := SphereMesh.new()
	planet.radius = 150.0
	planet.height = 300.0
	planet.radial_segments = 96
	planet.rings = 48
	_show(planet, _shader(PLANET), Transform3D(Basis.IDENTITY, Vector3(75, -126, 340)))
	# At the other end a dark moon stands before the sun, so that only a thin rim of it shows.
	var way := Vector3(26, -31, -330)
	_begin()
	_disc(way, 22.0, PALE, Vector3.BACK, 64, _glow)
	_disc(way + Vector3(0.7, -0.5, 4.0), 20.8, Color("0b0912"), Vector3.BACK, 64, _glow)
	_finish(self)


## What the floor lies on, and the arms that hold it.
func _platform() -> void:
	for i in out.size():
		var turned := _towards(i)
		var far: float = _rules[i].from_middle
		var length: float = _rules[i].length
		_box(turned * Vector3(0, -0.9, far + 0.4), Vector3(length + _longer(0.75), 1.7, 0.7), STONE, turned)
		_box(turned * Vector3(0, -0.6, far + 0.8), Vector3(length + _longer(0.85), 0.12, 0.1), VIOLET, turned, _glow)
	for i in 8:
		var turned := Basis(Vector3.UP, TAU * (i + 0.5) / 8.0)
		var knee := turned * Vector3(0, -2.6, _corner * 0.9)
		_pipe(knee, turned * Vector3(0, -7.0, _stands - 2.0), 1.0, STONE.lightened(0.1))
		_pipe(knee, turned * Vector3(0, -_corner * 0.42, _corner * 0.38), 1.3, SHADE.lightened(0.1))
		_horn(turned)
	_post(Vector3(0, -_corner * 0.75, 0), 0.8, _corner * 0.24, _corner * 0.63, 12, Color("3b3945"))
	_post(Vector3(0, -_corner * 1.4, 0), 0.4, 0.8, _corner * 0.65, 8, STONE.lightened(0.2))


## The ring all round, with lit windows towards the fight. From the middle its edge just shows over the wall.
func _spectators() -> void:
	var dice := _dice(5)
	var tall := SEAT_ROWS * 1.2 + 1.4
	var pieces := roundi(TAU * _stands / 5.76)
	for i in pieces:
		var turned := Basis(Vector3.UP, TAU * i / pieces)
		var at := turned * Vector3(0, -2.0 - tall / 2.0, _stands)
		_box(at, Vector3(6.15, tall, 5.0), STONE if i % 4 else STONE.lightened(0.2), turned)
		_box(at + Vector3.UP * (tall / 2.0 + 0.2), Vector3(6.25, 0.5, 6.2), BRONZE.darkened(0.18), turned)
		_box(at + Vector3.DOWN * (tall / 2.0 + 0.2), Vector3(6.0, 0.6, 3.6), SHADE, turned)
		for row in SEAT_ROWS:
			for column in 6:
				var window := turned * Vector3(column * 0.9 - 2.3, tall / 2.0 - 1.2 - row * 1.2, -2.56)
				_seat(at + window, Vector2(0.5, 0.42), dice, turned)


## Behind the eye the judges sit, higher than everybody else.
func _judges() -> void:
	var dice := _dice(6)
	var turned := Basis(Vector3.UP, -PI / 2.0)
	var under := -2.0 # where the ring of spectators ends
	for step: Array in [[24.0, 0.4, 0.0], [15.0, 2.6, 1.3], [7.0, 5.2, 2.6]]: # how wide, how high, how far back
		var front := Vector3(-_stands + 2.4 - step[2], 0, 0)
		_box(front + Vector3(-2.5, step[1] / 2.0 - 4.0, 0), Vector3(step[0], step[1] + 8.0, 5.0), STONE, turned)
		_box(front + Vector3(-2.4, step[1] + 0.15, 0), Vector3(step[0] + 0.5, 0.3, 5.5), BRONZE, turned)
		var seats := int(step[0] / 1.5)
		for k in seats + 1:
			var at := front + Vector3(0.05, (under + step[1]) / 2.0, (k - seats / 2.0) * 1.5)
			_box(at, Vector3(0.22, step[1] - under, 0.3), BRONZE.darkened(0.15), turned)
			if k < seats:
				_seat(at + Vector3(0, 0, 0.75), Vector2(0.8, (step[1] - under) * 0.55), dice, turned)
		under = step[1] + 0.3


## Beyond the wall with the three stones drift the real ones.
func _belt_of_stones() -> void:
	var dice := _dice(21)
	for i in 70:
		var at := Vector3(dice.randf_range(75, 190), 0, dice.randf_range(-130, 130))
		at.y = -7.0 - (at.x - 75.0) * 0.07 + dice.randf_range(-3.5, 3.5)
		var wide := dice.randf_range(0.8, 4.2)
		var turned := Basis(Vector3(1.0, 0.4, 0.2).normalized(), dice.randf() * TAU)
		_post(at, wide, wide * 0.5, wide * dice.randf_range(0.7, 1.4), 6, SHADE.lightened(dice.randf_range(0.05, 0.4)), turned)


## A sign as flat shapes without dents, x to the right and y up, 1 = its rim. The same ones as in orbit.py.
func _drawn(which: int) -> Array[PackedVector2Array]:
	var shapes: Array[PackedVector2Array] = []
	match which:
		Sign.SUN:
			shapes.append(_round(20, 0.42))
			for k in 12:
				var a := TAU * k / 12.0
				shapes.append(PackedVector2Array([Vector2.from_angle(a - 0.17) * 0.54, Vector2.from_angle(a) * 1.0, Vector2.from_angle(a + 0.17) * 0.54]))
		Sign.STONES:
			for at: Vector2 in [Vector2(-0.48, 0.3), Vector2(0.48, 0.3), Vector2(0, -0.53)]:
				shapes.append(_round(6, 0.48, at, PI / 6.0))
		Sign.MOON: # what a smaller disc leaves of a large one
			var cut := Vector2(-0.42, -0.12)
			for k in 14:
				var strip := PackedVector2Array()
				for corner: Array in [[k, 1.0], [k + 1, 1.0], [k + 1, 0.8], [k, 0.8]]:
					var from: float = 0.888 if corner[1] == 1.0 else 1.326
					var a := lerpf(from, TAU - from, corner[0] / 14.0) + cut.angle()
					strip.append((Vector2.ZERO if corner[1] == 1.0 else cut) + Vector2.from_angle(a) * corner[1])
				shapes.append(strip)
		Sign.EYE:
			var lid := func(k: int, r: float) -> Vector2: # its rim, or the hole in it
				var a := TAU * k / 24.0
				var x := cos(a)
				return Vector2(x, signf(sin(a)) * 0.52 * cos(x * PI / 2.0)) if r == 1.0 else Vector2.from_angle(a) * r
			for k in 24:
				shapes.append(PackedVector2Array([lid.call(k, 1.0), lid.call(k + 1, 1.0), lid.call(k + 1, 0.36), lid.call(k, 0.36)]))
			shapes.append(_round(12, 0.17))
	return shapes


func _seat(at: Vector3, size: Vector2, dice: RandomNumberGenerator, turned: Basis) -> void:
	var color := WINDOWS[dice.randi() % WINDOWS.size()]
	_window(at, size, color, dice.randf(), turned)


## The strips on which light runs from the corners into the middle.
func _light_lanes() -> void:
	var strips := SurfaceTool.new()
	strips.begin(Mesh.PRIMITIVE_TRIANGLES)
	strips.set_normal(Vector3.UP)
	for i in out.size():
		var way := (out[i] + out[(i + 1) % out.size()]).normalized()
		var end: float = (_rules[i].from_middle - BORDER) / way.dot(out[i])
		var side := way.cross(Vector3.UP) * LANE_WIDE / 2.0
		for corner: Array in [[LINES_END, -1.0], [end, -1.0], [end, 1.0], [LINES_END, -1.0], [end, 1.0], [LINES_END, 1.0]]:
			strips.set_uv(Vector2(corner[0], corner[1]))
			strips.add_vertex(way * corner[0] + side * corner[1] + Vector3.UP * 0.006)
	_show(strips.commit(), _lanes, Transform3D.IDENTITY)


## A pale rib on the wall that bends outwards.
func _rib(foot: Vector3) -> void:
	var from := foot
	for k in 5:
		var f := (k + 1) / 5.0
		var to := foot + Vector3(0, 2.0 * f, 0.9 * f * f)
		_pipe(from, to, 0.34 * (0.62 - 0.42 * f), BRONZE.darkened(0.08 * (4 - k)))
		from = to


## One of the tall horns behind the spectators.
func _horn(turned: Basis) -> void:
	var from := turned * Vector3(0, -7, _stands + 1.0)
	for k in 9:
		var f := (k + 1) / 9.0
		var to := turned * Vector3(0, -7.0 + 34.0 * f, _stands + 1.0 + 9.0 * sin(f * 2.6) - 8.0 * f * f)
		_pipe(from, to, 2.5 * (1.05 - f), BRONZE.darkened(0.3 - 0.03 * k))
		from = to
