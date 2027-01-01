extends SceneTree
## Run: godot --headless --path . -s tests/test_battle.gd

var failures := 0
## Counts tests that reached their end, so a script error cannot look like a pass.
var finished := 0


func _init() -> void:
	# Own file per run, so runs at the same time do not disturb each other.
	SaveGame.path = "user://test_battle_%d.save" % OS.get_process_id()
	test_energy_grows()
	test_movement_differs()
	test_new_piece_waits_and_attack_rules()
	test_wells_give_energy()
	test_effects()
	test_blocking()
	test_hitting_back()
	test_merging()
	test_mulligan()
	test_decks()
	test_area_spells()
	test_screens_load()
	test_difficulty()
	test_clean_kills()
	test_preview_and_reasons()
	test_bad_save_is_ignored()
	test_full_battles()
	check(finished == 17, "only %d of 17 tests reached their end" % finished)
	SaveGame.clear()
	print("FAILED: %d" % failures if failures else "All checks passed")
	quit(1 if failures else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + what)


func put(b: Battle, card: String, side: int, tile: Vector2i) -> Dictionary:
	var p := b.add_piece(card, side, tile)
	p.moved = false
	p.attacked = false
	p.erase("new")
	return p


func test_preview_and_reasons() -> void:
	var b := Battle.create(1)
	var soldier := put(b, "soldier", 0, Vector2i(2, 2))
	var dancer := put(b, "dancer", 1, Vector2i(3, 2))
	var outcome := b.attack_outcome(soldier, dancer.pos)
	check(outcome == {"damage": 2, "kills": true, "taken": 3, "dies": false}, "melee preview")
	check(b.attack(soldier.id, dancer.pos), "soldier attacks")
	check(soldier.hp == 1 and b.piece_by_id(dancer.id).is_empty(), "the attack matches its preview")
	check(b.events.any(func(e): return e.type == "destroyed" and e.piece.id == dancer.id), "reports the loss")
	check(b.why_no_attack(soldier, Vector2i(6, 2)) == "Already attacked this turn", "attacked already")

	var archer := put(b, "archer", 0, Vector2i(1, 0))
	check("shoots 2" in b.why_no_attack(archer, Vector2i(5, 0)), "archer out of range")
	check("straight" in b.why_no_attack(archer, Vector2i(3, 1)), "archer needs a line")
	put(b, "guard", 1, Vector2i(2, 0))
	check("blocks" in b.why_no_attack(archer, Vector2i(3, 0)), "archer blocked")

	b.s.energy[0] = 2
	check(b.why_no_card("giant") == "Needs 6 energy, you have 2", "too expensive")
	check(b.why_no_card("scout") == "", "usable card needs no reason")
	var fresh := b.add_piece("scout", 0, Vector2i(0, 0))
	check(b.why_idle(fresh) == Battle.WAITING, "new piece waits")
	b.end_turn()
	b.end_turn()
	check(b.why_idle(fresh) == "", "next turn it can act")
	finished += 1


func test_energy_grows() -> void:
	var b := Battle.create(1)
	for expected in [2, 3, 4, 5, 6, 7, 8, 8]:
		check(b.s.energy[0] == expected, "energy should be %d" % expected)
		b.end_turn()
		var enemy_expected: int = expected + (2 if b.s.turn <= 2 else 0)
		check(b.s.energy[1] == enemy_expected, "enemy energy should be %d" % enemy_expected)
		b.end_turn()
	finished += 1


func test_movement_differs() -> void:
	var b := Battle.create(1)
	var dancer := put(b, "dancer", 0, Vector2i(2, 2))
	check(Vector2i(4, 4) in b.move_targets(dancer), "dancer moves diagonally")
	check(Vector2i(3, 2) not in b.move_targets(dancer), "dancer cannot move straight")
	b = Battle.create(1)
	var soldier := put(b, "soldier", 0, Vector2i(1, 0))
	var knight := put(b, "knight", 0, Vector2i(1, 1))
	for tile in [Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2)]:
		put(b, "guard", 1, tile)
	check(Vector2i(3, 0) not in b.move_targets(soldier), "soldier cannot walk through pieces")
	check(Vector2i(3, 1) in b.move_targets(knight), "knight leaps over pieces")
	finished += 1


func test_new_piece_waits_and_attack_rules() -> void:
	var b := Battle.create(1)
	b.s.hand[0] = ["scout"]
	check(not b.play_card(0, Vector2i(2, 0)), "cannot place outside own side")
	check(b.play_card(0, Vector2i(1, 0)), "can place on own side")
	check(b.move_targets(b.s.pieces[0]).is_empty(), "new piece waits a turn")
	var soldier := put(b, "soldier", 0, Vector2i(3, 3))
	var guard := put(b, "guard", 1, Vector2i(4, 3))
	check(b.attack(soldier.id, guard.pos), "soldier attacks")
	check(guard.hp == 6 and soldier.hp == 3, "both pieces take damage")
	check(not b.attack(soldier.id, guard.pos), "only one attack per turn")
	var archer := put(b, "archer", 0, Vector2i(2, 3))
	b.attack(archer.id, guard.pos)
	check(guard.hp == 4 and archer.hp == 3, "ranged attack from a distance is free")
	b = Battle.create(1)
	archer = put(b, "archer", 0, Vector2i(2, 2))
	put(b, "guard", 0, Vector2i(3, 2))
	put(b, "guard", 1, Vector2i(4, 2))
	check(Vector2i(4, 2) in b.attack_targets(archer), "archer shoots over friendly pieces")
	b = Battle.create(1)
	var mine := put(b, "dancer", 0, Vector2i(3, 3))
	var theirs := put(b, "dancer", 1, Vector2i(4, 3))
	b.attack(mine.id, theirs.pos)
	check(b.s.pieces.is_empty(), "two melee pieces can destroy each other")
	check("dancer" in b.s.discard[0] and "dancer" in b.s.discard[1], "both go to discard")
	finished += 1


func test_wells_give_energy() -> void:
	var b := Battle.create(1)
	var top := Vector2i(3, 0)
	var scout := put(b, "scout", 0, Vector2i(2, 0))
	b.move_piece(scout.id, top)
	check(b.s.energy[0] == 2, "closed tile gives nothing")
	b.end_turn()
	b.end_turn()
	check(b.s.energy[0] == 3, "closed tile gives nothing at the start of a turn")
	check(b.next_turn_energy() == 5, "next turn's energy is predicted")
	b.end_turn()
	b.end_turn()
	check(b.s.energy[0] == 5, "starting the turn on an open tile gives 1")
	b.move_piece(scout.id, Vector2i(2, 0))
	var second := put(b, "scout", 0, Vector2i(2, 1))
	b.move_piece(second.id, top)
	check(b.s.energy[0] == 5, "a tile pays only once per turn")
	var third := put(b, "scout", 0, Vector2i(2, 2))
	b.move_piece(third.id, Vector2i(3, 2))
	check(b.s.energy[0] == 6, "stepping on an open tile gives 1 right away")
	b.end_turn()
	b.s.pieces.clear()
	b.end_turn()
	check(b.s.energy[0] == 5, "no piece on a tile, no extra energy")
	finished += 1


func test_effects() -> void:
	var b := Battle.create(1)
	b.s.energy[0] = 9
	b.s.hand[0] = ["strike", "mend"]
	var guard := put(b, "guard", 0, Vector2i(1, 1))
	var scout := put(b, "scout", 1, Vector2i(4, 1))
	check(not b.play_card(1, guard.pos), "cannot heal a healthy piece")
	guard.hp = 7
	check(b.play_card(1, guard.pos) and guard.hp == 8, "healing stops at full health")
	check(b.play_card(0, scout.pos) and b.piece_at(Vector2i(4, 1)).is_empty(), "strike destroys")
	check("scout" in b.s.discard[1], "destroyed piece goes to discard")
	finished += 1


func test_blocking() -> void:
	var b := Battle.create(1)
	var archer := put(b, "archer", 0, Vector2i(2, 2))
	var guard := put(b, "guard", 1, Vector2i(3, 2))
	var behind := put(b, "archer", 1, Vector2i(4, 2))
	check(behind.pos not in b.attack_targets(archer), "enemy piece blocks the shot")
	check(guard.pos in b.attack_targets(archer), "the blocker itself can be hit")
	behind.pos = Vector2i(4, 3)
	check(behind.pos not in b.attack_targets(archer), "no shots off the straight and diagonal lines")
	behind.pos = Vector2i(4, 4)
	check(behind.pos in b.attack_targets(archer), "diagonal shot is allowed")
	put(b, "guard", 1, Vector2i(3, 3))
	check(behind.pos not in b.attack_targets(archer), "diagonal shot can be blocked")
	b = Battle.create(1)
	archer = put(b, "archer", 0, Vector2i(2, 2))
	put(b, "guard", 0, Vector2i(3, 2))
	var target := put(b, "archer", 1, Vector2i(4, 2))
	b.attack(archer.id, target.pos)
	check(target.hp == 1 and archer.hp == 3, "archer shoots over its own guard unharmed")
	finished += 1


func test_hitting_back() -> void:
	# Attacker, target, tiles between them, and the damage the attacker takes.
	for c in [
		["archer", "archer", 2, 0], ["archer", "archer", 1, 0], ["archer", "spitter", 2, 0],
		["spitter", "archer", 1, 0], ["archer", "soldier", 2, 0], ["archer", "soldier", 1, 2],
		["soldier", "archer", 1, 2], ["soldier", "soldier", 1, 2],
	]:
		var what := "%s hits %s from %d" % [c[0], c[1], c[2]]
		var b := Battle.create(1)
		var attacker := put(b, c[0], 0, Vector2i(2, 1))
		var target := put(b, c[1], 1, Vector2i(2 + c[2], 1))
		var health: int = attacker.hp
		check(b.attack_outcome(attacker, target.pos).taken == c[3], what + ": preview")
		var hit := ComputerPlayer._best_hit(b, attacker, [] as Array[Vector2i], target)
		check((hit.loss > 0.0) == (c[3] > 0), what + ": the computer expects the same")
		check(b.attack(attacker.id, target.pos) and attacker.hp == health - c[3], what + ": damage taken")
	finished += 1


func test_merging() -> void:
	for card in Cards.ALL:
		if Cards.is_piece(card):
			check(Cards.ALL[card].range <= Cards.LONGEST_RANGE, "LONGEST_RANGE is too short for %s" % card)
			check(Cards.attack(card, true) > 3 * Cards.attack(card, false)
				and Cards.health(card, true) > 3 * Cards.health(card, false), "merged %s beats three" % card)
	var b := Battle.create(1)
	put(b, "soldier", 0, Vector2i(4, 0)).hp = 1
	b.s.hand[0] = ["soldier", "soldier"]
	b.s.energy[0] = 9
	check(not b.would_merge("soldier", 0), "two copies do not merge")
	b.play_card(0, Vector2i(0, 0))
	check(b.s.pieces.size() == 2 and b.would_merge("soldier", 0), "third copy would merge")
	check(not b.would_merge("soldier", 1), "the other side's pieces do not count")
	b.play_card(0, Vector2i(1, 4))
	check(b.s.pieces.size() == 1, "three become one")
	var p: Dictionary = b.s.pieces[0]
	check(p.merged and p.pos == Vector2i(1, 4) and p.hp == 14, "merged piece stands where placed, at full health")
	check(b.move_targets(p).is_empty(), "merged piece waits a turn")
	p.hp = 3
	p.attacked = false
	var guard := put(b, "guard", 1, Vector2i(2, 4))
	b.attack(p.id, guard.pos)
	check(guard.hp == 1, "merged piece hits harder than three")
	p.hp = 1
	p.attacked = false
	b.attack(p.id, guard.pos)
	check(b.s.discard[0].count("soldier") == 3, "destroyed merged piece returns three cards")
	finished += 1


func test_mulligan() -> void:
	var b := Battle.create(1)
	var before: Array = b.s.hand[0].duplicate()
	check(b.mulligan(), "can redraw the opening hand")
	check(b.s.hand[0].size() == 5 and b.s.draw[0].size() == 15, "new hand of five, no cards lost")
	check(b.s.hand[0] != before, "the hand changed")
	check(b.s.energy[0] == 2, "redrawing costs no energy")
	check(not b.mulligan(), "only one redraw")
	b.end_turn()
	check(b.s.energy[1] == 5, "opponent gets 1 extra energy")
	b.end_turn()
	check(not b.can_mulligan(), "no redraw after turn 1")
	b.end_turn()
	check(b.s.energy[1] == 5, "the extra energy is given only once (turn 2 is 3 + 2)")
	b = Battle.create(1)
	b.s.hand[0][0] = "scout"
	b.play_card(0, Vector2i(0, 0))
	check(not b.can_mulligan(), "no redraw after playing a card")
	var old := Battle.create(1).to_data()
	old.erase("mulligan_used")
	old.erase("extra_energy")
	old.erase("difficulty")
	check(Battle.from_data(old).end_turn(), "battles saved by version 8 still work")
	finished += 1


func test_decks() -> void:
	for id in Cards.DECKS:
		var cards: Array = Cards.DECKS[id].cards
		check(cards.size() == 20, "%s has 20 cards" % id)
		for card in cards:
			check(Cards.ALL.has(card), "%s has an unknown card %s" % [id, card])
		var b := Battle.create(1, Battle.Difficulty.NORMAL, [id, Cards.DEFAULT_DECK])
		check(b.s.draw[0].size() + b.s.hand[0].size() == cards.size()
			and (b.s.draw[0] + b.s.hand[0]).all(func(c): return c in cards), "player gets deck %s" % id)
		check(Battle.from_data(b.to_data()).s.decks == [id, Cards.DEFAULT_DECK], "decks are saved")
	var old := Battle.create(1).to_data()
	old.erase("decks")
	check(Battle.from_data(old).s.decks == [Cards.DEFAULT_DECK, Cards.DEFAULT_DECK],
		"battles saved before deck choice still work")
	finished += 1


func test_area_spells() -> void:
	var b := Battle.create(1)
	b.s.energy[0] = 9
	b.s.hand[0] = ["shockwave"]
	var mine := put(b, "guard", 0, Vector2i(1, 0))
	var near := put(b, "guard", 1, Vector2i(2, 2))
	var far := put(b, "scout", 1, Vector2i(6, 0))
	put(b, "guard", 0, Vector2i(1, 1))
	put(b, "guard", 0, Vector2i(1, 3))
	check(b.play_card(0, near.pos), "shockwave even when ahead on pieces")
	check(b.s.pieces.size() == 4 and near.hp == 5 and mine.hp == 8 and far not in b.s.pieces,
		"shockwave hits every enemy piece and no other")
	check(b.s.energy[0] == 2, "shockwave costs 7")

	b = Battle.create(1)
	b.s.hand[0] = ["web"]
	var big := put(b, "soldier", 1, Vector2i(4, 2))
	big.merged = true
	var blocker := put(b, "guard", 0, Vector2i(3, 2))
	check(b.play_card(0, big.pos), "web can be played")
	b.end_turn()
	check(b.move_targets(big).is_empty(), "a webbed piece cannot move")
	check(blocker.pos in b.attack_targets(big), "a webbed piece can still attack")
	var copy := Battle.from_data(b.to_data())
	check(copy.move_targets(copy.piece_at(big.pos)).is_empty(), "the web is saved")
	b.end_turn()
	b.end_turn()
	check(not b.move_targets(big).is_empty(), "the web wears off after one turn")

	b = Battle.create(1)
	for card in ["shockwave", "web"]:
		check(b.why_no_card(card) != "None of your pieces is hurt", "%s explains itself" % card)
	var held := put(b, "soldier", 1, Vector2i(4, 2))
	b.s.hand[0] = ["web"]
	b.play_card(0, held.pos)
	b.end_turn()
	check(b.why_no_move(held).begins_with("Stuck in a web"), "a webbed piece says why it cannot move")
	finished += 1


func test_screens_load() -> void:
	for path in ["res://game/main.gd", "res://game/battle_view.gd"]:
		var script: GDScript = load(path)
		check(script != null and script.can_instantiate(), "%s has an error" % path)
	finished += 1


func test_difficulty() -> void:
	for level in Battle.DIFFICULTY_NAMES.size():
		var b := Battle.create(1, level)
		b.end_turn()
		check(b.s.energy[1] == [2, 4, 4, 4][level], "early energy on level %d" % level)
	# Hard and Expert must decide the same whatever the player holds or anyone will draw.
	for level in [Battle.Difficulty.HARD, Battle.Difficulty.EXPERT]:
		var b := Battle.create(5, level)
		for i in 400:
			if b.is_over():
				break
			if b.s.active == Battle.ENEMY:
				var other := Battle.from_data(b.to_data())
				other.s.hand[0] = ["giant", "giant", "strike"]
				other.s.draw = [["giant"], ["giant"]]
				other.s.discard = [["giant"], ["giant"]]
				other._rng.seed = 999
				check(ComputerPlayer.choose(b) == ComputerPlayer.choose(other), "level %d peeked at hidden cards" % level)
			var copy := Battle.from_data(b.to_data())
			ComputerPlayer.act(copy)
			ComputerPlayer.act(b)
			check(copy.to_data() == b.to_data(), "level %d continues the same after reloading" % level)
		check(b.is_over(), "battle on level %d ends" % level)
	finished += 1


func test_clean_kills() -> void:
	# The archer must shoot first, so that the soldier can finish and survive.
	var b := Battle.create(1)
	var archer := put(b, "archer", 0, Vector2i(2, 1))
	var soldier := put(b, "soldier", 0, Vector2i(3, 2))
	var knight := put(b, "knight", 1, Vector2i(4, 1))
	soldier.merged = true
	soldier.hp = 5
	b.s.hand[0] = []
	var plan: Dictionary = ComputerPlayer._best(ComputerPlayer._kill_plans(b), 0.0)
	check(ComputerPlayer._perform_all(b, plan.steps), "kill plan can be carried out")
	check(b.piece_by_id(knight.id).is_empty() and not b.piece_by_id(soldier.id).is_empty()
		and not b.piece_by_id(archer.id).is_empty(), "knight destroyed without losses")
	# Clear the tile, then step on it with another piece.
	b = Battle.create(1)
	b.s.turn = 5
	b.s.hand[0] = []
	put(b, "archer", 0, Vector2i(1, 2))
	put(b, "scout", 0, Vector2i(2, 3))
	put(b, "scout", 1, Vector2i(3, 2)).hp = 2
	for kill in ComputerPlayer._kill_plans(b):
		if not ComputerPlayer._steal_plans(b, kill).is_empty():
			var energy: int = b.s.energy[0]
			check(ComputerPlayer._perform_all(b, ComputerPlayer._steal_plans(b, kill)[0]), "steal plan can be carried out")
			check(b.s.energy[0] == energy + 1, "stealing a tile gives energy")
			finished += 1
			return
	check(false, "no way found to steal the tile")


func test_bad_save_is_ignored() -> void:
	SaveGame.clear()
	check(SaveGame.restore() == null, "no save, nothing to continue")
	var file := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	file.store_var({"version": -1})
	file.close()
	check(SaveGame.restore() == null, "save from another version is ignored")
	finished += 1


## The computer plays both sides. Also saves and reloads after every action and
## checks that the battle continues exactly like one that was never interrupted.
func test_full_battles() -> void:
	var wins := [0, 0]
	var turns: Array[int] = []
	for i in 200:
		# Every pairing of decks gets its turn.
		var ids := Cards.DECKS.keys()
		var decks := [ids[i % ids.size()], ids[(i / ids.size()) % ids.size()]]
		var b := Battle.create(i, Battle.Difficulty.NORMAL, decks)
		var copy := Battle.create(i, Battle.Difficulty.NORMAL, decks) if i < 10 else null
		var actions := 0
		while not b.is_over() and actions < 5000:
			ComputerPlayer.act(b)
			actions += 1
			if copy != null:
				SaveGame.store(copy)
				copy = SaveGame.restore()
				ComputerPlayer.act(copy)
				check(copy.to_data() == b.to_data(), "reloaded battle differs (seed %d)" % i)
			for side in 2:
				var count: int = b.s.draw[side].size() + b.s.hand[side].size() + b.s.discard[side].size()
				for p in b.s.pieces:
					if p.owner == side:
						count += 3 if p.merged else 1
				check(count == Cards.DECKS[b.s.decks[side]].cards.size(), "cards lost or duplicated (seed %d)" % i)
				check(b.s.energy[side] >= 0, "negative energy")
		check(b.is_over(), "battle never ends (seed %d)" % i)
		if b.is_over():
			wins[b.s.winner] += 1
			turns.append(b.s.turn)
	turns.sort()
	print("200 battles: first side won %d, second %d. Turns: shortest %d, middle %d, longest %d" % [
		wins[0], wins[1], turns[0], turns[turns.size() / 2], turns[-1]])
	finished += 1
