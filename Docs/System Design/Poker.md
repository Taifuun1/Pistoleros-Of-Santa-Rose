
# Poker

Pistoleros of Santa Rose has a way to gamble through Poker. Poker variation used is Texas hold 'em with four different suits.

## Rules

- Four player maximum
- Max bets based on progress in story
- First player to go changes clockwise
- Maybe if player wins all money from other players the players reset when leaving town?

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

Polish iteration for the Poker minigame.

### Features

- Add blinds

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
4. Show the cards and results at the end of a round clearly
    - Let player look at the end state until they decide to move on
    - The player needs to click on a button to dismiss the results, either play another round or leave the minigame
    - Show all the cards and the winners and losers
    - Show animation for the player who gets the money
        - The total money is counted up, while a number indicating the winnings is counting down
    - Add an animation for the cards turning when they are revealed
    - Add animations for the shared cards that contributed to the winning hand
        - Slightly move the shared cards downwards so they are highlighted
    - Animation for putting the cards back into the card stack
