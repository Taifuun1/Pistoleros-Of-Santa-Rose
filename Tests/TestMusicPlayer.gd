extends SceneTree

## Headless validation for the global music player (Docs/System Design/Music
## player.md): playback, crossfades, the fade-before-end that blends into the
## next song or the loop start, the popup push/pop stack and the context
## decisions (zones by chunk, locations, shootout encounters, cutscene data).
## Run with: godot --headless --script res://Tests/TestMusicPlayer.gd

const MusicPlayerScript = preload("res://Globals/MusicPlayer.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")

var failures = 0


# GDScript lambdas capture locals by value, so signal counts need a
# reference-type holder.
class Counter:
	extends RefCounted
	var count = 0
	func bump(_trackId = null) -> void:
		count += 1


class FakeLocations:
	extends Node
	var currentLocation = "Lazysprings"


func makeMusicPlayer(data: Dictionary):
	var music = MusicPlayerScript.new()
	var registry = {}
	for trackId in ["a", "b", "loop", "grass", "prairie_track", "town", "menu", "fight", "boss", "zone_fight", "victory_jingle", "afterglow", "defeat_track"]:
		registry[trackId] = makeSilence(1.1)
	# Distinct lengths so tail fades wrap at different times for playlist checks.
	registry["a"] = makeSilence(0.5)
	registry["b"] = makeSilence(0.7)
	music.switchFade = 0.05
	music.tailFade = 0.2
	music.init_music(data, registry, makeZoneData())
	root.add_child(music)
	return music


func makeZoneData() -> Dictionary:
	return {
		"map_width": 10,
		"map_height": 5,
		"legend": { "G": "grasslands", "A": "prairie" },
		"zone_map": [
			"GGGGGAAAAA",
			"GGGGGAAAAA",
			"GGGGGAAAAA",
			"GGGGGAAAAA",
			"GGGGGAAAAA",
		],
		"zones": [
			{ "zone": "grasslands", "displayName": "Grasslands" },
			{ "zone": "prairie", "displayName": "Prairie" },
		],
		"default_zone": "prairie",
	}


func makeData() -> Dictionary:
	return {
		"zone_tracks": { "grasslands": ["grass"], "prairie": ["prairie_track"] },
		# Both the real autoload default ("Clearwater Grove") and the fake
		# ("Lazysprings") resolve to the same track so the check holds whether
		# or not the Locations autoload exists in this run mode.
		"location_tracks": { "Lazysprings": ["town"], "Clearwater Grove": ["town"], "Finch Pond": ["prairie_track"] },
		"menu_tracks": ["menu"],
		"shop_tracks": ["town"],
		"shootout_tracks": ["fight"],
		"shootout_encounter_tracks": { "Boss": ["boss"] },
		"zone_shootout_tracks": { "grasslands": ["zone_fight"] },
		"shootout_outcome_tracks": {
			"victory": ["victory_jingle", "afterglow"],
			"defeat": ["defeat_track"],
		},
	}


func makeSilence(seconds: float) -> AudioStreamWAV:
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.stereo = false
	var bytes = PackedByteArray()
	bytes.resize(int(seconds * wav.mix_rate) * 2)
	wav.data = bytes
	return wav


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("\n--- Music player ---")
	var music = makeMusicPlayer(makeData())
	var trackChanges = Counter.new()
	music.track_changed.connect(trackChanges.bump)
	await _test_tail_timer_holds_while_paused(music)
	await _test_journal_resume_waits_for_tree_unpause(music)
	trackChanges.count = 0
	await _test_play_and_tail_loop(music, trackChanges)
	await _test_playlist_transitions(music)
	await _test_crossfade_switch(music)
	await _test_play_from_silence_starts_at_full_volume(music)
	await _test_push_pop_stack(music)
	_test_same_playlist_guard(music)
	_test_zone_decisions(music)
	_test_scene_decisions(music)
	_test_shootout_decisions(music)
	_test_shootout_outcome_stingers(music)
	_test_cutscene_decisions(music)
	music.shutdown()
	await create_timer(0.3).timeout
	music.free()
	await create_timer(0.1).timeout

	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


## A paused scene (the Journal open) must not advance the playlist when a song's
## tail expires. Audio may keep playing, but the next track starts only after the
## player resumes.
func _test_tail_timer_holds_while_paused(music) -> void:
	var changes = Counter.new()
	music.track_changed.connect(changes.bump)
	music.play_music("loop", 0.0)
	var generationAtPlay = music.generation
	music.pause_for_journal()
	_check(music.is_journal_paused(), "the Journal hold marks the music player paused")
	_check(music.players[music.activePlayerIndex].stream_paused, "the Journal hold pauses active audio playback")
	paused = true
	await create_timer(1.15).timeout
	_check(music.generation == generationAtPlay and changes.count == 1, "the tail timer does not switch songs while the Journal pause is active")
	paused = false
	music.resume_after_journal()
	_check(!music.is_journal_paused() and !music.players[music.activePlayerIndex].stream_paused, "closing the Journal resumes the same audio playback")
	music.stop_music(0.0)
	changes = null


func _test_journal_resume_waits_for_tree_unpause(music) -> void:
	music.play_music("loop", 0.0)
	music.pause_for_journal()
	paused = true
	music.resume_after_journal()
	_check(music.is_journal_paused() and music.players[music.activePlayerIndex].stream_paused, "closing the Journal while another modal holds the tree pause keeps music paused")
	paused = false
	await process_frame
	_check(!music.is_journal_paused() and !music.players[music.activePlayerIndex].stream_paused, "music resumes once the outer modal releases the tree pause")
	music.stop_music(0.0)


## Play a single looping track: the fade before its end blends back into the
## beginning of the same song (Docs/System Design/Music player.md).
func _test_play_and_tail_loop(music, trackChanges) -> void:
	music.play_music("loop", 0.0)
	_check(music.currentTrackId == "loop", "playing the requested track")
	_check(trackChanges.count == 1, "track_changed emitted once on play (got %d)" % trackChanges.count)
	var generationAtPlay = music.generation
	# Stream length 1.1, tail 0.2: the tail fade must fire at ~0.9s.
	await create_timer(1.15).timeout
	_check(music.generation > generationAtPlay, "the fade before the song end restarts the loop")
	_check(music.currentTrackId == "loop", "a single-track playlist loops the same song (got %s)" % music.currentTrackId)
	_check(trackChanges.count == 2, "the loop restart emits track_changed (got %d)" % trackChanges.count)
	music.stop_music(0.0)


## A playlist moves to the next track at each song's fade-before-end and wraps
## around to the first track after the last one.
func _test_playlist_transitions(music) -> void:
	music.play_music(["a", "b"], 0.0)
	_check(music.currentTrackId == "a", "the playlist starts at its first track")
	# a is 0.5 long with a 0.2 tail: switches to b at ~0.3s.
	await create_timer(0.45).timeout
	_check(music.currentTrackId == "b", "the fade before the end blends into the next song (got %s)" % music.currentTrackId)
	# b is 0.7 long: wraps back to a at ~0.3 + 0.5 = 0.8s.
	await create_timer(0.45).timeout
	_check(music.currentTrackId == "a", "after the last song the playlist wraps to the beginning (got %s)" % music.currentTrackId)
	music.stop_music(0.0)


## Switching songs crossfades: the old song fades out (and stops), the new one
## fades in to full volume.
func _test_crossfade_switch(music) -> void:
	music.play_music("loop", 0.0)
	music.play_music("b", 0.2)
	var newPlayer = music.players[music.activePlayerIndex]
	var oldPlayer = music.players[1 - music.activePlayerIndex]
	_check(oldPlayer.playing and newPlayer.playing, "both songs play during the crossfade")
	await create_timer(0.4).timeout
	_check(!oldPlayer.playing, "the previous song stops once faded out")
	_check(newPlayer.playing and absf(newPlayer.volume_db) < 0.001, "the new song reached full volume")
	music.stop_music(0.0)


## Popup music (shops, events, menus) returns to the previous song when popped.
func _test_push_pop_stack(music) -> void:
	music.play_music("loop", 0.0)
	music.push_music("town", 0.05)
	_check(music.currentTrackId == "town", "push_music plays the popup track")
	music.pop_music(0.05)
	_check(music.currentTrackId == "loop", "pop_music restores the previous track (got %s)" % music.currentTrackId)
	music.pop_music(0.0)
	music.stop_music(0.0)


## Re-requesting the playing playlist must not restart the running song.
func _test_same_playlist_guard(music) -> void:
	music.play_music(["a", "b"], 0.0)
	var generation = music.generation
	music.play_music(["a", "b"])
	_check(music.generation == generation and music.currentTrackId == "a", "the same playlist does not restart a running song")


## Zones resolve by chunk bands; only zone changes switch music.
func _test_zone_decisions(music) -> void:
	_check(music.zone_for_chunk(Vector2i(1, 3)) == "grasslands", "chunks drawn on the map resolve to their zone")
	_check(music.zone_for_chunk(Vector2i(99, 99)) == "prairie", "chunks outside the map fall back to the default zone")
	music.on_overworld_chunk(Vector2i(1, 3))
	_check(music.currentTrackId == "grass", "entering a zone plays its track list")
	var generation = music.generation
	music.on_overworld_chunk(Vector2i(2, 4))
	_check(music.generation == generation, "chunks within the same zone keep the song running")
	music.on_overworld_chunk(Vector2i(6, 1))
	_check(music.currentTrackId == "prairie_track", "crossing into a new zone crossfades to its track list (got %s)" % music.currentTrackId)
	music.currentZone = "grasslands"
	music.on_scene_changed("location")
	_check(music.currentZone == "", "leaving the Overworld invalidates its last Zone")
	music.on_overworld_chunk(Vector2i(1, 3))
	_check(music.currentTrackId == "grass", "returning to the same Zone reasserts its Overworld track")
	music.stop_music(0.0)


## Menus and locations pick their music from the scene key.
func _test_scene_decisions(music) -> void:
	var fakeLocations = FakeLocations.new()
	fakeLocations.name = "Locations"
	music.locationsProvider = fakeLocations
	root.add_child(fakeLocations)
	music.on_scene_changed("main_menu")
	_check(music.currentTrackId == "menu", "the main menu plays the menu tracks")
	music.on_scene_changed("wfc_location")
	_check(music.currentTrackId == "town", "locations play their location tracks (got %s)" % music.currentTrackId)
	fakeLocations.currentLocation = { "location": "Finch Pond", "playerPosition": Vector2i(275, 475) }
	music.on_scene_changed("location")
	_check(music.currentTrackId == "prairie_track", "a tutorial Location dictionary resolves its shared prologue track (got %s)" % music.currentTrackId)
	fakeLocations.currentLocation = "Lazysprings"
	music.on_scene_changed("location")
	_check(music.currentTrackId == "town", "a normal string Location id still resolves its location track")
	fakeLocations.free()
	music.locationsProvider = null
	music.on_scene_changed("overworld")
	_check(music.currentTrackId == "town", "scenes managing their own music are untouched by the scene hook")
	music.stop_music(0.0)


## Shootout music: encounter field wins, then the registry, then the zone,
## then the default list.
func _test_shootout_decisions(music) -> void:
	music.on_shootout_started({ "name": "Whatever", "music": "boss" })
	_check(music.currentTrackId == "boss", "the encounter music field wins")
	music.on_shootout_started({ "name": "Boss" })
	_check(music.currentTrackId == "boss", "registered encounters use their registered track")
	music.on_shootout_started({ "name": "Whatever", "zone": "grasslands" })
	_check(music.currentTrackId == "zone_fight", "zone-tied fights use the zone shootout list (got %s)" % music.currentTrackId)
	music.on_shootout_started({ "name": "Whatever" }, "grasslands")
	_check(music.currentTrackId == "zone_fight", "the launching request Zone supplies the fight music when encounter data omits it (got %s)" % music.currentTrackId)
	music.on_shootout_started({ "name": "Whatever", "zone": "grasslands" }, "other")
	_check(music.currentTrackId == "zone_fight", "an authored encounter Zone wins over the request fallback")
	music.on_shootout_started({ "name": "Whatever" })
	_check(music.currentTrackId == "fight", "unspecified fights use the default shootout list")
	music.stop_music(0.0)


## End-of-fight stingers: the outcome in the fight results picks its track;
## unmapped outcomes keep the fight music running.
func _test_shootout_outcome_stingers(music) -> void:
	music.on_shootout_started({ "name": "Whatever" })
	music.on_shootout_ended({ "outcome": "victory" })
	_check(music.currentTrackId == "victory_jingle", "a victory plays its outcome stinger (got %s)" % music.currentTrackId)
	music.on_shootout_ended({ "outcome": "defeat" })
	_check(music.currentTrackId == "defeat_track", "a defeat plays its outcome stinger (got %s)" % music.currentTrackId)
	var generation = music.generation
	music.on_shootout_ended({ "outcome": "mystery" })
	_check(music.generation == generation and music.currentTrackId == "defeat_track", "an unmapped outcome keeps the music running")
	music.stop_music(0.0)


## Cutscenes manage their own songs: data music, music shots, empty = fade out.
func _test_cutscene_decisions(music) -> void:
	music.on_cutscene_started({ "shots": [] })
	_check(music.currentTrackId == "", "cutscene data without music keeps the music stopped")
	music.on_cutscene_started({ "music": "menu" })
	_check(music.currentTrackId == "menu", "cutscene data music starts on cutscene start")
	music.on_cutscene_music_shot({ "name": "boss" })
	_check(music.currentTrackId == "boss", "music shots switch songs mid-cutscene")
	music.on_cutscene_music_shot({ "name": "" })
	_check(music.currentTrackId == "", "an empty music name fades the music out")


## Starting from silence (first launch, a scene transition where nothing plays
## yet, after stop_music): the track begins at full volume instead of fading in
## (Docs/Features and Issues.md) — a fade only blends an audible song.
func _test_play_from_silence_starts_at_full_volume(music) -> void:
	music.stop_music(0.0)
	music.play_music("loop", 1.0)
	var player = music.players[music.activePlayerIndex]
	_check(player.playing and absf(player.volume_db) < 0.001, "a track begun from silence plays at full volume immediately (got %f db)" % player.volume_db)
	await create_timer(0.2).timeout
	_check(music.players[music.activePlayerIndex].playing and absf(music.players[music.activePlayerIndex].volume_db) < 0.001, "no fade-in runs while nothing was audible before")
	# A switch while a song IS audible still crossfades the two tracks.
	music.play_music("b", 0.1)
	var newPlayer = music.players[music.activePlayerIndex]
	var oldPlayer = music.players[1 - music.activePlayerIndex]
	_check(newPlayer.volume_db <= music.SILENT_VOLUME_DB, "a switch from an audible song still fades the new track in (got %f db)" % newPlayer.volume_db)
	_check(oldPlayer.playing, "the audible song keeps playing under the crossfade")
	await create_timer(0.4).timeout
	_check(absf(newPlayer.volume_db) < 0.001, "the crossfaded track reaches full volume")
	_check(!oldPlayer.playing, "the old song stops once faded out")
	music.stop_music(0.0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("CHECK FAILED: ", message)