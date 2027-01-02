extends SceneTree
## Checks a match in rounds in the real 3D game: the menu by keys and mouse, winning and losing, watching a teammate
## once you are out, and that practice is as before.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/match_test.gd
## Add  -- --shots=<folder>  (without --headless) to save pictures as it goes. Then the game takes the real mouse:
## keep your hands off it, or clicks go missing and the view turns.

const LIGHT := 1
const ArenaBase := preload("res://scripts/arena_base.gd")
const Loudness := preload("res://scripts/loudness.gd")

var main: Node
var menu: Control
var hud: Control
var shots := ""
var failures := 0
## Not the one of whoever plays on this PC, and another one for each run, or two at once would disturb each other.
var settings_file := "user://settings_of_match_test_%d.cfg" % OS.get_process_id()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	var saved := ConfigFile.new()
	saved.set_value("sound", "fight", 0.5)
	saved.set_value("sound", "voice", "throat")
	saved.save(settings_file)
	Loudness.file = settings_file
	main = load("res://main_3d.tscn").instantiate()
	menu = main.get_node("Hud/MatchMenu")
	hud = main.get_node("Hud/Panel")
	root.add_child(main)
	_run.call_deferred()


func me() -> Dictionary: return main.fighters[0]
func state() -> Dictionary: return main._host.match_state()
func alive(team: int) -> Array: return main.fighters.filter(func(f: Dictionary) -> bool: return f.team == team and f.state != "knocked_out")


func check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func wait(count: int) -> void:
	for i in count:
		await physics_frame


## Waits until `done` says so, at most this many ticks. False: it never did.
func until(done: Callable, ticks := 6000) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return false


## How much the spectators cheer, 0 to 1.
func cheering() -> float:
	var up: Variant = main.get_node("Arena")._crowd.get_shader_parameter("cheer")
	return up if up != null else 0.0


func in_phase(phase: String) -> bool:
	return await until(func() -> bool: return state().phase == phase)


func shot(shot_name: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(shot_name + ".png"))


## Keys of the menu are read by their name, those of the game by their place on the keyboard.
func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait(2)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var there := root.get_final_transform() * at
	var motion := InputEventMouseMotion.new()
	motion.position = there
	motion.global_position = there
	Input.parse_input_event(motion)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = there
		event.global_position = there
		Input.parse_input_event(event)
		await wait(2)


func buttons() -> Array:
	return menu.find_children("*", "Button", true, false)


func button(text: String) -> Button:
	for b: Button in buttons():
		if b.text == text:
			return b
	return null


func says(text: String) -> bool:
	return menu.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == text)


## The same for how a line begins.
func says_in(text: String) -> bool:
	return menu.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with(text))


func fits() -> bool:
	var needs := menu.get_combined_minimum_size()
	return needs.x <= hud.size.x and needs.y <= hud.size.y and menu.size == hud.size


func _run() -> void:
	seed(11) # bots leave things to chance: the same match every time
	await wait(5)
	await _sound_page()
	await _menu_checks()
	await _start_checks()
	await _stage_checks()
	await _win_and_lose()
	await _time_up()
	await _out_checks()
	await _words_checks()
	await _practice_again()
	print("%d failures" % failures)
	quit(1 if failures else 0)


func loud(bus: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus))


## The page "Sound": keys and mouse move the sliders, each move is heard, and the next start of the game remembers it.
func _sound_page() -> void:
	check("the game starts as loud as it was left, and with the same voice", is_equal_approx(loud(&"Fight"), 0.25) and is_equal_approx(loud(&"Master"), 1.0) and Loudness.voice == "throat")
	Loudness.choose("fight", 1.0)
	await click(button("Sound").get_global_rect().get_center())
	var sliders := menu.find_children("*", "HSlider", true, false)
	check("the menu has a page Sound with a slider for everything, the fight, the crowd and the music, which alone is not all the way up",
		says("Everything") and says("Fight") and says("Crowd") and says("Music") and sliders.map(func(s: HSlider) -> float: return s.value) == [100.0, 100.0, 100.0, 70.0] and fits())
	check("and it says whose music it is, as the licence asks", says("Music in Orbit: Demonic Overture by Tom Feldmann (tomfeldmann.itch.io), CC BY 4.0, cut to go round.") and says("Music in Foundry: GIGA METAL by Loyalty Freak Music, cut to go round."))
	check("the first one is chosen", root.gui_get_focus_owner() == sliders[0])
	await shot("0_sound")
	for i in 4:
		await key(KEY_LEFT)
	check("four times left: 80 %%, and quieter at once (%.2f)" % loud(&"Master"), sliders[0].value == 80.0 and says("80%") and is_equal_approx(loud(&"Master"), 0.64))
	await key(KEY_DOWN)
	check("down goes to the next one", root.gui_get_focus_owner() == sliders[1])
	var players := menu.find_children("*", "AudioStreamPlayer", true, false)
	var tries := players.filter(func(p: AudioStreamPlayer) -> bool: return p.bus == &"Fight")
	var cries := players.filter(func(p: AudioStreamPlayer) -> bool: return p.bus == &"Bodies")
	var cheers := players.filter(func(p: AudioStreamPlayer) -> bool: return p.bus == &"Crowd")
	for player: AudioStreamPlayer in tries:
		player.stop()
	await key(KEY_LEFT)
	check("you hear a blow, as loud as it is now", tries.size() == 3 and tries.all(func(p: AudioStreamPlayer) -> bool: return p.playing and p.bus == &"Fight") and is_equal_approx(loud(&"Fight"), 0.9025))
	var bar: Rect2 = sliders[1].get_global_rect()
	await click(bar.position + bar.size * Vector2(0.3, 0.5))
	check("a click on the bar goes there (%d %%)" % sliders[1].value, sliders[1].value >= 20.0 and sliders[1].value <= 40.0 and is_equal_approx(loud(&"Fight"), pow(sliders[1].value / 100.0, 2.0)))
	var chosen: float = sliders[1].value / 100.0
	check("moving a slider no fighter cries out", cries.size() == 2 and not cries.any(func(p: AudioStreamPlayer) -> bool: return p.playing))
	await key(KEY_DOWN)
	for player: AudioStreamPlayer in tries:
		player.stop()
	await key(KEY_LEFT)
	check("the third is for the crowd, and you hear it cheer instead of a blow", root.gui_get_focus_owner() == sliders[2] and is_equal_approx(loud(&"Crowd"), 0.9025) and is_equal_approx(loud(&"Fight"), chosen * chosen)
		and cheers.size() == 1 and cheers[0].playing and not tries.any(func(p: AudioStreamPlayer) -> bool: return p.playing))
	await key(KEY_DOWN)
	cheers[0].stop()
	await key(KEY_RIGHT)
	check("the fourth is for the music, which plays already, so you hear nothing else with it", root.gui_get_focus_owner() == sliders[3] and is_equal_approx(loud(&"Music"), 0.5625) and not cheers[0].playing
		and not tries.any(func(p: AudioStreamPlayer) -> bool: return p.playing) and main.get_node("Sounds").music.get_children().map(func(p: AudioStreamPlayer) -> bool: return p.playing) == [true])
	await key(KEY_DOWN)
	check("below the sliders is the voice, the one from last time", root.gui_get_focus_owner() == button("Voice: Throat"))
	await key(KEY_ENTER)
	check("Enter goes on to the other one, and you hear Striker with it", button("Voice: Machine") != null and Loudness.voice == "machine" and cries[0].playing
		and not cries[1].playing and cries[0].stream.resource_path.ends_with("machine_striker_agony_1.wav"))
	var saved := ConfigFile.new()
	saved.load(settings_file)
	check("it is saved at once (%s)" % saved.get_value("sound", "voice", ""), saved.get_value("sound", "voice", "") == "machine")
	cries[0].finished.emit() # by the clock that would take its time
	check("and Vex after him", cries[1].playing and cries[1].stream.resource_path.ends_with("machine_vex_agony_1.wav"))
	await shot("0_voice")
	await click(button("Voice: Machine").get_global_rect().get_center())
	check("a click goes back to the throat, and it fits on the screen", button("Voice: Throat") != null and Loudness.voice == "throat" and cries[0].stream.resource_path.ends_with("throat_striker_agony_1.wav") and fits())
	await key(KEY_ESCAPE)
	check("Esc goes back to the menu, not to the game", menu.visible and paused and button("Fight") != null and root.gui_get_focus_owner() == button("Fight"))
	for what: String in Loudness.SLIDERS:
		Loudness._set_bus(what, 1.0)
	Loudness.voice = "machine"
	Loudness.remember() # as the next start does
	check("the next start remembers all of it (%.2f, %.2f, %.2f, %s)" % [Loudness.share("everything"), Loudness.share("fight"), Loudness.share("crowd"), Loudness.voice], Loudness.voice == "throat" and is_equal_approx(Loudness.share("crowd"), 0.95) and is_equal_approx(Loudness.share("music"), 0.75) and is_equal_approx(Loudness.share("everything"), 0.8) and is_equal_approx(Loudness.share("fight"), chosen) and is_equal_approx(loud(&"Master"), 0.64))
	await key(KEY_UP)
	await click(button("Sound").get_global_rect().get_center())
	check("and the page shows it", says("80%") and says("%d%%" % roundi(chosen * 100.0)) and button("Voice: Throat") != null)
	for i in 20:
		await key(KEY_LEFT)
	check("all the way down is silence", says("0%") and AudioServer.is_bus_mute(0))
	await click(button("Back").get_global_rect().get_center())
	check("Back does the same as Esc", menu.visible and button("Fight") != null)
	var config := ConfigFile.new()
	config.set_value("sound", "everything", "loud")
	config.set_value("sound", "fight", 7.0)
	config.set_value("sound", "voice", ["opera"])
	config.set_value("sound", "music", [])
	config.set_value("other", "stays", 3)
	config.save(settings_file)
	Loudness.remember()
	check("a file that makes no sense is as the game comes, with the first voice", Loudness.voice == "machine" and is_equal_approx(loud(&"Music"), 0.49) and is_equal_approx(loud(&"Master"), 1.0) and not AudioServer.is_bus_mute(0) and is_equal_approx(loud(&"Fight"), 1.0))
	Loudness.choose("fight", 1.0)
	config.load(settings_file)
	check("and what else stands in it stays", config.get_value("other", "stays", 0) == 3 and config.get_value("sound", "fight", 0.0) == 1.0)
	DirAccess.remove_absolute(settings_file)
	button("Fight").grab_focus()


func _menu_checks() -> void:
	check("the game opens with the menu, and waits", menu.visible and not hud.visible and paused and main.ticks == 0)
	check("Fight is chosen from the start", root.gui_get_focus_owner() == button("Fight"))
	await shot("1_menu")
	await key(KEY_ESCAPE)
	check("Esc goes to practice", not menu.visible and hud.visible and not paused and state().phase == "practice" and main.fighters.size() == 4)
	for code: Key in [KEY_L, KEY_B, KEY_N]: # they must not count in the match that comes
		await key(code)
	check("in practice bars can be locked and skills made ready", me().locked and main.fighters[1].locked and main.instant_cooldowns)
	await key(KEY_M)
	check("M brings the menu back", menu.visible and paused)
	await key(KEY_M)
	check("and closes it", not menu.visible and not paused)
	await key(KEY_M)
	# Up from Fight to the fighters, up again to the sizes, along to 3v3.
	await key(KEY_UP)
	check("arrow keys go from button to button", root.gui_get_focus_owner() != button("Fight"))
	await key(KEY_UP)
	if root.gui_get_focus_owner() == button("Mode: Rounds"): # mode and stage stand side by side
		await key(KEY_RIGHT)
	check("above them is the stage, Orbit at first", root.gui_get_focus_owner() == button("Stage: Orbit") and says_in("37 x 37 m. "))
	for next: Array in [["Stage: Practice Bay", "30 x 30 m. "], ["Stage: Step Yard", "40 x 40 m. "], ["Stage: Random", "Left to chance"], ["Stage: Foundry", "30 x 30 m. "], ["Stage: Orbit", "37 x 37 m. "]]:
		await key(KEY_ENTER)
		check("Enter goes on to \"%s\", and a line says what it is like" % next[0], button(next[0]) != null and says_in(next[1]))
	await key(KEY_UP)
	for i in 8:
		var focus := root.gui_get_focus_owner() as Button
		if focus == null or focus.text == "3v3":
			break
		await key(KEY_RIGHT if focus.text < "3v3" else KEY_LEFT)
	await key(KEY_ENTER)
	check("3v3 by keys: three on each side to choose", menu.per_side == 3 and buttons().filter(func(b: Button) -> bool: return b.text.ends_with("Random")).size() == 6)
	await click(button("You: Random").get_global_rect().get_center())
	check("a click on yourself chooses the next fighter", button("You: Striker") != null)
	await click(button("You: Striker").get_global_rect().get_center())
	check("and the one after", button("You: Vex") != null)
	for per_side in range(1, 6):
		await click(button("%dv%d" % [per_side, per_side]).get_global_rect().get_center())
		await wait(2)
		check("%dv%d fits on the screen (%s)" % [per_side, per_side, menu.get_combined_minimum_size()], fits() and buttons().size() == 11 + per_side * 2)
	await shot("2_menu_5v5")
	check("your choice is still there", button("You: Vex") != null)
	await click(button("3v3").get_global_rect().get_center())
	# The second of your team, then the first and the third of the others. The numbers 2 and 3 are on both sides.
	for place: Array in [["2: Random", 0], ["2: Striker", 0], ["1: Random", 0], ["3: Random", -1], ["3: Striker", -1]]:
		var same: Array = buttons().filter(func(b: Button) -> bool: return b.text == place[0])
		check("there is \"%s\" to click on" % place[0], not same.is_empty())
		if not same.is_empty():
			await click(same[place[1]].get_global_rect().get_center())
	await click(button("Fight").get_global_rect().get_center())


func _start_checks() -> void:
	var who: Array = main.fighters.map(func(f: Dictionary) -> String: return f.robot)
	check("a 3v3 begins, with everybody you chose in their place (%s)" % ", ".join(who), not menu.visible and main.in_match() and who.size() == 6 and who[0] == "vex" and who[1] == "vex" and who[3] == "striker" and who[5] == "vex")
	check("three on your side, three on the other", main.fighters.map(func(f: Dictionary) -> int: return f.team) == [0, 0, 0, 1, 1, 1])
	await until(func() -> bool: return state().phase == "countdown")
	var at: Vector3 = me().position
	var yaw: float = main.camera.yaw
	main.camera.turn(-60.0)
	Input.parse_input_event(_held(KEY_W, true))
	await wait(40)
	await shot("3_countdown")
	check("before Fight you can look round but not walk", state().phase == "countdown" and me().position == at and absf(angle_difference(me().facing, yaw)) > 0.1)
	await in_phase("fight")
	await wait(20)
	Input.parse_input_event(_held(KEY_W, false))
	check("then W walks", me().position.distance_to(at) > 1.0)
	await shot("4_fight")
	check("what is locked in practice is not in a match", main.fighters.all(func(f: Dictionary) -> bool: return not f.locked))
	await key(KEY_Q)
	check("and skills take their time again", me().cooldowns[0] > 0)
	for code: Key in [KEY_5, KEY_L, KEY_B, KEY_N, KEY_F2, KEY_F3, KEY_F8]:
		await key(code)
	check("the practice keys do nothing in a match", main.fighters.size() == 6 and me().robot == "vex" and state().phase == "fight" and me().cooldowns[0] > 0 and main.fighters.all(func(f: Dictionary) -> bool: return not f.locked) and main.my_health_locked and main.bot_health_locked and main.instant_cooldowns and main.bot_mode == "Fight back")
	check("nor is their help on the screen", hud.help.is_empty() and hud.status.is_empty())
	await key(KEY_P)
	check("the move list still opens, for the fighter you play", main.get_node("Hud/MoveList").visible)
	await key(KEY_P)


## The stage chosen in the menu is the one you get, for matches and practice, and nothing of the last one stays.
func _stage_checks() -> void:
	var files: Array = Array(DirAccess.get_files_at(main._assets().path_join("arenas"))).map(func(f: String) -> String: return f.get_basename())
	files.sort()
	check("every stage there is a file for can be chosen (%s)" % ", ".join(files), files == menu.arenas.map(func(a: Dictionary) -> String: return a.id) and files.size() >= 2)
	var light := func() -> Array: return [main.get_node("Environment").environment.background_color, main.get_node("Environment").environment.ambient_light_color, main.get_node("Environment").environment.ambient_light_energy, main.get_node("Sun").light_color]
	var is_in := func(id: String, half: float, walls: int, look: String) -> bool:
		var drawn: Array = main.get_children().filter(func(n: Node) -> bool: return n is ArenaBase)
		return main.arena == id and main._host.arena_half_extents() == Vector2(half, half) and main._host.arena_walls().size() == walls \
			and drawn.size() == 1 and drawn[0] == main.get_node("Arena") and drawn[0].get_script().resource_path.ends_with(look) and drawn[0]._half == Vector2(half, half) and drawn[0]._walls.size() == walls
	var orbit := func() -> bool: return is_in.call("orbit", 18.5, 8, "orbit_arena.gd")
	var bay := func() -> bool: return is_in.call("practice_bay", 15.0, 4, "grey_arena.gd")
	var yard := func() -> bool: return is_in.call("step_yard", 20.0, 4, "grey_arena.gd") and main.get_node("Arena").has_levels()
	var foundry := func() -> bool: return is_in.call("foundry", 15.0, 24, "foundry_arena.gd") and main.get_node("Arena").has_levels()
	var orbit_light: Array = light.call()
	check("a match with Orbit chosen is in Orbit", orbit.call())

	await key(KEY_M)
	await click(button("2v2").get_global_rect().get_center())
	await click(button("Stage: Orbit").get_global_rect().get_center())
	await click(button("Fight").get_global_rect().get_center())
	await wait(3)
	var apart: float = main.fighters[2].position.z - main.fighters[0].position.z
	check("with Practice Bay chosen it is there, drawn as it is (%.0f m apart)" % apart, bay.call() and main.in_match() and main.fighters.size() == 4 and absf(apart - 22.0) < 0.1)
	check("in a light of its own", range(4).all(func(k: int) -> bool: return light.call()[k] != orbit_light[k] or k == 2))
	await in_phase("fight")
	await wait(60)
	await shot("4b_practice_bay")

	await key(KEY_M)
	check("the menu remembers the stage", button("Stage: Practice Bay") != null)
	await click(button("Practice").get_global_rect().get_center())
	await wait(3)
	check("practice is there too", bay.call() and not main.in_match())
	check("nothing in its floor shocks, and the line below says so", "Floor hazards none" in hud.status)
	await key(KEY_K)
	check("so K does nothing there", not main.floor_hazards and "Floor hazards none" in hud.status)
	for code: Key in [KEY_9, KEY_F8, KEY_F3]:
		await key(code)
		check("%s stays in this stage" % OS.get_keycode_string(code), bay.call())
	await key(KEY_F8)
	main.set_bot_mode("Stand")
	await key(KEY_F3)
	var places: Array = main.fighters.map(func(f: Dictionary) -> Vector3: return f.position)
	var room := INF
	for a in places.size():
		for b in a:
			room = minf(room, places[a].distance_to(places[b]))
	check("nine bots start with room around everybody (%.1f m)" % room, places.size() == 10 and room > 2.5)
	main.set_bot_mode("Fight back")
	main.set_bot_count(3)

	await key(KEY_M)
	await click(button("Stage: Practice Bay").get_global_rect().get_center())
	await click(button("Practice").get_global_rect().get_center())
	await wait(3)
	check("Step Yard comes with its levels", yard.call() and not main.in_match() and main.camera.floor_at.is_valid())
	await key(KEY_M)
	await click(button("Stage: Step Yard").get_global_rect().get_center())
	var seen := {}
	menu.per_side = 1
	for k in 24: # Random: the button for another match goes on to any of them
		menu.open_result("", "")
		await wait(1)
		await click(button("Again").get_global_rect().get_center())
		seen[main.arena] = seen.get(main.arena, 0) + 1
		if not (orbit.call() or bay.call() or yard.call() or foundry.call()):
			seen["wrong"] = 1
	check("Random brings every stage (%s)" % seen, seen.size() == files.size() and files.all(func(id: String) -> bool: return seen.has(id)))
	await key(KEY_M)
	await click(button("Stage: Random").get_global_rect().get_center())
	await click(button("Practice").get_global_rect().get_center())
	await wait(3)
	check("after Random comes the Foundry, with its pit, its own light and a fire to switch on", foundry.call() and main.camera.floor_at.is_valid() and light.call()[0] != orbit_light[0] and "Floor hazards off" in hud.status)
	await key(KEY_M)
	await click(button("Stage: Foundry").get_global_rect().get_center())
	await click(button("Practice").get_global_rect().get_center())
	await wait(3)
	check("back in Orbit everything is as it was, flat, its light too", orbit.call() and not main.camera.floor_at.is_valid() and main._views.all(func(v: Node) -> bool: return v.ground == null) and not main.in_match() and light.call() == orbit_light and "Floor hazards off" in hud.status)


func _held(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	return event


## Runs at the enemy and never stops pressing L.
func _attack(tick: int) -> Array:
	var foe: Dictionary = main.fighters[1]
	var way := Vector2(foe.position.x - me().position.x, foe.position.z - me().position.z)
	return [way.normalized() if way.length() > 1.4 else Vector2.ZERO, atan2(way.x, way.y), LIGHT if tick % 4 == 0 else 0]


## Walks into the closest enemy and does nothing else.
func _walk_in(_tick: int) -> Array:
	var foes := alive(1)
	foes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.position.distance_to(me().position) < b.position.distance_to(me().position))
	var way := Vector2.ZERO if foes.is_empty() else Vector2(foes[0].position.x - me().position.x, foes[0].position.z - me().position.z)
	return [way.limit_length(), 0.0, 0]


func _nothing(_tick: int) -> Array:
	return [Vector2.ZERO, 0.0, 0]


func _win_and_lose() -> void:
	main.start_fight(1, PackedStringArray(["striker", "vex"]))
	main._host.set_dummy_mode("Stand")
	main.scripted_input = _attack
	await in_phase("countdown")
	var start: Array = main.fighters.map(func(f: Dictionary) -> Vector3: return f.position)
	for won in range(1, 4):
		var got := await until(func() -> bool: return state().wins == PackedInt32Array([won, 0]))
		check("round %d is yours" % won, got and state().round == won)
		if won == 1:
			await wait(30)
			check("and the spectators cheer", cheering() == 1.0)
			await shot("5_round_won")
			var out: Dictionary = main.fighters[1]
			check("you keep watching yourself", main.watched == 0 and out.state == "knocked_out")
			await in_phase("countdown")
			await process_frame
			check("the next round starts with everybody full and in place", main.fighters.all(func(f: Dictionary) -> bool: return f.health == 1.0 and f.armor == 1.0 and f.state == "free") and main.fighters.map(func(f: Dictionary) -> Vector3: return f.position) == start)
			check("and no word or combo of the last one", hud._notes.is_empty() and hud._combo.hits == 0)
			check("and quiet spectators", cheering() == 0.0)
			check("nobody slides or gets up into it", main._views.all(func(v: Node3D) -> bool: return v.clip == "idle" and v._blend_left == 0.0))
			check("and the view is behind you again", main.camera._follow.distance_to(me().position) < 0.5 and absf(angle_difference(main.camera.yaw, me().facing)) < 0.01)
	check("three rounds are the match", state().phase == "over" and state().winners == PackedInt32Array([0]))
	check("you still see it for a moment", not menu.visible)
	await wait(60)
	await shot("6_you_win")
	await until(func() -> bool: return menu.visible, 300)
	check("then the menu says so", menu.visible and says("You win") and says("3 : 0") and fits() and root.gui_get_focus_owner() == button("Again"))
	await shot("7_result")
	await key(KEY_ESCAPE)
	check("Esc does not go back into a match that is over", menu.visible and says("You win"))
	await click(button("Change").get_global_rect().get_center())
	check("Change shows the choice", button("Fight") != null and says("New match"))
	await click(button("Back").get_global_rect().get_center())
	check("and Back the result", says("You win"))
	menu.per_side = 1
	main.scripted_input = _nothing
	await click(button("Again").get_global_rect().get_center())
	await wait(2)
	check("Again starts another one from the beginning", not menu.visible and state().round == 1 and state().wins == PackedInt32Array([0, 0]) and main.fighters.size() == 2)
	var over := await until(func() -> bool: return state().phase == "over", 20000)
	check("against bots you lose if you do nothing", over and state().winners == PackedInt32Array([1]) and state().wins == PackedInt32Array([0, 3]))
	await shot("7a_you_lose")
	await until(func() -> bool: return menu.visible, 300)
	check("and the menu says that too", says("You lose") and says("0 : 3"))
	menu.close()


## Nobody does anything until the clock runs out. In an arena whose floor lets them.
func _time_up() -> void:
	main.arena = "practice_bay"
	main.start_fight(1, PackedStringArray(["striker", "vex"]))
	main._host.set_dummy_mode("Stand")
	await in_phase("fight")
	await until(func() -> bool: return state().clock < 540)
	await shot("7b_hurry")
	await in_phase("pause")
	await wait(10)
	var words: PackedStringArray = hud._words_now(me())
	check("time up with equal bars is a draw, a round for both (%s, %s)" % [words[0], words[1]], words == PackedStringArray(["Draw", "Time up"]) and state().wins == PackedInt32Array([1, 1]) and hud._clock == 0)
	await shot("7c_time_up")
	main.arena = "orbit"
	main.start_fight(1, PackedStringArray(["striker", "vex"]))
	main._host.set_dummy_mode("Stand")
	await in_phase("fight")
	var quiet := cheering() == 0.0
	await in_phase("pause")
	await wait(3)
	check("the spectators cheer for the end of a round without a knockout too", quiet and hud._clock == 0 and cheering() == 1.0)


func _out_checks() -> void:
	var out := func() -> bool: return me().state == "knocked_out" and state().phase == "fight" and alive(0).size() == 2
	for attempt in 8: # until you are the first one of your team to go out, in the first round
		main.start_fight(3, PackedStringArray(["vex", "striker", "vex", "striker", "vex", "striker"]))
		main.scripted_input = _walk_in
		if await until(func() -> bool: return out.call() or state().phase == "pause"):
			if out.call():
				break
	check("knocked out in a 3v3 you stay out while the others go on (round %d)" % state().round, out.call() and main.watched == 0)
	await wait(20)
	check("they cheer for a knockout too", cheering() > 0.0)
	var early: bool = main.watched == 0 and hud.out_line == "You are out"
	await wait(80)
	if state().phase == "fight":
		check("first you see yourself lie there, then a teammate", early and main.watched in [1, 2] and hud.local_slot == main.watched and hud.out_line.begins_with("You are out. Watching"))
		check("camera and bars are theirs", main.camera._follow.distance_to(main.fighters[main.watched].position) < 3.0)
		await shot("8_watching")
		check("there is no bar or arrow for you", not hud._placed.has(0))
		if alive(0).size() == 2:
			var one: int = main.watched
			main._watch_next(1)
			check("the next one is the other", main.watched != one and main.watched in [1, 2])
			main._watch_next(-1)
			check("and back", main.watched == one)
	else:
		check("(the round was over too early to look at a teammate)", false)
	main.scripted_input = Callable()
	await until(func() -> bool: return state().phase in ["pause", "over"])
	await wait(20)
	check("once the round is decided only that is said", hud.out_line.is_empty() and hud._words_now(me())[0] in ["Round won", "Round lost"])
	await shot("9_round_over")
	await in_phase("countdown")
	await process_frame
	check("in the next round you are back", state().round == 2 and main.watched == 0 and hud.local_slot == 0 and me().state == "free")
	await wait(2)
	check("and nothing says you are out", hud.out_line.is_empty())


## Every phase with every size: score, words and bars never cover each other or leave the screen.
func _words_checks() -> void:
	var screen := Rect2(Vector2.ZERO, hud.size)
	for per_side: int in [1, 5]:
		main.start_fight(per_side, PackedStringArray(["striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex", "striker", "vex"]))
		main.scripted_input = _nothing
		var said := {}
		var bad := 0
		var pictures := 0
		var was: Array[Rect2] = [] # what the picture that is now drawn had in its fixed places
		await wait(30)
		var over: Array = [hud._score_box(), hud._words_box(hud._words_now(me()))] + hud._placed.values()
		var hidden := alive(1).filter(func(f: Dictionary) -> bool:
			var chest: Vector2 = hud.to_screen.call(f.position + Vector3.UP)
			return not screen.has_point(chest) or over.any(func(r: Rect2) -> bool: return r.has_point(chest)))
		check("%dv%d: from the other end of the arena you see them all (%d hidden)" % [per_side, per_side, hidden.size()], state().phase == "countdown" and hidden.is_empty())
		for tick in 4000:
			await process_frame
			if state().round == 0 or hud.match_state.is_empty():
				continue
			var words: PackedStringArray = hud._words_now(main.fighters[hud.local_slot])
			said[words[0]] = true
			var fixed: Array[Rect2] = [hud._score_box()]
			if words[0]:
				fixed.append(hud._words_box(words))
			if hud.out_line:
				fixed.append(hud._out_box())
			var ok := fixed.all(func(r: Rect2) -> bool: return screen.encloses(r))
			for i in fixed.size():
				for j in i:
					ok = ok and not fixed[i].intersects(fixed[j])
			for box: Rect2 in hud._placed.values():
				ok = ok and not was.any(func(r: Rect2) -> bool: return r.grow(-1.0).intersects(box))
			was = fixed
			pictures += 1
			bad += 0 if ok else 1
			if per_side == 5 and tick in [100, 400]:
				await shot("10_5v5_%d" % tick)
			if state().round == 2 and state().phase == "fight" and state().clock < 5300:
				break
		check("%dv%d: score, words and bars keep clear of each other (%d of %d pictures don't)" % [per_side, per_side, bad, pictures], bad == 0 and pictures > 500)
		check("the words of a round: %s" % ", ".join(said.keys()), ["Round 1", "Fight", "Round 2"].all(func(w: String) -> bool: return said.has(w)) and (said.has("Round won") or said.has("Round lost") or said.has("Draw")))
	var none := PackedInt32Array()
	check("won, lost and drawn have their own words", hud.outcome([0], 0, "w", "l", "d") == "w" and hud.outcome([1], 0, "w", "l", "d") == "l" and hud.outcome([0, 1], 0, "w", "l", "d") == "d" and hud.outcome(none, 0, "w", "l", "d") == "l")


func _practice_again() -> void:
	main.scripted_input = Callable()
	await key(KEY_M)
	await click(button("Practice").get_global_rect().get_center())
	await wait(3)
	check("Practice in the menu ends the match", not menu.visible and not main.in_match() and main.fighters.size() == 4 and me().robot == "vex")
	check("the help is back", not hud.help.is_empty() and not hud.status.is_empty())
	await key(KEY_2)
	check("and so are the practice keys", main.fighters.size() == 3)
	check("with what you had switched on", me().locked and main.fighters[1].locked)
	for code: Key in [KEY_L, KEY_B, KEY_N]:
		await key(code)
	check("until you switch it off", not me().locked and not main.fighters[1].locked and not main.instant_cooldowns)
	await key(KEY_F8)
	check("F8 too", me().robot == "striker")
	await shot("11_practice")
