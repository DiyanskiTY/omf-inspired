extends Node3D
## What a fight sounds like. Like the effects it only shows what the rules say happened, and decides nothing.
##
## A blow is up to three sounds on the same tick: what strikes (blade or blunt), what is struck (the body of whoever is
## hit, plates as long as they have armor) and its weight, a deep punch. So a new fighter brings a body and a weapon, not
## a sound for every pair of fighters. What is special about a fighter stands in sounds/fighters/<robot>.json.
##
## Before every blow comes its swing, loudest on the tick before the rules can hit. Miss, and it is all you hear.
## A skill has a sound of its own on top: as it starts, as it lets go, or with its last blow.
##
## Steps, dashes, and the cry of somebody who is hit: body_sounds.gd. The floor, the horn and who watches: stage_sounds.gd.
## The music under all of it: stage_music.gd.

const Desk := preload("res://scripts/sound_desk.gd")
const Bodies := preload("res://scripts/body_sounds.gd")
const Stage := preload("res://scripts/stage_sounds.gd")
const Music := preload("res://scripts/stage_music.gd")
const SOUNDS := "res://sounds/fight"
const SIZES := ["light", "medium", "heavy", "crushing"]
## Decibels for what others do to each other, and for the second and third one hit by the same swing.
const OTHERS := -12.0
const BESIDE := -4.0
## An enemy's swing at you, from no further away than this.
const AT_YOU := -3.0
const AT_YOU_WITHIN := 4.5
## Hitting the floor faster than this is a hard fall, metres a second: thrown by the last cut of a string or by a power
## attack, not tripped by a sweep.
const HARD_FALL := 7.0
## Ticks from the start of a swing until the blow. The files are loudest one tick before (PEAK in tools/sounds/blows.py).
const COMES := {"small": 6, "big": 9}
## Swings of one move closer together than this run into one, so there is only every second one.
const APART := 5
## What each size does to the layers: sounds/sizes.json, tools/sounds/check.py reads it too.
const HOW := "res://sounds/sizes.json"
## What the floor of an arena is made of; every other one is of stone.
const FLOORS := {"foundry": "steel"}
## Who watches in an arena, by their cheer; in every other one nobody does. The same everywhere on the owner's word (#124).
const CROWDS := {"orbit": "crowd_orbit", "foundry": "crowd_orbit"}
## Ticks after the blow that took the last of it until the armor breaks. On the same tick nobody heard it: the blow covers
## it, and both together were the loudest moments of a fight (#126). The blow still sounds by then, so there is no gap.
const BREAKS_AFTER := 4
## What a note of the rules sounds like. A floor bounce is a hard fall on whatever the floor is made of.
const NOTES := {"Perfect dodge": "perfect_dodge", "Break out": "break_out", "Tech": "tech", "Wall bounce": "wall_bounce", "Perfect cancel": "perfect_cancel"}

## Whom you hear first: the fighter that camera and bars follow.
var watched := 0
var floor_of := "stone"
var bodies := Bodies.new()
var stage := Stage.new()
var music := Music.new()

var _desk: Desk
var _ears := AudioListener3D.new()
var _before: Array = []
var _armor: Array = [] ## what everybody had left when the last blow landed
var _breaks := {} ## slot -> ticks until their armor is heard to break
var _how := {}
var _about := {} ## robot -> what stands in its file
var _struck := {} ## who has struck somebody on this tick
var _acts := {} ## slot -> the move they are in, how far, and what of it still sounds


func _ready() -> void:
	_desk = Desk.new()
	_desk.name = "Desk"
	add_child(_desk)
	music.name = "Music"
	add_child(music)
	_how = JSON.parse_string(FileAccess.get_file_as_string(HOW))
	_desk.open(SOUNDS)
	for part: RefCounted in [bodies, stage]:
		part.fights = self
		part.desk = _desk
	add_child(_ears)
	_ears.make_current()


func enter(arena: String) -> void:
	floor_of = FLOORS.get(arena, "stone")
	stage.crowd = CROWDS.get(arena, "")
	music.enter(arena)


## You hear from the fighter you watch, turned the way the camera looks: left on the screen is left in the ear.
func listen(at: Vector3, view: Basis) -> void:
	_ears.global_transform = Transform3D(Basis(Vector3.UP, view.get_euler().y), at + Vector3.UP * 1.6)


## Where you hear from, for what comes from everywhere.
func ears() -> Vector3:
	return _ears.global_position


## `blunt`: a fist, elbow, knee or foot, not a blade. `from` and `to`: who strikes and who is struck, after the tick.
func add_hit(event: Dictionary, blunt: bool, from: Dictionary, to: Dictionary) -> void:
	var mine: bool = watched in [event.attacker, event.defender]
	var rank := Desk.Rank.MINE if mine else Desk.Rank.OTHERS
	var loud := 0.0 if mine else OTHERS
	var at: Vector3 = event.position
	var weapon := "blunt" if blunt else "blade"
	if mine:
		bodies.rival = event.attacker if event.defender == watched else event.defender
	var first: bool = event.attacker not in _struck # of those this swing hits
	_struck[event.attacker] = true
	if event.blocked:
		if first:
			_desk.play("block_" + weapon, at, &"Blows", rank, loud)
		return
	if event.knocked_out:
		_knock_out(to, at, mine)
		return
	var body: String = _file(to.robot).body
	var size := 3 if event.guard_broken else _size(event, from)
	var how: Dictionary = _how[SIZES[size]]
	if mine:
		_desk.make_room()
		if first and not event.armored:
			bodies.hurt(to, _had(to))
	if first:
		_desk.play("strike_%s_%s" % [weapon, how.layers], at, &"Blows", rank, loud + how.louder, how.pitch)
		if mine and not event.armored:
			_desk.play("punch_" + SIZES[size], at, &"Blows", rank, loud, 1.0, "punch")
			music.make_way(size)
	var had: float = _armor[event.defender] if event.defender < _armor.size() else to.armor
	if event.defender < _armor.size():
		_armor[event.defender] = to.armor
	if event.armored: # they took it and went on
		_desk.play("hit_armored", at, &"Blows", rank, loud + (0.0 if first else BESIDE))
	else:
		_desk.play("body_%s_%s_%s" % [body, "plates" if had > 0.0 else "bare", how.layers], at, &"Blows", rank,
			loud + how.louder + (0.0 if first else BESIDE), how.pitch)
	if event.guard_broken:
		_desk.play("guard_broken", at, &"Blows", rank, loud)
	if not mine: # the rest only in your own fight, or ten fighters turn to mud
		return
	if had > 0.0 and to.armor <= 0.0 and not event.guard_broken:
		_breaks[event.defender] = BREAKS_AFTER
	if event.counter:
		_desk.play("hit_counter", at, &"Blows", rank)
	var skill := _skill(from.robot, event.move)
	if "last" in skill and not event.armored and _is_last(event, from):
		_desk.play(skill.last[0], at, &"Blows", rank, 0.0, skill.last[1])


## Somebody was shocked or burned. `fighters` after the tick.
func add_shock(event: Dictionary, fighters: Array) -> void:
	var to: Dictionary = fighters[event.slot]
	if event.knocked_out:
		_knock_out(to, event.position, event.slot == watched)
		return
	var mine: bool = event.slot == watched or fighters[watched].combo_target == event.slot
	stage.hurts(event, mine)
	if mine:
		bodies.hurt(to, _had(to))


## How many hits of a combo they had taken the tick before.
func _had(who: Dictionary) -> int:
	return _before[who.slot].combo_hits if who.slot < _before.size() else 0


## Something that is no blow: a perfect dodge, breaking out, a bounce. `fighters` after the tick.
func add_note(event: Dictionary, fighters: Array) -> void:
	var me: Dictionary = fighters[watched]
	var mine: bool = event.slot == watched or me.combo_target == event.slot
	if event.note == "Break out" and me.team != fighters[event.slot].team and me.position.distance_to(event.position) < event.reach + 1.0:
		mine = true # it throws you off
	if event.note == "Perfect cancel" and event.slot != watched:
		return # a tick for your own rhythm
	if mine and event.note == "Break out":
		_desk.make_room()
	_desk.play("fall_%s_hard" % floor_of if event.note == "Floor bounce" else NOTES[event.note], event.position, &"Blows",
		Desk.Rank.MINE if mine else Desk.Rank.OTHERS, 0.0 if mine else OTHERS)


## Once a tick, after the hits. `is_blunt`: whether what this fighter strikes with now is no blade. `clip_of`: which
## movement they are drawn in. `blades`: what flies.
func on_tick(fighters: Array, is_blunt: Callable, clip_of: Callable, blades: Array) -> void:
	_struck.clear()
	_desk.on_tick()
	_break_armor(fighters)
	for f: Dictionary in fighters:
		_act(f, fighters, is_blunt)
	for i in fighters.size() if _before.size() == fighters.size() else 0:
		var f: Dictionary = fighters[i]
		var b: Dictionary = _before[i]
		var lands: bool = f.state == "knockdown" and b.state != "knockdown" or f.state == "knocked_out" and f.grounded and not b.grounded
		if lands:
			var mine: bool = watched == f.slot or fighters[watched].combo_target == f.slot
			_desk.play("fall_%s_%s" % [floor_of, "hard" if b.velocity.length() > HARD_FALL else "soft"], f.position, &"Blows",
				Desk.Rank.MINE if mine else Desk.Rank.OTHERS, 0.0 if mine else OTHERS)
	bodies.on_tick(fighters, _before, clip_of, blades)
	_before = fighters
	_armor = fighters.map(func(f: Dictionary) -> float: return f.armor)


func _break_armor(fighters: Array) -> void:
	for slot: int in _breaks.keys():
		var who: Dictionary = fighters[slot]
		if who.state == "knocked_out": # a knockout is one sound
			_breaks.erase(slot)
		elif _breaks[slot] > 0:
			_breaks[slot] -= 1
		else:
			_desk.play("armor_gone_" + _file(who.robot).body, who.position + Vector3.UP * 1.2, &"Blows", Desk.Rank.MINE)
			_breaks.erase(slot)


## Nothing left over from the last match.
func clear() -> void:
	_desk.silence()
	_breaks.clear()
	bodies.clear()
	stage.clear()
	_struck.clear()
	_acts.clear()
	_before = []
	_armor = []


## What a move sounds like by itself, hit or miss: what its skill does, and the swing of each of its blows, started in time.
## If it is cut short, by being hit or by going on into something else, so is its sound.
func _act(f: Dictionary, fighters: Array, is_blunt: Callable) -> void:
	var now: Dictionary = _acts.get(f.slot, {})
	if now and (f.state != "attack" or now.move != f.move or f.frame < now.frame):
		if now.frame < now.ends:
			for ticket: int in now.sounds:
				_desk.end(ticket)
		_acts.erase(f.slot)
		now = {}
	if f.state != "attack":
		return
	var skill := _skill(f.robot, f.move)
	if now.is_empty():
		now = {"move": f.move, "blow": 0, "last": -99, "let_go": false, "ends": f.startup + f.active, "sounds": []}
		_acts[f.slot] = now
		if "starts" in skill:
			_sound(now, skill.starts[0], f, fighters, 1, skill.starts[1])
	now.frame = f.frame
	if f.frame > f.startup and not now.let_go:
		now.let_go = true
		if "lets_go" in skill:
			_sound(now, skill.lets_go[0], f, fighters, f.frame, skill.lets_go[1])
	var blows: int = _file(f.robot).get("blows", {}).get(f.move, 1)
	var layers: String = _how[SIZES[_size_of(f.robot, f.move, false)]].layers
	while now.blow < blows:
		var hits: int = f.startup + 1 + ceili(now.blow * f.active / float(blows))
		var starts: int = hits - COMES[layers]
		if f.frame < starts:
			return
		now.blow += 1
		if f.frame >= hits or starts - now.last < APART:
			continue
		now.last = starts
		_sound(now, "swing_%s_%s" % ["blunt" if is_blunt.call(f) else "blade", layers], f, fighters, starts)


## Something this fighter does, which began on `frame` of their move. What an enemy close by does towards you is louder.
func _sound(now: Dictionary, sound: String, f: Dictionary, fighters: Array, frame: int, pitch := 1.0) -> void:
	var mine: bool = f.slot == watched
	var loud := 0.0 if mine else OTHERS
	if not mine and at_you(f, fighters):
		loud = AT_YOU
	now.sounds.append(_desk.play(sound, f.position + Vector3.UP * 1.2, &"Blows", Desk.Rank.MINE if mine else Desk.Rank.OTHERS, loud, pitch, "",
		(f.frame - frame) / float(Engine.physics_ticks_per_second)))


## An enemy close to you, and turned towards you.
func at_you(f: Dictionary, fighters: Array) -> bool:
	var way: Vector3 = fighters[watched].position - f.position
	return f.team != fighters[watched].team and way.length() < AT_YOU_WITHIN and Vector3(sin(f.facing), 0, cos(f.facing)).dot(way) > 0.0


func _knock_out(who: Dictionary, at: Vector3, mine: bool) -> void:
	_desk.play("knockout_" + _file(who.robot).body, at, &"Knockout", Desk.Rank.MINE if mine else Desk.Rank.OTHERS, 0.0 if mine else OTHERS)
	if mine:
		_desk.make_room()
		_desk.step_back()
		music.make_way_for_a_knockout()
	stage.knocked_out(mine)


## How much weight a move has, as an index into SIZES. By the move and not by its damage, which gets less and less in a
## long combo.
func _size(event: Dictionary, from: Dictionary) -> int:
	if event.get("body", -1) >= 0:
		return 3
	return _size_of(from.robot, event.move, _is_last(event, from), 2 if event.heavy else 0)


## The last blow of a move that has several.
func _is_last(event: Dictionary, from: Dictionary) -> bool:
	var blows: int = _file(from.robot).get("blows", {}).get(event.move, 1)
	return blows > 1 and from.move == event.move and (from.frame - from.startup - 1) * blows >= (blows - 1) * from.active


## `last`: the last blow of a move that has several, which can be heavier than the ones before.
func _size_of(robot: String, move: String, last: bool, else_this := 0) -> int:
	var about := _file(robot)
	var size: int = about.sizes.get(move, else_this)
	return about.get("last", {}).get(move, size) if last else size


## `starts`, `lets_go`, `last`: [the sound, how high], each only if this move has one.
func _skill(robot: String, move: String) -> Dictionary:
	return _file(robot).get("skills", {}).get(move, {})


## What is special about this fighter.
func about(robot: String) -> Dictionary:
	return _file(robot)


func _file(robot: String) -> Dictionary:
	if robot not in _about:
		var path := "res://sounds/fighters/%s.json" % robot
		_about[robot] = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {"body": "steel", "sizes": {}}
	return _about[robot]
