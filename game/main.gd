extends Control
## Start menu, and switching between the menu and a battle.

var _screen: Control


func _ready() -> void:
	show_menu()


func show_menu() -> void:
	var box := _new_page()
	_add_label(box, "Cardgame", 56)
	_add_label(box, "Version %s" % ProjectSettings.get_setting("application/config/version"))

	var saved := SaveGame.restore()
	if saved != null:
		_add_button(box, "Continue battle", func(): show_battle(saved))
	_add_button(box, "New battle" if saved != null else "Start battle", show_deck_choice)
	_add_button(box, "Quit", func(): get_tree().quit())


## Picking a deck starts the battle. Going back keeps any saved battle.
func show_deck_choice() -> void:
	var box := _new_page()
	_add_label(box, "Choose your deck", 40)
	if SaveGame.restore() != null:
		_add_label(box, "Starting a new battle replaces your current one.")
	for id in Cards.DECKS:
		_add_button(box, Cards.DECKS[id].name, func(): start_battle(id))
		_add_label(box, Cards.DECKS[id].about)
	_add_button(box, "Back", show_menu)


## The computer picks one of the decks at random.
func start_battle(deck: String) -> void:
	var enemy_deck: String = Cards.DECKS.keys().pick_random()
	show_battle(Battle.create(-1, [deck, enemy_deck]))


func show_battle(battle: Battle) -> void:
	var view := BattleView.new()
	view.battle = battle
	view.menu_requested.connect(show_menu)
	view.again_requested.connect(func(): start_battle(battle.s.decks[Battle.PLAYER]))
	_swap_screen(view)


## An empty centred column on a new screen.
func _new_page() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.custom_minimum_size.x = 420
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


func _add_button(box: Container, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 52
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(action)
	box.add_child(button)
