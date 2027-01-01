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
	show_menu()


func show_menu() -> void:
	var box := _new_page()
	_add_label(box, "Cardgame", 56)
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
	_add_label(box, "Choose your deck", 40)
	if SaveGame.restore() != null:
		_add_label(box, "Starting a new battle replaces your current one.")
	for id in Cards.DECKS:
		_add_button(box, Cards.DECKS[id].name, func(): start_battle(difficulty, id))
		_add_label(box, Cards.DECKS[id].about)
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
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size.x = 440
	var center := CenterContainer.new()
	center.add_child(box)
	_swap_screen(center)
	return box


func _add_label(box: Container, text: String, font_size := 0) -> void:
	var label := Label.new()
	label.text = text
	if font_size > 0:
		label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label)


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
