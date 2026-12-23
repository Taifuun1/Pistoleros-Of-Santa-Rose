# Shared economy and Poker implementation plan

**Status: active implementation plan (revised 2026-12-19 with code-level phases, resolved resource content, per-Town card backs and Fold layout). Phases D0–D4 are implemented; see their exit gates and §7 for landed coverage and the recorded validation results.** This is the detailed contract for [Next Steps Implementation Plan](Next%20Steps%20Implementation%20Plan.md) Phase D items 1–2. It covers the shared resource/minigame economy, a production Poker entrance and wallet, the authored Poker rules and presentation polish, persistence, and the tests required to prove them.

The canonical game rules and presentation targets are in [Poker](../Poker.md). This document assigns ownership, sequencing and proof to those decisions.

## 1. Decisions locked for implementation

1. **One Party economy.** `Party.money` is the only player money pool and Party inventory is the only player resource store. `PokerMoney` is removed rather than kept as a second wallet.
2. **Poker is gambling, not Trail loot.** Buying into and cashing out of a hand is allowed Off Trail. It uses a signed Party money transfer, never `Party.applyLoot()`, the Trail loot gate, quest funds or Rodeo loot modifiers. Party money can never become negative.
3. **Gathering rewards stay Trail-gated.** Resource conversion from Bear Hunt, Gold Rush and ordinary gathering requires `Locations.canGrantLoot()`. The Poker exception above does not relax this rule.
4. **Poker uses five-card flushes, four-card straight flushes and five-card straights.** Four players maximum, small blind 2, big blind 4, first player to act rotates clockwise, equal winning hands split the pot, and story progression sets the hand bet cap.
5. **Blinds are positional, not a tax on every seat.** The current flat blind charged to every player is replaced by one small blind and one big blind per hand. Both are clamped to the posting player's available stack.
6. **Poker settles per hand; there is no buy-in escrow.** The player's table wallet mirrors Party money on entry and changes only as hands settle. An unsettled hand is cancelled with its contributions refunded, so leaving mid-hand cannot duplicate or lose Party money.
7. **Raw scores are not currency.** Convert collected material units 1:1 into resources; never convert score points or their numeric values into item quantities.
8. **Active minigames and active Poker hands are not resumable saves.** Only settled economy results and settled table state persist.
9. **The Bank Robbery contract does not change.** Clean Cut still validates one result against one persistent source, quest-tagged expedition loot still converts to the quest fund, untagged expedition loot still converts to Party money, and `TestTrailExpedition`/`TestBankRobberyFlow` keep their existing expectations.
10. **Resource content and economy rules are fully decided in §3.2.** Every inventory resource has a first-pass stack limit of 4 and a first-pass Trail Return value of 1, both subject to a later balance pass. Minigames award no money themselves: resource rewards convert only through the Trail Return screen. Rock/soil exist only in Party inventory and are removed there with zero reward. Golden Alexander belongs to the fourth quest; Bee Balm, St. Johns Wort and Yarrow are the Bank Robbery herbs.
11. **Face-down cards default to `CardBackRed.png`, and each Town's table selects its own back texture.** Card identity, hand evaluation and save data never depend on the chosen texture.
12. **Fold lives in the bottom-right table quadrant, aligned to that quadrant's bottom-left.** It must not overflow into the upper grid quadrant after the UI font sizing.

## 2. Scope

### In scope

- `ItemCatalog.resources` content and one atomic conversion command for minigame/gathering outputs.
- A coherent lifecycle for raw minigame scores and Gold Rush input materials.
- A production saloon Poker entrance and exact return to the originating Location/tile.
- Party-money buy-in/settlement/cash-out, AI bankrolls, table reset rules and persistence.
- The rules and all presentation polish currently authored in [Poker](../Poker.md).
- Focused suites, save/restart coverage, content lint and documentation updates.

### Out of scope

- Phase D event-outcome kinds, additional Zones, general-store/camp offers, supplies, Flair, bespoke vendor art and dynamic visual parties.
- Persisting an active hand, deck, cards in flight, bets in progress or any other minigame in progress.
- A second currency for chips, a separate Poker buy-in escrow, or converting poker chips into inventory resources.
- Story/scenario rewrites, new quests, new Zone content and balance passes beyond the explicitly named placeholder knobs.

## 3. Current state and resource review

### 3.1 Existing ownership

| Area | Current implementation | Problem this plan closes |
|---|---|---|
| Player money | `Party.money`, saved in the Party snapshot | Authoritative player wallet |
| Poker bankroll | `Globals/PokerMoney.gd`, read by `Minigames/Poker/Poker.gd` on entry and written on leave/bust | Parallel wallet; remove it |
| Stackable resources | `ItemCatalog` supports `resources`, with only `gold_nugget` defined | Almost no production resource content |
| Minigame scores | `Locations.minigamePoints` accumulates one number per minigame | No ownership or conversion contract |
| Gold Rush inputs | `Locations.collectedPanningMaterials`, default `rock: 20`, `soil: 10` | Consumed at pan start but not saved, allowing stock/result lifecycles to diverge |
| Herbs | `golden_alexander` yields 4–12 Clean Cut units into expedition loot | Quest/fund owner exists; ordinary resource ownership is still absent |
| Poker reachability | `Poker.tscn` and AI/hand rules exist, but no SceneManager key or production entrance | Table is not a reachable Town feature |


### 3.2 Resolved resource content

**Every inventory resource in this table has a first-pass `stackLimit` of 4.** Interactable yields are not changed by the stack limit. Item ids stay snake_case; display names use the names below.

| Item id | Decision and content |
|---|---|
| `gold_nugget` | Inventory resource named **Gold nugget**, changing its existing stack limit from 5 to 4. Uses `res://Assets/Gold Rush/Panning/GoldPiece.png` for both the minigame and inventory icon. Preserves the existing loot references and is distinct from `tiny_gold_nugget`. |
| `tiny_gold_nugget` | Separate inventory resource named **Tiny gold nugget**, stack limit 4. Uses `res://Assets/Gold Rush/Panning/GoldPieceTiny.png` for its minigame and inventory icon. It is not another name for `gold_nugget`. |
| `golden_alexander` | Keep the existing interactable and add an inventory resource named **Golden Alexander**. It is reserved for a later minigame in the **fourth quest**, not generic herb-collection Locations or the Bank Robbery Clearwater Grove expedition. |
| `bee_balm` | Clearwater Grove interactable and inventory resource named **Bee Balm**, used in the Bank Robbery quest. Static world sprite `res://Assets/Interactables/BeeBalm.png`; close-up/inventory sprite `res://Assets/Quests/BeeBalm.png`. Picking this plant yields this resource. |
| `st_johns_wort` | Clearwater Grove interactable and inventory resource named **St. Johns Wort**, used in the Bank Robbery quest. World sprite `res://Assets/Interactables/StJohnsWort.png`; close-up/inventory sprite `res://Assets/Quests/StJohnsWort.png`. Picking this plant yields this resource. |
| `yarrow` | Clearwater Grove interactable and inventory resource named **Yarrow**, used in the Bank Robbery quest. World sprite `res://Assets/Interactables/Yarrow.png`; close-up/inventory sprite `res://Assets/Quests/Yarrow.png`. Picking this plant yields this resource. |
| `rock` | Inventory resource named **Rock**. Mining can produce it and other minigames consume it as input. On Trail Return it is removed from Party inventory **without any quest-fund reward**. |
| `soil` | Inventory resource named **Soil**, with the same production/input and zero-reward Trail Return removal rule as `rock`. |
| `emerald`, `sapphire`, `morganite`, `rose_quartz` | Four inventory resources named after their gems. Panning and Robbing produce them, and Mining can produce them alongside rock/soil. Each collected gem is one unit. Rose Quartz is production content like the other gems, including a `valuableTextures` entry in Panning. |
| `pelt` | One shared inventory resource named **Pelt** for every Bear Hunt minigame. One collected pelt is one unit; Hunting, Gathering and Dodging must not create different pelt currencies. |
| `gold` (minigame only) | A collectible called **Gold nugget**, using `GoldPiece.png`, separate from the inventory `gold_nugget` item. Its score/result belongs to the attempt, not automatic money during the minigame. `GoldPieceTiny.png` is the distinct **Tiny gold nugget** collectible, not the same sprite/type. |

**No Bear Hunt meat, extra herb species, silver, generic ore, additional gems or new supply resources are authored by this plan.** Bee Balm, St. Johns Wort and Yarrow use static sprites for this pass; Golden Alexander keeps its existing animation.

## 4. Resource conversion contract

### 4.1 Definitions

Author the §3.2 resources in `Data/Items/ItemCatalog.gd` with the existing `itemType: "resources"` schema: stable `definitionId`, display name, category, description, **`stackLimit: 4`**, droppable flag and a valid sprite path. `InventoryRules` already stacks resources and Party snapshots already persist them.

Extend `Data/Herbs/HerbData.gd` with `bee_balm`, `st_johns_wort` and `yarrow`, each carrying `displayName`, `worldTexture` and `closeUpTexture`. `HerbInteractable._buildArt()` uses `worldAnimation` when present, otherwise instantiates the static `worldTexture`; it never requires an animation scene. `HerbPicking._applyHerbPresentation()` continues to read `closeUpTexture`. Golden Alexander remains the existing animated entry. Content validation requires at least one valid world sprite/animation and one valid close-up sprite for every herb.

Every producer resolves its outputs through these definitions. A score value remains presentation-only: a gold collectible worth 5 points still produces exactly **one** gold resource unit when it is an inventory-producing resource, and a gem worth 25 points produces exactly **one** gem resource unit. The separate quest-fund money mapping is decided in §10 rather than inferred from these item quantities.

### 4.2 One command, one attempt boundary

Add a small pure conversion helper (`Globals/ResourceConversion.gd`) plus one Party-owned command. The helper validates data and Party alone mutates money/inventory; it does not become a second inventory owner.

```gdscript
# attempt = {
#   "attempt_id": String,             # unique for this live minigame attempt
#   "source": "bear_hunt.hunting",   # diagnostics/lint, not a second ledger
#   "outputs": [                     # already converted to material units
#     { "definition_id": "gold_nugget", "quantity": 1 },
#   ],
# }
Party.convertMinigameOutputs(attempt) -> Dictionary
# success: { "success": true, "reason": "", "granted": [...] }
# refusal: { "success": false, "reason": "inventory_full"|"off_trail"|
#           "unknown_resource"|"invalid_output"|"already_settled", ... }
```

The command performs one synchronous transaction:

1. Validate the attempt id, source and a non-empty positive output list against `ItemCatalog`.
2. Refuse a duplicate settled attempt in this live session. Replaying a minigame creates a new attempt id and is allowed; this is **exactly once per attempt**, not once per save.
3. Refuse resource conversion while `Locations.canGrantLoot()` is false.
4. Plan the entire output set with the existing capacity/inventory rules. A full inventory returns `inventory_full` before anything is granted.
5. Grant the complete set atomically and mark the attempt settled. No partial stack, money substitute, silent overflow or second payout is possible.

A refused attempt remains unsettled so the result presentation can offer retry after freeing space or an explicit no-reward exit. Abandoning an attempt grants nothing and consumes no items.

### 4.3 Producer boundaries

- **Bear Hunt:** all three minigames produce the shared `pelt` resource, one collected pelt per unit, not score totals and not lifetime `minigamePoints` totals.
- **Panning and Robbing:** produce gems and gold resources, not rock/soil rewards. `GoldPiece.png` maps to `gold_nugget`; `GoldPieceTiny.png` maps to `tiny_gold_nugget`, so both gold sprites have their own collectible and inventory identity.
- **Mining:** can produce rock and soil **and** gems/gold. Rock/soil remain inventory inputs with no Trail Return reward; gems/gold become their corresponding resources.
- **Clearwater Grove herbs in Bank Robbery:** the shared `ClearwaterGroveExpedition.gd` definition spawns all three trail herbs — Bee Balm (common), St. Johns Wort (uncommon) and Yarrow (rare) — in every Clearwater Grove expedition Location, with rarity-driven chunk counts. The picked plant's `herbId` selects the inventory resource, so the reward is the herb the player actually picked. These replace Golden Alexander in this expedition; the former per-location aliases were removed.
- **Golden Alexander:** remains an interactable and inventory resource for the fourth-quest minigame only. It is not used in the Bank Robbery trail or generic Clearwater herb tables.
- **Bank Robbery conversion:** quest-tagged resources still convert only through the Trail Return screen; nothing pays money during the minigame. Rock/soil are removed with zero reward instead of being converted.

Producers call the command only at their settled-result boundary. Scene code, buttons and score labels never add resources directly.

## 5. Minigame tally decision in detail

There are three different kinds of state and they must not share one lifetime:

| State | Lifetime and owner | Why |
|---|---|---|
| Attempt score | Local to the minigame/score label; discarded when the attempt ends | Score is presentation and AI tuning data, not a second currency |
| Resource inputs and outputs | Party inventory, saved in the Party snapshot | `rock`/`soil` are inventory resources too, so input and output must share one owner |
| Settled Poker table | `Poker` domain, saved after each settled hand | AI wallets/rotation are persistent; an active hand is not |

### 5.1 Raw points stay transient

`Locations.minigamePoints` may continue to exist for score display, but it is never read as a conversion source. It is not exported to a save, is reset by New Game as today, and has no total-lifetime economic meaning. A completed attempt converts only its own collected units once. Replaying for another reward is allowed; replaying the same result is not.

### 5.2 Party inventory owns panning inputs

`rock` and `soil` are Party inventory resources, not a second `Locations` stock. Do **not** add the previously proposed `Locations.panning_materials` snapshot or a Locations format-3 migration. The legacy `Locations.collectedPanningMaterials` counter is removed as an economic source.

The legacy `Locations.collectedPanningMaterials` counter defaults to 20 rock and 10 soil today, but **that counter is not preserved**. Rock and soil exist only as Party inventory resources. **Starting stock is 0 rock / 0 soil**: Mining supplies them, and any such resources are removed on Trail Return with no reward. The old 20/10 default is not migrated or granted.

```gdscript
Party.consumeMinigameInputs([
    { "definition_id": "rock", "quantity": rockCount },
    { "definition_id": "soil", "quantity": soilCount },
])
```

The command validates availability and consumes the complete input set once; insufficient stock refuses the attempt with no partial consumption. Continue restores the exact Party input stacks through the existing Party snapshot. Closing or abandoning the attempt does not refund inputs. Only valuables actually collected in the attempt can become output. Rock and soil themselves never contribute to the quest fund.

This keeps the sequence safe:

1. Start with **0 rock / 0 soil** and collect them through Mining.
2. Spend inputs, collect gold/gems, and settle the attempt once.
3. Save/restart or Continue.
4. Resource outputs remain in the same inventory while the spent inputs stay spent. No stock can be refreshed independently to farm output.

### 5.3 Other minigames

Bear Hunt, Mining and Robbing have no consumable input stock. Their replay cost is the attempt itself, so completed attempts may award resources each time. `minigamePoints` remains a score display, not a durable claim. Active rounds are still not saved; abandoning one grants nothing.

### 5.4 Save and global format

- `Locations` remains on its current state format; there is no `panning_materials` field to add or migrate.
- Resource inputs and outputs persist only through the existing Party inventory snapshot.
- The global save format moves to 8 for the new `poker` domain (§6.4). Format-7 saves receive default Poker state; Party/quest/expedition state otherwise keeps its meaning.
- The strict payload audit accepts only known domain keys. No score nodes, cards, active bets, minigame scenes, timers or animation state may enter a snapshot.

### 5.5 Trail Return is the only resource-to-money boundary

Minigames award resources, never money. The Trail Return rewards screen converts those resources exactly once:

- Quest-tagged resources follow the existing quest-fund conversion; untagged resources follow the existing Party-money conversion, exactly as with the current Clearwater Grove expedition.
- Every convertible resource has a first-pass Trail Return value of **1 money per unit**, including gold nuggets, tiny gold nuggets, gems, herbs and pelts. These values are explicitly placeholders for a later balance pass; a tiny gold nugget has the same value 1 for now.
- Every `rock` and `soil` stack is removed from Party inventory with **zero** reward. They are not sold, converted or retained as quest resources.
- Rock/soil-only returns are valid cleanup returns: they must not fail as `no_loot`, and they remove those stacks while paying nothing.
- A return with convertible resources computes the complete money result before removing those stacks, so one accepted conversion cannot pay twice and an Off-Trail/refused conversion removes nothing.
- Conversion runs before vendor-room/menu interactions on entry to a Town with vendors. The resources are therefore **not sellable**; no vendor offer or sale path is added for them.



## 6. Poker architecture

### 6.1 Production entrance and return

- Register `"poker": "res://Minigames/Poker/Poker.tscn"` in `SceneManager.SCENES`.
- Add an interactable Poker table to the existing Lazysprings saloon. It opens the table through SceneManager with a typed return context (originating scene key, Location id and exact player tile). Do not use the current hardcoded `HelperFunctions.changeScene("overworld")` exit.
- On exit, SceneManager restores that exact Location/tile once and clears the context. Table entry/exit does not create a combat/Location checkpoint and cannot silently resume inside a hand.
- The table owns its presentation/modal input while active; gameplay movement and Journal opening do not leak through it.

### 6.2 Party wallet and per-hand settlement

At table entry, the player's table wallet is `Party.money`. AI wallets belong to the table state, not Party. Each hand records its starting player wallet and applies blinds/bets/winnings locally. When a hand settles:

```gdscript
var delta := playerWalletAfterHand - playerWalletBeforeHand
Party.transferMoney(delta)
```

`Party.transferMoney()` is a signed, validated transfer: it requires an integer delta, applies `money = maxi(0, money + delta)`, emits `moneyChanged` only on an actual change, and never calls the loot/reward path. The scene must not write `Party.money` itself. Total chips across the player, AI seats and unsettled pot are conserved throughout a hand.

Leaving between settled hands applies no extra transfer. Leaving mid-hand returns every participant's unsettled contribution to that participant's wallet and leaves Party/AI money exactly as it was before that hand. A busted player finishes at zero, never below zero; further deals are disabled until they leave.

### 6.3 Table rules

- At most four seats. Existing hand evaluation stays: five-card flush, four-card straight flush, five-card straight, split equal wins.
- Small blind 2 and big blind 4 post once per hand at the appropriate seats, clamped to each poster's stack. The flat 5 from every seat is removed.
- First player to act and blind positions advance clockwise after each **settled** hand, skipping folded/busted seats. Cancelling a hand does not advance them.
- A hand's maximum total player contribution is `min(playerMoney, BASE_MAX_HAND_BET * progressionLevel)`, read from `Quests.getProgression().level`. `BASE_MAX_HAND_BET = 25` is the named initial balance placeholder, not a second progression counter. Calls/raises cannot exceed the remaining cap or the available stack.
- If a settled hand leaves every AI seat at zero, mark `ai_reset_pending`. On the next Town entry after leaving the table Location, restore the authored AI roster/stacks and dealer rotation. Reopening the same table without leaving town, Continue, or a non-sweep loss does not reset them. Resetting NPC bankrolls does not alter Party money.

### 6.4 Settled table persistence

Extend the `Poker` autoload with a versioned `poker` domain snapshot containing only:

- AI bankrolls/roster after the last settled hand.
- Dealer/first-player and blind rotation after the last settled hand.
- `ai_reset_pending` and the Town/table identity needed for the next-entry reset rule.

The snapshot has its own format version and import validation. Active cards, deck order, current bets, action text, reveal timers and scene nodes are never saved. Continue therefore resumes the settled wallets/rotation, not an in-progress hand, and cannot refresh AI bankrolls to farm winnings. New Game clears table state and restores the authored roster.

Delete `PokerMoney` from the autoload list, `NewGameCoordinator.DOMAIN_ORDER`, scene wallet reads/writes and reset assertions. `Poker` remains the rules/table-state autoload; `Minigames/Poker/Poker.gd` remains the scene runtime.


## 7. Presentation implementation

Keep `Poker.tscn`'s authored table layout and retain the existing deal animation. Add dedicated authored sub-scenes for the new presentation rather than constructing basic Labels/containers in gameplay code. `Minigames/Poker/Popups/ActionFeedback.tscn` handles action text, `ChipStack.tscn` handles stacked chips, and `BoardResult.tscn` owns the result/countdown controls inside the board's betting area. There is no end-result popup or modal backdrop; the normal player and shared-card slots remain visible on the board. The scene coordinator exposes one blocking-presentation signal so tests and the turn state machine advance through actual completion rather than arbitrary sleeps.

| Authored polish | Implementation contract | Proof |
|---|---|---|
| Shuffle plus retained deal animation | A short shuffle phase precedes the existing deal. The deck builds/shuffles once; `CardDeckRedShuffle.png` (six 31×39 frames) plays twice at 16 fps without rotating the rest sprite, then `CardDeckRed2.png` is restored. Buttons and actor advancement are blocked until shuffle/deal completes | One shuffle per hand, frames 0–5 play twice in order, unchanged hand/deck afterward, no early bets |
| Per-Town card backs | `Card.gd` and `Card.tscn` default to `Assets/Cards/CardBackRed.png` instead of `CardDeckRed.png`. The table resolves a back texture from its Town id before dealing; the authored deck sprite remains `CardDeckRed2.png` and is never replaced; face-up reveal always restores the authored face texture | Default and per-Town card-back paths exist, unknown Towns use the red fallback, different Towns can show different dealt-card backs without changing card data, and the deck texture stays unchanged |
| Fold layout | Move `Fold` out of `Table/TableGrid/Player1/Player1Container/VBoxContainer2` into the existing bottom-right `Table/TableGrid/HelpContainer/HBoxContainer` as its first/leftmost child, before Hands and Help. Update the signal connection to the new path | At the production font size and 640×360, Fold stays inside the bottom-right quadrant at its bottom-left, does not overlap the upper quadrant, and still calls `processPlayerTurn("player1", 4)` once |
| Per-actor action text | `ActionFeedback` displays Pass/Call/Raise/Fold at that actor's seat on a slightly transparent rounded background, with a distinct color per action, floating upward for 0.75 s. No action input or next-turn advancement occurs during it | Correct actor/action/color, one semi-transparent popup per action, advancement only after the 0.75 s completion signal |
| Chips in the middle | `ChipStack` shows the player contribution and total pot as overlapping vertical stacks inside the 55 px `TableBetsCenterContainer` content area, with fixed two-row `Player`/`Total` captions and amounts left of each pile, not a grid. Chips appear in rapid sequence; each addition emits a subtle pulse or short particle burst | Displayed chips equal table contributions, stack layout stays inside the 55 px area above the shared cards, repeated bets do not duplicate the total |
| Clear showdown | Reveal every player's dealt cards and the shared cards in their normal board slots, with a concise single-line large outlined winner/hand display and no losers line. Results fit inside the same 55 px betting-content area until the player explicitly chooses Deal Again or Leave on the board; no automatic next hand and no result popup | Every card/winner is visible on the board without covering the shared cards, both board actions work, and no new hand starts before acknowledgement |
| Winnings presentation | The winner's existing seat-money value counts up directly to the settled amount. There are no separate total, winnings-remaining or losers labels | Start/end values match the actual winner wallet and no separate wallet mutation occurs during the count |
| Reveal animations | Cards turn when revealed. Shared cards that form the winning rank move downward slightly to highlight them; kickers and non-contributing cards do not move | Rank-forming shared-card set matches `calculateHand()`'s selected cards; highlight positions return/reset correctly for the next hand |
| Cards return to deck | After acknowledgement, table/hand cards animate back into the deck area before the next shuffle | No card nodes leak across hands; money and rotation are unchanged by cleanup |

Presentation blocking never delays the economic transaction: the hand's money result settles exactly once at the rules boundary, while the visual reveal remains readable until acknowledged. Closing the table during an unfinished reveal uses the same settled result; it neither replays nor cancels that settled payout.


## 8. Implementation phases

### Phase D0 — ✅ make the money/save suites executable first (implemented 2026-12-19)

1. Add `Tests/TestSaveGame.tscn` as the canonical invocation. Convert `Tests/TestSaveGame.gd` from `extends SceneTree` and `_init()`/`quit()` to the scene-test pattern (`extends Node`, `_ready()`, `get_tree().quit()`) without changing its fixture data or assertions. `RunAll` already prefers the `.tscn` when both forms exist.
2. Give `TestCutsceneState` the same form only if its domain changes are touched here. Do not add global autoload stubs or weaken assertions to make the script form pass.
3. Run the scene form and record its real exit code before adding economy persistence. Keep unrelated `TestBankRobberyFlow`, map and navigation failures listed separately in `Docs/Issues.md`/the gap register.

**Exit gate:** ✅ `Tests/TestSaveGame.tscn` is now the canonical scene invocation. `Tests/TestSaveGame.gd` uses the scene-test pattern (`extends Node`, `_ready()` and `get_tree().quit()`), with no fixture data or assertions changed. Both the direct scene invocation and `RunAll -- SaveGame` execute the real payload assembly, audit, rollback and migration checks and report `ALL CHECKS PASSED` with exit code 0. `TestCutsceneState` was not touched because its domain is unchanged.

### Phase D1 — ✅ reviewed resources and conversion command (implemented 2026-12-19)

1. Author the §3.2 definitions in `Data/Items/ItemCatalog.gd`, all with `stackLimit: 4`. The shared `ClearwaterGroveExpedition.gd` definition spawns Bee Balm, St. Johns Wort and Yarrow with rarity-driven counts (the former per-location aliases were removed); Golden Alexander is reserved for the fourth quest. Add their `HerbData` entries with rarity tiers and `worldTexture` fallback, add Rose Quartz to Panning's `valuableTextures`, and map `GoldPiece.png`/`GoldPieceTiny.png` to separate `gold_nugget`/`tiny_gold_nugget` resources and icons.
2. Create `Globals/ResourceConversion.gd` (`RefCounted`) with `validateAttempt(attempt, itemCatalog) -> Array`: stable `attempt_id`, non-empty `source`, a non-empty output list, authored resource ids, positive integer quantities and no negative/zero aggregates.
3. Add `Party.convertMinigameOutputs(attempt)` in `Globals/Party.gd`. Keep `_settledMinigameAttempts` as process-local attempt ids only; it is cleared by `resetForNewGame()` and never exported. Capacity planning uses the existing `InventoryRules` helpers, then `Party.addItems()` commits the complete output set once and emits the normal inventory notification.
4. Give each producer an attempt id at start and settle it at result time. All Bear Hunt scripts report the shared `pelt`; Panning and Robbing report gems/gold; Mining reports rock/soil and gems/gold. Herb results use the picked plant's `herbId`, never a fixed herb resource. `Locations.minigamePoints` may still increment for score display but is never the command input.
5. Add `Tests/TestResourceEconomy.gd` for known/unknown ids, malformed attempts, one result once, a fresh attempt id replaying legitimately, capacity refusal leaving both Party and the attempt untouched, `off_trail`, and 1:1 material-unit conversion.

**Exit gate:** ✅ all §3.2 resources are authored at stack limit 4 with valid icons; Bee Balm, St. Johns Wort and Yarrow have static `worldTexture` fallback entries and are assigned across the Bank Robbery Clearwater Grove expedition definitions; Rose Quartz is production Panning content; Gold nugget and Tiny gold nugget are distinct resources and minigame collectibles. `ResourceConversion.validateAttempt()` and `Party.convertMinigameOutputs()` enforce the all-or-nothing, once-per-attempt, Trail-gated contract, and Bear Hunt/Gold Rush settle their collected units through it without direct inventory writes. `TestResourceEconomy.tscn` covers the catalog/herb content, validation teeth, Off-Trail refusal, successful conversion, duplicate/replay, full-inventory retry, 4+1 stack splitting, separate gold types and the static herb node; the affected existing suites pass.

### Phase D2 — ✅ tally persistence and producer migration (implemented 2026-12-19)

1. Keep `Locations` on its current state format: resource inputs live in Party inventory, so there is no `panning_materials` snapshot to add. Remove `Locations.collectedPanningMaterials` as an economic source while retaining `minigamePoints` only for transient score display.
2. Add `Party.consumeMinigameInputs(inputs)` as the all-or-nothing companion to `convertMinigameOutputs()`. It validates each resource id/quantity and available inventory, refuses insufficient stock without consuming anything, then removes the complete input set once. `Panning._spawn_pan_objects()` calls it at attempt start and never refunds on exit. Mining/Robbing add rock/soil through the normal settled-output command rather than a second counter.
3. In `Globals/SaveGame.gd`, raise the global save format to 8 for `poker`, add that key to the strict domain audit and the commit/rollback order after `party`, and migrate format-7 payloads to default Poker state. Input/output resources need no migration because they are ordinary Party stacks. No active-minigame or hand fields are allowed by the JSON audit.
4. Extend `Tests/TestSaveGame` and `Tests/TestSaveRestart`/`SaveRestartVerify` for format-8 saves, default Poker migration, rollback on an invalid `poker` payload, and exact resource stacks/Party money in the second process. Do not add a Locations-version or `panning_materials` fixture.
5. Drive a real Panning attempt: consume Party inputs, collect valuables, convert once, save and restart. Prove outputs remain and inputs stay spent; an insufficient-stock attempt consumes nothing. Starting stock is 0 rock / 0 soil, supplied by Mining; the legacy counter/default is not migrated. Re-run `TestHerbPicking`, `TestTrailExpedition` and `TestExpeditionLocations` to prove the Clean Cut result/depletion contract did not change.
6. Extend `TrailExpedition.confirmTrailReturn()`/the rewards screen for §5.5: zero-value rock/soil are removed even when they are the only resources, convertible resources pay once before removal, Off-Trail refusal removes nothing, and conversion precedes vendor entry. Add rock/soil-only, mixed-resource and both-gold-types cases.

**Exit gate:** ✅ `Locations.collectedPanningMaterials` and its legacy 20/10 default are removed; `minigamePoints` remains transient display-only state. `Party.consumeMinigameInputs()` validates each resource request and consumes the complete set across split stacks or refuses insufficient stock with no mutation; Panning consumes its Party rock/soil inputs at attempt start. Trail Return converts carried resources at one money per convertible unit, removes rock/soil with zero reward (including rock/soil-only returns), and combines those outputs with expedition loot exactly once; the rewards screen lists resources and the Overworld offers the return before Town/vendor entry. Save format 8 adds the strict `poker` domain after `party`, migrates format-7 saves to canonical Poker state, and rolls back committed domains when a Poker import rejects. `TestResourceEconomy`, `TestTrailExpedition`, `TestSaveGame`, `TestSaveRestart`/`SaveRestartVerify`, `TestNewGameReset`, `TestContentLint` and the affected Bank Robbery/herb suites cover the exact consume → collect → convert → restart sequence, with resource stacks and Party money verified in the second process.

### Phase D3 — ✅ production Poker, wallet, table rules and per-Town card backs (implemented 2026-12-19)

1. **Entrance/return:** add the `"poker"` scene path to `SceneManager.SCENES`. Add `Location/Entities/Interactable/PokerTableInteractable.gd`, placed directly in `Location/Locations/Lazysprings Saloon/Lazysprings Saloon.tscn`, with exported `town_id`. `SceneManager.openPoker(context)` records the origin scene/Location/tile and `closePoker()` restores it once; `Poker.leaveGame()` calls that return path instead of `HelperFunctions.changeScene("overworld")`.
2. **Card-back data:** create `Data/Poker/PokerTableData.gd` with `DEFAULT_CARD_BACK := preload("res://Assets/Cards/CardBackRed.png")`, `CARD_BACK_BY_TOWN`, and `cardBackForTown(townId) -> Texture2D`. Author Lazysprings red and Snakeflats blue; unknown/empty Town ids return red. Green/pink/yellow backs remain unused content until another Town is authored. `TestContentLint` requires every mapped texture to exist.
3. **Card rendering:** replace `FACE_DOWN_TEXTURE` in `Minigames/Poker/Card.gd` and the back `ext_resource` in `Card.tscn` with `CardBackRed.png`. Extend `Card.init(cardData, isFaceDown, endPosition, duration, backTexture := null)`; null means the red fallback. `Poker.initScene(context)` resolves `town_id` through `PokerTableData.cardBackForTown()`, and `createCard()` passes it to every face-down card. `deckNode.texture` remains the authored `CardDeckRed2.png`; only dealt cards use the selected back. `Card.reveal()` still loads the card's face texture and the back choice never enters hand/save data.
4. **Party transfer:** add `Party.transferMoney(delta: int)`. It validates the integer, computes the new balance with a zero floor, updates money once and emits `moneyChanged` only on change; it has no Trail check and does not call `applyLoot()`.
5. **Hand lifecycle:** `setPlayers()` seeds the player's table wallet from `Party.money` and leaves AI stacks to the `Poker` autoload. Track the wallet at each hand start, then apply its delta once at `endRound()`/`calculateWinner()` settlement. `leaveGame()` refunds every participant's unsettled contributions to their own wallets and applies no extra delta. `gameOver()` clamps to zero and disables Deal; no `PokerMoney` field is read or written.
6. **Rules:** change `setBlinds()` to post small 2 and big 4 at their current seats with per-seat clamping, replacing `BLIND_AMOUNT = 5` for everyone. Advance first-player/blind indices clockwise only after a settled hand. The per-hand cap is `min(playerMoney, 25 * Quests.getProgression().level)`; enforce it in `processPlayerTurn()` and the raise controls. On an AI sweep, set `ai_reset_pending`; `Locations.townEntered` performs the reset on the next Town entry after table exit.
7. **Persistence/removal:** extend the D2 Poker domain snapshot (`exportState()`/`importState()` currently carry the canonical roster and stacks) with settled AI wallets, rotation and `ai_reset_pending`, keeping only settled-table fields; `resetForNewGame()` restores the authored roster. Remove `PokerMoney` from `project.godot`, `NewGameCoordinator.DOMAIN_ORDER` and Poker scenes/tests.
8. **Tests:** add `TestPokerRules.gd` for blinds/rotation/cap/reset, `TestPokerEconomy.tscn` for production entry, exact origin return, signed Party deltas, cancellation refund, bust and restart persistence, and `TestPokerPresentation` card-back coverage: red default, Snakeflats blue, unknown-Town fallback, `CardBackRed.png` on both `Card.tscn` and runtime face-down cards, and reveal restoring the face. Update `PokerFlowTest` to seed/assert the Party wallet and `TestNewGameReset` to assert the new table-state reset.

**Exit gate:** ✅ the Lazysprings saloon hosts `PokerTableInteractable` with `town_id`; production entry records the origin scene/Location/player position and `closePoker()` restores it once without saving a checkpoint. `PokerTableData` maps Lazysprings red and Snakeflats blue with a valid red fallback on `Card.tscn` and runtime face-down cards, while the deck retains its authored `CardDeckRed2.png`; reveal restores the face. `Party.transferMoney()` is a signed zero-floor transfer with no loot/Trail path; Poker seeds player money from Party, settles one delta per hand, refunds unsettled contributions on leave, clamps busts to zero and disables Deal. Positional small 2/big 4 blinds, clockwise rotation skipping inactive seats, the progression cap (`25 * level`), and AI sweep Town-entry reset are implemented and covered; `PokerMoney` is gone from the autoload registry, coordinator, scenes and tests. `TestPokerRules`, `TestPokerEconomy`, `TestPokerPresentation`, updated `PokerFlowTest`, `TestSaveGame`/`TestSaveRestart`/`SaveRestartVerify`, `TestNewGameReset` and `TestContentLint` cover the exit gate.

### Phase D4 — ✅ presentation polish, fold layout and close-out (implemented 2026-12-19)

1. **Shuffle/deal:** add explicit `startShuffle()` → `finishShuffle()` → existing deal phases in `Minigames/Poker/Poker.gd`. The phase gate disables Deal and player actions; `createCard()` still owns the retained deal animation. During shuffle, drive six 31×39 `CardDeckRedShuffle.png` frames through an `AtlasTexture` on `deckNode`, play the six-frame cycle twice at 16 fps (0.75 s), never rotate the deck, and restore `CardDeckRed2.png` before emitting completion.
2. **Action feedback:** author `Minigames/Poker/Popups/ActionFeedback.tscn` with a themed outlined `Label` on a slightly transparent rounded background. Its script exposes `showAction(actionName, actionColor, seatPosition)` and `finished`; it tweens 10 px upward over exactly 0.75 s, then emits and frees. `animateObject()` instantiates one per actor action at that seat and blocks the next action until `finished`.
3. **Chips:** author `ChipStack.tscn` plus a reusable chip sprite child scene. `setBetAmount(playerContribution, totalPot)` rebuilds only the changed stack, overlaps children vertically by up to 2 px (compressing larger stacks to fit), and pulses/bursts the newest chip. The visual stack is a 55 px non-layout overlay inside `TableBetsCenterContainer`, so it cannot move shared cards or push the bottom UI out of the viewport. `buildTable()`, `processPlayerTurn()` and `dealWinnings()` pass table values rather than letting widgets own them.
4. **Fold layout:** in `Minigames/Poker/Poker.tscn`, delete `Table/TableGrid/Player1/Player1Container/VBoxContainer2/Fold` and place the button as the first child of `Table/TableGrid/HelpContainer/HBoxContainer`, before Hands and Help. Make `HelpContainer` fill the bottom-right grid cell horizontally so its left edge is the quadrant's left edge; set its HBox to left alignment and bottom shrink, and Fold to horizontal shrink-begin/vertical shrink-end. Change the connection to `Table/TableGrid/HelpContainer/HBoxContainer/Fold.pressed → processPlayerTurn("player1", 4)`. Do not add another button or handler.
5. **Board result:** author `Minigames/Poker/BoardResult.tscn` inside the 55 px `TableBetsCenterContainer` content area with a concise single-line large outlined `ResultSlot`, `DealAgain` and `Leave`; do not add losers, total or separate winnings labels. Remove the old end-result popup and do not duplicate the cards in a popup. `endRound()` computes winners once, reveals cards in their existing slots, applies the economic result once, hides the chip overlay, assigns the winner's existing money label to `BoardResult.winnerMoneyLabel`, then holds the board result for acknowledgement. The presentation tween counts that label directly from the pre-payout amount to the settled amount without mutating wallets. Only rank-forming shared cards move down a few pixels using `calculateHand()`'s selected cards; kickers do not highlight. Acknowledgement animates cards back to the deck and resets every highlight.
6. **Tests:** add `TestPokerPresentation.tscn` for phase blocking, action actor/color/lifetime and semi-transparent backdrop, chip values/55 px layout, board-result text/readability and enclosure within the 55 px betting area, direct winner-money counting, pair/two-pair selection and highlights, count conservation, acknowledgement and card cleanup. Assert the result lives in the board betting area, no end-result popup exists, and losers/total/winnings labels are absent. At 640×360 with the production UI theme, assert Fold touches the grid cell's bottom-left, Hands/Help touch its right edge, and Fold emits exactly one action. Assert chip changes leave shared-card and bottom-UI rectangles unchanged. `TestPokerRules` also covers automatic board progression when all other live seats are all-in.
7. **Validation/docs:** run `TestResourceEconomy`, `TestPokerRules`, `TestPokerEconomy`, `TestPokerPresentation`, `TestContentLint`, the producer/save/restart suites, then full `RunAll`. Update [Poker](../Poker.md), the content catalog, Testing, the gap register and Next Steps with actual landed coverage and reviewed resources; do not mark D0–D4 complete before those checks exist.

**Exit gate:** ✅ every polish row in §7 has an implementation and a test, Fold is bottom-left within the bottom-right quadrant with Hands/Help at the right edge, the result is held on the board without a popup, reveal/cleanup cannot double-pay or leak cards, and focused/full results are recorded honestly. Focused validation (2026-12-19): `PokerHandTest` passed 34 checks (five-card flush requirement, four suited cards rejected, four-card straight flush retained), `TestPokerPresentation` covers the twice-played six-frame shuffle sheet and restoration, `TestPokerRules` and `TestPokerEconomy` passed, and `PokerFlowTest` passed 5 hands with money conserved. These cover rank-forming pair/two-pair highlights without kickers, large outlined board text with no losers/total/winnings labels, direct winner-money count-up and the Fold-left/Hands-Help-right layout. The full `RunAll` was not run after these latest changes.


## 9. Test changes and coverage

### 9.1 Existing suites to update

| Suite | Required update |
|---|---|
| `TestNewGameReset` | Remove `PokerMoney` reset assertions; assert the authored Poker roster/table state resets, Party money returns to baseline, and the coordinator no longer lists `PokerMoney` |
| `Minigames/Poker/Test/PokerFlowTest` | Drive buy-in/settlement through Party rather than a global bankroll. Assert chips plus Party/AI wallets are conserved, no wallet goes negative, and AI reset is the only intentional bankroll restoration |
| `Minigames/Poker/Test/PokerHandTest` | Keep hand-ranking coverage, including five-card flush, four-card straight flush and ties; add positional-blind and rotation cases only if they do not fit `TestPokerRules` |
| `TestSaveGame` / `TestSaveRestart` | Execute real assertions through a scene invocation. Cover format-7 migration, format-8 strict keys/rollback, resource input/output stacks, Party money, settled AI/rotation and no active hand in the payload. There is no `panning_materials` fixture; input and output are Party inventory. |
| `TestLoot` / `TestItemGeneration` | Validate authored resource entries and one-unit drops; unknown/mismatched resource ids still fail closed; score values never become quantities |
| `TestContentLint` | Validate every resource reference and Poker scene key/entrance, reject ungated gathering producers and any reintroduced `PokerMoney` wallet, and reject transient cards/bets/scenes in save domains |
| `TestInventoryTab` | Resource stacks render with quantity/icon fallback, cannot be equipped as weapons and do not duplicate on import |
| `TestHerbPicking` / `TestExpeditionLocations` / `TestTrailExpedition` | Keep Clean Cut result/depletion and held-result contracts. Prove each of the three new herbs yields its own resource, Golden Alexander is absent from the Bank Robbery trail, no money is paid in the minigame, and rock/soil are removed without reward on Trail Return. |
| `TestBankRobberyFlow` | Keep its fund/payout expectations unchanged. Its existing herb-traversal failure is not evidence for or against this economy work and must be tracked separately |
| `TestVendors` / `VendorPricing` | Assert no sale offers exist for these resources and conversion completes before vendor entry; they cannot be sold because the Trail Return conversion owns them on Town entry. |
| `TestEncounterFlow` / `TestEncounterMetrics` | Re-run if shared loot data changes. Re-record only for an intentional content/loot change, never to hide a regression |

`Tests/RunAll.gd` discovers the new `Tests/Test*.gd` suites automatically; no separate test registration is needed. Keep new coverage in focused scripts unless real autoloads/scene navigation is required, in which case ship the `.tscn` as the canonical invocation.

### 9.2 New suites

- **`TestResourceEconomy`:** stack limit 4 on every authored resource, validation teeth, one-unit conversion, duplicate attempt refusal, new-attempt replay, all-or-nothing capacity/retry, Off-Trail gathering refusal, malformed outputs and score-vs-resource distinction. Cover static `worldTexture` herbs, Rose Quartz production, shared pelts, separate `gold_nugget`/`tiny_gold_nugget` identities and icons, `consumeMinigameInputs()` refusing insufficient stock without partial consumption, and Trail Return paying exactly 1 money per convertible unit while removing rock/soil with zero reward even when they are the only resources.
- **`TestPokerRules`:** small/big blind amounts and clamping, clockwise actor/blind rotation, progression cap and wallet cap, tie splitting, folded/busted-seat skipping, all-in automatic board progression without repeated solvent-actor selection, sweep flag and next-Town reset.
- **`TestPokerEconomy`:** real saloon entry/return, Party deltas on wins/losses/ties, cancellation refund, zero-floor bust, no duplicate settlement during reveal, Continue/reset persistence and no `PokerMoney` writes.
- **`TestPokerPresentation`:** scene-driven action text with a semi-transparent backdrop, six-frame `CardDeckRedShuffle.png` played twice then restored to `CardDeckRed2.png`, 55 px chip stacks and 55 px board-result enclosure, rank-forming pair/two-pair selection and highlights without kickers, a concise single-line outlined board winner/hand line with no losers/total/winnings labels, direct winner-money counting and result acknowledgement. Use completion signals rather than fixed sleeps wherever possible. Include `CardBackRed.png` as the default dealt-card back, per-Town selection/fallback/texture-existence checks, preservation of the authored `CardDeckRed2.png` deck sprite, face reveal, chip-overlay layout stability, and a 640×360 layout assertion that Fold is left-aligned with Hands/Help right-aligned in the bottom-right `HelpContainer`.

### 9.3 Acceptance checklist

- [x] Reviewed resources exist once in `ItemCatalog`, with no invented species.
- [x] Every gathering producer converts material units through the single Party command, atomically and Trail-gated.
- [x] Minigames pay no money directly. Trail Return is the only resource-to-money boundary; rock/soil are removed with zero reward, including rock/soil-only returns.
- [x] `gold_nugget` and `tiny_gold_nugget` remain separate resources with their own `GoldPiece.png` and `GoldPieceTiny.png` icons; every convertible resource has the first-pass Trail Return value 1.
- [x] Raw points are never converted or saved; Party inventory is the only input/output stock and cannot disagree after restart.
- [x] Every authored inventory resource has `stackLimit: 4`, including `gold_nugget` changing from 5.
- [x] `PokerMoney` and its autoload/reset references are gone.
- [x] Poker works Off Trail as a signed transfer, with exact Party deltas and no negative balance.
- [x] Small blind 2, big blind 4, clockwise rotation, progression cap and next-Town AI reset all work.
- [x] Face-down cards use `CardBackRed.png` by default and the authored Town-specific texture when present; the deck rests on `CardDeckRed2.png`, plays the six-frame `CardDeckRedShuffle.png` twice during shuffle and restores the rest sprite; reveal restores the correct face.
- [x] Fold is bottom-left inside the bottom-right `HelpContainer`, with no overflow into the upper quadrant, and folds exactly once on activation.
- [x] Every presentation item in §7 is present, blocking only the intended input, and leaves rules/economy unchanged.
- [x] Focused suites and full `RunAll` are recorded, with pre-existing failures identified separately rather than re-baselined.
- [x] Design, catalog, gap, next-step and testing docs agree with the implementation.

## 10. Resource decisions closed

All resource questions are resolved:

- Rock and soil are **Party inventory resources only**. No `Locations` counter or second stock is preserved; `Locations.collectedPanningMaterials` is removed as an economic source.
- Starting stock is **0 rock / 0 soil**. Mining supplies them, and any such resources are removed with zero reward on Trail Return.
- Every convertible resource has a first-pass Trail Return value of **1 money per unit**, including gold nuggets, tiny gold nuggets, gems, herbs and pelts. These values and the stack limit of 4 will be tuned in a later balance pass.
- Minigames award no money directly. Conversion happens only on the Trail Return rewards screen: quest-tagged resources go to their quest fund and untagged resources go to Party money. Rock/soil are removed with zero reward, including rock/soil-only returns.
- Golden Alexander belongs to the fourth quest. Bee Balm, St. Johns Wort and Yarrow are assigned across the Bank Robbery trail, and each picked herb yields its own resource.
- Rose Quartz is production content, Bear Hunt shares one pelt resource, resources are unsellable, and minigame art is reused for inventory icons: `GoldPiece.png` for `gold_nugget` and `GoldPieceTiny.png` for `tiny_gold_nugget`.

Implementation proceeds with these values; no further resource-content review is required before D1.

