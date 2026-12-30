class_name FighterView
extends Node2D
## Draws one fighter from its sim snapshot. The node sits on the ground point,
## so fighters sort by who stands closer; the sprite is lifted by the height.

const RUN_SPEED := 0.8

var sprites: SpriteSet
var body := Sprite2D.new()

var _state := ""
var _state_ticks := 0
var _combo_hits := 0
var _flash := 0
## Direction towards whoever launched this fighter, so it falls away from them.
var _fall_yaw := 0.0


func setup(robot: String) -> void:
	sprites = SpriteSet.load_for(robot)
	body.centered = false
	body.region_enabled = true
	add_child(body)


## Called once per sim tick: advance the clip clock.
func on_tick(f: Dictionary) -> void:
	var state: String = f.state
	if state != _state or f.combo_hits > _combo_hits:
		_state = state
		_state_ticks = 0
	elif not f.frozen:
		_state_ticks += 1
	_combo_hits = f.combo_hits
	_flash = maxi(_flash - 1, 0)


func take_hit(from: Dictionary, me: Dictionary) -> void:
	_flash = 3
	# Drawing only: the sim never turns a fighter for being hit.
	var way := Vector2(from.position.x - me.position.x, from.position.z - me.position.z)
	_fall_yaw = View.yaw_of(way) if way.length() > 0.05 else float(me.facing)


## Called every drawn frame. `fraction` blends the last two ticks.
func show_state(f: Dictionary, fraction: float) -> void:
	var p: Vector3 = f.prev_position.lerp(f.position, fraction)
	position = View.ground(p).round()
	if sprites == null:
		return
	var yaw: float = f.facing
	var ticks := _state_ticks
	var clip := ""
	var flat := Vector2(f.velocity.x, f.velocity.z)
	match f.state:
		"attack":
			clip = "move/" + String(f.move)
			ticks = maxi(int(f.frame) - 1, 0)
		"free":
			if not f.grounded:
				clip = "jump"
			elif flat.length() > RUN_SPEED:
				clip = "run"
				# Walking backwards: same steps, played in reverse.
				if flat.dot(Vector2(sin(yaw), cos(yaw))) < -0.3 * flat.length():
					ticks = -ticks
			else:
				clip = "idle"
		"dodge", "floor_roll":
			clip = "dodge"
			if flat.length() > 0.1:
				yaw = View.yaw_of(flat)
		"launched", "knockdown", "get_up", "knocked_out":
			clip = "knockdown" if f.state == "knocked_out" else String(f.state)
			yaw = _fall_yaw
		_:
			clip = f.state
	if not sprites.has(clip):
		clip = "idle"
	var frame := sprites.frame(clip, View.direction_index(yaw), ticks)
	body.texture = sprites.pages[int(frame[0])]
	body.region_rect = Rect2(frame[1], frame[2], frame[3], frame[4])
	var shake := Vector2.ZERO
	if f.frozen and f.state in ["hit_stun", "launched", "guard_broken", "block_stun"]:
		shake.x = 1.0 if Engine.get_process_frames() % 4 < 2 else -1.0
	body.position = (Vector2(frame[5], frame[6]) + shake - Vector2(0.0, View.lift(p.y))).round()
	body.modulate = Color(1.7, 1.6, 1.5) if _flash > 0 else Color.WHITE
