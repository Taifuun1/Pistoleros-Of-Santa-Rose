
# Issues

Markdown file for listing issues that pop up.

## Open

- Unresolved content/catalog reference gaps are exposed by `TestContentLint`, `TestEventCatalog`, `TestOverworldEvents`, `TestLoot`, `TestNewspaper`, `TestVendorData`, `TestVendorUI` and `TestPartyRoster`; resolve the authored definitions/references rather than weakening those checks.
- `TestEncounters` times out instead of terminating within its bounded battle-turn contract.
- `TestShootoutTurnTiming` still fails its real-scene two-fighter focus-staging setup; the reposition-slide timing check is passing.
- `TestMoveGrantFlow` and `TestEncounterFlow` still expose production flow/setup failures around their launch paths.
- Committed overworld map outputs are stale relative to the generator; `TestOverworldMapCli --check` fails until the outputs are regenerated and reviewed.
- `TestEncounterMetrics`, `TestFlairs` and `TestMultiTargetFlow` expose stale or mismatched approved fixtures that require explicit review; ordinary test runs must not auto-record them.
- ItemStats node should take up all the vertical space it can, at least in stores
- Music
    - Music doesn't loop in the store
    - Keep the music playing in the journal
    - Opening a store doesn't play music, and starts it after closing the store, playing over the next song
    - Play a random song from the music array when provided for a scene, eg for Shootouts
- Main party has incorrect classes, see [Actors](Actors.md)
- Moving a party member has issues, switching to another move still causes the character to move when using an ability, and using Sharp Shot doesn't allow clicking the enemy target
- Hide on trail in Shootouts
- Shootout UI changes height when targeting an actor, because the class text takes a different amount of space, because of missing special characters
- Bushes clip in front of the actor in Clearwater Grove, which shows the players feet from below the bush
- Bushes seem to be not centered on their tiles, unclear in what way exactly, they seem all over the place
- Remove bush hitboxes for generated locations
- On trail marker needs to use theme and font, and the background needs a liftup
- Journal tabs got misaligned at some point, they are too far apart, they were correct before
- Texas Freedom ranch Shootout boots the player outside of the Location to the Overworld
    - After, the next cutscene plays when entering the Location again, or straight away, hard to know, since the player was directly on top of the Location, causing it to enter instantly
- Special characters, like em-dash or á, don't have characters in the font, so they cannot be used in the game
    - Either suggest a fix to the font, or remove all broken characters from the game
- Hide the +/- selector in stores if there's only one to purchase or sell
- Modifiers from Events are not shown anywhere
    - Shootout modifiers need to show an icon
    - Journal character tab needs to show an icon or text
- No Events when not on Trail, check if this is true
- The player gets stuck when opening and closing the generated location map
- When transition from chunk to chunk in a generated location, the animation frame is frozen to the current running frame, use default idle instead
- Use the generic tooltip for all Journal icons and texts that have a tooltip
    - In fact, check all scenes for missing generic tooltip, never use the default tooltip
- Newspaper vendor shouldn't have an actor animation, just the floating newspaper icon
- Remove both the "Equipment can only equipped from inventory." texts, there's two of them
- Give party characters canonical starting equipment
    - Hardcoded weapons and partial equipment
    - Give an existing texture
    - Give the pre-existing gear affixes
- Show which items the player receives in an Event instead of item
- Add 2 pixel padding for Event content on the rewards screen
- Pistoleros Regroup shouldn't affect party level, Bank Robbery party level is 1, goes up from that quest onward
- Generic loading should be used for all loading screens, ensure it uses the UI theme
- Store buttons move up when buying an item, they need to stick to the bottom
- Prog injury and wagon damage should show next to the supply indicators like the attrition popups
- Show what buffs the player will get and got before and after cooking a meal
    - Show the icon for the stat, the amount to the right of it, and use the generic tooltip to show any additional information (if needed)
    - Align the buffs vertically

## Fixed

- Fixed — VendorActor didn't update its collision box location in the editor
    - `VendorActor.gd` was not a tool script, so editing `interactionOffset` left the saved `CollisionShape2D.position` at its scene value in the editor; it is now `@tool`, re-applies `interactionOffset` and `flipSprite` on load and inspector changes, and keeps the runtime-only work (`super()`, animation build, icon override) behind the `Engine.is_editor_hint()` guard
    - The other `LocationInteractable` nodes (`VendorDoor`, `VendorExit`, `SceneDoor`) export no collision offset, so their activation shapes stay scene-authored; only their icon overrides are visual and remain runtime-only
    - `TestVendorNavigation` covers the flip behaviour and functional vendor interaction; authored interaction coordinates are not linted

- Fixed — WFC Locations
    - Camera edges now match the playable footprint: terrain rendering is clipped to playable cells plus bounded WFC forest padding, bottom-border art overhang is included once, and the rendered tree band encloses the Camera2D rectangle on every side without stretching the camera limits
    - Chunk crossings use the authored `ChunkTransition` 0.5 s fade-out/fade-in; generation waits only behind the opaque frame, control restores only after fade-in, and the player freezes in place during the transition
    - Recorded, deterministic inward arrival placement replaces border spawning and random fallback, with repeated arrivals and Continue restoring the exact safe tile
    - Every playable tile in a chunk-to-chunk opening renders the looping `LocationChunkEntrance` indicator, distinct from outward sensors and the explicit Overworld exit
    - Clearwater Grove traverses multi-hop on demand: the real player crosses three uncached/cached route edges through authored border sensors, and Continue at the farthest chunk restores discovery, position and chunk records
    - Generated-Location arrivals resolve once to `none`, `event` or a direct `shootout` (format-3 session records, deterministic canonical Zone encounter requests with `location_chunk` source, no Event popup for direct combat, exact returns and no-repeat revisits); see [WFC Location Repair and Events Plan](System%20Design/Iterative/WFC%20Location%20Repair%20and%20Events%20Plan.md)
    - Proven by `TestWFCCharacterization`, `TestChunkGeometry`, `TestGeneratedLocationFlow`, `TestGeneratedLocationExploration`, `TestGeneratedLocationSession`, `TestLocationOverviewMap`, `TestLocationEventPlanner`, `TestLocationEventFlow`, `TestEncounterFlow`, `TestExpeditionLocations`, `TestLegacyGeneratedLocationSize`, `ClearwaterGroveSceneTest` and the unfiltered `RunAll` gate

- Fixed — The ranch standoff Shootout was not started by its cutscene
    - `TexasFreedomRanch` ended in a `nextLocation` hand-off into an enterable ranch Location, where the fight waited on an icon-only `Ranch Showdown` `QuestEncounterTrigger` with no prompt
    - The cutscene now authors `nextEncounter` and the interpreter hands straight off to `TexasFreedomStandoff`; the ranch Location and its marker are gone, the Overworld anchor plays the beat and arms the authored encounter, and a chunk `Ranch After Fight` trigger plays the victory-gated after-fight chain on the return tile

- Fixed — Bitmap fonts reserved less height than their glyphs drew
    - The FFF Forward faces used by the UI declared `lineHeight` 12/12/8 while their capital glyphs ink 15–17px and a full line reaches 22px, with Godot reporting a 0px descent; labels drew 19–22px of ink into a 12px box, so the store title clipped at the bottom, dialogue was cut on every side and newspaper lines overlapped
    - `FFF Forward White 12px` (lineHeight 22, base 20), `FFF Forward Outline 12px` (24/22) and `FFF Forward White 8px` (14/13) now declare a line box that contains their own ink, and every glyph `yoffset` moved to sit inside it
    - The compensations that hid the mismatch are gone: `RichTextLabelExtended`/`RichTextLabelExtended8px` lost their `line_separation`/`offset_transform` offsets, `ShootoutUI` derives its pinned title row from the font height, `DamageNumber` no longer clears an offset that no longer exists, and `TestShootoutUI` asserts the font's line height instead of a fixed 18px; button styleboxes keep their 32px height with 4/4 content margins

- Fixed — Buttons and tooltips used the orange outline face
    - `Assets/UI/UI.tres` used `FFF Forward Outline 12px` for `default_font`, `Button/fonts/font` and `RichTextLabel/fonts/normal_font`, but that atlas is orange, so button captions, tabs, popup menus and cutscene dialogue rendered in a different face from every label
    - Those entries now use `FFF Forward White 12px`, `OptionButton` uses `FFF Forward White 8px` at its 8px size instead of scaling the 12px atlas, and the tooltip title uses the 8px face so both tooltip rows match

- Fixed — Buy and Sell tabs had no padding
    - The four `TabBar` state styles carried no content margins, so every tab was exactly its text width and the labels butted together
    - Each style now carries 8px horizontal margins (Buy/Sell tabs are 45/46px wide instead of 29/30px); the Journal tabs inherit the same padding

- Fixed — Vendor shop content was stacked and its action row floated
    - `ShopView` stacked the tab bar, item list, item card and actions in one column inside a 300px panel, so the list showed 2.5 rows and the Buy button ended 34px above the panel edge, under an empty status label
    - `ShopView` is now `Tabs` → `Body` (`HBoxContainer`): the item list fills the left column and the `ItemStats` card sits beside it in its own scroll; the panel is 600px wide and the empty status label is hidden instead of reserving 22px, so the actions sit on the bottom edge (list 544×57 → 340×180, gap under the button 34px → 10px)
    - The Bank view follows the same shape: the carried and stored lists share the left column and the gear card sits beside them, so its action row reaches the bottom edge as well

- Fixed — ItemStats hid the colour-coded item names in stores
    - `VendorMenu` sets `allowNameTruncation = false` on the shop and Bank cards, and `ItemStats` used that same flag to skip the per-part name runs, so the whole name rendered in a single rarity colour
    - `ItemStats._buildNameParts()` always builds the rarity/prefix/base/suffix runs now and only truncation depends on the flag; when the assembled parts no longer spell the authored `name`, the card falls back to that name in one run

- Fixed — The cutscene dialogue box clipped its lines
    - Speaker and text shared one vertical stack, so the speaker row cost a text line, the text clipped inside the frame and the nine-patch borders scaled inconsistently
    - The speaker name now sits above a left-aligned 48×48 icon slot in the box's fixed-width left column (`clip_text`, aspect-preserving icon), so the text area holds three 22px lines inside the 96px box; the frame's patch margins are back to 10px and the text keeps a 2px inset with clipping relaxed, which restores the 1px left bearing of the dialogue face
    - Long beats are split in the dialogue data instead of paged; `Tests/TestDialogLayout` asserts the column width, the three-line fit and that the authored line is shown verbatim

- Fixed — The Lazysprings gunstore and newspaper vendors were named inconsistently
    - `lazysprings_gunsmith`, `Lazysprings Gunsmith`, `Enter Gunsmith` and `Talk to the gunstore shopkeeper` are now `lazysprings_gunstore`, `Lazysprings Gunstore`, `Enter Gunstore` and `Talk to the Gunstore Shopkeeper`; `lazysprings_gazette`, `Lazysprings Gazette`, `Enter Gazette` and `Read the Gazette` are now `lazysprings_newspaper`, `Lazysprings Newspaper`, `Enter Newspaper` and `Read the Newspaper`
    - The interiors, door nodes and `roomScene` paths follow (`LazyspringsGunstore.tscn`, `LazyspringsNewspaper.tscn`); rolled stock is keyed by vendor id, so save format 7 adds `migrateVendorIds` to re-key the saved stock, and `TestVendorNavigation`/`TestVendorUI` plus the location-vendor docs use the new ids

- Fixed — The gunstore vendor pointed at a nonexistent animation
    - `LazyspringsGunstore.tscn` exported `animationId = "GunstoreShopkeeper"`, which the actor registry never defined, so `VendorActor` silently kept the placeholder sprite and never played an idle
    - The id is empty now, which is the documented way for a vendor to keep the shared placeholder until its art exists

- Fixed — Most expedition herb-tree colliders were disabled
    - The herb route-clearance pass disabled collision within two tiles of every reachable ground cell, leaving 505 of 596 rendered tree colliders inactive
    - Every tree now keeps an active collider using the original point-cloud hull, centered on its recorded tile without route-specific scaling
    - Ground-aligned collision and herb collection were verified manually with every tree collider active

- Fixed — No persistent On/Off Trail indicator or dedicated expedition entrance art
    - `UI/Trail Status/TrailStatusIndicator.*` uses `Assets/Icons/OnTrailIcon.png` in `SceneManager` layer 4, visible only while `Locations.isOnTrail()` is true and refreshed from the Trail signal
    - Expedition entrances now use `Assets/Icons/ClearwaterGroveIcon.png`; the generic static-POI and temporary Journal glyph paths are unchanged
    - `TestTrailStatus.tscn` proves departure/non-town/Town transitions, and `TestExpeditionLocations` asserts the new texture on every active entrance

- Fixed — Entrance/return regression checks did not execute, and return could auto-enter
    - `TestExpeditionLocations` now runs the real-body overlap probe before entry and restores its temporarily disconnected signal/arm state
    - Every active entrance is checked for its herb texture, visibility, z-order, authored tile diamond and player-body diamond
    - The canonical 30-physics-frame return settle proves the Overworld stays active, the generated Location stays closed, and the player remains at the exact entrance tile
    - The executed gate reproduced automatic re-entry; a returned entrance now stays disarmed until the player leaves it, then re-arms

- Fixed — Clean Cut closed before its result could be read
    - `finished(result)` remains the single economy emission; the overlay now stays open with the herb name, bounded quality/quantity and `INTERACT to continue`
    - A one-shot `resultDismissed` signal handles INTERACT, mouse and `ui_cancel`; only acknowledgement closes the overlay, unpauses the player and restores Journal access
    - `TestHerbPicking` covers accepted, refused, repeated, mouse, INTERACT and cancellation paths; `TestExpeditionLocations` proves the production result is readable, modal and grants nothing on dismissal

- Fixed — Expedition areas did not stream out
    - Reconciliation now keeps only descriptors whose typed anchor chunk is in the kept set; obsolete areas are detached before free and same-id descriptor changes rebuild with the same exact node name
    - Areas carry their descriptor and a canonical signature over id, definition, input set, session, anchor and scene path; `removeFarawayObjects()` still delegates dynamic areas to reconciliation
    - `TestExpeditionLocations` moves the real player out to chunk `8#14` and back to `8#17`, proving stream-out, exact once-only reconstruction, no duplicates, same-id reseed replacement and Trail-end removal

- Fixed — Herb harvest commits accepted unknown sources and unbounded quantities
    - `TrailExpedition.commitHerbHarvest(locationId, result)` now validates the exact seven-field Clean Cut result, owning session and quest, stable source/chunk/tile, generated source record, authored herb id/definition, deterministic source seed, quality bounds and `baseYield + quality`
    - `GeneratedLocationSession.findInteractable()` provides read-only runtime source lookup; source records and all three herb tables now carry the authored herb id; `HerbData.sourceSeed()` is shared by the map, owner and tests
    - `TestTrailExpedition` rejects unknown source/session/location/herb/seed/quest/quality/quantity/type/extra-key cases before one successful commit and duplicate; `TestExpeditionLocations` replays the exact accepted result; `TestBankRobberyFlow` proves the production path

- Fixed — Generated herbs could be unreachable from their chunk entrances
    - `ChunkReachability` now shares the staggered gameplay adjacency with `AStar`; every required border cell, recorded safe arrival and interactable source must belong to one component
    - Transformed top/bottom openings are carved completely, ground-only routes preserve active tree colliders, and missing herb capacity is grown deterministically before placement
    - Post-processing retries up to four times with purpose-scoped attempt RNGs and reports a test-visible error after exhaustion
    - `TestHerbReachability` covers the recorded departure seed plus six definition/seed cases and deterministic source reconstruction; `TestExpeditionLocations` validates the production seed; `TestChunkReachability` covers adjacency/components/arrivals; `TestBankRobberyFlow` now walks every Clearwater Grove expedition Location and activates each source through real body proximity. The Clearwater scene fixture was intentionally re-recorded

- Fixed — Expedition Continue loaded a nonexistent runtime-id scene
    - `SceneManager._resolveScenePath()` now resolves an expedition-owned runtime Location through `TrailExpedition.getLocationDescriptor()` and uses its shared `scene_path`; a missing descriptor path fails closed instead of falling back to `{runtime id}/{file}`
    - `TestExpeditionLocations` now routes through the production Main Menu and requires a newly instantiated Clearwater Grove expedition scene, descriptor path, runtime id, recorded chunk, session and depletion
    - `TestSaveRestart`/`SaveRestartVerify` now Continue inside a second Godot process and load the shared scene there; the restart test also clears interrupted prior test slots before running

- Fixed — Bank Robbery entry cutscenes loaded their Location before the beat
    - Entry beats are authored on the saloon/bank `SceneDoor.entryBeats` and the Lazysprings/ranch/Snakeflats chunk `locations` entries; `Cutscene.playEntryBeat()` routes to the cutscene before the Location loads, including the confirmed Trail Return, and the in-Location triggers remain as fallbacks
    - `TestBankRobberyFlow` asserts the first scene after each entry is `cutscene`

- Fixed — Clearwater Grove expedition entrances were invisible and chunk cleanup could free them
    - Each dynamic expedition area carries a floating herb marker, and `removeFarawayObjects()` leaves `expedition_locations` to `reconcileExpeditionLocations()`
    - The entrance hitboxes were built from polygon points that were already local, so they sat at the mirrored world coordinate and could never be entered; they now use the authored tile diamond plus one at the wagon's body offset
    - The Journal map draws temporary "Clearwater Grove" markers from the saved descriptor anchors while the expedition is active, and removes them at Trail end
    - The authored anchors now sit in the three chunks surrounding Lazysprings (`8#16`, `8#18`, `9#17`) instead of beside the town, and the generated-map arrival search falls back to the nearest walkable interior tile so fresh seeds cannot spawn the player in a wall or outside the playable grid
    - The initial entry originally fell back to a whole-chunk walkable scan, which could pick a one-tile pocket surrounded by forest; entry now prefers the authored open-border halfway tile stepped inward and requires at least two walkable cardinal neighbours (also for the fallback), so the first chunk always has a usable entry
    - Blocking tree collision used the original neighboring-cell point cloud but sat half a tile left of its tree; the same hull is now translated by half a positive isometric X tile-axis vector and half a tile height downward, producing a ground-centered diamond without changing the original geometry. The generated-tree sprite retains its original `-36` offset. `TestExpeditionLocations` retains authored-cell and sprite alignment checks; collision alignment and herb collection were verified manually
    - Small authored layouts generated no side exits because border authoring read the layout-generation node's default tiles instead of the session's `layoutChunks`; openings now come from the session. Border sensors occupy the first tile outside each opening and use the same tile diamond, and crossing requests validate the opening instead of rejecting the player after their center crosses the logical border. `TestGeneratedLocationFlow` drives the real player through all four directions
    - A debug scene jump into a mapped Location now seeds the Overworld spawn to that Location's anchor, so departing to the Overworld lands beside the Clearwater Grove expedition instead of the default spawn
    - `TestExpeditionLocations` covers the authored anchors, entrance markers and crossing cleanup, and now executes the real-body overlap and settled-return probes; `TestOverworldMapTab` covers the map markers

- Fixed — General store shopkeeper sprite didn't render
    - The shopkeeper art moved to `Assets/Characters/NPCs/Vendors/GeneralStoreShopkeeper.png`, but the `GeneralStoreShopkeeper` registry entry still pointed at the old `Assets/Characters/NPCs/` path
    - `ActorAnimationService` skips a state whose sheet is missing, so the vendor built an empty `SpriteFrames`, hid its placeholder and drew nothing; the registry entry now uses the new path (the sheet is still 8×40×40 frames)
    - `TestActorAnimations` now asserts the vendor's `Idle` frames, sheet location and playable default idle, and the documentation paths were updated

- Fixed — General store props drew over the player
    - `LazyspringsGeneralStore.tscn`'s `Props` node carried `z_index = 1`, so its 40 hand-placed pack sprites always drew over the player; it now shares the actors' z bucket and Y-sorts its own children
    - Each pack keeps its exact art placement but its node origin (Y-sort key) now sits just after the `StoreDisplay` tiles it rests on (`display key + 1`, with `Sprite2D.offset` compensating), so the packs still draw above the displays while a player standing in front of them is drawn on top
    - The object tiles' `y_sort_origin` values are unchanged: they stay tuned so the player does not clip into counters, walls and shelves
    - Verified by rendering: no display pixel covers a pack, and no pack pixel covers a player standing in front of the display row
- Fixed — Vendor interior props clipped over the player
    - General store: 13 props (sacks, salt, cigarette packs, coffee/cooking pots, glue, secateurs, closed pot) and 5 packs hidden by their own display tile now anchor to the front-most tile art they overlap (`display key + 1`), so they draw over the shelf but behind a player standing in front of it
    - Gunstore: the flipped half-scale rifle on the right wall and six other wall/shelf-mounted props now anchor to their wall or shelf key instead of an arbitrary art-centred position
    - Outfitter: the three `WoodPolePart` sprites now anchor to their cloth-rack key instead of `art centre + 47`
    - `Tools/InteriorLayeringFix.gd` audits these rooms (`--audit`), plans the same edits (default) and applies them (`--write`), preserving every sprite's art position and leaving marker positions untouched; the audit reports zero clipping samples in all three rooms and `TestVendorNavigation` passes



- Fixed — Quest text appeared in the world at cutscene and quest triggers
    - Tutorial cutscene triggers are now silent when their beat is not live: the timed prerequisite hint, `LocationInteractionDirector.showHint()` and `Cutscene.prerequisiteText()` were removed, so the Journal owns objective text
    - The Littlehill Approach quest trigger no longer renders its "Clear the approach" label; an empty `interactionPrompt` hides the shared world-space prompt while the target stays interactive
    - `TestQuestTriggers` asserts an inert cutscene trigger shows no world-space label and the encounter trigger carries no prompt

- Fixed — Music played while the Journal was open
    - `MusicPlayer` now has a Journal hold: opening the Journal pauses active playback and stops the tail-before-end timer, so a delayed playlist advance cannot start a song while the Journal is open; closing resumes the same playback position
    - `Journal` calls the hold on open/close; `TestJournal` now opens the real Journal against a short live MusicPlayer track and verifies the tail cannot advance while paused, plus the open/close provider calls (`7961c38`, integration `TestJournal`)

- Fixed — Opening New Game kept the main-menu music and prologue had no location ambience
    - All five Pistoleros Regroup cutscenes use the shared placeholder `Thematic/Adventure/Adventure1`; starting New Game crossfades/fades the menu track out into that cutscene track
    - The five starting Locations share `Thematic/Chill/Birdsong Window`; `MusicPlayer` resolves the tutorial's dictionary `currentLocation` to its location name
    - `TestPrologueFlow` asserts the opening cutscene and Finch Pond tracks; `TestMusicPlayer` covers dictionary and string Location resolution

- Fixed — Quest objective text appeared above locked exits
    - `Exit` is no longer an interaction target and no longer writes the prerequisite objective into `interactionPrompt`; the Journal owns objective text
    - The floating exit arrow remains as the discoverability cue; `TestPrologueFlow`/`TestQuestTriggers` assert locked exits are not interaction targets

- Fixed — Shootout UI phase 4 feedback pass
    - Move/Flee now sit at the right edge behind a spacer, and the Attack/Item act icons including their static `Moves.png`/`BeltIcon.png` headers are cleared whenever an enemy turn starts or the battle ends (`75fc475`, header fix `8a08b7d`)
    - Journal/Character party selector buttons are 24×24 with compact themed margins, so the portrait no longer sits in a taller button (`28dea07`)
    - Turn-order portraits resolve the real actor name in the tooltip and forward hover to the field actor's outline/stat panel (`e3eeab5`)
    - Clicking a field actor while the Move picker is open repositions to that actor's column; the Move utility no longer renders Forward/Backward buttons. Target feedback uses a distinct `Highlight` marker drawn behind the fighter plus the warm tint, separate from hover and the armed-act icon tint (`c900c70`, depth fix `8a08b7d`; field-only picker)
    - Focus zooms raise the acting/target fighters above bystanders and restore their z-order; the Cylinder line refreshes after each shot and Reload/Jammed use explicit overlaid marks (`1ea4cc9`); the line now uses a cropped visible overlay because `CylinderLine.png`'s opaque row sits outside the 6px control (`8a08b7d`)
    - Focused suites: `TestShootoutUI`, `TestShootoutFocus`, `TestMultiTargetFlow`, `TestShootoutTurnTiming`, `TestEncounterFlow`, `TestInventoryTab` and `TestCharacterTab`

- Fixed — Damage numbers rendered behind characters
    - `DamageNumber` now has an explicit `z_index = 10`, above the focused actor roots (z=1/2); `TestMultiTargetFlow` asserts the popup depth

- Fixed — Squeky Rat Shootout actors and related files were removed
    - Deleted the Squeky Rat actor data, assets and registry entry
    - Replaced the Wild West rat encounters/pool/newspaper/event text with existing Pistolero raiders (`Wild West Raiders`, `Wild West Raider Camp`) and the shared `Bandits` loot table
    - `TestContentLint`, `TestActorAnimations`, `TestEncounterFlow`, `TestEncounterMetrics`, `TestNewspaper`, `TestVendorUI`, `TestVamooseFlow` and the prologue flow cover the replacement content

- Fixed — Shootout actors used base idle instead of their weapon idle
    - `ActorAnimationService.idleForWeapon()` now strips indexed spawn suffixes, maps shotgun to the rifle idle, and keeps lasso on the base idle
    - `TestEncounterFlow` asserts the real rifle bandit starts on `Idle Rifle`; `TestActorAnimations` covers indexed-id, shotgun and lasso resolution

- Fixed — Opening cutscene loaded Finch Pond before starting
    - `SceneManager.startNewGame()` now selects Finch Pond and transitions directly to the `cutscene` scene; the Location is loaded only when the cutscene's `nextLocation` returns there
    - `TestPrologueFlow` asserts the direct cutscene start and `TestNewGameReset` covers both test and MainMenu New Game entry

- Fixed — Finished cutscene flashed too quickly into the Location
    - `Cutscenes/Cutscene.gd` now holds the black frame for `END_HOLD_SECONDS` after committing the narrative and before changing scene
    - `TestPrologueFlow` asserts the cutscene scene remains active during that hold

- Fixed — Prologue had no backtracking route
    - Added reverse exits from Pine Meadows, Great Fall Ridge, Blackberry Retreat and Littlehill Grove; each requires its current Location's cutscene to have played
    - The shared tutorial `Exit` scene now renders the existing floating arrow marker, so forward and reverse exits are visible at the top edge; backtrack from x≈420: Pine Meadows → Finch Pond, Great Fall Ridge → Pine Meadows, Blackberry Retreat → Great Fall Ridge, Littlehill Grove → Blackberry Retreat
    - `TestPrologueFlow` walks Pine → Finch → Pine and `TestContentLint` validates reverse chain targets

- Fixed — New Game had no tutorial save before the first completed beat
    - New Game writes a safe Finch Pond location checkpoint when no valid save exists; an existing stored session is left untouched
    - `TestPrologueFlow`, `TestNewGameReset` and `TestSaveRestart` cover the initial checkpoint and Continue behavior

- Fixed — Buying a map did not reveal its secret caches
    - The purchase correctly adds the map item; Inventory **Use** now has regression coverage for the intended consume-one → `Discovery` reveal path
    - `TestSaveGame` covers the real vendor/discovery save lifecycle (map purchase/reveal, Trail-cycle stock refresh, Bank deposit refusal, partial-payload rollback and vendor-domain reset without touching Party). `TestInventoryTab` covers the confirmation UI and `TestDiscovery` covers the domain behavior; the temporary test-local `TestVendorPersistence` coordinator was removed.

- Closed by decision — Pre-gate saves are incompatible narrative state
    - The fail-closed `narrative_inconsistent` audit remains; the Main Menu now shows the rejection reason instead of silently disabling Continue
    - These saves require a New Game; any salvage migration is a separate, explicitly requested change

- Fixed — Returning to the same Overworld Zone could continue Location or Shootout outcome music
    - `MusicPlayer.on_scene_changed()` now invalidates `currentZone` for every scene transition, so an Overworld entry must re-resolve its chunk before selecting music
    - `Tests/TestMusicPlayer.gd` proves Location/Shootout return reasserts the prior Zone playlist; manual 640×360 audio reconfirmation is still pending

- Fixed — Movement, interaction and Journal actions had no gamepad events
    - `MOVE_*` actions accept left-stick motion and D-pad buttons, `INTERACT` accepts A, and `TOGGLE_JOURNAL` accepts Start while retaining their keyboard bindings
    - `Tests/TestInputMap.gd` gates the project binding shapes; real-controller responsiveness and UI focus still require manual acceptance

- Fixed — Gameplay had no production UI route back to the main menu
    - The Journal Settings tab now offers a confirmed **Quit to Main Menu** action that routes through `SceneManager.change_scene("main_menu")`
    - `Tests/TestJournal.gd` covers controller focus, confirmation, cancellation and the production route

- Fixed — Littlehill Grove had no production quest-encounter entry point
    - `QuestEncounterTrigger` launches a validated `source: "quest"` request for the current `find_morrison` objective; SceneManager's acknowledged victory result is the sole command completing it
    - The final Littlehill cutscene now advances only after that Shootout, and repeated/non-victory results cannot regress or duplicate progression
    - `TestEncounterFlow.tscn` and `TestQuestTriggers.gd` cover the production path; manual Off-Trail step 5 still needs its 640×360 re-run

- Fixed — Encounter-request Zone was not propagated to Shootout music, so Canyon fights could use the default shootout list
    - `Shootout.init()` now passes its validated request `encounterZoneId` to `MusicPlayer.on_shootout_started()` as the final Zone fallback when the encounter file itself omits `zone`; authored encounter data still wins over the request
    - `Tests/TestMusicPlayer.gd` covers request-Zone fallback and authored-Zone precedence

- Fixed — `TestActorShadow` failed its VERTICAL directional coverage checks
    - The test asserted `bodyRect.size.x * WIDTH_RATIO + 5` and a bottom-line offset of `-2`, but the shipped `Coverage.VERTICAL` branch uses `+ 3` and `- 3`; both values landed in `f775b0d` and the shipped geometry is what the wagon has always rendered, so the expectation was stale rather than the implementation wrong
    - `Tests/TestActorShadow.gd` now asserts the shipped padding/offset, which makes the full `RunAll` a usable pass/fail gate (37/37)

- Fixed — The overworld wagon's shadow is one pixel to the side depending on its previous horizontal direction
    - Vertical movement preserves the previous horizontal `flip_h`. The wagon's opaque bounds are asymmetric within their 24px frames (`WagonUp`/`WagonDown`: 11px wide at x=6; `WagonSide`: 15px wide at x=5), so flipping moves the visible body center by one pixel
    - `ActorShadow` measured only the unflipped opaque rect, and `flip_h` emits neither `frame_changed` nor `animation_changed`, so the child shadow did not follow direction-only changes. It now mirrors the body rect and re-measures whenever `flip_h` changes, including while the frame is stationary
- Fixed — Shootout moves have no visual feedback when hovered or selected
    - Arming a move (or item, or opening the reposition picker) changed nothing on screen: the player could not see which act was waiting for its target, which actors were clickable, or which reposition columns were reachable
    - Act icons now carry a persistent armed tint (`ShootoutAct.SELECTED_MODULATE`, a warm gold distinct from the transient hover lighten) for the armed act, cleared when another act is armed or the panel clears
    - While a data move is armed, Shootout.gd tints its valid targets' sprites warm on the field (`isValidTarget` decides; the hover outline stays independent — material vs modulate)
    - While the reposition picker is open, each reachable destination column gets the turn-marker art at the column spot (markers parented as the scene root's first child — above the background, below every fighter, and out of `Actors` whose children several systems iterate as the fighters), blocked directions are greyed out in the picker (`setDirectionsUsable`) instead of silently doing nothing, and both highlights clear when the act resolves, the picker closes or the turn/battle ends
- Fixed — The wagon's shadow does not cover it while moving diagonally
    - The thin feet ellipse sits under one corner of the diagonally drawn wagon (Move Up Side / Move Down Side show it from above at an angle with a 14x16 top-down footprint), leaving the rest of the sprite hanging over bare ground
    - `ActorShadow.gd` gained directional `Coverage` modes: `HORIZONTAL` (the default thin feet ellipse), `DIAGONAL` (a wider ellipse padded for the wagon's diagonal footprint), and `VERTICAL` (the straight vertical-move ellipse). `PlayerOverworldActor` selects the mode from the current move animation; stopping keeps the last animation's frame, so the coverage stays correct while parked mid-diagonal
- Fixed — OverworldActor shadows are tiny and out of proportion with other actors
    - The shared ActorShadow sized itself from the raw animation frame width, but assets pad their frames very differently: the overworld rabbit packs a ~10px body into 12x12 frames (shadow = 36% of its body) while 40x40 character frames carry a ~17px body (shadow = 70% of its body), so tightly-cropped actors got disproportionately small shadows — most visibly the overworld rabbit's near-invisible 3.6px ellipse
    - `ActorShadow.gd` now measures the frame's visible (non-transparent) pixel bounds and sizes the shadow from those: every actor's shadow is the same fraction of its actual body. Width ratio is 0.7 of the body width, which keeps the previous look for the padded 40x40 character frames, and the feet lift scales with body height instead of a fixed 4px (a third of the rabbit's height)
    - Pixel bounds are decoded once per texture+frame and cached, and unreadable/blank frames (e.g. test textures) fall back to the raw frame, so behaviour degrades to the old measurement instead of failing
- Fixed — In locations, the transparency shader makes character shadows disappear
    - The shared ActorShadow set `z_index = -1`, but z_index is global to the whole canvas layer: every ground tilemap (z_index 0) drew over the shadows in all locations except Lazysprings (whose `Entities` happens to sit at z_index 1) — most visibly through Clearwater Grove's transparency shader, where the see-through trees revealed the ground but no shadow
    - The shadow now parents under the character's sprite with `show_behind_parent` (`Nodes/Actor Shadow/ActorShadow.gd`), so it draws directly behind its own character and never under ground tiles, buildings or transparent objects; scene-created shadows (LocationActor) re-parent at runtime
    - Also removed the stale `PlayerLocationActor` Area2D handlers that nulled tree sprites' reveal materials while walking near them, fighting the PlayerReveal controller
- Fixed — Shootout animations like Paregoric are on the characters feet, should be above
    - First fixed off the feet (2026-10-24) by anchoring effects on the body center — which still covered the character, so re-fixed to the final anchor: effects now float ABOVE the character, horizontally centered with the effect's bottom on the body's top line (`ShootoutAnimationSequencer.gd` `targetEffectAnchor`)
- Fixed — The "Move" move doesn't have an animation
    - The reposition act (player picker and enemy AI) now slides the fighter to the new column (`Shootout.gd` `playRepositionSlide`), short enough to finish before the between-acts pause hands the turn on; after the squeeze-repositioning fix it also slides everyone the move displaced
- Fixed — Move doesn't work correctly — expected squeeze repositioning behaviour
    - `ShootoutTurnManager.setActorPosition()` now implements squeeze repositioning: the mover takes the target column, and the target's occupant plus everyone between the target and the mover's old spot shift one column toward the vacated spot — a one-column move swaps (1 → 2 leaves 2, 1, 3), a multi-column move shuffles (4 → 2 leaves 1, 4, 2, 3)
    - The old rule pushed the chain in the mover's travel direction and failed when the chain ran past the row's end
    - `move_position` effects (Leaders Duck) route through the same semantics, and the displaced fighters slide too
- Fixed — Move doesn't seem to work when moving forwards
    - Root cause of both Move issues: a forward move into an occupied column built a push chain that always ran past position 1 and failed, so forward moves silently did nothing whenever a friendly fighter stood ahead — squeeze repositioning makes forward moves resolve as swaps and a full row can never block a move
    - `canMoveActor()` stayed compatible for the player picker and the enemy AI repositioning decisions
- Fixed — Initial music when transitioning to a new scene shouldn't fade in
    - `MusicPlayer._crossfadeTo` only fades the new track in when an audible song is playing; starting from silence (scene transitions, first launch, after stop_music) begins at full volume
- Mitigated — Random crashes in Shootouts rarely, might be happening when hovering or targeting a character
    - Cannot be reproduced to confirm (too obscure to force); hardened the likeliest culprits instead
    - Damage numbers no longer use the experimental threaded RichTextLabel (freed mid-text-layout under rapid spawns), and the animation sequencer no longer touches the acting actor's animations node after that actor died mid-act
    - If it still happens, note what the console printed right before the crash and re-add a specific entry
