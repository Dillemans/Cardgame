extends Control
## Start menu, and switching between the menu and a battle.

const DIFFICULTY_HINTS := [
	"The enemy gets no extra energy",
	"The enemy gets extra energy early on",
	"The enemy thinks ahead and fights for the board",
	"Hunts for clean kills and gets +%d energy every turn" % Battle.EXPERT_ENERGY,
]

var _screen: Control


func _ready() -> void:
	show_menu()


func show_menu() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size.x = 440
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
	var confirm := ConfirmationDialog.new()
	confirm.dialog_text = "Start a new battle? Your current battle will be lost."
	center.add_child(confirm)
	if saved != null:
		_add_button(box, "Continue battle (%s)" % Battle.DIFFICULTY_NAMES[saved.s.difficulty],
			func(): show_battle(saved))

	var heading := Label.new()
	heading.text = "New battle"
	heading.add_theme_font_size_override("font_size", 22)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	for level in Battle.DIFFICULTY_NAMES.size():
		var start := func(): show_battle(Battle.create(-1, level))
		var button := _add_button(box, Battle.DIFFICULTY_NAMES[level], start if saved == null else func():
			for connection in confirm.confirmed.get_connections():
				confirm.confirmed.disconnect(connection.callable)
			confirm.confirmed.connect(start)
			confirm.popup_centered())
		button.text += "\n" + DIFFICULTY_HINTS[level]
		button.add_theme_font_size_override("font_size", 18)
	_add_button(box, "Quit", func(): get_tree().quit())


func show_battle(battle: Battle) -> void:
	var view := BattleView.new()
	view.battle = battle
	view.menu_requested.connect(show_menu)
	view.again_requested.connect(func(): show_battle(Battle.create(-1, battle.s.difficulty)))
	_swap_screen(view)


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
