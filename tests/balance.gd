extends SceneTree
## Computer against computer, every deck against every other one, both ways
## round so that going first evens out. Not a pass or fail test.
## Run: godot --headless --path . -s tests/balance.gd -- [level 0-3] [battles per seat]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var level := int(args[0]) if args.size() > 0 else Battle.Difficulty.NORMAL
	var battles := int(args[1]) if args.size() > 1 else 500
	var ids := Cards.DECKS.keys()
	for a in ids.size():
		for b in range(a + 1, ids.size()):
			var wins := [0, 0]
			var merges := [0, 0]
			var turns := 0
			for seat in 2:
				var decks := [ids[a], ids[b]] if seat == 0 else [ids[b], ids[a]]
				for i in battles:
					var battle := Battle.create(i, level, decks)
					while not battle.is_over():
						var side: int = battle.s.active
						ComputerPlayer.act(battle, level)
						for e in battle.events:
							if e.type == "merge":
								merges[side ^ seat] += 1
						battle.events.clear()
					wins[battle.s.winner ^ seat] += 1
					turns += battle.s.turn
			var total := battles * 2
			print("%s level %d: %s won %d%%, %s won %d%% of %d battles. Merges per battle %.2f and %.2f. Average %.1f turns." % [
				Battle.DIFFICULTY_NAMES[level], level, ids[a], roundi(100.0 * wins[0] / total),
				ids[b], roundi(100.0 * wins[1] / total), total,
				float(merges[0]) / total, float(merges[1]) / total, float(turns) / total])
	quit()
