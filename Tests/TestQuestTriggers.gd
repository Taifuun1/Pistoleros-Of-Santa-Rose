extends Node

## Scene-run validation for cutscene quest shots and Pistoleros Regroup
## progression data. Runs as a scene because the shots call the Quests autoload.

const CutsceneScript = preload("res://Cutscenes/Cutscene.gd")
const QuestObjectiveDefinitionScript = preload("res://Data/Quests/QuestObjectiveDefinition.gd")
const QuestDefinitionScript = preload("res://Data/Quests/QuestDefinition.gd")
const QuestCatalogScript = preload("res://Data/Quests/QuestCatalog.gd")
const SceneManagerScript = preload("res://Nodes/Scene Manager/SceneManager.gd")
const LocationInteractionDirectorScene = preload("res://Nodes/Interaction/LocationInteractionDirector.tscn")
const QuestEncounterTriggerScene = preload("res://Location/Entities/Quest/QuestEncounterTrigger.tscn")

const PRODUCTION_CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const CUTSCENE_DIR := "res://Data/Cutscenes/Pistoleros Regroup/"
const QUEST_ID := "pistoleros_regroup"
const RECRUIT_ORDER := ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]
const TUTORIAL_EXIT_CHUNK := Vector2i(8, 18)

## Location scene, expected cutscene trigger name (empty = none) and next exit.
## Littlehill Grove's onward exit is an Overworld exit (chunk/tile), not a
## Location swap.
const PROLOGUE_LOCATIONS := {
	"Finch Pond": {
		"path": "res://Location/Locations/Pistoleros Regroup/Finch Pond/FinchPond.tscn",
		"cutscene": "Finch Pond",
		"exit": "Pine Meadows",
	},
	"Pine Meadows": {
		"path": "res://Location/Locations/Pistoleros Regroup/Pine Meadows/PineMeadows.tscn",
		"cutscene": "Pine Meadows",
		"exit": "Great Fall Ridge",
	},
	"Great Fall Ridge": {
		"path": "res://Location/Locations/Pistoleros Regroup/Great Fall Ridge/GreatFallRidge.tscn",
		"cutscene": "Great Fall Ridge",
		"exit": "Blackberry Retreat",
	},
	"Blackberry Retreat": {
		"path": "res://Location/Locations/Pistoleros Regroup/Blackberry Retreat/BlackberryRetreat.tscn",
		"cutscene": "Blackberry Retreat",
		"exit": "Littlehill Grove",
	},
	"Littlehill Grove": {
		"path": "res://Location/Locations/Pistoleros Regroup/Littlehill Grove/LittlehillGrove.tscn",
		"cutscene": "Littlehill Grove",
		"exit": "",
		"overworld_exit": true,
	},
}

## Authored gameplay shots (quest/party), in order, at the end of each cutscene.
const EXPECTED_SHOTS := {
	"FinchPond.gd": [
		{ "object": "quest", "action": "start", "quest_id": QUEST_ID, "objective_id": "" },
	],
	"PineMeadows.gd": [
		{ "object": "party", "action": "recruit", "member": "Gwyneth Remington" },
		{ "object": "quest", "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "find_gwyneth" },
	],
	"GreatFallRidge.gd": [
		{ "object": "party", "action": "recruit", "member": "Aiyana" },
		{ "object": "quest", "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "find_aiyana" },
	],
	"BlackberryRetreat.gd": [
		{ "object": "party", "action": "recruit", "member": "Manuel Cárdenas" },
		{ "object": "quest", "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "find_manuel" },
	],
	"LittlehillGrove.gd": [
		{ "object": "party", "action": "recruit", "member": "Morrison Branson" },
		{ "object": "quest", "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "regroup_pistoleros_of_santa_rose" },
	],
}

## The prologue objective cleared by the real Littlehill Grove Shootout trigger.
const QUEST_ENCOUNTER := {
	"objective_id": "find_morrison",
	"encounter_path": "res://Data/Shootout/Encounters/LittlehillApproach.gd",
	"zone_id": "kipley_wilds",
	"trigger_path": "Interaction/LittlehillApproach",
}

## Cutscene file order must match the quest's objective order.
const EXPECTED_SHOT_FILES := [
	"FinchPond.gd",
	"PineMeadows.gd",
	"GreatFallRidge.gd",
	"BlackberryRetreat.gd",
	"LittlehillGrove.gd",
]

var failures := 0
var progressionSignals: Array[String] = []


func _ready() -> void:
	var productionCatalog = load(PRODUCTION_CATALOG_PATH)
	check(productionCatalog is QuestCatalog, "the production catalog loads as QuestCatalog")
	if !(productionCatalog is QuestCatalog):
		_finish(null)
		return

	await testProductionCutsceneShots(productionCatalog)
	await testLocationScenes()
	await testCutsceneAndExitGating(productionCatalog)
	await testNarrativeTransaction(productionCatalog)
	await testSilentPromptLabel()
	await testFullProgression(productionCatalog)
	await testQuestShotDispatch()
	await testPartyShotDispatch()
	await testPlayedCutsceneKeys()

	# Leave the autoload on the production catalog for any later test/run.
	Quests.loadCatalog(productionCatalog)
	_finish(productionCatalog)


func _finish(_productionCatalog) -> void:
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	printerr("CHECK FAILED: ", message)


func _makeCatalog() -> QuestCatalog:
	var first = QuestObjectiveDefinitionScript.new()
	first.objective_id = "first_objective"
	first.objective_text = "Do the first thing."
	first.history_text = "Did the first thing."
	var second = QuestObjectiveDefinitionScript.new()
	second.objective_id = "second_objective"
	second.objective_text = "Do the second thing."
	second.history_text = "Did the second thing."
	second.prerequisite_objective_ids.assign(["first_objective"])
	var definition = QuestDefinitionScript.new()
	definition.quest_id = "test_quest"
	definition.title = "Test Quest"
	definition.summary = "A test quest."
	definition.objectives.assign([first, second])
	var catalog = QuestCatalogScript.new()
	catalog.definitions.assign([definition])
	return catalog


func _entryById(entries: Array[Dictionary], questId: String) -> Dictionary:
	for entry in entries:
		if str(entry.get("quest_id", "")) == questId:
			return entry
	return {}


func _definitionById(catalog: QuestCatalog, questId: String) -> QuestDefinition:
	for definition in catalog.definitions:
		if definition != null and definition.quest_id == questId:
			return definition
	return null


func _currentObjectiveId() -> String:
	var entries: Array[Dictionary] = Quests.getQuestJournalEntries()
	for entry in entries:
		if entry["quest_id"] == "test_quest":
			var objectives: Array = entry.get("current_objectives", [])
			return str((objectives[0] as Dictionary).get("objective_id", "")) if !objectives.is_empty() else ""
	return ""


func testProductionCutsceneShots(productionCatalog: QuestCatalog) -> void:
	print("--- Production cutscene quest and party shots ---")
	var definition: QuestDefinition = _definitionById(productionCatalog, QUEST_ID)
	var completedObjectiveIds: Array[String] = []
	for fileName in EXPECTED_SHOT_FILES:
		var expectedShots: Array = EXPECTED_SHOTS[fileName]
		var path: String = CUTSCENE_DIR + fileName
		check(ResourceLoader.exists(path), "cutscene data '%s' exists" % fileName)
		if !ResourceLoader.exists(path):
			continue
		var cutsceneData = load(path).new().data
		check(cutsceneData is Dictionary, "cutscene data '%s' loads as a Dictionary" % fileName)
		if !(cutsceneData is Dictionary):
			continue
		var shots: Array = cutsceneData.get("shots", [])
		check(!shots.is_empty(), "cutscene '%s' has shots" % fileName)

		var gameplayShots: Array = []
		var firstGameplayShot := -1
		for index in shots.size():
			var shot = shots[index]
			if !(shot is Dictionary):
				continue
			var shotDictionary := shot as Dictionary
			var objectType := str(shotDictionary.get("object", ""))
			if objectType != "quest" and objectType != "party":
				continue
			if firstGameplayShot < 0:
				firstGameplayShot = index
			gameplayShots.append(shotDictionary)
		check(gameplayShots.size() == expectedShots.size(), "cutscene '%s' has %d gameplay shot(s), got %d" % [fileName, expectedShots.size(), gameplayShots.size()])
		check(firstGameplayShot >= 0 and firstGameplayShot + gameplayShots.size() == shots.size(), "cutscene '%s' gameplay shots are its final shots" % fileName)

		for index in mini(expectedShots.size(), gameplayShots.size()):
			var expected: Dictionary = expectedShots[index]
			var actual: Dictionary = gameplayShots[index]
			var data: Dictionary = actual.get("data", {})
			check(str(actual.get("object", "")) == str(expected["object"]), "cutscene '%s' shot %d is a %s shot" % [fileName, index, expected["object"]])
			check(str(data.get("action", "")) == str(expected["action"]), "cutscene '%s' shot %d action is '%s'" % [fileName, index, expected["action"]])
			if str(expected["object"]) == "party":
				check(str(data.get("member", "")) == str(expected["member"]), "cutscene '%s' shot %d recruits '%s'" % [fileName, index, expected["member"]])
				continue
			check(str(data.get("quest_id", "")) == str(expected["quest_id"]), "cutscene '%s' shot %d targets %s" % [fileName, index, expected["quest_id"]])
			var expectedObjectiveId := str(expected["objective_id"])
			if str(expected["action"]) == "complete_objective":
				check(str(data.get("objective_id", "")) == expectedObjectiveId, "cutscene '%s' shot %d objective is '%s'" % [fileName, index, expectedObjectiveId])
				check(definition.objectiveIndex(expectedObjectiveId) >= 0, "cutscene objective '%s' exists in the production quest" % expectedObjectiveId)
				completedObjectiveIds.append(expectedObjectiveId)

	var expectedObjectiveOrder := []
	for objective in definition.objectives:
		if objective.objective_id != str(QUEST_ENCOUNTER["objective_id"]):
			expectedObjectiveOrder.append(objective.objective_id)
	check(definition.objectiveIndex(str(QUEST_ENCOUNTER["objective_id"])) >= 0, "the quest-encounter objective exists in the production quest")
	check(completedObjectiveIds == expectedObjectiveOrder, "cutscene shots complete every objective except the Shootout-owned objective, got %s" % [completedObjectiveIds])
	var shotTriggerIndex := 0
	for index in expectedObjectiveOrder.size():
		if definition.objectiveIndex(str(expectedObjectiveOrder[index])) < definition.objectiveIndex(str(QUEST_ENCOUNTER["objective_id"])):
			shotTriggerIndex += 1
	var productionProgressionOrder := completedObjectiveIds.duplicate()
	productionProgressionOrder.insert(shotTriggerIndex, str(QUEST_ENCOUNTER["objective_id"]))
	var definitionOrder := []
	for objective in definition.objectives:
		definitionOrder.append(objective.objective_id)
	check(productionProgressionOrder == definitionOrder, "cutscene shots plus the quest trigger cover objectives in production order, got %s" % [productionProgressionOrder])


func testLocationScenes() -> void:
	print("\n--- Prologue location scenes ---")
	check(str(SceneManagerScript.TUTORIAL_START_LOCATION) == "Finch Pond", "New Game opens inside Finch Pond")
	check(SceneManagerScript.TUTORIAL_START_POSITION == Vector2i(275, 475), "the New Game start position is authored inside Finch Pond")
	for locationName in PROLOGUE_LOCATIONS:
		var expected: Dictionary = PROLOGUE_LOCATIONS[locationName]
		var path := str(expected["path"])
		check(ResourceLoader.exists(path), "location scene '%s' exists" % locationName)
		if !ResourceLoader.exists(path):
			continue
		var packed = load(path)
		check(packed is PackedScene, "location scene '%s' loads as a PackedScene" % locationName)
		if !(packed is PackedScene):
			continue
		var instance = packed.instantiate()
		check(instance.get_node_or_null("Fade") != null, "location '%s' has its fade" % locationName)

		var cutsceneName := str(expected["cutscene"])
		if !cutsceneName.is_empty():
			var trigger = instance.get_node_or_null("Cutscenes/%s/Cutscene" % cutsceneName)
			check(trigger != null, "location '%s' has its cutscene trigger" % locationName)
			if trigger != null:
				check(str(trigger.cutsceneName) == cutsceneName, "location '%s' trigger names '%s'" % [locationName, cutsceneName])
				if locationName == "Finch Pond":
					check(trigger.position == Vector2(SceneManagerScript.TUTORIAL_START_POSITION), "the Finch Pond cutscene triggers where New Game starts")

		var exitName := str(expected["exit"])
		if !exitName.is_empty():
			var exitNode = instance.get_node_or_null("Exits/%s/Exit" % exitName)
			check(exitNode != null, "location '%s' exits to '%s'" % [locationName, exitName])
			if exitNode != null:
				var exitToValue = exitNode.exitTo
				check(exitToValue is Dictionary, "location '%s' exit data is a Dictionary" % locationName)
				if exitToValue is Dictionary:
					var exitTo := exitToValue as Dictionary
					check(str(exitTo.get("location", "")) == exitName, "location '%s' exit target is '%s'" % [locationName, exitName])
					check(exitTo.has("playerPosition"), "location '%s' exit provides a player position" % locationName)

		var gatedExits := 0
		for node in instance.find_children("*", "Area2D", true, false):
			if !node.has_method("isUnlocked") or !(node.get("exitTo") is Dictionary):
				continue
			gatedExits += 1
			check(str(node.get("requiresCutscene")) == cutsceneName, "location '%s' exit '%s' waits for the '%s' cutscene" % [locationName, node.name, cutsceneName])
		check(gatedExits >= 1, "location '%s' has at least one cutscene-gated exit" % locationName)

		if locationName == "Littlehill Grove":
			var director = instance.get_node_or_null("Interaction/LocationInteractionDirector")
			check(director != null, "Littlehill Grove owns its interaction director")
			var trigger = instance.get_node_or_null(str(QUEST_ENCOUNTER["trigger_path"]))
			check(trigger != null, "Littlehill Grove owns the find-Morrison encounter trigger")
			if trigger != null:
				check(str(trigger.questId) == QUEST_ID, "the encounter trigger targets Pistoleros Regroup")
				check(str(trigger.objectiveId) == str(QUEST_ENCOUNTER["objective_id"]), "the encounter trigger owns find_morrison")
				check(str(trigger.encounterPath) == str(QUEST_ENCOUNTER["encounter_path"]), "the encounter trigger launches its authored encounter")
				check(str(trigger.zoneId) == str(QUEST_ENCOUNTER["zone_id"]), "the encounter trigger carries its authored Zone")
				check(str(trigger.interactionPrompt).is_empty(), "the encounter trigger shows no world-space quest label")
			check(bool(expected.get("overworld_exit", false)), "the last tutorial Location exits to the Overworld")
			var overworldExit = instance.get_node_or_null("Exits/Overworld/Exit")
			check(overworldExit != null, "Littlehill Grove owns its Overworld exit")
			if overworldExit != null:
				var exitTo: Dictionary = overworldExit.exitTo
				check(instance.isOverworldExit(exitTo), "the last exit data is an Overworld exit")
				check(str(overworldExit.get("requiresCutscene")) == "Littlehill Grove", "the Overworld exit waits for the final cutscene")
				check(Vector2i(exitTo.get("chunk", Vector2i(-1, -1))) == TUTORIAL_EXIT_CHUNK, "the last exit lands in chunk #8#18")
				check(typeof(exitTo.get("tile", null)) == TYPE_VECTOR2I, "the last exit authors a spawn tile")
				check(instance.applyOverworldExit(exitTo), "the last exit applies its Overworld spawn")
				check(Overworld.spawnChunk == TUTORIAL_EXIT_CHUNK, "the Overworld spawn chunk is #8#18, got %s" % [Overworld.spawnChunk])
				check(Overworld.spawnTile == Vector2i(exitTo.get("tile", Vector2i.ZERO)), "the Overworld spawn tile matches the authored exit")
				check(!instance.applyOverworldExit({ "overworld": true, "chunk": "nowhere" }), "a malformed Overworld exit changes nothing")
				Overworld.resetForNewGame()
		instance.free()


## A tutorial cutscene may only consume its beat while that beat's objective is
## current, and an exit only opens once its beat has played. These gates prevent
## the final cutscene from running before its Shootout or consuming a rejected
## completion.
func testCutsceneAndExitGating(productionCatalog: QuestCatalog) -> void:
	print("\n--- Cutscene and exit gating ---")
	check(Quests.loadCatalog(productionCatalog), "the production catalog loads for the gating test")
	Quests.resetForNewGame()
	check(Cutscene.canPlayCutscene("Finch Pond"), "the opening cutscene is live before the quest starts")
	check(Quests.startQuest(QUEST_ID), "the gating test starts the tutorial")
	for objectiveId in ["find_gwyneth", "find_aiyana", "find_manuel"]:
		check(Quests.completeObjective(QUEST_ID, objectiveId), "the gating test completes %s" % objectiveId)
	check(Quests.isObjectiveAvailable(QUEST_ID, str(QUEST_ENCOUNTER["objective_id"])), "find_morrison is available before the Shootout")
	check(!Cutscene.canPlayCutscene("Littlehill Grove"), "the final cutscene waits for find_morrison")
	check(!Cutscene.canPlayCutscene("Pine Meadows"), "a completed beat's cutscene is not live again")

	var packed = load(str(PROLOGUE_LOCATIONS["Littlehill Grove"]["path"]))
	var gatedLocation = packed.instantiate()
	add_child(gatedLocation)
	await get_tree().process_frame
	var wasPlayed = bool(Cutscene.playedCutscenes.get("Littlehill Grove", false))
	Cutscene.playedCutscenes["Littlehill Grove"] = false
	gatedLocation.playCutscene(null, "Littlehill Grove")
	check(!gatedLocation.playCutsceneNext, "a cutscene whose completion cannot apply stays inert")
	check(!bool(Cutscene.playedCutscenes["Littlehill Grove"]), "an inert trigger does not consume the cutscene")
	var director = gatedLocation.get_node_or_null("Interaction/LocationInteractionDirector")
	check(director != null and director.get_node_or_null("Prompt") == null, "an inert cutscene trigger shows no world-space quest label")
	check(director != null and director.iconAnchor != null and !director.iconAnchor.visible, "an unselected director keeps the interact icon hidden")
	var gatedExit = gatedLocation.get_node_or_null("Exits/Overworld/Exit")
	check(gatedExit != null and !gatedExit.isUnlocked(), "the Overworld exit stays locked before the final cutscene")
	gatedExit.playerNearby = true
	check(!gatedExit.canActivate(), "a locked exit is not an interaction target")
	check(!str(gatedExit.interactionPrompt).contains("Find Morrison."), "the locked exit does not duplicate the Journal objective")
	gatedLocation.free()

	check(Quests.completeObjective(QUEST_ID, str(QUEST_ENCOUNTER["objective_id"])), "the Shootout result advances to regroup")
	check(Cutscene.canPlayCutscene("Littlehill Grove"), "the final cutscene is live once regroup is current")
	Cutscene.playedCutscenes["Littlehill Grove"] = true
	check(!Cutscene.canPlayCutscene("Littlehill Grove"), "a played cutscene is no longer live")
	var unlockedLocation = packed.instantiate()
	var unlockedExit = unlockedLocation.get_node_or_null("Exits/Overworld/Exit")
	check(unlockedExit != null and unlockedExit.isUnlocked(), "the Overworld exit opens after the final cutscene plays")
	unlockedExit.playerNearby = true
	check(!unlockedExit.canActivate(), "an unlocked exit uses its automatic transition, not interaction")
	unlockedLocation.free()
	Cutscene.playedCutscenes["Littlehill Grove"] = wasPlayed


func _onProgressionSignal(questId: String) -> void:
	progressionSignals.append(questId)


## Played flags belong to the end of the cutscene, not its trigger. Idempotent
## shots are accepted, rejected shots block the commit, and the narrative payload
## audit catches effects missing from saved state.
func testNarrativeTransaction(productionCatalog: QuestCatalog) -> void:
	print("\n--- Transactional cutscene progress ---")
	await get_tree().process_frame
	check(Quests.loadCatalog(productionCatalog), "the production catalog loads for the transaction test")
	Quests.resetForNewGame()
	Party.resetForNewGame()
	Cutscene.resetForNewGame()
	Cutscene.cutsceneName = "Finch Pond"
	var handler = CutsceneScript.new()
	handler._playQuestShot({ "action": "start", "quest_id": QUEST_ID })
	check(!handler.narrativeFailed, "a valid start shot keeps the transaction healthy")
	check(Quests.isQuestKnown(QUEST_ID), "the start shot made the quest known")
	handler._commitNarrative()
	check(bool(Cutscene.playedCutscenes.get("Finch Pond", false)), "the cutting edge commits the played flag")
	check(!Cutscene.canPlayCutscene("Finch Pond"), "a committed cutscene is not live again")
	handler.free()

	var failed = CutsceneScript.new()
	Cutscene.cutsceneName = "Pine Meadows"
	failed._playQuestShot({ "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "missing_objective" })
	check(failed.narrativeFailed, "a rejected quest shot fails the transaction")
	failed._commitNarrative()
	check(!bool(Cutscene.playedCutscenes.get("Pine Meadows", false)), "a failed transaction consumes no played flag")
	failed.free()

	var state: Dictionary = Quests.exportState()
	var played := { "Finch Pond": true }
	check(Cutscene.narrativeErrors(played, state.get("states", {}), Party.party, Cutscene.cutsceneArc).is_empty(), "committed starter state passes the narrative audit")
	var brokenPlayed := { "Pine Meadows": true }
	check(!Cutscene.narrativeErrors(brokenPlayed, state.get("states", {}), Party.party, Cutscene.cutsceneArc).is_empty(), "a played beat with missing quest effects fails the audit")

	var idempotent = CutsceneScript.new()
	idempotent._playQuestShot({ "action": "start", "quest_id": QUEST_ID })
	check(!idempotent.narrativeFailed, "starting an already-known quest is idempotent")
	idempotent._playQuestShot({ "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "find_gwyneth" })
	check(!idempotent.narrativeFailed, "completing the current objective is accepted")
	idempotent._playQuestShot({ "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "find_gwyneth" })
	check(!idempotent.narrativeFailed, "replaying a completed objective is idempotent")
	idempotent.free()

	Cutscene.resetForNewGame()
	Party.resetForNewGame()
	Quests.resetForNewGame()


## A selected target shows the shared interact icon above the player instead of
## world-space prompt text, including targets with an empty interactionPrompt.
func testSilentPromptLabel() -> void:
	print("\n--- Interact icon replaces the world-space prompt ---")
	var host := Node2D.new()
	add_child(host)
	var director = LocationInteractionDirectorScene.instantiate()
	host.add_child(director)
	var player := Node2D.new()
	player.add_to_group("location_player")
	host.add_child(player)
	var trigger = QuestEncounterTriggerScene.instantiate()
	director.add_child(trigger)
	director.currentTarget = trigger
	trigger.playerActor = player
	director._updateInteractIcon()
	var icon = director.get_node_or_null("IconAnchor")
	check(str(trigger.interactionPrompt).is_empty(), "the quest encounter trigger keeps its empty interactionPrompt")
	check(director.get_node_or_null("Prompt") == null, "the director has no world-space prompt label")
	check(icon != null and icon.visible and icon.global_position.x == player.global_position.x and icon.global_position.y < player.global_position.y, "a selected target floats the interact icon above the player")
	trigger.interactionPrompt = "Clear the approach"
	director._updateInteractIcon()
	check(icon != null and icon.visible, "a named prompt uses the same interact icon")
	director.queue_free()
	host.queue_free()
	await get_tree().process_frame


func testFullProgression(productionCatalog: QuestCatalog) -> void:
	print("\n--- Full production progression ---")
	check(Quests.loadCatalog(productionCatalog), "the production catalog loads for the full run")
	Party.resetForNewGame()
	progressionSignals.clear()
	Quests.questStateChanged.connect(_onProgressionSignal)
	var handler = CutsceneScript.new()
	var recruited: Array[String] = []

	for fileName in EXPECTED_SHOT_FILES:
		if fileName == "LittlehillGrove.gd":
			check(Quests.getCurrentObjectiveId(QUEST_ID) == str(QUEST_ENCOUNTER["objective_id"]), "the Shootout objective precedes the final cutscene")
			check(Quests.completeObjective(QUEST_ID, str(QUEST_ENCOUNTER["objective_id"])), "the quest-encounter result completes its objective")
		var path: String = CUTSCENE_DIR + fileName
		var cutsceneData = load(path).new().data
		if !(cutsceneData is Dictionary):
			continue
		check(str(cutsceneData.get("music", "")) == "Thematic/Adventure/Adventure1", "'%s' uses the shared placeholder quest cutscene track" % fileName)
		var shots: Array = cutsceneData.get("shots", [])
		for shotValue in shots:
			if !(shotValue is Dictionary):
				continue
			var shot := shotValue as Dictionary
			var objectType := str(shot.get("object", ""))
			if objectType != "quest" and objectType != "party":
				continue
			handler.cutscene = { "shots": [shot] }
			handler.wait = false
			handler.advanceScene()
			var shotData: Dictionary = shot.get("data", {})
			if objectType == "party" and str(shotData.get("action", "")) == "recruit":
				recruited.append(str(shotData.get("member", "")))
		for marker in Quests.getCurrentMapMarkers():
			check(str(marker.get("quest_id", "")) != QUEST_ID, "the tutorial never publishes a map marker (after '%s')" % fileName)

	var entries: Array[Dictionary] = Quests.getQuestJournalEntries()
	check(entries.size() == 1, "the full run leaves only the completed tutorial, got %d" % entries.size())
	var tutorialEntry := _entryById(entries, QUEST_ID)
	check(str(tutorialEntry.get("status", "")) == "completed", "the full run completes Pistoleros Regroup")
	check((tutorialEntry.get("current_objectives", []) as Array).is_empty(), "the completed tutorial has no current objective")
	var history: Array = tutorialEntry.get("history", [])
	var historyIds := []
	for historyEntry in history:
		historyIds.append(historyEntry["objective_id"])
	var expectedIds := [
		"find_gwyneth",
		"find_aiyana",
		"find_manuel",
		"find_morrison",
		"regroup_pistoleros_of_santa_rose",
	]
	check(history.size() == 5, "the full run records five completed objectives, got %d" % history.size())
	check(historyIds == expectedIds, "the full run history is in objective order, got %s" % [historyIds])
	check(Quests.getCurrentMapMarkers().is_empty(), "the completed prologue has no follow-up quest or marker")

	check(recruited == RECRUIT_ORDER, "the chain recruits the four main-party members in order, got %s" % [recruited])
	for memberKey in RECRUIT_ORDER:
		check(Party.isRecruited(memberKey), "%s joined the party" % memberKey)
		var fightData: Dictionary = Party.getFightData(memberKey)
		check(!fightData.is_empty() and !(fightData.get("moves", []) as Array).is_empty(), "%s fields a fight loadout" % memberKey)
	check(Party.party.size() == 5, "the regrouped party holds Walker plus four recruits, got %d" % Party.party.size())
	check(progressionSignals.size() == 6, "the full run emits tutorial start and five completions, got %d" % progressionSignals.size())

	handler.cutscene = {
		"shots": [
			{ "object": "party", "data": { "action": "recruit", "member": "Morrison Branson" } },
			{ "object": "quest", "data": { "action": "complete_objective", "quest_id": QUEST_ID, "objective_id": "regroup_pistoleros_of_santa_rose" } },
		],
	}
	handler.advanceScene()
	entries = Quests.getQuestJournalEntries()
	check(entries.size() == 1 and (tutorialEntry.get("history", []) as Array).size() == 5, "replaying the final shots does not duplicate history")
	check(progressionSignals.size() == 6, "replaying the final shots emits no extra signal")

	Quests.questStateChanged.disconnect(_onProgressionSignal)
	handler.free()
	Party.resetForNewGame()


func testQuestShotDispatch() -> void:
	print("\n--- Quest shot dispatch ---")
	check(Quests.loadCatalog(_makeCatalog()), "the dispatch test catalog loads")
	var handler = CutsceneScript.new()
	handler.wait = false
	handler.cutscene = {
		"shots": [{ "object": "quest", "data": { "action": "start", "quest_id": "test_quest" } }],
	}
	handler.advanceScene()
	check(handler.wait == false, "a quest shot does not block the cutscene")
	check(_currentObjectiveId() == "first_objective", "the start shot makes the first objective current")

	handler.cutscene = {
		"shots": [{ "object": "quest", "data": { "action": "complete_objective", "quest_id": "test_quest", "objective_id": "first_objective" } }],
	}
	handler.advanceScene()
	check(_currentObjectiveId() == "second_objective", "a complete_objective shot advances the quest")
	check(handler.wait == false, "an advancing quest shot does not block the cutscene")

	handler.cutscene = {
		"shots": [{ "object": "quest", "data": { "action": "complete_objective", "quest_id": "test_quest", "objective_id": "missing_objective" } }],
	}
	handler.advanceScene()
	check(_currentObjectiveId() == "second_objective", "a rejected objective leaves progress unchanged")
	check(handler.wait == false, "a rejected objective does not block the cutscene")

	handler.cutscene = {
		"shots": [{ "object": "quest", "data": { "action": "not_a_real_action", "quest_id": "test_quest" } }],
	}
	handler.advanceScene()
	check(_currentObjectiveId() == "second_objective", "an unknown action leaves progress unchanged")
	check(handler.wait == false, "an unknown action does not block the cutscene")

	check(Quests.loadCatalog(_makeCatalog()), "the catalog reloads for the unknown-quest check")
	handler.cutscene = {
		"shots": [{ "object": "quest", "data": { "action": "start", "quest_id": "missing_quest" } }],
	}
	handler.advanceScene()
	check(Quests.getQuestJournalEntries().is_empty(), "an unknown quest is rejected without creating state")
	handler.free()


func testPartyShotDispatch() -> void:
	print("\n--- Party shot dispatch ---")
	Party.resetForNewGame()
	var handler = CutsceneScript.new()
	handler.wait = false
	handler.cutscene = {
		"shots": [{ "object": "party", "data": { "action": "recruit", "member": "Aiyana" } }],
	}
	handler.advanceScene()
	check(handler.wait == false, "a party shot does not block the cutscene")
	check(Party.isRecruited("Aiyana"), "a recruit shot adds the authored member")
	check(!Party.isRecruited("Gwyneth Remington"), "other members stay unrecruited")
	var again: Dictionary = Party.recruitMember("Aiyana")
	check(bool(again.get("success", false)) and str(again.get("reason", "")) == "already_recruited", "recruitment is idempotent")
	Party.party["Aiyana"]["injuryDamage"] = 2
	handler.cutscene = {
		"shots": [{ "object": "party", "data": { "action": "depart", "member": "Aiyana" } }],
	}
	handler.advanceScene()
	check(handler.wait == false and !handler.narrativeFailed, "a departure shot is accepted without blocking")
	check(!Party.isRecruited("Aiyana"), "a departure shot makes the member unavailable")
	check(bool(Party.departMember("Aiyana").get("success", false)) and Party.departMember("Aiyana").reason == "already_departed", "departure is idempotent")
	check(bool(Party.recruitMember("Aiyana").get("success", false)) and int(Party.party["Aiyana"]["injuryDamage"]) == 2, "the departed member restores through recruitment")
	var unknown: Dictionary = Party.recruitMember("Nobody")
	check(!bool(unknown.get("success", true)) and str(unknown.get("reason", "")) == "unknown_member", "an unknown member fails closed")
	handler.cutscene = {
		"shots": [{ "object": "party", "data": { "action": "teleport", "member": "Aiyana" } }],
	}
	handler.advanceScene()
	check(handler.wait == false, "an unknown party action does not block the cutscene")
	check(handler.narrativeFailed, "an unknown party action fails the narrative transaction")
	Party.resetForNewGame()
	check(!Party.isRecruited("Aiyana"), "New Game removes recruited members")
	check(Party.formation == ["Walker Langley", null, null, null] and Party.exportState().departedMembers.is_empty(), "New Game resets formation and the archive")
	handler.free()


func testPlayedCutsceneKeys() -> void:
	print("\n--- Played cutscene keys ---")
	var cutsceneAutoload = get_tree().root.get_node_or_null("Cutscene")
	check(cutsceneAutoload != null, "the Cutscene autoload is available")
	if cutsceneAutoload == null:
		return
	var actualKeys: Array = cutsceneAutoload.playedCutscenes.keys()
	actualKeys.sort()
	var expectedKeys := ["Blackberry Retreat", "Finch Pond", "Great Fall Ridge", "Littlehill Grove", "Pine Meadows"]
	expectedKeys.sort()
	check(actualKeys == expectedKeys, "playedCutscenes tracks the five Pistoleros Regroup cutscene names, got %s" % [actualKeys])
