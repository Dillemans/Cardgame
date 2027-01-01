class_name ComputerPlayer
## Picks one action at a time for the side whose turn it is.
## It follows the same rules as the player and never uses hidden cards.
##
## Easy and Normal judge each action by itself.
## Hard tries out its best options on an imagined copy, including the reply, and
## fights for the board before it goes for the base.
## Expert also looks for clean kills with several pieces together, steals resource
## tiles, and expects clean kills in the reply. With the same energy it won 165 of
## 276 battles against Hard.
##
## Tried without success: more options, planning whole turns step by step, looking
## another turn ahead, valuing unfinished merges, other ways to value pieces.

## How many piece actions and card plays Hard tries out.
const HARD_PIECE_OPTIONS := 8
const HARD_CARD_OPTIONS := 6
## How many ways to destroy a piece Expert tries out.
const EXPERT_KILL_PLANS := 10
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
	if level >= Battle.Difficulty.HARD:
		return _think_ahead(b, level == Battle.Difficulty.EXPERT)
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
## Expert also tries out combinations of several actions.
static func _think_ahead(b: Battle, expert: bool) -> Dictionary:
	var plans: Array[Array] = []
	var options := _top(_piece_actions(b, BOARD_FIRST), HARD_PIECE_OPTIONS)
	options.append_array(_top(_card_actions(b), HARD_CARD_OPTIONS))
	for option in options:
		plans.append([option])
	if expert:
		for plan in _top(_kill_plans(b), EXPERT_KILL_PLANS):
			plans.append(plan.steps)
			if plan.tile in Battle.WELLS:
				plans.append_array(_steal_plans(b, plan))
	var best := {}
	var best_score := _score_after_reply(b.imagine(), expert)
	for plan in plans:
		var imagined := b.imagine()
		if not _perform_all(imagined, plan):
			continue
		while not imagined.is_over():
			var next := _simple_choice(imagined, BOARD_FIRST)
			if next.is_empty():
				break
			perform(imagined, next)
		var score := _score_after_reply(imagined, expert)
		if score > best_score:
			best_score = score
			best = plan[0]
	return best


static func _perform_all(b: Battle, steps: Array) -> bool:
	for step in steps:
		if b.is_over() or not perform(b, step):
			return false
	return true


## Ways to destroy an enemy piece with up to three attackers and a Strike, each
## with a value: what it wins minus what it loses. Shots that cannot be answered
## come first, so that the finishing blows have less to do.
static func _kill_plans(b: Battle) -> Array[Dictionary]:
	var plans: Array[Dictionary] = []
	var side: int = b.s.active
	var mine: Array[Dictionary] = []
	var tiles := {}
	for p in b.s.pieces:
		if p.owner == side and not p.attacked:
			mine.append(p)
			tiles[p.id] = b.move_targets(p)
	var strike: int = b.s.hand[side].find("strike")
	if strike >= 0 and Cards.ALL.strike.cost > b.s.energy[side]:
		strike = -1
	for target in b.s.pieces:
		if target.owner == side:
			continue
		var hits: Array[Dictionary] = []
		for p in mine:
			var hit := _best_hit(b, p, tiles[p.id], target)
			if not hit.is_empty():
				hits.append(hit)
		if strike >= 0:
			hits.append({"damage": Cards.ALL.strike.amount, "loss": Cards.ALL.strike.cost * 1.5,
				"stand": Vector2i(-1, -1),
				"steps": [{"do": "play", "index": strike, "tile": target.pos}]})
		# Free shots first, then the cheapest risks.
		hits.sort_custom(func(x, y): return x.loss < y.loss)
		hits = hits.slice(0, 5)
		_combine(target, hits, 0, [], target.hp, plans)
	return plans


static func _combine(target: Dictionary, hits: Array[Dictionary], from: int, chosen: Array,
		health_left: int, plans: Array[Dictionary]) -> void:
	if health_left <= 0:
		var steps := []
		var value := _worth(target) * 3.0
		for hit in chosen:
			steps.append_array(hit.steps)
			value -= hit.loss
		if value > 0.0:
			plans.append({"steps": steps, "value": value, "tile": target.pos})
		return
	if chosen.size() == 3:
		return
	for i in range(from, hits.size()):
		if chosen.any(func(other): return other.stand == hits[i].stand):
			continue
		_combine(target, hits, i + 1, chosen + [hits[i]], health_left - hits[i].damage, plans)


## The safest way for this piece to hit the target this turn, moving if needed.
static func _best_hit(b: Battle, p: Dictionary, tiles: Array[Vector2i], target: Dictionary) -> Dictionary:
	var best := {}
	var strength := Cards.attack(target.card, target.merged)
	for tile: Vector2i in [p.pos] + tiles:
		if not b.can_hit(p, tile, target.pos):
			continue
		var answered := Battle.hits_back(target, p, tile)
		var loss := 0.0
		if answered:
			loss = _worth(p) * (3.0 if strength >= p.hp
				else 1.5 * strength / Cards.health(p.card, p.merged))
		if tile in Battle.WELLS:
			loss -= 2.0
		if best.is_empty() or loss < best.loss:
			var steps := [{"do": "attack", "id": p.id, "tile": target.pos}]
			if tile != p.pos:
				steps.push_front({"do": "move", "id": p.id, "tile": tile})
			best = {"damage": Cards.attack(p.card, p.merged), "loss": loss, "stand": tile, "steps": steps}
	return best


## After clearing an enemy off a resource tile: step on it with another piece.
static func _steal_plans(b: Battle, kill: Dictionary) -> Array[Array]:
	var plans: Array[Array] = []
	var after := b.imagine()
	if not _perform_all(after, kill.steps) or after.is_over():
		return plans
	for p in after.s.pieces:
		if p.owner == after.s.active and kill.tile in after.move_targets(p):
			plans.append(kill.steps + [{"do": "move", "id": p.id, "tile": kill.tile}])
	return plans


static func _top(actions: Array[Dictionary], count: int) -> Array[Dictionary]:
	actions.sort_custom(func(x, y): return x.value > y.value)
	return actions.slice(0, count)


## Ends the imagined turn, lets the other side answer with the pieces it has on
## the board, and judges the result. Expert expects clean kills in the answer.
static func _score_after_reply(b: Battle, expert: bool) -> float:
	var side: int = b.s.active
	b.end_turn()
	if expert:
		for i in 3:
			if b.is_over():
				break
			var kill := _best(_kill_plans(b), 0.0)
			if kill.is_empty() or not _perform_all(b, kill.steps):
				break
	while not b.is_over():
		var reply := _best(_piece_actions(b, BOARD_FIRST), 0.01)
		if reply.is_empty():
			break
		perform(b, reply)
	return _score(b, side)


static func _score(b: Battle, side: int) -> float:
	if b.is_over():
		return 10000.0 if b.s.winner == side else -10000.0
	# Squared: early hits on a base count for little, later ones for a lot.
	var damage_taken: float = Battle.BASE_HEALTH - b.s.base_hp[side]
	var damage_done: float = Battle.BASE_HEALTH - b.s.base_hp[1 - side]
	var score := 2.0 * (damage_done * damage_done - damage_taken * damage_taken) / Battle.BASE_HEALTH
	for p in b.s.pieces:
		var health: float = float(p.hp) / Cards.health(p.card, p.merged)
		var value := _worth(p) * (1.5 + 1.5 * health)
		if p.pos in Battle.WELLS:
			value += 2.0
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
	if Battle.hits_back(other, p, from):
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
				elif c.effect == "damage_all":
					value = _area_value(b, c.amount)
				elif c.effect == "web":
					value = 2.0 * b.s.pieces.filter(func(o): return o.owner != b.s.active).size()
			actions.append({"do": "play", "index": i, "tile": tile, "value": value})
			# These do the same whichever enemy piece is picked.
			if c.get("effect") in ["damage_all", "web"]:
				break
	return actions


## Not worth a card unless it destroys something or hits at least three pieces.
static func _area_value(b: Battle, amount: int) -> float:
	var value := 0.0
	var hit := 0
	var kills := 0
	for p in b.s.pieces:
		if p.owner != b.s.active:
			hit += 1
			if p.hp <= amount:
				kills += 1
				value += _worth(p) * 3.0
			else:
				value += amount * 1.0
	return value if kills > 0 or hit >= 3 else 0.0


static func _nearest_goal(b: Battle, tile: Vector2i) -> int:
	var nearest := Battle.distance(tile, Battle.BASES[1 - b.s.active])
	for well in Battle.WELLS:
		if b.piece_at(well).get("owner", Battle.NOBODY) != b.s.active:
			nearest = mini(nearest, Battle.distance(tile, well))
	return nearest
