extends RefCounted
## Counts attacks that caught the local fighter, and how many of those came
## from an enemy the camera did not show. That number judges the camera.

## An enemy counts as seen after this many ticks on screen (1/4 s), and is
## forgotten as slowly after leaving it.
const SEEN := 15
const MEMORY := 30

var caught := 0
var unseen := 0

var _watched := {}
var _was_combo := false


## Once per tick. `on_screen` is func(fighter) -> bool. Only the hit that opens
## a combo counts: after that there is nothing left to see coming.
func tick(local_slot: int, fighters: Array, hits: Array[Dictionary], on_screen: Callable) -> void:
	var me: Dictionary = fighters[local_slot]
	var in_combo: bool = me.combo_hits > 0
	if in_combo and not _was_combo:
		var attackers: Array[int] = []
		for hit in hits:
			if hit.defender == local_slot and not hit.blocked and not hit.parried:
				attackers.append(hit.attacker)
		if not attackers.is_empty():
			caught += 1
			if not attackers.any(func(slot: int) -> bool: return _watched.get(slot, 0) >= SEEN):
				unseen += 1
	_was_combo = in_combo
	for f: Dictionary in fighters:
		if f.team != me.team:
			_watched[f.slot] = clampi(_watched.get(f.slot, 0) + (1 if on_screen.call(f) else -1), 0, MEMORY)
