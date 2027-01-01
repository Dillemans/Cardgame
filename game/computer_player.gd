class_name ComputerPlayer
## Picks and performs one action at a time for the side whose turn it is.
## It follows the same rules as the player.
##
## Easy and Normal judge each action by itself. Hard also tries out its best
## options on an imagined copy, including the other side's reply.

## How many piece actions and card plays Hard tries out. More is smarter but slower.
const HARD_PIECE_OPTIONS := 8
const HARD_CARD_OPTIONS := 6


## Without a level, the enemy plays at the battle's difficulty.
static func act(b: Battle, level := -1) -> void:
	if level < 0:
		level = b.s.difficulty if b.s.active == Battle.ENEMY else Battle.Difficulty.NORMAL
	if b.can_mulligan() and not _can_place_piece(b):
		b.mulligan()
		return
	var done := false
	if level == Battle.Difficulty.HARD:
		done = _perform(b, _think_ahead(b))
	else:
		done = _simple_action(b)
	if not done:
		b.end_turn()


static func _simple_action(b: Battle) -> bool:
	return (_perform(b, _best(_piece_actions(b), 0.01))
		or _perform(b, _best(_card_actions(b), 0.0)))


## Returns the action with the best outcome, or {} if ending the turn is best.
static func _think_ahead(b: Battle) -> Dictionary:
	var options := _top(_piece_actions(b), HARD_PIECE_OPTIONS)
	options.append_array(_top(_card_actions(b), HARD_CARD_OPTIONS))
	var best := {}
	var best_score := _score_after_reply(b.imagine())
	for option in options:
		var imagined := b.imagine()
		if not _perform(imagined, option):
			continue
		while not imagined.is_over() and _simple_action(imagined):
			pass
		var score := _score_after_reply(imagined)
		if score > best_score:
			best_score = score
			best = option
	return best


static func _top(actions: Array[Dictionary], count: int) -> Array[Dictionary]:
	actions.sort_custom(func(x, y): return x.value > y.value)
	return actions.slice(0, count)


## Ends the imagined turn, lets the other side answer with the pieces it has on
## the board, and judges the result.
static func _score_after_reply(b: Battle) -> float:
	var side: int = b.s.active
	b.end_turn()
	while not b.is_over() and _perform(b, _best(_piece_actions(b), 0.01)):
		pass
	return _score(b, side)


static func _score(b: Battle, side: int) -> float:
	if b.is_over():
		return 10000.0 if b.s.winner == side else -10000.0
	var score: float = 2.0 * (b.s.base_hp[side] - b.s.base_hp[1 - side])
	for p in b.s.pieces:
		var health: float = float(p.hp) / Cards.health(p.card, p.merged)
		var value := _worth(p) * (1.5 + 1.5 * health)
		if p.pos in Battle.WELLS:
			value += 2.0
		value -= 0.2 * Battle.distance(p.pos, Battle.BASES[1 - p.owner])
		score += value if p.owner == side else -value
	return score


static func _can_place_piece(b: Battle) -> bool:
	for card in b.s.hand[b.s.active]:
		if Cards.is_piece(card) and not b.card_targets(card).is_empty():
			return true
	return false


static func _best(actions: Array[Dictionary], minimum: float) -> Dictionary:
	var best := {}
	for action in actions:
		if action.value > (minimum if best.is_empty() else best.value):
			best = action
	return best


static func _perform(b: Battle, action: Dictionary) -> bool:
	match action.get("do"):
		"move":
			return b.move_piece(action.id, action.tile)
		"attack":
			return b.attack(action.id, action.tile)
		"play":
			return b.play_card(action.index, action.tile)
	return false


static func _piece_actions(b: Battle) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	for p in b.s.pieces:
		if p.owner != b.s.active:
			continue
		for target in b.attack_targets(p):
			# Small bonus: if a good attack is possible now, prefer it to moving.
			actions.append({"do": "attack", "id": p.id, "tile": target,
				"value": _attack_value(b, p, p.pos, target) + 0.5})
		var stay := _place_value(b, p, p.pos)
		for tile in b.move_targets(p):
			actions.append({"do": "move", "id": p.id, "tile": tile,
				"value": _place_value(b, p, tile) - stay})
	return actions


static func _place_value(b: Battle, p: Dictionary, tile: Vector2i) -> float:
	var value := -1.0 * Battle.distance(tile, Battle.BASES[1 - p.owner])
	if tile in Battle.WELLS:
		# Staying pays next turn, stepping on it also pays now. Cheap pieces
		# are the best ones to risk there.
		value += 3.0 - 0.2 * _worth(p)
		if tile != p.pos and b.wells_open() and tile not in b.s.paid:
			value += 2.0
	var best_attack := 0.0
	for target in b.attack_targets(p, tile):
		best_attack = maxf(best_attack, _attack_value(b, p, tile, target))
	return value + best_attack


static func _attack_value(b: Battle, p: Dictionary, from: Vector2i, target: Vector2i) -> float:
	var my_attack := Cards.attack(p.card, p.merged)
	if target == Battle.BASES[1 - p.owner]:
		return 1000.0 if my_attack >= b.s.base_hp[1 - p.owner] else my_attack * 3.0
	var other := b.piece_at(target)
	var their_attack := Cards.attack(other.card, other.merged)
	var value := minf(my_attack, other.hp) * 2.0
	if Battle.distance(target, Battle.BASES[p.owner]) <= 2:
		value += 4.0
	if my_attack >= other.hp:
		value += _worth(other) * 3.0
	if b.can_hit(other, target, from):
		value -= their_attack * 1.5
		if their_attack >= p.hp:
			value -= _worth(p) * 3.0
	return value


static func _worth(p: Dictionary) -> int:
	return Cards.ALL[p.card].cost * (4 if p.merged else 1)


static func _card_actions(b: Battle) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	var hand: Array = b.s.hand[b.s.active]
	for i in hand.size():
		var c: Dictionary = Cards.ALL[hand[i]]
		for tile in b.card_targets(hand[i]):
			var value := 0.0
			if Cards.is_piece(hand[i]):
				value = c.cost * 2.0 - 0.1 * _nearest_goal(b, tile)
				if b.would_merge(hand[i], b.s.active):
					value += 4.0
			else:
				var p := b.piece_at(tile)
				if c.effect == "damage" and p.hp <= c.amount:
					value = _worth(p) * 3.0
				elif c.effect == "heal" and Cards.health(p.card, p.merged) - p.hp >= c.amount:
					value = 3.0
			actions.append({"do": "play", "index": i, "tile": tile, "value": value})
	return actions


static func _nearest_goal(b: Battle, tile: Vector2i) -> int:
	var nearest := Battle.distance(tile, Battle.BASES[1 - b.s.active])
	for well in Battle.WELLS:
		if b.piece_at(well).get("owner", Battle.NOBODY) != b.s.active:
			nearest = mini(nearest, Battle.distance(tile, well))
	return nearest
