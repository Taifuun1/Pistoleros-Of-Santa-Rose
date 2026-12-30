# Character tab

> **Current implementation (Stats Phases 1–6):** Older status, layout, stat-path, modifier-order, and provider paragraphs below are historical pre-Phase-1 notes. Current Phase 1–6 behavior — including `mxHp`, derived Lead/Style, class Sand/Explosive, Event journey-modifier Effective rows/contributions, and active/descriptive affix presentation — is recorded in [Stats and Modifiers](../Shootout/Stats%20and%20Modifiers.md) and the [Stats and Modifiers Implementation Plan](../Iterative/Stats%20and%20Modifiers%20Implementation%20Plan.md).

The Journal's Character tab is the party and inspection surface: it selects any available member for inspection, assigns members to four Shootout starting columns, toggles active Moves, and presents the persisted effective-value stat grid with full source tooltips. It does not own authoritative character, formation or Move state.

**Status: implemented and verified through Party Patch 5.** The landed behavior is covered by the [Party Implementation Plan](../Iterative/Party%20Implementation%20Plan.md) Patches 1–5 and its focused Character/Party/Journal/MoveGrant gates; the final unfiltered `RunAll` passes 111/111 including a 640×360 five-member reference stress layout. `Globals/Party.gd` owns formation, roster and Move commands; `Globals/CharacterStatCalculator.gd` supplies both fight-start projections and the character-sheet contributions; `UI/Journal/Tabs/CharacterTab.*` renders the 48%/52% icon-driven sheet. The post-review layout uses 12×12 native stat icons in a five-column grid, 24×24 native formation/Move icons, 24 px formation buttons to the right of the member selector with a 24 px left margin, and an immediate hover tooltip for Moves.

Related designs: [Journal overview](Journal.md), [Inventory & Equipment](Inventory%20and%20Equipment.md), [Damage and Stats](../Shootout/Damage%20and%20Stats.md), [Death, Injury and Retreat](../Shootout/Death%20Injury%20and%20Retreat.md), [Moves, Items and Ducks](../Shootout/Moves%20Items%20and%20Ducks.md), [Rodeos](../Rodeos.md) and [Encounters](../Shootout/Encounters.md).

## Interaction decisions

- Member portrait selection is **inspection-only**. It changes the selected member, stats, Moves and details; it never changes formation or Move activation.
- Selection is session/UI state, not save data. Preserve `_selectedMemberKey` across refreshes while valid; if that member departs, inspect the first remaining valid member.
- The four formation buttons to the right of the member selector are authored nodes `Position1`–`Position4`, mapped to Shootout columns 1–4, with a 24 px margin between the member selector and formation buttons. An empty slot shows its column number; an occupied slot shows the member portrait with shared fallback.
- Clicking/accepting a formation button calls `Party.toggleActorAtFormationPosition(inspectedMemberKey, column)` once. The inspected member is placed there, moved from another column, or deactivated if already there. Canonical normalization repairs vacancies atomically; formation participation never changes the inspected member.
- Character and Inventory member selections remain independent. Equipment management stays in Inventory; Character has no equip/drop/heal/Rodeo/class command.
- Conditions are removed from the tab. Persistent modifier information, including journey injury, remains below the Rodeo in the detail scroller.
- Formation and Move controls share the Journal management policy; unavailable scenes show disabled controls with explanatory tooltips and issue no commands.

## Layout and scene

The Journal panel is 560×280 inside the 640×360 reference viewport. Character content has a 2 px margin on all sides. The top row contains member selection, a 24 px gap, the four formation buttons and Party level at the top-right. The body split is 48% left / 52% right.

```text
ContentMargin — 2 px
└── ContentView (VBox)
    ├── TopRow: MemberScroll/MemberButtons | Gap 24 px | FormationButtons Position1..4 | PartyLevelText
    └── BodyColumns (HBox, 0.48 / 0.52)
        ├── LeftColumn
        │   ├── IdentityPanel: icon, NameText, ClassText, HpText
        │   └── StatsPanel: StatsHeader, StatsScroll/StatRows (GridContainer, 5 columns)
        └── RightColumn
            ├── MovesPanel: MovesHeader, MovesGrid, MoveFeedbackText
            └── DetailPanel: DetailScroll/DetailContent
                ├── RodeoNameText
                ├── RodeoDescriptionText
                ├── ModifiersHeader
                └── ModifierRows
```

```text
[Walker] [Member...] 24px [Pos1][Pos2][Pos3][Pos4]  Party level 1
┌ Left 48% ───────────────────────┐ ┌ Right 52% ──────────────────────┐
│ [Icon] Walker Langley           │ │ Moves: [icon][icon][icon][icon] │
│        Gunslinger  HP 12/12     │ ├ Rodeo ─────────────────────────┤
├ Stats ──────────────────────────┤ │ Leaders Duck + description      │
│ [i] 15 [i] 7 [i] 2 [i] 1 [i] 1 │ ├ Modifiers ─────────────────────┤
│ [i] ... five columns ...        │ │ Journey injury, class, gear     │
└─────────────────────────────────┘ └─────────────────────────────────┘
```

`StateView` is a separate full-tab center container with the Character tab sprite and explicit unavailable/empty message. The scene has no `ColumnHeader`, `BaseHeader`, `EffectiveHeader`, `ConditionsHeader` or `ConditionRows` nodes.

### Member selection and identity

The selector is one horizontal `ButtonGroup` row of 24×24 portrait icon buttons in authoritative party order. Buttons carry stable member keys, actor-name tooltips and shared `PartyMemberArt` portrait/fallback lookup.

The identity panel shows the selected member's static icon, full `actorName`, `characterClass` and `HP current / max`. Party level is a separate top-row label, not appended to class. `hp`/`mxHp` and `downed` still come from the provider projection; the current identity UI displays HP and does not fabricate combat state.

### Stat grid and tooltips

`CharacterStatCalculator.projectCharacter()` emits all 18 rows in fixed display order. The tab renders each as a compact cell containing a native 12×12 icon and only the **effective** value, in a five-column grid with no horizontal stat scrolling. The weapon-family cell abbreviates its displayed family to the first two letters (for example `rifle` → `ri`) so long family names cannot resize cells; the tooltip keeps the complete family. Group names and stat names are not printed as row/header text; the stat name is the tooltip title. Missing/invalid values render as an em dash; legitimate empty weapon family renders `None`.

The 18 paths are:

- Vitality: `mxHp`
- Core: `stats.sixShootin`, `stats.highTailin`, `stats.taffyin`
- Lead: `stats.damage.lead.revolver`, `.rifle`, `.shotgun`
- Explosive: `stats.damage.explosive.gunpowder`, `.liquid`, `.shrapnel`
- Offense: `stats.damage.lasso`
- Defense: `stats.defense.style`, `.sand`
- Resistances: `stats.resistances.bleed`, `.poison`
- Weapon: `weapon.weapon`, `weapon.baseDamage`
- Loadout: `beltSpace`

`UI/Journal/CharacterStatArt.gd` maps every path to an explicit native 12×12 icon, reusing existing combat/equipment art and authored assets under `Assets/Stats/` (`Gunpowder`, `Liquid`, `Shrapnel`, `Lasso`, `Bleed`, `Poison`, `WeaponFamily`, `WeaponDamage`, `BeltSpace`). Unknown paths use `Assets/Icons/PlaceholderIcon.png`. Every cell tooltip has this plain-text structure:

```text
High Tailin'
Base: 6
Effective: 7
Test Duster: +1
```

Unmodified rows end with `No persistent modifiers`. Percentage values and contributions format the same fractional source once through the shared percentage formatter (`0.25` → `25%` / `+25%`). Text replacement sources such as weapon family render explicitly (`Test Rifle: rifle`); unavailable values stay `—` in Base/Effective.

### Moves

`MovesPanel` is the first content in the right column, above the detail scroller. Every available direct/class/equipment grant renders as a 24×24 icon button through `UI/Journal/MoveArt.gd` (`Assets/Moves/<NameWithoutSpaces>.png`, optional authored `icon`, fallback `Assets/Icons/Moves.png`), using native 24×24 art. Active Moves carry an outline StyleBox distinct from inactive/hover/focus. `Button.text` is empty; the shared `UI/Tooltip/Tooltip.tscn` opens immediately on pointer entry with Move name, description, category, grant source/slot, active state and usable positions, and closes on exit.

Tooltip data comes from `Party._annotatedMoves()` reading the same `movesData` entry used by combat; the scene does not read Move definitions itself. Activation/deactivation routes through `Party.activateMove()`/`deactivateMove()`, enforcing grants, the four-Move cap, the last-offensive-Move protection and management policy. Rejected commands display readable feedback and mutate nothing. `partyChanged` is the single refresh source after success.

### Rodeo and persistent modifiers

A non-empty member `rodeo` key resolves case-insensitively against combat Rodeo definitions, copying only stable key, authored name and full description. Null/empty displays `No Rodeo`; unknown keys show the raw key with `Rodeo data unavailable` without hiding the sheet.

Persistent modifiers render below the Rodeo in provider order, including core-derived/class/equipment contributions, journey injury, and active Event journey modifiers. Each row shows source name, signed effect amounts, knockout duration if present and any detail. Injury is shown when injury state exists, including `No MxHP lost yet` for zero lost MxHP and the Town/camp recovery hint. `No persistent modifiers.` appears only when the provider supplies no modifiers. Unsupported affixes are never presented as active; the domain projection owns this interpretation.


### `Party` character provider and Move projection

Character availability requires configured class/Rodeo data and a calculator, independent of inventory availability or management permission:

```gdscript
signal partyChanged(memberKey: String) # Empty key means whole-party/formation change.
func isCharacterDataAvailable() -> bool
func getCharacterJournalSnapshot() -> Dictionary
func toggleActorAtFormationPosition(memberKey: String, column: int) -> Dictionary
func activateMove(memberKey: String, moveId: String) -> Dictionary
func deactivateMove(memberKey: String, moveId: String) -> Dictionary
func getMoveLoadoutSnapshot(memberKey: String) -> Dictionary
```

The snapshot is a deep copy in authoritative party order:

```gdscript
{
    "level": int,
    "formation": [null | String, null | String, null | String, null | String],
    "managementAllowed": bool,
    "members": [{
        "key": String,
        "actorName": String,
        "characterClass": String,
        "downed": bool,
        "hp": int,
        "mxHp": int,
        "shootoutColumn": int,  # 1-4 when occupied, 0 when benched
        "statRows": Array,      # projectCharacter rows with contributions
        "modifiers": Array,     # persistent modifiers
        "rodeo": null | { "key", "available", "name", "description" },
        "moveLoadout": { "success": bool, "available": Array, "used": int,
                         "cap": int, "managementAllowed": bool },
    }],
}
```

Move entries carry `name`, `origin` (`direct`/`class`/`equipment`), `slot`, `active`, `offensive`, `description`, `category`, valid integer `actorUser` columns and optional `icon` override. Invalid presentation fields fall back per field without invalidating stat/active selection data. A missing/failed loadout projection renders its own unavailable state.

The tab normalizes `formation` as exactly four null/member-key entries, rejects duplicate/unknown keys or member `shootoutColumn` inconsistent with the formation, and fails the whole top-level snapshot closed on malformed formation data. Member snapshots are validated independently so malformed siblings are warned/skipped while valid siblings remain.

Formation mutations validate member/column/management policy, modify a candidate copy, normalize canonically (preserve valid occupied columns; fill vacancies with first available canonical roster member), commit atomically and emit exactly one `partyChanged("")`. No-op/rejected calls return a stable reason without mutation or emission. The `partyChanged` signal is the tab's only live refresh source; it connects only while active, and snapshot reads/selection/scroll never mutate domain state or consume RNG.

### Move loadout rules

`CombatLoadoutProjector` resolves direct/innate, class and equipment grants. `Party` commands enforce the four-Move cap, availability, management policy and that at least one offensive Move remains active. Swaps that would remove an active grant are refused atomically with existing inventory/equipment commands. The Shootout consumes the same resolved active list.


### Refresh, focus and restoration

`refreshTab()` captures selected member, stat/detail scroll offsets and the focused region; clears normalized caches; resolves/connects the provider; validates the snapshot; reconciles selection; rebuilds member/Move/stat cells and renders identity/details; then restores scroll and focus deferred. It never manually refreshes after a successful command because `partyChanged` owns that refresh.

- `getFocusTarget()` returns the selected member button (or first valid button, null for unavailable/empty).
- Member right enters formation Position1; member down enters `StatsScroll`.
- Formation buttons cycle left/right, with Position1 left returning to the inspected member, up returning to the inspected member and down entering the first actionable Move (or Details).
- Stats left returns to the member and right reaches `DetailScroll`; Details left returns to Stats.
- Move buttons keep normal grid navigation, with up returning to formation and down reaching Details.
- The shell wires content-up back to the tab bar; `ui_cancel` backs out to shell chrome before closing.

Focus restoration covers member, formation slot, named Move, Stats and Details. If a focused formation/Move target becomes disabled/unavailable, focus falls back safely; member focus in refresh never implicitly changes inspection.

### Empty, unavailable and malformed states

- Missing provider/methods, unavailable provider, malformed snapshot/formation, or nonempty members with no valid entries: hide content and show **Character data unavailable** with the Character sprite.
- Valid empty `members`: show **No party members**.
- Some malformed members: warn with index, skip them, preserve valid siblings, never retain stale selected details.
- Missing portrait/stat/Move art: shared placeholder/fallback while retaining valid data.
- No Rodeo, unknown Rodeo, no modifiers, empty grant list and missing Move projection have distinct inline states without collapsing the sheet.
- `-1`/invalid stat values stay unavailable (`—`), never zero; missing class belt space is not unlimited. Canonical empty gear shows legitimate empty weapon family/zero damage and matching Base/Effective.

## Files and tests

- `Globals/Party.gd` — character/formation/Move provider, commands, snapshots and notifications.
- `Globals/CharacterStatCalculator.gd` — fixed catalog, contribution/modifier provenance and Base/Effective parity.
- `UI/Journal/Tabs/CharacterTab.tscn` / `.gd` — implementation.
- `UI/Journal/PartyMemberArt.gd`, `CharacterStatArt.gd`, `MoveArt.gd` — shared art resolution/fallbacks.
- `Tests/TestCharacterSheet.gd` — calculator catalog, provenance parity/order, resistance units, weapon sources, art mapping and provider snapshot/notification tests.
- `Tests/TestCharacterTab.*` — fake-provider rendering/state, complete icon grid/tooltips, formation commands/no-side-effects, Move icon/outline/feedback, management policy, focus/scroll restoration, long-content layout and 18-cell/no-horizontal-scroll assertions.
- `Tests/TestJournal.*` — real shell focus handoff, real Party Character refresh, real formation command integration and stat/Move integration.
- `Tests/TestMoveGrantFlow.*` — real Journal Move activation reaching the real Shootout and tooltip metadata projection.
- `Tests/TestPartyLineup.gd` — domain formation normalization, signals, archived membership, persistence.
- `Tests/TestEncounters.gd`, `Tests/TestEncounterFlow.*`, `Tests/TestPrologueFlow.*` — Party encounter projection, custom-column launch and two-member tutorial exception.

