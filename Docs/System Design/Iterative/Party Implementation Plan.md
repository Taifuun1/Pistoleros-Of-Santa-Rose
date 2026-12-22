# Party Implementation Plan

**Status: Patches 1–5 implemented; automated close-out complete.** Patch 1 owns the four-slot formation, archived departure/rejoin state, Party format version 3, save format version 9 and their focused tests. Patch 2 adds pure Party player-team projection, explicit `playerTeamMode` production encounters, the authored two-member tutorial exception, real custom-formation flow coverage and re-recorded four-member encounter metrics. Patch 3 adds the 2 px content margin, top-row formation/Party-level layout, 40%/60% body columns, authored formation buttons with inspection-independent commands, focus/scroll restoration, and outlined icon Move selection. Patch 4 adds per-stat contribution provenance, the complete effective-value icon grid with tooltips, normalized resistance units, and shared stat/Move art with missing-art coverage. Patch 5 closes out integration, the 640×360 five-member stress layout, documentation updates and the `Party` backlog entry; final unfiltered `RunAll` 111/111 and `TestContentLint` pass. Human real-renderer perceptual/controller-feel review remains a manual QA note in [Testing](../Testing.md). This plan covers the Party backlog in [Features](../../Features.md): the five-member roster, four-person Shootout formation, pre-fight positioning, Move selection, story availability and Party-tab presentation.

Related documents: [Journal](../Journal/Journal.md), [Character](../Journal/Character.md), [Encounters](../Shootout/Encounters.md), [Positions and Targeting](../Shootout/Positions%20and%20Targeting.md), [Moves, Items and Ducks](../Shootout/Moves%20Items%20and%20Ducks.md), [Narrative and Session Coherence](../Narrative%20and%20Session%20Coherence.md) and [Testing](../Testing.md).

## 1. Goals and scope

1. Keep five authored main-party members, with four participating in ordinary Shootouts at a time.
2. Let the player inspect any available member without changing combat participation.
3. Assign members to four persistent starting positions through formation buttons.
4. Preserve the four-Move cap and grant rules while presenting Moves as clickable icons.
5. Make story recruitment/departure update availability and repair the formation safely.
6. Reshape the Party tab into a 40%/60% layout with icon-driven stats and Moves.
7. Preserve save compatibility and prove the selected formation reaches real encounters.

This is not a combat-positioning rewrite. It adds no new members, Moves, quests, departure story content, belt editing, equipment shortcuts or live Shootout editing.

## 2. Current-state findings

| Area | Current implementation | Required consequence |
|---|---|---|
| Roster | Walker starts alone; four recruits join through cutscene shots | Extend existing recruitment/save foundations |
| Active party | No four-member selection; encounter files name player actors | Add one authoritative formation |
| Starting columns | Encounter `positions` can create repeated copies of a named Party actor | Party-controlled fights emit each selected member once |
| Combat movement | Four columns, occupancy and in-combat repositioning exist | Reuse column semantics; only starting setup changes |
| Moves | Party commands enforce grants, the four-cap and last offensive Move; selection persists | Keep domain rules and change presentation |
| Character UI | Portraits inspect members; Moves are text rows; Conditions are visible | Preserve inspection and redesign the requested regions |
| Stats | The pure calculator projects 18 Base/Effective rows and modifier provenance | Extend the read projection for tooltip explanations |
| Layout | Stats/details are about 58%/42%; class/level share a line; no root margin | Build the requested 40%/60% structure |
| Assets | Stat and Move icon coverage is incomplete | Centralize lookup/fallbacks and fill missing art |
| Departure | Recruitment exists, but no departure command/action does | Add reversible, state-preserving departure |

## 3. Approved interaction and combat decisions

### 3.1 Journal selection is not formation selection

- **Left-clicking a Party member portrait only selects that Actor in the Journal.** It updates the identity header, stats, Moves and remaining information.
- Portrait inspection never activates, deactivates or repositions the Actor.
- Preserve `_selectedMemberKey` across refreshes while that member remains available. It is session/UI state, not save data.
- Inspection highlight, keyboard/controller focus and formation participation remain visually distinct.

### 3.2 Formation buttons own participation and position

- Put four formation buttons **to the right of the Party member buttons**, aligned to the right side of the Journal page.
- Each button represents starting column 1–4. Empty positions show the position number inside a rectangle; occupied positions show that Actor's portrait with the standard fallback.
- **Left-clicking a formation button activates or deactivates the currently inspected Actor at that position.** Keyboard/controller acceptance uses the same command.
- If the Actor occupies that position, deactivate them there. Normalization immediately repairs the lineup when another member is required.
- If the Actor is inactive, assign them there and deactivate the previous occupant.
- If the Actor occupies another position, move them rather than duplicating them. A displaced occupant becomes inactive and normalization fills the vacated position when required.
- Column 1 is closest to the enemy; column 4 is the back rank.
- Every formation click calls one atomic Party command and rerenders from the refreshed provider snapshot.

### 3.3 Four-person rule and tutorial exception

- In the normal post-tutorial game, maintain exactly four selected Actors whenever at least four members are available.
- After membership changes or an accepted formation edit leaves fewer than four selected while at least four are available, auto-select from the first available members in canonical roster order: Walker, Gwyneth, Aiyana, Manuel, Morrison.
- Preserve valid existing selections and positions. Use canonical order only to fill vacancies, not to reset the player's whole formation.
- The authored tutorial contains **one Shootout with two available characters**. That Shootout uses those two members directly and does not require, fabricate or auto-fill a four-member formation.
- The tutorial fight may keep a hardcoded two-member player team. It must be an explicit authored-team exception, not an accidental consequence of missing Party state.
- Do not generalize the tutorial exception to every quest fight. Ordinary post-tutorial encounters use the active formation.

### 3.4 Encounter policy

- Ordinary and post-tutorial encounters use the active Party formation by default.
- Only explicitly marked authored encounters bypass it. The designated two-character tutorial Shootout is the initial exception.
- Direct combat tests may construct authored teams explicitly so rule fixtures remain deterministic.
- Later story content with fixed participants must declare the same explicit override rather than silently bypassing selection through a legacy team block.

## 4. Party state and membership contract

### 4.1 Formation state and commands

`Party` owns a four-slot formation. Slot 0 maps to column 1 and slot 3 to column 4. Slots contain a stable member key or `null`; they never contain member Dictionaries or actor nodes.

```gdscript
# Null is possible only before normalization or with fewer than four available.
var formation: Array = [null, null, null, null]

func toggleActorAtFormationPosition(memberKey: String, column: int) -> Dictionary
func getFightFormation() -> Array # [{ memberKey: String, column: int }].
```

The command implements §3.2 and enforces:

- The member exists and is currently available.
- The column is an integer from 1 through 4.
- A member occupies at most one position and a position holds at most one member.
- A rejected/no-op command changes nothing and emits nothing.
- A committed change normalizes the formation and emits `partyChanged` once.

Expose this provider surface from `Party`:

```gdscript
const FORMATION_SIZE := 4

## Current formation: four String member keys or null. Untyped because slots allow null.
var formation: Array = [null, null, null, null]
## Previously recruited members that are currently unavailable.
var _departedMembers: Dictionary = {}

func toggleActorAtFormationPosition(memberKey: String, column: int) -> Dictionary
func getFightFormation() -> Array
func getCharacterJournalSnapshot() -> Dictionary
func _normalizeFormation(candidate: Array, availableMembers: Dictionary) -> Array
func _canonicalMemberOrder() -> Array
```

`_canonicalMemberOrder()` returns `[STARTING_MEMBER] + RECRUIT_MEMBERS`; do not depend on Dictionary insertion order. `getFightFormation()` returns only occupied slots in ascending column order:

```gdscript
[
    { "memberKey": "Walker Langley", "column": 1 },
    { "memberKey": "Gwyneth Remington", "column": 2 },
]
```

`getCharacterJournalSnapshot()` adds the following fields without removing existing Character fields:

```gdscript
{
    "level": int,
    "formation": [null | String, null | String, null | String, null | String],
    "managementAllowed": inventoryManagementAllowed,
    "members": [{
        # Existing key/identity/stat/modifier/Rodeo/moveLoadout fields.
        "shootoutColumn": int, # 1-4 when occupied; 0 when benched.
    }],
}
```

All returned Arrays/Dictionaries are deep copies. Use the existing Journal management policy so formation and Move changes remain unavailable in Shootouts and transitions.

#### Formation command algorithm

`toggleActorAtFormationPosition()` is the only UI-facing formation writer:

```gdscript
func toggleActorAtFormationPosition(memberKey: String, column: int) -> Dictionary:
    if !inventoryManagementAllowed:
        return _formationFailure("management_unavailable", memberKey)
    if !party.has(memberKey):
        return _formationFailure("unknown_member", memberKey)
    if column < 1 or column > FORMATION_SIZE:
        return _formationFailure("invalid_position", memberKey)

    var candidate: Array = formation.duplicate()
    var targetIndex := column - 1
    var previousIndex := candidate.find(memberKey)
    if previousIndex == targetIndex:
        candidate[targetIndex] = null
    else:
        if previousIndex >= 0:
            candidate[previousIndex] = null
        candidate[targetIndex] = memberKey # Any former occupant is now unselected.

    var normalized := _normalizeFormation(candidate, party)
    if normalized == formation:
        return { "success": true, "reason": "no_change", "changed": false, "memberKey": memberKey }
    formation = normalized
    partyChanged.emit("")
    return {
        "success": true, "reason": "", "changed": true,
        "memberKey": memberKey, "formation": formation.duplicate(),
    }
```

Validate the typed `column` at this boundary; do not silently coerce Strings/floats shootout positions from UI input. `_formationFailure()` returns `{ success: false, reason, memberKey }` and never mutates state.

Normalization always works on a candidate:

```gdscript
func _normalizeFormation(candidate: Array, availableMembers: Dictionary) -> Array:
    var result: Array = [null, null, null, null]
    for index in range(mini(candidate.size(), FORMATION_SIZE)):
        var key = candidate[index]
        if !(key is String) or !availableMembers.has(key) or result.has(key):
            continue
        result[index] = key
    for index in FORMATION_SIZE:
        if result[index] != null:
            continue
        for memberKey in _canonicalMemberOrder():
            if availableMembers.has(memberKey) and !result.has(memberKey):
                result[index] = memberKey
                break
    return result
```

Normalization preserves valid occupied slots, removes invalid/duplicate entries and fills vacancies in ascending column order. It only runs inside a committed domain mutation/import, never during a snapshot read.

With five members `A B C D E` and initial `[A, B, C, D]`, the command must produce:

| Action | Result |
|---|---|
| Assign E to the default occupied column 2 | `[A, E, C, D]` |
| Move A onto B at column 2 | `[B, A, C, D]`: B was displaced, then fills A's vacancy before E |
| Deactivate E from custom `[E, B, C, D]` | `[A, B, C, D]`: A is the first canonical unselected member |
| Deactivate B from the default `[A, B, C, D]` | Re-normalizes to `[A, B, C, D]`; B is itself the first canonical unselected member, so return `no_change` |
| Deactivate A when only A–D exist | Normalizes back to `[A, B, C, D]`; return `no_change` and emit nothing |

Replace the letter examples with the real member keys in tests and additionally pin a custom formation such as `[D, B, A, C]` so normalization cannot accidentally reset unaffected positions.


### 4.2 Story availability

Keep `Party.party` as the set of **currently available** members so existing Journal, injury, loot and combat consumers do not each need a new availability check.

- Add a departure command that moves the member into a separate archived-member store, preserving equipment, selected Moves, belt reservations, injuries and identity for a later rejoin.
- `recruitMember()` restores an archived member when present; otherwise it builds the authored definition as it does now.
- Departed members disappear from Character, Inventory, fight data and the formation. A rejoin restores their prior state but does not evict a valid custom formation merely because they returned.
- Normalize after recruitment, departure, import and New Game.
- Extend the Party cutscene shot schema with **exactly one new action**: `{ "object": "party", "data": { "action": "depart", "member": "<authored key>" } }`. `_playPartyShot()` matches `recruit` and `depart`, dispatching the latter to `Party.departMember()`; any other action fails the narrative transaction. Keep both actions idempotent with their corresponding `already_recruited`/`already_departed` results. Do not author a new story departure merely to exercise the system; use focused fixtures.
- Update save/narrative audits so an earlier recruit shot does not force a subsequently departed member to remain active.

```gdscript
func departMember(memberKey: String) -> Dictionary
func _exportMemberState(member: Dictionary) -> Dictionary
func _validateImportedMember(memberKey: String, memberState: Dictionary, legacyLoadout: bool, seenIds: Dictionary) -> Dictionary
```

`departMember()` validates authored/current membership, removes every occurrence from a candidate formation, moves the complete member Dictionary into `_departedMembers`, then normalizes against the remaining Party. Return `unknown_member` for an unknown/currently absent key and `already_departed` for an archived key. One successful departure emits `partyChanged("")` because both membership and formation may change.

`recruitMember()` uses this order:

1. Reject an unauthored key with `unknown_member`.
2. Return `already_recruited` without signals if `party.has(memberKey)`.
3. Move a deep-restored archived member back to `party` and erase it from `_departedMembers`; otherwise call `_recruitData(memberKey)`.
4. Normalize a candidate formation without replacing any existing valid occupied slot.
5. Commit both membership stores and formation together, then emit `partyChanged("")`.

Extract `_exportMemberState()` from the current `exportState()` member loop so current and archived members use exactly the same fields. `_validateImportedMember()` similarly centralizes the existing authored-definition refresh, weapon/equipment, reservation and Move validation. It returns a complete candidate state or a stable failure; it does not mutate live Party. `importState()` fully validates current and archived stores before assigning either one. For either store, a fresh process resolves the authored base with `_recruitData(memberKey)`, not only an already-live `party[memberKey]`.

Add `_allMemberStateStores() -> Array[Dictionary]` returning `[party, _departedMembers]`. Use it only for ownership-sensitive paths: `hasInstanceId()`, belt-reservation reconciliation, import/export and save id/reference audits. Character/Inventory read snapshots, fight projection, injuries, fight loot, Vamoose and resource commands continue to iterate only current `party`, so archived members remain unavailable without adding an `available` branch to every consumer.

For save narrative checks, pass the union of `members` and `departedMembers` keys to the existing recruit-presence audit. Do not require each historical departure to remain archived independently: the played-cutscene Dictionary is not an ordered rejoin history. Party's version-3 current/archive split is authoritative for final availability.

### 4.3 Persistence

Advance the Party domain from version 2 to 3 and the save format from 8 to 9.

- Persist the ordered four-slot formation and both current/archived member state.
- Migrate version-8 saves to the first four currently available members in canonical order, assigned to columns 1–4.
- Audit unique formation keys, current availability, valid columns and no current/archived overlap.
- Require a complete valid formation in new saves whenever at least four current members exist. Older/direct domain imports may normalize incomplete legacy formations before committing.
- Extend restart verification with custom order, exact column restoration, departure/rejoin state and New Game reset.

The version-3 Party payload becomes:

```gdscript
{
    "formatVersion": 3,
    "level": int,
    "money": int,
    "nextInstanceNumber": int,
    "inventory": Array,
    "formation": [null | String, null | String, null | String, null | String],
    "members": {
        # Currently available; values come from _exportMemberState().
        "<memberKey>": {
            "hp": int,
            "injuryDamage": int,
            "injuryRate": int,
            "equipment": Dictionary,
            "beltReservations": Array,
            "moves": Array,
        },
    },
    "departedMembers": {
        # Same value shape as members; never published to Journal/fight snapshots.
        "<memberKey>": Dictionary,
    },
}
```

Keep inventory id/reference validation shared across both stores: an equipped/reserved instance in an archived member still belongs to that archived member and cannot also appear carried or on a current member. Extend `SaveGame._auditParty()` to validate the same item/Move/reservation rules for `departedMembers`, and compare payload membership against both live stores so a partial import cannot leave stale members behind.

#### Save migration and import branches

In `SaveGame.gd`:

```gdscript
const SAVE_FORMAT_VERSION := 9
const MIGRATION_STEPS := {
    # Existing 1 -> ... -> 8 entries.
    8: "migratePartyFormation",
}

func migratePartyFormation(payload: Dictionary) -> Dictionary
```

`migratePartyFormation()` must not call the live Party or infer roster state from a fresh New Game snapshot. It reads the migrating payload's `party.members`, walks `[PartyScript.STARTING_MEMBER] + PartyScript.RECRUIT_MEMBERS`, appends existing keys until four are selected, pads with `null`, sets `party.formatVersion = 3`, adds `departedMembers = {}`, and returns the full payload with top-level `formatVersion = 9`.

In `Party.gd`, preserve both existing import histories explicitly:

```gdscript
const STATE_FORMAT_VERSION := 3
const LEGACY_STATE_FORMAT_VERSION := 1
const MOVE_LOADOUT_STATE_FORMAT_VERSION := 2
```

- Versions 1–2 have no `formation`/`departedMembers`: migrate them from validated candidate current members in canonical order. Version 1 additionally retains canonical Move defaults.
- Version 3 requires a four-element formation and a departed-member Dictionary. Validate every entry before normalization. Unknown keys, duplicate occupied members, current/archive overlap and members named only by formation are `invalid_state`.
- A valid version-3 formation with empty slots may be normalized by direct `Party.importState()`; `SaveGame._auditParty()` rejects an incomplete newly written formation when four current members exist. Corruption is never silently treated as a legacy migration.
- After the candidate current/archive stores pass validation, compute the candidate formation once, assign all Party fields and then emit the existing aggregate signals once.
- Capture initial formation/archive state in `_newGameBaseline`. `resetForNewGame()` restores `[STARTING_MEMBER, null, null, null]`, an empty archive and the baseline Party.

## 5. Target Journal layout

Author stable containers in `CharacterTab.tscn`; create only data-driven member, stat and Move cells in code.

```text
ContentMargin — 2 px on all sides
└── ContentView
    ├── TopRow (HBoxContainer)
    │   ├── MemberScroll / MemberButtons — left
    │   ├── FormationButtons — four slots, right side
    │   └── PartyLevelText — top-right corner
    └── BodyColumns (HBoxContainer)
        ├── LeftColumn — stretch ratio 0.40
        │   ├── IdentityPanel — icon, name, class, HP
        │   └── StatsPanel — Stats header and icon grid
        └── RightColumn — stretch ratio 0.60
            ├── MovesPanel — Moves header and icon grid at the top
            └── DetailScroll — Rodeo/modifiers and remaining information
```

The top row keeps member selection, formation and Party level together without combining class and level in one string. This removes the unsupported separator symbol between class and Party level. The identity header remains on the left; formation buttons remain on the right side of the page.

### 5.1 Member and formation focus

- `getFocusTarget()` continues to return the inspected member button.
- Member right/down navigation reaches Stats; member navigation can also reach formation without forcing an inspection change.
- All four formation buttons have explicit focus neighbors and visible focus.
- Refresh preserves inspected member, scroll positions and focused region. If an inspected member departs, inspect the first remaining valid member.
- Formation participation never changes the inspected member implicitly.

#### `CharacterTab` fields and scene paths

The four formation Buttons are authored scene nodes named `Position1` through `Position4`, not created in `_ready()`. Their container is at:

```text
ContentMargin/ContentView/TopRow/FormationButtons
```

Add these script bindings, renaming the existing `classLevelText` to `classText` and removing the old `conditionRows` binding:

```gdscript
@onready var contentMargin: MarginContainer = $ContentMargin
@onready var contentView: Control = $ContentMargin/ContentView
@onready var memberButtons: Control = $ContentMargin/ContentView/TopRow/MemberScroll/MemberButtons
@onready var formationButtons: HBoxContainer = $ContentMargin/ContentView/TopRow/FormationButtons
@onready var partyLevelText = $ContentMargin/ContentView/TopRow/PartyLevelText
@onready var statsScroll: ScrollContainer = $ContentMargin/ContentView/BodyColumns/LeftColumn/StatsPanel/StatsMargin/StatsLayout/StatsScroll
@onready var statRows: Control = $ContentMargin/ContentView/BodyColumns/LeftColumn/StatsPanel/StatsMargin/StatsLayout/StatsScroll/StatRows
@onready var movesGrid: GridContainer = $ContentMargin/ContentView/BodyColumns/RightColumn/MovesPanel/MovesMargin/MovesLayout/MovesGrid
@onready var moveFeedbackText = $ContentMargin/ContentView/BodyColumns/RightColumn/MovesPanel/MovesMargin/MovesLayout/MoveFeedbackText
@onready var detailScroll: ScrollContainer = $ContentMargin/ContentView/BodyColumns/RightColumn/DetailPanel/DetailMargin/DetailLayout/DetailScroll

var _formationSlotButtons: Array[Button] = []
var _moveButtons: Dictionary = {} # String Move id -> Button.
var _statCells: Dictionary = {} # String stat path -> Control.
```

Cache `Position1`–`Position4` in `_ready()` and connect each once with `_onFormationPressed.bind(column)`. Formation refresh updates those four Buttons in place; it does not rebuild their focus graph. Member/Move/stat cells remain data-dependent dynamic children.

#### Character command handlers

Keep `_onMemberPressed(memberKey)` limited to checking `_membersByKey`, assigning `_selectedMemberKey`, rendering the selected details and wiring focus. It performs no provider snapshot read and no domain command.

```gdscript
func _onFormationPressed(column: int) -> void:
    var provider := _resolveCharacterProvider()
    if provider == null or !provider.has_method("toggleActorAtFormationPosition"):
        _showFormationFeedback("Formation data unavailable.")
        return
    if _selectedMemberKey.is_empty():
        return
    var result: Dictionary = provider.toggleActorAtFormationPosition(_selectedMemberKey, column)
    if !bool(result.get("success", false)):
        _showFormationFeedback(_formationReasonText(str(result.get("reason", ""))))
        return
    # Active partyChanged owns the refresh; no second refresh here.
```

`_renderFormation()` reads `_snapshot.formation`, not `Party.formation`. For indices 0–3 it sets each Button's `text` to `str(index + 1)` when null; otherwise it clears text, assigns `PartyMemberArt.textureForActorName()` and sets the tooltip to `<Actor name> — Position N`. Disabled state and tooltip explain `managementAllowed == false`, while render state alone never calls a command.

Extend the fake provider in `TestCharacterTab.gd` with `formationCalls: Array`, `toggleActorAtFormationPosition()`, `formationFailure` and a deep-copied snapshot. Record calls without relying on autoloads. Production integration tests cover the real Party command separately.

Normalize `formation` as exactly four null/String entries in `_normalizeSnapshot()`. Derive each member's `shootoutColumn` from that array and cross-check member keys; malformed formation data invalidates the top-level snapshot rather than displaying a stale formation.

`_onMoveRowPressed()` follows the same result/error pattern and must not refresh manually after success. `partyChanged` is the one active-tab refresh source.

### 5.2 Stats grid and tooltips

- Render all 18 existing stat rows in a compact grid. Each cell contains an icon with only the **effective** value to its right.
- Remove the Base/Effective column headers and other unused text below the Stats header. Group names and stat names remain available in tooltips rather than consuming grid rows.
- A tooltip shows the stat name, Base value, Effective value and every supported modifier source in deterministic order.
- Extend `CharacterStatCalculator.projectCharacter()` with per-stat explanation entries generated from the same calculation data. The scene must not reimplement stat formulas or inspect item Dictionaries.
- Include equipment MxHP and injury, core/Lead/Explosive/Style/Sand/resistance effects, weapon family/base damage, and class/belt contributions. Normalize resistance percentages so Base plus listed contributions explains Effective in the same units.
- Unknown sentinels remain unavailable, not fabricated zeroes. Weapon-family changes and canonical equipment Base values need textual explanations where simple signed addition is insufficient.
- Add a centralized stat-art lookup following `PartyMemberArt`. Reuse existing assets and supply the missing Explosive, Lasso, weapon-damage and other required icons with an explicit fallback.

Each `projectCharacter().statRows` entry gains `contributions`; existing Base/Effective consumers continue reading their current fields:

```gdscript
{
    "group": String,
    "path": String,
    "label": String,
    "base": Variant,       # Existing raw Base projection.
    "effective": Variant, # Existing persistent fight-start projection.
    "format": "integer" | "percent" | "text",
    "contributions": [{
        "kind": "injury" | "class" | "equipment" | "weapon",
        "sourceId": String,
        "name": String,
        "amount": Variant, # Numeric delta, or replacement text for weapon family.
        "format": "integer" | "percent" | "text",
        "detail": String,
    }],
}
```

Build these rows in this order inside `projectCharacter()`:

1. Call `calculate()` exactly once as today.
2. Call `_projectModifiers()` exactly once and retain the result for both the existing `modifiers` field and stat explanations.
3. Add weapon-family/base-damage provenance, because the current equipment modifiers only explain matching family affixes.
4. For each fixed `STAT_ROWS` spec, read Base/Effective as today and select contributions whose canonical `effect.path` matches the row path.
5. Preserve deterministic injury → class → equipment/weapon order; do not derive presentation order from Dictionary keys.

First normalize resistance provenance at its source in `_itemEffects()`, replacing the two integer percentage calls:

```gdscript
var negativeEffectReduction := float(_intValue(stats.get("negativeEffectPotencyReduction", 0))) / 100.0
if negativeEffectReduction > 0.0:
    effects.append(_effect("stats.resistances.bleed", "Bleed", negativeEffectReduction, "percent"))
    effects.append(_effect("stats.resistances.poison", "Poison", negativeEffectReduction, "percent"))
```

Change `_effect()` to accept `format := "integer"`, matching the existing calculation which adds `potency / 100.0` to each fractional resistance. This also corrects the existing persistent-modifier display through `_signedAmount()`; add a regression expectation rather than leaving a +25 integer contribution beside a +0.25 Effective delta. Do not divide already fractional Base/Effective values again.

For `weapon.baseDamage`, a canonical member's Base is zero. Add one `weapon` contribution for the equipped item's `baseDamage` and retain the matching family affix equipment contribution, so `Base + weapon baseDamage + family affix = Effective`. `weapon.weapon` uses a text replacement contribution naming the equipped weapon/family. Legacy members without an equipment Dictionary keep their existing legacy Base and do not receive a duplicate contribution.

Add pure helpers `_statTooltip(row: Dictionary) -> String` and `_formatContribution(contribution: Dictionary) -> String` to `CharacterTab.gd`. The tooltip is:

```text
High Tailin'
Base: 6
Effective: 7
Fine Duster: +1
```

Use `No persistent modifiers` only for an unmodified row. Family and other replacement contributions are explicit source lines, not hidden behind a generic empty state. Percentage inputs/outputs remain fractional until the shared percentage formatter multiplies by 100 once.

`CharacterStatArt.gd` exposes `static func textureForStatPath(path: String) -> Texture2D` and has an explicit path map for every `STAT_ROWS` path. Tests iterate `CharacterStatCalculator.STAT_ROWS` so adding a new row without art fails instead of silently skipping it.

### 5.3 Moves and remaining right-side information

- Moves are the first content in the right column, outside the lower detail scroller.
- Show every available direct, class and equipment grant as a clickable icon. Active Moves have an outline distinct from hover/focus and from inactive Moves.
- Tooltip content: Move name, description when authored, category, grant source, active state and usable positions.
- Extend the Party Move projection with presentation metadata from `movesData`; do not duplicate Move-data reads throughout the scene.
- Extract shared Move-icon lookup from `ShootoutAct.gd`, using `Assets/Moves/<MoveNameWithoutSpaces>.png` and `Assets/Icons/Moves.png` as fallback.
- Existing activation rules remain authoritative: management policy, four-Move cap and last offensive Move. Rejected commands show readable feedback and mutate nothing.
- Remove the Conditions header and rows. Keep Rodeo and relevant persistent modifier information below Moves in the detail scroller.

#### Move projection and icon cells

Extend `Party._annotatedMoves()` from the existing name/origin/slot/active/offensive entries to:

```gdscript
{
    "name": String,
    "origin": String,
    "slot": String,
    "active": bool,
    "offensive": bool,
    "description": String,
    "category": String,
    "actorUser": Array, # Positive integer columns; empty means unrestricted/unspecified.
    "icon": String,    # Optional authored override; empty uses MoveArt's convention.
}
```

Read these fields from the one `movesData` entry already available in Party. `_normalizeMoveLoadout()` validates/copies them. Invalid presentation metadata falls back only for the affected field; it must not invalidate member stats or the active selection.

`MoveArt.gd` exposes:

```gdscript
static func pathForMove(moveName: String, moveData: Dictionary = {}) -> String
static func textureForMove(moveName: String, moveData: Dictionary = {}) -> Texture2D
```

`pathForMove()` prefers a nonempty existing `icon`, then `res://Assets/Moves/` plus the name without spaces, then `res://Assets/Icons/Moves.png`. `ShootoutAct.init()` delegates Move texture lookup to this helper but keeps its current item/reposition paths.

`CharacterTab._makeMoveButton(entry: Dictionary) -> Button` sets the `move_name` meta used by tests, assigns the MoveArt texture, composes the provider-field tooltip and connects `_onMoveRowPressed.bind(moveName)`. A duplicated theme StyleBox supplies the active outline; do not identify active state by parsing Button text. Store the Button in `_moveButtons[moveName]` for focused scene assertions.

Remove `ConditionRows`, its header, `CONDITION_KINDS`, `_renderDetails()` condition splitting and the clean/no-condition text. `_renderDetails()` now renders Rodeo, then the remaining non-condition modifiers; Moves are rendered independently into `movesGrid`.

## 6. Encounter projection

Use a pure `RefCounted` helper with no autoload reads or input mutation:

```gdscript
# Globals/PartyEncounterProjector.gd
static func projectEncounter(encounterData: Dictionary, formation) -> Dictionary:
    var mode := str(encounterData.get("playerTeamMode", ""))
    if mode == "authored":
        return encounterData.duplicate(true)
    if mode != "party" or !(formation is Array) or (formation as Array).is_empty():
        return {}

    var namedPeople := {}
    var occupiedColumns := {}
    for entryValue in formation:
        if !(entryValue is Dictionary):
            return {}
        var memberKey := str(entryValue.get("memberKey", ""))
        var column = entryValue.get("column", null)
        if memberKey.is_empty() or typeof(column) != TYPE_INT:
            return {}
        if column < 1 or column > 4 or occupiedColumns.has(column) or namedPeople.has(memberKey):
            return {}
        namedPeople[memberKey] = { "positions": [column] }
        occupiedColumns[column] = true

    var projected := encounterData.duplicate(true)
    var teams: Dictionary = projected.get("teams", {}).duplicate(true)
    var enemyValue = teams.get("enemy team", null)
    if !(enemyValue is Dictionary):
        return {}
    projected["teams"] = {
        "player team": { "Named People": namedPeople },
        "enemy team": enemyValue,
    }
    return projected
```

`formation` is the `getFightFormation()` array, not the nullable four-slot UI formation. Reject a Party encounter with no fighters, duplicates, malformed entries or a missing enemy team; never substitute `RatAmbush` or silently use the raw player team.

At the beginning of `Shootout.init()`:

```gdscript
var resolved := PartyEncounterProjectorScript.projectEncounter(encounterData, Party.getFightFormation())
if resolved.is_empty():
    _emitInvalidRequestResult()
    return
encounterData = resolved
var teams: Dictionary = encounterData.get("teams", encounterData)
encounterDataUsed = encounterData.duplicate(true)
```

All subsequent init reads—win condition, music, loot, encounter name and `actorSpawnPlan(teams)`—use `resolved`. `_emitInvalidRequestResult()` is the existing invalid-request/failure path; do not add another fallback. `actorSpawnPlan()` remains unchanged.

`TestEncounters.validateEncounter()` gains a `formation` fixture argument. Authored encounters validate their declared team as today. Party encounters validate raw metadata/enemies, then call `projectEncounter()` with a deterministic test formation and validate the resulting team/spawn plan. This keeps production validation pure and prevents tests from depending on the current live roster.

For the tutorial encounter, set `playerTeamMode: "authored"` and author the two available Party actors with one distinct position each. `TestPrologueFlow` asserts exactly those two player actors and no repeated copies. Every other production encounter sets `"party"` and carries no competing hardcoded Party team; direct rule fixtures declare `"authored"`.

The active formation controls only fight-start composition/columns. In-combat repositioning remains unchanged and does not write back to the persistent starting formation.

## 7. Iterations

Implement in five reviewable patches. Each patch includes its tests and relevant documentation status update; do not mark later phases complete early.

### Patch 1 — Formation, membership and persistence

**Status: implemented.** `Party` owns the four-slot formation, canonical normalization, the state-preserving archived store and the atomic toggle command; `Cutscene` dispatches `depart`; Party format 3/save format 9 migration and audits are live. `Tests/TestPartyLineup.gd` covers the domain and `TestSaveGame`/`TestSaveRestart` cover migration, malformed payloads and fresh-process persistence. Production encounters do not consume the formation until Patch 2.

1. Add the four-slot formation, canonical normalization, snapshot fields and atomic formation command.
2. Add archived departure/rejoin behavior and the validated cutscene departure action.
3. Add Party version 3/save version 9 migration and audits.
4. Create `Tests/TestPartyLineup.gd`; extend PartyRoster, QuestTriggers, SaveGame, SaveRestart and NewGameReset coverage.

**Gate:** default/fill behavior, assign/move/deactivate/replace behavior, signal atomicity, departure/rejoin, migration and restart tests pass. No production encounter consumes the formation yet.


### Patch 2 — Party-controlled encounter setup

**Status: implemented.** `Globals/PartyEncounterProjector.gd` is the pure projection seam; all production encounters declare `playerTeamMode`, ordinary files carry no player team, and the tutorial's `LittlehillApproach` is the explicit authored Walker/Gwyneth two-member exception. `Shootout.init()` resolves and stores the projected encounter before spawning. `TestEncounters`, `TestEncounterFlow`, `TestContentLint`, `TestPrologueFlow` and re-recorded `TestEncounterMetrics` baselines cover the patch.

1. Implement the pure player-team projection and encounter-mode lint.
2. Mark the tutorial's two-member Shootout as authored and convert ordinary encounters to Party mode.
3. Extend `TestEncounters` for one spawn per selected member, exact columns, no fifth member and untouched authored enemy teams.
4. Extend `TestEncounterFlow` with a real selected-formation launch/result round trip; run PrologueFlow and affected quest flows.

**Gate:** a real ordinary Shootout fields only the selected four at their saved columns, while the tutorial Shootout fields exactly its two authored members.

Seeded encounter metrics may change when hardcoded teams are replaced. Review and intentionally re-record affected baselines only after composition/column correctness is proven. Do not hide unrelated balance changes in the re-record.

### Patch 3 — Formation controls and icon Move selection

**Status: implemented.** `CharacterTab.tscn` and `CharacterTab.gd` now own the 2 px margin, top-row member/formation/Party-level controls, 40%/60% body columns and icon Move grid. The four authored `Position1`–`Position4` buttons render numbers or portraits, route to `toggleActorAtFormationPosition()` for the inspected member, preserve inspection/focus/scroll across provider refreshes and fail closed without management. `Party` extends Move projections with provider-driven tooltip metadata, and `MoveArt` shares icon lookup with `ShootoutAct`. `TestCharacterTab`, `TestJournal` and `TestMoveGrantFlow` cover the patch. Base/Effective stat rows and Conditions remain until Patch 4.

1. Build the 2 px margin, top row, formation buttons, Party level placement and 40%/60% body containers.
2. Keep portrait clicks inspection-only; wire formation clicks to the Party command.
3. Render position numbers or occupant portraits and implement mouse/keyboard/controller focus.
4. Replace Move text rows with outlined icon buttons and provider-driven tooltips.
5. Extend `TestCharacterTab` and real-provider `TestJournal` integration.

**Gate:** portrait inspection never changes formation; formation buttons execute exactly one command; active Moves show outlines; rejected actions display feedback; selection/focus/scroll survive refresh; management-unavailable scenes cannot mutate.

### Patch 4 — Stat grid, explanations and icon coverage

**Status: implemented.** `CharacterStatCalculator.projectCharacter()` emits per-stat contribution provenance from the same calculation/modifier pass, including fractional percent-formatted resistance contributions and explicit weapon-family/base-damage sources. `CharacterTab` renders all 18 stats as a two-column effective-value icon grid with Base/Effective/source tooltips, and removes the Base/Effective headers and Conditions nodes. `CharacterStatArt` maps every `STAT_ROWS` path to existing or newly authored art with an explicit fallback, and `MoveArt.pathForMove()` now returns the Move fallback path explicitly. `TestCharacterSheet`, `TestCharacterTab` and `TestJournal` cover the patch; Patch 5 remains the integration, visual review and documentation close-out.

1. Add per-stat explanation projection and parity tests in `TestCharacterSheet`.
2. Render the complete effective-value icon grid and remove Base/Effective headers and Conditions.
3. Centralize stat/Move art resolution and add the required missing assets/fallbacks.
4. Keep Rodeo/modifiers below Moves and validate long content at the actual Journal size.

**Gate:** all 18 stats have icon/value/tooltips; modifier units and sources match the calculator; Conditions are absent; Moves remain above the lower detail content; the layout fits without horizontal stat scrolling or container oscillation.

### Patch 5 — Integration, visual review and documentation close-out

**Status: implemented (automated close-out complete).** Final verification on 2026-12-22: unfiltered `RunAll` passed all 111 tests with exit code 0, `TestContentLint.gd` passed with exit code 0, and focused Character/Journal/MoveGrant suites passed. `TestCharacterTab` adds a 640×360 reference stress case with five members, custom formation order, long identity/modifier/description content, an unavailable stat and a full four-Move list; it checks all five selectors, four occupied slots, 18 stat icons/tooltips, four Move icons/outlines, no horizontal stat scroll, Moves-above-Detail, and 560×240 content minimum. `ShootoutAct.gd` now receives Move definition data from `ShootoutUI` rather than referencing the autoload at script compile time (keeping the shared MoveArt helper usable in standalone UI tests), and `TestMultiTargetFlow` pins the preview actor deterministically to a player turn. Journal, Character, Encounters, Moves, Content and Balance Catalog, Narrative/Session Coherence, Testing, the Party backlog removal/index entry in Features and this plan are updated. A human rendered-window visual/controller-feel review remains the manual QA note recorded in [Testing](../Testing.md).

1. Run the affected focused suites, then the project's required final integration gates.
2. Perform a real 640×360 mouse/keyboard/controller review with five members, custom formations, long names, equipment modifiers, unavailable stats and a full Move list.
3. Verify the two-member tutorial fight and a normal four-member fight in the running project.
4. Update Journal, Character, Encounters, Moves, Content and Balance Catalog, Narrative/Session Coherence and Testing documentation to the landed behavior.
5. Replace the open Party backlog entry in [Features](../../Features.md) with this document's index entry only after implementation and acceptance are complete.

**Gate:** no known requirement remains untested or unreviewed; actual test/manual results are recorded without claiming completion from this plan alone.


## 8. Test and acceptance matrix

| Requirement | Primary proof |
|---|---|
| Five authored members; four ordinary fighters | PartyLineup plus real EncounterFlow membership assertions |
| First-four repair after too few selections | Formation normalization after edits, import, recruitment and departure |
| Two-character tutorial Shootout | Authored-mode lint plus PrologueFlow actor count/identity |
| Portraits only inspect | CharacterTab proves formation/provider state is unchanged by member clicks |
| Formation buttons toggle inspected Actor | CharacterTab commands plus Party domain transitions |
| Numbered empty/occupied formation buttons | CharacterTab rendering for `null` and assigned slots |
| Position changes reach Shootouts | SaveRestart exact order plus real starting-column assertions |
| Story join/leave availability | PartyRoster/QuestTriggers and character/inventory/fight-data exclusion |
| Move icons, active outline and tooltips | CharacterTab rendering/commands; MoveGrants regression coverage |
| Stats icons/effective values | CharacterSheet projection and CharacterTab complete-grid assertions |
| Base/modifier tooltips | CharacterSheet source/unit parity, including weapon and resistance cases |
| Margin, layout and Party level placement | CharacterTab scene/layout assertions and 640×360 review |
| Conditions removed and Moves at top | Stable-scene assertions and detail-content inspection |
| Persistence | Migration and fresh-process formation/order/membership verification |

Run only affected suites during each patch. Useful selections include `Party`, `Save`, `Encounter`, `Character`, `MoveGrant`, `Journal`, `Prologue` and the specific quest flows touched by encounter conversion. The final unfiltered `RunAll` remains the project's merge gate rather than a redundant requirement for every patch.

### 8.1 Patch-specific test entry points

#### `TestPartyLineup.gd`

Use `PartyScript.new()`, configure the real class/Move/item catalogs through the existing seams, recruit the four authored members and free every instance. Do not mutate the production autoload in this script suite.

```gdscript
func _makeRecruitedParty() -> Node
func testFormationDefaultsAndSnapshotIsolation() -> void
func testFormationTransitions() -> void
func testFormationValidationManagementAndSignals() -> void
func testDepartureAndRejoin() -> void
func testVersionedImportAndRoundTrip() -> void
func testNewGameFormationReset() -> void
```

- `testFormationTransitions()` drives every row in §4.1 plus inactive replacement in a custom noncanonical formation.
- Signal assertions collect `partyChanged` keys. Every successful formation edit emits exactly one empty key; failures and `no_change` emit none.
- Snapshot tests mutate the returned formation/member/loadout data and verify subsequent provider reads are unchanged.
- Membership tests assert departed keys are absent from Character/Inventory/`getFightData()`, archived state restores exactly and the active formation refills only its vacancy.
- Import cases cover v1 canonical Moves/default formation, v2 selected Moves/default formation, v3 custom formation/archive, malformed slot count/types, unknown/duplicate keys, current/archive overlap and atomic rejection.
- Extend `TestSaveGame.testMigration()` with the format-8 Party-formation migration and malformed version-9 formation/archive audits. Extend `TestSaveRestart` arguments with canonical-roster `formation_indices`, `departed_count` and `departed_indices` so accented member keys survive the Windows child-process command line; assert exact order and archive membership in `SaveRestartVerify.tscn` after a real fresh process.

#### `TestEncounters.gd` and `TestEncounterFlow.tscn`

Add pure projector cases:

```gdscript
func testPartyEncounterProjection() -> void
func testPartyEncounterProjectionRejectsMalformedFormation() -> void
func testAuthoredEncounterDoesNotReadFormation() -> void
```

Use two different formation orders and assert exact `teams["player team"]["Named People"]`, exactly one position per member, no duplicate node names, unchanged enemy metadata and unchanged inputs. Broken cases include no formation, empty key, noninteger/out-of-range/duplicate column, duplicate member and missing mode/enemy team.

The real scene flow sets a custom formation before launching, then checks `actor.actorName`, `initShootoutActor` column/turn-manager registry and the result's Party keys. Assert the benched fifth actor is absent and receives no injury/flee/fight result. Keep the tutorial flow's two-player assertion independent of this custom formation.

#### `TestCharacterTab.tscn`

Split the existing broad Character tests into focused entry points while retaining lifecycle/malformed-data coverage:

```gdscript
func testPortraitInspectionHasNoFormationSideEffects() -> void
func testFormationRenderingAndCommands() -> void
func testFormationFailurePolicyAndFocus() -> void
func testMoveIconLoadout() -> void
func testStatGridAndTooltips() -> void
func testRequestedLayout() -> void
```

- Portrait clicks change only `_selectedMemberKey` and do not increase `formationCalls` or request another snapshot.
- Emit each position Button's `pressed` signal and compare the exact bound member/column call. Update the fake snapshot, emit `partyChanged` and assert rerender/focus once.
- Verify empty text 1–4, occupied portrait/tooltips, inactive/active Move StyleBox differences and that failures do not refresh or mutate.
- Layout assertions use the real 560×240 test size: four 2 px margins, left/right width ratio approximately 0.40/0.60 after layout settles, formation to the right of member buttons, Party level at the top-right and Moves before DetailScroll.
- Assert `find_child("ConditionsHeader", true, false) == null` and the same for `ConditionRows`; do not merely hide them.
- Keep long-content, unavailable-provider, empty-roster, active-only signal and no-duplicate-refresh tests.

#### `TestCharacterSheet.gd`

Add `testStatContributionParity()` with real supporting gear and injury fixtures. Assert each row's Base/Effective values are unchanged from before the presentation addition, contribution order is stable, equipment and injury map to the correct path, resistance tooltip amounts use fractions/percent formatting consistently and weapon family/base damage include the equipped weapon as a source. Iterate `CharacterStatCalculator.STAT_ROWS` to require 18 icons and a tooltip for every path, including null/unavailable values.

### 8.2 Final focused gates

After the respective patches, run these filters through `Tests/RunAll.gd`; do not use the unfiltered suite as a per-edit smoke test:

```sh
godot --headless --path . --script res://Tests/RunAll.gd -- Party
godot --headless --path . --script res://Tests/RunAll.gd -- Save
godot --headless --path . --script res://Tests/RunAll.gd -- Encounter
godot --headless --path . --script res://Tests/RunAll.gd -- Character
godot --headless --path . --script res://Tests/RunAll.gd -- MoveGrant
godot --headless --path . --script res://Tests/RunAll.gd -- Journal
godot --headless --path . --script res://Tests/RunAll.gd -- Prologue
```

Run quest flows affected by the actual encounter conversion. Patch 5 finishes with the unfiltered `RunAll`, content lint and the real 640×360 review.

## 9. File-level plan

### Create

- `Globals/PartyEncounterProjector.gd` — pure encounter player-team projection.
- `UI/Journal/CharacterStatArt.gd` — stat icon paths/fallbacks.
- `UI/Journal/MoveArt.gd` — shared Move icon paths/fallbacks; `ShootoutAct` delegates here.
- `Tests/TestPartyLineup.gd` — formation, normalization, membership and signal tests.

### Modify

- `Globals/Party.gd` — formation, archived membership, projections, commands and snapshots.
- `Globals/CharacterStatCalculator.gd` — per-stat explanations without changing combat calculations.
- `Globals/SaveGame.gd` — save version 9 migration and formation/membership audit.
- `Globals/Cutscene.gd` and `Cutscenes/Cutscene.gd` — departure schema/execution/narrative audit.
- `Shootout/Shootout.gd` and `Shootout/UI/ShootoutAct.gd` — encounter projection and shared Move art.
- `Data/Shootout/Encounters/*.gd` — explicit team mode; only the designated tutorial fight retains its authored two-member team.
- `UI/Journal/Tabs/CharacterTab.tscn` and `.gd` — target layout and interactions.
- Existing Party, encounter, save, Character, Journal, prologue and content-lint suites listed above.

## 10. Completion rule

The feature is complete only when the running game uses the selected formation, the two-member tutorial exception remains intact, story departures/rejoins are safe after restart, every requested Party-tab presentation item is visible at 640×360, and the relevant docs/tests reflect the implementation. Empty formation numbers are expected only when normalization has no available Actor to assign; with at least four available members, the committed normal-game formation always contains four unique Actors.
