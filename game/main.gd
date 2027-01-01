extends Control
## Start menu, and switching between the menu and a battle.

var _screen: Control


func _ready() -> void:
	theme = Look.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	show_menu()


func show_menu() -> void:
	var menu := MenuView.new()
	menu.start_requested.connect(start_battle)
	menu.continue_requested.connect(show_battle)
	_swap_screen(menu)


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


func _swap_screen(screen: Control) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = screen
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
