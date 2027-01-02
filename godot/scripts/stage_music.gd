extends Node
## The music of the stage you are in: one finished piece that goes round for as long as you are there, under rounds, zone
## mode, practice and the menus alike. A new round, F3 or another match in the same stage go on with it, so it is never cut
## off in the middle of a fight. Another stage lets it sink and begins with its own. For a moment it makes way for a heavy blow
## and for a knockout in your own fight, because its bass lies just where their depth is. Decides nothing.

const BUS := &"Music"
## For each piece the second to which it goes back from its end (tools/sounds/music.py prints it: where it is loud already,
## not its beginning), and what the page "Sound" says about it. Tom Feldmann has to be named there, his licence asks for it.
const PIECES := {
	"demonic_overture": {"back": 15.172, "credit": "Demonic Overture by Tom Feldmann (tomfeldmann.itch.io), CC BY 4.0, cut to go round"},
	"giga_metal": {"back": 45.012, "credit": "GIGA METAL by Loyalty Freak Music, cut to go round"},
}
## Which stage has which. No other has any.
const IN_STAGE := {"orbit": "demonic_overture", "foundry": "giga_metal"}
const SINKS := 0.6 ## seconds until the music of the last stage is gone
## Seconds you hear of a piece when you move its slider in a stage without music.
const TASTE := 4.0
## How it makes way: [decibels it steps back, seconds it stays there], for a blow by its size, and for a knockout.
const FOR_A_BLOW := {2: [5.0, 0.1], 3: [8.0, 0.17]}
const FOR_A_KNOCKOUT: Array = [12.0, 0.3]
const RETURNS := 20.0 ## decibels a second on the way back

var piece := "" ## what plays here, "" = nothing

var _player: AudioStreamPlayer
var _away := 0.0
var _stays := 0.0
var _taste: AudioStreamPlayer


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS # the menus stop the fight, not the music


func enter(arena: String) -> void:
	var new_piece: String = IN_STAGE.get(arena, "")
	if new_piece == piece:
		return
	_let_go(_player)
	_end_taste()
	piece = new_piece
	_player = _play(piece, 0.0) if piece else null
	_away = 0.0
	_stays = 0.0


## A blow of this size landed in your own fight. Small ones are no reason to.
func make_way(size: int) -> void:
	if size in FOR_A_BLOW:
		_step_back(FOR_A_BLOW[size])


func make_way_for_a_knockout() -> void:
	_step_back(FOR_A_KNOCKOUT)


func _step_back(how: Array) -> void:
	_away = maxf(_away, how[0])
	_stays = maxf(_stays, how[1])


## Its slider was moved: where there is no music you hear a little of one.
func let_hear() -> void:
	if piece or _taste:
		return
	var some: String = PIECES.keys()[0]
	_taste = _play(some, PIECES[some].back)
	var ends := _taste.create_tween()
	ends.tween_interval(TASTE)
	ends.tween_callback(_end_taste)


func _end_taste() -> void:
	_let_go(_taste)
	_taste = null


func _process(delta: float) -> void:
	if _stays > 0.0:
		_stays -= delta
	else:
		_away = move_toward(_away, 0.0, RETURNS * delta)
	if _player:
		_player.volume_db = -_away


func _play(what: String, from: float) -> AudioStreamPlayer:
	var stream: AudioStreamOggVorbis = load("res://sounds/music/%s.ogg" % what)
	stream.loop = true
	stream.loop_offset = PIECES[what].back
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = BUS
	add_child(player)
	player.play(from)
	return player


## Sinks and is gone. Cut off, you would hear the cut.
func _let_go(player: AudioStreamPlayer) -> void:
	if player == null:
		return
	var sinks := player.create_tween()
	sinks.tween_property(player, "volume_linear", 0.0, SINKS)
	sinks.tween_callback(player.queue_free)
