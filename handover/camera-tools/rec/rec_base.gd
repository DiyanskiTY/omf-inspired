extends SceneTree
# plays a scripted fight in the real rules and writes every tick to a file
var h
var log := []
var fr
var SIDE := 1.0
func yaw_to(a, b): return atan2(b.position.x - a.position.x, b.position.z - a.position.z)
func way(a, b): return Vector2(b.position.x - a.position.x, b.position.z - a.position.z)
func step(d: Vector2, b := 0, b2 := 0, d2 := Vector2.ZERO) -> void:
	h.set_input(0, d, yaw_to(fr[0], fr[1]), b)
	h.set_input(1, d2, yaw_to(fr[1], fr[0]), b2)
	h.tick()
	fr = h.fighters()
	var row := {"f": [], "p": [], "e": []}
	for f in fr:
		row.f.append({"pos": [f.position.x, f.position.y, f.position.z], "vel": [f.velocity.x, f.velocity.y, f.velocity.z], "facing": f.facing, "grounded": f.grounded, "state": f.state, "ticks": f.ticks, "move": f.move, "frame": f.frame, "frozen": f.frozen, "hp": f.health, "ar": f.armor, "st": f.stamina, "cd": Array(f.cooldowns), "ch": f.combo_hits, "cdmg": f.combo_damage})
	for p in h.projectiles():
		row.p.append([p.position.x, p.position.y, p.position.z, p.velocity.x, p.velocity.y, p.velocity.z, p.radius])
	for e in h.take_events():
		row.e.append([e.kind, e.get("move", e.get("note", "")), e.get("attacker", e.get("slot", -1)), e.position.x, e.position.y, e.position.z, e.get("damage", 0), e.get("heavy", false), e.get("blocked", false)])
	log.append(row)
func press(b: int, name: String, d := Vector2.ZERO, lim := 60) -> bool:
	for i in lim:
		step(d, b if i % 3 == 0 else 0)
		if fr[0].move == name: return true
	print("missed ", name, " state ", fr[0].state, " ", fr[0].move)
	return false
func _initialize() -> void:
	h = ClassDB.instantiate("SimHost")
	print("start:", h.start(ProjectSettings.globalize_path("res://").path_join("../assets"), PackedStringArray(["vex", "striker"])))
	fr = h.fighters()
	var pre := 0
	# walk both to good starting places (not recorded)
	for i in 400:
		var a := Vector2(-4.6 - fr[0].position.x, 6.0 - fr[0].position.z)
		var b := Vector2(1.4 - fr[1].position.x, -1.2 - fr[1].position.z)
		step(a.normalized() if a.length() > 0.2 else Vector2.ZERO, 0, 0, b.normalized() if b.length() > 0.2 else Vector2.ZERO)
	print("at ", fr[0].position, fr[1].position)
	for i in 30: step(Vector2.ZERO)
	log.clear()
	run()
	var f := FileAccess.open("res://fight2.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(log)); f.close()
	quit()
func run() -> void: pass
