class_name Cards
## All cards in the game. Change the numbers here to rebalance.
## The short ids are for the code and the saves; players only see the names.
##
## Pieces: cost, attack, health, range (1 = neighbouring tiles), steps, and move:
##   "walk"     - up, down, left, right; cannot pass through pieces
##   "diagonal" - in a straight diagonal line; cannot pass through pieces
##   "leap"     - to any empty tile within reach, jumping over pieces
## Effects: cost, effect and amount:
##   "damage"     - to one enemy piece
##   "heal"       - one of your pieces
##   "damage_all" - to every enemy piece
##   "web"        - enemy pieces cannot move on their next turn

const ALL := {
	"scout": {"name": "Fleetfoot", "cost": 1, "attack": 1, "health": 2, "range": 1, "move": "walk", "steps": 3},
	"soldier": {"name": "Oathblade", "cost": 2, "attack": 2, "health": 4, "range": 1, "move": "walk", "steps": 2},
	"dancer": {"name": "Crossblade", "cost": 2, "attack": 3, "health": 2, "range": 1, "move": "diagonal", "steps": 3},
	"archer": {"name": "Longshot", "cost": 3, "attack": 2, "health": 3, "range": 2, "move": "walk", "steps": 1},
	"guard": {"name": "Bulwark", "cost": 3, "attack": 1, "health": 8, "range": 1, "move": "walk", "steps": 1},
	"knight": {"name": "Skylancer", "cost": 4, "attack": 4, "health": 4, "range": 1, "move": "leap", "steps": 2},
	"giant": {"name": "Stonefist", "cost": 6, "attack": 6, "health": 9, "range": 1, "move": "walk", "steps": 1},
	# The Hive: cheap and fragile, strong once merged.
	"rat": {"name": "Gnasher", "cost": 1, "attack": 2, "health": 1, "range": 1, "move": "walk", "steps": 2},
	"wasp": {"name": "Stinger", "cost": 1, "attack": 1, "health": 1, "range": 1, "move": "diagonal", "steps": 3},
	"spitter": {"name": "Acidmaw", "cost": 2, "attack": 1, "health": 2, "range": 2, "move": "walk", "steps": 2},
	"beetle": {"name": "Shellback", "cost": 2, "attack": 1, "health": 4, "range": 1, "move": "walk", "steps": 2},
	"queen": {"name": "Hive Queen", "cost": 4, "attack": 4, "health": 7, "range": 1, "move": "walk", "steps": 1},
	"strike": {"name": "Thunderbolt", "cost": 2, "effect": "damage", "amount": 3},
	"mend": {"name": "Second Wind", "cost": 1, "effect": "heal", "amount": 3},
	# Spells that hit the whole enemy side.
	"shockwave": {"name": "Groundquake", "cost": 7, "effect": "damage_all", "amount": 3},
	"web": {"name": "Snare Web", "cost": 2, "effect": "web"},
}

## No piece reaches further than this. Keep it up to date with the list above.
const LONGEST_RANGE := 2

## Three copies on the board merge into one piece that is stronger than the
## three were together: their added-up attack and health plus these bonuses.
const MERGED_EXTRA_ATTACK := 1
const MERGED_EXTRA_HEALTH := 2
const MERGED_EXTRA_STEPS := 1

## The decks that can be picked before a battle, in the order they are shown.
const DECKS := {
	"starter": {"name": "Vanguard", "about": "Champions for every task", "cards": [
		"scout", "scout", "scout", "soldier", "soldier", "soldier",
		"dancer", "dancer", "dancer", "archer", "archer", "archer",
		"guard", "guard", "guard", "knight", "giant",
		"strike", "shockwave", "mend",
	]},
	"swarm": {"name": "The Hive", "about": "Cheap and fragile, deadly when merged", "cards": [
		"rat", "rat", "rat", "rat", "wasp", "wasp", "wasp", "wasp",
		"spitter", "spitter", "spitter", "beetle", "beetle", "beetle", "queen", "queen",
		"strike", "strike", "mend", "web",
	]},
}
const DEFAULT_DECK := "starter"


static func is_piece(card: String) -> bool:
	return not ALL[card].has("effect")


static func attack(card: String, merged: bool) -> int:
	return ALL[card].attack * 3 + MERGED_EXTRA_ATTACK if merged else ALL[card].attack


static func health(card: String, merged: bool) -> int:
	return ALL[card].health * 3 + MERGED_EXTRA_HEALTH if merged else ALL[card].health


static func steps(card: String, merged: bool) -> int:
	return ALL[card].steps + (MERGED_EXTRA_STEPS if merged else 0)


static func describe(card: String, merged := false) -> String:
	var c: Dictionary = ALL[card]
	if c.has("effect"):
		var text := ""
		match c.effect:
			"damage":
				text = "Deal %d damage to an enemy piece." % c.amount
			"heal":
				text = "Heal one of your pieces by %d." % c.amount
			"damage_all":
				text = "All enemies take %d damage." % c.amount
			"web":
				text = "Enemies cannot move next turn."
		return text
	var move_text: String = {"walk": "Walks", "diagonal": "Diagonal", "leap": "Leaps"}[c.move]
	move_text += " %d" % steps(card, merged)
	var range_text := "Range %d" % c.range + (", in a line" if c.range > 1 else "")
	return "Attack %d  Health %d\n%s\n%s" % [
		attack(card, merged), health(card, merged), move_text, range_text]
