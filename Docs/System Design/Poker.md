
# Poker

Pistoleros of Santa Rose has a way to gamble through Poker. Poker variation used is Texas hold 'em with four different suits.

**Status (2026-12-19):** D0–D4 are implemented. Production saloon entrance/return, Party-wallet settlement, positional 2/4 blinds, clockwise rotation, progression hand cap, AI sweep reset, settled-table persistence and per-Town dealt-card backs landed in D3. D4 adds the shuffle/deal phase gate with a twice-played six-frame deck shuffle animation, per-actor outlined action feedback (Pass/Call/Raise/Fold, 0.75 s float), non-layout overlapping chip stacks, an on-board winner/hand result with a direct count-up into the winner's seat money, turning reveal and rank-forming shared-card highlights, card return to the deck with highlight reset, and Fold at the bottom-left with Hands/Help at the right edge of the bottom-right quadrant. Flushes and straights both require five cards; straight flushes retain their four-card rule. All-in live seats are skipped for further actions so they cannot trap a solvent actor in repeated turns.

## Rules

- Four player maximum
- Max bets based on progress in story
- First player to go changes clockwise
- If player wins all money from other players they reset when leaving town

## Game loop

1. Deck is shuffled
2. All players get dealt two cards
3. Three cards placed facing up on table
4. Players Pass, Raise, Call, or Fold
5. Additional card is placed facing up on the table
6. Players Pass, Raise, Call, or Fold
7. One last card is placed facing up on the table
8. Players Pass, Raise, Call, or Fold
9. Hands are shown and counted
10. Winnings are given to the highest hand

- All players must Call or Fold on Raise, or Raise themselves
    - If all players Pass, no Call or Fold is needed
- If even hands, winnings are split

## Polish

Polish iteration for the Poker minigame. Implemented in 2026-12-19: `Minigames/Poker/Chip.tscn` and `ChipStack.tscn` render the bet/pot chip stacks as a fixed 180×55 non-layout overlay with two-row `Player`/`Total` captions and amounts to the left of their respective piles, so chip or amount changes cannot move the layout, `Popups/ActionFeedback.tscn` renders the actor action text on a slightly transparent rounded background, and `BoardResult.tscn` renders a concise, single-line large outlined winner/hand label and the Deal Again/Leave acknowledgement inside the same 55 px `TableBetsCenterContainer` betting-content area. The container and both children stay above the shared-card row, leaving a clear gap to the cards below. There are no losers, total or separate winnings labels and no end-result popup or duplicate result-card view. The winnings count directly into the winner's existing seat-money label. `Card.gd` turns cards on reveal, `Card.tscn` fills each 50×74 card slot so card edges align with the slot bottom, `Poker.gd` highlights only rank-forming shared cards and returns cards to the deck, and `Poker.tscn` shows each opponent's name in the former `Player` label slot with Money/Bid below and no duplicate name in the value column, with Player 3's value column fixed-width so its cards stay in place as values change, places Fold at the grid quadrant's bottom-left with a spacer aligning Hands/Help to its right edge. The authored rest sprite remains `CardDeckRed2.png`; during a shuffle the deck plays all six frames of `CardDeckRedShuffle.png` twice (31×39 per frame at 16 fps, 0.75 s total) without rotating, then returns to the rest sprite. Town-specific backs apply only to dealt face-down cards. `TestPokerPresentation` covers the presentation contract at 640×360.

### Features

- Add blinds
    - 4 for big blind, 2 for small blind
- Card backs use `CardBackRed.png` by default, with a Town-id-selected `CardBack*.png` texture per table; the deck rests on `CardDeckRed2.png` and plays `CardDeckRedShuffle.png` twice during the shuffle
- Flushes and straights require five cards; four-card straight flushes retain their straight-flush rank
- Move Fold to the bottom-right grid quadrant, aligned to the quadrant's bottom-left, with a spacer keeping Hands and Help aligned to the quadrant's right edge

### Animations and flow polish

Make the flow and animations more defined and slick. Polished flow:

1. Retain the card dealing animation
    - Add a short card deck shuffling animation
2. Show a text when an actor chooses an option
    - Each actor shows a text separately where they are on the screen
    - Short animation for the text where it floats upward slowly for 0.75 seconds
    - During the animation nothing can be interacted with, let the player time to understand the actions
    - Different colors for different actions
3. Show chips in the middle based on how much money is bet
    - Animate the chips subtly, maybe when chips are added they emit a quick subtle particle burst, or they pulse slightly
    - Add the chips in rapid sequence
    - Show the chips in stacks, like poker chips usually stack, instead of a grid
    - Put fixed two-row indicators to the left of each pile: `Player` above the player's contribution amount and `Total` above the combined pot amount
4. Show the cards and results on the board at the end of a round clearly
    - Let player look at the end state until they decide to move on
    - Keep the revealed hole cards and shared cards in their normal board slots; do not open an end-result popup
    - The player clicks a board button to dismiss the results, either play another round or leave the minigame
    - Show the winning player and their hand on the board in one concise outlined line (for example `Player 1 (Royal Straight Flush)`); do not add a losers line
    - Show animation for the player who gets the money
        - The winner's existing seat-money value counts up directly to the settled amount; no separate total or winnings labels
    - Add an animation for the cards turning when they are revealed
    - Add animations for the shared cards that form the winning rank, excluding kickers
        - Slightly move the shared cards downwards so they are highlighted
    - Animation for putting the cards back into the card stack
