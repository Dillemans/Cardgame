extends Control
## Start menu, and switching between the menu and a battle.

const DIFFICULTY_HINTS := [
	"The enemy gets no extra energy",
	"The enemy gets extra energy early on",
	"The enemy thinks ahead and fights for the board",
	"Like Hard, and hunts for clean kills",
]

var _screen: Control


func _ready() -> void:
	theme = Look.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	show_menu()


func show_menu() -> void:
	var box := _new_page()
	_screen.add_child(Scenery.new())
	_add_title(box, "Cardgame", 68)
	_add_label(box, "Version %s" % ProjectSettings.get_setting("application/config/version"))

	var saved := SaveGame.restore()
	if saved != null:
		_add_button(box, "Continue battle (%s)" % Battle.DIFFICULTY_NAMES[saved.s.difficulty],
			func(): show_battle(saved))

	_add_label(box, "New battle", 22)
	for level in Battle.DIFFICULTY_NAMES.size():
		var button := _add_button(box, Battle.DIFFICULTY_NAMES[level], show_deck_choice.bind(level))
		button.text += "\n" + DIFFICULTY_HINTS[level]
		button.add_theme_font_size_override("font_size", 18)
	_add_button(box, "Quit", func(): get_tree().quit())


## Picking a deck starts the battle. Going back keeps any saved battle.
func show_deck_choice(difficulty: int) -> void:
	var box := _new_page()
	_add_title(box, "Choose your deck", 44)
	if SaveGame.restore() != null:
		_add_label(box, "Starting a new battle replaces your current one.")
	for id in Cards.DECKS:
		_add_button(box, Cards.DECKS[id].name, func(): start_battle(difficulty, id))
		_add_label(box, Cards.DECKS[id].about)
		box.add_child(Lineup.new(id))
	_add_button(box, "Back", show_menu)


## The computer picks one of the decks at random.
func start_battle(difficulty: int, deck: String) -> void:
	var enemy_deck: String = Cards.DECKS.keys().pick_random()
	show_battle(Battle.create(-1, difficulty, [deck, enemy_deck]))


func show_battle(battle: Battle) -> void:
	var view := BattleView.new()
	view.battle = battle
	view.menu_requested.connect(show_menu)
	view.again_requested.connect(func():
		start_battle(battle.s.difficulty, battle.s.decks[Battle.PLAYER]))
	_swap_screen(view)


## An empty centred column on a new screen.
func _new_page() -> VBoxContainer:
	var page := Control.new()
	var sea := Look.sea()
	page.add_child(sea)
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size.x = 440
	var center := CenterContainer.new()
	center.add_child(box)
	page.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_swap_screen(page)
	return box


func _add_label(box: Container, text: String, font_size := 0) -> void:
	var label := Label.new()
	label.text = text
	if font_size > 0:
		label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label)


func _add_title(box: Container, text: String, font_size: int) -> void:
	_add_label(box, text, font_size)
	var label: Label = box.get_child(-1)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_color_override("font_color", Look.GOLD)
	label.add_theme_color_override("font_outline_color", Look.INK)
	label.add_theme_constant_override("outline_size", 16)


func _swap_screen(screen: Control) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = screen
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _add_button(box: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 52
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(action)
	box.add_child(button)
	return button


## The pieces of a deck in a row, so that you see what you pick.
class Lineup extends Control:
	const SIZE := 68.0
	var _pieces: Array[String] = []

	func _init(deck: String) -> void:
		for card in Cards.DECKS[deck].cards:
			if Cards.is_piece(card) and card not in _pieces:
				_pieces.append(card)
		custom_minimum_size.y = SIZE + 4
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var start := size.x / 2 - (_pieces.size() - 1) * SIZE / 2
		for i in _pieces.size():
			Look.draw_figure(self, _pieces[i], Battle.PLAYER, Vector2(start + i * SIZE, size.y / 2 + 2), SIZE)


## The two sides facing each other, left and right of the menu.
class Scenery extends Control:
	const CAMPS := [
		["forest", "board/base_blue", ["knight", "archer", "scout"]],
		["ember", "board/base_red", ["queen", "beetle", "rat"]],
	]

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for side in 2:
			var camp: Array = CAMPS[side]
			# Measured from the left edge for blue, mirrored for red.
			var place := func(x: float, y: float) -> Vector2:
				return Vector2(x if side == 0 else 1280 - x, y)
			for row in 3:
				for column in 3:
					var at: Vector2 = place.call(85 + column * 124, 300 + row * 124)
					draw_texture_rect(Look.picture("board/%s_%s" % [camp[0], "a" if (row + column) % 2 == 0 else "b"]),
						Rect2(at - Vector2(62, 62), Vector2(124, 135)), false)
			draw_texture_rect(Look.picture(camp[1]),
				Rect2(place.call(147, 300) - Vector2(115, 165), Vector2(230, 252)), false)
			for i in 3:
				var at: Vector2 = place.call([333, 209, 85][i], [424, 548, 424][i])
				Look.draw_figure(self, camp[2][i], side, at, 136)
