extends RefCounted
## How the player wants it to sound: how loud, one share from 0 to 1 for each slider of the page "Sound", and with which voice
## fighters cry out. Remembered in a file from one start of the game to the next. Each slider has a bus that nothing else
## changes, so a knockout can't undo what was set.

const SLIDERS := {"everything": ["Everything", &"Master"], "fight": ["Fight", &"Fight"], "crowd": ["Crowd", &"Crowd"], "music": ["Music", &"Music"]}
## Where a slider stands at first, if not all the way up. The music so that there is room in both directions.
const AT_FIRST := {"music": 0.7}
## The ways a fighter who is hit can sound, the first one unless another is chosen: what its files begin with, and its name.
const VOICES := {"machine": "Machine", "throat": "Throat"}

static var file := "user://settings.cfg" ## "" = nothing is read or saved (the tests)
static var voice: String = VOICES.keys()[0]
static var _shares := {}


static func share(what: String) -> float:
	return _shares.get(what, AT_FIRST.get(what, 1.0))


static func choose(what: String, new_share: float) -> void:
	_set_bus(what, new_share)
	_save(what, share(what))


static func choose_voice(new_voice: String) -> void:
	voice = new_voice
	_save("voice", voice)


static func _save(what: String, value: Variant) -> void:
	if file.is_empty():
		return
	var config := ConfigFile.new()
	config.load(file) # whatever else stands in it stays
	config.set_value("sound", what, value)
	if config.save(file) != OK:
		push_warning("Could not save " + file)


## At the start of the game. What is missing or makes no sense is as the game comes, with the first voice.
static func remember() -> void:
	var config := ConfigFile.new()
	if file:
		config.load(file)
	for what: String in SLIDERS:
		var at_first: float = AT_FIRST.get(what, 1.0)
		var saved: Variant = config.get_value("sound", what, at_first)
		_set_bus(what, saved if saved is float and is_finite(saved) else at_first)
	var chosen: Variant = config.get_value("sound", "voice", "")
	voice = chosen if chosen in VOICES else VOICES.keys()[0]


## Squared, because half the way on a slider should sound about half as loud.
static func _set_bus(what: String, new_share: float) -> void:
	_shares[what] = clampf(new_share, 0.0, 1.0)
	var bus := AudioServer.get_bus_index(SLIDERS[what][1])
	AudioServer.set_bus_mute(bus, _shares[what] <= 0.0)
	if _shares[what] > 0.0:
		AudioServer.set_bus_volume_linear(bus, _shares[what] * _shares[what])
