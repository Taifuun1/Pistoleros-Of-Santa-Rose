# Music player

A global music player manages what tunes are being played currently. The music player needs to be always loaded, regardless of scene, so music is always managed. Things like volume controls are made later as part of a Settings management implementation. When looping or transitioning to songs in a similar zone or in a Shootout, the songs must be able to loop smoothly. There needs to be a fade before the end of the song that transitions into the next song or back to the beginning of the song.

## Music management

The music player needs to able to decide what to play based on different factors:

- What Overworld zone player is in (based on predetermined Overworld chunks)
- What Location player is in
- Shootouts based on unique encounters like quest bosses or Overworld zones
- Shops, event, menus and other UI elements that popup
- Cutscenes need to be able to manage the songs being played

## Implementation

- `Globals/MusicPlayer.gd` (autoload `MusicPlayer`, always loaded). Track ids are paths under `Assets/Music` without extension (`"Overworld/Grasslands1"`); `resolveStream` lazy-loads the OGG. Two `AudioStreamPlayer`s crossfade every switch, and each song schedules its own fade-before-end (3s tail) that blends into the next playlist song or back to the loop start; a switch from a silent state (nothing audible — scene transitions, first launch, after `stop_music`) starts the new song at full volume instead of fading in. Re-requesting the running playlist never restarts the song. `push_music`/`pop_music` stack popup soundtracks over the previous music. Volume controls wait for Settings. The fade-before-end is a stoppable `Timer` child (not a fire-and-forget `SceneTreeTimer`), and `shutdown()` stops the timer, stops/releases both players and kills pending volume tweens; `_exit_tree()` calls it, so process exit and headless tests leave no audio playbacks or stream references behind. `pause_for_journal()`/`resume_after_journal()` pause the active streams and freeze the tail timer while the Journal modal is open, so a song cannot start or advance during that pause. Location resolution also accepts the tutorial's dictionary `currentLocation` (`{ "location": ... }`) as well as string ids.
- `Data/Music/MusicData.gd` — the decision data: zone/location/menu/shootout track lists keyed by the canonical Zone ids in `Data/Overworld/ZoneData.gd` (the shared `OverworldZoneCatalog` owns chunk-band geography). `MusicPlayer.on_*` hooks delegate choices there.
- Hooks: `SceneManager._swapScene` calls `on_scene_changed` (main menu, locations); the overworld calls `on_overworld_chunk` on spawn and on chunk crossings (only zone changes re-switch); the Shootout scene calls `on_shootout_started` (encounter `"music"` field > per-encounter registry > encounter `"zone"` mapping > launching request `zoneId` > default fight list) and `on_shootout_ended` at the end screen (outcome stingers: victory / fled / vamoose / defeat, from `shootout_outcome_tracks` in MusicData); cutscenes get `on_cutscene_started` (data `"music"`) plus a non-blocking `{ "object": "music", "data": { "name": "<track id>" } }` shot; the overworld event popup pushes event data `"music"` and pops it on close.
- Zone invalidation: `on_scene_changed` clears `currentZone` for every scene transition, so a Location track or Shootout stinger cannot survive entry into the Overworld. The next `on_overworld_chunk` re-resolves the player's chunk and switches Zone music even when it matches the Zone active before the visit. Calls after `shutdown()` are inert because the owned player nodes have been released.
- Tests: `Tests/TestMusicPlayer.gd` (headless, injected registry with generated silent streams) covers playback, tail fades into next song/loop, crossfades, the popup stack and every decision path, and shuts the player down before quitting so the process exits without audio-leak warnings.
