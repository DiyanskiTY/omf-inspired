extends "res://tests/sound_test.gd"
## Checks the music of the stages in the real 3D game (docs/SOUND.md): each painted stage has its own, it goes round without
## an end and never begins anew on its own, sinks when you leave, and makes way for heavy blows and knockouts in your own fight.
##   godot --headless --fixed-fps 60 --path godot -s res://tests/music_test.gd

const Music := preload("res://scripts/stage_music.gd")
## How long each is and to where it goes back, seconds, as tools/sounds/music.py has cut them.
const LONG := {"demonic_overture": 86.751, "giga_metal": 189.012}
const BACK := {"demonic_overture": 15.172, "giga_metal": 45.012}

var music: Node


func _run() -> void:
	_begin()
	music = sounds.music
	await _from_the_start()
	_the_pieces()
	await _it_goes_on()
	await _it_makes_way()
	await _another_stage()
	await _a_stage_without()
	await _a_whole_match()
	print("%d failures" % failures)
	quit(1 if failures else 0)


func players() -> Array: return music.get_children().filter(func(p: Node) -> bool: return not p.is_queued_for_deletion())
func file_of(player: AudioStreamPlayer) -> String: return player.stream.resource_path.get_file().get_basename()
## Decibels it has stepped back.
func away() -> float: return -players()[0].volume_db


## Sound runs by the clock, whatever the ticks do.
func by_the_clock(seconds: float) -> void:
	var ends := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < ends:
		OS.delay_msec(5)
		await process_frame


func _from_the_start() -> void:
	main._open_menu()
	var playing := players()
	check("the game begins with the music of Orbit, one player, on a bus of its own", playing.size() == 1 and file_of(playing[0]) == "demonic_overture" and playing[0].bus == &"Music")
	var before: float = playing[0].get_playback_position()
	await by_the_clock(0.5)
	check("it plays on while the menu is open (%.2f s on)" % (playing[0].get_playback_position() - before), paused and playing[0].playing and playing[0].get_playback_position() > before + 0.2)
	main._menu.close()
	check("it has a slider of its own, at 70 %% until somebody moves it (%.2f)" % loud_bus(&"Music"), AudioServer.get_bus_send(AudioServer.get_bus_index(&"Music")) == &"Master"
		and Loudness.SLIDERS.music[1] == &"Music" and is_equal_approx(Loudness.share("music"), 0.7) and is_equal_approx(loud_bus(&"Music"), 0.49))


func _the_pieces() -> void:
	var wrong := []
	for what: String in Music.PIECES:
		var player: AudioStreamPlayer = music._play(what, 0.0)
		var stream: AudioStreamOggVorbis = player.stream
		if not stream.loop or not is_equal_approx(stream.loop_offset, BACK.get(what, 0.0)) or absf(stream.get_length() - LONG.get(what, 0.0)) > 0.01:
			wrong.append([what, stream.loop, stream.loop_offset, stream.get_length()])
		player.free()
	check("every piece goes round, back to the second the tool has cut it for %s" % [wrong], wrong.is_empty() and Music.PIECES.size() == LONG.size())
	check("the two painted stages have one each, and every one is used", Music.IN_STAGE == {"orbit": "demonic_overture", "foundry": "giga_metal"} and Music.PIECES.keys().all(func(what: String) -> bool: return what in Music.IN_STAGE.values()))
	check("whoever made it is named, with the licence that asks for it", "Tom Feldmann" in Music.PIECES.demonic_overture.credit and "CC BY 4.0" in Music.PIECES.demonic_overture.credit
		and "tomfeldmann.itch.io" in Music.PIECES.demonic_overture.credit and "cut" in Music.PIECES.demonic_overture.credit and "Loyalty Freak Music" in Music.PIECES.giga_metal.credit)


## Whatever begins anew in the same stage, the music does not.
func _it_goes_on() -> void:
	var player: AudioStreamPlayer = players()[0]
	await practice(["striker", "vex"])
	await tap(KEY_F3)
	main.set_bot_count(3)
	await wait(5)
	main.start_fight(1, PackedStringArray(["striker", "vex"]))
	await wait(200)
	main._begin() # a new round
	await wait(5)
	check("F3, other bots, a match and a new round go on with it", players() == [player] and player.playing and file_of(player) == "demonic_overture")
	player.seek(LONG.demonic_overture - 0.3)
	await by_the_clock(1.0)
	var at := player.get_playback_position()
	check("from its end it goes back to where it is loud, not to its beginning (%.2f s)" % at, player.playing and at > Music.PIECES.demonic_overture.back and at < Music.PIECES.demonic_overture.back + 2.0)


## The furthest it steps back within these ticks, and how far it still is at the end.
func _steps(ticks: int) -> Array:
	var most := 0.0
	for i in ticks:
		await physics_frame
		await process_frame
		most = maxf(most, away())
	return [snappedf(most, 0.1), snappedf(away(), 0.1)]


func _it_makes_way() -> void:
	await practice(["striker", "vex", "striker", "vex"])
	var back: Array = await _steps(60)
	check("nobody strikes: it stays as loud as it is %s" % [back], back == [0.0, 0.0])
	await play([LMB])
	var hit: Dictionary = blows[0]
	var event := hit.duplicate()
	for what: String in ["tick", "blunt", "left", "robot", "by", "into", "active"]:
		event.erase(what)
	var strike := func(move: String, attacker: int, defender: int, more := {}) -> void:
		var e := event.duplicate()
		e.merge({"move": move, "attacker": attacker, "defender": defender}, true)
		e.merge(more, true)
		sounds.add_hit(e, false, main.fighters[attacker], main.fighters[defender])
	forget()
	strike.call("slash1", 0, 1)
	strike.call("v_kick", 1, 0)
	back = await _steps(20)
	check("a light or medium blow is no reason to step back (%s) %s" % [only("punch").map(func(h: Dictionary) -> String: return h.sound), back],
		only("punch_light").size() == 1 and only("punch_medium").size() == 1 and back == [0.0, 0.0])
	strike.call("heavy_slash", 0, 1)
	back = await _steps(60)
	check("for a heavy blow of yours it steps back 5 dB, and is there again within a second %s" % [back], back == [5.0, 0.0])
	strike.call("breaker", 0, 1)
	strike.call("v_heavy", 1, 0)
	back = await _steps(60)
	check("for a crushing one 8, also if a smaller one comes with it %s" % [back], back == [8.0, 0.0])
	strike.call("v_reach", 1, 0)
	back = await _steps(60)
	check("the same if you are the one who is hit %s" % [back], back == [8.0, 0.0])
	strike.call("breaker", 2, 1)
	strike.call("slash1", 2, 1, {"knocked_out": true})
	back = await _steps(20)
	check("what others do to each other leaves it alone, knockouts too %s" % [back], back == [0.0, 0.0])
	strike.call("breaker", 0, 1, {"armored": true})
	strike.call("breaker", 0, 1, {"blocked": true})
	back = await _steps(20)
	check("so do a block and super armour, which have no deep punch %s" % [back], back == [0.0, 0.0])
	strike.call("slash1", 0, 1, {"knocked_out": true})
	back = await _steps(6)
	check("for a knockout in your fight it steps back 12 and stays there a moment %s" % [back], back == [12.0, 12.0])
	main._open_menu()
	back = await _steps(70)
	check("the menu does not hold it there %s" % [back], paused and back[1] == 0.0)
	main._menu.close()


func _another_stage() -> void:
	var old: AudioStreamPlayer = players()[0]
	main._go_to("foundry")
	main.start_match()
	var both := players()
	check("another stage begins with its own, from the beginning", both.size() == 2 and both[0] == old and file_of(both[1]) == "giga_metal" and both[1].playing and both[1].get_playback_position() < 1.0 and is_equal_approx(both[1].volume_linear, 1.0))
	var levels := [old.volume_linear]
	var ticks := 0
	while is_instance_valid(old) and not old.is_queued_for_deletion() and ticks < 100:
		ticks += 1
		await process_frame
		if is_instance_valid(old):
			levels.append(old.volume_linear)
	var falls := 0.0
	for i in range(1, levels.size()):
		falls = maxf(falls, levels[i - 1] - levels[i])
	check("the old one sinks within %d ticks, never at once (at most %.2f a tick)" % [ticks, falls], ticks >= 20 and ticks <= 45 and falls < 0.1 and levels[-1] < 0.1)
	await wait(3)
	check("and is gone", players().size() == 1 and file_of(players()[0]) == "giga_metal")


func _a_stage_without() -> void:
	main._go_to("practice_bay")
	main.start_match()
	await wait(60)
	check("a grey stage has none", players().is_empty() and music.piece == "")
	main._open_menu()
	main._menu.music_tried.emit()
	main._menu.music_tried.emit()
	await process_frame
	var taste := players()
	check("there its slider lets you hear a little of one, from where it is loud, and only once at a time", taste.size() == 1 and file_of(taste[0]) == "demonic_overture" and taste[0].playing
		and taste[0].get_playback_position() >= Music.PIECES.demonic_overture.back - 0.1)
	for i in 200:
		await process_frame
	var still := players().size()
	for i in 90:
		await process_frame
	check("for about four seconds (%d, then %d)" % [still, players().size()], paused and still == 1 and players().is_empty())
	main._menu.music_tried.emit()
	await process_frame
	check("and then again", players().size() == 1)
	main._menu.close()
	main._go_to("orbit")
	main.start_match()
	await wait(60)
	check("back in Orbit there is only the music of Orbit", players().size() == 1 and file_of(players()[0]) == "demonic_overture" and music.piece == "demonic_overture")
	main._menu.music_tried.emit()
	await process_frame
	check("where there is music, the slider starts no second one", players().size() == 1)


## You run into it and strike, the bots too: one piece from the first tick to the last, and it steps back for what is heavy.
func _a_whole_match() -> void:
	var player: AudioStreamPlayer = players()[0]
	main.start_fight(1, PackedStringArray(["striker", "vex"]))
	forget()
	var most := 0.0
	var alone := true
	for i in 9000:
		var way: Vector3 = (foe().position - me().position) * Vector3(1, 0, 1)
		want[1] = atan2(way.x, way.z)
		want[0] = Vector2(way.x, way.z).normalized() if way.length() > 1.4 else Vector2.ZERO
		want[2] = (RMB if main.ticks % 200 < 100 else LMB) if main.ticks % 18 < 2 else 0
		await physics_frame
		alone = alone and players() == [player] and player.playing
		most = maxf(most, away())
		if main._match.phase == "over":
			break
	want = [Vector2.ZERO, 0.0, 0]
	check("a whole match with %d blows and %d knockouts: one piece all the time, never further back than 12 (%.0f)" % [blows.size(), knockouts.size(), most], main._match.phase == "over" and alone and knockouts.size() >= 3 and is_equal_approx(most, 12.0))
