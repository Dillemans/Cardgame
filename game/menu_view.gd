class_name MenuView
extends Control
## One screen to start from: pick a deck, pick a difficulty, and battle.

signal start_requested(difficulty: int, deck: String)
signal continue_requested(battle: Battle)

const DIFFICULTY_HINTS := [
	"The enemy gets no extra energy",
	"The enemy gets extra energy early on",
	"The enemy thinks ahead and fights for the board",
	"Like Hard, and hunts for clean kills",
]
## The three cards that stand for each deck, the middle one in front.
const FACES := {"starter": ["dancer", "soldier", "archer"], "swarm": ["rat", "queen", "spitter"]}
const DECK_SIZE := Vector2(380, 262)
const DECK_TOP := 82.0

## Kept while the game is open, so going back to the menu keeps your choice.
static var _deck := Cards.DEFAULT_DECK
static var _difficulty: int = Battle.Difficulty.NORMAL

var _levels: Array[Button] = []
var _start: Button
var _continue: Button


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for level in Battle.DIFFICULTY_NAMES.size():
		_levels.append(_add_button(Battle.DIFFICULTY_NAMES[level], 20, func():
			_difficulty = level
			_refresh()))
	_start = _add_button("Battle", 30, func(): start_requested.emit(_difficulty, _deck))
	_start.add_theme_stylebox_override("normal", Look.box(Color("a82a44"), Color("fff0c0"), 3))
	var saved := SaveGame.restore()
	if saved != null:
		_continue = _add_button("Continue battle", 20, func(): continue_requested.emit(saved))
	resized.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var middle := size.x / 2
	var top := _top()
	for i in _levels.size():
		_levels[i].size = Vector2(140, 50)
		_levels[i].position = Vector2(middle + (i - 2) * 152 + 6, top + 362)
		var picked := i == _difficulty
		_levels[i].add_theme_stylebox_override("normal",
			Look.box(Color("6a2f8a") if picked else Color("21132e"), Color("fff0c0") if picked else Look.GOLD_DARK, 3 if picked else 2))
	_start.size = Vector2(230, 68)
	_start.position = Vector2(middle - 115, top + 454)
	if _continue != null:
		_continue.size = Vector2(190, 56)
		_continue.position = Vector2(middle - 340, top + 460)
	queue_redraw()


func _top() -> float:
	return maxf(0, (size.y - 540) / 2)


func _deck_rect(i: int) -> Rect2:
	return Rect2(Vector2(size.x / 2 + (i - Cards.DECKS.size() / 2.0) * (DECK_SIZE.x + 24) + 12, _top() + DECK_TOP), DECK_SIZE)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in Cards.DECKS.size():
			if _deck_rect(i).has_point(event.position):
				_deck = Cards.DECKS.keys()[i]
				_refresh()


func _draw() -> void:
	Look.hall(self, size)
	var middle := size.x / 2
	Look.glow(self, Vector2(middle, _top() + 40), Vector2(620, 150), Color(1, 0.6, 0.25, 0.4))
	Look.text(self, "Cardgame", Vector2(middle, _top() + 40), 54, Look.GOLD)
	for i in Cards.DECKS.size():
		_draw_deck(Cards.DECKS.keys()[i], _deck_rect(i))
	Look.text(self, DIFFICULTY_HINTS[_difficulty], Vector2(middle, _top() + 431), 18, Look.CREAM)
	Look.text(self, "Version %s" % ProjectSettings.get_setting("application/config/version"),
		Vector2(size.x - 70, size.y - 22), 16, Look.MUTED)


func _draw_deck(id: String, rect: Rect2) -> void:
	var picked := id == _deck
	if picked:
		Look.glow(self, rect.get_center(), rect.size * 1.5, Color(1, 0.72, 0.3, 0.55))
	draw_style_box(Look.box(Color(0.09, 0.04, 0.15, 0.9), Look.GOLD if picked else Look.GOLD_DARK, 3 if picked else 2, 16), rect)
	var at := Vector2(rect.get_center().x, rect.position.y + 100)
	var faces: Array = FACES[id]
	for i in [0, 2, 1]:
		Look.card(self, faces[i], at + Vector2((i - 1) * 108, 10 if i != 1 else 0), 108 if i != 1 else 122,
			(i - 1) * 0.1, picked)
	Look.text(self, Cards.DECKS[id].name, Vector2(at.x, rect.end.y - 50), 28, Look.GOLD if picked else Look.MUTED)
	Look.text(self, Cards.DECKS[id].about, Vector2(at.x, rect.end.y - 20), 18, Look.CREAM if picked else Look.MUTED)


func _add_button(words: String, font_size: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	button.pressed.connect(action)
	add_child(button)
	return button
