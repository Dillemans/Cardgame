# Game plan

Build a deck, place its pieces on a small board, and outsmart a computer opponent at your own pace.

## Agreed

- One player against the computer. PC first, Steam later.
- No stress: no timers. Simple to play, hard to master.
- One battle takes 3 to 15 minutes.
- Energy starts low and grows every turn of a battle.
- Stepping on resource tiles, or starting a turn on them, gives extra energy.
- The player moves every piece on purpose. Pieces differ in how they can move.
- The computer's plans are not shown.
- Win by destroying the enemy base. After a loss you can simply go again.
- Three copies of a piece merge into a stronger one **during a battle only**. Every battle starts fresh.
- Everything is saved after each action, so you can quit mid-battle and continue exactly there.
- Placeholder graphics and simple animations for now.

## Build order

1. **One battle:** board, cards, simple opponent, saving *(done)*
2. **Merging during battle** *(first version done)*, maybe more ranks later
3. **Themed sets** that strengthen each other
4. **Around the battle:** menu, collection, maybe a shop *(to be designed together)*

Later idea: challenge events made of several battles.

## First version of the rules (all open to change)

- The board is 7 by 5 tiles. Each base has 20 health.
- You have 2 energy on turn 1, then 1 more each turn, up to 8. Resource tiles can add more. Unused energy is lost.
- You draw 5 cards each turn and discard what is left at the end.
- On turn 1, before playing anything, you can draw a new hand once. The opponent then gets 1 extra energy on its next turn. The computer may do the same, and does so if it cannot afford any piece.
- Pieces are placed in the two columns on your own side and can act from the next turn.
- Each turn a piece can move once and then attack once. Attacking ends its turn.
- When pieces fight, both deal their damage at the same moment, even if one or both are destroyed. Only a ranged piece attacking from a distance its target cannot reach avoids being hit. Later, abilities may change this.
- Resource tiles open on turn 3. From then on a tile gives 1 energy right away when a piece steps on it, and 1 again at the start of each turn a piece is still there. Nobody owns a tile, and each tile pays at most once per turn. This rewards daring moves with cheap pieces.
- Ranged pieces shoot only in straight or diagonal lines. They shoot over their own side's pieces, but enemy pieces block the shot.
- When you place the third copy of a piece while two are on the board, they merge into one piece where the third was placed, so strength cannot jump forward. It is stronger than the three together: their combined attack plus 1, combined health plus 2, 1 extra step, and full health, and can act from the next turn. When destroyed, all three cards go to the discard pile. Merged pieces do not merge again.
- The deck has three of each basic piece, one Knight, one Giant and three effects.
- A destroyed piece goes to your discard pile, so you can draw it again.
- The computer follows the same rules with the same deck. Because you go first, it gets 2 extra energy on its first two turns.
