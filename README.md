# Cardgame

Setup works

A single-player card and board game made with Godot 4.8. Early prototype: one battle, made for a phone held sideways.

- **Play:** open Godot, choose Import, select `project.godot`, then press F5.
- **Plan and rules:** [docs/game-plan.md](docs/game-plan.md)
- **Change card numbers and decks:** `game/cards.gd`
- **Compare the decks:** `godot --headless --path . -s tests/balance.gd`
- **Change pictures:** `assets/cards/` has one picture per card, 3 wide by 4 high. Save a new one under the same name to replace it.
- **Automated checks:** `godot --headless --path . -s tests/test_battle.gd`
