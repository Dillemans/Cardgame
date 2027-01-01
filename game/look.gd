class_name Look
## The game's pictures, colours, font and button style, shared by all screens.
##
## Every card has a picture with its id in assets/cards/, drawn facing right.
## To replace one, save a square picture under the same name.

const BLUE := Color(0.45, 0.72, 1.0)
const RED := Color(1.0, 0.48, 0.44)
const GOLD := Color(1.0, 0.82, 0.36)
const GREEN := Color(0.62, 1.0, 0.42)
const HURT := Color(0.78, 0.12, 0.18)
const INK := Color("241c35")
const PAPER := Color("fff6dc")
const MUTED := Color(0.72, 0.78, 0.86)
const PANEL := Color(0.07, 0.15, 0.26, 0.92)
const TRIM := Color("c9a255")
const FONT: Font = preload("res://assets/font/BreeSerif-Regular.ttf")

static var _pictures := {}
static var _boxes := {}


## A picture from the assets folder, such as "icons/star".
static func picture(name: String) -> Texture2D:
	if not _pictures.has(name):
		_pictures[name] = load("res://assets/%s.svg" % name)
	return _pictures[name]


static func side_color(side: int) -> Color:
	return BLUE if side == Battle.PLAYER else RED


## The scenery behind a card's picture: each deck has its own.
static func backdrop(card: String) -> Texture2D:
	if not Cards.is_piece(card):
		return picture("cards/back/spell")
	return picture("cards/back/" + ("swarm" if card in Cards.DECKS.swarm.cards else "starter"))


static func box(fill: Color, border := TRIM, border_width := 2, radius := 12) -> StyleBoxFlat:
	var key := [fill, border, border_width, radius]
	if not _boxes.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = border
		style.set_border_width_all(border_width)
		style.set_corner_radius_all(radius)
		style.set_content_margin_all(8)
		_boxes[key] = style
	return _boxes[key]


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 18
	t.set_stylebox("normal", "Button", box(Color("1f4f78"), TRIM, 3))
	t.set_stylebox("hover", "Button", box(Color("2b6a9c"), GOLD, 3))
	t.set_stylebox("pressed", "Button", box(Color("173a5a"), GOLD, 3))
	t.set_stylebox("disabled", "Button", box(Color("25384c"), Color("5f6f80"), 3))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, PAPER, 2))
	t.set_color("font_color", "Button", PAPER)
	t.set_color("font_disabled_color", "Button", MUTED)
	t.set_color("font_color", "Label", PAPER)
	return t


## The sea that lies behind every screen.
static func sea() -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = picture("board/sea")
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Draws a card's character on its round stand in the side's colour.
static func draw_figure(on: CanvasItem, card: String, side: int, center: Vector2,
		size := 92.0, tint := Color.WHITE) -> void:
	var stand := picture("board/stand_blue" if side == Battle.PLAYER else "board/stand_red")
	on.draw_texture_rect(stand, Rect2(center - Vector2(size, size) / 2, Vector2(size, size)), false, tint)
	var width := size * 0.84
	var at := Rect2(center + Vector2(-width / 2, -size * 0.52), Vector2(width, width))
	if side == Battle.ENEMY:
		at.size.x = -width # Mirrored, to face the player.
	on.draw_texture_rect(picture("cards/" + card), at, false, tint)
