extends Control
## Start menu, and switching between the menu and a battle.

var _screen: Control


func _ready() -> void:
	show_menu()


func show_menu() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.custom_minimum_size.x = 320
	var center := CenterContainer.new()
	center.add_child(box)
	_swap_screen(center)

	var title := Label.new()
	title.text = "Cardgame"
	title.add_theme_font_size_override("font_size", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var version := Label.new()
	version.text = "Version %s" % ProjectSettings.get_setting("application/config/version")
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(version)

	var saved := SaveGame.restore()
	if saved != null:
		_add_button(box, "Continue battle", func(): show_battle(saved))
		var confirm := ConfirmationDialog.new()
		confirm.dialog_text = "Start a new battle? Your current battle will be lost."
		confirm.confirmed.connect(func(): show_battle(Battle.create()))
		center.add_child(confirm)
		_add_button(box, "New battle", func(): confirm.popup_centered())
	else:
		_add_button(box, "Start battle", func(): show_battle(Battle.create()))
	_add_button(box, "Quit", func(): get_tree().quit())


func show_battle(battle: Battle) -> void:
	var view := BattleView.new()
	view.battle = battle
	view.menu_requested.connect(show_menu)
	view.again_requested.connect(func(): show_battle(Battle.create()))
	_swap_screen(view)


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
