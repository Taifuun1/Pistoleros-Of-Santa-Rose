extends Node

## Scene-run validation for larger Shootout outcome flows: an effect death with
## capacity overflow, an acknowledged Flee, a natural party-wipe Vamoose, and
## one-shot return cleanup back to the launch origin or last Town.
## Run as TestShootoutSceneFlow.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const RequestScript = preload("res://Shootout/EncounterRequest.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const CoordinatesScript = preload("res://Overworld/OverworldCoordinates.gd")
const PartyScript = preload("res://Globals/Party.gd")

const WILD_WEST_RAIDERS := "res://Data/Shootout/Encounters/WildWestRaiders.gd"

var failures := 0
var sceneManager: Node


func _ready() -> void:
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	sceneManager.fadeDuration = 0.05
	sceneManager.flairEntranceDuration = 0.0
	sceneManager.flairHoldDuration = 0.0
	sceneManager.flairExitDuration = 0.0
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	await _testEffectDeathOverflowReturn()
	await _testFleeReturn()
	await _testNaturalVamooseReturn()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _testEffectDeathOverflowReturn() -> void:
	print("\n--- Effect death, loot overflow and return cleanup ---")
	var originPosition: Vector2 = await _prepareOverworldTrail(100)
	_fillInventoryFull()
	_grantJourneyModifier(2)
	var inventoryBefore: Array = Party.inventory.duplicate(true)
	var shootout = await _launchFight(2468)
	if shootout == null:
		return
	var enemyNames: Array = shootout.turnManager.shootoutActors[Shootout.TEAM_ENEMY].keys()
	var partyNames: Array = shootout.turnManager.shootoutActors[Shootout.TEAM_PLAYER].keys()
	_check(enemyNames.size() >= 2 and partyNames.size() >= 1, "the encounter spawns both sides for the effect-death case")
	if enemyNames.is_empty() or partyNames.is_empty():
		return
	var victimName := str(enemyNames[0])
	var partyName := str(partyNames[0])
	var victim = shootout.getActor(victimName)
	var partyActor = shootout.getActor(partyName)
	_check(partyActor != null and (partyActor.eventStatModifiers as Array).size() == 1 and int(partyActor.eventStatModifiers[0].amount) == 1, "the real Shootout actor receives the projected journey modifier")
	shootout.effectManager.applyEffect(victimName, { "op": "apply_effect", "effect": "poison", "amount": int(victim.hp) + 5, "rounds": -1 }, partyName)
	shootout.effectManager.applyEffect(partyName, { "op": "apply_effect", "effect": "mark", "extraDamage": 2, "rounds": 2 }, victimName)
	_check(!shootout.effectManager.getEffects(victimName, "poison").is_empty(), "the victim carries the lethal poison")
	_check(!shootout.effectManager.getEffects(partyName, "mark").is_empty(), "the victim's mark is active before death")
	var partyHpBefore: int = int(partyActor.hp)
	shootout.effectManager.onRoundStart()
	_check(int(victim.hp) <= 0 and int(partyActor.hp) == partyHpBefore, "the poison tick kills only the afflicted enemy")
	shootout.checkForEffectDeaths()
	_check(!shootout.battleOver, "remaining enemies keep the battle running after an effect death")
	_check(!shootout.turnManager.shootoutActors[Shootout.TEAM_ENEMY].has(victimName), "the effect-killed actor leaves the side registry")
	_check(!shootout.turnManager.turnOrder.has(victimName), "the effect-killed actor leaves the turn order")
	_check(!shootout.effectManager.effects.has(victimName), "the effect-killed actor's own effects are cleared")
	_check(shootout.effectManager.getEffects(partyName, "mark").is_empty(), "a dead source's mark is pruned from survivors")
	await get_tree().process_frame
	_check(shootout.getActor(victimName) == null, "the effect-killed actor node is freed")

	shootout.battleOver = true
	shootout.presentFightResults({
		"winningSide": Shootout.TEAM_PLAYER,
		"fled": false,
		"outcome": "victory",
		"party": {},
		"rodeoLoot": {},
		"trailState": Locations.exportState(),
		"loot": { "money": 0, "items": [{ "definitionId": "paregoric", "itemType": "consumable", "quantity": 2 }] },
	})
	var overflow: Array = shootout.pendingEndResults.get("lootResult", {}).get("overflow", [])
	_check(overflow.size() == 1 and int(overflow[0].get("quantity", 0)) == 2, "the full inventory reports all overflow units on the result screen")
	_check(Party.inventory == inventoryBefore, "overflow acceptance leaves the full inventory untouched")
	_check(!shootout.endScreenAcknowledged, "overflow waits for result acknowledgment")
	_check(Party.getEventModifierSnapshot().size() == 1 and int(Party.getEventModifierSnapshot()[0].remaining_shootouts) == 2, "holding the result does not consume a journey modifier count")
	shootout._on_end_screen_continue_pressed()
	_check(Party.getEventModifierSnapshot().size() == 1 and int(Party.getEventModifierSnapshot()[0].remaining_shootouts) == 1, "acknowledging the completed Shootout consumes one count")
	shootout._on_end_screen_continue_pressed()
	_check(Party.getEventModifierSnapshot().size() == 1 and int(Party.getEventModifierSnapshot()[0].remaining_shootouts) == 1, "a duplicate result acknowledgement cannot consume another count")
	_check(await _awaitSceneKey("overworld"), "the acknowledged overflow result returns to the Overworld")
	await _assertOverworldReturn(originPosition, "overflow victory")


func _testFleeReturn() -> void:
	print("\n--- Flee result, injury cost and return cleanup ---")
	var originPosition: Vector2 = await _prepareOverworldTrail(100)
	_grantJourneyModifier(1)
	var inventoryBefore: Array = Party.inventory.duplicate(true)
	var moneyBefore: int = Party.money
	var injuryBefore: int = int(Party.party["Walker Langley"]["injuryDamage"])
	var shootout = await _launchFight(3579)
	if shootout == null:
		return
	shootout.playerHasControl = true
	shootout.playerAction = true
	_check(shootout.turnManager.canFlee(), "a Dust-up allows fleeing")
	shootout._on_shootout_ui_flee()
	_check(shootout.fled and shootout.battleOver, "the Flee action ends the fight as fled")
	var endResults: Dictionary = shootout.pendingEndResults
	_check(str(endResults.get("outcome", "")) == "fled", "the battle result records the fled outcome")
	_check(bool(endResults.get("fled", false)), "the result carries the fled flag")
	var loot: Dictionary = endResults.get("loot", {})
	_check(int(loot.get("money", -1)) == 0 and (loot.get("items", []) as Array).is_empty(), "a fled fight generates no loot")
	var injuryAfter: int = int(Party.party["Walker Langley"]["injuryDamage"])
	_check(injuryAfter > injuryBefore, "Flee applies the MxHp injury cost once")
	_check(Party.money == moneyBefore and Party.inventory == inventoryBefore, "Flee grants no money or items")
	_check(Party.getEventModifierSnapshot().size() == 1, "Flee keeps its journey modifier until the result is acknowledged")
	shootout._on_end_screen_continue_pressed()
	_check(Party.getEventModifierSnapshot().is_empty(), "acknowledging a completed Flee consumes one journey modifier count")
	shootout._on_end_screen_continue_pressed()
	_check(Party.getEventModifierSnapshot().is_empty(), "a duplicate Flee acknowledgement consumes nothing")
	_check(await _awaitSceneKey("overworld"), "the acknowledged Flee returns to the Overworld")
	_check(int(Party.party["Walker Langley"]["injuryDamage"]) == injuryAfter, "the Flee cost is not applied a second time")
	await _assertOverworldReturn(originPosition, "fled")


func _testNaturalVamooseReturn() -> void:
	print("\n--- Natural party-wipe Vamoose and return cleanup ---")
	await _prepareOverworldTrail(101)
	_grantJourneyModifier(1)
	var occupiedBefore: int = Party.inventory.size()
	var shootout = await _launchFight(4680)
	if shootout == null:
		return
	var partyNames: Array = shootout.turnManager.shootoutActors[Shootout.TEAM_PLAYER].keys()
	_check(partyNames.size() >= 1, "the party spawns for the Vamoose case")
	for actorName in partyNames:
		if shootout.battleOver:
			break
		var actor = shootout.getActor(str(actorName))
		if actor == null:
			continue
		actor.hp = 0
		shootout.turnManager.checkActorDead(actor)
	_check(shootout.battleOver, "the last party member falling ends the fight")
	_check(shootout.fightOutcome(Shootout.TEAM_ENEMY) == "vamoose", "a wiped party resolves the outcome as Vamoose")
	var endResults: Dictionary = shootout.pendingEndResults
	_check(str(endResults.get("outcome", "")) == "vamoose", "the result carries the Vamoose outcome")
	var loot: Dictionary = endResults.get("loot", {})
	_check(int(loot.get("money", -1)) == 0 and (loot.get("items", []) as Array).is_empty(), "Vamoose pays no fight loot")
	_check(Party.money == 101, "Vamoose settlement waits for result acknowledgment")
	_check(Party.getEventModifierSnapshot().size() == 1, "Vamoose keeps its journey modifier until the result is acknowledged")
	shootout._on_end_screen_continue_pressed()
	_check(Party.getEventModifierSnapshot().is_empty(), "acknowledging a completed Vamoose consumes one journey modifier count")
	shootout._on_end_screen_continue_pressed()
	_check(Party.getEventModifierSnapshot().is_empty(), "a duplicate Vamoose acknowledgement consumes nothing")
	_check(await _awaitSceneKey("pregenerated_location"), "Vamoose returns to the last Town interior")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(str(Locations.currentLocation) == "Lazysprings" and Locations.getLastTownId() == "Lazysprings", "the last Town is the Vamoose destination")
	_check(!Locations.isOnTrail(), "Vamoose ends the Trail")
	_check(Party.money == 50, "Vamoose halves Party money once")
	var expectedRemaining: int = occupiedBefore - PartyScript.vamooseLossCount(occupiedBefore)
	_check(Party.inventory.size() == expectedRemaining, "Vamoose removes the authored occupied-stack count once")
	_check(!sceneManager.hasPendingShootout(), "the Vamoose return context is consumed once")
	_check(Shootout.pendingRequest == null, "no Shootout request survives the Vamoose return")
	_check(!sceneManager.transitioning, "the Vamoose return finishes its transition")


func _prepareOverworldTrail(money: int) -> Vector2:
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Overworld.resetForNewGame()
	Quests.resetForNewGame()
	Party.money = money
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for a Shootout scene-flow case")
	await get_tree().process_frame
	await get_tree().process_frame
	var player = sceneManager.get_current_scene().get_node_or_null("Actors/PlayerOverworldActor")
	_check(player != null, "the Overworld player exists before the launch")
	return player.global_position if player != null else Vector2.ZERO


func _launchFight(seedValue: int):
	var request = RequestScript.make({
		"encounterPath": WILD_WEST_RAIDERS,
		"zoneId": "wild_west",
		"source": "overworld_event",
		"sourceId": "scene_flow_test",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": seedValue,
	}, ZoneCatalogScript.new(), Locations)
	_check(request.isValid(), "the scene-flow request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the scene-flow launch")
	if !await _awaitSceneKey("shootout"):
		_check(false, "the Shootout scene loads")
		return null
	await get_tree().process_frame
	return sceneManager.get_current_scene()


func _grantJourneyModifier(remainingShootouts: int) -> void:
	var result: Dictionary = Party.applyEventTransaction({
		"money": 0, "items": [], "consume_resources": [],
		"modifiers": [{
			"definition_id": "steady_hands", "scope": "party", "member": "",
			"remaining_shootouts": remainingShootouts, "source_id": "test:scene_flow",
		}],
	})
	_check(bool(result.get("success", false)), "the scene-flow journey modifier grants: %s" % str(result))


func _fillInventoryFull() -> void:
	Party.inventory = []
	Party._nextInstanceNumber = 1
	for index in Party.INVENTORY_CAPACITY:
		Party.inventory.append({
			"instanceId": "full_%d" % index,
			"definitionId": "paregoric",
			"itemType": "consumable",
			"quantity": 5,
		})
	for memberName in Party.party:
		Party.party[memberName]["beltReservations"] = []


func _assertOverworldReturn(originPosition: Vector2, label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var returned = sceneManager.get_current_scene().get_node_or_null("Actors/PlayerOverworldActor")
	var coordinates = CoordinatesScript.makeHeadless()
	var originChunkTile: Dictionary = coordinates.cellToChunkTile(coordinates.worldToCell(originPosition))
	var expectedPosition: Vector2 = coordinates.chunkTileToWorld(originChunkTile["chunk"], originChunkTile["tile"])
	coordinates.dispose()
	_check(returned != null and returned.global_position.distance_to(expectedPosition) < 0.01, "%s returns to the exact originating tile center" % label)
	_check(!sceneManager.hasPendingShootout(), "%s consumes its return context once" % label)
	_check(Shootout.pendingRequest == null, "%s leaves no pending Shootout request" % label)
	_check(!sceneManager.transitioning, "%s finishes its return transition" % label)


func _awaitSceneKey(sceneKey: String, maxFrames := 900) -> bool:
	for _index in maxFrames:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _cleanup() -> void:
	OverworldEvents.resetEventState()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Overworld.resetForNewGame()
	Party.resetForNewGame()
	if is_instance_valid(sceneManager):
		var manager = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	await get_tree().process_frame
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null
	await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)