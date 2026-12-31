extends RefCounted
## What the pages over the game are made of: the move list and the menu look alike.

const REGULAR := preload("res://fonts/Silkscreen-Regular.ttf")
const BOLD := preload("res://fonts/Silkscreen-Bold.ttf")
const TITLE := Color("f0d9a0")
const TEXT := Color("e8ecee")
const SOFT := Color("a9b2bd")
const PANEL := Color("1c2028")
const EDGE := Color("3a414d")


static func page_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = REGULAR
	theme.default_font_size = 8
	theme.set_color("font_color", "Label", TEXT)
	return theme


static func label(parent: Control, text: String, color: Color, font: Font = REGULAR, font_size := 8) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_color_override("font_color", color)
	made.add_theme_font_override("font", font)
	made.add_theme_font_size_override("font_size", font_size)
	parent.add_child(made)
	return made


static func box(fill: Color, edge: Color, side: float, top: float) -> StyleBoxFlat:
	var made := StyleBoxFlat.new()
	made.bg_color = fill
	made.border_color = edge
	made.set_border_width_all(1 if edge.a > 0.0 else 0)
	made.anti_aliasing = false
	made.content_margin_left = side
	made.content_margin_right = side
	made.content_margin_top = top
	made.content_margin_bottom = top
	return made
