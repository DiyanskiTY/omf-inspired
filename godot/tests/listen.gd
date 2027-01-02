extends "res://tests/look.gd"
## Plays some presses in the real game and saves what it sounds like as a .wav, everything mixed as a player hears it.
##   godot --headless --path godot -s res://tests/listen.gd -- "lmb lmb rmb"
##
## Presses, --robot, --enemy, --bots, --arena and --out as in look.gd. And:
##   --fight=5        instead of the presses: bots, this many on each side, and you are one of them
##   --without=crowd,music  sliders that are all the way down
##   --mode=zone      fight for the ring instead of in rounds
##   --seconds=30     how long that goes on (default 30)
##   --vex            in a fight you are Vex
##   --seed=7         another number, another fight
##   --apart          saves every kind of sound by itself instead, yours and those of others, into a folder: that is what
##                    python tools/sounds/balance.py measures, and why it is called from there
## Runs as fast as the clock, not with --fixed-fps: sound needs its time. Plays nothing aloud. Prints on which
## second the rules reported a hit, to compare with the file. To look at it: python tools/sounds/draw.py <file>

const Loudness := preload("res://scripts/loudness.gd")
const Apart := preload("res://tests/listen_apart.gd")

var _record := AudioEffectRecord.new()
var _began := 0.0
var _apart: Apart


func _initialize() -> void:
	AudioServer.add_bus_effect(0, _record)
	Loudness.file = "" # as loud as it gets, whatever is set on this PC
	super._initialize()


## A fight needs no presses.
func _read_presses(words: String) -> bool:
	var fight := Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--fight"))
	return super._read_presses("lmb" if fight else words)


func _run(options: Dictionary) -> void:
	for what: String in options.get("without", "").split(",", false):
		Loudness.choose(what, 0.0)
	seed(int(options.get("seed", "7")))
	var out: String = options.out.get_basename().replace("/look/", "/listen/")
	if "/listen/" in out: # not a name of your own
		out += "fight_" + options.fight if options.has("fight") else ""
	out += ".wav"
	if options.has("apart"):
		_apart = Apart.new()
		_apart.open(out.get_basename(), main.get_node("Sounds"))
		process_frame.connect(_apart.write)
		await _fight(int(options.get("fight", "1")), float(options.get("seconds", "30")), options.get("mode", "rounds"), options.has("vex"))
		_apart.close()
		quit()
		return
	main.get_node("Sounds/Desk").started.connect(func(sound: String, rank: int, decibels: float, _bus: StringName) -> void:
		print("%.3f %s%s %.0f dB" % [Time.get_ticks_usec() / 1e6 - _began, "" if rank == 0 else "(others) ", sound, decibels]))
	if options.has("fight"):
		await _fight(int(options.fight), float(options.get("seconds", "30")), options.get("mode", "rounds"), options.has("vex"))
	else:
		_stick = Vector2(0, -1)
		while _towards_foe().length() > REACH:
			await physics_frame
		_stick = Vector2.ZERO
		await create_timer(0.5).timeout
		_start_recording()
		_clock = 0
		var idle := 0
		while _clock < LONGEST and (idle < 60 or _clock < _end):
			await physics_frame
			_towards_foe()
			idle = idle + 1 if main.fighters[0].state == "free" and main.fighters[1].state in ["free", "guard"] else 0
	_record.set_recording_active(false)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	print("saved " + out if _record.get_recording().save_to_wav(out) == OK else "could not save " + out)
	quit()


func _start_recording() -> void:
	_record.set_recording_active(true)
	_began = Time.get_ticks_usec() / 1e6


func _fight(per_side: int, seconds: float, mode: String, as_vex: bool) -> void:
	var picks := PackedStringArray()
	for i in per_side * 2:
		picks.append("vex" if (i + i / per_side + int(as_vex)) % 2 else "striker")
	main.start_fight(per_side, picks, mode)
	while not _apart and main.fighters.all(func(f: Dictionary) -> bool: return f.health >= 1.0 and f.armor >= 1.0): # apart: from the horn on
		_chase()
		await physics_frame
	_start_recording()
	var until: int = main.ticks + roundi(seconds * 60.0)
	while main.ticks < until:
		_chase()
		await physics_frame


## You run to the closest enemy and press light and heavy by turns.
func _chase() -> void:
	var me: Dictionary = main.fighters[0]
	var way := Vector3.INF
	for f: Dictionary in main.fighters:
		if f.team != me.team and f.state != "knocked_out" and (f.position - me.position).length() < way.length():
			way = f.position - me.position
	_presses = [Vector3i(BUTTONS.lmb, 0, 1), Vector3i(BUTTONS.lmb, 18, 19), Vector3i(BUTTONS.rmb, 36, 37), Vector3i(BUTTONS.q, 60, 61), Vector3i(BUTTONS.r, 90, 91)]
	if _clock < 0 or _clock > 130:
		_clock = 0
	if way != Vector3.INF:
		main.camera.yaw = atan2(way.x, way.z)
		_stick = Vector2(0, -1) if way.length() > 1.4 else Vector2.ZERO
