extends Node

## Child-process half of the application-restart proof (Tests/TestSaveRestart.tscn):
## a second Godot process reads the save file the first process wrote and checks
## every restored domain against the expectations passed as user arguments, so the
## restore is proven against a genuinely fresh process rather than a reset in the
## same one. The name deliberately has no "Test" prefix: RunAll must not run it
## standalone (it has nothing to verify without a save file).
## Run as: godot --headless --path . res://Tests/SaveRestartVerify.tscn -- money=640 ...

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const Geometry = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")
const EventModifierProjectorScript = preload("res://Shootout/EventModifierProjector.gd")
const QUEST_ID := "pistoleros_regroup"
const MEMBER_ORDER := ["Walker Langley", "Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]

var failures := 0
var lines := []
var saveGame: Node


func _ready() -> void:
	saveGame = get_tree().root.get_node_or_null("SaveGame")
	var savePath := _expectString("save", "")
	var slotDirectory := _expectString("slots", "")
	var activeSlot := _expectString("activeSlot", "")
	var logPath := _expectString("log", "")
	_check(saveGame != null, "the save service autoload exists in the fresh process")
	_check(savePath.begins_with("user://test-runs/") and slotDirectory.begins_with("user://test-runs/"), "the verify process receives isolated test storage paths")
	_check(logPath.begins_with("user://test-runs/"), "the verify process writes its log under the test storage root")
	if saveGame != null:
		saveGame.configure({}, { "savePath": savePath, "slotDirectory": slotDirectory, "activeSlot": activeSlot })
		_check(saveGame.getActivePath().begins_with("user://test-runs/"), "the verify process's active save path is test-owned")
		_check(saveGame.hasValidSave(), "the file written by the previous process is valid")
		var restored: Dictionary = saveGame.loadSave()
		_check(bool(restored.get("success", false)), "the restore succeeds: %s" % str(restored))
		_check(int(restored.get("migratedFrom", -1)) == saveGame.SAVE_FORMAT_VERSION, "the file is the current format")

	_check(Party.money == _expectInt("money", -1), "money restores exactly (%d)" % Party.money)
	_check(int(Poker.players["player2"]["money"]) == _expectInt("poker_player2", -1), "the settled Poker AI stack restores exactly")
	var expectedRotation := _expectString("poker_rotation", "").split(",", false)
	var rotationValues: Array = [Poker.rotation.get("first_player", -1), Poker.rotation.get("small_blind", -1), Poker.rotation.get("big_blind", -1)]
	_check(expectedRotation.size() == 3 and rotationValues == [int(expectedRotation[0]), int(expectedRotation[1]), int(expectedRotation[2])], "the settled Poker rotation restores exactly")
	var resourceSpec := _expectString("resources", "")
	_check(!resourceSpec.is_empty(), "the restart expectation carries the resource stacks")
	for pairValue in resourceSpec.split("|", false):
		var parts := str(pairValue).split(":")
		if parts.size() != 2:
			_check(false, "the resource expectation '%s' is malformed" % str(pairValue))
			continue
		var definitionId := str(parts[0])
		var expectedQuantity := int(parts[1])
		_check(_partyResourceQuantity(definitionId) == expectedQuantity, "resource '%s' restores exactly (%d)" % [definitionId, expectedQuantity])
	_check(Locations.isOnTrail(), "the active Trail is restored")
	_check(Locations.trailDepartureId == _expectInt("departure", -1), "the departure cycle is restored")
	_check(Locations.getLastTownId() == "Lazysprings", "the last resupply Town is restored")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == _expectString("objective", ""), "the current quest objective is restored")
	_check(Discovery.isRevealed(_expectString("reveal", "")), "the map reveal is restored")
	_check(bool(Cutscene.playedCutscenes.get("Finch Pond", false)), "the played cutscene flag is restored")
	# The one-shot secret claim and its granted reward survive the restart.
	var claimedTarget := _expectString("claimed", "")
	_check(claimedTarget != "" and Discovery.isClaimed(claimedTarget), "the claimed target id is restored")
	_check(Discovery.isRevealed(claimedTarget), "the claimed target stays revealed")
	var sapphires = Party.inventory.filter(func(entry): return entry.definitionId == "sapphire")
	_check(sapphires.size() == 1, "the granted secret reward is restored, got %s" % str(Party.inventory))
	_check(int(Vendors.exportState().baseSeed) == _expectInt("seed", -1), "the vendor run seed is restored")
	_check(int(Vendors.exportState().activeDepartureId) == Locations.trailDepartureId, "the vendor stock cycle stays synchronized with the Trail")

	# Static generated-Location sessions, their discovery/depletion and the
	# generated resume must survive a real restart.
	var expectedSessionSeed := _expectInt("sessionSeed", -1)
	var expectedHarvest := _expectString("harvested", "")
	var generated = get_tree().root.get_node_or_null("GeneratedLocations")
	_check(generated != null, "the generated-Location owner exists in the fresh process")
	if generated != null:
		var session = generated.getStaticSession("Clearwater Grove")
		_check(session != null, "the static generated session is restored")
		if session != null:
			_check(session.sessionSeed == expectedSessionSeed, "the session seed is restored")
			_check(session.isDiscovered(Vector2i(0, 0)) and session.isDiscovered(Vector2i(1, 0)), "session discovery is restored")
			_check(session.isHarvested(expectedHarvest), "session depletion is restored")
			_check(session.layoutChunks.size() == 2, "the generated layout is restored")
	var resume: Dictionary = Locations.getResumeContext()
	var resumeMode := _expectString("resume", "overworld")
	if resumeMode == "wfc_location":
		_check(str(resume.get("sceneKey", "")) == "wfc_location", "the generated Location resume is restored")
		var resumeContext: Dictionary = resume.get("context", {})
		_check(str(resumeContext.get("generatedSessionId", "")) == "static:clearwater_grove", "the resume keeps the session id")
		_check(resumeContext.get("currentChunk", null) == Vector2i(1, 0), "the resume keeps the generated chunk")
	elif resumeMode == "expedition":
		_check(str(resume.get("sceneKey", "")) == "wfc_location", "the expedition resume is restored")
		var resumeContext: Dictionary = resume.get("context", {})
		var expectedLocationId := _expectString("resume_location", "")
		var expectedExpeditionSession := _expectString("resume_session", "")
		var expectedChunk = GeneratedLocationSession.parseCell(_expectString("resume_chunk", ""))
		var expectedExpeditionHarvest := _expectString("resume_harvest", "")
		_check(str(resumeContext.get("location", "")) == expectedLocationId, "the expedition resume keeps its runtime Location id")
		_check(str(resumeContext.get("generatedSessionId", "")) == expectedExpeditionSession, "the expedition resume keeps its generated session id")
		_check(expectedChunk != null and resumeContext.get("currentChunk", null) == expectedChunk, "the expedition resume keeps its current chunk")
		var expeditionSession = TrailExpedition.getSession(expectedLocationId)
		_check(expeditionSession != null, "the expedition session is restored")
		if expeditionSession != null:
			_check(expeditionSession.currentChunk == expectedChunk, "the restored expedition session keeps its current chunk")
			_check(expeditionSession.isHarvested(expectedExpeditionHarvest), "the expedition resume keeps source depletion")

	var belt: Dictionary = Party.getBeltSnapshot("Walker Langley")
	_check(int(belt.get("used", -1)) == _expectInt("belt", -1), "the belt reservation count is restored")
	var expectedMoves: Array = _expectString("moves", "").split("|", false)
	_check(Party.party["Walker Langley"]["moves"] == expectedMoves, "the selected Move loadout is restored (%s)" % str(Party.party["Walker Langley"]["moves"]))
	_check(Party.getFightData("Walker Langley").moves == expectedMoves, "the restored loadout resolves against the real class grants")
	var expectedFormation: Array = []
	for token in _expectString("formation_indices", "").split("|", true):
		var memberIndex := int(str(token)) - 1
		if memberIndex >= 0 and memberIndex < MEMBER_ORDER.size():
			expectedFormation.append(MEMBER_ORDER[memberIndex])
	_check(Party.formation == expectedFormation, "the custom formation and full column order restore exactly")
	var expectedDepartedCount := _expectInt("departed_count", 0)
	var exportedParty: Dictionary = Party.exportState()
	var restoredModifiers: Array[Dictionary] = Party.getEventModifierSnapshot()
	_check(restoredModifiers.size() == _expectInt("modifier_count", -1), "journey modifier instances restore exactly (%d)" % restoredModifiers.size())
	_check(int(exportedParty.nextEventModifierNumber) == _expectInt("modifier_next", -1), "the journey modifier counter restores so future ids stay unique")
	var partyModifierRestored := false
	var archivedMemberModifierRestored := false
	for modifier in restoredModifiers:
		if str(modifier.definition_id) == "shaken" and str(modifier.scope) == "party" and str(modifier.member) == "" and int(modifier.remaining_shootouts) == 1:
			partyModifierRestored = true
		if str(modifier.definition_id) == "steady_hands" and str(modifier.scope) == "member" and str(modifier.member) == "Gwyneth Remington" and int(modifier.remaining_shootouts) == 2:
			archivedMemberModifierRestored = true
	_check(partyModifierRestored, "the party-scope journey modifier and its duration restore")
	_check(archivedMemberModifierRestored, "the archived-member journey modifier stays saved and dormant")
	_check(EventModifierProjectorScript.totalFor(Party.getFightData("Walker Langley").eventStatModifiers, "highTailin") == -2, "the restored party modifier projects into combat stats")
	_check(exportedParty.departedMembers.keys().size() == expectedDepartedCount, "the archived member count restores")
	for token in _expectString("departed_indices", "").split("|", false):
		var memberIndex := int(str(token)) - 1
		if memberIndex >= 0 and memberIndex < MEMBER_ORDER.size():
			var memberKey: String = str(MEMBER_ORDER[memberIndex])
			_check(exportedParty.departedMembers.has(memberKey), "departed member '%s' is restored in the archive" % memberKey)
			_check(!Party.party.has(memberKey), "departed member '%s' is not available" % memberKey)
	var expectedMemberKeys: Array = [MEMBER_ORDER[0], MEMBER_ORDER[2], MEMBER_ORDER[3], MEMBER_ORDER[4]]
	_check(Party.party.size() == _expectInt("members", -1), "the available roster is restored (%d members)" % Party.party.size())
	for memberKey in expectedMemberKeys:
		_check(Party.isRecruited(str(memberKey)), "recruited member '%s' is restored" % memberKey)
		_check(!Party.getFightData(str(memberKey)).is_empty(), "restored member '%s' fields a fight loadout" % memberKey)
	var weapon = Party.party["Walker Langley"]["equipment"].get("weapon", {})
	_check(str(weapon.get("definitionId", "")) == _expectString("weapon", ""), "the equipped granting weapon is restored")
	_check(weapon.get("grantedMoves", []) == ["Sharp Shot"], "the equipment grant data survives the restart")
	var ids := {}
	var duplicate := false
	for entryValue in Party.inventory:
		var instanceId := str((entryValue as Dictionary).get("instanceId", ""))
		if ids.has(instanceId):
			duplicate = true
		ids[instanceId] = true
	_check(!duplicate, "carried instance ids stay unique after the restart")
	for reservation in belt.get("entries", []):
		_check(ids.has(str(reservation.get("instanceId", ""))), "every restored reservation references a carried stack")

	var expectedPosition := Vector2(_expectFloat("pos_x", 0.0), _expectFloat("pos_y", 0.0))
	var positionInfo: Dictionary = Overworld.getOverworldMapPosition()
	_check(positionInfo.get("world_position", Vector2.ZERO) == expectedPosition, "the exact Overworld position is restored (%s)" % str(positionInfo.get("world_position")))
	var coordinates := OverworldCoordinates.makeHeadless()
	var expectedCell := coordinates.cellToChunkTile(coordinates.worldToCell(expectedPosition))
	coordinates.dispose()
	_check(Overworld.spawnChunk == expectedCell.chunk and Overworld.spawnTile == expectedCell.tile, "re-entry is anchored on the restored position's cell")

	if resumeMode == "wfc_location":
		await _verifyGeneratedContinue()
	elif resumeMode == "expedition":
		await _verifyExpeditionContinue()

	await _cleanup()
	_writeLog()
	if failures == 0:
		print("RESTART VERIFY: ALL CHECKS PASSED")
	else:
		print("RESTART VERIFY: %d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _cleanup() -> void:
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null
	var generated = get_tree().root.get_node_or_null("GeneratedLocations")
	if generated != null and generated.has_method("releaseAllStaticSessions"):
		generated.releaseAllStaticSessions()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


## Continue must regenerate the same vegetation after a real process restart. The
## parent wrote the expected production record before saving; this process loads
## the restored session and compares the freshly generated chunk.
func _verifyGeneratedContinue() -> void:
	var expected = null
	var vegetationPath := _expectString("vegetation", "")
	_check(vegetationPath.begins_with("user://test-runs/"), "the vegetation reference path is test-owned")
	if FileAccess.file_exists(vegetationPath):
		expected = JSON.parse_string(FileAccess.get_file_as_string(vegetationPath))
	_check(expected is Dictionary and !str(expected.get("canonical", "")).is_empty(), "the pre-restart vegetation reference is readable")
	if !(expected is Dictionary):
		return
	var expectedChunk = GeneratedLocationSession.parseCell(str(expected.get("chunk", "")))
	_check(expectedChunk != null, "the pre-restart vegetation reference names its chunk")
	if expectedChunk == null:
		return

	var manager = SceneManagerScene.instantiate()
	manager.initialScene = ""
	manager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(manager)
	var attachDeadline := Time.get_ticks_msec() + 5000
	while is_instance_valid(manager) and !manager.is_inside_tree() and Time.get_ticks_msec() < attachDeadline:
		await get_tree().process_frame
	await get_tree().process_frame
	_check(is_instance_valid(manager) and manager.is_inside_tree(), "the fresh process attaches a production SceneManager")
	if !is_instance_valid(manager) or !manager.is_inside_tree():
		return
	_check(manager.hasValidSave(), "the fresh process still reports the generated save")
	_check(manager.continueGame(), "production Continue accepts the generated resume")
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if manager.currentSceneKey == "wfc_location" and !manager.transitioning:
			break
		await get_tree().process_frame
	_check(manager.currentSceneKey == "wfc_location" and !manager.transitioning, "Continue enters the generated Location scene")
	var scene = manager.get_current_scene()
	if scene == null:
		_check(false, "Continue returns a generated Location scene")
		manager.queue_free()
		await get_tree().process_frame
		return
	var readyDeadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < readyDeadline and (
		is_instance_valid(scene) and (!scene.isResumeReady() or !scene.generatedChunks.has(expectedChunk))
	):
		await get_tree().process_frame
	_check(is_instance_valid(scene) and scene.isResumeReady(), "the freshly loaded generated Location becomes resume-ready")
	_check(is_instance_valid(scene) and scene.currentChunk == expectedChunk, "the fresh process restores the recorded chunk")
	if is_instance_valid(scene) and scene.generatedChunks.has(expectedChunk):
		var vegetation: Array = scene.generatedChunks[expectedChunk].get("vegetation", [])
		_check(!vegetation.is_empty(), "the restored chunk regenerates vegetation")
		_check(Characterization.canonical(vegetation) == str(expected.canonical), "the restarted process reproduces the exact vegetation")
		var blocking := 0
		for entryValue in vegetation:
			var vegetationEntry: Dictionary = entryValue
			if !bool(vegetationEntry.get("blocking", false)):
				continue
			var vegetationTile: Vector2i = vegetationEntry.get("tile", Vector2i(-1, -1))
			if !Geometry.isInside(vegetationTile, scene.chunkSize):
				continue
			blocking += 1
		var activeBlocking := 0
		var activeDecorations := 0
		for object in scene.get_node("Entities/OutdoorObjects").get_children():
			if object.hitboxEnabled:
				activeBlocking += 1
			else:
				var collision = object.get_node_or_null("CollisionShape2D")
				if collision != null and !collision.disabled:
					activeDecorations += 1
		_check(activeBlocking == blocking, "every restored in-grid blocking vegetation object keeps its active collider (%d of %d)" % [
			activeBlocking, blocking,
		])
		_check(activeDecorations == 0, "restored decorative vegetation has no active collider")
	manager.queue_free()
	await manager.tree_exited
	await get_tree().process_frame


## Continue is exercised in this fresh process, not just the serialized domains:
## the production manager must instantiate the descriptor's shared herb scene.
func _verifyExpeditionContinue() -> void:
	var manager = SceneManagerScene.instantiate()
	manager.initialScene = ""
	manager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(manager)
	var attachDeadline := Time.get_ticks_msec() + 5000
	while is_instance_valid(manager) and !manager.is_inside_tree() and Time.get_ticks_msec() < attachDeadline:
		await get_tree().process_frame
	await get_tree().process_frame
	_check(is_instance_valid(manager) and manager.is_inside_tree(), "the fresh process attaches a production SceneManager")
	if !is_instance_valid(manager) or !manager.is_inside_tree():
		return
	_check(manager.hasValidSave(), "the fresh process still reports the expedition save")
	_check(manager.continueGame(), "production Continue accepts the expedition resume")
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if manager.currentSceneKey == "wfc_location" and !manager.transitioning:
			break
		await get_tree().process_frame
	_check(manager.currentSceneKey == "wfc_location" and !manager.transitioning, "Continue enters the generated Location scene")
	var scene = manager.get_current_scene()
	_check(scene != null and scene.name == "ClearwaterGroveExpedition", "Continue instantiates the shared ClearwaterGroveExpedition scene")
	if scene == null:
		manager.queue_free()
		await get_tree().process_frame
		return
	var readyDeadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < readyDeadline and is_instance_valid(scene) and !scene.isResumeReady():
		await get_tree().process_frame
	_check(is_instance_valid(scene) and scene.isResumeReady(), "the freshly loaded herb Location becomes resume-ready")
	if is_instance_valid(scene):
		var expectedLocationId := _expectString("resume_location", "")
		var expectedSessionId := _expectString("resume_session", "")
		var expectedChunk = GeneratedLocationSession.parseCell(_expectString("resume_chunk", ""))
		var expectedHarvest := _expectString("resume_harvest", "")
		_check(str(scene.get_scene_file_path()).ends_with("/ClearwaterGroveExpedition.tscn"), "the loaded scene path is the shared descriptor path")
		_check(str(Locations.currentLocation) == expectedLocationId, "the loaded scene keeps the runtime Location id")
		_check(scene.currentChunk == expectedChunk, "the loaded scene starts in the recorded chunk")
		_check(scene.session != null and str(scene.session.instanceId) == expectedSessionId, "the loaded scene keeps the expedition session")
		_check(scene.session != null and scene.session.isHarvested(expectedHarvest), "the loaded scene keeps source depletion")
	manager.queue_free()
	await manager.tree_exited
	await get_tree().process_frame


func _partyResourceQuantity(definitionId: String) -> int:
	return Party.getResourceQuantity(definitionId)


func _writeLog() -> void:
	var path := _expectString("log", "")
	if path.is_empty():
		_check(false, "the verify process has a test-owned log path")
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "the verify process can write its test-owned log: %s" % path)
		return
	for line in lines:
		file.store_line(line)
	file.close()


func _expectString(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if text.begins_with(key + "="):
			return text.substr(key.length() + 1)
	return fallback


func _expectInt(key: String, fallback: int) -> int:
	return int(_expectString(key, str(fallback)))


func _expectFloat(key: String, fallback: float) -> float:
	return float(_expectString(key, str(fallback)))


func _check(condition: bool, message: String) -> void:
	if condition:
		lines.append("PASS: " + message)
		print("PASS: ", message)
	else:
		failures += 1
		lines.append("FAIL: " + message)
		printerr("FAIL: ", message)
