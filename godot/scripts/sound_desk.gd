extends Node3D
## Plays sounds, and decides who may: there are only so many voices, and when all are busy the least important one gives
## way. What a sound means is decided in fight_sounds.gd.
##
## Every .wav of a folder is a take of a sound: hit_1.wav and hit_2.wav are two of "hit", and the same one never comes
## twice in a row. How long a voice is busy is counted in ticks, so a fight plays the same however fast it runs.

## For every sound that starts (the tests listen to this).
signal started(sound: String, rank: Rank, decibels: float, bus: StringName)

const MOST := 32 ## voices
## Who goes first. A sound only takes the voice of one that is no more important. Steps come last.
enum Rank { MINE, OTHERS, LEAST }
## Metres at which something sounds as loud as right beside you. Further away it gets quieter.
const FULL_WITHIN := 7.0
## No two hits are quite the same: this much higher or lower.
const PITCH_VARIES := 0.04
## For a knockout every other blow steps back to this share of its loudness: ticks until it is there, how long it stays
## there, and until it is back. Never all at once and never to nothing, or it sounds as if something was cut off.
const STEPS_BACK := 0.35
const GOES := 4
const STAYS := 10
const RETURNS := 20
## What others do has no long tail, or ten fighters turn to mud: after so many ticks it fades, this many decibels a tick.
const OTHERS_LAST := 9
const FADES := 2.0
## The same for what has to end now, a swing that was stopped for example. Cut off, you would hear the cut.
const ENDS := 8.0


class Voice:
	var player: AudioStreamPlayer3D
	var sound := ""
	var bus := &"" ## what it is for, wherever its player is sent
	var rank := Rank.OTHERS
	var decibels := 0.0
	var began := 0
	var until := 0
	var fades_from := 0 ## the tick from which it gets quieter
	var fades_by := FADES
	var ticket := 0


var _takes := {} ## name -> Array[AudioStream]
var _last := {} ## name -> the take that was played last
var _voices: Array[Voice] = []
var _tick := 0
var _since_knockout := GOES + STAYS + RETURNS
var _tickets := 0
var _chance := RandomNumberGenerator.new() # the rules have their own


func _ready() -> void:
	for i in MOST:
		var voice := Voice.new()
		voice.player = AudioStreamPlayer3D.new()
		voice.player.unit_size = FULL_WITHIN
		add_child(voice.player)
		voice.player.finished.connect(_stay_awake.bind(voice.player))
		_stay_awake(voice.player)
		_voices.append(voice)


## From now on the sounds of this folder.
func open(folder: String) -> void:
	silence()
	_takes.clear()
	_last.clear()
	for file in ResourceLoader.list_directory(folder):
		if file.get_extension() == "wav":
			var sound := file.get_basename().rstrip("0123456789").trim_suffix("_")
			_takes.get_or_add(sound, []).append(load(folder.path_join(file)))


func has(sound: String) -> bool:
	return sound in _takes


## `alone`: whatever still plays and begins with this name stops, because two deep punches at once turn to mud.
## `from`: seconds into the file. Gives back a ticket for `end`, 0 if no voice was free.
func play(sound: String, at: Vector3, bus: StringName, rank: Rank, decibels := 0.0, pitch := 1.0, alone := "", from := 0.0) -> int:
	if not has(sound):
		push_error("There is no sound called " + sound)
		return 0
	if alone:
		for v in _voices:
			if v.until > _tick and v.sound.begins_with(alone):
				_end(v)
	var voice := _free_voice(rank)
	if voice == null:
		return 0
	_tickets += 1
	voice.ticket = _tickets
	var stream := _next_take(sound)
	voice.sound = sound
	voice.rank = rank
	voice.decibels = decibels
	voice.began = _tick
	voice.fades_from = _tick + OTHERS_LAST if rank == Rank.OTHERS and bus != &"Knockout" else 1 << 60
	voice.fades_by = FADES
	voice.player.stream = stream
	voice.bus = bus
	voice.player.bus = bus
	voice.player.volume_db = decibels
	voice.player.max_db = clampf(decibels, -24.0, 6.0) # or whoever is quieter would be as loud up close
	# What you do stays sharp, what others do is a little duller further away.
	voice.player.attenuation_filter_cutoff_hz = 20500.0 if rank == Rank.MINE else 5000.0
	voice.player.pitch_scale = pitch * _chance.randf_range(1.0 - PITCH_VARIES, 1.0 + PITCH_VARIES)
	voice.until = _tick + ceili((stream.get_length() - from) / voice.player.pitch_scale * Engine.physics_ticks_per_second)
	voice.player.position = at
	voice.player.play(from)
	started.emit(sound, rank, decibels, bus)
	return voice.ticket


## What `play` gave this ticket for is over, if it still sounds.
func end(ticket: int) -> void:
	for v in _voices:
		if v.ticket == ticket and v.until > _tick:
			_end(v)


## What plays with this ticket goes along with what makes it.
func move(ticket: int, at: Vector3) -> void:
	for v in _voices:
		if v.ticket == ticket and v.until > _tick:
			v.player.position = at


## A new blow of yours lands: the tails of all older ones make room for it. Swings and skills go on, they say what comes next.
func make_room() -> void:
	for v in _voices:
		if v.until > _tick and v.began < _tick and v.bus == &"Blows" and v.sound.get_slice("_", 0) not in ["swing", "skill"]:
			v.fades_from = mini(v.fades_from, _tick)


## Somebody is knocked out, in your fight: every other blow makes way for it, and steps and voices too.
func step_back() -> void:
	_since_knockout = 0


func on_tick() -> void:
	_tick += 1
	for v in _voices:
		if v.until > _tick and v.fades_from < _tick:
			var quieter := (_tick - v.fades_from) * v.fades_by
			if quieter > 40.0:
				_stop(v)
			else:
				v.player.volume_db = v.decibels - quieter
	if _since_knockout < GOES + STAYS + RETURNS:
		_since_knockout += 1
		_make_way()


## Nothing left over from the last match.
func silence() -> void:
	for v in _voices:
		_stop(v)
	_since_knockout = GOES + STAYS + RETURNS
	_make_way()


## How many voices are busy (for the tests).
func busy() -> int:
	return _voices.filter(func(v: Voice) -> bool: return v.until > _tick).size()


func _make_way() -> void:
	var back := minf(_since_knockout / float(GOES), 1.0) - clampf((_since_knockout - GOES - STAYS) / float(RETURNS), 0.0, 1.0)
	for bus in [&"Blows", &"Bodies"]:
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus), lerpf(1.0, STEPS_BACK, back))


func _end(voice: Voice) -> void:
	voice.decibels = voice.player.volume_db
	voice.fades_from = _tick
	voice.fades_by = ENDS


func _stop(voice: Voice) -> void:
	voice.until = _tick
	voice.player.stop()
	_stay_awake(voice.player)


## Godot puts a player to sleep as soon as it is silent, and a sleeping one starts a tick late: one blow in four came apart
## into two (measured).
func _stay_awake(player: AudioStreamPlayer3D) -> void:
	player.set_physics_process_internal(true)


## One that is silent, else the oldest of the least important ones, if it is no more important than this.
func _free_voice(rank: Rank) -> Voice:
	var gives_way: Voice = null
	for v in _voices:
		if v.until <= _tick:
			return v
		if v.rank >= rank and (gives_way == null or v.rank > gives_way.rank or v.rank == gives_way.rank and v.began < gives_way.began):
			gives_way = v
	return gives_way


func _next_take(sound: String) -> AudioStream:
	var takes: Array = _takes[sound]
	var i := _chance.randi() % takes.size()
	if i == _last.get(sound, -1):
		i = (i + 1) % takes.size()
	_last[sound] = i
	return takes[i]
