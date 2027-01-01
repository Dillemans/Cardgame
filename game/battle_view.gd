class_name BattleView
extends Control
## Shows a battle and turns clicks into actions. All rules live in battle.gd.

signal menu_requested
signal again_requested

const TILE := 92.0
const BOARD := Vector2(318, 56)
const CARD := Vector2(152, 174)
const HAND_Y := 538.0
const SIDE_PANEL := Rect2(14, 62, 288, 458)
const BLUE := Look.BLUE
const RED := Look.RED
const GOLD := Look.GOLD
const GREEN := Look.GREEN
const HURT := Look.HURT
const MOVE_ICONS := {"walk": "icons/walk", "diagonal": "icons/diagonal", "leap": "icons/leap"}
const MOVE_WORDS := {"walk": "walking", "diagonal": "diagonal", "leap": "leaping"}
## What the board says where the enemy cast a spell.
const SPELL_WORDS := {"damage": "HIT", "heal": "HEAL", "damage_all": "HIT ALL", "web": "WEB"}
## The picture guide that shows while no piece or card is picked.
const GUIDE := [
	["icons/attack", "Attack"],
	["icons/health", "Health"],
	["ring", "Green ring: can move"],
	["icons/can_attack", "Can attack from here"],
	["icons/wait", "New: ready next turn"],
	["icons/star", "Three alike merge"],
	["icons/walk", "Walks straight"],
	["icons/diagonal", "Moves diagonally"],
	["icons/leap", "Leaps over pieces"],
	["icons/range", "Shoots in a line"],
	["icons/energy", "Stand on a well: energy"],
]

var battle: Battle
var seconds_per_enemy_action := 0.6

var _selected_card := -1
var _selected_piece := -1
## Last tapped piece of either side. Touch screens have no hovering.
var _inspected_piece := -1
var _hover := Vector2i(-1, -1)
## While a piece slides, its distance from its real tile, by piece id.
var _slide := {}
## How strongly each piece that was just hit still flashes, from 1 to 0, by id.
var _flash := {}
## The same for the two bases.
var _base_flash := [0.0, 0.0]
## Destroyed pieces that are still fading out, each with "piece" and "left".
var _ghosts: Array[Dictionary] = []
## What the enemy did, kept on the board until the player does something.
var _trail: Array[Dictionary] = []
## The short explanation or turn announcement that is showing, if any.
var _note: Label
var _banner: Label
var _log_lines: Array[String] = []
## The background task in which the enemy is thinking, or -1.
var _thinking := -1
var _font := Look.FONT
var _end_button: Button
var _mulligan_button: Button
var _log_label: Label


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var sea := Look.sea()
	sea.show_behind_parent = true
	add_child(sea)
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_log_label = _add_label(Rect2(992, 102, 264, 340))
	_log_label.add_theme_font_size_override("font_size", 16)
	_log_label.clip_text = true
	_end_button = _add_button("End turn", Rect2(984, 560, 280, 110), _on_end_turn)
	_end_button.add_theme_font_size_override("font_size", 32)
	_mulligan_button = _add_button("New hand (once)\nEnemy gets +%d energy" % Battle.MULLIGAN_ENERGY,
		Rect2(984, 462, 280, 84), _on_mulligan)
	_mulligan_button.add_theme_font_size_override("font_size", 22)
	_add_button("Menu", Rect2(14, 8, 130, 46), func(): menu_requested.emit())
	_after_action()
	if battle.s.active == Battle.ENEMY:
		_run_enemy_turn()
	elif not battle.is_over():
		_announce("Your turn", BLUE)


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
				_explain(_card_rect(i), battle.why_no_card(battle.s.hand[Battle.PLAYER][i]))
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
	var selected := battle.piece_by_id(_selected_piece)
	if not selected.is_empty() and battle.on_board(tile):
		if tile == Battle.BASES[Battle.ENEMY] or (not p.is_empty() and p.owner != Battle.PLAYER):
			_explain(_tile_rect(tile), battle.why_no_attack(selected, tile))
		elif p.is_empty() and tile not in Battle.BASES:
			_explain(_tile_rect(tile), battle.why_no_move(selected))
	_deselect()
	if not p.is_empty() and p.owner == Battle.PLAYER and not was_selected:
		_selected_piece = p.id
		_explain(_tile_rect(tile), battle.why_idle(p))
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
	_trail.clear()
	_after_action()
	_run_enemy_turn()


func _run_enemy_turn() -> void:
	if not battle.is_over():
		_announce("Enemy turn", RED)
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
		_announce("Your turn", BLUE)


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
				_float_text(e.tile, e.text, GREEN if e.text.begins_with("+") else Color.WHITE)
			"energy":
				_float_text(e.tile, "+1", GOLD if e.side == Battle.PLAYER else RED, 1.8, 44)
			"merge":
				_float_text(e.tile, "Merged!", GOLD, 1.8, 26)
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
				_animate_slide(e.id, Vector2(e.from - e.to) * TILE, 0.25)
			"attack":
				var p := battle.piece_by_id(e.id)
				if not p.is_empty():
					_animate_slide(e.id, Vector2(e.tile - p.pos).normalized() * TILE * 0.4, 0.2)
	battle.events.clear()
	_log_lines = _log_lines.slice(-12)
	_refresh()


## Runs `apply` from 1 down to 0, for effects that die out.
func _fade(apply: Callable, seconds: float) -> void:
	apply.call(1.0)
	create_tween().tween_method(func(v: float):
		apply.call(v)
		queue_redraw(), 1.0, 0.0, seconds)


## A short message just above `over`, such as why something is not possible.
func _explain(over: Rect2, text: String) -> void:
	if is_instance_valid(_note):
		_note.queue_free()
	if text == "":
		return
	_note = _add_bubble(text, 20, GOLD)
	var at := Vector2(over.get_center().x - _note.size.x / 2, over.position.y - _note.size.y - 2)
	_note.position = at.clamp(Vector2(8, 8), Vector2(1272, 712) - _note.size)
	_dismiss(_note, 2.2)


func _announce(text: String, color: Color) -> void:
	if is_instance_valid(_banner):
		_banner.queue_free()
	_banner = _add_bubble(text, 40, color)
	_banner.position = BOARD + Vector2(TILE * Battle.COLUMNS - 6, TILE * Battle.ROWS - 6) / 2 - _banner.size / 2
	_dismiss(_banner, 0.9)


func _add_bubble(text: String, font_size: int, border: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	var box: StyleBoxFlat = Look.box(Look.PANEL, border, 3).duplicate()
	box.content_margin_left = 16
	box.content_margin_right = 16
	label.add_theme_stylebox_override("normal", box)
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
	shade.color = Color(0.03, 0.08, 0.16, 0.8)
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
	# Bright green when there is nothing useful left to do.
	var done := my_turn and not _anything_left()
	_end_button.add_theme_stylebox_override("normal",
		Look.box(Color("3f9b46") if done else Color("b5622a"), GREEN if done else GOLD, 4, 18))
	_end_button.add_theme_stylebox_override("hover",
		Look.box(Color("4cb454") if done else Color("cf7433"), Look.PAPER, 4, 18))
	_log_label.text = "\n".join(_log_lines)
	_mulligan_button.visible = my_turn and battle.can_mulligan()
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

	draw_texture_rect(Look.picture("board/shallows"), Rect2(BOARD - Vector2(21, 15), Vector2(680, 498)), false)
	for y in Battle.ROWS:
		for x in Battle.COLUMNS:
			_draw_tile(Vector2i(x, y), moves, attacks)
	for side in 2:
		_draw_base(side, Battle.BASES[side] in attacks)

	for p in battle.s.pieces:
		_draw_piece(p)
	for ghost in _ghosts:
		_draw_ghost(ghost)
	_draw_trail()
	if _selected_piece >= 0 and battle.s.active == Battle.PLAYER:
		_draw_attack_spots(battle.piece_by_id(_selected_piece), moves)
	_draw_previews(attacks)
	_draw_side_panel()
	_draw_bars()
	for i in battle.s.hand[Battle.PLAYER].size():
		_draw_card(i)


## Turn, decks and energy.
func _draw_bars() -> void:
	var s := battle.s
	draw_style_box(Look.box(Look.PANEL), Rect2(BOARD.x - 3, 8, TILE * Battle.COLUMNS, 38))
	_text("Turn %d  -  %s" % [s.turn, Battle.DIFFICULTY_NAMES[s.difficulty]],
		Vector2(BOARD.x + 200, 35), 238, 22, Look.PAPER)
	_text("You: %s" % Cards.DECKS[s.decks[Battle.PLAYER]].name, Vector2(BOARD.x, 34), 200, 19, BLUE)
	_text("Enemy: %s" % Cards.DECKS[s.decks[Battle.ENEMY]].name, Vector2(BOARD.x + 438, 34), 200, 19, RED)

	draw_style_box(Look.box(Look.PANEL), Rect2(14, HAND_Y, 128, CARD.y))
	_picture("icons/energy", Vector2(78, HAND_Y + 58), 104)
	# During the enemy turn this shows what the player has left, which is unused.
	_outlined(str(s.energy[Battle.PLAYER]), Vector2(78, HAND_Y + 60), 46)
	_text("Energy", Vector2(14, HAND_Y + 128), 128, 20, GOLD)
	var tiles := battle.next_turn_tile_energy()
	_text("Next turn: %d" % battle.next_turn_energy(), Vector2(14, HAND_Y + 148), 128, 16, Look.PAPER)
	if tiles > 0:
		_text("(%d from wells)" % tiles, Vector2(14, HAND_Y + 166), 128, 14, GOLD)
	draw_style_box(Look.box(Look.PANEL), Rect2(978, 62, 288, 388))
	_text_left("What happened", Vector2(992, 92), 20, GOLD)
	_text("Deck %d   Discard %d" % [s.draw[0].size(), s.discard[0].size()], Vector2(984, 700), 280, 17, Look.PAPER)


## The land shows whose side it is: you place pieces on the green tiles, the
## enemy on the red ones.
func _draw_tile(tile: Vector2i, moves: Array[Vector2i], attacks: Array[Vector2i]) -> void:
	var rect := _tile_rect(tile)
	var land := "forest" if tile.x < 2 else ("ember" if tile.x >= Battle.COLUMNS - 2 else "meadow")
	var drawn := Rect2(rect.position - Vector2(3, 3), Vector2(92, 100))
	draw_texture_rect(Look.picture("board/%s_%s" % [land, "a" if (tile.x + tile.y) % 2 == 0 else "b"]), drawn, false)
	if tile in Battle.WELLS:
		var empty := battle.piece_at(tile).is_empty()
		if not battle.wells_open():
			draw_texture_rect(Look.picture("board/well_closed"), drawn, false)
			if empty:
				_text("Turn", rect.position + Vector2(0, 40), rect.size.x, 16, Look.PAPER)
				_text(str(Battle.WELLS_OPEN_TURN), rect.position + Vector2(0, 59), rect.size.x, 20, Look.PAPER)
		else:
			# Dimmed once it has paid out this turn.
			var tint := Color(0.66, 0.66, 0.74) if tile in battle.s.paid else Color.WHITE
			draw_texture_rect(Look.picture("board/well_open"), drawn, false, tint)
			if empty:
				_outlined("+1", rect.position + Vector2(43, 42), 24)
			else:
				# A piece covers the well, so its glow moves to the edge.
				draw_style_box(Look.box(Color.TRANSPARENT, GOLD * tint, 5), rect.grow(1))
	if tile in moves:
		draw_style_box(Look.box(Color(0.72, 1.0, 0.45, 0.50), Color(0.93, 1.0, 0.72), 4), rect.grow(-1))
	if tile in attacks:
		draw_style_box(Look.box(Color(0.85, 0.05, 0.12, 0.62), Color(1.0, 0.85, 0.80), 4), rect.grow(-1))


func _draw_base(side: int, attackable: bool) -> void:
	var rect := _tile_rect(Battle.BASES[side])
	var flash: float = _base_flash[side]
	var at := rect.get_center() + Vector2(sin(flash * 30) * 5 * flash, 0)
	var castle := Rect2(at - Vector2(50, 65), Vector2(100, 109))
	var tint := Color.WHITE.lerp(Color(1.0, 0.45, 0.4), flash)
	draw_texture_rect(Look.picture("board/base_blue" if side == Battle.PLAYER else "board/base_red"), castle, false, tint)
	_picture("icons/health", at + Vector2(0, 21), 50)
	_outlined(str(battle.s.base_hp[side]), at + Vector2(0, 18), 24)
	if attackable:
		draw_style_box(Look.box(Color.TRANSPARENT, Color.WHITE, 4), rect.grow(1))
	if flash > 0:
		draw_style_box(Look.box(Color.TRANSPARENT, GOLD, 5), rect.grow(8 * (1 - flash)))


func _draw_piece(p: Dictionary) -> void:
	var center: Vector2 = _tile_rect(p.pos).get_center() + _slide.get(p.id, Vector2.ZERO)
	var flash: float = _flash.get(p.id, 0.0)
	center.x += sin(flash * 30) * 6 * flash
	var mine: bool = p.owner == Battle.PLAYER
	var tint := Color.WHITE
	if mine and battle.s.active == Battle.PLAYER and not _can_act(p):
		tint = Color(0.62, 0.62, 0.70)
	Look.draw_figure(self, p.card, p.owner, center, 92, tint)
	if mine and not battle.move_targets(p).is_empty():
		_draw_ring(center, 37, GREEN)
	if p.id == _selected_piece:
		_draw_ring(center, 41, Color.WHITE)
	# Stuck in a web: threads across the piece.
	if p.get("stuck", false):
		_picture("cards/web", center + Vector2(0, -4), 74, Color(1, 1, 1, 0.55))
	if mine and not battle.attack_targets(p).is_empty():
		_picture("icons/can_attack", center + Vector2(30, -30), 30)
	if p.merged:
		_picture("icons/star", center + Vector2(-29, -29), 32)
	if p.get("new", false) and mine:
		_picture("icons/wait", center + Vector2(30, -30), 28)
	if _selected_card >= 0 and mine and not p.merged:
		var card: String = battle.s.hand[Battle.PLAYER][_selected_card]
		if p.card == card and battle.would_merge(card, Battle.PLAYER):
			_draw_ring(center, 41, GOLD)
	var max_health := Cards.health(p.card, p.merged)
	if p.hp < max_health:
		var bar := Rect2(center + Vector2(-24, 4), Vector2(48, 6))
		draw_rect(bar.grow(2), Look.INK)
		draw_rect(bar, HURT)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * p.hp / max_health, bar.size.y)), GREEN)
	_draw_stat("icons/attack", center + Vector2(-25, 25), Cards.attack(p.card, p.merged), 42)
	_draw_stat("icons/health" if p.hp == max_health else "icons/health_hurt", center + Vector2(25, 26), p.hp, 36)
	if flash > 0:
		draw_circle(center, 39, Color(1, 1, 1, flash * 0.75))


## A bright ring with a dark edge, so that it shows on every kind of land.
func _draw_ring(center: Vector2, radius: float, color: Color) -> void:
	draw_arc(center, radius, 0, TAU, 48, Look.INK, 8, true)
	draw_arc(center, radius, 0, TAU, 48, color, 5, true)


## A number on its icon: crossed swords for attack, a heart for health.
func _draw_stat(icon: String, center: Vector2, value: int, size: float, tint := Color.WHITE) -> void:
	_picture(icon, center, size, tint)
	_outlined(str(value), center - Vector2(0, 1), int(size * 0.5) if "attack" in icon else int(size * 0.58), tint)


## A destroyed piece shrinks and fades, crossed out.
func _draw_ghost(ghost: Dictionary) -> void:
	var center: Vector2 = _tile_rect(ghost.piece.pos).get_center()
	var left: float = ghost.left
	Look.draw_figure(self, ghost.piece.card, ghost.piece.owner, center, 92 * (0.4 + 0.6 * left), Color(1, 1, 1, left))
	_draw_cross(center, 26, Color(1, 1, 1, left))


func _draw_cross(center: Vector2, radius: float, color: Color) -> void:
	for pass_color in [[Color(Look.INK, color.a), 13], [color, 7]]:
		for corner in [Vector2(radius, radius), Vector2(radius, -radius)]:
			draw_line(center - corner, center + corner, pass_color[0], pass_color[1], true)


## Arrows for where the enemy moved and what it attacked, a ring around what it
## placed, and a cross, in its owner's colour, where a piece was destroyed.
func _draw_trail() -> void:
	for e in _trail:
		match e.type:
			"move":
				var from: Vector2 = _tile_rect(e.from).get_center()
				draw_arc(from, 30, 0, TAU, 32, Color(HURT, 0.9), 4, true)
				_draw_arrow(from, _tile_rect(e.to).get_center(), 30, HURT, 7)
			"attack":
				_draw_arrow(_tile_rect(e.from).get_center(), _tile_rect(e.tile).get_center(), 22,
					Color(1.0, 0.75, 0.2), 10)
			"place", "spell":
				var rect := _tile_rect(e.tile).grow(2)
				draw_style_box(Look.box(Color.TRANSPARENT, GOLD, 4), rect)
				var word: String = "NEW" if e.type == "place" else SPELL_WORDS[e.effect]
				_draw_pill(Vector2(rect.get_center().x, rect.position.y + 4), word, Color(0.45, 0.32, 0.02), 15)
			"lost":
				_draw_cross(_tile_rect(e.tile).get_center(), 18, Color(_side_color(e.side), 0.9))


## An arrow that starts and stops `gap` short of the tile centres.
func _draw_arrow(from: Vector2, to: Vector2, gap: float, color: Color, width: float) -> void:
	var direction := (to - from).normalized()
	var start := from + direction * gap
	var tip := to - direction * gap
	var base := tip - direction * width * 2.2
	var side := direction.orthogonal() * width * 1.5
	# First slightly larger in a dark colour, as an outline.
	draw_line(start - direction * 2, base, Look.INK, width + 6, true)
	draw_colored_polygon(PackedVector2Array([tip + direction * 6, base - direction * 3 + side * 1.4,
		base - direction * 3 - side * 1.4]), Look.INK)
	draw_line(start, base, color, width, true)
	draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), color)


## Marks the tiles from which the selected piece could attack after moving.
func _draw_attack_spots(p: Dictionary, moves: Array[Vector2i]) -> void:
	for tile in moves:
		if not battle.attack_targets(p, tile).is_empty():
			_picture("icons/can_attack", _tile_rect(tile).position + Vector2(70, 16), 28)


## On every red tile, what would happen: the damage done, and the damage taken.
func _draw_previews(attacks: Array[Vector2i]) -> void:
	for tile in attacks:
		var center := _tile_rect(tile).get_center()
		var top := center + Vector2(0, -31)
		if _selected_card >= 0:
			var spell: Dictionary = Cards.ALL[battle.s.hand[Battle.PLAYER][_selected_card]]
			if spell.effect == "web":
				_draw_pill(top, "WEB", HURT, 22)
				continue
			var amount: int = spell.amount
			_draw_pill(top, "KO" if battle.piece_at(tile).hp <= amount else "-%d" % amount, HURT, 22)
			continue
		var outcome := battle.attack_outcome(battle.piece_by_id(_selected_piece), tile)
		if tile == Battle.BASES[Battle.ENEMY]:
			_draw_pill(top, "WIN!" if outcome.kills else "-%d" % outcome.damage, HURT, 22)
			continue
		_draw_pill(top, "KO" if outcome.kills else "-%d" % outcome.damage, HURT, 22)
		if outcome.taken > 0:
			_draw_pill(center + Vector2(0, -7), "you KO" if outcome.dies else "you -%d" % outcome.taken,
				Color(0.08, 0.20, 0.45), 17)


func _draw_pill(center: Vector2, text: String, color: Color, font_size: int) -> void:
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 14
	var rect := Rect2(center - Vector2(width, font_size + 5) / 2, Vector2(width, font_size + 5))
	draw_style_box(Look.box(color, Color.WHITE, 2, 8), rect)
	_text(text, Vector2(rect.position.x, center.y + font_size * 0.36), width, font_size, Color.WHITE)


## Left of the board: the picked piece or card, or else the picture guide.
func _draw_side_panel() -> void:
	var p := _shown_piece()
	var card := ""
	if _selected_card >= 0 and battle.piece_at(_hover).is_empty():
		card = battle.s.hand[Battle.PLAYER][_selected_card]
		p = {}
	elif not p.is_empty():
		card = p.card
	var left := SIDE_PANEL.position.x + 18
	var width := SIDE_PANEL.size.x - 36
	if card == "":
		draw_style_box(Look.box(Look.PANEL), SIDE_PANEL)
		_text_left("Destroy the red castle!", Vector2(left, 94), 22, RED)
		for i in GUIDE.size():
			var at := Vector2(left + 15, 122 + i * 36)
			if GUIDE[i][0] == "ring":
				_draw_ring(at, 11, GREEN)
			else:
				_picture(GUIDE[i][0], at, 30)
			_text_left(GUIDE[i][1], at + Vector2(28, 6), 18, Look.PAPER)
		return

	var c: Dictionary = Cards.ALL[card]
	var color := GOLD if p.is_empty() else _side_color(p.owner)
	draw_style_box(Look.box(Look.PANEL, color, 3), SIDE_PANEL)
	_text_left(c.name, Vector2(left, 100), 30, Look.PAPER)
	var art := Rect2(left, 138, width, 112)
	draw_texture_rect(Look.backdrop(card), art, false)
	_picture("cards/" + card, art.get_center(), 108, Color.WHITE, not p.is_empty() and p.owner == Battle.ENEMY)
	draw_style_box(Look.box(Color.TRANSPARENT, color, 3, 4), art.grow(2))
	if p.is_empty():
		_text_left("Card, costs %d energy" % c.cost, Vector2(left, 126), 17, color)
		if c.has("effect"):
			draw_multiline_string(_font, Vector2(left, 290), Cards.describe(card),
				HORIZONTAL_ALIGNMENT_LEFT, width, 21, -1, Look.PAPER)
			return
		p = {"card": card, "merged": false, "hp": c.health, "owner": Battle.NOBODY}
	else:
		_text_left(("Your" if p.owner == Battle.PLAYER else "Enemy") + (" merged piece" if p.merged else " piece"),
			Vector2(left, 126), 17, color)
	if p.merged:
		_picture("icons/star", Vector2(SIDE_PANEL.end.x - 30, 94), 38)

	var max_health := Cards.health(card, p.merged)
	var rows := [
		["icons/health" if p.hp == max_health else "icons/health_hurt", "Health", "%d / %d" % [p.hp, max_health]],
		["icons/attack", "Attack", str(Cards.attack(card, p.merged))],
		[MOVE_ICONS[c.move], "Moves", "%d %s" % [Cards.steps(card, p.merged), MOVE_WORDS[c.move]]],
		["icons/range", "Range", "1 (next to it)" if c.range == 1 else "%d in a line" % c.range],
	]
	for i in rows.size():
		var at := Vector2(left + 15, 280 + i * 40)
		_picture(rows[i][0], at, 34)
		_text_left(rows[i][1], at + Vector2(30, 7), 18, Look.MUTED)
		_text_left(rows[i][2], at + Vector2(102, 8), 21, Look.PAPER)

	if p.get("stuck", false):
		_text_left("Stuck in a web", Vector2(left + 130, 448), 16, Look.PAPER)
	if p.owner == Battle.PLAYER and battle.s.active == Battle.PLAYER:
		var can_move := not battle.move_targets(p).is_empty()
		var can_attack := not battle.attack_targets(p).is_empty()
		_text_left("Can move" if can_move else "Cannot move now", Vector2(left, 472), 19, GREEN if can_move else Look.MUTED)
		_text_left("Can attack" if can_attack else "Nothing to attack now", Vector2(left, 500), 19, RED if can_attack else Look.MUTED)


func _draw_card(i: int) -> void:
	var card: String = battle.s.hand[Battle.PLAYER][i]
	var c: Dictionary = Cards.ALL[card]
	var rect := _card_rect(i)
	var usable: bool = battle.s.active == Battle.PLAYER and not battle.card_targets(card).is_empty()
	var merges := battle.would_merge(card, Battle.PLAYER)
	var tint := Color.WHITE if usable else Color(0.55, 0.57, 0.64)
	var border := Look.TRIM * tint
	if i == _selected_card:
		border = Color.WHITE
	elif merges:
		border = GOLD
	draw_style_box(Look.box(Color("f3e3bf") * tint, border, 5 if i == _selected_card or merges else 4, 14), rect)
	var art := Rect2(rect.position + Vector2(8, 8), Vector2(rect.size.x - 16, 84))
	draw_texture_rect(Look.backdrop(card), art, false, tint)
	_picture("cards/" + card, art.get_center() + Vector2(8, 1), 82, tint)
	draw_rect(art, Look.INK * tint, false, 2)

	# The name on a ribbon.
	var ribbon := Rect2(rect.position + Vector2(5, 88), Vector2(rect.size.x - 10, 27))
	draw_style_box(Look.box(Color("1f4f78") * tint, border, 2, 7), ribbon)
	_text(c.name, ribbon.position + Vector2(0, 20), ribbon.size.x, 19, Look.PAPER if usable else Look.MUTED)

	if Cards.is_piece(card):
		var y := rect.position.y + 142
		_draw_stat("icons/attack", Vector2(rect.position.x + 29, y), c.attack, 50, tint)
		_draw_stat("icons/health", Vector2(rect.end.x - 29, y + 1), c.health, 43, tint)
		var middle := rect.get_center().x
		var lower := 0 if c.range == 1 else 13
		_picture(MOVE_ICONS[c.move], Vector2(middle - 10, y - lower), 26, tint)
		_text_left(str(c.steps), Vector2(middle + 6, y - lower + 8), 22, Look.INK)
		if c.range > 1:
			_picture("icons/range", Vector2(middle - 10, y + lower + 2), 26, tint)
			_text_left(str(c.range), Vector2(middle + 6, y + lower + 10), 22, Look.INK)
	else:
		draw_multiline_string(_font, rect.position + Vector2(10, 136), Cards.describe(card),
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 20, 16, -1, Look.INK)

	_picture("icons/energy" if c.cost <= battle.s.energy[Battle.PLAYER] else "icons/energy_off",
		rect.position + Vector2(22, 22), 50)
	_outlined(str(c.cost), rect.position + Vector2(22, 23), 25)
	if merges:
		_draw_pill(rect.position + Vector2(103, 12), "Merges!", Color(0.62, 0.38, 0.02), 17)


## A picture centred on a point.
func _picture(name: String, center: Vector2, size: float, tint := Color.WHITE, mirrored := false) -> void:
	var rect := Rect2(center - Vector2(size, size) / 2, Vector2(size, size))
	if mirrored:
		rect.size.x = -size
	draw_texture_rect(Look.picture(name), rect, false, tint)


## White text with a dark edge, centred on a point. Readable on any picture.
func _outlined(text: String, center: Vector2, font_size: int, tint := Color.WHITE) -> void:
	var at := Vector2(center.x - 50, center.y + font_size * 0.35)
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 100, font_size, maxi(5, font_size / 4), Look.INK)
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 100, font_size, tint)


func _text(text: String, at: Vector2, width: float, font_size: int, color: Color) -> void:
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


func _text_left(text: String, at: Vector2, font_size: int, color: Color) -> void:
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _side_color(side: int) -> Color:
	return Look.side_color(side)


func _tile_rect(tile: Vector2i) -> Rect2:
	return Rect2(BOARD + Vector2(tile) * TILE, Vector2(TILE - 6, TILE - 6))


func _tile_at(at: Vector2) -> Vector2i:
	var tile := Vector2i(((at - BOARD) / TILE).floor())
	return tile if battle.on_board(tile) else Vector2i(-1, -1)


func _card_rect(i: int) -> Rect2:
	return Rect2(Vector2(154 + i * (CARD.x + 12), HAND_Y), CARD)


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
