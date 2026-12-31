extends PanelContainer
## The move list (P): every move of one fighter with its buttons, what it does,
## its damage and its cooldown. The fight stands still while it is open.
##
## Names, damage and cooldowns come from the rules (`SimHost.move_list`). Only the
## names of the keys and the defence, which is the same for everyone, are here.

const REGULAR := preload("res://fonts/Silkscreen-Regular.ttf")
const BOLD := preload("res://fonts/Silkscreen-Bold.ttf")
const TITLE := Color("f0d9a0")
const TEXT := Color("e8ecee")
const SOFT := Color("a9b2bd")
const KEYS := {"light": "LMB", "heavy": "RMB", "power": "RMB", "skill1": "Q", "skill2": "E", "skill3": "R", "skill4": "F"}
const KEYS_WIDTH := 110.0

## Keys, name, what it does.
const DEFENCE := [
	["Shift", "Dodge", "Nothing can hit you at its start. Costs stamina."],
	["Shift", "Perfect dodge", "Just before a hit lands: freezes the attacker."],
	["hold Ctrl", "Guard", "Blocks from the front. You can't walk, and it costs stamina."],
	["Ctrl", "Break out", "While comboed: knocks them down. Costs half your stamina."],
	["Shift", "Tech roll", "Just before you land after a launch: no knockdown."],
	["Shift", "Floor roll", "Knocked down: roll away for free, where you push."],
	["Space", "Jump cancel", "After a ground attack that hit: jump out of it."],
]
const PURSUIT := ["Shift", "Pursuit", "Right after you launched them: leap up to them."]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # it has to hear P while the game stands still
	theme = Theme.new()
	theme.default_font = REGULAR
	theme.default_font_size = 8
	theme.set_color("font_color", "Label", TEXT)
	theme.set_constant("separation", "HBoxContainer", 4)
	theme.set_constant("separation", "VBoxContainer", 0)
	add_theme_stylebox_override("panel", _box(Color("0a0b10", 0.9), Color.TRANSPARENT, 24.0, 12.0))


## `list` is what `SimHost.move_list` returns.
func open(list: Dictionary) -> void:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var page := VBoxContainer.new()
	add_child(page)
	_label(page, list.name + ": moves", TITLE, BOLD, 16)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(columns)
	var left := _column(columns)
	var right := _column(columns)
	var of := func(skill: bool, air: bool) -> Array: return list.moves.filter(func(m: Dictionary) -> bool: return m.skill == skill and (skill or m.air == air))
	_heading(left, "On the ground", ["damage"])
	for m: Dictionary in of.call(false, false):
		_move(left, m)
	_heading(left, "In the air (Space first)", ["damage"])
	for m: Dictionary in of.call(false, true):
		_move(left, m)
	_heading(right, "Skills", ["damage", "cooldown"])
	for m: Dictionary in of.call(true, false):
		_move(right, m)
	_heading(right, "Defence and movement", [])
	for d: Array in DEFENCE + ([PURSUIT] if list.pursuit else []):
		_row(right, d[0].split(" "), d[1], d[2], [])
	_label(page, "P or Esc: back to the fight      Damage: all hits of the move together. Later hits of a combo do less.", SOFT)
	show()
	get_tree().paused = true


func close() -> void:
	hide()
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_P, KEY_ESCAPE]:
		close()
		get_viewport().set_input_as_handled() # or the game would open it again


func _move(column: Control, m: Dictionary) -> void:
	var keys: PackedStringArray = []
	if m.skill and m.air:
		keys.append("air")
	if m.held or "power" in m.presses:
		keys.append("hold")
	for press: String in m.presses:
		keys.append(KEYS[press])
	if m.again:
		keys.append("again")
	if m.glowing:
		keys.insert(0, "glowing")
	var numbers := [str(m.damage) if m.damage > 0 else ""]
	if m.skill:
		numbers.append("%d s" % roundi(m.cooldown / 60.0) if m.cooldown > 0 else "")
	_row(column, keys, m.name, m.about, numbers)


func _column(columns: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	columns.add_child(column)
	return column


func _heading(column: Control, text: String, numbers: Array) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = 6.0
	column.add_child(space)
	var line := HBoxContainer.new()
	column.add_child(line)
	_label(line, text, TITLE, BOLD).size_flags_horizontal = SIZE_EXPAND_FILL
	_numbers(line, numbers, SOFT)


## Keys are drawn as key caps; words such as "hold" are not keys.
func _row(column: Control, keys: PackedStringArray, title: String, about: String, numbers: Array) -> void:
	var row := HBoxContainer.new()
	column.add_child(row)
	var caps := HBoxContainer.new()
	caps.custom_minimum_size.x = KEYS_WIDTH
	caps.add_theme_constant_override("separation", 2)
	row.add_child(caps)
	for key in keys:
		var word := key in ["hold", "air", "again", "glowing"]
		var cap := _label(caps, key, SOFT if word else TEXT)
		cap.size_flags_vertical = SIZE_SHRINK_CENTER
		if not word:
			cap.add_theme_stylebox_override("normal", _box(Color("1c2028"), Color("3a414d"), 4.0, 1.0))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	var line := HBoxContainer.new()
	words.add_child(line)
	_label(line, title, TEXT).size_flags_horizontal = SIZE_EXPAND_FILL
	_numbers(line, numbers, TEXT)
	_label(words, about, SOFT)


func _numbers(row: Control, numbers: Array, color: Color) -> void:
	for n: String in numbers:
		var label := _label(row, n, color)
		label.custom_minimum_size.x = 54.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _label(parent: Control, text: String, color: Color, font: Font = REGULAR, font_size := 8) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _box(fill: Color, edge: Color, side: float, top: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1 if edge.a > 0.0 else 0)
	box.anti_aliasing = false
	box.content_margin_left = side
	box.content_margin_right = side
	box.content_margin_top = top
	box.content_margin_bottom = top
	return box
