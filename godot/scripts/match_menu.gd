extends PanelContainer
## The menu (M, and at the start): a match with 1 to 5 on each side, or practice, and in which arena. After a match it
## says how it ended.
## The game stands still while it is open. It only says what was chosen; `main_3d.gd` starts it.

## `picks`: who fights in each slot, your team first; "" = left to chance. `where`: the arena, "" = left to chance.
## `mode`: how it is won, one of `MODES`.
signal fight_chosen(per_side: int, picks: PackedStringArray, where: String, mode: String)
## `robot`: whom you want to play, "" = whoever you played before.
signal practice_chosen(robot: String, where: String)

const Parts := preload("res://scripts/page_parts.gd")
const MOST := 5 ## on each side
const CHANCE := "Random"
const FONT_SIZE := 16
## What each mode is called, and how you win it.
const MODES := {
	"rounds": ["Rounds", "Win rounds by knocking everybody out. Out means out until the next round."],
	"zone": ["Zone", "Hold the ring: with more fighters in it than the others you score. It moves, and whoever is out comes back."],
}

## Ids of the fighters there are.
var roster: PackedStringArray = []
## The arenas there are, as `SimHost.arenas` lists them, and the id of the one chosen, "" = left to chance.
var arenas: Array[Dictionary] = []
var where := ""
var mode := "rounds"
var per_side := 1

## One for each place, your team first (0 to 4), then the others (5 to 9).
var _picks: PackedStringArray = []
## What `open_result` said, empty before a match is over.
var _result := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # it has to work while the game stands still
	_picks.resize(MOST * 2)
	theme = Parts.page_theme()
	theme.set_font_size("font_size", "Button", FONT_SIZE)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", Parts.TEXT)
	theme.set_stylebox("normal", "Button", Parts.box(Parts.PANEL, Parts.EDGE, 12.0, 4.0))
	theme.set_stylebox("hover", "Button", Parts.box(Parts.EDGE, Parts.EDGE, 12.0, 4.0))
	for state: String in ["pressed", "hover_pressed"]: # the size that is chosen
		theme.set_stylebox(state, "Button", Parts.box(Color("35566a"), View.ME, 12.0, 4.0))
	var frame := Parts.box(Color.TRANSPARENT, Parts.TITLE, 12.0, 4.0)
	frame.set_border_width_all(2)
	frame.draw_center = false
	theme.set_stylebox("focus", "Button", frame)
	add_theme_stylebox_override("panel", Parts.box(Color("0a0b10", 0.85), Color.TRANSPARENT, 24.0, 12.0))


## Who fights whom.
func open() -> void:
	_result = {}
	_show_choice()
	_open()


## The end of a match: `words` is who won, `score` the rounds or points.
func open_result(words: String, score: String) -> void:
	_result = {"words": words, "score": score}
	_show_result()
	_open()


func close() -> void:
	hide()
	get_tree().paused = false


func _open() -> void:
	show()
	get_tree().paused = true


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_M, KEY_ESCAPE]:
		_back()
		get_viewport().set_input_as_handled() # or the game would open it again


## Back to the game, or to the result: a match that is over can't go on.
func _back() -> void:
	if _result.is_empty():
		close()
	else:
		_show_result()


func _show_result() -> void:
	var page := _new_page()
	Parts.label(page, _result.words, Parts.TITLE, Parts.BOLD, 32).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Parts.label(page, _result.score, Parts.TEXT, Parts.REGULAR, 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_space(page, 12.0)
	var row := _row(page)
	var again := _button(row, "Again", _fight)
	_button(row, "Change", _show_choice)
	_button(row, "Practice", _practice)
	again.grab_focus()


func _show_choice() -> void:
	var page := _new_page()
	Parts.label(page, "New match", Parts.TITLE, Parts.BOLD, 24).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_space(page, 4.0)
	var sizes := _row(page)
	var one_of := ButtonGroup.new()
	var sides := _row(page)
	sides.add_theme_constant_override("separation", 40)
	for size_ in range(1, MOST + 1):
		var button := _button(sizes, "%dv%d" % [size_, size_], func() -> void:
			per_side = size_
			_list_fighters(sides))
		button.toggle_mode = true
		button.button_group = one_of
		button.button_pressed = size_ == per_side
	var place := _row(page)
	var rule := Parts.label(page, "", Parts.SOFT)
	var about := Parts.label(page, "", Parts.SOFT)
	for line: Label in [rule, about]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var names := MODES.keys()
	var how := _button(place, "", func() -> void: mode = names[(names.find(mode) + 1) % names.size()])
	how.custom_minimum_size.x = 190.0
	var ids := PackedStringArray(arenas.map(func(a: Dictionary) -> String: return a.id))
	var arena := _button(place, "", func() -> void: where = _after(where, ids))
	arena.custom_minimum_size.x = 260.0
	var say := func() -> void:
		how.text = "Mode: %s" % MODES[mode][0]
		arena.text = "Stage: %s" % (arenas[ids.find(where)].name if where else CHANCE)
		rule.text = MODES[mode][1]
		about.text = _about(arenas[ids.find(where)]) if where else "Left to chance, for every match anew."
	how.pressed.connect(say)
	arena.pressed.connect(say)
	say.call()
	page.move_child(sides, -1) # the fighters come below
	_list_fighters(sides)
	_space(page, 4.0)
	var row := _row(page)
	var fight := _button(row, "Fight", _fight)
	_button(row, "Practice", _practice)
	_button(row, "Back", _back)
	Parts.label(page, "Practice: nobody wins, and there are keys to try everything out.\nMouse, or arrow keys and Enter. M brings this menu back.", Parts.SOFT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fight.grab_focus()


## A column for each side with a button for each fighter; pressing it goes on to the next choice.
func _list_fighters(sides: Control) -> void:
	for old in sides.get_children():
		sides.remove_child(old)
		old.queue_free()
	for side in 2:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		sides.add_child(column)
		Parts.label(column, "Your team" if side == 0 else "Enemies", View.ME if side == 0 else Color("f0897f"), Parts.BOLD, FONT_SIZE)
		for i in per_side:
			var place := side * MOST + i
			var button := Button.new()
			button.custom_minimum_size.x = 210.0
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			var who := "You" if place == 0 else str(i + 1)
			button.text = _choice(who, place)
			button.pressed.connect(func() -> void:
				_picks[place] = _after(_picks[place], roster)
				button.text = _choice(who, place))
			_follow_mouse(button)
			column.add_child(button)


## The next choice after this one; after the last comes "", left to chance.
func _after(now: String, all: PackedStringArray) -> String:
	var choices := PackedStringArray([""]) + all
	return choices[(choices.find(now) + 1) % choices.size()]


func _about(arena: Dictionary) -> String:
	return "%d x %d m. %s" % [roundi(arena.size.x), roundi(arena.size.y), arena.about]


func _choice(who: String, place: int) -> String:
	return "%s: %s" % [who, _picks[place].capitalize() if _picks[place] else CHANCE]


func _fight() -> void:
	close()
	fight_chosen.emit(per_side, _picks.slice(0, per_side) + _picks.slice(MOST, MOST + per_side), where, mode)


func _practice() -> void:
	close()
	practice_chosen.emit(_picks[0], where)


## Empty, in the middle of the screen.
func _new_page() -> VBoxContainer:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	page.size_flags_horizontal = SIZE_SHRINK_CENTER
	page.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(page)
	return page


func _row(page: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	return row


func _space(page: Control, height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = height
	page.add_child(space)


func _button(row: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	_follow_mouse(button)
	row.add_child(button)
	return button


## One frame for mouse and keys together, so it is always clear what Enter does.
func _follow_mouse(button: Button) -> void:
	button.mouse_entered.connect(button.grab_focus)
