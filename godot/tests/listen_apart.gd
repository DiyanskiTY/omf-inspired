extends RefCounted
## For listen.gd --apart: gives every kind of sound a bus of its own and writes each to a file, so that
## tools/sounds/balance.py can say what covers what. Nothing the players hear changes by it: every one of these buses goes
## on to where its sounds went before.
##
## <folder>/<kind>_mine.f32 and _others.f32: what you hear of it, left and right by turns, 32 bit, before the sliders.
## whole.f32: everything together before the limiter. log.txt: on which sample which sound began.

const Loudness := preload("res://scripts/loudness.gd")
## Sounds that are one thing to the ear; every other one is called by its first word.
const KINDS := {"strike": "blow", "body": "blow", "punch": "blow", "stomp": "step", "roll": "step", "jump": "dash"}

var _takes := {} ## kind -> [AudioEffectCapture, FileAccess, whether anything of it was played]
var _written := 0 ## samples
var _log: FileAccess
var _desk: Node


static func kind_of(sound: String) -> String:
	var word := sound.get_slice("_", 0)
	if word in Loudness.VOICES:
		return "cry"
	if sound.ends_with("_warns") or sound.ends_with("_goes"):
		return sound.get_slice("_", 1)
	return KINDS.get(word, word)


func open(folder: String, sounds: Node) -> void:
	_desk = sounds.get_node("Desk")
	DirAccess.make_dir_recursive_absolute(folder)
	_log = FileAccess.open(folder.path_join("log.txt"), FileAccess.WRITE)
	_log.store_line("rate %d" % AudioServer.get_mix_rate())
	AudioServer.lock() # all of them begin on the same sample
	for sound: String in _desk._takes:
		for whose: String in ["mine", "others"]:
			_add(folder, "%s_%s" % [kind_of(sound), whose])
	_add(folder, "music_mine")
	_take(folder, "whole", 0)
	AudioServer.unlock()
	_desk.started.connect(_send)
	for player: AudioStreamPlayer in sounds.music.get_children():
		_to(player, "music_mine", &"Music")


func _add(folder: String, kind: String) -> void:
	if kind not in _takes:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, kind)
		_take(folder, kind, AudioServer.bus_count - 1)


func _take(folder: String, kind: String, bus: int) -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 3.0
	AudioServer.add_bus_effect(bus, capture, 0)
	_takes[kind] = [capture, FileAccess.open(folder.path_join(kind + ".f32"), FileAccess.WRITE), kind == "whole"]


func _send(sound: String, rank: int, decibels: float, bus: StringName) -> void:
	var kind := "%s_%s" % [kind_of(sound), "mine" if rank == 0 else "others"]
	for voice: RefCounted in _desk._voices:
		if voice.ticket == _desk._tickets:
			_to(voice.player, kind, bus)
	_log.store_line("%d %s %s %s %.1f" % [_written + _takes.whole[0].get_frames_available(), kind, bus, sound, decibels])


func _to(player: Node, kind: String, bus: StringName) -> void:
	AudioServer.set_bus_send(AudioServer.get_bus_index(kind), bus)
	player.bus = kind
	_takes[kind][2] = true


func write() -> void:
	AudioServer.lock()
	var count: int = _takes.whole[0].get_frames_available()
	var got := {}
	for kind: String in _takes:
		got[kind] = _takes[kind][0].get_buffer(count)
	AudioServer.unlock()
	for kind: String in got:
		if _takes[kind][2]: # until then it is silent, and seek leaves room for that
			_takes[kind][1].seek(_written * 8)
			_takes[kind][1].store_buffer(got[kind].to_byte_array())
	_written += count


func close() -> void:
	write()
	for kind: String in _takes:
		_takes[kind][1].close()
	_log.close()
