extends Node

## Scene-run validation for the authored Bank Robbery content
## (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md, B3): the 12 cutscene
## data contracts (names, positions, speakers, quest ownership, chains), their
## setting scenes, the gameplay Locations and their triggers, the two encounters
## and the Trail Return screen.

const ARC := "Bank Robbery"
const DATA_ROOT := "res://Data/Cutscenes/Bank Robbery/"
const STAGE_ROOT := "res://Location/Locations/Bank Robbery/"
const LOCATIONS_ROOT := "res://Location/Locations/"
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const TrailReturnScene = preload("res://UI/Trail Return/TrailReturn.tscn")
const RegistryScript = preload("res://Data/Actors/ActorAnimationRegistry.gd")

## Canonical cutscene name -> authored quest completion (empty for narrative beats).
const CUTSCENES := {
	"Arrival to Lazysprings": "arrive_in_lazysprings",
	"Talk at Saloon": "plan_the_continental_robbery",
	"Texas Freedom Ranch": "",
	"Texas Freedom Fight End": "",
	"Texas Freedom Escape": "",
	"Brewery After Money": "prepare_for_snakeflats",
	"Arrival at Snakeflats": "travel_to_snakeflats",
	"In the Bank": "rob_the_snakeflats_bank",
	"Outside Bank": "",
	"After Fight": "",
	"W G Leaves With Gwyneth": "",
	"After Robbery Saloon": "return_to_lazysprings",
}

const CHAINS := {
	"Texas Freedom Fight End": "Texas Freedom Escape",
	"In the Bank": "Outside Bank",
	"After Fight": "W G Leaves With Gwyneth",
}

var failures := 0


func _ready() -> void:
	_testCutsceneData()
	_testCutsceneActionAnimations()
	_testSettingScenes()
	_testGameplayLocations()
	_testEncounters()
	_testTriggerGates()
	await _testTrailReturnScreen()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _pascal(text: String) -> String:
	return text.capitalize().replace(" ", "")


func _cutsceneData(displayName: String) -> Dictionary:
	var path := DATA_ROOT + _pascal(displayName) + ".gd"
	if !ResourceLoader.exists(path):
		return {}
	var holder = load(path).new()
	var data: Dictionary = holder.data.duplicate(true)
	return data


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _testCutsceneData() -> void:
	print("--- Cutscene data contract ---")
	var registry = RegistryScript.new()
	var allowed := ["Gwyneth Remington", "Walker Langley", "Aiyana", "Manuel Cárdenas", "Morrison Branson", "Texas Freedom", "Snakeflats Sheriff", "Wyatt Garrett", "Bank Assistant", "Deputy"]
	for displayName in CUTSCENES:
		var data := _cutsceneData(displayName)
		_check(!data.is_empty(), "'%s' data exists" % displayName)
		if data.is_empty():
			continue
		var setting: Dictionary = data.get("setting", {})
		_check(str(setting.get("quest", "")) == ARC, "'%s' belongs to the Bank Robbery arc" % displayName)
		_check(!str(setting.get("location", "")).is_empty(), "'%s' authors its setting location" % displayName)
		var actors: Array = data.get("actors", [])
		_check(!actors.is_empty(), "'%s' declares its actors" % displayName)
		var seen := {}
		var names := []
		for actorValue in actors:
			var actor: Dictionary = actorValue
			var actorName := str(actor.get("name", ""))
			_check(allowed.has(actorName), "'%s' actor '%s' is canonical" % [displayName, actorName])
			_check(!seen.has(actorName), "'%s' declares '%s' once" % [displayName, actorName])
			_check(typeof(actor.get("position", null)) == TYPE_VECTOR2I, "'%s' actor '%s' has a position" % [displayName, actorName])
			_check(str(actor.get("type", "")) == "Named People", "'%s' actor '%s' uses the authored type" % [displayName, actorName])
			_check(registry.hasActor(_pascal(actorName)), "'%s' actor '%s' resolves through the animation registry" % [displayName, actorName])
			seen[actorName] = true
			names.append(actorName)
		_check(!seen.has("Law Keeper"), "'%s' has no separate Law Keeper actor" % displayName)
		var completed := []
		var wyatt_lines := 0
		var labeled := 0
		var reveal_seen := false
		for shotValue in data.get("shots", []):
			var shot: Dictionary = shotValue
			var objectType := str(shot.get("object", ""))
			_check(objectType != "action", "'%s' has no prose action shot" % displayName)
			if objectType == "dialog":
				var shotData: Dictionary = shot.get("data", {})
				var actorName := str(shotData.get("actor", ""))
				_check(seen.has(actorName), "'%s' dialog actor '%s' is declared" % [displayName, actorName])
				if actorName == "Wyatt Garrett":
					wyatt_lines += 1
					var label := str(shotData.get("speaker", ""))
					if label == "????":
						labeled += 1
					if str(shotData.get("text", "")).contains("Deputy Marshal"):
						reveal_seen = true
						_check(label.is_empty(), "'%s' reveal line shows the real name" % displayName)
					elif displayName == "Outside Bank" or !reveal_seen:
						_check(label == "????", "'%s' Wyatt line before the reveal is labelled ????" % displayName)
			elif objectType == "quest":
				var shotData: Dictionary = shot.get("data", {})
				if str(shotData.get("action", "")) == "complete_objective":
					completed.append(str(shotData.get("objective_id", "")))
					_check(str(shotData.get("quest_id", "")) == "bank_robbery", "'%s' completion targets Bank Robbery" % displayName)
		var expected: String = CUTSCENES[displayName]
		if expected.is_empty():
			_check(completed.is_empty(), "'%s' is narrative only" % displayName)
		else:
			_check(completed == [expected], "'%s' completes only '%s', got %s" % [displayName, expected, completed])
		if displayName == "Outside Bank":
			_check(wyatt_lines > 0 and labeled == wyatt_lines, "'%s' labels every Wyatt line ????" % displayName)
		elif displayName == "After Fight":
			_check(reveal_seen, "'%s' includes the Deputy Marshal reveal line" % displayName)
		if CHAINS.has(displayName):
			var chain: Dictionary = data.get("nextCutscene", {})
			_check(str(chain.get("name", "")) == str(CHAINS[displayName]), "'%s' chains to '%s'" % [displayName, CHAINS[displayName]])
			_check(!data.has("nextLocation"), "'%s' chained beat authors no hand-off" % displayName)
		else:
			_check(!data.has("nextCutscene"), "'%s' does not chain" % displayName)
			_check(_handoff(data) != null, "'%s' authors a hand-off" % displayName)
		if displayName == "Texas Freedom Ranch":
			var encounter: Dictionary = data.get("nextEncounter", {})
			_check(str(encounter.get("objectiveId", "")) == "get_horses_from_texas_freedom", "the confrontation beat hands off to the horses fight")
			_check(ResourceLoader.exists(str(encounter.get("encounterPath", ""))), "the hand-off names the authored standoff encounter")
			_check(str(encounter.get("origin", {}).get("sceneKey", "")) == "overworld", "the standoff returns to the Overworld")


## The authored hand-off block of a terminating beat: a scene/Location
## `nextLocation` or the ranch's `nextEncounter` Shootout hand-off.
## @return Dictionary the hand-off, or null when the beat authors neither
func _handoff(data: Dictionary):
	if data.get("nextLocation", null) is Dictionary:
		return data.get("nextLocation")
	if data.get("nextEncounter", null) is Dictionary:
		return data.get("nextEncounter")
	return null



## Every staged action animation must resolve to art the actor actually has, so a
## missing state never silently freezes an actor mid-blocking.
func _testCutsceneActionAnimations() -> void:
	print("\n--- Cutscene action animations ---")
	var registry = RegistryScript.new()
	for displayName in CUTSCENES:
		var data := _cutsceneData(displayName)
		for shot in data.get("shots", []):
			if str(shot.get("object", "")) != "animation":
				continue
			for animValue in shot.get("data", {}).get("animations", []):
				var anim: Dictionary = animValue
				var actorName := str(anim.get("actor", ""))
				var stateName := str(anim.get("animation", ""))
				var actorId := _pascal(actorName)
				var resolved: bool = registry.hasActor(actorId) and registry.getStates(actorId).has(stateName)
				_check(resolved, "'%s' stages '%s' with the authored '%s' state" % [displayName, actorName, stateName])


func _testSettingScenes() -> void:
	print("\n--- Cutscene setting scenes ---")
	for displayName in CUTSCENES:
		var path := "%s%s/%s.tscn" % [STAGE_ROOT, displayName, _pascal(displayName)]
		_check(ResourceLoader.exists(path), "'%s' setting scene exists" % displayName)
		if !ResourceLoader.exists(path):
			continue
		var scene = (load(path) as PackedScene).instantiate()
		_check(str(scene.get("cutsceneArc")) == ARC, "'%s' setting carries the Bank Robbery arc" % displayName)
		_check(scene.get_node_or_null("Fade/CanvasLayer/ColorRect") != null, "'%s' setting has the loader-required Fade" % displayName)
		if displayName == "In the Bank":
			_check(scene.get_node_or_null("Bank Safe") != null, "the bank setting has the safe prop")
			var explosion = scene.get_node_or_null("SafeExplosion")
			_check(explosion != null and explosion.has_method("restart"), "the bank setting has the particle explosion effect")
			_check(explosion != null and explosion.get("emitting") == false, "the explosion starts silent")
			var bankData := _cutsceneData("In the Bank")
			var explosionShot := false
			for shot in bankData.get("shots", []):
				var shotData: Dictionary = shot.get("data", {})
				if str(shot.get("object", "")) == "particles" and str(shotData.get("source", "")) == "setting" and str(shotData.get("node", "")) == "SafeExplosion":
					explosionShot = true
			_check(explosionShot, "the bank cutscene fires the SafeExplosion particle shot")
		_free_tree(scene)


func _free_tree(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		_free_tree(child)
	node.free()


func _testGameplayLocations() -> void:
	print("\n--- Bank Robbery gameplay Locations ---")
	var saloon = (load(LOCATIONS_ROOT + "Lazysprings Saloon/Lazysprings Saloon.tscn") as PackedScene).instantiate()
	_check(_has_cutscene(saloon, "Talk at Saloon"), "the saloon hosts the plan cutscene")
	_check(_has_cutscene(saloon, "After Robbery Saloon"), "the saloon hosts the return cutscene")
	_check(_trigger_has_gate(saloon, "After Robbery Saloon", "requiresObjectiveCompleted", "bank_robbery:escape_snakeflats"), "the saloon return beat is objective-gated")
	var saloonStreet = saloon.get_node_or_null("Street Door")
	_check(saloonStreet != null and str(saloonStreet.interactionPrompt) == "Leave Saloon", "the saloon street door prompts to leave")
	_check(saloonStreet != null and saloonStreet.get_node_or_null("FloatingIcon") != null and saloonStreet.get_node("FloatingIcon").icon != null, "the saloon street door shows its marker")
	_free_tree(saloon)

	var doorScene = (load("res://Nodes/Interaction/SceneDoor.tscn") as PackedScene).instantiate()
	var doorIcon = doorScene.get_node_or_null("FloatingIcon")
	_check(doorIcon != null and doorIcon.icon != null, "scene doors show the floating marker")
	_free_tree(doorScene)

	_check(!ResourceLoader.exists(LOCATIONS_ROOT + "Texas Freedom Ranch/Texas Freedom Ranch.tscn"), "the ranch authors no enterable Location")

	var snakeflats = (load(LOCATIONS_ROOT + "Snakeflats/Snakeflats.tscn") as PackedScene).instantiate()
	_check(_has_cutscene(snakeflats, "Arrival at Snakeflats"), "Snakeflats hosts the arrival cutscene")
	_check(_has_cutscene(snakeflats, "After Fight"), "Snakeflats hosts the after-fight cutscene")
	_check(_trigger_has_gate(snakeflats, "After Fight", "requiresObjectiveCompleted", "bank_robbery:escape_snakeflats"), "the escape beat is victory-gated")
	var sheriff = snakeflats.get_node_or_null("Sheriff Ambush")
	_check(sheriff != null and str(sheriff.objectiveId) == "escape_snakeflats", "the Sheriff encounter owns escape_snakeflats")
	_check(snakeflats.get_node_or_null("Bank Door") != null, "the bank door exists")
	var bankDoor = snakeflats.get_node_or_null("Bank Door")
	_check(bankDoor != null and _entry_beat(bankDoor.get("entryBeats"), "In the Bank") != null, "the bank door plays the robbery beat before loading")
	_free_tree(snakeflats)

	var bank = (load(LOCATIONS_ROOT + "Snakeflats Bank/Snakeflats Bank.tscn") as PackedScene).instantiate()
	_check(_has_cutscene(bank, "In the Bank"), "the bank hosts the robbery cutscene")
	_check(bank.get_node_or_null("Bank Safe") != null, "the bank has its safe prop")
	_free_tree(bank)

	var town = (load(LOCATIONS_ROOT + "Lazysprings/Lazysprings.tscn") as PackedScene).instantiate()
	var saloonDoor = town.get_node_or_null("Entities/SaloonDoor")
	_check(saloonDoor != null, "Lazysprings has exactly one saloon entrance at the saloon building")
	if saloonDoor != null:
		_check(str(saloonDoor.get("targetLocation")) == "Lazysprings Saloon", "the saloon building door opens the saloon")
		_check(str(saloonDoor.get("targetSceneKey")) == "pregenerated_location", "the saloon door is a scene door, not a vendor door")
		_check(str(saloonDoor.interactionPrompt) == "Enter Saloon", "the saloon building door prompts to enter")
		var saloonMarker = saloonDoor.get_node_or_null("FloatingIcon")
		_check(saloonMarker != null and saloonMarker.icon != null, "the saloon building door shows its marker")
		var saloonBeats: Array = saloonDoor.get("entryBeats")
		_check(_entry_beat(saloonBeats, "Talk at Saloon") != null, "the saloon door plays the plan beat before loading")
		var returnBeat: Dictionary = _entry_beat(saloonBeats, "After Robbery Saloon")
		_check(!returnBeat.is_empty() and str(returnBeat.get("requiresObjectiveCompleted", "")) == "bank_robbery:escape_snakeflats", "the saloon door carries the victory-gated return beat")
		_check(_entry_beats_resolve(saloonBeats), "the saloon entry beats resolve to authored cutscenes")
	_check(town.get_node_or_null("Entities/SaloonEntrance") == null, "the temporary spawn-edge saloon door is removed")
	_check(town.get_node_or_null("Entities/Vendors/SaloonDoor") == null, "no vendor door occupies the saloon building doorway")
	var join = town.get_node_or_null("Entities/BankRobberyJoin")
	_check(join != null and str(join.cutsceneName) == "Brewery After Money", "Lazysprings has the join trigger")
	_check(join != null and str(join.cutsceneArc) == ARC, "the join trigger selects the Bank Robbery arc")
	_free_tree(town)

	var chunkData = (load("res://Overworld/Overworld Chunks/#8#17.gd") as GDScript).new()
	var lazyspringsEntry: Dictionary = (chunkData.locations as Dictionary).get("Lazysprings", {})
	_check(str(lazyspringsEntry.get("arrivalCutscene", "")) == "Arrival to Lazysprings", "the town authors its one-shot arrival beat")
	_check(str(lazyspringsEntry.get("arrivalArc", "")) == ARC and str(lazyspringsEntry.get("arrivalRequiresQuestCompleted", "")) == "pistoleros_regroup", "the arrival beat selects the arc and prologue gate")
	_check(_entry_beat(lazyspringsEntry.get("entryBeats"), "Brewery After Money") != null, "the Lazysprings entry plays the join beat before loading")
	_check((chunkData.triggers as Dictionary).has("Bank Robbery Arrival"), "the approach trigger remains authored")
	chunkData.free()

	var ranchChunk = (load("res://Overworld/Overworld Chunks/#8#16.gd") as GDScript).new()
	var ranchEntry: Dictionary = (ranchChunk.locations as Dictionary).get("Texas Freedom Ranch", {})
	_check(_entry_beat(ranchEntry.get("entryBeats"), "Texas Freedom Ranch") != null, "the ranch Overworld entry plays its beat before the hand-off")
	_check(!ranchEntry.has("pregenerated"), "the ranch entry loads no Location")
	var ranchEncounter: Dictionary = ranchEntry.get("encounter", {})
	_check(str(ranchEncounter.get("objectiveId", "")) == "get_horses_from_texas_freedom", "the ranch anchor advances the horses objective")
	_check(ResourceLoader.exists(str(ranchEncounter.get("encounterPath", ""))), "the ranch anchor launches the authored standoff")
	var ranchAfterFight: Dictionary = (ranchChunk.triggers as Dictionary).get("Ranch After Fight", {})
	_check(str(ranchAfterFight.get("cutscene", "")) == "Texas Freedom Fight End", "the anchor plays the after-fight beat on return")
	_check(str(ranchAfterFight.get("requiresCutscene", "")) == "Texas Freedom Ranch", "the after-fight beat follows the confrontation")
	_check(str(ranchAfterFight.get("requiresObjectiveCompleted", "")) == "bank_robbery:get_horses_from_texas_freedom", "the after-fight beat is victory-gated")
	ranchChunk.free()
	var snakeChunk = (load("res://Overworld/Overworld Chunks/#9#17.gd") as GDScript).new()
	var snakeEntry: Dictionary = (snakeChunk.locations as Dictionary).get("Snakeflats", {})
	_check(_entry_beat(snakeEntry.get("entryBeats"), "Arrival at Snakeflats") != null, "the Snakeflats Overworld entry plays its beat before loading")
	snakeChunk.free()


func _has_cutscene(scene: Node, displayName: String) -> bool:
	for child in scene.find_children("*", "Area2D", true, false):
		if str(child.get("cutsceneName")) == displayName:
			return true
	return false


## One authored entry beat by cutscene name, or {}.
func _entry_beat(beats, beatName: String) -> Dictionary:
	if !(beats is Array):
		return {}
	for value in beats:
		if value is Dictionary and str(value.get("name", "")) == beatName:
			return value
	return {}


## Every entry beat must resolve to authored cutscene data under its arc.
func _entry_beats_resolve(beats) -> bool:
	if !(beats is Array):
		return false
	for value in beats:
		if !(value is Dictionary):
			return false
		var arc := str(value.get("arc", ""))
		var nameValue := str(value.get("name", ""))
		if arc.is_empty() or nameValue.is_empty():
			return false
		if !ResourceLoader.exists("res://Data/Cutscenes/%s/%s.gd" % [arc, nameValue.capitalize().replace(" ", "")]):
			return false
	return true


func _trigger_has_gate(scene: Node, displayName: String, property: String, expected: String) -> bool:
	for child in scene.find_children("*", "Area2D", true, false):
		if str(child.get("cutsceneName")) == displayName:
			return str(child.get(property)) == expected
	return false



func _testEncounters() -> void:
	print("\n--- Bank Robbery encounters ---")
	var freedom = load("res://Data/Shootout/Encounters/TexasFreedomStandoff.gd").new()
	var freedomData: Dictionary = freedom.data
	var condition: Dictionary = freedomData.get("winCondition", {})
	_check(str(condition.get("type", "")) == "survive_rounds" and int(condition.get("rounds", 0)) == 12, "the ranch fight survives 12 rounds")
	_check(bool(freedomData.get("loot", true)) == false, "the ranch fight pays no combat loot")
	var sheriff = load("res://Data/Shootout/Encounters/SnakeflatsSheriffAmbush.gd").new()
	var sheriffData: Dictionary = sheriff.data
	_check(str(sheriffData.get("winCondition", {}).get("type", "")) == "rout", "the Sheriff fight is a rout")
	_check(bool(sheriffData.get("loot", true)) == false, "the Sheriff fight pays no combat loot")
	if freedom is Node:
		freedom.free()
	if sheriff is Node:
		sheriff.free()


func _testTriggerGates() -> void:
	print("\n--- Trigger gates ---")
	Quests.loadCatalog(load(CATALOG_PATH))
	Quests.resetForNewGame()
	_check(!Cutscene.canTrigger({ "requiresQuestCompleted": "pistoleros_regroup" }), "the quest-entry gate is closed before the prologue")
	Quests.startQuest("pistoleros_regroup")
	for objectiveId in ["find_gwyneth", "find_aiyana", "find_manuel", "find_morrison", "regroup_pistoleros_of_santa_rose"]:
		Quests.completeObjective("pistoleros_regroup", objectiveId)
	_check(Cutscene.canTrigger({ "requiresQuestCompleted": "pistoleros_regroup" }), "the quest-entry gate opens after the prologue")
	_check(!Cutscene.canTrigger({ "requiresObjectiveCompleted": "bank_robbery:get_horses_from_texas_freedom" }), "the victory gate is closed before the fight")
	Quests.startQuest("bank_robbery")
	_check(!Cutscene.canTrigger({ "requiresCutscene": "Arrival to Lazysprings" }), "a follow-up gate is closed before its cutscene")
	Cutscene.resetForNewGame()
	Quests.resetForNewGame()



func _testTrailReturnScreen() -> void:
	print("\n--- Trail Return screen ---")
	Quests.loadCatalog(load(CATALOG_PATH))
	Quests.resetForNewGame()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	TrailExpedition.resetForNewGame()
	QuestFund.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	TrailExpedition.startExpedition("bank_robbery", 808, ["ClearwaterGroveExpedition1"])
	TrailExpedition.recordLoot("bank_robbery", 5, "herb_gathering")
	TrailExpedition.recordLoot("", 2, "trail_loot")
	var moneyBefore: int = int(Party.money)
	var screen = TrailReturnScene.instantiate()
	screen.townId = "Lazysprings"
	add_child(screen)
	await get_tree().process_frame
	_check(screen.confirmButton != null, "the Trail Return screen exposes its confirm action")
	screen.confirm()
	await get_tree().process_frame
	_check(QuestFund.getFund("bank_robbery") == 5, "the screen converts quest loot into the fund")
	_check(int(Party.money) == moneyBefore + 2, "the screen converts normal loot into Party money")
	_check(!TrailExpedition.hasExpedition(), "a confirmed return ends the expedition")
	Locations.enterTown("Lazysprings")
	Quests.resetForNewGame()
	if is_instance_valid(screen):
		screen.queue_free()
	await get_tree().process_frame
