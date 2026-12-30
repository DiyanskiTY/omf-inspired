extends Node3D
## DRAFT, not used by the game: four arena designs to pick from (DECISIONS #72), see paint.py next to this.
## Same square, same walls, same rules: only what is around and under the fighters changes.

static var look := "roof"
static var art := ""
const WALL := 1.2

const FLOOR := "shader_type spatial;
uniform sampler2D paint : source_color, filter_nearest_mipmap_anisotropic, repeat_disable;
uniform float glow = 1.0;
void fragment() {
	vec4 c = texture(paint, UV);
	if (c.a < 0.25) discard;
	float lit = c.a < 0.8 ? 1.0 : 0.0;
	ALBEDO = c.rgb * (1.0 - lit); EMISSION = c.rgb * lit * glow; ROUGHNESS = 1.0; SPECULAR = 0.0;
}"
const GLASS := "shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
uniform vec4 tint : source_color; uniform vec4 shine : source_color;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float b = fract((at.x * 0.8 + at.z) * 0.135); float s = step(0.80, b) * step(b, 0.90) + step(0.93, b) * step(b, 0.955);
	ALBEDO = mix(tint.rgb, shine.rgb, s * 0.5); ALPHA = tint.a;
}"
const TOWER := "shader_type spatial;
uniform vec3 body : source_color; uniform vec3 warm : source_color; uniform vec3 cold : source_color; uniform float share = 0.3; uniform float bright = 1.0; uniform vec2 cell = vec2(1.7, 3.2);
float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
void fragment() {
	vec2 at = UV / cell; vec2 id = floor(at); vec2 in_ = fract(at);
	float h = hash(id + COLOR.r * 91.0); float row = hash(vec2(id.y, COLOR.r * 57.0));
	float on = step(1.0 - share * (0.35 + 1.3 * row), h) * step(0.5, COLOR.a);
	float win = step(0.18, in_.x) * step(in_.x, 0.82) * step(0.25, in_.y) * step(in_.y, 0.78);
	vec3 light = mix(warm, cold, step(0.55, hash(id * 1.7 + 5.0))) * (0.45 + 0.55 * hash(id + 9.0));
	ALBEDO = body * mix(1.0, 0.55, win * step(0.5, COLOR.a)); EMISSION = light * on * win * bright; ROUGHNESS = 1.0; SPECULAR = 0.0;
}"
const MOLTEN := "shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform float bright = 1.0;
varying vec3 at;
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 437.5); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = at.xz * 0.30 + vec2(TIME * 0.05, 0.0); vec2 c = floor(p); float a = 9.0; float b = 9.0;
	for (int i = -1; i <= 1; i++) for (int j = -1; j <= 1; j++) { vec2 q = vec2(float(i), float(j)); float d = length(q + h2(c + q) - fract(p)); if (d < a) { b = a; a = d; } else if (d < b) { b = d; } }
	float e = b - a; float big = h2(floor(at.xz * 0.05)).x;
	vec3 col = e < 0.05 ? vec3(1.0, 0.42, 0.10) : e < 0.13 ? vec3(0.62, 0.13, 0.03) : e < 0.24 ? vec3(0.20, 0.035, 0.015) : vec3(0.055, 0.016, 0.012);
	ALBEDO = col * bright;
}"
const SKY := "shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled, depth_draw_never;
uniform vec3 low : source_color; uniform vec3 mid : source_color; uniform vec3 high : source_color; uniform float stars = 0.0; uniform vec3 moon_way = vec3(0.0, -1.0, 0.0); uniform float moon = 0.0; uniform vec3 moon_color : source_color; uniform vec3 cloud : source_color; uniform float clouds = 0.0;
varying vec3 way;
float hash(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float soft(vec3 p) { vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f); float r = 0.0; for (int k = 0; k < 8; k++) { vec3 o = vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1)); vec3 w = mix(1.0 - f, f, o); r += hash(i + o + 17.0) * w.x * w.y * w.z; } return r; }
void vertex() { way = VERTEX; }
void fragment() {
	vec3 d = normalize(way); float h = floor(clamp(d.y * 1.6 + 0.5, 0.0, 0.999) * 14.0) / 14.0;
	vec3 c = h < 0.5 ? mix(low, mid, h * 2.0) : mix(mid, high, h * 2.0 - 1.0);
	float n = soft(d * vec3(4.0, 9.0, 4.0)) * 0.6 + soft(d * vec3(9.0, 21.0, 9.0)) * 0.4; c = mix(c, cloud, clouds * (step(0.52, n) * 0.5 + step(0.62, n) * 0.5));
	vec3 g = floor(d * 230.0); float s = hash(g); c += stars * step(0.9965, s) * (0.25 + 0.75 * hash(g + 3.0));
	float m = distance(d, normalize(moon_way)); c = m < moon ? moon_color * (soft(d * 46.0) > 0.55 ? 0.80 : 1.0) : m < moon * 1.35 ? mix(c, moon_color, 0.13) : m < moon * 1.9 ? mix(c, moon_color, 0.06) : c;
	ALBEDO = c;
}"
const PLANET := "shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform vec3 sun = vec3(-0.75, 0.55, -0.55);
varying vec3 n; varying vec3 o;
float hash(float x) { return fract(sin(x * 91.7) * 473.3); }
float soft(float x) { float i = floor(x); float f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void vertex() { n = NORMAL; o = NORMAL; }
void fragment() {
	vec3 axis = normalize(vec3(0.34, 0.90, 0.22)); float lat = dot(normalize(o), axis); vec3 side = normalize(cross(axis, vec3(0.0, 0.0, 1.0))); float lon = atan(dot(o, side), dot(o, cross(side, axis)));
	float w = lat * 11.0 + 0.16 * sin(lon * 7.0 + lat * 40.0) + 0.10 * sin(lon * 17.0 - lat * 23.0); float b = soft(w) * 0.65 + soft(w * 3.1 + 7.0) * 0.35;
	float k = floor(b * 6.0) / 5.0; vec3 c = k < 0.5 ? mix(vec3(0.05, 0.10, 0.11), vec3(0.24, 0.37, 0.34), k * 2.0) : mix(vec3(0.24, 0.37, 0.34), vec3(0.84, 0.83, 0.66), k * 2.0 - 1.0);
	vec2 e = vec2(lon - 0.4, (lat + 0.22) * 3.0); float eye = length(e); c = eye < 0.10 ? vec3(0.38, 0.24, 0.30) : eye < 0.15 ? vec3(0.58, 0.50, 0.46) : c;
	float l = dot(normalize(n), normalize(sun)); l = floor(clamp(l * 0.75 + 0.30, 0.0, 1.0) * 7.0) / 7.0;
	ALBEDO = c * (0.05 + 0.62 * l);
}"
const MIST := "shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, fog_disabled;
uniform vec3 color : source_color; uniform float thick = 0.5; uniform float hole = 17.0;
varying vec3 at;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 43758.5); }
float soft(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = at.xz * 0.06 + vec2(TIME * 0.02, TIME * 0.01); float n = soft(p) * 0.6 + soft(p * 2.3 + 4.0) * 0.4; float e = max(abs(at.x), abs(at.z));
	ALBEDO = color; ALPHA = thick * floor(clamp(n * 1.5 - 0.15, 0.0, 1.0) * 5.0) / 5.0 * smoothstep(hole, hole + 8.0, e);
}"

var _solid: SurfaceTool
var _glow: SurfaceTool
var _sides: Array[Node3D] = [] # each wall with all that stands on it, hidden while you look in from outside
var _into: Node3D
var _dice := RandomNumberGenerator.new()
var _train: Node3D


func setup(half: Vector2) -> void:
	for old in get_children():
		old.queue_free()
	_sides.clear(); _train = null; _into = self; _dice.seed = 5
	_begin()
	call("_" + look, half.x)
	_commit()


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye:
		for i in _sides.size():
			var out: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][i]
			_sides[i].visible = eye.global_position.dot(out) < 15.0
	if _train:
		_train.position.x = fmod(Time.get_ticks_msec() * 0.018 + 60.0, 260.0) - 130.0


# ---------------------------------------------------------------- the four

func _roof(h: float) -> void:
	_light(Color("cdd6e6"), 1.0, Vector3(-58, 35, 0), Color("8590a8"), 0.66, Color("1c1a34"), 0.0055)
	_sky(Color("2a1638"), Color("2c1a44"), Color("0b0c1c"), 0.25, Vector3.DOWN, 0.0, Color.WHITE, Color("3b2350"), 0.7)
	_ground(h, 1.0)
	_pane(h, Color(0.05, 0.06, 0.10, 0.22), Color("8f9cc0"))
	# the lit floor under the skylights
	_box(Vector3(0, -3.6, 0), Vector3(30.6, 0.2, 30.6), Color("3d3a48"), Basis.IDENTITY, _glow)
	for x in range(-14, 15, 4):
		for z in range(-14, 15, 3):
			var lit := _dice.randf() < 0.6
			_box(Vector3(x, -3.45, z), Vector3(3.4, 0.12, 2.5), Color("6a5648") if lit else Color("35343f"), Basis.IDENTITY, _glow) # lamp light on the floor
			_box(Vector3(x + _dice.randf_range(-0.6, 0.6), -3.05, z), Vector3(1.9, 0.75, 0.9), Color("2a2733"), Basis.IDENTITY, _glow); _box(Vector3(x, -2.64, z), Vector3(1.7, 0.08, 0.8), Color("a98a66") if lit else Color("46434f"), Basis.IDENTITY, _glow)
	_walls(h, func(_i: int) -> void:
		_box(Vector3(0, WALL + 0.05, 0.12), Vector3(30.5, 0.1, 0.34), Color("596073"))
		_box(Vector3(0, WALL + 0.13, 0.02), Vector3(30.0, 0.05, 0.05), Color("d86ae0"), Basis.IDENTITY, _glow)
		for x in range(-15, 16, 5): _box(Vector3(x, 0.62, 0.22), Vector3(0.36, 1.26, 0.36), Color("3b4150")))
	_tower(Vector3(0, -4.6, 0), Vector3(31.2, 70, 31.2), 0.5)
	for side in 4: _box(Basis(Vector3.UP, side * PI / 2) * Vector3(0, -2.45, 15.35), Vector3(31.2, 4.5, 0.5), Color("262a38"), Basis(Vector3.UP, side * PI / 2))
	# houses: low ones close by, tall ones behind
	for ring: Array in [[29.0, 11, -22.0, -5.0, 11.0], [47.0, 13, -12.0, 9.0, 14.0], [78.0, 20, -4.0, 34.0, 19.0], [125.0, 26, 6.0, 62.0, 27.0]]:
		for i in ring[1]:
			var a: float = TAU * (i + _dice.randf_range(-0.2, 0.2)) / ring[1]
			var away: Vector3 = Vector3(sin(a), 0, cos(a)) * ring[0] * _dice.randf_range(0.95, 1.12)
			if absf(away.z - 25.0) < 11.0 and ring[0] < 50.0: continue # the train runs there
			var size: Vector3 = Vector3(ring[4] * _dice.randf_range(0.7, 1.1), 90, ring[4] * _dice.randf_range(0.7, 1.1))
			if maxf(absf(away.x) - size.x / 2.0, absf(away.z) - size.z / 2.0) < 18.0: continue
			var top: float = _dice.randf_range(ring[2], ring[3])
			_tower(Vector3(away.x, top, away.z), size, _dice.randf())
			_box(Vector3(away.x + _dice.randf_range(-2, 2), top + 0.8, away.z), Vector3(3, 1.6, 2.4), Color("2b2c3c"))
			if ring[0] > 70.0 and i % 3 == 0:
				_box(Vector3(away.x, top + 5, away.z), Vector3(0.25, 10, 0.25), Color("262838")); _box(Vector3(away.x, top + 10, away.z), Vector3(0.7, 0.7, 0.7), Color("e05080"), Basis.IDENTITY, _glow)
	# signs: strokes of light, no letters
	for s: Array in [[Vector3(-24, 4.5, 58), 0.2, "c65ad0"], [Vector3(30, 5.5, 62), -0.3, "4fb7c9"], [Vector3(-60, 6, -8), 1.5, "4fb7c9"], [Vector3(58, 5, -14), -1.5, "c65ad0"], [Vector3(10, 6, -62), PI, "d9834a"]]:
		var turned := Basis(Vector3.UP, s[1] + PI)
		_box(s[0], Vector3(9, 6.4, 0.5), Color("191628"), turned)
		for k in 5:
			_box(s[0] + turned * Vector3(_dice.randf_range(-3, 3), 2.2 - k * 1.1, 0.35), Vector3(_dice.randf_range(1.2, 6), 0.42, 0.1), Color(s[2]), turned, _glow)
		for x in [-4.3, 4.3]: _box(s[0] + turned * Vector3(x, 0, 0.3), Vector3(0.16, 6.2, 0.1), Color(s[2]).darkened(0.35), turned, _glow)
	# the elevated railway
	_box(Vector3(0, -0.9, 25.5), Vector3(280, 0.7, 3.6), Color("333749"))
	for x in range(-135, 136, 18): _box(Vector3(x, -31, 25.5), Vector3(1.6, 60, 1.6), Color("272a3a")); _box(Vector3(x, -1.8, 25.5), Vector3(2.4, 1.2, 4.4), Color("2f3344"))
	_commit()
	_train = Node3D.new(); add_child(_train); _into = _train; _begin()
	for c in 5:
		_box(Vector3(c * 13.4, 1.15, 25.5), Vector3(12.9, 2.9, 2.9), Color("4c5268")); _box(Vector3(c * 13.4, 2.75, 25.5), Vector3(12.4, 0.3, 2.2), Color("333848"))
		for w in 8: _box(Vector3(c * 13.4 - 5.4 + w * 1.55, 1.6, 25.5), Vector3(1.1, 0.95, 2.96), Color("e8c98a") if (c * 3 + w) % 5 else Color("6b5f58"), Basis.IDENTITY, _glow)
		_box(Vector3(c * 13.4, 0.35, 25.5), Vector3(12.9, 0.12, 2.98), Color("b45cc0"), Basis.IDENTITY, _glow)
	_commit(); _into = self; _begin()


func _foundry(h: float) -> void:
	_light(Color("ece6e0"), 1.0, Vector3(-60, 30, 0), Color("8f8a88"), 0.70, Color("24110a"), 0.010)
	_sky(Color("3a1208"), Color("1d0a07"), Color("0b0605"), 0.0)
	_ground(h, 1.6)
	_plane(Vector3(0, -3.4, 0), Vector2(31, 31), _paint(MOLTEN, {"bright": 1.0}))
	_plane(Vector3(0, -11, 0), Vector2(240, 240), _paint(MOLTEN, {"bright": 0.95}))
	_walls(h, func(_i: int) -> void:
		_box(Vector3(0, WALL + 0.09, 0.18), Vector3(30.8, 0.18, 0.5), Color("5d5046"))
		for x in range(-15, 16, 5):
			_box(Vector3(x, 0.75, 0.30), Vector3(0.7, 1.5, 0.6), Color("4a3f38")); _box(Vector3(x, 1.56, 0.30), Vector3(0.86, 0.14, 0.76), Color("6e5f52")))
	_box(Vector3(0, -2.2, 0), Vector3(31.6, 0.1, 31.6), Color("0f0a09")) if false else null
	for side in 4:
		var t := Basis(Vector3.UP, side * PI / 2)
		_box(t * Vector3(0, -3.0, 15.5), Vector3(31.8, 5.6, 0.8), Color("3a302b"), t); _box(t * Vector3(0, -1.0, 16.0), Vector3(32.4, 0.5, 0.5), Color("5a4c42"), t)
		for x in [-11.0, 0.0, 11.0]: _box(t * Vector3(x, -12, 16.2), Vector3(2.0, 22, 2.0), Color("2f2723"), t)
		# columns and beams of the hall
		for x in range(-40, 41, 16):
			_box(t * Vector3(x, 4, 34), Vector3(3.2, 40, 3.2), Color("352b27"), t); _box(t * Vector3(x, -1.5, 33.6), Vector3(4.2, 1.0, 4.0), Color("4d4038"), t); _box(t * Vector3(x, 3.4, 33.6), Vector3(3.9, 0.6, 3.7), Color("4d4038"), t)
		_box(t * Vector3(0, 0.6, 31.6), Vector3(90, 0.35, 1.8), Color("453a34"), t); _box(t * Vector3(0, 1.6, 30.8), Vector3(90, 0.12, 0.12), Color("6a5a4e"), t)
		_box(t * Vector3(0, 6.5, 62), Vector3(140, 60, 2), Color("1f1613"), t)
		for x in range(-54, 55, 12): # furnace mouths in the far wall
			_box(t * Vector3(x, 1.0, 60.8), Vector3(6.4, 7.4, 0.6), Color("3b2f29"), t); _box(t * Vector3(x, 0.6, 60.4), Vector3(4.6, 5.2, 0.4), Color("a83a10") if (x + side) % 24 else Color("e0701c"), t, _glow)
			_box(t * Vector3(x, -0.9, 60.1), Vector3(4.6, 1.5, 0.3), Color("ffb050"), t, _glow)
			for b in [-1.5, 0.0, 1.5]: _box(t * Vector3(x + b, 0.6, 60.0), Vector3(0.3, 5.4, 0.3), Color("241a16"), t)
		# a ladle that pours
		var c := Vector3(-13.0 if side % 2 else 11.0, 0, 27.0)
		_post(t * (c + Vector3(0, 1.0, 0)), 2.1, 2.9, 4.4, 10, Color("51443b")); _post(t * (c + Vector3(0, 4.9, 0)), 3.1, 3.1, 0.5, 10, Color("6c5b4e")); _post(t * (c + Vector3(0, 2.6, 0)), 2.62, 2.7, 0.35, 10, Color("6c5b4e"))
		_box(t * (c + Vector3(0, -4.6, -2.6)), Vector3(0.75, 13, 0.4), Color("ffa53c"), t, _glow); _box(t * (c + Vector3(0, -4.6, -2.65)), Vector3(0.32, 13, 0.4), Color("ffe2a0"), t, _glow); _box(t * (c + Vector3(0, 1.9, -2.4)), Vector3(1.3, 0.5, 1.2), Color("6c5b4e"), t)
		for x in [-2.6, 2.6]: _box(t * (c + Vector3(x, 15, 0)), Vector3(0.22, 22, 0.22), Color("4a3f38"), t)
		for k in 3: _pipe(t * Vector3(-46, -3.4 - k * 1.5, 24 + k), t * Vector3(46, -3.4 - k * 1.5, 24 + k), 0.5, [Color("4a3a30"), Color("5b3322"), Color("3c332e")][k])


func _temple(h: float) -> void:
	_light(Color("cfe6e2"), 1.05, Vector3(-50, 40, 0), Color("7f9c98"), 0.64, Color("143038"), 0.009)
	_sky(Color("18424a"), Color("15343f"), Color("081620"), 0.5, Vector3(-0.42, 0.17, -0.90), 0.15, Color("dfeee2"), Color("22505a"), 0.6)
	_ground(h, 1.0)
	_walls(h, func(i: int) -> void:
		for x in range(-15, 16, 1): # coping stones, some gone
			if _dice.randf() < 0.86: _box(Vector3(x + 0.0, WALL + 0.10, 0.22), Vector3(0.94, _dice.randf_range(0.16, 0.24), 0.62), Color("66746c").darkened(_dice.randf() * 0.25), Basis(Vector3.UP, _dice.randf_range(-0.04, 0.04)))
		for x in [-15.0, -5.0, 5.0]:
			_box(Vector3(x, 0.9, 0.42), Vector3(1.0, 1.8, 1.0), Color("56645d")); _box(Vector3(x, 1.88, 0.42), Vector3(1.24, 0.18, 1.24), Color("73827a"))
			_box(Vector3(x, 2.16, 0.42), Vector3(0.44, 0.42, 0.44), Color("bff0b0"), Basis.IDENTITY, _glow); _box(Vector3(x, 2.46, 0.42), Vector3(0.96, 0.16, 0.96), Color("56645d"))
			for p in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: _box(Vector3(x + p.x * 0.29, 2.16, 0.42 + p.y * 0.29), Vector3(0.09, 0.42, 0.09), Color("3c4842")))
	# steps down into the mist
	for k in 5: _box(Vector3(0, -1.6 - k * 1.7, 0), Vector3(33.5 + k * 5, 2.2 if k == 0 else 1.7, 33.5 + k * 5), Color("34423d").lerp(Color("24403a"), k / 4.0))
	_plane(Vector3(0, -9, 0), Vector2(400, 400), _paint(MIST, {"color": Color("2b5d63"), "thick": 1.0, "hole": 10.0}))
	for y in [-4.5, -2.2, 0.6]: _plane(Vector3(0, y, 0), Vector2(260, 260), _paint(MIST, {"color": Color("4a8a8c"), "thick": 0.42, "hole": 17.0 + (y + 4.5) * 2.0}))
	# old trees
	for i in 30:
		var a := TAU * i / 30.0 + _dice.randf_range(-0.09, 0.09); var d := _dice.randf_range(29, 40) if i % 2 else _dice.randf_range(48, 85)
		if absf(angle_difference(a, 3.58)) < 0.24 or absf(angle_difference(a, 3.88)) < 0.5 or absf(fmod(a + PI / 4 + 0.13, PI / 2)) < 0.26: continue # keep the moon and the guardians free
		_tree(Vector3(sin(a) * d, -9, cos(a) * d), _dice.randf_range(1.1, 2.0) * (1.0 if d < 45 else 1.5))
	for i in 4: _guardian(PI / 4 + i * PI / 2)
	for i in 34: # far hills
		var a := TAU * i / 34.0; _post(Vector3(sin(a) * 210, -30, cos(a) * 210), 34, 0.5, _dice.randf_range(40, 78), 5, Color("1b4650"))


func _orbit(h: float) -> void:
	_light(Color("f4eee4"), 1.0, Vector3(-55, 38, 0), Color("86828e"), 0.62, Color("0a0a14"), 0.0)
	_sky(Color("0d0a1a"), Color("0a0913"), Color("07070d"), 1.0, Vector3(-0.8, 0.12, 0.5), 0.035, Color("b8b0a4"), Color("1c1433"), 0.8)
	_ground(h, 1.0)
	_pane(h, Color(0.03, 0.03, 0.05, 0.36), Color("a8a0b0"))
	var ball := SphereMesh.new(); ball.radius = 150; ball.height = 300; ball.radial_segments = 96; ball.rings = 48
	_mesh(ball, _paint(PLANET, {}), Transform3D(Basis.IDENTITY, Vector3(168, -128, 330)))
	_walls(h, func(_i: int) -> void:
		_box(Vector3(0, WALL + 0.06, 0.16), Vector3(30.6, 0.12, 0.44), Color("a59c8e"))
		for x in range(-15, 16, 5): _rib(Vector3(x, 0, 0.3), 2.0, 0.34, 0.9))
	# the ring the arena hangs in, with the lit rows of the spectators
	for i in 48:
		var a := TAU * i / 48.0; var t := Basis(Vector3.UP, a); var at := t * Vector3(0, -4.5, 44)
		_box(at + Vector3.UP * -4.5, Vector3(6.15, 5.0, 5.0), Color("6d675e") if i % 4 else Color("8c8478"), t); _box(at + Vector3.UP * -1.8, Vector3(6.25, 0.5, 6.2), Color("8d8474"), t); _box(at + Vector3.UP * -7.2, Vector3(6.0, 0.6, 3.6), Color("4a463f"), t)
		for row in 3: # windows
			for w in 6:
				if _dice.randf() < 0.72: _box(t * Vector3(-2.3 + w * 0.9, 0, 41.44) + Vector3.UP * (-7.7 - row * 1.2), Vector3(0.5, 0.42, 0.1), [Color("c9b6f2"), Color("8f78d0"), Color("e6d7b8")][_dice.randi() % 3], t, _glow)
	for i in 8: # arms that hold it, and pale horns
		var a := TAU * (i + 0.5) / 8.0; var t := Basis(Vector3.UP, a)
		_pipe(t * Vector3(0, -2.4, 19), t * Vector3(0, -9.0, 42), 0.7, Color("7a7368")); _pipe(t * Vector3(0, -2.4, 19), t * Vector3(0, -9, 8), 0.9, Color("57524a"))
		_horn(t, 45.0, 26.0)
	for side in 4:
		var t := Basis(Vector3.UP, side * PI / 2); _box(t * Vector3(0, -0.9, 15.4), Vector3(31.4, 1.7, 0.7), Color("6d675e"), t); _box(t * Vector3(0, -0.6, 15.8), Vector3(31.0, 0.12, 0.1), Color("9a78d8"), t, _glow)
	_post(Vector3(0, -16, 0), 0.6, 5.0, 13.5, 12, Color("3b3945")); _post(Vector3(0, -30, 0), 0.3, 0.6, 14, 8, Color("8c8478"))
	for i in 24: # floating stones of the planet's ring
		var at := Vector3(_dice.randf_range(-160, 160), _dice.randf_range(-46, 2), _dice.randf_range(90, 230)); _post(at, _dice.randf_range(0.6, 2.4), 0.4, _dice.randf_range(1.5, 4), 6, Color("5a5560"), Basis(Vector3(1, 0.4, 0.2).normalized(), _dice.randf() * TAU))


# ---------------------------------------------------------------- parts

func _tree(at: Vector3, r: float) -> void:
	var c := Color("24332d").lerp(Color("2c4138"), _dice.randf())
	_post(at, r * 1.9, r * 1.15, 6, 8, c); _post(at + Vector3.UP * 6, r * 1.15, r * 0.95, 12, 8, c.lightened(0.04)); _post(at + Vector3.UP * 18, r * 0.95, r * 0.7, 14, 8, c)
	for k in 6: # roots and boughs
		var a := TAU * k / 6.0 + _dice.randf(); var w := Vector3(sin(a), 0, cos(a))
		_pipe(at + Vector3.UP * 5 + w * r * 0.7, at + w * r * 3.6, r * 0.38, c); _pipe(at + Vector3.UP * (14 + k) , at + Vector3.UP * (20 + k * 1.3) + w * r * 5, r * 0.26, c)
		for b in 3:
			var c2 := at + Vector3.UP * (17.5 + k * 1.3 + b * r * 0.7) + w * r * (3.4 + b * 1.5) + Vector3(_dice.randf_range(-1, 1), 0, _dice.randf_range(-1, 1)) * r; _post(c2, r * 1.5, r * 0.8, r * 0.9, 9, Color("1b3a30").lerp(Color("2a5240"), _dice.randf()))


## A great seated beast of stone, somewhere between lion and wolf, with a slit of light for each eye.
func _guardian(a: float) -> void:
	var t := Basis(Vector3.UP, a + PI); var o := Vector3(sin(a), 0, cos(a)) * 30 + Vector3.UP * -5.0; var c := Color("55635c"); var sq := Basis(Vector3.UP, PI / 4)
	var p := func(x: float, y: float, z: float) -> Vector3: return o + t * Vector3(x, y, z)
	var cut := func(at: Vector3, r0: float, r1: float, tall: float, n: int, col: Color, lean: Basis) -> void: _post(at, r0, r1, tall, n, col, t * lean * (sq if n == 4 else Basis.IDENTITY))
	_box(p.call(0, -1.0, 0), Vector3(7.4, 2.6, 8.4), Color("3a4742"), t); _box(p.call(0, 0.5, 0), Vector3(6.6, 0.5, 7.6), Color("5f6f66"), t)
	cut.call(p.call(0, 0.7, -1.2), 3.6, 2.2, 4.0, 8, c.darkened(0.15), Basis(Vector3.RIGHT, 0.10)) # back
	cut.call(p.call(0, 1.6, 0.6), 2.0, 2.7, 4.6, 6, c, Basis(Vector3.RIGHT, 0.06)) # chest
	for x: float in [-1.0, 1.0]:
		cut.call(p.call(x * 1.25, 0.7, 2.3), 0.72, 0.95, 4.2, 6, c.lightened(0.05), Basis(Vector3.RIGHT, -0.12)); _box(p.call(x * 1.25, 1.0, 2.9), Vector3(1.25, 0.6, 1.7), c.lightened(0.10), t)
		cut.call(p.call(x * 2.2, 0.7, -0.5), 1.5, 0.9, 2.7, 7, c.darkened(0.06), Basis.IDENTITY)
		for k in 4: # the mane, slab on slab
			_box(p.call(x * (1.75 - k * 0.12), 5.0 + k * 1.05, 0.55 - k * 0.28), Vector3(1.1, 1.7, 2.3), c.darkened(0.10 + 0.05 * (k % 2)), t * Basis(Vector3.BACK, x * (0.42 - k * 0.22)))
		cut.call(p.call(x * 1.12, 8.75, 0.35), 0.62, 0.0, 1.15, 4, c.lightened(0.02), Basis(Vector3.BACK, -x * 0.42)) # ears, short and pointed
		_box(p.call(x * 0.66, 8.36, 2.26), Vector3(1.05, 0.30, 0.55), c.lightened(0.08), t * Basis(Vector3.BACK, x * 0.36)) # brow
		_box(p.call(x * 0.64, 8.04, 2.30), Vector3(0.62, 0.13, 0.12), Color("a8dc98"), t * Basis(Vector3.BACK, x * 0.36), _glow)
		_box(p.call(x * 0.36, 6.62, 3.42), Vector3(0.16, 0.50, 0.16), c.lightened(0.28), t) # fangs
	_box(p.call(0, 7.85, 0.8), Vector3(2.6, 2.3, 2.7), c.lightened(0.03), t); _box(p.call(0, 7.35, 2.75), Vector3(1.25, 0.85, 1.7), c.lightened(0.10), t * Basis(Vector3.RIGHT, 0.14)); _box(p.call(0, 7.55, 3.58), Vector3(0.62, 0.32, 0.14), Color("202a26"), t)
	_box(p.call(0, 6.45, 2.45), Vector3(1.05, 0.42, 1.5), c.darkened(0.08), t * Basis(Vector3.RIGHT, 0.22)); _box(p.call(0, 6.85, 2.3), Vector3(0.95, 0.5, 1.4), Color("141b18"), t)


## A pale rib that bends outwards.
func _rib(at: Vector3, tall: float, wide: float, lean: float) -> void:
	var from := at
	for k in 5:
		var f := (k + 1) / 5.0; var to := at + Vector3(0, tall * f, lean * f * f); _pipe(from, to, wide * (0.62 - 0.42 * f), Color("a59c8e").darkened(0.08 * (4 - k))); from = to


func _horn(t: Basis, away: float, tall: float) -> void:
	var from := t * Vector3(0, -7, away)
	for k in 9:
		var f := (k + 1) / 9.0; var to := t * Vector3(0, -7 + tall * f, away + 7.0 * sin(f * 2.6) - 6.0 * f * f); _pipe(from, to, 1.9 * (1.05 - f), Color("a59c8e").darkened(0.3 - 0.03 * k)); from = to


func _walls(h: float, dress: Callable) -> void:
	var before := _into
	_commit()
	for i in 4:
		var side := Node3D.new(); add_child(side); side.basis = Basis(Vector3.UP, i * PI / 2); side.position = side.basis * Vector3(0, 0, h); _sides.append(side)
		_into = side; _begin()
		var q := QuadMesh.new(); q.size = Vector2(h * 2, WALL); var paint := _paint(FLOOR.replace("repeat_disable", "repeat_enable").replace("UV)", "UV * vec2(6.0, 1.0))"), {"glow": 1.3}); paint.set_shader_parameter("paint", _picture(look + "_wall"))
		_mesh(q, paint, Transform3D(Basis(Vector3.UP, PI), Vector3(0, WALL / 2, 0)))
		dress.call(i); _commit()
	_into = before; _begin()


func _light(sun: Color, energy: float, turned: Vector3, all_round: Color, much: float, fog: Color, dense: float) -> void:
	var s: DirectionalLight3D = get_node("../Sun"); s.light_color = sun; s.light_energy = energy; s.rotation_degrees = turned
	var e: Environment = get_node("../Environment").environment; e.ambient_light_color = all_round; e.ambient_light_energy = much; e.background_color = fog
	e.fog_enabled = dense > 0.0; e.fog_light_color = fog; e.fog_density = dense; e.fog_sky_affect = 0.0; e.fog_light_energy = 1.0


func _sky(low: Color, mid: Color, high: Color, stars := 0.0, moon_way := Vector3.DOWN, moon := 0.0, moon_color := Color.WHITE, cloud := Color.BLACK, clouds := 0.0) -> void:
	var ball := SphereMesh.new(); ball.radius = 1500; ball.height = 3000
	var node := _mesh(ball, _paint(SKY, {"low": low, "mid": mid, "high": high, "stars": stars, "moon_way": moon_way, "moon": moon, "moon_color": moon_color, "cloud": cloud, "clouds": clouds}), Transform3D.IDENTITY)
	node.material_override.render_priority = -100


func _ground(h: float, glow: float) -> void:
	var paint := _paint(FLOOR, {"glow": glow}); paint.set_shader_parameter("paint", _picture(look + "_floor")); _plane(Vector3.ZERO, Vector2(h, h) * 2, paint)


func _pane(h: float, tint: Color, shine: Color) -> void:
	_plane(Vector3(0, -0.04, 0), Vector2(h, h) * 1.98, _paint(GLASS, {"tint": tint, "shine": shine}))


func _picture(name: String) -> ImageTexture:
	var i := Image.load_from_file(art.path_join(name + ".png")); i.generate_mipmaps(); return ImageTexture.create_from_image(i)


func _paint(code: String, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = Shader.new(); m.shader.code = code
	for k: String in values: m.set_shader_parameter(k, values[k])
	return m


func _plane(at: Vector3, size: Vector2, paint: Material) -> void:
	var p := PlaneMesh.new(); p.size = size; _mesh(p, paint, Transform3D(Basis.IDENTITY, at))


func _mesh(mesh: Mesh, paint: Material, where: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new(); node.mesh = mesh; node.material_override = paint; node.transform = where; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _into.add_child(node); return node


func _begin() -> void:
	_solid = SurfaceTool.new(); _solid.begin(Mesh.PRIMITIVE_TRIANGLES); _glow = SurfaceTool.new(); _glow.begin(Mesh.PRIMITIVE_TRIANGLES)


func _commit() -> void:
	for lit in [true, false]:
		var mesh := (_solid if lit else _glow).commit()
		if mesh.get_surface_count():
			var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = 1.0; m.metallic_specular = 0.0
			if not lit: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_mesh(mesh, m, Transform3D.IDENTITY)
	_begin()


func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	st.set_color(color); st.set_normal((c - a).cross(b - a).normalized())
	for p in [a, b, c, a, c, d]: st.add_vertex(p)


func _box(at: Vector3, size: Vector3, color: Color, t := Basis.IDENTITY, st: SurfaceTool = null) -> void:
	st = _solid if st == null else st
	var c := func(x: int, y: int, z: int) -> Vector3: return at + t * (size * 0.5 * Vector3(x, y, z))
	_face(st, c.call(-1, 1, -1), c.call(1, 1, -1), c.call(1, 1, 1), c.call(-1, 1, 1), color); _face(st, c.call(-1, -1, 1), c.call(1, -1, 1), c.call(1, -1, -1), c.call(-1, -1, -1), color)
	_face(st, c.call(-1, 1, 1), c.call(1, 1, 1), c.call(1, -1, 1), c.call(-1, -1, 1), color); _face(st, c.call(1, 1, -1), c.call(-1, 1, -1), c.call(-1, -1, -1), c.call(1, -1, -1), color)
	_face(st, c.call(1, 1, 1), c.call(1, 1, -1), c.call(1, -1, -1), c.call(1, -1, 1), color); _face(st, c.call(-1, 1, -1), c.call(-1, 1, 1), c.call(-1, -1, 1), c.call(-1, -1, -1), color)


func _post(at: Vector3, r0: float, r1: float, tall: float, n: int, color: Color, t := Basis.IDENTITY) -> void:
	var p := func(i: int, r: float, y: float) -> Vector3: return at + t * Vector3(sin(TAU * i / n) * r, y, cos(TAU * i / n) * r)
	for i in n:
		_face(_solid, p.call(i, r1, tall), p.call(i + 1, r1, tall), p.call(i + 1, r0, 0), p.call(i, r0, 0), color)
		_face(_solid, at + t * Vector3(0, tall, 0), at + t * Vector3(0, tall, 0), p.call(i + 1, r1, tall), p.call(i, r1, tall), color.lightened(0.08)) if false else _cap(at + t * Vector3(0, tall, 0), p.call(i, r1, tall), p.call(i + 1, r1, tall), color.lightened(0.08))


func _cap(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_solid.set_color(color); _solid.set_normal((c - a).cross(b - a).normalized() * -1.0)
	for p in [a, c, b]: _solid.add_vertex(p)


func _pipe(from: Vector3, to: Vector3, r: float, color: Color) -> void:
	var up := (to - from).normalized(); var side := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized(); _post(from, r, r, from.distance_to(to), 7, color, Basis(side, up, side.cross(up)))


## A house with lit windows: `at` is the middle of its roof.
func _tower(at: Vector3, size: Vector3, seed_: float) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var t := Basis(Vector3.UP, i * PI / 2); var w := size.x if i % 2 == 0 else size.z; var d := (size.z if i % 2 == 0 else size.x) / 2
		st.set_normal(t * Vector3.BACK); st.set_color(Color(seed_, 0, 0, 1))
		for p: Vector2 in [Vector2(-w / 2, 0), Vector2(w / 2, 0), Vector2(w / 2, -size.y), Vector2(-w / 2, 0), Vector2(w / 2, -size.y), Vector2(-w / 2, -size.y)]:
			st.set_uv(Vector2(p.x + w / 2, -p.y) + Vector2(i * 37, 0)); st.add_vertex(t * Vector3(p.x, p.y, d))
	st.set_normal(Vector3.UP); st.set_color(Color(seed_, 0, 0, 0)); st.set_uv(Vector2.ZERO)
	for p: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]: st.add_vertex(Vector3(p.x * size.x / 2, 0, p.y * size.z / 2))
	_mesh(st.commit(), _paint(TOWER, {"body": Color("20223a").lerp(Color("2c2440"), seed_), "warm": Color("d9a566"), "cold": Color("7f8fd8"), "share": 0.34, "bright": 0.75}), Transform3D(Basis.IDENTITY, at))
