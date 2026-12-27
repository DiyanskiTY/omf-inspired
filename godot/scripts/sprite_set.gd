class_name SpriteSet
## One robot's baked sprites: `art/<robot>/sprites.json` plus its sheets.
## Every clip has eight directions; `step` is how many ticks a frame lasts.

var pages: Array[Texture2D] = []
var clips: Dictionary = {}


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
	return result


func has(clip: String) -> bool:
	return clips.has(clip)


## Frame for a clip after `ticks` ticks, as [page, x, y, w, h, offset x, offset y].
func frame(clip: String, direction: int, ticks: int) -> Array:
	var c: Dictionary = clips[clip]
	var i := int(ticks / float(c.step))
	i = posmod(i, int(c.n)) if c.loop else clampi(i, 0, int(c.n) - 1)
	return c.frames[direction][i]
