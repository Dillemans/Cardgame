class_name Battle
extends RefCounted
## The rules of one battle. Knows nothing about graphics.
## Everything that must survive quitting lives in `s`.

const COLUMNS := 7
const ROWS := 5
const BASES := [Vector2i(0, 2), Vector2i(6, 2)]
const BOARD_RECT := Rect2i(0, 0, COLUMNS, ROWS)
const STRAIGHT: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DIAGONAL: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const WELLS := [Vector2i(3, 0), Vector2i(3, 2), Vector2i(3, 4)]
## Resource tiles give energy from this turn on, so both sides can get there.
const WELLS_OPEN_TURN := 3
const BASE_HEALTH := 20
const START_ENERGY := 2
const MAX_ENERGY := 8
const HAND_SIZE := 5
## Going first is a big advantage, so the enemy gets extra energy early on.
## In 300 battles of computer against computer the first side won 261 without
## this, and 154 with it.
const SECOND_SIDE_BONUS := 2
const SECOND_SIDE_BONUS_TURNS := 2
const PLAYER := 0
const ENEMY := 1
const NOBODY := -1
const SAVE_VERSION := 3
enum Difficulty { EASY, NORMAL, HARD, EXPERT }
const DIFFICULTY_NAMES := ["Easy", "Normal", "Hard", "Expert"]
## Redrawing the opening hand gives the opponent this much energy, once.
const MULLIGAN_ENERGY := 1

var s := {}
## What just happened, for the screen to animate. Not saved.
var events: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


## `decks` holds the deck ids from Cards.DECKS for the player and the enemy.
static func create(battle_seed := -1, difficulty := Difficulty.NORMAL,
		decks := [Cards.DEFAULT_DECK, Cards.DEFAULT_DECK]) -> Battle:
	var b := Battle.new()
	if battle_seed >= 0:
		b._rng.seed = battle_seed
	else:
		b._rng.randomize()
	b.s = {
		"version": SAVE_VERSION, "difficulty": difficulty,
		"turn": 1, "active": PLAYER, "winner": NOBODY, "next_id": 1,
		"base_hp": [BASE_HEALTH, BASE_HEALTH], "energy": [0, 0],
		"draw": [[], []], "hand": [[], []], "discard": [[], []],
		"pieces": [], "rng": 0,
		"decks": decks.duplicate(),
		# Resource tiles that already gave energy this turn.
		"paid": [],
		"mulligan_used": [false, false],
		# Added to a side's energy at the start of its next turn, then cleared.
		"extra_energy": [0, 0],
	}
	for side in 2:
		b.s.draw[side] = Cards.DECKS[decks[side]].cards.duplicate()
		b._shuffle(b.s.draw[side])
	b._start_turn()
	return b


static func from_data(data: Dictionary) -> Battle:
	var b := Battle.new()
	b.s = data.duplicate(true)
	# Battles saved by older versions do not have these yet.
	b.s.merge({"difficulty": Difficulty.NORMAL, "mulligan_used": [false, false], "extra_energy": [0, 0],
		"decks": [Cards.DEFAULT_DECK, Cards.DEFAULT_DECK]})
	b._rng.state = b.s.rng
	return b


func to_data() -> Dictionary:
	s.rng = _rng.state
	return s.duplicate(true)


## A copy for thinking ahead. It holds only what the active side can know:
## no cards in the other hand, and nothing about what will be drawn.
func imagine() -> Battle:
	var b := Battle.new()
	b.s = s.duplicate(true)
	b.s.draw = [[], []]
	b.s.discard = [[], []]
	b.s.hand[1 - s.active] = []
	return b


# --- Questions about the battle ---

func is_over() -> bool:
	return s.winner != NOBODY


func piece_at(tile: Vector2i) -> Dictionary:
	for p in s.pieces:
		if p.pos == tile:
			return p
	return {}


func piece_by_id(id: int) -> Dictionary:
	for p in s.pieces:
		if p.id == id:
			return p
	return {}


func wells_open() -> bool:
	return s.turn >= WELLS_OPEN_TURN


func on_board(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < COLUMNS and tile.y < ROWS


func is_empty(tile: Vector2i) -> bool:
	return on_board(tile) and tile not in BASES and piece_at(tile).is_empty()


static func distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Extra energy the player starts the next turn with if their pieces stay put.
func next_turn_tile_energy() -> int:
	if s.turn + 1 < WELLS_OPEN_TURN:
		return 0
	return s.pieces.filter(func(p): return p.owner == PLAYER and p.pos in WELLS).size()


func next_turn_energy() -> int:
	return mini(START_ENERGY + s.turn, MAX_ENERGY) + next_turn_tile_energy()


## Unmerged copies of this card that the side has on the board.
func copies_on_board(card: String, side: int) -> Array:
	return s.pieces.filter(func(p): return p.card == card and p.owner == side and not p.merged)


## Would placing this card complete a set of three?
func would_merge(card: String, side: int) -> bool:
	return Cards.is_piece(card) and copies_on_board(card, side).size() >= 2


## Can this piece hit `target` from `from`? Only in a straight or diagonal
## line. Its own side never blocks a shot, the other side does.
func can_hit(p: Dictionary, from: Vector2i, target: Vector2i) -> bool:
	var gap := target - from
	var tiles := maxi(absi(gap.x), absi(gap.y))
	if tiles <= 1:
		return true
	if tiles > Cards.LONGEST_RANGE or tiles > Cards.ALL[p.card].range:
		return false
	if gap.x != 0 and gap.y != 0 and absi(gap.x) != absi(gap.y):
		return false
	for i in range(1, tiles):
		var blocker := piece_at(from + gap.sign() * i)
		if not blocker.is_empty() and blocker.owner != p.owner:
			return false
	return true


## Does `target` hit back when `attacker` hits it from `from`? Only at a
## neighbour, and a ranged piece never hits back at another ranged piece.
static func hits_back(target: Dictionary, attacker: Dictionary, from: Vector2i) -> bool:
	if distance(target.pos, from) > 1:
		return false
	return Cards.ALL[target.card].range == 1 or Cards.ALL[attacker.card].range == 1


func energy_income(side: int) -> int:
	var bonus := SECOND_SIDE_BONUS if (side == ENEMY
		and s.turn <= SECOND_SIDE_BONUS_TURNS and s.difficulty != Difficulty.EASY) else 0
	return mini(START_ENERGY + s.turn - 1, MAX_ENERGY) + bonus


## The opening hand can be redrawn once, before playing anything.
func can_mulligan() -> bool:
	return (not is_over() and s.turn == 1 and not s.mulligan_used[s.active]
		and s.hand[s.active].size() == HAND_SIZE)


## Tiles where the active side may use this card from its hand.
func card_targets(card: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var side: int = s.active
	if is_over() or Cards.ALL[card].cost > s.energy[side]:
		return result
	if Cards.is_piece(card):
		for x in ([0, 1] if side == PLAYER else [COLUMNS - 1, COLUMNS - 2]):
			for y in ROWS:
				if is_empty(Vector2i(x, y)):
					result.append(Vector2i(x, y))
		return result
	# Spells that hit every enemy piece are cast by picking any one of them.
	for p in s.pieces:
		if Cards.ALL[card].effect != "heal":
			if p.owner != side:
				result.append(p.pos)
		elif p.owner == side and p.hp < Cards.health(p.card, p.merged):
			result.append(p.pos)
	return result


func move_targets(p: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if is_over() or p.owner != s.active or p.moved or p.attacked:
		return result
	# Looked up very often when the computer thinks ahead, so collect it once.
	var taken := {BASES[0]: true, BASES[1]: true}
	for other in s.pieces:
		taken[other.pos] = true
	var start: Vector2i = p.pos
	var steps := Cards.steps(p.card, p.merged)
	match Cards.ALL[p.card].move:
		"walk":
			var frontier: Array[Vector2i] = [start]
			for step in steps:
				var next: Array[Vector2i] = []
				for from in frontier:
					for dir: Vector2i in STRAIGHT:
						var to := from + dir
						if BOARD_RECT.has_point(to) and not taken.has(to):
							taken[to] = true
							result.append(to)
							next.append(to)
				frontier = next
		"diagonal":
			for dir: Vector2i in DIAGONAL:
				for step in range(1, steps + 1):
					var to := start + dir * step
					if not BOARD_RECT.has_point(to) or taken.has(to):
						break
					result.append(to)
		"leap":
			for x in range(start.x - steps, start.x + steps + 1):
				for y in range(start.y - steps, start.y + steps + 1):
					var to := Vector2i(x, y)
					if BOARD_RECT.has_point(to) and not taken.has(to):
						result.append(to)
	return result


## Enemy tiles this piece can hit, optionally imagined from another tile.
func attack_targets(p: Dictionary, from := Vector2i(-1, -1)) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if is_over() or p.owner != s.active or p.attacked:
		return result
	if from.x < 0:
		from = p.pos
	var side: int = p.owner
	for other in s.pieces:
		if other.owner != side and can_hit(p, from, other.pos):
			result.append(other.pos)
	if can_hit(p, from, BASES[1 - side]):
		result.append(BASES[1 - side])
	return result


## What attacking `tile` would do. The attack itself uses this too, so the
## preview on screen always matches. `kills` on a base means the battle is won.
func attack_outcome(p: Dictionary, tile: Vector2i) -> Dictionary:
	var power := Cards.attack(p.card, p.merged)
	if tile == BASES[1 - p.owner]:
		return {"damage": power, "kills": s.base_hp[1 - p.owner] <= power, "taken": 0, "dies": false}
	var target := piece_at(tile)
	# Both hit at the same moment, so a destroyed piece still deals its damage.
	var taken := Cards.attack(target.card, target.merged) if hits_back(target, p, p.pos) else 0
	return {"damage": power, "kills": target.hp <= power, "taken": taken, "dies": taken >= p.hp}


# --- Why something is not possible, in words for the player ---

const WAITING := "Just placed: acts next turn"


func why_no_card(card: String) -> String:
	var cost: int = Cards.ALL[card].cost
	if cost > s.energy[s.active]:
		return "Needs %d energy, you have %d" % [cost, s.energy[s.active]]
	if not card_targets(card).is_empty():
		return ""
	if Cards.is_piece(card):
		return "No free tile on your side"
	return "None of your pieces is hurt" if Cards.ALL[card].effect == "heal" else "No enemy piece to hit"


## Empty if the piece can still move or attack.
func why_idle(p: Dictionary) -> String:
	if not move_targets(p).is_empty() or not attack_targets(p).is_empty():
		return ""
	if p.get("new", false):
		return WAITING
	if p.attacked:
		return "Done: it attacked this turn"
	if p.get("stuck", false):
		return "Stuck in a web, and nothing in reach"
	if p.moved:
		return "Moved, and nothing in reach"
	return "Blocked in, and nothing in reach"


## For an empty tile the piece cannot move to.
func why_no_move(p: Dictionary) -> String:
	if p.get("new", false):
		return WAITING
	if p.attacked:
		return "Done: it attacked this turn"
	if p.get("stuck", false):
		return "Stuck in a web: it cannot move"
	if p.moved:
		return "Already moved this turn"
	return "Cannot move there"


## For an enemy piece or base the piece cannot attack.
func why_no_attack(p: Dictionary, tile: Vector2i) -> String:
	if p.get("new", false):
		return WAITING
	if p.attacked:
		return "Already attacked this turn"
	var reach: int = mini(Cards.ALL[p.card].range, Cards.LONGEST_RANGE)
	var gap: Vector2i = tile - p.pos
	if distance(p.pos, tile) > reach:
		if reach > 1:
			return "Out of range: it shoots %d tiles" % reach
		if p.get("stuck", false):
			return "Too far, and a web holds it"
		return "Too far, and it already moved" if p.moved else "Too far: move next to it first"
	if gap.x != 0 and gap.y != 0 and absi(gap.x) != absi(gap.y):
		return "Only shoots in straight or diagonal lines"
	return "An enemy piece blocks the shot"


# --- Actions. Each returns false and changes nothing if it is not allowed. ---

func mulligan() -> bool:
	if not can_mulligan():
		return false
	var side: int = s.active
	s.mulligan_used[side] = true
	s.extra_energy[1 - side] += MULLIGAN_ENERGY
	s.draw[side].append_array(s.hand[side])
	s.hand[side].clear()
	_shuffle(s.draw[side])
	_draw_hand(side)
	_log(side, "drew a new hand: +%d energy for %s" % [
		MULLIGAN_ENERGY, "the enemy" if side == PLAYER else "you"])
	return true


func play_card(hand_index: int, tile: Vector2i) -> bool:
	var side: int = s.active
	if hand_index < 0 or hand_index >= s.hand[side].size():
		return false
	var card: String = s.hand[side][hand_index]
	if tile not in card_targets(card):
		return false
	s.energy[side] -= Cards.ALL[card].cost
	s.hand[side].remove_at(hand_index)
	_log(side, "played %s" % Cards.ALL[card].name)
	if Cards.is_piece(card):
		var merged := would_merge(card, side)
		if merged:
			for copy in copies_on_board(card, side):
				s.pieces.erase(copy)
			events.append({"type": "merge", "tile": tile})
			_log(side, "merged three %ss" % Cards.ALL[card].name)
		add_piece(card, side, tile, merged)
		events.append({"type": "place", "tile": tile, "side": side})
		return true
	s.discard[side].append(card)
	var target := piece_at(tile)
	events.append({"type": "spell", "tile": tile, "side": side, "effect": Cards.ALL[card].effect})
	match Cards.ALL[card].effect:
		"damage":
			_damage_piece(target, Cards.ALL[card].amount)
		"heal":
			var healed := mini(Cards.ALL[card].amount, Cards.health(target.card, target.merged) - target.hp)
			target.hp += healed
			events.append({"type": "number", "tile": tile, "text": "+%d" % healed})
		"damage_all":
			# A copy, because destroyed pieces leave the list.
			for p in s.pieces.duplicate():
				if p.owner != side:
					_damage_piece(p, Cards.ALL[card].amount)
		"web":
			for p in s.pieces:
				if p.owner != side:
					p.stuck = true
	return true


func move_piece(id: int, tile: Vector2i) -> bool:
	var p := piece_by_id(id)
	if p.is_empty() or tile not in move_targets(p):
		return false
	events.append({"type": "move", "id": id, "from": p.pos, "to": tile, "side": p.owner})
	p.pos = tile
	p.moved = true
	_collect_energy(p)
	return true


func attack(id: int, tile: Vector2i) -> bool:
	var p := piece_by_id(id)
	if p.is_empty() or tile not in attack_targets(p):
		return false
	var outcome := attack_outcome(p, tile)
	var power: int = outcome.damage
	p.attacked = true
	events.append({"type": "attack", "id": id, "from": p.pos, "tile": tile, "side": p.owner})
	if tile == BASES[1 - p.owner]:
		s.base_hp[1 - p.owner] = maxi(0, s.base_hp[1 - p.owner] - power)
		events.append({"type": "number", "tile": tile, "text": "-%d" % power})
		events.append({"type": "base_hit", "side": 1 - p.owner})
		_log(p.owner, "hit the base with %s for %d" % [Cards.ALL[p.card].name, power])
		if s.base_hp[1 - p.owner] == 0:
			s.winner = p.owner
		return true
	var target := piece_at(tile)
	_log(p.owner, "attacked %s with %s" % [Cards.ALL[target.card].name, Cards.ALL[p.card].name])
	_damage_piece(target, power)
	if outcome.taken > 0:
		_damage_piece(p, outcome.taken)
	return true


func end_turn() -> bool:
	if is_over():
		return false
	var side: int = s.active
	# A web lasts for one turn of the side it was cast on.
	for p in s.pieces:
		if p.owner == side:
			p.erase("stuck")
	s.discard[side].append_array(s.hand[side])
	s.hand[side].clear()
	s.active = 1 - side
	if s.active == PLAYER:
		s.turn += 1
		if s.turn == WELLS_OPEN_TURN:
			events.append({"type": "log", "text": "Resource tiles are open!"})
	_start_turn()
	return true


# --- Internal ---

func add_piece(card: String, side: int, tile: Vector2i, merged := false) -> Dictionary:
	# "moved" and "attacked" start true: a new piece acts from the next turn.
	var p := {
		"id": s.next_id, "card": card, "owner": side, "pos": tile, "merged": merged,
		"hp": Cards.health(card, merged), "moved": true, "attacked": true,
		# Only used to explain to the player why it cannot act yet.
		"new": true,
	}
	s.next_id += 1
	s.pieces.append(p)
	return p


func _start_turn() -> void:
	var side: int = s.active
	s.energy[side] = energy_income(side) + s.extra_energy[side]
	s.extra_energy[side] = 0
	s.paid = []
	for p in s.pieces:
		if p.owner == side:
			_collect_energy(p)
			p.moved = p.get("stuck", false)
			p.attacked = false
			p.erase("new")
	_draw_hand(side)


func _draw_hand(side: int) -> void:
	for i in HAND_SIZE:
		if s.draw[side].is_empty():
			s.draw[side] = s.discard[side]
			s.discard[side] = []
			_shuffle(s.draw[side])
		if s.draw[side].is_empty():
			break
		s.hand[side].append(s.draw[side].pop_back())


## A tile pays when a piece steps on it or starts its turn there, but only once
## per turn, so pieces cannot take turns on the same tile.
func _collect_energy(p: Dictionary) -> void:
	if not wells_open() or p.pos not in WELLS or p.pos in s.paid:
		return
	s.paid.append(p.pos)
	s.energy[p.owner] += 1
	events.append({"type": "energy", "tile": p.pos, "side": p.owner})
	_log(p.owner, "gained 1 energy")


func _damage_piece(p: Dictionary, amount: int) -> void:
	p.hp -= amount
	events.append({"type": "number", "tile": p.pos, "text": "-%d" % amount})
	events.append({"type": "hit", "id": p.id})
	if p.hp <= 0:
		# A merged piece falls apart into its three cards again.
		for copy in (3 if p.merged else 1):
			s.discard[p.owner].append(p.card)
		s.pieces.erase(p)
		events.append({"type": "destroyed", "piece": p.duplicate()})


func _shuffle(cards: Array) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap = cards[i]
		cards[i] = cards[j]
		cards[j] = swap


func _log(side: int, text: String) -> void:
	events.append({"type": "log", "text": ("You " if side == PLAYER else "Enemy ") + text})
