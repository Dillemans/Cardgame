# Game plan

Build a deck, place its pieces on a small board, and outsmart a computer opponent at your own pace.

## Agreed

- One player against the computer. PC first, Steam later.
- No stress: no timers. Simple to play, hard to master.
- One battle takes 3 to 15 minutes.
- Energy starts low and grows every turn of a battle.
- Capturing resource tiles gives extra energy.
- The player moves every piece on purpose. Pieces differ in how they can move.
- The computer's plans are not shown.
- Win by destroying the enemy base. After a loss you can simply go again.
- Three copies of a piece merge into a stronger one **during a battle only**. Every battle starts fresh.
- Everything is saved after each action, so you can quit mid-battle and continue exactly there.
- Placeholder graphics and simple animations for now.

## Build order

1. **One battle:** board, cards, simple opponent, saving *(this version)*
2. **Merging during battle**, with card ranks
3. **Themed sets** that strengthen each other
4. **Around the battle:** menu, collection, maybe a shop *(to be designed together)*

Later idea: challenge events made of several battles.

## First version of the rules (all open to change)

- The board is 7 by 5 tiles. Each base has 20 health.
- You have 2 energy on turn 1, then 1 more each turn, up to 8. Each captured resource tile adds 1. Unused energy is lost.
- You draw 5 cards each turn and discard what is left at the end.
- Pieces are placed in the two columns on your own side and can act from the next turn.
- Each turn a piece can move once and then attack once. Attacking ends its turn.
- When pieces fight, both deal their damage at the same moment, even if one or both are destroyed. Only a ranged piece attacking from a distance its target cannot reach avoids being hit. Later, abilities may change this.
- Resource tiles open on turn 3. A piece already waiting on one captures it at that moment; after that, walking onto one captures it. It stays yours until the enemy walks onto it.
- A destroyed piece goes to your discard pile, so you can draw it again.
- The computer follows the same rules with the same deck. Because you go first, it gets 2 extra energy on its first two turns.
