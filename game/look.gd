class_name Look
## Pictures, colours and shared drawing for all screens.
##
## Every card has one picture, assets/cards/<card id>.webp, 3 wide by 4 high.
## To use another painting, save it under the same name.

const PLAYER_GLOW := Color("4fb2ff")
const ENEMY_GLOW := Color("ff4a5c")
const PLAYER_DARK := Color("123a8a")
const ENEMY_DARK := Color("8a1228")
const GOLD := Color("e9b65a")
const GOLD_DARK := Color("6e4319")
const GEM := Color("f2a92e")
const CREAM := Color("fff0cf")
const MUTED := Color("b9a8a8")
const INK := Color("1c0c10")
const PANEL := Color(0.05, 0.025, 0.09, 0.94)
const FONT: Font = preload("res://assets/font/Philosopher-Bold.ttf")
const HALL: Texture2D = preload("res://assets/hall.webp")

static var _pictures := {}
static var _glow: GradientTexture2D


static func picture(card: String) -> Texture2D:
	if not _pictures.has(card):
		_pictures[card] = load("res://assets/cards/%s.webp" % card)
	return _pictures[card]


static func glow_color(side: int) -> Color:
	return PLAYER_GLOW if side == Battle.PLAYER else ENEMY_GLOW


static func dark_color(side: int) -> Color:
	return PLAYER_DARK if side == Battle.PLAYER else ENEMY_DARK


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 20
	t.set_stylebox("normal", "Button", box(Color("3a1a4c")))
	t.set_stylebox("hover", "Button", box(Color("4c2462")))
	t.set_stylebox("pressed", "Button", box(Color("7a2340")))
	t.set_stylebox("disabled", "Button", box(Color("1d1526"), GOLD_DARK))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_disabled_color", "Button", MUTED)
	t.set_color("font_color", "Label", CREAM)
	return t


static func box(fill: Color, border := GOLD, border_width := 2, radius := 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(8)
	return style


# --- Drawing. `on` is the control that draws. ---

static func hall(on: CanvasItem, size: Vector2) -> void:
	var picture_size := HALL.get_size()
	var scale := maxf(size.x / picture_size.x, size.y / picture_size.y)
	on.draw_texture_rect(HALL, Rect2((size - picture_size * scale) / 2, picture_size * scale), false)


## A soft round light.
static func glow(on: CanvasItem, center: Vector2, size: Vector2, color: Color) -> void:
	if _glow == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1, 0.5)
	on.draw_texture_rect(_glow, Rect2(center - size / 2, size), false, color)


## A closed gold line with a darker edge.
static func gold_line(on: CanvasItem, points: PackedVector2Array, width: float, color := GOLD) -> void:
	var closed := points.duplicate()
	closed.append_array([points[0], points[1]])
	on.draw_polyline(closed, color.darkened(0.55), width + 2, true)
	on.draw_polyline(closed, color, width, true)


## Text centred on a point. With `edge` it gets a dark outline.
static func text(on: CanvasItem, words: String, center: Vector2, font_size: int, color := CREAM, edge := true) -> void:
	var width := FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := center + Vector2(-width / 2, font_size * 0.34)
	if edge:
		on.draw_string_outline(FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(INK, color.a))
	on.draw_string(FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## The golden diamond that stands for energy everywhere.
static func gem(on: CanvasItem, center: Vector2, radius: float, words: String, bright := true) -> void:
	var c := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT].map(func(v): return center + v * radius)
	var fill := GEM if bright else Color("6a6470")
	on.draw_colored_polygon(PackedVector2Array(c), fill)
	on.draw_colored_polygon(PackedVector2Array([c[0], c[1], c[3]]), fill.lightened(0.4))
	gold_line(on, PackedVector2Array(c), maxf(1.5, radius * 0.08), Color("fff0c0") if bright else MUTED)
	if words != "":
		text(on, words, center, int(radius * 1.15), INK, false)


static func star(on: CanvasItem, center: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for i in 10:
		points.append(center + Vector2.UP.rotated(i * TAU / 10) * (radius if i % 2 == 0 else radius * 0.48))
	on.draw_colored_polygon(points, Color("ffdf7a"))
	gold_line(on, points, 1.5, GOLD_DARK)


## A card with its picture, cost and name.
static func card(on: CanvasItem, id: String, center: Vector2, width: float, angle := 0.0,
		usable := true, border := GOLD) -> void:
	var size := Vector2(width, width * 1.4)
	on.draw_set_transform(center, angle)
	var shadow := box(Color(0, 0, 0, 0.5), Color.TRANSPARENT, 0, int(width * 0.09))
	on.draw_style_box(shadow, Rect2(-size / 2 + Vector2(-2, 3), size + Vector2(4, 5)))
	var points := _rounded(size, width * 0.09)
	var uvs := PackedVector2Array()
	for p in points:
		# The picture is a little wider than the card, so its sides are cut off.
		uvs.append(Vector2(0.5 + p.x / width * 0.93, 0.5 + p.y / size.y * 0.985))
	var tint := Color.WHITE if usable else Color(0.42, 0.40, 0.48)
	on.draw_polygon(points, PackedColorArray([tint]), uvs, picture(id))
	gold_line(on, points, maxf(2.5, width * 0.024), border if usable else GOLD_DARK)
	var words: String = Cards.ALL[id].name
	var font_size := int(width * 0.16)
	while FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width * 0.92:
		font_size -= 1
	text(on, words, Vector2(0, size.y / 2 - width * 0.13), font_size, CREAM if usable else MUTED)
	gem(on, -size / 2 + Vector2.ONE * width * 0.11, width * 0.18, str(Cards.ALL[id].cost), usable)
	on.draw_set_transform(Vector2.ZERO)


static func _rounded(size: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var half := size / 2 - Vector2.ONE * radius
	for corner in 4:
		var middle: Vector2 = half * [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)][corner]
		for i in 7:
			points.append(middle + Vector2.from_angle((corner + i / 6.0) * PI / 2) * radius)
	return points


## A piece: its picture on a shield, standing on `foot`. Enemies are mirrored.
static func shield(on: CanvasItem, id: String, side: int, foot: Vector2, scale: float, tint := Color.WHITE) -> void:
	var w := 34.0 * scale
	var h := 63.0 * scale
	var top := foot.y - h
	var half := PackedVector2Array()
	half.append(Vector2(0, top))
	for i in range(1, 7): # The shoulder, then the curve down to the tip.
		half.append(Vector2(0, top).bezier_interpolate(Vector2(w * 0.3, top + 8 * scale),
			Vector2(w * 0.6, top + 12 * scale), Vector2(w, top + 13 * scale), i / 6.0))
	for i in 9:
		half.append(Vector2(w, foot.y - 27 * scale).bezier_interpolate(Vector2(w, foot.y - 14 * scale),
			Vector2(w * 0.5, foot.y - 6 * scale), Vector2(0, foot.y), i / 8.0))
	var points := PackedVector2Array()
	for p in half:
		points.append(Vector2(foot.x + p.x, p.y))
	for i in range(half.size() - 2, 0, -1):
		points.append(Vector2(foot.x - half[i].x, half[i].y))
	var uvs := PackedVector2Array()
	for p in points:
		var u := (p.x - foot.x) / w * 0.44
		uvs.append(Vector2(0.5 + (u if side == Battle.PLAYER else -u), 0.08 + (p.y - top) / h * 0.62))
	on.draw_polygon(points, PackedColorArray([tint]), uvs, picture(id))
	gold_line(on, points, 5.0 * scale, glow_color(side) * tint)
	on.draw_polyline(points, GOLD * tint, 1.6 * scale, true)


## Health in a round badge. The ring around it empties as health is lost.
static func health(on: CanvasItem, center: Vector2, radius: float, now: int, full: int, side: int, tint := Color.WHITE) -> void:
	on.draw_circle(center, radius + 3.5, INK, true, -1, true)
	on.draw_circle(center, radius, dark_color(side) * tint, true, -1, true)
	on.draw_arc(center, radius + 1, -PI / 2, -PI / 2 + TAU * now / full, 40, GOLD * tint, 3, true)
	text(on, str(now), center, int(radius * 1.45), (Color.WHITE if now == full else Color("ffb09a")) * tint, false)
