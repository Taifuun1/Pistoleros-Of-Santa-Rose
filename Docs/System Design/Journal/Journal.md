# Journal system

The Journal is the game's central information and management interface: Overworld map, quests, character stats, inventory/equipment, and settings in one tabbed shell.

This is a high-level design overview. Each tab is a separate feature with its own implementation and detailed design. **Status: shell, Overworld Map, Quests, Inventory, Character and Settings are implemented; Character's automated integration and full-suite verification pass, with only its manual 640×360 visual/controller review pending.**

## Goals

- Give the player one consistent place to find journey information and manage the party.
- Keep tab content independent: a tab can be implemented, tested, or disabled without rewriting the others.
- Present live authoritative game state rather than maintaining Journal-specific copies of quests, items, stats, or player position.
- Use the existing pixel-art UI language and `Assets/UI/UI.tres`, at the project's 640×360 reference viewport.
- Support mouse and keyboard/controller navigation from the start rather than making each tab mouse-only.

## Current state and dependencies

- The Journal shell, `TOGGLE_JOURNAL` action, lazy tab framework and shared modal/pause coordinator are implemented (`UI/Journal/`, the `JournalLayer` in `Nodes/Scene Manager/`, `Globals/ModalPauseCoordinator.gd`, `Tests/TestJournal.gd`). The shell's keyboard/controller focus handoff is implemented too: the tab bar moves down into a tab's exposed focus target (the Map tab's map clip or the Inventory tab's member selector), and `ui_cancel` backs out to the tab bar before closing. The Map tab renders the generated Overworld map, the Quests tab renders its read-only master/detail view, the Inventory tab manages the live party inventory/equipment, the Character tab renders its read-only sheet, and Settings hosts the shared Music volume/Fullscreen Apply/Revert controls plus a confirmed return-to-main-menu action.
- `Globals/Party.gd` owns party members, persistent HP/injuries, money, the shared capacity-limited inventory, canonical seven-slot equipment, atomic equip swaps, and shared effective-stat previews (`Globals/InventoryRules.gd`, `Globals/CharacterStatCalculator.gd`, `Tests/TestInventory.gd`, `Tests/TestEquipmentStats.gd`, `Tests/TestShootoutLoot.gd`). `UI/Journal/Tabs/InventoryTab.*` consumes that provider through `UI/Journal/ItemSlotButton.*` and `Nodes/Item Stats/ItemStats.tscn`, covered by `Tests/TestInventoryTab.*`. The command surface is `addItem(s)`/`dropItem()`/`equipItem()`/`applyLoot()`/`getEquipmentPreview()` plus the Location-vendor transactions `completePurchase()`/`completeSale()`/`transferGearOut()`/`transferGearIn()`/`consumeItem()` and the `moneyChanged` notification, all returning a stable reason code on failure; `SceneManager._syncInventoryPolicy()` publishes whether the current scene may mutate (Overworld and normal Locations yes, Shootouts and transitions no). The vendor domain/storage layer is `Globals/Vendors.gd` (deterministic stock, shared Bank, save snapshots), covered by `Tests/TestVendors.gd`/`TestVendorStock.gd`.
- The Inventory tab is fully implemented for the first iteration (patch 5 of [Inventory & Equipment](Inventory%20and%20Equipment.md)): shared rich-text controls, nine-patch item card with whole-scale sprite fitting, icon member/slot buttons, one-row equipment grid, quantity-confirmed dropping, and a scene-owned Shootout result panel that holds `shootoutEnded` until overflow is acknowledged. Opening and closing the Journal performs no RNG rolls, id allocation, item generation or state writes (`Tests/TestJournal.gd::testInventoryNoSideEffects`). Unsupported affix mechanics remain combat gaps (see that doc's "Remaining combat gaps").
- The Character tab is implemented (patch 2 of [Character](Character.md)): `CharacterStatCalculator.projectCharacter()` supplies the ordered Base/Effective catalog and persistent modifier projection, `Party` exposes deep-copied snapshots plus `partyChanged` notifications independently of inventory availability, and `UI/Journal/Tabs/CharacterTab.*` renders the read-only sheet through the shared `UI/Journal/PartyMemberArt.gd` portrait lookup (`Tests/TestCharacterSheet.gd`, `Tests/TestCharacterTab.*`).
- `Globals/Quests.gd` owns validated quest definitions/catalog and authoritative runtime state, projections and current-marker APIs (`Data/Quests/`, `Tests/TestQuests.gd`). The Quests tab reads it through an injectable provider, the shell forwards `showOnMapRequested` requests to MapTab's exact quest/objective marker path, and Pistoleros Regroup progresses through end-of-cutscene shots plus the Littlehill Grove Shootout trigger (`Tests/TestQuestsTab.gd`, `Tests/TestJournal.gd`, `Tests/TestOverworldMapTab.gd`, `Tests/TestQuestTriggers.gd`). `Globals/Locations.gd::currentQuest` remains a string used for scene selection.
- Settings is implemented through the shared `UI/Settings/SettingsControls` scene, used by both the Journal Settings tab and the Main Menu Settings overlay. It provides Music volume, Fullscreen, Apply/Revert and the confirmed return-to-main-menu action. Controls preview immediately without persistence; Apply commits atomically through `Globals/UserSettings.gd`; Revert or leaving the surface restores the last applied values. Save-slot management lives in the Main Menu Saves overlay.
- Existing popup scenes establish reusable UI conventions (`PanelContainer`, `ScrollContainer`, shared theme, close button), while `SceneManager` provides a persistent root above changing gameplay scenes.
- `Docs/Map Outline.aseprite` is a visual reference, not a runtime map or authoritative source of world geometry.

The Journal shell must not wait for every underlying feature. Tabs can show an intentional empty/unavailable state while their systems are built, but placeholder data must not be presented as live state.

## User experience

- Toggle the Journal with a dedicated `TOGGLE_JOURNAL` action (suggested default: `J`). `ui_cancel` backs out of a tab's focused content to the tab bar, backs out of a tab's current secondary panel, and closes the Journal only from shell chrome.
- Keyboard/controller focus handoff: a tab may expose `getFocusTarget()`; the shell points the tab bar's down focus neighbour at it and the target's up neighbour back at the tab bar. Tabs without one keep the default traversal. The Map tab exposes its map clip, so D-pad down enters map panning and `ui_cancel` returns to tab switching.
- The Journal opens as a modal overlay without replacing the current gameplay scene or triggering Scene Manager loading/fades.
- The first version pauses single-player gameplay while open. Opening/closing must be idempotent and must not unpause a game that was already paused for another reason.
- Do not open during Scene Manager transitions. Initially allow it in the Overworld and normal Locations; Cutscene, Shootout, minigame, and main-menu availability should be an explicit per-scene policy, not an accidental side effect.
- Remember the selected tab for the current application session. On open, refresh its content; on tab change, refresh only the newly visible tab.
- Close restores input/focus to the underlying scene. Journal controls consume their input so the same key/click cannot also move, interact, or select a combat target.
- Destructive actions such as dropping items, overwriting saves, or resetting settings require confirmation. Unsaved settings behavior belongs to the Settings design, not an ad hoc close handler in the shell.

## Scene and code architecture

`SceneManager` should own a persistent `JournalLayer` (`CanvasLayer`) below its transition layer. The Journal scene is instantiated once and hidden, so scene switches do not destroy its tab state.

```text
SceneManager (input/toggle policy)
├── CurrentScene                         # pausable gameplay
├── JournalLayer (CanvasLayer)
│   └── Journal (Control, process always while open)
│       ├── Dim/InputBlocker
│       └── PanelContainer
│           └── VBoxContainer
│               ├── Header (icon-only TabBar / CloseButton)
│               └── TabContentHost
└── TransitionLayer                      # remains above Journal
```

Use a `TabBar` plus one content host rather than relying on `TabContainer`'s built-in child visibility if tabs need lazy instantiation. The strip is icon-only — no tab text — with tab names in tooltips; `UI/Journal/TabSprite.tscn` is the reusable icon-only sprite node, and tab empty states identify their tab with that same sprite. `Journal.gd` owns tab registration, selection, modal input, and lifecycle. Each tab is a separate `Control` scene with a small contract:

```gdscript
func refreshTab() -> void       # Re-read authoritative state; no arguments tied to Journal internals.
func setTabActive(active: bool) # Start/stop listeners, markers, or animations.
func canCloseTab() -> bool      # Optional guard for a modal sub-flow; normally true.
```

Instantiate a tab on first selection and cache it thereafter. Only the active tab subscribes to live update signals or performs periodic work. Tabs must not find each other through node paths; cross-feature actions go through typed/data-level APIs or Journal-level navigation requests.

Pause ownership needs a small shared modal/pause coordinator rather than every popup independently toggling `get_tree().paused`. If `SceneManager` handles Journal input while paused, its processing mode must remain active while `CurrentScene` is explicitly pausable; do not accidentally make all gameplay children process always through inheritance. The Journal also holds the shared `MusicPlayer` while open: active audio streams pause and the tail-before-end timer is frozen, so music cannot start or switch during the Journal; closing resumes the same playback position.

## Tabs

| Tab | Responsibility | Dependencies / detailed design |
| --- | --- | --- |
| **Map** | Generated Overworld map, player marker, Location POIs, current quest key-point markers; pan/zoom and marker inspection | [Overworld Map](Overworld%20Map.md); Overworld position provider; quest map-marker API |
| **Quests** | Active/current and completed quests, progress history, what happened, and the next objective | [Quests tab](Quests.md); real quest definitions/state and progress events; current quest targets shared with Map |
| **Character** | Select a party member and inspect the full combat stat catalog, base/effective values, HP/injuries, class, Rodeo, and relevant persistent modifiers | [Character tab](Character.md); `Party`; shared stat/equipment calculation so values match Shootout setup |
| **Inventory & Equipment** | Shared limited inventory, stacking/unstackable items, supplies/loot/equipment, dropping, character selection, one-click valid-slot equipment swaps, stat comparison | [Inventory & Equipment tab](Inventory%20and%20Equipment.md); `Party.inventory`; item instance model; equipment/slot and inventory command APIs |
| **Settings** | Audio/video, gameplay options, input/accessibility as needed, and save management | Persistent settings service; save service; apply/revert and confirmation flows |

The tab designs own their detailed layouts and sprites. The Journal overview only reserves consistent header, tab navigation, scrolling, tooltips, confirmation, empty-state, and controller-focus behavior.

## Character tab

**Status: high-level design approved; implementation pending.** The planned implementation replaces the intentional unavailable state with a read-only character sheet. Its code-level provider, scene, and testing contracts are defined in the [Character tab design](Character.md).

### First-iteration scope

- Select any current party member through the same icon-button convention as Inventory. Preserve selection by stable member key across refreshes while that member remains present; otherwise choose the first valid member. Character and Inventory selections are independent.
- Show a static character icon, name, class, shared party level, current/effective HP, and downed state. Do not render a model in this iteration; optional model presentation is a future enhancement.
- Show the **full combat stat catalog** in grouped, scrollable Base/Effective rows: MxHP; Six Shootin', High Tailin', and Taffyin'; Lead by weapon family; Explosive by damage type; Lasso; Style and Sand; bleed and poison resistances; weapon family/damage; and belt space.
- Show the current Rodeo's name and full authored description. Exact level-scaled numbers are deferred until a shared Rodeo projection/formatter can supply them without duplicating combat scaling logic.
- Explain persistent conditions and modifier sources: journey injury and its MxHP penalty, knockout debuffs and remaining Shootouts, relevant class contributions, and supported equipped-item modifiers. Equipment management remains in Inventory.
- Keep the tab read-only. Active Move/belt-loadout inspection or editing, healing, equipment actions, shared cross-tab member selection, and a **Manage equipment** shortcut are outside this iteration.

### Layout and interaction

Use the existing 560×280 Journal panel and shared rich-text controls. A horizontal member selector and compact identity header sit above two scrolling areas: the full stat table and the Rodeo/conditions/modifiers details. Stat names and both values remain visible without horizontal scrolling; long descriptions and modifier lists scroll vertically rather than shrink the font.

```text
[Walker] [Member...]                         Party level 1
[Icon] Walker Langley — Gunslinger          HP 12 / 12  [Downed?]
┌ Stats: Base | Effective ────────┐ ┌ Rodeo ───────────────────┐
│ Core / Offense / Defense        │ │ Name + full description  │
│ Resistances / Weapon / Belt     │ │ Injuries and knockouts   │
│ (vertical scroll)               │ │ Class and gear modifiers │
└─────────────────────────────────┘ └──────────────────────────┘
```

`getFocusTarget()` returns the selected member button. Member buttons and both ScrollContainers support mouse and keyboard/controller navigation; `ui_cancel` follows the shell's existing content-to-tab-bar behavior. Tooltips can supplement stat explanations, but required values, Rodeo text, conditions, and modifier details cannot be hover-only. There are no secondary panels or close guards.

### Data semantics and lifecycle

`Party` remains authoritative and supplies a dedicated, deep-copied character-sheet projection through an injectable provider. Character data availability is independent of inventory/item-catalog validity. The UI does not read `Party.party`, class/Rodeo registries, Inventory tabs, or live Shootout actors directly.

**Base** is the member's stored unequipped, un-debuffed value, with class belt space and any legacy unequipped weapon handled explicitly. **Effective** is the persistent fight-start projection returned by the same `CharacterStatCalculator` path as `Party.getFightData()`: supported equipment, journey injuries, knockout debuffs, and belt bonuses are included. Current HP is displayed separately. Conditional Rodeo bonuses, transient combat effects, class-only attack additions such as `explosiveBase`, and live in-fight HP are not silently folded into these cells; applicable class contributions appear as modifiers instead. Unsupported item affixes must not be presented as active stat modifiers.

The provider emits a party/character change notification after committed equipment, HP/injury, knockout, Rodeo, class, level, or membership changes. Only the active tab listens; activation always re-reads the snapshot, and hidden tabs do no polling. Opening, selecting, scrolling, and closing the tab perform no gameplay mutation, RNG, id allocation, or calculation write-back.

A valid empty party shows **No party members**. A missing/unreadable provider or wholly invalid snapshot shows **Character data unavailable**. Preserve valid members when siblings are malformed, use the existing placeholder portrait for missing art, and withhold only affected fields for missing class/Rodeo definitions rather than fabricating zeroes or sample data. Distinguish no Rodeo, no injuries, and no persistent modifiers from unavailable data.

Acceptance requires full stat/modifier parity with the shared projection, selection/focus/scroll preservation, no stale data after domain changes, no hidden-tab work or duplicate connections, and manual mouse/keyboard/controller review at 640×360 with long content.

## State and cross-tab contracts

- **Read authoritative state.** `Party`, future quest/settings/save services, and the Overworld position provider remain owners. The Journal does not copy their mutable state into tab-specific save data.
- **Mutate through commands.** Equipment, dropping, settings, and save operations call domain APIs and refresh from the result. Buttons must not directly edit nested Dictionaries in several places.
- **One quest-target source.** The Quests tab and Map consume the same current objective data. Map markers resolve only stable key-point/Location ids; they do not infer targets from quest text or `Locations.currentQuest`.
- **Map navigation request.** Selecting “Show on map” asks `Journal.gd` to select Map and pass a request containing quest/objective identity and a target id, as defined in the [Quests tab design](Quests.md). It does not make the Quests tab instantiate or manipulate map nodes.
- **Refresh only while visible.** Domain signals may mark a cached tab dirty while hidden; reload it on next activation rather than rebuilding every tab on every state change.
- **No hidden gameplay.** Opening the Journal cannot advance quests, generate loot, change encounter RNG, move actors, or consume supplies.

## Visual and asset direction

Use the shared 12px UI font/theme, parchment/panel styling, short labels, tooltips, and keyboard/controller focus indicators. Scrolling is required for long quest text, stats, inventory, and settings; avoid shrinking text to fit.

Expected asset groups:

- Journal frame/background and tab icons: Map, Quests, Character, Inventory/Equipment, Settings.
- Map base generated from chunk data; separate Location, player, and current-quest icons.
- Quest state/current objective icons.
- Character portraits/icons and stat icons. Character uses a static icon in the first iteration; rendered-model presentation is a follow-up.
- Item/equipment slot, stack, selected-character, and comparison indicators.
- Standard focused/hover/disabled/confirm states and any settings/save icons.

Asset layout should be validated at 640×360 with integer viewport scaling. Long text and icon hit areas must remain usable without relying on hover alone.

## Files and implementation order

**Shell (create):**

- `UI/Journal/Journal.tscn` and `Journal.gd`.
- `UI/Journal/Tabs/` for independent tab scenes/scripts.
- `Tests/TestJournal.gd` for shell lifecycle, tab navigation, and input/pause behavior with fake tab/domain providers.

**Integration (modify):**

- `Nodes/Scene Manager/SceneManager.tscn` and `.gd` for the persistent Journal layer and open/close policy.
- `project.godot` for `TOGGLE_JOURNAL` and any explicit map/navigation actions.
- Domain globals only to expose their proper state/commands, not to implement Journal UI.

Suggested order:

1. Shell, modal/pause coordination, input/focus, lazy tabs, and empty states.
2. [Overworld Map](Overworld%20Map.md), including generated base data and player/POI markers; quest markers follow the quest API.
3. [Quests](Quests.md), with shared objective/map-target contracts.
4. [Character](Character.md), with the full base/effective combat stat catalog using the same effective-stat calculations as combat.
5. Inventory and equipment, after their capacity/item/slot rules are specified.
6. Settings and save management, reusing applicable settings UI in the main menu.

## Testing and acceptance

- Toggle/open/close repeatedly and across scene changes without duplicate instances, signal connections, focus loss, or input leaking to gameplay.
- Pause is restored to its previous state; blocked scenes/transitions cannot open the Journal.
- Lazy tabs instantiate once, hidden tabs do no periodic work, and stale tabs refresh on activation.
- All tabs work at 640×360 with long content, scrolling, keyboard/controller focus, and empty/unavailable data.
- Domain mutations go through commands and failed/cancelled actions leave state unchanged.
- Quest “Show on map” selects the same target marker; Map and Quests never disagree about current objectives.
- Each detailed tab doc adds its own data, generation, and interaction tests.

## Open decisions

- Exact scenes beyond Overworld/Locations that permit Journal access, especially Shootouts and minigames.
    - Settings menu must be available everywhere
    - If it's decided that equipment can only be managed in Towns, then Journal can be fully accessed in Shootouts, since equipment can't be changed mid-fight
- Controller glyph/focus conventions and whether tab shortcuts should be global or remappable. The shell's content-focus handoff is decided (tab bar ↔ `getFocusTarget()`, `ui_cancel` backs out); glyph art and global/remappable tab shortcuts remain open.
- Settings policy: shared controls preview live, Apply commits/persists atomically, and Revert/Back restores the last applied values. The Journal Settings tab and Main Menu Settings overlay share this behavior; save management lives in the Main Menu Saves overlay.
- Final tab order and art direction; these do not block the shell or Map implementation.
    - Tab order should be: Map, Inventory, Quests, Character, Settings
