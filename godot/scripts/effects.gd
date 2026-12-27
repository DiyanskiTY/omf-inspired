extends Node2D
## Short-lived drawings: hit sparks, block sparks, dust and projectiles.
## They only decorate what the sim reports; nothing here affects the match.

const HIT := [Color("fff6d8"), Color("f2b04a"), Color("8a4a14")]
const BLOCK := [Color("f4fdff"), Color("8fd0e0"), Color("2b5f7a")]

var projectiles: Array = []
var fraction := 1.0
var _bursts: Array[Dictionary] = []


func add_hit(event: Dictionary) -> void:
	var big: bool = event.heavy or event.counter
	_bursts.append({
		"at": View.point(event.position), "age": 0.0, "life": 0.17 if big else 0.13,
		"size": 34.0 if big else 22.0, "rays": 14 if big else 9,
		"colors": BLOCK if event.blocked or event.parried else HIT, "seed": randi(),
	})


func _process(delta: float) -> void:
	for b in _bursts:
		b.age += delta
	_bursts = _bursts.filter(func(b: Dictionary) -> bool: return b.age < b.life)
	queue_redraw()


func _draw() -> void:
	for p in projectiles:
		_draw_wave(p)
	for b in _bursts:
		_draw_burst(b)


func _draw_burst(b: Dictionary) -> void:
	var k: float = b.age / b.life
	var random := RandomNumberGenerator.new()
	random.seed = b.seed
	for i: int in b.rays:
		var angle := random.randf() * TAU
		var length: float = b.size * (0.35 + random.randf()) * (1.0 + k * 0.6)
		var way := Vector2(cos(angle), sin(angle) * 0.8)
		var color: Color = b.colors[0 if i % 3 == 0 and k < 0.6 else 1 if k < 0.8 else 2]
		draw_line(b.at + way * length * (0.25 + k * 0.65), b.at + way * length, color, 1.0 if i % 2 else 2.0)
	var core: float = b.size * 0.17 * (1.0 - k)
	if core > 1.0:
		draw_circle(b.at, core * 1.4, b.colors[1])
		draw_circle(b.at, core, b.colors[0])


## Sonic Blade: a crescent flying flat above the floor.
func _draw_wave(p: Dictionary) -> void:
	var centre: Vector3 = p.prev_position.lerp(p.position, fraction)
	var forward := Vector3(p.velocity.x, 0.0, p.velocity.z).normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var layers := [[0.42, Color("2b5f7a")], [0.26, Color("8fd0e0")], [0.12, Color("f4fdff")]]
	for layer: Array in layers:
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in 15:
			var a := lerpf(-1.25, 1.25, i / 14.0)
			var edge: Vector3 = centre + (side * sin(a) * 1.3 + forward * (cos(a) - 0.7)) * float(p.radius)
			outer.append(View.point(edge))
			inner.append(View.point(edge - forward * float(layer[0]) * cos(a * 1.2) * float(p.radius)))
		inner.reverse()
		outer.append_array(inner)
		draw_colored_polygon(outer, layer[1])
