class_name BattleView
extends Control
## Shows a battle and turns taps into actions. All rules live in battle.gd.
##
## Made for a phone held sideways. The screen stays calm: a piece shows only its
## health, and everything else appears when you tap something.

signal menu_requested
signal again_requested

## The layout is designed at this size. Wider or taller screens get more space.
const DESIGN := Vector2(1170, 540)
## The board is drawn in perspective: the far side is smaller than the near side.
const FAR := 1.34
const TILE := 111.0
const BOARD_TOP := 50.0
const BOARD_HEIGHT := 322.0
const CARD_WIDTH := 100.0
const CARD_STEP := 112.0
const DOT := Color("bfe6ff")
const DANGER := Color("ff6a4a")
const DONE := Color(0.5, 0.48, 0.58)
const HEAL := Color("8effa0")
## What the board says where the enemy cast a spell.
const SPELL_WORDS := {"damage": "Hit", "heal": "Heal", "damage_all": "Hit all", "web": "Web"}
const MOVE_WORDS := {"walk": "Walks %d", "diagonal": "Dashes %d diagonally", "leap": "Leaps %d"}
const HELP := "Destroy the red castle.

Tap a card, then a tile on your blue side.
Tap a champion, then a blue dot to move or a red target to attack. Orange dot: you can attack from there.
Before you attack you see what they lose in red and what you lose in blue.

Bright champions can still act. Golden wells give energy from turn 3.
Three of the same merge into one strong champion."

var battle: Battle
var seconds_per_enemy_action := 0.6

var _selected_card := -1
var _selected_piece := -1
## Last tapped piece of either side: its card is shown large.
var _inspected_piece := -1
## While a piece slides, how far it is from its real tile, in tiles, by id.
var _slide := {}
## How strongly each piece that was just hit still flashes, from 1 to 0, by id.
var _flash := {}
## The same for the two bases.
var _base_flash := [0.0, 0.0]
## Destroyed pieces that are still fading out, each with "piece" and "left".
var _ghosts: Array[Dictionary] = []
## Shots and bursts of light, each with "from", "to", "color" and "left".
var _sparks: Array[Dictionary] = []
## What the enemy did, kept on the board until the player does something.
var _trail: Array[Dictionary] = []
## The short explanation or turn announcement that is showing, if any.
var _note: Label
var _banner: Label
var _log_lines: Array[String] = []
## The background task in which the enemy is thinking, or -1.
var _thinking := -1
var _end_button: Button
var _mulligan_button: Button
var _menu_button: Button
var _pause: Control
var _result: Control


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_end_button = _add_button(self, "End turn", 25, _on_end_turn)
	_mulligan_button = _add_button(self, "New hand\nEnemy gets +%d energy" % Battle.MULLIGAN_ENERGY, 17, _on_mulligan)
	_menu_button = _add_button(self, "Menu", 20, _show_pause)
	resized.connect(_place_buttons)
	_place_buttons()
	_after_action()
	if battle.s.active == Battle.ENEMY:
		_run_enemy_turn()
	elif not battle.is_over():
		_announce("Your turn", Look.PLAYER_GLOW)


func _place_buttons() -> void:
	var corner := size - Vector2(36, 32)
	_end_button.size = Vector2(150, 70)
	_end_button.position = corner - _end_button.size
	_mulligan_button.size = Vector2(190, 62)
	_mulligan_button.position = corner - Vector2(190, 146)
	_menu_button.size = Vector2(84, 46)
	_menu_button.position = Vector2(28, 18)
	queue_redraw()


# --- Where things are on the screen ---

func _board_offset() -> Vector2:
	var extra := (size - DESIGN).max(Vector2.ZERO)
	return Vector2(extra.x / 2, extra.y * 0.45)


## From board tiles, where (0, 0) is the far left corner, to the screen.
func _project(at: Vector2) -> Vector2:
	var near := _scale_at(at.y)
	var down := (near - 1 / FAR) / (1 - 1 / FAR)
	return _board_offset() + Vector2(DESIGN.x / 2 + (at.x - Battle.COLUMNS / 2.0) * TILE * near,
		BOARD_TOP + down * BOARD_HEIGHT)


## How large things are this far down the board, 1 at the near edge.
func _scale_at(row: float) -> float:
	return 1 / (FAR - (FAR - 1) * row / Battle.ROWS)


func _center(tile: Vector2i) -> Vector2:
	return _project(Vector2(tile) + Vector2(0.5, 0.5))


func _tile_corners(tile: Vector2i, inset: float) -> PackedVector2Array:
	var near := 1 - inset
	var at := Vector2(tile)
	return PackedVector2Array([_project(at + Vector2(inset, inset)), _project(at + Vector2(near, inset)),
		_project(at + Vector2(near, near)), _project(at + Vector2(inset, near))])


## The point where a piece stands.
func _foot(at: Vector2) -> Vector2:
	return _project(at + Vector2(0.5, 0.5)) + Vector2(0, 16 * _scale_at(at.y + 0.5))


## The tapped tile. Pieces stand up from their tile, so they are checked first.
func _tile_at(at: Vector2) -> Vector2i:
	for row in range(Battle.ROWS - 1, -1, -1):
		for column in Battle.COLUMNS:
			var tile := Vector2i(column, row)
			if tile not in Battle.BASES and battle.piece_at(tile).is_empty():
				continue
			var near := _scale_at(row + 0.5)
			var foot := _foot(Vector2(tile))
			if Rect2(foot - Vector2(36, 54) * near, Vector2(72, 64) * near).has_point(at):
				return tile
	for column in Battle.COLUMNS:
		for row in Battle.ROWS:
			if Geometry2D.is_point_in_polygon(at, _tile_corners(Vector2i(column, row), 0)):
				return Vector2i(column, row)
	return Vector2i(-1, -1)


func _card_center(i: int) -> Vector2:
	var middle: float = (battle.s.hand[Battle.PLAYER].size() - 1) / 2.0
	var lift := 14.0 if i == _selected_card else 0.0
	return Vector2(size.x / 2 + (i - middle) * CARD_STEP, size.y - 76 + pow(i - middle, 2) - lift)


func _card_rect(i: int) -> Rect2:
	var card_size := Vector2(CARD_STEP, CARD_WIDTH * 1.4 + 14)
	return Rect2(_card_center(i) - card_size / 2, card_size)


func _gem_center() -> Vector2:
	return Vector2(100, size.y - 70)


# --- Input ---

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_click(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_deselect()
			_inspected_piece = -1
			_refresh()


func _click(at: Vector2) -> void:
	var tile := _tile_at(at)
	_inspected_piece = battle.piece_at(tile).get("id", -1)
	_refresh()
	if at.distance_to(_gem_center()) < 56:
		var wells := battle.next_turn_tile_energy()
		_explain(_gem_center() - Vector2(0, 50), "Energy. Next turn: %d" % battle.next_turn_energy()
			+ (" (%d from wells)" % wells if wells > 0 else ""))
		return
	if battle.is_over() or battle.s.active != Battle.PLAYER:
		return
	for i in battle.s.hand[Battle.PLAYER].size():
		if _card_rect(i).has_point(at):
			var was_picked: bool = _selected_card == i
			_deselect()
			_inspected_piece = -1
			if not was_picked:
				_selected_card = i
				_explain(_card_center(i) - Vector2(0, 72), battle.why_no_card(battle.s.hand[Battle.PLAYER][i]))
			_refresh()
			return
	if _selected_card >= 0 and battle.play_card(_selected_card, tile):
		_deselect()
		_inspected_piece = -1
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
			_inspected_piece = -1
			_after_action()
			return
	var p := battle.piece_at(tile)
	var was_selected: bool = not p.is_empty() and p.id == _selected_piece
	var selected := battle.piece_by_id(_selected_piece)
	if not selected.is_empty() and battle.on_board(tile):
		if tile == Battle.BASES[Battle.ENEMY] or (not p.is_empty() and p.owner != Battle.PLAYER):
			_explain(_above(tile), battle.why_no_attack(selected, tile))
		elif p.is_empty() and tile not in Battle.BASES:
			_explain(_above(tile), battle.why_no_move(selected))
	_deselect()
	if was_selected:
		_inspected_piece = -1
	elif not p.is_empty() and p.owner == Battle.PLAYER:
		_selected_piece = p.id
		_explain(_above(tile), battle.why_idle(p))
	_refresh()


## Just above a piece on this tile.
func _above(tile: Vector2i) -> Vector2:
	return _foot(Vector2(tile)) - Vector2(0, 62 * _scale_at(tile.y + 0.5))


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
	_trail.clear()
	_after_action()
	_run_enemy_turn()


func _run_enemy_turn() -> void:
	if not battle.is_over():
		_announce("Enemy turn", Look.ENEMY_GLOW)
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
	if not battle.is_over():
		_announce("Your turn", Look.PLAYER_GLOW)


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
		if e.type in ["move", "attack", "place", "spell"]:
			if e.side == Battle.PLAYER:
				_trail.clear()
			else:
				_trail.append(e)
		match e.type:
			"log":
				_log_lines.append(e.text)
			"number":
				_float_text(e.tile, e.text, HEAL if e.text.begins_with("+") else Color.WHITE)
				if e.text.begins_with("+"):
					_add_spark(_center(e.tile), _center(e.tile), HEAL)
			"energy":
				_float_text(e.tile, "+1", Look.GOLD if e.side == Battle.PLAYER else Look.ENEMY_GLOW, 1.6, 40)
			"merge":
				_float_text(e.tile, "Merged!", Look.GOLD, 1.8, 30)
				_add_spark(_center(e.tile), _center(e.tile), Look.GOLD, 0.9)
			"place":
				_add_spark(_center(e.tile), _center(e.tile), Look.glow_color(e.side))
			"hit":
				_fade(func(v): _flash[e.id] = v, 0.45)
			"base_hit":
				_fade(func(v): _base_flash[e.side] = v, 0.6)
			"destroyed":
				if battle.s.active == Battle.ENEMY:
					_trail.append({"type": "lost", "tile": e.piece.pos, "side": e.piece.owner})
				var ghost := {"piece": e.piece, "left": 1.0}
				_ghosts.append(ghost)
				_fade(func(v):
					ghost.left = v
					if v <= 0.0:
						_ghosts.erase(ghost), 0.8)
			"move":
				_animate_slide(e.id, Vector2(e.from - e.to), 0.25)
			"attack":
				_add_spark(_center(e.from), _center(e.tile), Look.glow_color(e.side))
				var p := battle.piece_by_id(e.id)
				if not p.is_empty():
					_animate_slide(e.id, Vector2(e.tile - p.pos).normalized() * 0.45, 0.25)
	battle.events.clear()
	_log_lines = _log_lines.slice(-5)
	_refresh()


## Runs `apply` from 1 down to 0, for effects that die out.
func _fade(apply: Callable, seconds: float) -> void:
	apply.call(1.0)
	create_tween().tween_method(func(v: float):
		apply.call(v)
		queue_redraw(), 1.0, 0.0, seconds)


func _add_spark(from: Vector2, to: Vector2, color: Color, seconds := 0.5) -> void:
	var spark := {"from": from, "to": to, "color": color, "left": 1.0}
	_sparks.append(spark)
	_fade(func(v):
		spark.left = v
		if v <= 0.0:
			_sparks.erase(spark), seconds)


## A short message just above a point, such as why something is not possible.
func _explain(over: Vector2, words: String) -> void:
	if is_instance_valid(_note):
		_note.queue_free()
	if words == "":
		return
	_note = _add_bubble(words, 20, Look.GOLD)
	_note.position = (over - Vector2(_note.size.x / 2, _note.size.y)).clamp(Vector2(8, 8), size - _note.size - Vector2(8, 8))
	_dismiss(_note, 2.2)


func _announce(words: String, color: Color) -> void:
	if is_instance_valid(_banner):
		_banner.queue_free()
	_banner = _add_bubble(words, 34, color)
	_banner.position = _project(Vector2(3.5, 2.2)) - _banner.size / 2
	_dismiss(_banner, 0.8)


func _add_bubble(words: String, font_size: int, border: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", font_size)
	var style := Look.box(Look.PANEL, border)
	style.content_margin_left = 18
	style.content_margin_right = 18
	label.add_theme_stylebox_override("normal", style)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.reset_size()
	return label


func _dismiss(label: Label, after: float) -> void:
	var tween := label.create_tween()
	tween.tween_interval(after)
	tween.tween_property(label, "modulate:a", 0.0, 0.3)
	tween.tween_callback(label.queue_free)


func _animate_slide(id: int, from: Vector2, seconds: float) -> void:
	_slide[id] = from
	create_tween().tween_method(func(offset: Vector2):
		_slide[id] = offset
		queue_redraw(), from, Vector2.ZERO, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _float_text(tile: Vector2i, words: String, color: Color, seconds := 1.0, font_size := 36) -> void:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Look.INK)
	label.add_theme_constant_override("outline_size", 10)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.reset_size()
	label.position = _center(tile) - Vector2(label.size.x / 2, 62)
	var tween := create_tween()
	tween.tween_property(label, "position:y", label.position.y - 40, seconds)
	tween.parallel().tween_property(label, "modulate:a", 0.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(label.queue_free)


# --- Screens over the battle ---

func _show_result() -> void:
	var won: bool = battle.s.winner == Battle.PLAYER
	_result = _add_overlay("Victory" if won else "Defeat", Look.GOLD if won else Look.ENEMY_GLOW,
		("You won on %s" if won else "You lost this one on %s") % Battle.DIFFICULTY_NAMES[battle.s.difficulty],
		[["Play again", func(): again_requested.emit()], ["Main menu", func(): menu_requested.emit()]])


func _show_pause() -> void:
	if is_instance_valid(_pause) or battle.is_over():
		return
	var s := battle.s
	var words := "Turn %d on %s.  %s against %s.\n\n%s" % [s.turn, Battle.DIFFICULTY_NAMES[s.difficulty],
		Cards.DECKS[s.decks[Battle.PLAYER]].name, Cards.DECKS[s.decks[Battle.ENEMY]].name, HELP]
	if not _log_lines.is_empty():
		words += "\n\nLast: " + ".  ".join(_log_lines.slice(-3)) + "."
	_pause = _add_overlay("Paused", Look.GOLD, words,
		[["Continue", func(): _pause.queue_free()], ["Main menu", func(): menu_requested.emit()]])


func _add_overlay(title: String, color: Color, words: String, buttons: Array) -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.05, 0.88)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.custom_minimum_size.x = 760
	center.add_child(column)
	for part in [[title, 46, color], [words, 19, Look.CREAM]]:
		var label := Label.new()
		label.text = part[0]
		label.add_theme_font_size_override("font_size", part[1])
		label.add_theme_color_override("font_color", part[2])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	column.add_child(row)
	for b in buttons:
		_add_button(row, b[0], 22, b[1]).custom_minimum_size = Vector2(190, 60)
	return shade


func _refresh() -> void:
	var my_turn: bool = battle.s.active == Battle.PLAYER
	_end_button.disabled = not my_turn or battle.is_over()
	_end_button.text = "End turn" if my_turn else "Enemy..."
	# It lights up when there is nothing useful left to do.
	var done := my_turn and not _anything_left()
	_end_button.add_theme_stylebox_override("normal", Look.box(Color("c23a52") if done else Color("6a1c34"),
		Color("fff0c0") if done else Look.GOLD, 4 if done else 2))
	# An enemy's large card needs the same corner.
	_mulligan_button.visible = my_turn and battle.can_mulligan() \
		and battle.piece_by_id(_inspected_piece).get("owner", Battle.PLAYER) == Battle.PLAYER
	queue_redraw()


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
	Look.hall(self, size)
	var moves: Array[Vector2i] = []
	var attacks: Array[Vector2i] = []
	var hand: Array = battle.s.hand[Battle.PLAYER]
	if battle.s.active == Battle.PLAYER and not battle.is_over():
		if _selected_card >= 0:
			if Cards.ALL[hand[_selected_card]].get("effect", "heal") != "heal":
				attacks = battle.card_targets(hand[_selected_card])
			else:
				moves = battle.card_targets(hand[_selected_card])
		elif _selected_piece >= 0:
			var p := battle.piece_by_id(_selected_piece)
			moves = battle.move_targets(p)
			attacks = battle.attack_targets(p)

	_draw_board(moves)
	_draw_trail_floor()
	# Far pieces first, so that near ones stand in front of them.
	for row in Battle.ROWS:
		for side in 2:
			if Battle.BASES[side].y == row:
				_draw_base(side)
		for p in battle.s.pieces:
			if p.pos.y == row:
				_draw_piece(p)
		for ghost in _ghosts:
			if ghost.piece.pos.y == row:
				Look.shield(self, ghost.piece.card, ghost.piece.owner, _foot(Vector2(ghost.piece.pos)),
					_scale_at(row + 0.5) * (0.5 + 0.5 * ghost.left), Color(1, 1, 1, ghost.left))
	# The numbers come last, so that no piece hides them.
	for side in 2:
		var castle: Vector2i = Battle.BASES[side]
		Look.health(self, _foot(Vector2(castle)), 17 * _scale_at(castle.y + 0.5), battle.s.base_hp[side],
			Battle.BASE_HEALTH, side)
	for p in battle.s.pieces:
		var at: Vector2 = Vector2(p.pos) + _slide.get(p.id, Vector2.ZERO)
		Look.health(self, _foot(at), 13 * _scale_at(at.y + 0.5), p.hp, Cards.health(p.card, p.merged), p.owner,
			Color.WHITE if _is_ready(p) else DONE)
	_draw_trail()
	_draw_move_dots(moves)
	_draw_targets(attacks)
	for spark in _sparks:
		_draw_spark(spark)

	for i in hand.size():
		if i != _selected_card:
			_draw_hand_card(i)
	if _selected_card >= 0:
		_draw_hand_card(_selected_card)
	var energy: int = battle.s.energy[Battle.PLAYER]
	Look.glow(self, _gem_center(), Vector2(190, 190), Color(1, 0.68, 0.2, 0.55))
	Look.gem(self, _gem_center(), 46, str(energy), energy > 0 or battle.s.active == Battle.PLAYER)
	_draw_details()


func _draw_board(moves: Array[Vector2i]) -> void:
	var corners := PackedVector2Array([_project(Vector2(-0.1, -0.1)), _project(Vector2(7.1, -0.1)),
		_project(Vector2(7.1, 5.1)), _project(Vector2(-0.1, 5.1))])
	var base := corners.duplicate()
	for i in 4:
		base[i] += Vector2(0, 15)
	draw_colored_polygon(base, Color("05020a"))
	draw_colored_polygon(corners, Color("140a1e"))
	Look.gold_line(self, corners, 4)
	var placing := _selected_card >= 0 and not moves.is_empty() \
		and Cards.is_piece(battle.s.hand[Battle.PLAYER][_selected_card])
	for row in Battle.ROWS:
		for column in Battle.COLUMNS:
			var tile := Vector2i(column, row)
			var color := Color("1d2c60") if column < 2 else (Color("4c1529") if column >= 5 else Color("2b1c3a"))
			if placing and tile in moves:
				color = Color("2f5fc4")
			var points := _tile_corners(tile, 0.045)
			draw_polygon(points, PackedColorArray([color.lightened(0.07), color.lightened(0.07), color, color]))
			points.append(points[0])
			draw_polyline(points, Color(DOT, 0.9) if placing and tile in moves else Color(Look.GOLD, 0.28), 1.5, true)
	for tile in Battle.WELLS:
		_draw_well(tile)


func _draw_well(tile: Vector2i) -> void:
	var at := _center(tile)
	var near := _scale_at(tile.y + 0.5)
	var open := battle.wells_open()
	# Dimmed once it has paid out this turn.
	var strength: float = (0.45 if tile in battle.s.paid else 1.0) if open else 0.0
	if open:
		Look.glow(self, at, Vector2(150, 92) * near, Color(1, 0.7, 0.22, 0.75 * strength))
	draw_set_transform(at, 0, Vector2(1, 0.56))
	draw_arc(Vector2.ZERO, 32 * near, 0, TAU, 40, Look.GOLD if open else Look.GOLD_DARK, 3, true)
	draw_set_transform(Vector2.ZERO)
	if battle.piece_at(tile).is_empty():
		Look.gem(self, at - Vector2(0, 8 * near), 15 * near, "" if open else str(Battle.WELLS_OPEN_TURN), open)


func _draw_base(side: int) -> void:
	var tile: Vector2i = Battle.BASES[side]
	var flash: float = _base_flash[side]
	var near := _scale_at(tile.y + 0.5)
	var foot := _foot(Vector2(tile)) + Vector2(sin(flash * 30) * 7 * flash, 0)
	var light := Look.glow_color(side)
	Look.glow(self, foot - Vector2(0, 8), Vector2(150, 70) * near, Color(light, 0.7))
	var outline := PackedVector2Array()
	for v in [[-1, 0], [-1, -62], [-0.72, -88], [-0.44, -62], [-0.44, -76], [0, -116], [0.44, -76], [0.44, -62],
			[0.72, -88], [1, -62], [1, 0], [0.5, 8], [-0.5, 8]]:
		outline.append(foot + Vector2(v[0] * 42, v[1]) * near)
	var colors := PackedColorArray()
	for v in outline:
		colors.append(Look.dark_color(side).darkened(0.5).lerp(light, clampf((foot.y - v.y) / 150 / near, 0, 1)).lerp(Color.WHITE, flash * 0.7))
	draw_polygon(outline, colors)
	Look.gold_line(self, outline, 2)
	Look.glow(self, foot - Vector2(0, 40) * near, Vector2(64, 84) * near, light)
	draw_circle(foot - Vector2(0, 78) * near, 6 * near, light.lightened(0.4), true, -1, true)
	draw_rect(Rect2(foot - Vector2(9, 48) * near, Vector2(18, 30) * near), light.lightened(0.4))
	draw_circle(foot - Vector2(0, 48) * near, 9 * near, light.lightened(0.4), true, -1, true)


## Your pieces that are done for this turn go dark.
func _is_ready(p: Dictionary) -> bool:
	return p.owner == Battle.ENEMY or battle.s.active != Battle.PLAYER or _can_act(p)


func _draw_piece(p: Dictionary) -> void:
	var at: Vector2 = Vector2(p.pos) + _slide.get(p.id, Vector2.ZERO)
	var near := _scale_at(at.y + 0.5)
	var flash: float = _flash.get(p.id, 0.0)
	var foot := _foot(at) + Vector2(sin(flash * 30) * 6 * flash, 0)
	var mine: bool = p.owner == Battle.PLAYER
	var ready := _is_ready(p)
	var tint := Color.WHITE if ready else DONE
	Look.glow(self, foot - Vector2(0, 4), Vector2(120, 48) * near, Color(Look.glow_color(p.owner), 0.75 if ready else 0.25))
	var ring := Color.TRANSPARENT
	if p.id == _selected_piece:
		ring = Color.WHITE
	elif _selected_card >= 0 and mine and not p.merged:
		var card: String = battle.s.hand[Battle.PLAYER][_selected_card]
		if p.card == card and battle.would_merge(card, Battle.PLAYER):
			ring = Look.GOLD
	if ring.a > 0:
		draw_set_transform(foot - Vector2(0, 5 * near), 0, Vector2(1, 0.36))
		draw_arc(Vector2.ZERO, 46 * near, 0, TAU, 48, ring, 5, true)
		draw_set_transform(Vector2.ZERO)
	# Merged pieces are a little larger and wear a star.
	var body := near * (1.1 if p.merged else 1.0)
	Look.shield(self, p.card, p.owner, foot, body, tint)
	if p.get("stuck", false):
		for i in 4:
			var spoke := Vector2.RIGHT.rotated(i * PI / 4 + 0.3) * 32 * body
			var middle := foot - Vector2(0, 34 * body)
			draw_line(middle - spoke, middle + spoke, Color(0.95, 0.85, 1, 0.7), 1.5, true)
			draw_arc(middle, (8 + i * 7) * body, 0, TAU, 8, Color(0.95, 0.85, 1, 0.55), 1.5, true)
	if p.merged:
		Look.star(self, foot - Vector2(0, 64 * body), 11 * near)
	if flash > 0:
		Look.glow(self, foot - Vector2(0, 40 * near), Vector2(150, 150) * near, Color(1, 1, 1, flash))


func _draw_move_dots(moves: Array[Vector2i]) -> void:
	# Placing a piece lights up whole tiles instead.
	var card: String = battle.s.hand[Battle.PLAYER][_selected_card] if _selected_card >= 0 else ""
	if card != "" and Cards.is_piece(card):
		return
	for tile in moves:
		var near := _scale_at(tile.y + 0.5)
		var at := _center(tile)
		var color := DOT
		if card != "": # Healing: mark the piece itself.
			_draw_target(tile, HEAL)
			_draw_pill(_above(tile), "+%d" % Cards.ALL[card].amount, Color("1c6a3a"))
			continue
		if not battle.attack_targets(battle.piece_by_id(_selected_piece), tile).is_empty():
			color = Color("ffa04a")
		Look.glow(self, at, Vector2(64, 40) * near, Color(color, 0.8))
		draw_set_transform(at, 0, Vector2(1, 0.6))
		draw_circle(Vector2.ZERO, 10 * near, color, true, -1, true)
		draw_set_transform(Vector2.ZERO)


## On every target, what would happen: the damage done, and the damage taken.
func _draw_targets(attacks: Array[Vector2i]) -> void:
	for tile in attacks:
		_draw_target(tile, DANGER)
		var words := ""
		if _selected_card >= 0:
			var spell: Dictionary = Cards.ALL[battle.s.hand[Battle.PLAYER][_selected_card]]
			if spell.effect == "web":
				words = "Web"
			else:
				words = "KO" if battle.piece_at(tile).hp <= spell.amount else "-%d" % spell.amount
			_draw_pill(_above(tile), words, Look.ENEMY_DARK)
			continue
		var outcome := battle.attack_outcome(battle.piece_by_id(_selected_piece), tile)
		if outcome.kills:
			words = "Win!" if tile == Battle.BASES[Battle.ENEMY] else "KO"
		else:
			words = "-%d" % outcome.damage
		# Side by side: what they lose in red, what you lose in blue.
		var apart := Vector2(24 if outcome.taken > 0 else 0, 0)
		_draw_pill(_above(tile) - apart, words, Look.ENEMY_DARK)
		if outcome.taken > 0:
			_draw_pill(_above(tile) + apart, "KO" if outcome.dies else "-%d" % outcome.taken, Look.PLAYER_DARK)


func _draw_target(tile: Vector2i, color: Color) -> void:
	var near := _scale_at(tile.y + 0.5)
	var at := _foot(Vector2(tile)) - Vector2(0, 5 * near)
	Look.glow(self, at, Vector2(150, 64) * near, Color(color, 0.9))
	draw_set_transform(at, 0, Vector2(1, 0.36))
	draw_arc(Vector2.ZERO, 48 * near, 0, TAU, 48, color, 6, true)
	draw_set_transform(Vector2.ZERO)


func _draw_pill(center: Vector2, words: String, color: Color) -> void:
	var width := Look.FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 18
	draw_style_box(Look.box(color, Color.WHITE, 2, 13), Rect2(center - Vector2(width / 2, 13), Vector2(width, 26)))
	Look.text(self, words, center, 20, Color.WHITE, false)


## Where enemy pieces came from, drawn under the pieces.
func _draw_trail_floor() -> void:
	for e in _trail:
		if e.type == "move":
			var from := _center(e.from)
			var to := _center(e.to)
			draw_set_transform(from, 0, Vector2(1, 0.56))
			draw_arc(Vector2.ZERO, 20, 0, TAU, 32, Color(Look.ENEMY_GLOW, 0.8), 2.5, true)
			draw_set_transform(Vector2.ZERO)
			draw_dashed_line(from + (to - from).normalized() * 20, to, Color(Look.ENEMY_GLOW, 0.8), 3, 9, true, true)


## What the enemy attacked, cast, placed and destroyed.
func _draw_trail() -> void:
	for e in _trail:
		match e.type:
			"attack":
				_draw_arrow(_center(e.from), _center(e.tile))
			"place":
				Look.text(self, "new", _above(e.tile) - Vector2(0, 4), 18, Look.GOLD)
			"spell":
				_draw_pill(_above(e.tile), SPELL_WORDS[e.effect], Color("5a2a86"))
			"lost":
				var at := _center(e.tile)
				for corner in [Vector2(14, 10), Vector2(14, -10)]:
					draw_line(at - corner, at + corner, Look.INK, 9, true)
					draw_line(at - corner, at + corner, Look.glow_color(e.side), 5, true)


func _draw_arrow(from: Vector2, to: Vector2) -> void:
	var direction := (to - from).normalized()
	var start := from + direction * 24
	var tip := to - direction * 18
	var neck := tip - direction * 16
	var side := direction.orthogonal() * 11
	draw_line(start, neck, Look.INK, 9, true)
	draw_colored_polygon(PackedVector2Array([tip + direction * 4, neck + side * 1.35 - direction * 2, neck - side * 1.35 - direction * 2]), Look.INK)
	draw_line(start, neck, Look.GOLD, 5, true)
	draw_colored_polygon(PackedVector2Array([tip, neck + side, neck - side]), Look.GOLD)


func _draw_spark(spark: Dictionary) -> void:
	var left: float = spark.left
	var to: Vector2 = spark.to - Vector2(0, 24)
	if spark.from != spark.to:
		# The shot crosses in the first part, then bursts.
		var from: Vector2 = spark.from - Vector2(0, 24)
		var head := from.lerp(to, minf(1.0, (1 - left) * 2.5))
		draw_line(from.lerp(head, 0.5), head, Color(spark.color, left), 10 * left + 2, true)
		draw_line(from.lerp(head, 0.5), head, Color(1, 1, 1, left), 4 * left + 1, true)
		if left > 0.6:
			Look.glow(self, head, Vector2(70, 70), Color.WHITE)
			return
	var spread := 1 - left
	Look.glow(self, to, Vector2(220, 180) * (0.5 + spread), Color(spark.color, left))
	for i in 9:
		var ray := Vector2.from_angle(i * TAU / 9 + 0.4)
		draw_line(to + ray * 70 * spread, to + ray * (18 + 86 * spread), Color(1, 1, 1, left), 3 * left + 0.5, true)


func _draw_hand_card(i: int) -> void:
	var card: String = battle.s.hand[Battle.PLAYER][i]
	var middle: float = (battle.s.hand[Battle.PLAYER].size() - 1) / 2.0
	var usable: bool = battle.s.active == Battle.PLAYER and not battle.card_targets(card).is_empty()
	var center := _card_center(i)
	var merges: bool = usable and battle.would_merge(card, Battle.PLAYER)
	if merges or i == _selected_card:
		Look.glow(self, center, Vector2(200, 260), Color(1, 0.8, 0.35, 0.9) if merges else Color(0.75, 0.9, 1, 0.9))
	Look.card(self, card, center, CARD_WIDTH, (i - middle) * 0.035, usable,
		Color.WHITE if i == _selected_card else Look.GOLD)
	if merges:
		Look.star(self, center - Vector2(-36, 62), 12)


## The tapped card or piece, large, with its numbers in words.
func _draw_details() -> void:
	var p := battle.piece_by_id(_selected_piece if _selected_piece >= 0 else _inspected_piece)
	var card: String = p.get("card", "")
	if _selected_card >= 0:
		p = {}
		card = battle.s.hand[Battle.PLAYER][_selected_card]
	if card == "":
		return
	var enemy: bool = p.get("owner", Battle.PLAYER) == Battle.ENEMY
	var merged: bool = p.get("merged", false)
	var center := Vector2(size.x - 104 if enemy else 104.0, 184 + _board_offset().y)
	Look.card(self, card, center, 148, 0, true, Look.glow_color(Battle.ENEMY) if enemy else Look.GOLD)
	if merged:
		Look.star(self, center + Vector2(58, -92), 17)
	var panel := Rect2(center + Vector2(-88, 108), Vector2(176, 92))
	draw_style_box(Look.box(Look.PANEL, Look.GOLD_DARK), panel)
	if not Cards.is_piece(card):
		draw_multiline_string(Look.FONT, panel.position + Vector2(10, 34), Cards.describe(card),
			HORIZONTAL_ALIGNMENT_CENTER, panel.size.x - 20, 18, -1, Look.CREAM)
		return
	var c: Dictionary = Cards.ALL[card]
	var full := Cards.health(card, merged)
	var life := str(full) if p.is_empty() or p.hp == full else "%d/%d" % [p.hp, full]
	var columns := [["attack", str(Cards.attack(card, merged)), Color("ff9a3d")], ["health", life, Color("6fe08a")]]
	for i in 2:
		var x := panel.position.x + panel.size.x * (0.27 + 0.46 * i)
		Look.text(self, columns[i][1], Vector2(x, panel.position.y + 20), 28, columns[i][2], false)
		Look.text(self, columns[i][0], Vector2(x, panel.position.y + 41), 16, Look.MUTED, false)
	var words: String = MOVE_WORDS[c.move] % Cards.steps(card, merged)
	Look.text(self, words, Vector2(center.x, panel.position.y + (62 if c.range > 1 else 70)), 17, Look.CREAM, false)
	if c.range > 1:
		Look.text(self, "Shoots %d tiles far" % c.range, Vector2(center.x, panel.position.y + 81), 17, Look.CREAM, false)


func _add_button(parent: Control, words: String, font_size: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
