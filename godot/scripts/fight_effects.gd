extends Node3D
## What a fight throws into the air: cuts, stars, shields, sparks, splinters, dust, marks on the floor and
## the blades that fly. Decoration only, it shows what the rules say happened.
##
## Flat colours in steps, nothing fades softly. What tells you about a hit is drawn over the fighters, or your
## own back would hide it; it is thin or has a hole, so it never covers the one who is hit. Shapes differ, not
## only colours: a blade leaves a line, a fist a star, a guard a hexagon, armour splinters, and a blow that goes
## off inside them comes out of their back.

enum Kind { CUT, RAY, SPARK, BOLT, SHIELD, SPLINTER, DUST, RING, PULSE, CRACK, FLAME }

## Bright, middle, dark.
const HIT: Array[Color] = [Color("fffbe8"), Color("ffd27a"), Color("a85a1e")]
const COUNTER: Array[Color] = [Color("ffffff"), Color("ff9a4a"), Color("b02a1c")]
const BLOCK: Array[Color] = [Color("f4fdff"), Color("8fd0e0"), Color("2b5f7a")]
const STEEL: Array[Color] = [Color("e6ecf0"), Color("86a9c0"), Color("3d5263")]
const ZAP: Array[Color] = [Color("f6ffff"), Color("73e0ff"), Color("2a6fd0")]
const FIRE: Array[Color] = [Color("ffc061"), Color("fa6a14"), Color("9c2208")]
const DUST: Array[Color] = [Color("b3abc0"), Color("8a8299"), Color("5e576c")]
const CRACKS: Array[Color] = [Color("a99fc4"), Color("6d6388"), Color("463f5a")]
## The flying blade of the other side. Yours is as blue as a guard.
const ENEMY_WAVE: Array[Color] = [Color("fff1e0"), Color("ff9a5a"), Color("9a2f1c")]

const FLOOR := 0.03 ## metres above it, or the two flicker
const FALLS := 14.0 ## metres a second, each second
const MOST := 400 ## pieces at once; the oldest go first
## Moving faster than this along the floor kicks up dust, in metres a second. Nobody runs that fast.
const SKIDS_FROM := 9.0
## Slowed legs: sparks from one knee and then the other, every so many ticks.
const LIMPS := 12
const KNEE := 0.45
## Jammed arms: the same from the shoulders, this far up a fighter and to the side.
const SHOULDER := Vector2(0.24, 0.68)
## Lightning: ticks it runs over somebody at least (longer if the shock holds them longer), corners of
## a bolt, and how far it reaches from their middle.
const SHOCKED_FOR := 16
const CORNERS := 6
const BODY := 0.42
## Ticks between two bolts out of a panel that shocks.
const PANEL_BOLTS := 3
const CORE_BOLTS := 4 ## each time, out of the core
## Ticks between two times that embers fly out of the fire in the floor.
const EMBERS := 2
## A wave wider than this was charged: it flies upright, as tall as a fighter.
const BIG_WAVE := 0.8
const WAVE_TILT := PI / 3.0


class Piece:
	var kind: Kind
	var at: Vector3
	## What flies: metres a second. What stands: from its middle or root to its tip.
	var way: Vector3
	var wide: float
	var lives: float
	var tones: Array[Color]
	var age := 0.0
	var turn := Vector3.UP
	var floor_there := FLOOR ## how high it lies where it began


## How high the floor is somewhere; not set = flat, at 0.
var floor_at := Callable()

var _pieces: Array[Piece] = []
var _over := ImmediateMesh.new() ## drawn over the fighters
var _among := ImmediateMesh.new() ## behind whoever stands before it
var _waves: Array[MeshInstance3D] = []
var _lights: Array[MeshInstance3D] = [] ## on the floor below them
var _wave_meshes: Array[ImmediateMesh] = [] ## yours, theirs
var _light_meshes: Array[ImmediateMesh] = []
var _before: Array = []
var _ticks := 0
var _shocked := {} ## slot -> ticks lightning or flames still run over them, the wire they hang on, whether they burn: [ticks, wire, burns]
var _chance := RandomNumberGenerator.new() # looks only; the rules have their own


func _ready() -> void:
	_show(_among, _paint())
	var on_top := _paint()
	on_top.no_depth_test = true
	on_top.render_priority = 2 # after the streaks of the blades
	_show(_over, on_top)
	_wave_meshes = [_wave(BLOCK), _wave(ENEMY_WAVE)]
	_light_meshes = [_wave_light(BLOCK), _wave_light(ENEMY_WAVE)]


## `way` is where the blade or the limb was going, `blunt` a fist, elbow, knee or foot, `apart` the metres between two blades.
func add_hit(event: Dictionary, way: Vector3, blunt: bool, from: Dictionary, to: Dictionary, apart := 0.0) -> void:
	var at: Vector3 = event.position
	var back: Vector3 = ((from.position - to.position) * Vector3(1, 0, 1)).normalized()
	if event.blocked:
		_shield(at + back * 0.25, back, 0.55, BLOCK)
		_sparks(at, back * 3.5, 2.6, 8, BLOCK)
		return
	var tones := COUNTER if event.counter else HIT
	var size := clampf(0.7 + event.damage / 450.0, 0.75, 1.3) * (1.2 if event.counter else 1.0)
	if event.get("inside", false):
		_burst_out(at - back * (0.35 + to.radius), -back, tones)
	elif blunt:
		_star(at, back, 0.85 * size, 7 if event.heavy else 6, tones)
	else:
		for side: float in [-0.5, 0.5] if apart > 0.0 else [0.0]:
			_add(Kind.CUT, at + back.cross(Vector3.UP) * apart * side, way * size, 0.065 * size, 0.15, tones)
		if event.heavy or event.counter:
			_add(Kind.CUT, at, way.rotated(back, 0.6) * size * 0.7, 0.035, 0.12, tones)
	_sparks(at, way * (3.5 if blunt else 6.5), 2.2, 16 if event.heavy or event.counter else 9, tones)
	if event.guard_broken:
		_splinters(at + back * 0.25, back * 3.0, 9, 0.17, BLOCK)
	elif not _before.is_empty() and _before[event.defender].armor > 0.0:
		var gone: bool = to.armor <= 0.0
		_splinters(at, way * 2.5, 14 if gone else 3, 0.15 if gone else 0.09, STEEL)
	if event.heavy and to.position.y - _floor_below(to.position) < 0.3:
		_dust(to.position, 6, 2.2)
	if event.knocked_out:
		_add(Kind.CUT, at, way * 2.2, 0.09, 0.3, tones)
		_splinters(at, way * 4.0, 16, 0.14, STEEL)


func add_note(event: Dictionary, tones: Array[Color]) -> void:
	var at: Vector3 = event.position
	match event.note:
		"Break out": # as wide as it pushes
			_add(Kind.RING, at, Vector3(0.4, event.reach, 0), 0.30, 0.30, [tones[1], tones[1], tones[2]])
			_dust(at, 14, 6.0)
		"Perfect dodge":
			_add(Kind.RING, at, Vector3(1.7, 0.8, 0), 0.10, 0.25, BLOCK)
		"Floor bounce":
			_crack(at)
			_dust(at, 10, 3.0)
		"Wall bounce":
			_star(at + Vector3.UP, Vector3(at.x, 0, at.z).normalized(), 1.1, 9, [BLOCK[0], CRACKS[0], CRACKS[2]])
			_dust(at + Vector3.UP, 8, 2.5)


## The arena has shocked or burned somebody: the wire on a wall (`to_wire` = the way to it) or the floor (zero).
func add_shock(event: Dictionary, to_wire: Vector3) -> void:
	_shocked[event.slot] = [maxi(event.holds, SHOCKED_FOR), to_wire, event.burns]
	var at: Vector3 = event.position + Vector3.UP
	if event.burns:
		_sparks(at, Vector3.UP * 3.5, 2.6, 22, FIRE)
		for i in 9:
			_flame(event.position + Vector3(0.45, _chance.randf_range(0.0, 0.5), 0).rotated(Vector3.UP, i * TAU / 9.0), 1.2)
		if event.knocked_out:
			_splinters(at, Vector3.UP * 2.0, 16, 0.14, STEEL)
		return
	_star(at, -to_wire if to_wire else Vector3.BACK, 0.95, 7, ZAP)
	_sparks(at, -to_wire * 5.0, 4.0, 26, ZAP)
	if event.knocked_out:
		_splinters(at, -to_wire * 3.0, 16, 0.14, STEEL)


## Whether lightning runs over them now.
func is_shocked(slot: int) -> bool:
	return slot in _shocked and not _shocked[slot][2]


## Whether they stand in flames now.
func is_burning(slot: int) -> bool:
	return slot in _shocked and _shocked[slot][2]


## Once a tick, over these panels (x, z), which shock now, over the core, if it shocks this far (m) from the middle,
## and over the arc that burns (`live` in floor_fire.gd).
func over_floor(panels: PackedVector2Array, core: float, fire: Dictionary) -> void:
	if fire and _ticks % EMBERS == 0:
		var spot := Vector3.BACK.rotated(Vector3.UP, fire.middle + _chance.randf_range(-0.5, 0.5) * fire.wide) * _chance.randf_range(fire.from, fire.to)
		spot.y = _floor_below(spot) + _chance.randf_range(0.2, 1.0)
		var up := Vector3(_chance.randf_range(-0.8, 0.8), _chance.randf_range(5.0, 8.0), _chance.randf_range(-0.8, 0.8))
		_add(Kind.SPARK, spot, up, _chance.randf_range(0.02, 0.035), _chance.randf_range(0.35, 0.6), FIRE)
	if _ticks % PANEL_BOLTS:
		return
	var feet: Array[Vector3] = []
	for m in panels:
		feet.append(Vector3(m.x, FLOOR, m.y) + Vector3(_chance.randf_range(0.2, 2.0), 0, 0).rotated(Vector3.UP, _chance.randf() * TAU))
	for i in CORE_BOLTS if core > 0.0 else 0:
		feet.append(Vector3.UP * FLOOR + Vector3(sqrt(_chance.randf()) * core, 0, 0).rotated(Vector3.UP, _chance.randf() * TAU))
	for foot in feet:
		_bolt(foot, foot + Vector3(_chance.randf_range(-0.4, 0.4), _chance.randf_range(0.7, 1.5), _chance.randf_range(-0.4, 0.4)), 0.035, 0.09)


## Flames that lick up a body.
func _burns_on(f: Dictionary) -> void:
	var round_it := Vector3(BODY * _chance.randf_range(0.5, 1.0), 0, 0).rotated(Vector3.UP, _chance.randf() * TAU)
	_flame(f.position + round_it + Vector3.UP * f.height * _chance.randf_range(0.05, 0.65), 0.75)
	if _ticks % 4 == 0:
		_sparks(f.position + Vector3.UP * f.height * 0.7, Vector3.UP * 3.0, 1.6, 2, FIRE)


func _flame(at: Vector3, size: float) -> void:
	_add(Kind.FLAME, at, Vector3(_chance.randf_range(-0.15, 0.15), _chance.randf_range(0.5, 0.8), _chance.randf_range(-0.15, 0.15)) * size,
		_chance.randf_range(0.10, 0.17) * size, _chance.randf_range(0.18, 0.32), FIRE)


## Lightning over a body, and to the wire they hang on or up from the floor.
func _run_over(f: Dictionary, to_wire: Vector3) -> void:
	var on_body := func() -> Vector3:
		var round_it := Vector3(BODY, 0, 0).rotated(Vector3.UP, _chance.randf() * TAU)
		return f.position + round_it + Vector3.UP * f.height * _chance.randf_range(0.05, 0.95)
	if _ticks % 2 == 0:
		_bolt(on_body.call(), on_body.call(), 0.018, 0.07)
	if to_wire and _ticks % 2 == 0:
		var along := to_wire.cross(Vector3.UP) * _chance.randf_range(0.5, 1.3) * (1.0 if _ticks % 4 else -1.0)
		_bolt(on_body.call(), Vector3(f.position.x, _chance.randf_range(0.4, 1.9), f.position.z) + along + to_wire * 0.45, 0.025, 0.08)
	elif not to_wire and f.grounded and _ticks % 2:
		var foot := Vector3(_chance.randf_range(0.3, 0.9), 0, 0).rotated(Vector3.UP, _chance.randf() * TAU)
		_bolt(f.position + foot + Vector3.UP * FLOOR, on_body.call(), 0.025, 0.08)
	if _ticks % 3 == 0:
		_sparks(on_body.call(), Vector3.ZERO, 2.6, 3, ZAP)


func _bolt(from: Vector3, to: Vector3, wide: float, lives: float) -> void:
	var p := _add(Kind.BOLT, from, to - from, wide, lives, ZAP)
	p.turn = _any_way() # another one, another shape


## Once per tick, after the hits: what the fighters do to the floor.
func on_tick(fighters: Array) -> void:
	_ticks += 1
	for i in fighters.size() if _before.size() == fighters.size() else 0:
		var f: Dictionary = fighters[i]
		var was: Dictionary = _before[i]
		var flat: Vector3 = f.velocity * Vector3(1, 0, 1)
		if f.grounded and not was.grounded:
			_dust(f.position, clampi(roundi(-was.velocity.y * 0.9), 2, 9), 1.8)
		if f.state == "knockdown" and was.state != "knockdown":
			_crack(f.position)
			_dust(f.position, 8, 2.6)
		if f.grounded and flat.length() > SKIDS_FROM and not f.frozen and _ticks % 3 == 0:
			_dust(f.position, 2 if f.state != was.state else 1, 0.8)
		elif f.state in ["dodge", "floor_roll"] and was.state != f.state or was.grounded and f.velocity.y > 2.0 and not f.grounded:
			_dust(f.position, 4, 1.6)
		if f.grounded and f.state != "knockdown":
			if f.get("slowed", 0) > 0:
				_joint_sparks(f, _ticks + i, Vector2(0.15, KNEE))
			if f.get("jammed", 0) > 0:
				_joint_sparks(f, _ticks + i + LIMPS / 2, Vector2(SHOULDER.x, SHOULDER.y * f.height))
		if i in _shocked:
			if _shocked[i][2]:
				_burns_on(f)
			else:
				_run_over(f, _shocked[i][1])
			_shocked[i][0] -= 1
			if _shocked[i][0] <= 0:
				_shocked.erase(i)
		if f.get("hurled", false) and not f.frozen and flat.length() > 1.0:
			_rushes_by(f, flat.normalized())
	_before = fighters


## From a broken joint `to_side` of the middle and above the floor, on one side and then on the other.
func _joint_sparks(f: Dictionary, tick: int, joint: Vector2) -> void:
	if tick % LIMPS != 0:
		return
	var side := Vector3.RIGHT.rotated(Vector3.UP, f.facing) * (1.0 if tick % (2 * LIMPS) == 0 else -1.0)
	for n in 5:
		var speed := side * _chance.randf_range(2.0, 4.5) + _any_way() * 0.8 + Vector3.UP * _chance.randf_range(0.5, 2.5)
		_add(Kind.SPARK, f.position + side * joint.x + Vector3.UP * joint.y, speed, 0.05, _chance.randf_range(0.22, 0.4), HIT)


## Whoever is thrown so hard that they knock down others: streaks behind the body, dust on the floor below.
func _rushes_by(f: Dictionary, ahead: Vector3) -> void:
	for n in 2:
		var beside := ahead.cross(Vector3.UP) * _chance.randf_range(-0.45, 0.45) + Vector3.UP * _chance.randf_range(-0.6, 0.6)
		_add(Kind.CUT, f.position + Vector3.UP * f.height * 0.5 + beside - ahead * 0.9, -ahead * 0.9, 0.04, 0.2, HIT)
	if _ticks % 2 == 0:
		_dust(Vector3(f.position.x, _floor_below(f.position), f.position.z), 2, 1.2)


## Nothing left over from the last match.
func clear() -> void:
	_pieces.clear()
	_shocked.clear()
	_before = []


## Every drawn frame.
func show_pieces(delta: float, camera: Camera3D) -> void:
	_over.clear_surfaces()
	_among.clear_surfaces()
	for p in _pieces:
		p.age += delta
		match p.kind:
			Kind.SPARK, Kind.SPLINTER: _fly(p, delta)
			Kind.DUST:
				p.way *= exp(-6.0 * delta)
				p.at += p.way * delta
	_pieces = _pieces.filter(func(p: Piece) -> bool: return p.age < p.lives)
	_draw(_over, _pieces.filter(func(p: Piece) -> bool: return p.kind <= Kind.SHIELD), camera)
	_draw(_among, _pieces.filter(func(p: Piece) -> bool: return p.kind > Kind.SHIELD), camera)


## How many pieces of a kind are in the air (for the tests).
func count(kind: Kind) -> int:
	return _pieces.filter(func(p: Piece) -> bool: return p.kind == kind).size()


# ---- what flies and what stands

func _add(kind: Kind, at: Vector3, way: Vector3, wide: float, lives: float, tones: Array[Color]) -> Piece:
	var p := Piece.new()
	p.kind = kind
	p.at = at
	p.way = way
	p.wide = wide
	p.lives = lives
	p.tones = tones
	p.floor_there = _floor_below(at) + FLOOR
	_pieces.append(p)
	if _pieces.size() > MOST:
		_pieces.pop_front()
	return p


func _floor_below(at: Vector3) -> float:
	return floor_at.call(at) if floor_at.is_valid() else 0.0


func _any_way() -> Vector3:
	return Vector3(_chance.randfn(), _chance.randfn(), _chance.randfn())


func _sparks(at: Vector3, way: Vector3, spread: float, number: int, tones: Array[Color]) -> void:
	for i in number:
		var speed := (way + _any_way() * spread + Vector3.UP) * _chance.randf_range(0.5, 1.3)
		_add(Kind.SPARK, at, speed, _chance.randf_range(0.022, 0.042), _chance.randf_range(0.14, 0.34), tones)


## Uneven rays round a hole, across the way you look at them.
func _star(at: Vector3, facing: Vector3, size: float, rays: int, tones: Array[Color]) -> void:
	var first := _chance.randf() * TAU
	for i in rays:
		var angle := first + (i + _chance.randf_range(-0.25, 0.25)) * TAU / rays
		var ray := Vector3.UP.rotated(facing if facing else Vector3.BACK, angle)
		_add(Kind.RAY, at, ray * size * (1.0 if i % 2 else 0.65), 0.07 * size, 0.13, tones)


## What went off inside leaves by the back, on the way the blow had: a ring that opens round them, rays and sparks.
func _burst_out(at: Vector3, way: Vector3, tones: Array[Color]) -> void:
	_add(Kind.PULSE, at, way, 1.0, 0.28, tones)
	for i in 7:
		var side := Vector3.UP.rotated(way, (i + _chance.randf_range(-0.25, 0.25)) * TAU / 7.0)
		_add(Kind.RAY, at, (side + way * 0.5) * (1.15 if i % 2 else 0.9), 0.055, 0.14, tones)
	_sparks(at, way * 8.0, 2.6, 16, tones)


func _shield(at: Vector3, facing: Vector3, size: float, tones: Array[Color]) -> void:
	_add(Kind.SHIELD, at, facing, size, 0.2, tones)


func _splinters(at: Vector3, way: Vector3, number: int, size: float, tones: Array[Color]) -> void:
	for i in number:
		var p := _add(Kind.SPLINTER, at + _any_way() * 0.12, way * _chance.randf_range(0.3, 1.2) + _any_way() * 1.7 + Vector3.UP * 2.4,
			size * _chance.randf_range(0.6, 1.2), _chance.randf_range(0.4, 0.75), tones)
		p.turn = _any_way() * 9.0


func _dust(at: Vector3, number: int, speed: float) -> void:
	for i in number:
		var out := Vector3(speed, 0, 0).rotated(Vector3.UP, (i + _chance.randf()) * TAU / number) * _chance.randf_range(0.6, 1.2)
		_add(Kind.DUST, at + out * 0.08 + Vector3.UP * 0.08, out + Vector3.UP * 0.5, _chance.randf_range(0.10, 0.19), _chance.randf_range(0.25, 0.45), DUST)


## Where somebody hits the floor hard: seven crooked lines that close again.
func _crack(at: Vector3) -> void:
	var first := _chance.randf() * TAU
	for i in 7:
		var out := Vector3.RIGHT.rotated(Vector3.UP, first + (i + _chance.randf_range(-0.3, 0.3)) * TAU / 7.0)
		_add(Kind.CRACK, Vector3(at.x, _floor_below(at) + FLOOR, at.z) + out * 0.25, out * _chance.randf_range(0.7, 1.4), 0.06, 0.7, CRACKS).turn.x = _chance.randf_range(-0.5, 0.5)


func _fly(p: Piece, delta: float) -> void:
	p.way.y -= FALLS * delta
	p.at += p.way * delta
	if p.at.y < p.floor_there and p.way.y < 0.0:
		p.at.y = p.floor_there
		p.way *= Vector3(0.5, -0.4, 0.5)


# ---- drawing: triangles, the dark ones first

func _draw(mesh: ImmediateMesh, pieces: Array[Piece], camera: Camera3D) -> void:
	if pieces.is_empty():
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in pieces:
		var t := p.age / p.lives
		match p.kind:
			Kind.CUT: _draw_cut(mesh, p, t, camera.global_position)
			Kind.RAY: _draw_ray(mesh, p, t, camera.global_position)
			Kind.SPARK:
				var side := (p.at - camera.global_position).cross(p.way).normalized() * p.wide * (1.0 - t)
				_triangle(mesh, p.at + side, p.at - side, p.at - p.way * (0.05 - 0.03 * t), p.tones[0 if t < 0.4 else 1])
			Kind.SHIELD: _draw_shield(mesh, p, t)
			Kind.BOLT: _draw_bolt(mesh, p, camera.global_position)
			Kind.SPLINTER:
				var turned := Basis(p.turn.normalized(), p.turn.length() * p.age)
				var a := turned.x * p.wide * (1.0 - t * t)
				var b := turned.y * p.wide * 0.55 * (1.0 - t * t)
				var shine := absf(turned.z.dot(camera.global_basis.z))
				_quad(mesh, p.at - a - b, p.at + a - b, p.at + a * 0.6 + b, p.at - a * 0.6 + b, p.tones[0 if shine > 0.75 else 1 if shine > 0.35 else 2])
			Kind.DUST: _draw_dust(mesh, p, t, camera.global_basis)
			Kind.FLAME: _draw_flame(mesh, p, t, camera.global_position)
			Kind.RING:
				var out := 1.0 - (1.0 - t) * (1.0 - t)
				_draw_ring(mesh, p, lerpf(p.way.x, p.way.y, out), p.wide * (1.0 - t * 0.85), p.tones[0 if t < 0.3 else 1 if t < 0.75 else 2])
			Kind.PULSE:
				var open := p.wide * lerpf(0.35, 1.0, 1.0 - pow(1.0 - t, 3.0))
				_draw_pulse(mesh, p, open, 0.17 * p.wide * (1.0 - t))
			Kind.CRACK:
				var thin := p.way.cross(Vector3.UP).normalized() * p.wide * minf((1.0 - t) * 2.0, 1.0)
				var bend := p.at + p.way * 0.45 + p.way.cross(Vector3.UP) * p.turn.x * 0.4
				var tone := p.tones[0 if t < 0.12 else 1 if t < 0.6 else 2]
				_quad(mesh, p.at - thin, p.at + thin, bend + thin * 0.7, bend - thin * 0.7, tone)
				_triangle(mesh, bend - thin * 0.7, bend + thin * 0.7, p.at + p.way, tone)
	mesh.surface_end()


## A long thin sliver that runs through the one who is hit, the way the blade went.
func _draw_cut(mesh: ImmediateMesh, p: Piece, t: float, eye: Vector3) -> void:
	var head := p.at + p.way * lerpf(-0.2, 1.0, minf(t * 4.0, 1.0))
	var tail := p.at + p.way * lerpf(-1.0, 0.9, clampf((t - 0.25) / 0.75, 0.0, 1.0))
	var middle := head.lerp(tail, 0.4)
	var side := (middle - eye).cross(p.way).normalized() * p.wide * (1.0 - t * 0.6)
	for layer: Array in [[1.7, p.tones[2]], [1.0, p.tones[1]], [0.5, p.tones[0]]]:
		_triangle(mesh, head, middle + side * layer[0], middle - side * layer[0], layer[1])
		_triangle(mesh, tail, middle - side * layer[0], middle + side * layer[0], layer[1])


func _draw_ray(mesh: ImmediateMesh, p: Piece, t: float, eye: Vector3) -> void:
	var root := p.at + p.way * lerpf(0.34, 0.95, t * t)
	var tip := p.at + p.way * lerpf(0.6, 1.0, minf(t * 4.0, 1.0))
	var side := (p.at - eye).cross(p.way).normalized() * p.wide * (1.0 - t * 0.7)
	for layer: Array in [[1.6, p.tones[2]], [1.0, p.tones[1]], [0.5, p.tones[0]]]:
		_triangle(mesh, root + side * layer[0], root - side * layer[0], tip, layer[1])


## A crooked line, blue round white, thin at both ends.
func _draw_bolt(mesh: ImmediateMesh, p: Piece, eye: Vector3) -> void:
	var side := (p.at - eye).cross(p.way).normalized()
	var shape := RandomNumberGenerator.new()
	shape.seed = hash(p.turn)
	var spots: Array[Vector3] = []
	for i in CORNERS + 1:
		var off := 0.0 if i in [0, CORNERS] else shape.randf_range(-0.17, 0.17) * p.way.length()
		spots.append(p.at + p.way * i / CORNERS + side * off)
	for layer: Array in [[2.2, p.tones[2]], [1.5, p.tones[1]], [0.6, p.tones[0]]]:
		for i in CORNERS:
			var a := side * p.wide * float(layer[0]) * (0.4 if i == 0 else 1.0)
			var b := side * p.wide * float(layer[0]) * (0.4 if i == CORNERS - 1 else 1.0)
			_quad(mesh, spots[i] - a, spots[i] + a, spots[i + 1] + b, spots[i + 1] - b, layer[1])


## A tongue of fire that lets go of where it began, climbs and gets thin.
func _draw_flame(mesh: ImmediateMesh, p: Piece, t: float, eye: Vector3) -> void:
	var foot := p.at + p.way * lerpf(0.0, 0.9, t)
	var tip := p.at + p.way * lerpf(0.5, 1.5, minf(t * 2.0, 1.0))
	var belly := foot.lerp(tip, 0.3)
	var side := (belly - eye).cross(p.way).normalized() * p.wide * (1.0 - t * t)
	for layer: Array in [[1.0, 0.0, p.tones[2]], [0.68, 0.14, p.tones[1]], [0.34, 0.28, p.tones[0]]]:
		var low := foot.lerp(tip, layer[1] * 0.5)
		var high := tip.lerp(foot, layer[1])
		_triangle(mesh, belly - side * layer[0], belly + side * layer[0], high, layer[2])
		_triangle(mesh, belly + side * layer[0], belly - side * layer[0], low, layer[2])


## A hexagon with nothing in it, facing the attacker; its sides shrink until it is gone.
func _draw_shield(mesh: ImmediateMesh, p: Piece, t: float) -> void:
	var up := Vector3.UP * p.wide * (1.0 + 0.25 * t)
	for i in 6:
		var a := up.rotated(p.way, i * TAU / 6.0)
		var b := up.rotated(p.way, (i + 1) * TAU / 6.0)
		var gap := 0.04 + 0.42 * t * t
		var from := a.lerp(b, gap)
		var to := a.lerp(b, 1.0 - gap)
		_quad(mesh, p.at + from * 1.06, p.at + to * 1.06, p.at + to * 0.8, p.at + from * 0.8, p.tones[2])
		_quad(mesh, p.at + from, p.at + to, p.at + to * 0.86, p.at + from * 0.86, p.tones[0 if t < 0.3 else 1])


## A small cloud with its light side up and to the left, as on the fighters.
func _draw_dust(mesh: ImmediateMesh, p: Piece, t: float, view: Basis) -> void:
	var size := p.wide * (0.5 + 2.0 * t if t < 0.3 else 1.1 * (1.0 - t) / 0.7)
	for layer: Array in [[Vector3.ZERO, 1.0, p.tones[2 if t > 0.5 else 1]], [(view.y - view.x) * size * 0.25, 0.6, p.tones[1 if t > 0.5 else 0]]]:
		var at: Vector3 = p.at + layer[0]
		var a := view.x * size * float(layer[1])
		var b := view.y * size * float(layer[1])
		_quad(mesh, at - a - b * 0.5, at - a + b * 0.5, at + a + b * 0.5, at + a - b * 0.5, layer[2])
		_quad(mesh, at - a * 0.5 - b, at - a * 0.5 + b, at + a * 0.5 + b, at + a * 0.5 - b, layer[2])


func _draw_ring(mesh: ImmediateMesh, p: Piece, radius: float, thick: float, tone: Color) -> void:
	var at := Vector3(p.at.x, p.floor_there, p.at.z)
	for i in 40:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 40.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 40.0)
		_quad(mesh, at + a * radius, at + b * radius, at + b * maxf(radius - thick, 0.0), at + a * maxf(radius - thick, 0.0), tone)


## An upright ring across its way, dark outside and bright inside.
func _draw_pulse(mesh: ImmediateMesh, p: Piece, radius: float, thick: float) -> void:
	for i in 40:
		var a := Vector3.UP.rotated(p.way, i * TAU / 40.0)
		var b := Vector3.UP.rotated(p.way, (i + 1) * TAU / 40.0)
		for band: Array in [[0.0, 0.3, 2], [0.3, 0.75, 1], [0.75, 1.0, 0]]:
			var out := radius - thick * float(band[0])
			var hole := radius - thick * float(band[1])
			_quad(mesh, p.at + a * out, p.at + b * out, p.at + b * hole, p.at + a * hole, p.tones[band[2]])


func _triangle(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
	mesh.surface_set_color(tone)
	mesh.surface_add_vertex(a)
	mesh.surface_add_vertex(b)
	mesh.surface_add_vertex(c)


func _quad(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: Color) -> void:
	_triangle(mesh, a, b, c, tone)
	_triangle(mesh, a, c, d, tone)


# ---- the blade that flies

func show_projectiles(projectiles: Array, fraction: float, my_team: int) -> void:
	while _waves.size() < projectiles.size():
		_waves.append(_show(_wave_meshes[0], _paint()))
		_lights.append(_show(_light_meshes[0], _paint()))
	for i in _waves.size():
		_waves[i].visible = i < projectiles.size()
		_lights[i].visible = _waves[i].visible
		if not _waves[i].visible:
			continue
		var p: Dictionary = projectiles[i]
		var side := 0 if p.team == my_team else 1
		var way: Vector3 = p.velocity
		_waves[i].mesh = _wave_meshes[side]
		_waves[i].position = p.prev_position.lerp(p.position, fraction)
		_waves[i].basis = Basis.looking_at(way, Vector3.UP, true)
		if p.radius > BIG_WAVE:
			_waves[i].rotate_object_local(Vector3.BACK, WAVE_TILT)
		_waves[i].scale_object_local(Vector3.ONE * p.radius)
		_lights[i].mesh = _light_meshes[side]
		_lights[i].position = Vector3(_waves[i].position.x, _floor_below(_waves[i].position) + FLOOR, _waves[i].position.z)
		_lights[i].basis = Basis.looking_at(way * Vector3(1, 0, 1), Vector3.UP, true).scaled(Vector3.ONE * p.radius * 0.8)


## A crescent of light, one metre in radius, flying towards +Z, with streaks behind it. It has a body: a
## flat one is only a thin line from our camera, and this is something you have to dodge.
func _wave(tones: Array[Color]) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rib := func(i: int) -> Array[Vector3]: # front, back, and the ridge above and below, thin at the tips
		var angle := lerpf(-1.35, 1.35, i / 16.0)
		var full := cos(angle * 1.16)
		var front := Vector3(sin(angle) * 1.25, 0, cos(angle) * 1.1 - 0.7)
		var ridge := front - Vector3(0, 0, 0.16 * full)
		return [front, front - Vector3(0, 0, 0.62 * full), ridge + Vector3(0, 0.28 * full, 0), ridge - Vector3(0, 0.28 * full, 0)]
	for i in 16:
		var a: Array[Vector3] = rib.call(i)
		var b: Array[Vector3] = rib.call(i + 1)
		for ridge: int in [2, 3]:
			# From in front: a bright edge, the colour, a dark rim. From behind: a bright rim, the colour, dark.
			for band: Array in [[0, ridge, 0.0, 0.3, 0], [0, ridge, 0.3, 0.8, 1], [0, ridge, 0.8, 1.0, 2], [ridge, 1, 0.0, 0.3, 0], [ridge, 1, 0.3, 0.72, 1], [ridge, 1, 0.72, 1.0, 2]]:
				_quad(mesh, a[band[0]].lerp(a[band[1]], band[2]), b[band[0]].lerp(b[band[1]], band[2]),
					b[band[0]].lerp(b[band[1]], band[3]), a[band[0]].lerp(a[band[1]], band[3]), tones[band[4]])
	for streak: Array in [[-1.15, -0.5, 2.0], [1.15, -0.5, 2.0], [-0.6, -0.35, 1.4], [0.6, -0.35, 1.4], [0.0, -0.2, 1.8]]:
		var root := Vector3(streak[0], 0, streak[1])
		for side: Vector3 in [Vector3(0.08, 0, 0), Vector3(0, 0.08, 0)]:
			_triangle(mesh, root + side, root - side, root - Vector3(0, 0, streak[2]), tones[1])
	mesh.surface_end()
	return mesh


## Its light on the floor below it: that is where it is.
func _wave_light(tones: Array[Color]) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer: Array in [[1.0, 0.0, tones[2]], [0.62, 0.004, tones[1]]]:
		for i in 12:
			var a := Vector3(sin(i * TAU / 12.0) * 1.1, 0, cos(i * TAU / 12.0) * 0.45) * float(layer[0]) + Vector3(0, layer[1], 0)
			var b := Vector3(sin((i + 1) * TAU / 12.0) * 1.1, 0, cos((i + 1) * TAU / 12.0) * 0.45) * float(layer[0]) + Vector3(0, layer[1], 0)
			_triangle(mesh, a, b, Vector3(0, layer[1], 0), layer[2])
	mesh.surface_end()
	return mesh


func _paint() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	return paint


func _show(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
