# Game plan (temporary)

> **This plan is temporary.** It is a starting point, not a final design. Everything in it, including what is listed as agreed or decided, can change as we play and learn. We will improve it together when we are ready. Until then, use it as the current direction, and discuss changes before making them.

Build a deck, place its pieces on a small board, and outsmart a computer opponent at your own pace.

## Agreed

- One player against the computer. Android phone first, PC and Steam later.
- No stress: no timers. Simple to play, hard to master.
- One battle takes 3 to 15 minutes.
- Energy starts low and grows every turn of a battle.
- Stepping on resource tiles, or starting a turn on them, gives extra energy.
- The player moves every piece on purpose. Pieces differ in how they can move.
- The computer's plans are not shown.
- Win by destroying the enemy base. After a loss you can simply go again.
- Three copies of a piece merge into a stronger one **during a battle only**. Every battle starts fresh.
- Everything is saved after each action, so you can quit mid-battle and continue exactly there.
- Graphics are a first drawn style, inspired by Faeria: storybook islands in a teal sea, with a character for every card. Animations are simple for now.

## First complete version

Goal: a friend can play it five times without any explanation.

**Decided**

- Two ready-made decks that play differently. A third can follow once two are fun.
- Players cannot build their own deck yet.
- The reason to keep playing is beating higher difficulties. Unlocking cards comes later.
- It runs on an Android phone first. PC is needed later for Steam.
- The game stays a Godot project. "Easy to open" means exporting it, so players do not need Godot.

**Must have, in suggested build order**

1. Easy to open, without importing into Godot (Android app suggested, not tried yet)
2. Difficulty levels: Easy, Normal, Hard and Expert *(first version done)*
3. Two decks: Starter and Swarm *(first version done)*
4. Choosing a deck and difficulty before a battle *(done)*, and a collection screen to look at all cards
5. A short tutorial battle instead of the help text, simple sounds and better animations

**Nice to have:** building your own deck, unlocking cards by winning, win statistics.

**Later:** shop, story, final art and music, challenge events made of several battles, the Steam release.

## Done so far

- One battle with board, cards, computer opponent and saving
- Merging during battle (more ranks are possible later)
- Mulligan, and piece details when tapped

## How the graphics help you read the game

- Your land is green and the enemy's is autumn red. You place pieces on your own land.
- Gold always means energy: the gems on cards, your energy and the wells (the resource tiles).
- Crossed swords are attack, a heart is health. The heart turns red when a piece is hurt.
- Arrows on a card show how the piece moves: straight, diagonal or leaping. A bow means it shoots.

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
- A deck has 20 cards. Before a battle you pick Starter or Swarm.
- Starter has three of each basic piece, one Knight, one Giant and three effects, one of them Shockwave: 3 damage to every enemy piece.
- Swarm has cheap, fragile pieces that merge often: Rats, Wasps, Spitters, Beetles, two Queens and four effects, one of them Web: enemy pieces cannot move next turn.
- A destroyed piece goes to your discard pile, so you can draw it again.
- The computer follows the same rules and picks one of the decks at random. Because you go first, it gets 2 extra energy on its first two turns, except on Easy.
- On Easy and Normal the computer judges each action by itself.
- On Hard it tries out its best options and your possible reply, and fights for the board before it goes for the base.
- On Expert it also combines pieces for clean kills, steals resource tiles, and expects you to do the same. It gets no more energy than on Normal and Hard: it should win by being smart.
- The computer never looks at your hand or at cards still to be drawn.
