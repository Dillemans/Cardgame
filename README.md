# Cardgame

Setup works

A single-player card and board game made with Godot 4.8. Early prototype: one battle, first drawn graphics.

- **Play:** open Godot, choose Import, select `project.godot`, then press F5.
- **Plan and rules:** [docs/game-plan.md](docs/game-plan.md)
- **Change card numbers and decks:** `game/cards.gd`
- **Compare the decks:** `godot --headless --path . -s tests/balance.gd`
- **Change pictures:** `assets/` (one SVG per card in `assets/cards/`), colours in `game/look.gd`
- **Automated checks:** `godot --headless --path . -s tests/test_battle.gd`
