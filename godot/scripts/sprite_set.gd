class_name SpriteSet
## One robot's baked sprites: `art/<robot>/sprites.json` plus its sheets.
## Every clip has eight directions; `step` is how many ticks a frame lasts.

var pages: Array[Texture2D] = []
var clips: Dictionary = {}
## Moves made after the last sprites were drawn show another one: this version only waits to be removed.
const STAND_INS := {"move/v_reach": "move/v_heavy2", "move/v_stab": "move/v_heavy2", "move/v_inner": "move/v_palm", "move/v_cross": "move/v_blade", "move/v_jam": "move/v_overdrive"}


static func load_for(robot: String) -> SpriteSet:
	var folder := "res://art/%s/" % robot
	var text := FileAccess.get_file_as_string(folder + "sprites.json")
	if text.is_empty():
		push_error("no sprites for robot '%s' in %s" % [robot, folder])
		return null
	var data: Dictionary = JSON.parse_string(text)
	var result := SpriteSet.new()
	for page: String in data.pages:
		result.pages.append(load(folder + page))
	result.clips = data.clips
	for move: String in STAND_INS:
		if data.clips.has(STAND_INS[move]):
			result.clips[move] = data.clips[STAND_INS[move]]
	return result


func has(clip: String) -> bool:
	return clips.has(clip)


## Frame for a clip after `ticks` ticks, as [page, x, y, w, h, offset x, offset y].
func frame(clip: String, direction: int, ticks: int) -> Array:
	var c: Dictionary = clips[clip]
	var i := int(ticks / float(c.step))
	i = posmod(i, int(c.n)) if c.loop else clampi(i, 0, int(c.n) - 1)
	return c.frames[direction][i]
