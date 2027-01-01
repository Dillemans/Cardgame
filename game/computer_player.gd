class_name ComputerPlayer
## Picks and performs one action at a time for the side whose turn it is.
## It follows the same rules as the player and looks only one action ahead.


static func act(b: Battle) -> void:
	if _use_piece(b) or _use_card(b):
		return
	b.end_turn()


static func _use_piece(b: Battle) -> bool:
	var best_gain := 0.01
	var best_piece := {}
	var best_tile := Vector2i.ZERO
	var best_is_move := false
	for p in b.s.pieces:
		if p.owner != b.s.active:
			continue
		for target in b.attack_targets(p):
			# Small bonus: if a good attack is possible now, prefer it to moving.
			var gain := _attack_value(b, p, p.pos, target) + 0.5
			if gain > best_gain:
				best_gain = gain
				best_piece = p
				best_tile = target
				best_is_move = false
		var stay := _place_value(b, p, p.pos)
		for tile in b.move_targets(p):
			var gain := _place_value(b, p, tile) - stay
			if gain > best_gain:
				best_gain = gain
				best_piece = p
				best_tile = tile
				best_is_move = true
	if best_piece.is_empty():
		return false
	if best_is_move:
		return b.move_piece(best_piece.id, best_tile)
	return b.attack(best_piece.id, best_tile)


static func _place_value(b: Battle, p: Dictionary, tile: Vector2i) -> float:
	var value := -1.0 * Battle.distance(tile, Battle.BASES[1 - p.owner])
	if tile in Battle.WELLS:
		# Staying pays next turn, stepping on it also pays now. Cheap pieces
		# are the best ones to risk there.
		value += 3.0 - 0.2 * Cards.ALL[p.card].cost
		if tile != p.pos and b.wells_open() and tile not in b.s.paid:
			value += 2.0
	var best_attack := 0.0
	for target in b.attack_targets(p, tile):
		best_attack = maxf(best_attack, _attack_value(b, p, tile, target))
	return value + best_attack


static func _attack_value(b: Battle, p: Dictionary, from: Vector2i, target: Vector2i) -> float:
	var me: Dictionary = Cards.ALL[p.card]
	if target == Battle.BASES[1 - p.owner]:
		return 1000.0 if me.attack >= b.s.base_hp[1 - p.owner] else me.attack * 3.0
	var other := b.piece_at(target)
	var them: Dictionary = Cards.ALL[other.card]
	var value := minf(me.attack, other.hp) * 2.0
	if Battle.distance(target, Battle.BASES[p.owner]) <= 2:
		value += 4.0
	if me.attack >= other.hp:
		value += them.cost * 3.0
	if Battle.distance(from, target) <= them.range:
		value -= them.attack * 1.5
		if them.attack >= p.hp:
			value -= me.cost * 3.0
	return value


static func _use_card(b: Battle) -> bool:
	var hand: Array = b.s.hand[b.s.active]
	var best_value := 0.0
	var best_index := -1
	var best_tile := Vector2i.ZERO
	for i in hand.size():
		var c: Dictionary = Cards.ALL[hand[i]]
		for tile in b.card_targets(hand[i]):
			var value := 0.0
			if Cards.is_piece(hand[i]):
				value = c.cost * 2.0 - 0.1 * _nearest_goal(b, tile)
			else:
				var p := b.piece_at(tile)
				if c.effect == "damage" and p.hp <= c.amount:
					value = Cards.ALL[p.card].cost * 3.0
				elif c.effect == "heal" and Cards.ALL[p.card].health - p.hp >= c.amount:
					value = 3.0
			if value > best_value:
				best_value = value
				best_index = i
				best_tile = tile
	return best_index >= 0 and b.play_card(best_index, best_tile)


static func _nearest_goal(b: Battle, tile: Vector2i) -> int:
	var nearest := Battle.distance(tile, Battle.BASES[1 - b.s.active])
	for well in Battle.WELLS:
		if b.piece_at(well).get("owner", Battle.NOBODY) != b.s.active:
			nearest = mini(nearest, Battle.distance(tile, well))
	return nearest
