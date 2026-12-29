extends "res://rec_base.gd"
func run() -> void:
	for i in 10: step(Vector2.ZERO)
	for i in 14: step(way(fr[0], fr[1]).normalized() if i > 7 else Vector2.ZERO, 0, (1 << 7) if i < 2 else 0)
	while h.projectiles().size() == 0 and log.size() < 60: step(way(fr[0], fr[1]).normalized())
	while h.projectiles().size() > 0 and Vector2(h.projectiles()[0].position.x - fr[0].position.x, h.projectiles()[0].position.z - fr[0].position.z).length() > 3.4:
		step(way(fr[0], fr[1]).normalized())
	var w := way(fr[0], fr[1]).normalized()
	var side := Vector2(w.y, -w.x) * SIDE
	var dd := (w * 0.75 + side * 0.8).normalized()
	press(1 << 5, "v_phase", dd)
	while fr[0].state != "free" and way(fr[0], fr[1]).length() > 1.7: step(dd)
	while way(fr[0], fr[1]).length() > 1.8 and log.size() < 200: step(way(fr[0], fr[1]).normalized())
	press(1, "v_jab"); press(1, "v_elbow"); press(2, "v_knee"); press(1 << 7, "v_blade")
	for i in 200:
		step(Vector2.ZERO)
		if fr[1].state == "get_up": break
	while fr[1].state != "free" or way(fr[0], fr[1]).length() > 1.8:
		step(way(fr[0], fr[1]).normalized() if way(fr[0], fr[1]).length() > 1.8 else Vector2.ZERO)
		if log.size() > 330: break
	press(1, "v_jab"); press(1, "v_elbow"); press(1, "v_kick"); press(2, "v_heel")
	for i in 75: step(Vector2.ZERO)
