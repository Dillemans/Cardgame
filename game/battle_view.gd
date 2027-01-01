class_name BattleView
extends Control
## Shows a battle and turns clicks into actions. All rules live in battle.gd.

signal menu_requested
signal again_requested

const TILE := 92.0
const BOARD := Vector2(318, 66)
const CARD := Vector2(150, 142)
const HAND_Y := 566.0
const BLUE := Color(0.30, 0.56, 0.92)
const RED := Color(0.88, 0.36, 0.34)
const GOLD := Color(0.95, 0.78, 0.30)
const GREEN := Color(0.45, 0.85, 0.50)
const HELP := "Goal: destroy the red base.

Tap a card or piece, then a green tile to place or move, or a red tile to attack.

Green ring: can still move.
Red dot: can attack now.
Dark: done this turn.

Yellow tiles (from turn 3): +1 energy when you step on one or start your turn there.

Three of the same piece merge where you place the third."

var battle: Battle
var seconds_per_enemy_action := 0.6

var _selected_card := -1
var _selected_piece := -1
## Last tapped piece of either side. Touch screens have no hovering.
var _inspected_piece := -1
var _hover := Vector2i(-1, -1)
## While a piece slides, its distance from its real tile, by piece id.
var _slide := {}
var _log_lines: Array[String] = []
## The background task in which the enemy is thinking, or -1.
var _thinking := -1
var _font := ThemeDB.fallback_font
var _end_button: Button
var _mulligan_button: Button
var _info: Label
var _log_label: Label


func _ready() -> void:
	_info = _add_label(Rect2(20, 66, 280, 300))
	_info.text = HELP
	_log_label = _add_label(Rect2(980, 66, 285, 390))
	_end_button = _add_button("End turn", Rect2(980, 566, 280, 104), _on_end_turn)
	_end_button.add_theme_font_size_override("font_size", 32)
	_mulligan_button = _add_button("New hand (once)\nEnemy gets +%d energy" % Battle.MULLIGAN_ENERGY,
		Rect2(980, 466, 280, 84), _on_mulligan)
	_mulligan_button.add_theme_font_size_override("font_size", 22)
	_add_button("Menu", Rect2(20, 10, 130, 46), func(): menu_requested.emit())
	_after_action()
	if battle.s.active == Battle.ENEMY:
		_run_enemy_turn()


# --- Input ---

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _tile_at(event.position)
		_refresh()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_click(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_deselect()
			_refresh()


func _click(at: Vector2) -> void:
	_inspected_piece = battle.piece_at(_tile_at(at)).get("id", -1)
	_refresh()
	if battle.is_over() or battle.s.active != Battle.PLAYER:
		return
	for i in battle.s.hand[Battle.PLAYER].size():
		if _card_rect(i).has_point(at):
			var was_selected: bool = _selected_card == i
			_deselect()
			if not was_selected:
				_selected_card = i
			_refresh()
			return
	var tile := _tile_at(at)
	if _selected_card >= 0 and battle.play_card(_selected_card, tile):
		_deselect()
		_after_action()
		return
	if _selected_piece >= 0:
		if battle.move_piece(_selected_piece, tile):
			# Keep it selected while it can still attack something.
			if battle.attack_targets(battle.piece_by_id(_selected_piece)).is_empty():
				_deselect()
			_after_action()
			return
		if battle.attack(_selected_piece, tile):
			_deselect()
			_after_action()
			return
	var p := battle.piece_at(tile)
	var was_selected: bool = not p.is_empty() and p.id == _selected_piece
	_deselect()
	if not p.is_empty() and p.owner == Battle.PLAYER and not was_selected:
		_selected_piece = p.id
	_refresh()


func _deselect() -> void:
	_selected_card = -1
	_selected_piece = -1


func _on_mulligan() -> void:
	if battle.s.active == Battle.PLAYER and battle.mulligan():
		_deselect()
		_after_action()


func _on_end_turn() -> void:
	if battle.s.active != Battle.PLAYER or not battle.end_turn():
		return
	_deselect()
	_after_action()
	_run_enemy_turn()


func _run_enemy_turn() -> void:
	while battle.s.active == Battle.ENEMY and not battle.is_over():
		# A tween belongs to this screen, so it stops if the player leaves.
		var pause := create_tween()
		pause.tween_interval(seconds_per_enemy_action)
		await pause.finished
		# Think on a copy in the background, so that the screen keeps moving.
		var copy := Battle.from_data(battle.to_data())
		var decision := []
		_thinking = WorkerThreadPool.add_task(func(): decision.append(ComputerPlayer.choose(copy)))
		while not WorkerThreadPool.is_task_completed(_thinking):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(_thinking)
		_thinking = -1
		ComputerPlayer.perform(battle, decision[0])
		_after_action()


func _exit_tree() -> void:
	if _thinking >= 0:
		WorkerThreadPool.wait_for_task_completion(_thinking)
		_thinking = -1


# --- After every action: save, then show what happened ---

func _after_action() -> void:
	if battle.is_over():
		SaveGame.clear()
		_show_result()
	else:
		SaveGame.store(battle)
	for e in battle.events:
		match e.type:
			"log":
				_log_lines.append(e.text)
			"number":
				_float_text(e.tile, e.text, GREEN if e.text.begins_with("+") else Color.WHITE)
			"energy":
				_float_text(e.tile, "+1", GOLD if e.side == Battle.PLAYER else RED, 1.8, 44)
			"merge":
				_float_text(e.tile, "Merged!", GOLD, 1.8, 26)
			"move":
				var p := battle.piece_by_id(e.id)
				_animate_slide(e.id, Vector2(e.from - p.pos) * TILE, 0.25)
			"attack":
				var p := battle.piece_by_id(e.id)
				if not p.is_empty():
					_animate_slide(e.id, Vector2(e.tile - p.pos).normalized() * TILE * 0.4, 0.2)
	battle.events.clear()
	_log_lines = _log_lines.slice(-13)
	_refresh()


func _animate_slide(id: int, from: Vector2, seconds: float) -> void:
	_slide[id] = from
	create_tween().tween_method(func(offset: Vector2):
		_slide[id] = offset
		queue_redraw(), from, Vector2.ZERO, seconds)


func _float_text(tile: Vector2i, text: String, color: Color, seconds := 0.9, font_size := 30, lower := 20) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size.x = TILE + 34
	label.position = _tile_rect(tile).position + Vector2(-20, lower)
	add_child(label)
	var tween := create_tween()
	tween.tween_property(label, "position:y", label.position.y - 45, seconds)
	tween.parallel().tween_property(label, "modulate:a", 0.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(label.queue_free)


func _show_result() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.7)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	var level: String = Battle.DIFFICULTY_NAMES[battle.s.difficulty]
	label.text = ("You won on %s!" if battle.s.winner == Battle.PLAYER else "You lost this one on %s") % level
	label.add_theme_font_size_override("font_size", 52)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(240, 220)
	label.size = Vector2(800, 80)
	add_child(label)
	_add_button("Play again", Rect2(440, 340, 190, 60), func(): again_requested.emit())
	_add_button("Menu", Rect2(650, 340, 190, 60), func(): menu_requested.emit())


func _refresh() -> void:
	var my_turn: bool = battle.s.active == Battle.PLAYER
	_end_button.disabled = not my_turn or battle.is_over()
	_end_button.text = "End turn" if my_turn else "Enemy turn..."
	# Green when there is nothing useful left to do.
	_end_button.modulate = GREEN if my_turn and not _anything_left() else Color.WHITE
	_log_label.text = "\n".join(_log_lines)
	_mulligan_button.visible = my_turn and battle.can_mulligan()
	# The piece details take the place of the help text.
	_info.visible = _shown_piece().is_empty()
	queue_redraw()


## The piece whose details are shown: under the mouse, selected, or last tapped.
func _shown_piece() -> Dictionary:
	var p := battle.piece_at(_hover)
	if p.is_empty():
		p = battle.piece_by_id(_selected_piece)
	if p.is_empty():
		p = battle.piece_by_id(_inspected_piece)
	return p


func _anything_left() -> bool:
	if battle.can_mulligan():
		return true
	for card in battle.s.hand[Battle.PLAYER]:
		if not battle.card_targets(card).is_empty():
			return true
	for p in battle.s.pieces:
		if _can_act(p):
			return true
	return false


func _can_act(p: Dictionary) -> bool:
	return not battle.move_targets(p).is_empty() or not battle.attack_targets(p).is_empty()


# --- Drawing ---

func _draw() -> void:
	var moves: Array[Vector2i] = []
	var attacks: Array[Vector2i] = []
	if battle.s.active == Battle.PLAYER:
		if _selected_card >= 0:
			var card: String = battle.s.hand[Battle.PLAYER][_selected_card]
			if Cards.ALL[card].get("effect", "heal") != "heal":
				attacks = battle.card_targets(card)
			else:
				moves = battle.card_targets(card)
		elif _selected_piece >= 0:
			var p := battle.piece_by_id(_selected_piece)
			moves = battle.move_targets(p)
			attacks = battle.attack_targets(p)

	for x in Battle.COLUMNS:
		for y in Battle.ROWS:
			var tile := Vector2i(x, y)
			var rect := _tile_rect(tile)
			draw_rect(rect, Color(0.20, 0.22, 0.27))
			if tile in Battle.WELLS:
				if battle.wells_open():
					# Dimmed once it has paid out this turn.
					var strength := 0.4 if tile in battle.s.paid else 1.0
					draw_rect(rect, Color(GOLD, 0.35 * strength))
					draw_rect(rect.grow(-3), Color(GOLD, strength), false, 5)
					_text("+1", rect.position + Vector2(0, 54), TILE - 6, 22, Color(GOLD, strength))
				else:
					draw_rect(rect.grow(-2), Color(GOLD, 0.5), false, 2)
					_text("Opens", rect.position + Vector2(0, 38), TILE - 6, 16, GOLD)
					_text("turn %d" % Battle.WELLS_OPEN_TURN, rect.position + Vector2(0, 60), TILE - 6, 16, GOLD)
			if tile in moves:
				draw_rect(rect, Color(GREEN, 0.35))
			if tile in attacks:
				draw_rect(rect, Color(RED, 0.55))

	for side in 2:
		var rect := _tile_rect(Battle.BASES[side])
		draw_rect(rect.grow(-6), _side_color(side))
		_text("BASE", rect.position + Vector2(0, 34), rect.size.x, 16, Color.WHITE)
		_text(str(battle.s.base_hp[side]), rect.position + Vector2(0, 66), rect.size.x, 30, Color.WHITE)
		if Battle.BASES[side] in attacks:
			draw_rect(rect, Color.WHITE, false, 4)

	for p in battle.s.pieces:
		_draw_piece(p)
	if not _shown_piece().is_empty():
		_draw_details(_shown_piece())
	for i in battle.s.hand[Battle.PLAYER].size():
		_draw_card(i)

	var s := battle.s
	_text("Turn %d  -  %s" % [s.turn, Battle.DIFFICULTY_NAMES[s.difficulty]], Vector2(BOARD.x, 42), TILE * Battle.COLUMNS, 24, Color.WHITE)
	_text("Energy", Vector2(20, 590), 120, 20, GOLD)
	# During the enemy turn this shows what the player has left, which is unused.
	_text(str(s.energy[Battle.PLAYER]), Vector2(20, 640), 120, 48, GOLD)
	_text("Your deck: %s" % Cards.DECKS[s.decks[Battle.PLAYER]].name, Vector2(BOARD.x, 546), TILE * 3, 16, BLUE)
	_text("Enemy deck: %s" % Cards.DECKS[s.decks[Battle.ENEMY]].name, Vector2(BOARD.x + TILE * 4, 546), TILE * 3, 16, RED)
	var tiles := battle.next_turn_tile_energy()
	_text("Next turn: %d" % battle.next_turn_energy(), Vector2(10, 672), 140, 17, Color.WHITE)
	if tiles > 0:
		_text("(%d from tiles)" % tiles, Vector2(10, 694), 140, 15, GOLD)
	_text("Deck %d   Discard %d" % [s.draw[0].size(), s.discard[0].size()], Vector2(980, 698), 280, 16, Color.GRAY)


func _draw_piece(p: Dictionary) -> void:
	var center: Vector2 = _tile_rect(p.pos).get_center() + _slide.get(p.id, Vector2.ZERO)
	var c: Dictionary = Cards.ALL[p.card]
	var color := _side_color(p.owner)
	if p.owner == Battle.PLAYER and battle.s.active == Battle.PLAYER and not _can_act(p):
		color = color.darkened(0.45)
	draw_circle(center, 38, color)
	if not battle.move_targets(p).is_empty() and p.owner == Battle.PLAYER:
		draw_arc(center, 37, 0, TAU, 40, GREEN, 5)
	if not battle.attack_targets(p).is_empty() and p.owner == Battle.PLAYER:
		draw_circle(center + Vector2(28, -28), 11, Color.WHITE)
		draw_circle(center + Vector2(28, -28), 9, Color(0.9, 0.1, 0.1))
	if p.id == _selected_piece:
		draw_arc(center, 41, 0, TAU, 40, Color.WHITE, 4)
	# Stuck in a web: a few threads across the piece.
	if p.get("stuck", false):
		for i in 3:
			var spoke := Vector2.RIGHT.rotated(i * PI / 3) * 40
			draw_line(center - spoke, center + spoke, Color(1, 1, 1, 0.45), 2)
		draw_arc(center, 24, 0, TAU, 24, Color(1, 1, 1, 0.45), 2)
	_text(c.name, center + Vector2(-42, -6), 84, 15, Color.WHITE)
	if p.merged:
		_draw_star(center + Vector2(-28, -28), 14)
	if _selected_card >= 0 and p.owner == Battle.PLAYER and not p.merged:
		var card: String = battle.s.hand[Battle.PLAYER][_selected_card]
		if p.card == card and battle.would_merge(card, Battle.PLAYER):
			draw_arc(center, 42, 0, TAU, 40, GOLD, 5)
	_text("%d / %d" % [Cards.attack(p.card, p.merged), p.hp], center + Vector2(-42, 18), 84, 20, Color.WHITE)


func _draw_details(p: Dictionary) -> void:
	var c: Dictionary = Cards.ALL[p.card]
	var max_health := Cards.health(p.card, p.merged)
	var color := _side_color(p.owner)
	var panel := Rect2(14, 66, 288, 400)
	draw_rect(panel, Color(0.16, 0.18, 0.23))
	draw_rect(panel, color, false, 3)
	var left := panel.position.x + 18
	var width := panel.size.x - 36
	_text_left(c.name, Vector2(left, 106), 30, Color.WHITE)
	_text_left(("Your" if p.owner == Battle.PLAYER else "Enemy") + (" merged piece" if p.merged else " piece"),
		Vector2(left, 132), 17, color)
	if p.merged:
		_draw_star(Vector2(panel.end.x - 32, 98), 17)

	_text_left("Health", Vector2(left, 172), 18, Color.LIGHT_GRAY)
	var bar := Rect2(left, 182, width, 34)
	draw_rect(bar, Color(0.08, 0.09, 0.11))
	draw_rect(Rect2(bar.position, Vector2(width * p.hp / max_health, bar.size.y)), Color(0.25, 0.60, 0.32))
	_text("%d / %d" % [p.hp, max_health], Vector2(left, 207), width, 23, Color.WHITE)

	var rows := [
		["Attack", str(Cards.attack(p.card, p.merged))],
		["Movement", "%d %s" % [Cards.steps(p.card, p.merged),
			{"walk": "walking", "diagonal": "diagonal", "leap": "leaping"}[c.move]]],
		["Range", "1" if c.range == 1 else "%d in a line" % c.range],
	]
	for i in rows.size():
		_text_left(rows[i][0], Vector2(left, 256 + i * 36), 18, Color.LIGHT_GRAY)
		_text_left(rows[i][1], Vector2(left + 110, 256 + i * 36), 20, Color.WHITE)

	if p.get("stuck", false):
		_text_left("Stuck in a web", Vector2(left, 444), 18, Color.WHITE)
	if p.owner == Battle.PLAYER and battle.s.active == Battle.PLAYER:
		var can_move := not battle.move_targets(p).is_empty()
		var can_attack := not battle.attack_targets(p).is_empty()
		_text_left("Can move" if can_move else "Cannot move now", Vector2(left, 388), 18, GREEN if can_move else Color.GRAY)
		_text_left("Can attack" if can_attack else "Nothing to attack now", Vector2(left, 416), 18, RED if can_attack else Color.GRAY)


func _draw_star(center: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for i in 10:
		points.append(center + Vector2.UP.rotated(i * TAU / 10) * (radius if i % 2 == 0 else radius * 0.45))
	draw_colored_polygon(points, GOLD)
	points.append(points[0])
	draw_polyline(points, Color.BLACK, 1.5)


func _draw_card(i: int) -> void:
	var card: String = battle.s.hand[Battle.PLAYER][i]
	var c: Dictionary = Cards.ALL[card]
	var rect := _card_rect(i)
	var usable: bool = battle.s.active == Battle.PLAYER and not battle.card_targets(card).is_empty()
	draw_rect(rect, Color(0.27, 0.31, 0.40) if usable else Color(0.18, 0.19, 0.22))
	if i == _selected_card:
		draw_rect(rect, Color.WHITE, false, 4)
	var ink := Color.WHITE if usable else Color.GRAY
	draw_circle(rect.position + Vector2(20, 20), 15, GOLD if usable else Color.GRAY)
	_text(str(c.cost), rect.position + Vector2(5, 27), 30, 20, Color.BLACK)
	_text(c.name, rect.position + Vector2(36, 27), rect.size.x - 42, 19, ink)
	draw_multiline_string(_font, rect.position + Vector2(10, 62), Cards.describe(card),
		HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 20, 15, -1, ink)
	if battle.would_merge(card, Battle.PLAYER):
		if i != _selected_card:
			draw_rect(rect, GOLD, false, 3)
		_text("Merges!", rect.position + Vector2(0, 132), rect.size.x, 18, GOLD)


func _text(text: String, at: Vector2, width: float, font_size: int, color: Color) -> void:
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


func _text_left(text: String, at: Vector2, font_size: int, color: Color) -> void:
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _side_color(side: int) -> Color:
	return BLUE if side == Battle.PLAYER else RED


func _tile_rect(tile: Vector2i) -> Rect2:
	return Rect2(BOARD + Vector2(tile) * TILE, Vector2(TILE - 6, TILE - 6))


func _tile_at(at: Vector2) -> Vector2i:
	var tile := Vector2i(((at - BOARD) / TILE).floor())
	return tile if battle.on_board(tile) else Vector2i(-1, -1)


func _card_rect(i: int) -> Rect2:
	return Rect2(Vector2(160 + i * (CARD.x + 12), HAND_Y), CARD)


func _add_label(rect: Rect2) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _add_button(text: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.position = rect.position
	button.size = rect.size
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	add_child(button)
	return button
