class_name ComputerPlayer
## Picks one action at a time for the side whose turn it is.
## It follows the same rules as the player and never uses hidden cards.
##
## Easy and Normal judge each action by itself.
## Hard tries out its best options on an imagined copy, including the reply.
## Expert compares whole turns, values unfinished merges, and expects the worse
## of two kinds of reply.

const HARD := {"pieces": 8, "cards": 6, "pair": 0.0, "worst": false, "follow": false, "two": 0}
static var EXPERT := HARD
## How attractive one point of base damage is when judging a single attack.
const RUSH := 3.0
const BOARD_FIRST := 1.0


## Without a level, the enemy plays at the battle's difficulty.
static func act(b: Battle, level := -1) -> void:
	perform(b, choose(b, level))


## Decides what to do without changing the battle.
static func choose(b: Battle, level := -1) -> Dictionary:
	if level < 0:
		level = b.s.difficulty if b.s.active == Battle.ENEMY else Battle.Difficulty.NORMAL
	if b.can_mulligan() and not _can_place_piece(b):
		return {"do": "mulligan"}
	match level:
		Battle.Difficulty.EXPERT:
			return _think_ahead(b, EXPERT)
		Battle.Difficulty.HARD:
			return _think_ahead(b, HARD)
	return _simple_choice(b, RUSH)


## An empty action ends the turn.
static func perform(b: Battle, action: Dictionary) -> bool:
	match action.get("do"):
		"move":
			return b.move_piece(action.id, action.tile)
		"attack":
			return b.attack(action.id, action.tile)
		"play":
			return b.play_card(action.index, action.tile)
		"mulligan":
			return b.mulligan()
	return b.end_turn()


static func _simple_choice(b: Battle, rush: float) -> Dictionary:
	var action := _best(_piece_actions(b, rush), 0.01)
	return action if not action.is_empty() else _best(_card_actions(b), 0.0)


## Returns the action with the best outcome, or {} if ending the turn is best.
static func _think_ahead(b: Battle, cfg: Dictionary) -> Dictionary:
	var best := {}
	var best_score := _judge(b.imagine(), cfg)
	var tried: Array[Dictionary] = []
	for option in _options(b, cfg):
		var imagined := b.imagine()
		if not perform(imagined, option):
			continue
		var score := _judge(_finish_turn(imagined.imagine()), cfg)
		tried.append({"option": option, "after": imagined, "value": score})
		if score > best_score:
			best_score = score
			best = option
	if cfg.two == 0:
		return best
	for first in _top(tried, cfg.two):
		if first.after.is_over():
			continue
		var scores := [_judge(first.after.imagine(), cfg)]
		for option in _options(first.after, cfg):
			var imagined: Battle = first.after.imagine()
			if perform(imagined, option):
				scores.append(_judge(_finish_turn(imagined), cfg))
		if scores.max() > best_score:
			best_score = scores.max()
			best = first.option
	return best


static func _options(b: Battle, cfg: Dictionary) -> Array[Dictionary]:
	var options := _top(_piece_actions(b, BOARD_FIRST), cfg.pieces)
	options.append_array(_top(_card_actions(b), cfg.cards))
	return options


static func _finish_turn(b: Battle) -> Battle:
	while not b.is_over():
		var next := _simple_choice(b, BOARD_FIRST)
		if next.is_empty():
			break
		perform(b, next)
	return b


static func _judge(b: Battle, cfg: Dictionary) -> float:
	var score := _score_after_reply(b.imagine() if cfg.worst else b, BOARD_FIRST, cfg)
	if cfg.worst:
		score = minf(score, _score_after_reply(b, RUSH, cfg))
	return score


static func _top(actions: Array[Dictionary], count: int) -> Array[Dictionary]:
	actions.sort_custom(func(x, y): return x.value > y.value)
	return actions.slice(0, count)


## Ends the imagined turn, lets the other side answer with the pieces it has on
## the board, and judges the result.
static func _score_after_reply(b: Battle, reply_rush: float, cfg: Dictionary) -> float:
	var side: int = b.s.active
	if b.is_over():
		return _score(b, side, 0.0)
	b.end_turn()
	_use_pieces(b, reply_rush)
	if cfg.follow and not b.is_over():
		b.end_turn()
		_use_pieces(b, BOARD_FIRST)
	return _score(b, side, cfg.pair)


static func _use_pieces(b: Battle, rush: float) -> void:
	while not b.is_over():
		var action := _best(_piece_actions(b, rush), 0.01)
		if action.is_empty():
			break
		perform(b, action)


static func _score(b: Battle, side: int, pair_value: float) -> float:
	if b.is_over():
		return 10000.0 if b.s.winner == side else -10000.0
	# Squared: early hits on a base count for little, later ones for a lot.
	var damage_taken: float = Battle.BASE_HEALTH - b.s.base_hp[side]
	var damage_done: float = Battle.BASE_HEALTH - b.s.base_hp[1 - side]
	var score := 2.0 * (damage_done * damage_done - damage_taken * damage_taken) / Battle.BASE_HEALTH
	var copies := {}
	for p in b.s.pieces:
		var health: float = float(p.hp) / Cards.health(p.card, p.merged)
		var value := _worth(p) * (1.5 + 1.5 * health)
		if p.pos in Battle.WELLS:
			value += 2.0
		if not p.merged:
			var key := [p.card, p.owner]
			copies[key] = copies.get(key, 0) + 1
			if copies[key] == 2:
				value += pair_value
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


static func _piece_actions(b: Battle, rush: float) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	for p in b.s.pieces:
		if p.owner != b.s.active:
			continue
		for target in b.attack_targets(p):
			# Small bonus: if a good attack is possible now, prefer it to moving.
			actions.append({"do": "attack", "id": p.id, "tile": target,
				"value": _attack_value(b, p, p.pos, target, rush) + 0.5})
		var stay := _place_value(b, p, p.pos, rush)
		for tile in b.move_targets(p):
			actions.append({"do": "move", "id": p.id, "tile": tile,
				"value": _place_value(b, p, tile, rush) - stay})
	return actions


static func _place_value(b: Battle, p: Dictionary, tile: Vector2i, rush: float) -> float:
	var value := -1.0 * Battle.distance(tile, Battle.BASES[1 - p.owner])
	if tile in Battle.WELLS:
		# Staying pays next turn, stepping on it also pays now. Cheap pieces
		# are the best ones to risk there.
		value += 3.0 - 0.2 * _worth(p)
		if tile != p.pos and b.wells_open() and tile not in b.s.paid:
			value += 2.0
	var best_attack := 0.0
	for target in b.attack_targets(p, tile):
		best_attack = maxf(best_attack, _attack_value(b, p, tile, target, rush))
	return value + best_attack


static func _attack_value(b: Battle, p: Dictionary, from: Vector2i, target: Vector2i,
		rush: float) -> float:
	var my_attack := Cards.attack(p.card, p.merged)
	if target == Battle.BASES[1 - p.owner]:
		return 1000.0 if my_attack >= b.s.base_hp[1 - p.owner] else my_attack * rush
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
