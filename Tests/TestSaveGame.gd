extends Node

## Scene-run validation for the disk save service: payload assembly, schema and
## cross-reference audits, validate-before-commit rollback, format migration and
## atomic replacement.
## Run with: godot --headless --path . res://Tests/TestSaveGame.tscn

const SaveGameScript = preload("res://Globals/SaveGame.gd")
const PartyScript = preload("res://Globals/Party.gd")
const PokerScript = preload("res://Globals/Poker.gd")
const QuestsScript = preload("res://Globals/Quests.gd")
const CutsceneScript = preload("res://Globals/Cutscene.gd")
const LocationsScript = preload("res://Globals/Locations.gd")
const GeneratedLocationsScript = preload("res://Globals/GeneratedLocations.gd")
const QuestFundScript = preload("res://Globals/QuestFund.gd")
const TrailExpeditionScript = preload("res://Globals/TrailExpedition.gd")
const VendorsScript = preload("res://Globals/Vendors.gd")
const SuppliesScript = preload("res://Globals/Supplies.gd")
const DiscoveryScript = preload("res://Globals/Discovery.gd")
const OverworldScript = preload("res://Globals/Overworld.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const VendorCatalogScript = preload("res://Data/Vendors/VendorCatalog.gd")
const VendorPricingScript = preload("res://Data/Vendors/VendorPricing.gd")
const SecretMapDataScript = preload("res://Data/Overworld/SecretMapData.gd")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")

const QUEST_ID := "pistoleros_regroup"
const QUEST_CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const MAP_MANIFEST := "res://Data/Overworld/OverworldMapData.tres"
const ROOM_SCENE := "res://UI/Journal/Journal.tscn"
const PLAYER_POSITION := Vector2(1200.5, 2400.25)

var failures := 0
var storage = null
var contextNumber := 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	storage = TestStorage.new("TestSaveGame")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "test save service uses the isolated test storage root")
	testStorageGuard()
	testPayloadAssembly()
	testVendorFixedOfferSave()
	testVendorDiscoveryLifecycle()
	testRoundTrip()
	testMalformedRollback()
	testMigration()
	testResumeAndNarrative()
	testAtomicReplacementAndDelete()
	testSaveSlots()
	testSlotDirectoryIsolation()

	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	storage.cleanup()
	get_tree().quit(failures)


func testStorageGuard() -> void:
	print("--- Test storage deletion guard ---")
	var probe = TestStorage.new("Guard")
	_check(probe.isSafeRoot(), "a normal test root is safe to delete")
	var ownPath: String = str(probe.path("slots"))
	_check(probe.owns(ownPath), "the helper owns paths beneath its test root")
	_check(!probe.owns("user://saves/slot1.json"), "the helper does not own production slot paths")
	var originalRoot: String = str(probe.root)
	probe.root = "user://saves"
	_check(!probe.isSafeRoot(), "the production slot directory is not a safe test root")
	_check(!probe.removeOwned("user://saves"), "the helper refuses to remove production slot storage")
	probe.root = "user://test-runs/../saves"
	_check(!probe.isSafeRoot(), "path traversal cannot turn a test root into a production path")
	probe.root = originalRoot


func testPayloadAssembly() -> void:
	print("--- Payload assembly and schema audit ---")
	var context := _makeContext()
	for memberKey in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
		context.party.recruitMember(memberKey)
	context.party.departMember("Manuel Cárdenas")
	var payload: Dictionary = context.saveGame.exportPayload()
	_check(context.saveGame.validatePayload(payload).success, "a clean session with an archived member exports a valid payload")
	var serializedPayload := JSON.stringify(payload)
	_check(!serializedPayload.contains("minigamePoints"), "raw minigame points are absent from the save payload")
	_check(!serializedPayload.contains("collectedPanningMaterials"), "the removed panning counter is absent from the save payload")
	var expectedKeys := ["cutscene", "discovery", "expedition", "formatVersion", "fund", "generated_locations", "locations", "overworld", "party", "poker", "quests", "savedAt", "supplies", "vendors"]
	var actualKeys: Array = payload.keys()
	actualKeys.sort()
	_check(actualKeys == expectedKeys, "the payload carries exactly the domain and metadata keys, got %s" % str(actualKeys))

	var withTransient := payload.duplicate(true)
	withTransient["shootout"] = { "origin": "Lazysprings" }
	_check(context.saveGame.validatePayload(withTransient).reason == "invalid_state", "transient scene context in the payload is rejected")

	var withVector := payload.duplicate(true)
	withVector.overworld.position = Vector2(1, 2)
	_check(context.saveGame.validatePayload(withVector).reason == "invalid_state", "engine types (Vector2) are rejected as not JSON-safe")

	var withClaims := payload.duplicate(true)
	withClaims.discovery["claimedTargetIds"] = ["Snowline Cache"]
	_check(context.saveGame.validatePayload(withClaims).success, "the one-shot claim list passes the audit")
	var withDuplicateClaims := payload.duplicate(true)
	withDuplicateClaims.discovery["claimedTargetIds"] = ["Snowline Cache", "Snowline Cache"]
	_check(context.saveGame.validatePayload(withDuplicateClaims).reason == "invalid_state", "duplicate claims are rejected")
	var withClaimType := payload.duplicate(true)
	withClaimType.discovery["claimedTargetIds"] = [7]
	_check(context.saveGame.validatePayload(withClaimType).reason == "invalid_state", "non-string claims are rejected")

	var futureVersion := payload.duplicate(true)
	futureVersion.formatVersion = context.saveGame.SAVE_FORMAT_VERSION + 1
	_check(context.saveGame.validatePayload(futureVersion).reason == "invalid_state", "validatePayload only accepts the current format version")

	var missingDomain := payload.duplicate(true)
	missingDomain.erase("quests")
	_check(context.saveGame.validatePayload(missingDomain).reason == "invalid_state", "a missing required domain is rejected")

	var malformedPoker := payload.duplicate(true)
	malformedPoker.poker.players = []
	_check(context.saveGame.validatePayload(malformedPoker).reason == "invalid_state", "a malformed Poker player map is rejected")
	var negativePoker := payload.duplicate(true)
	negativePoker.poker.players["player2"]["money"] = -1
	_check(context.saveGame.validatePayload(negativePoker).reason == "invalid_state", "a negative Poker wallet is rejected")
	var badPokerRotation := payload.duplicate(true)
	badPokerRotation.poker.rotation["small_blind"] = 7
	_check(context.saveGame.validatePayload(badPokerRotation).reason == "invalid_state", "an out-of-range Poker rotation index is rejected")
	var transientPoker := payload.duplicate(true)
	transientPoker.poker["activeHand"] = { "cards": [] }
	_check(context.saveGame.validatePayload(transientPoker).reason == "invalid_state", "transient Poker hand state in the payload is rejected")

	var withUnknownResume := payload.duplicate(true)
	withUnknownResume.locations.resume.sceneKey = "cutscene"
	_check(context.saveGame.validatePayload(withUnknownResume).reason == "invalid_state", "an unresumable scene key is rejected")

	var withBadResumePosition := payload.duplicate(true)
	withBadResumePosition.locations.resume = { "sceneKey": "location", "location": { "location": "Pine Meadows", "playerPosition": { "x": "east", "y": 1 } }, "currentQuest": "Pistoleros Regroup" }
	_check(context.saveGame.validatePayload(withBadResumePosition).reason == "invalid_state", "a malformed resume position is rejected")

	var contradictory := payload.duplicate(true)
	contradictory.cutscene.playedCutscenes["Finch Pond"] = true
	_check(context.saveGame.validatePayload(contradictory).reason == "narrative_inconsistent", "a played cutscene without its quest effects is rejected")

	var duplicateIds := payload.duplicate(true)
	duplicateIds.party.inventory.append(duplicateIds.party.inventory[0].duplicate(true))
	_check(context.saveGame.validatePayload(duplicateIds).reason == "invalid_state", "duplicate carried instance ids are rejected")

	var overReserved := payload.duplicate(true)
	overReserved.party.members["Walker Langley"].beltReservations[0].quantity = 99
	_check(context.saveGame.validatePayload(overReserved).reason == "invalid_state", "a belt reservation larger than its stack is rejected")

	var orphanReservation := payload.duplicate(true)
	orphanReservation.party.members["Walker Langley"].beltReservations[0].instanceId = "not_carried"
	_check(context.saveGame.validatePayload(orphanReservation).reason == "invalid_state", "a reservation on an uncarried stack is rejected")

	var disarmed := payload.duplicate(true)
	disarmed.party.members["Walker Langley"].equipment.weapon = null
	_check(context.saveGame.validatePayload(disarmed).reason == "invalid_state", "a Party member without an equipped weapon is rejected")
	var missingWeapon := payload.duplicate(true)
	missingWeapon.party.members["Walker Langley"].equipment.erase("weapon")
	_check(context.saveGame.validatePayload(missingWeapon).reason == "invalid_state", "a missing Party weapon slot is rejected")

	var bankClash := payload.duplicate(true)
	bankClash.vendors.bank = [payload.party.inventory[0].duplicate(true)]
	_check(context.saveGame.validatePayload(bankClash).reason == "invalid_state", "a Bank entry that duplicates a carried id is rejected")

	var staleCycle := payload.duplicate(true)
	staleCycle.vendors.activeDepartureId = int(staleCycle.locations.trailDepartureId) + 1
	_check(context.saveGame.validatePayload(staleCycle).reason == "invalid_state", "a vendor cycle that disagrees with the Trail departure is rejected")
	var staleSuppliesCycle := payload.duplicate(true)
	staleSuppliesCycle.supplies.trailDepartureId = int(staleSuppliesCycle.locations.trailDepartureId) + 1
	_check(context.saveGame.validatePayload(staleSuppliesCycle).reason == "invalid_state", "a Supply cycle that disagrees with the Trail departure is rejected")
	var badSuppliesWagon := payload.duplicate(true)
	badSuppliesWagon.supplies.wagonDamageLevel = 9
	_check(context.saveGame.validatePayload(badSuppliesWagon).reason == "invalid_state", "a Supply payload with an invalid wagon level is rejected")
	var duplicateSupplyTrigger := payload.duplicate(true)
	duplicateSupplyTrigger.supplies.settledTriggerIds = ["prog:0:0", "prog:0:0"]
	_check(context.saveGame.validatePayload(duplicateSupplyTrigger).reason == "invalid_state", "duplicate settled Supply trigger ids are rejected")
	var unknownMealTarget := payload.duplicate(true)
	unknownMealTarget.supplies.activeMeal = {
		"sourceId": "meal:ghost", "definitionId": "camp", "partyLevel": 1,
		"effects": { "mxHp": 1 }, "targetMemberKeys": ["Ghost Member"],
		"remainingTiles": 100.0, "remainingShootouts": 4,
	}
	_check(context.saveGame.validatePayload(unknownMealTarget).reason == "invalid_state", "a Meal targeting an unknown member is rejected")
	var unknownLeisureTarget := payload.duplicate(true)
	unknownLeisureTarget.supplies.activeLeisure = [{
		"sourceId": "leisure:ghost", "instanceId": "ghost_item", "definitionId": "whiskey",
		"targetScope": "member", "member": "Ghost Member", "effects": { "sand": 2 },
		"cylinder": {}, "cylinderResult": {}, "remainingShootouts": 1,
	}]
	_check(context.saveGame.validatePayload(unknownLeisureTarget).reason == "invalid_state", "a member-targeted Leisure buff for an unknown member is rejected")

	var staleStock := payload.duplicate(true)
	staleStock.vendors.stock = { "test_gunsmith": { "departureId": 9, "stockSeed": 1, "offers": [] } }
	_check(context.saveGame.validatePayload(staleStock).reason == "invalid_state", "rolled stock from another departure cycle is rejected")

	var negativeFund := payload.duplicate(true)
	negativeFund.fund.funds = { "bank_robbery": -5 }
	_check(context.saveGame.validatePayload(negativeFund).reason == "invalid_state", "a negative quest fund is rejected")
	var unknownFundText := payload.duplicate(true)
	unknownFundText.fund.funds = { "not an id": 5 }
	_check(context.saveGame.validatePayload(unknownFundText).reason == "invalid_state", "a malformed fund quest id is rejected")
	var offTrailExpedition := payload.duplicate(true)
	offTrailExpedition.expedition.expedition = {
		"quest_id": "bank_robbery", "return_town_id": "Lazysprings", "seed": 7,
		"location_ids": ["ClearwaterGroveExpedition1"], "locations": [], "sessions": {},
		"visited": [], "cleared": [], "loot": [],
	}
	_check(context.saveGame.validatePayload(offTrailExpedition).reason == "invalid_state", "an active expedition Off Trail is rejected")
	var badLootExpedition := payload.duplicate(true)
	badLootExpedition.locations.onTrail = true
	badLootExpedition.expedition.expedition = {
		"quest_id": "bank_robbery", "return_town_id": "Lazysprings", "seed": 7,
		"location_ids": ["ClearwaterGroveExpedition1"], "locations": [], "sessions": {},
		"visited": ["ClearwaterGroveExpedition1"], "cleared": [],
		"loot": [{ "quest_id": "bank_robbery", "amount": 0, "source_id": "herb_gathering" }],
	}
	_check(context.saveGame.validatePayload(badLootExpedition).reason == "invalid_state", "a non-positive pending loot amount is rejected")

	var unknownRarity := payload.duplicate(true)
	unknownRarity.quests.currentMainQuestLevel = { "level": 2, "rarity": "mythic" }
	_check(context.saveGame.validatePayload(unknownRarity).reason == "invalid_state", "an unknown progression rarity is rejected")

	var duplicateMoves := payload.duplicate(true)
	duplicateMoves.party.members["Walker Langley"].moves = ["Sharp Shot", "Sharp Shot"]
	_check(context.saveGame.validatePayload(duplicateMoves).reason == "invalid_state", "a duplicate selected Move is rejected")

	var oversizedMoves := payload.duplicate(true)
	oversizedMoves.party.members["Walker Langley"].moves = ["Sharp Shot", "Hold Steady", "Duck Down", "Claw", "Sharp Shot"]
	_check(context.saveGame.validatePayload(oversizedMoves).reason == "invalid_state", "a selected Move list beyond the cap is rejected")

	_check(payload.party.members["Walker Langley"].moves == ["Sharp Shot", "Hold Steady"], "the payload records the member's selected Move loadout")

	var shortFormation := payload.duplicate(true)
	shortFormation.party.formation = ["Walker Langley"]
	_check(context.saveGame.validatePayload(shortFormation).reason == "invalid_state", "a Party formation without four slots is rejected")
	var incompleteFormation := payload.duplicate(true)
	incompleteFormation.party.formation[3] = null
	_check(context.saveGame.validatePayload(incompleteFormation).reason == "invalid_state", "an incomplete formation with four available members is rejected")
	var unknownFormationMember := payload.duplicate(true)
	unknownFormationMember.party.formation[0] = "Unknown Outlaw"
	_check(context.saveGame.validatePayload(unknownFormationMember).reason == "invalid_state", "a formation naming an unavailable member is rejected")
	var duplicateFormationMember := payload.duplicate(true)
	duplicateFormationMember.party.formation[1] = duplicateFormationMember.party.formation[0]
	_check(context.saveGame.validatePayload(duplicateFormationMember).reason == "invalid_state", "a duplicate formation member is rejected")
	var overlappingStores := payload.duplicate(true)
	overlappingStores.party.members["Manuel Cárdenas"] = overlappingStores.party.departedMembers["Manuel Cárdenas"].duplicate(true)
	_check(context.saveGame.validatePayload(overlappingStores).reason == "invalid_state", "overlapping current and archived members are rejected")
	var disarmedArchive := payload.duplicate(true)
	disarmedArchive.party.departedMembers["Manuel Cárdenas"].equipment.weapon = null
	_check(context.saveGame.validatePayload(disarmedArchive).reason == "invalid_state", "a disarmed archived member is rejected")
	_check(payload.party.departedMembers.has("Manuel Cárdenas"), "the payload records the complete departed member store")

	# Cylinder pattern payloads: canonical patterns and D-01 legacy scalars are
	# accepted; malformed shapes are rejected atomically by the schema audit.
	var patternPayload := payload.duplicate(true)
	patternPayload.party.inventory.append(_patternGear("pattern_duster", [1, 0, 1]))
	patternPayload.party.inventory.append(_patternGear("legacy_scalar_duster", 2))
	_check(context.saveGame.validatePayload(patternPayload).success, "canonical pattern and D-01 legacy scalar items validate")
	var target := _makeContext()
	var patternCommit: Dictionary = target.saveGame.commitPayload(patternPayload)
	_check(bool(patternCommit.get("success", false)), "pattern items commit through Party import: %s" % str(patternCommit))
	var restoredPatterns := {}
	for item in target.party.inventory:
		if item is Dictionary and str(item.get("instanceId", "")) in ["pattern_duster", "legacy_scalar_duster"]:
			restoredPatterns[str(item.instanceId)] = item.get("stats", {}).get("cylinderIncrease", null)
	_check(restoredPatterns.get("pattern_duster", null) == [1, 0, 1], "imported pattern is preserved without rerolling, got %s" % str(restoredPatterns.get("pattern_duster", null)))
	_check(restoredPatterns.get("legacy_scalar_duster", null) == 2, "legacy scalar survives import as descriptive data")
	_release(target)

	var badPatternLength := payload.duplicate(true)
	badPatternLength.party.inventory.append(_patternGear("bad_pattern_length", [1]))
	_check(context.saveGame.validatePayload(badPatternLength).reason == "invalid_state", "a pattern shorter than 2 is rejected")
	var badPatternValue := payload.duplicate(true)
	badPatternValue.party.inventory.append(_patternGear("bad_pattern_value", [4, 0]))
	_check(context.saveGame.validatePayload(badPatternValue).reason == "invalid_state", "a pattern value outside -3..3 is rejected")
	var badPatternType := payload.duplicate(true)
	badPatternType.party.inventory.append(_patternGear("bad_pattern_type", ["reload", 0]))
	_check(context.saveGame.validatePayload(badPatternType).reason == "invalid_state", "a pattern with a special-chamber string is rejected")
	var badPatternFloat := payload.duplicate(true)
	badPatternFloat.party.inventory.append(_patternGear("bad_pattern_float", [1.5, 0]))
	_check(context.saveGame.validatePayload(badPatternFloat).reason == "invalid_state", "a non-integer pattern value is rejected")
	var badAffixPattern := payload.duplicate(true)
	var badAffixGear := _patternGear("bad_affix_pattern", [1, 0])
	badAffixGear["prefix"] = { "name": "Deadeye's", "stat": "cylinderIncrease", "value": [9, 0] }
	badAffixPattern.party.inventory.append(badAffixGear)
	_check(context.saveGame.validatePayload(badAffixPattern).reason == "invalid_state", "a malformed pattern affix value is rejected")

	_release(context)


func testVendorFixedOfferSave() -> void:
	print("")
	print("--- Vendor fixed offers in save validation ---")
	var context := _makeContext()
	context.party.money = 1000
	var snapshot: Dictionary = context.vendors.getVendorSnapshot("test_gunsmith")
	_check(snapshot.success and snapshot.offers.size() == 7, "the fixture exposes rolled gear and four fixed offers")
	var oversell: Dictionary = context.vendors.buy("test_gunsmith", "gunpowder_stick", 9)
	_check(!oversell.success and oversell.reason == "invalid_quantity", "fixed consumable oversell is rejected")
	var gunpowderBuy: Dictionary = context.vendors.buy("test_gunsmith", "gunpowder_stick", 2)
	_check(gunpowderBuy.success and gunpowderBuy.totalPrice == 70, "fixed consumables buy in stacks of up to remaining stock")
	var lassoBuy: Dictionary = context.vendors.buy("test_gunsmith", "cowboy_lasso", 1)
	_check(lassoBuy.success and lassoBuy.totalPrice == 120, "the generated Cowboy Lasso buys for its fixed price")
	var payload: Dictionary = context.saveGame.exportPayload()
	_check(context.saveGame.validatePayload(payload).success, "a payload with generated lasso and fixed consumable offers validates")
	var target := _makeContext()
	var commit: Dictionary = target.saveGame.commitPayload(payload)
	_check(commit.success, "the fixed-offer payload commits: %s" % str(commit))
	var restored: Dictionary = target.vendors.getVendorSnapshot("test_gunsmith")
	var remaining := {}
	for offer in restored.get("offers", []):
		if str(offer.get("offerId", "")) == "gunpowder_stick":
			remaining = offer
	_check(int(remaining.get("stock", 0)) == 6 and str(remaining.get("item", {}).get("itemType", "")) == "consumable", "remaining fixed consumable stock survives save and restore")
	var restoredLasso := {}
	for item in target.party.inventory:
		if item is Dictionary and str(item.get("definitionId", "")) == "cowboy_lasso":
			restoredLasso = item
	_check(str(restoredLasso.get("itemType", "")) == "weapon" and str(restoredLasso.get("rarity", "")) == "common" and (restoredLasso.get("grantedMoves", []) as Array).has("Lasso"), "the generated lasso weapon survives save validation with its Lasso grant")
	var malformed: Dictionary = payload.duplicate(true)
	for offer in malformed.vendors.stock["test_gunsmith"].offers:
		if str(offer.get("offerId", "")) == "gunpowder_stick":
			offer["stock"] = 0
	_check(context.saveGame.validatePayload(malformed).reason == "invalid_state", "non-positive fixed stock is rejected by the save audit")
	_release(context)
	_release(target)


func testVendorDiscoveryLifecycle() -> void:
	print("")
	print("--- Vendor and discovery lifecycle through real SaveGame ---")
	var context := _makeContext()
	_dirtySession(context)
	_check(context.discovery.isRevealed("Snowline Cache") and context.discovery.isRevealed("Causeway Cache"), "using a bought frontier map reveals both frontier caches")
	_check(context.discovery.isMapFullyRevealed("frontier_cache_map"), "the used production map is fully revealed")
	var offersBefore: Array = context.vendors.getVendorSnapshot("test_gunsmith").offers.duplicate(true)
	context.locations.departForTrail()
	var offersAfter: Array = context.vendors.getVendorSnapshot("test_gunsmith").offers.duplicate(true)
	_check(!offersAfter.is_empty(), "a new Trail cycle keeps gunsmith stock available")
	_check(bool(context.vendors.deposit("nonexistent_weapon").success) == false, "depositing an unknown instance fails without mutating the Bank")
	var payload: Dictionary = context.saveGame.exportPayload()
	_check(context.saveGame.save().success, "the populated vendor/discovery session saves")

	var restored := _makeContext()
	_check(restored.saveGame.loadSave().success, "a fresh context loads the saved vendor/discovery session")
	_check(_capture(restored) == _capture(context), "vendor, discovery, Party, and departure state round-trip exactly")
	_check(_withoutSavedAt(restored.saveGame.exportPayload()) == _withoutSavedAt(payload), "export/import/export is stable")
	var baseline := _capture(restored)

	for missingKey in ["vendors", "discovery", "locations", "party"]:
		var partial := payload.duplicate(true)
		partial.erase(missingKey)
		var partialResult: Dictionary = restored.saveGame.commitPayload(partial)
		_check(!bool(partialResult.get("success", true)) and str(partialResult.get("reason", "")) == "invalid_state", "a payload missing '%s' is rejected" % missingKey)
		_check(_capture(restored) == baseline, "partial payload without '%s' leaves every domain untouched" % missingKey)
	var missingDeparture := payload.duplicate(true)
	missingDeparture.locations.erase("trailDepartureId")
	var missingDepartureResult: Dictionary = restored.saveGame.commitPayload(missingDeparture)
	_check(!bool(missingDepartureResult.get("success", true)) and str(missingDepartureResult.get("reason", "")) == "invalid_state", "a locations payload missing trailDepartureId is rejected")
	_check(_capture(restored) == baseline, "a missing departure id leaves every domain untouched")
	var badDeparture := payload.duplicate(true)
	badDeparture.locations.trailDepartureId = "nope"
	var departureResult: Dictionary = restored.saveGame.commitPayload(badDeparture)
	_check(!bool(departureResult.get("success", true)) and str(departureResult.get("reason", "")) == "invalid_state", "a non-integer departure id is rejected by SaveGame")
	_check(_capture(restored) == baseline, "an invalid departure payload leaves the session untouched")

	var moneyBefore := int(restored.party.money)
	var inventorySizeBefore: int = restored.party.inventory.size()
	restored.vendors.resetForNewGame(4242)
	restored.discovery.resetForNewGame()
	restored.locations.resetTrailDepartures()
	var fresh := _capture(restored)
	_check(restored.vendors.exportState().stock.is_empty() and restored.vendors.exportState().bank.is_empty(), "vendor-domain reset clears rolled stock and the Bank")
	_check(int(restored.vendors.exportState().baseSeed) == 4242 and int(restored.vendors.exportState().activeDepartureId) == 0, "vendor-domain reset installs the run seed and synchronizes the departure cycle")
	_check(restored.discovery.exportState().revealedIds.is_empty() and int(restored.locations.trailDepartureId) == 0, "vendor-domain reset clears discovery reveals and the Trail departure")
	_check(int(restored.party.money) == moneyBefore and restored.party.inventory.size() == inventorySizeBefore, "vendor/discovery domain resets do not touch Party state")
	_release(context)
	_release(restored)


func testRoundTrip() -> void:
	print("")
	print("--- Save, mutate and restore a full session ---")
	var context := _makeContext()
	_dirtySession(context)
	_check(context.saveGame.save().success, "a dirty session saves without errors")
	_check(FileAccess.file_exists(_savePath()), "save() writes the payload to the injected path")
	_check(context.saveGame.hasValidSave(), "the written save reads back as valid")
	_check(!FileAccess.file_exists(_savePath() + ".tmp") and !FileAccess.file_exists(_savePath() + ".bak"), "a completed save leaves no temp or backup file")
	var savedCapture := _capture(context)
	_check((savedCapture.party.members["Walker Langley"].moves as Array).size() == 3, "the saved session carries the activated class grant")
	var savedPayload: Dictionary = context.saveGame.exportPayload()
	var staticSnapshot: Dictionary = savedPayload.generated_locations.sessions.get("Clearwater Grove", {})
	_check(int(staticSnapshot.get("formatVersion", -1)) == 3 and staticSnapshot.get("chunkEventStates", {}).get("0,0", {}).get("arrival_action", "") == "event", "the save payload carries the format-3 static arrival plan")
	var malformedGeneratedEvent := savedPayload.duplicate(true)
	malformedGeneratedEvent.generated_locations.sessions["Clearwater Grove"].chunkEventStates["0,0"].allows_shootout = "yes"
	_check(context.saveGame.validatePayload(malformedGeneratedEvent).reason == "invalid_state", "a malformed static chunk event record is rejected by the save audit")
	var skipped: Dictionary = context.saveGame.save()
	_check(bool(skipped.get("skipped", false)), "an unchanged session is not rewritten")

	_resetToNewGame(context)
	context.party.money = 42
	_check(_capture(context) != savedCapture, "the session is dirty before the restore")

	var restored: Dictionary = context.saveGame.loadSave()
	_check(restored.success, "the stored payload restores: %s" % str(restored))
	_check(int(restored.get("migratedFrom", -1)) == context.saveGame.SAVE_FORMAT_VERSION, "a current-format file reports no migration")
	_check(_capture(context) == savedCapture, "every saved domain value survives the restart-shaped round trip")
	_check(int(context.fund.getFund("bank_robbery")) == 25, "the quest fund balance survives the restart-shaped round trip")
	_check(context.expedition.getExpeditionSeed() == 2468, "the active expedition seed survives the restart-shaped round trip")
	_check(int(context.expedition.getPendingLootTotal("bank_robbery")) == 7, "pending quest loot survives the restart-shaped round trip")
	_check(context.expedition.isLocationCleared("ClearwaterGroveExpedition1"), "the cleared generated Location survives the restart-shaped round trip")
	var restoredEventSession = context.generated.getStaticSession("Clearwater Grove")
	_check(restoredEventSession != null and bool(restoredEventSession.getChunkEventState(Vector2i(0, 0)).get("resolved", false)) and str(restoredEventSession.getChunkEventState(Vector2i(0, 0)).get("event_id", "")) == "quiet_spring", "the static chunk event plan survives save and restore")
	_check(context.party.getResourceQuantity("pelt") == 5 and context.party.getResourceQuantity("rock") == 2, "resource stacks survive the restart-shaped round trip")
	_check(context.party.getEventModifierSnapshot().size() == 1 and int(context.party.exportState().nextEventModifierNumber) == 2, "journey modifiers and their counter survive the restart-shaped round trip")
	_check(int(context.poker.players["player2"]["money"]) == 37, "the settled Poker stack survives the restart-shaped round trip")
	_check(context.poker.rotation == { "first_player": 2, "small_blind": 3, "big_blind": 0 }, "the Poker rotation survives the restart-shaped round trip")
	_check(context.poker.ai_reset_pending and context.poker.table_town_id == "Lazysprings", "the Poker sweep reset state survives the restart-shaped round trip")
	_check(JSON.stringify(_withoutSavedAt(context.saveGame.exportPayload())) == JSON.stringify(_withoutSavedAt(savedPayload)), "export/import/export is byte-stable")
	_release(context)


func testMalformedRollback() -> void:
	print("")
	print("--- Malformed files and rejected domains preserve the session ---")
	var context := _makeContext()
	_check(context.saveGame.save().success, "the baseline session saves")
	_resetToNewGame(context)
	_dirtySession(context)
	var baseline := _capture(context)

	_writeRaw("{ this is not json")
	_check(!context.saveGame.hasValidSave(), "a malformed file reports no valid save")
	_check(context.saveGame.loadSave().reason == "malformed_save", "a malformed file fails with a stable reason")
	_check(_capture(context) == baseline, "a malformed file leaves the session untouched")

	_writeRaw(JSON.stringify({ "formatVersion": context.saveGame.SAVE_FORMAT_VERSION + 1, "party": {} }))
	_check(context.saveGame.readPayload().reason == "unsupported_version", "a newer format version is refused")

	var payload: Dictionary = context.saveGame.exportPayload()
	var sentinel := payload.duplicate(true)
	sentinel.discovery.revealedIds = ["Missing Target"]
	_writeRaw(JSON.stringify(sentinel))
	_check(context.saveGame.loadSave().reason == "invalid_state", "a payload with an unknown reveal id is refused")
	_check(_capture(context) == baseline, "a refused payload never mutates the session")
	var modifierCases := []
	var staleCounter := payload.duplicate(true)
	staleCounter.party.eventModifiers = [{ "instance_id": "event_modifier_3", "definition_id": "steady_hands", "scope": "party", "member": "", "remaining_shootouts": 1, "source_id": "test" }]
	staleCounter.party.nextEventModifierNumber = 3
	modifierCases.append([staleCounter, "a modifier counter not above parsed ids"])
	var unknownDefinition := payload.duplicate(true)
	unknownDefinition.party.eventModifiers = [{ "instance_id": "event_modifier_1", "definition_id": "missing_modifier", "scope": "party", "member": "", "remaining_shootouts": 1, "source_id": "test" }]
	unknownDefinition.party.nextEventModifierNumber = 2
	modifierCases.append([unknownDefinition, "an unknown modifier definition"])
	var missingMember := payload.duplicate(true)
	missingMember.party.eventModifiers = [{ "instance_id": "event_modifier_1", "definition_id": "steady_hands", "scope": "member", "member": "Nobody", "remaining_shootouts": 1, "source_id": "test" }]
	missingMember.party.nextEventModifierNumber = 2
	modifierCases.append([missingMember, "an unknown modifier member target"])
	var zeroDuration := payload.duplicate(true)
	zeroDuration.party.eventModifiers = [{ "instance_id": "event_modifier_1", "definition_id": "steady_hands", "scope": "party", "member": "", "remaining_shootouts": 0, "source_id": "test" }]
	zeroDuration.party.nextEventModifierNumber = 2
	modifierCases.append([zeroDuration, "a non-positive modifier duration"])
	for modifierCase in modifierCases:
		var modifierResult: Dictionary = context.saveGame.commitPayload(modifierCase[0])
		_check(modifierResult.reason == "invalid_state", "%s is rejected by the save audit" % str(modifierCase[1]))
		_check(_capture(context) == baseline, "rejecting %s leaves the session untouched" % str(modifierCase[1]))

	# Content drift: the file is schema-valid but an item definition no longer
	# resolves, so the first domain commit rejects it.
	var drifted := payload.duplicate(true)
	drifted.party.inventory.append({ "instanceId": "legacy_item", "definitionId": "retired_relic", "itemType": "consumable", "quantity": 1 })
	var driftedResult: Dictionary = context.saveGame.commitPayload(drifted)
	_check(!driftedResult.success and driftedResult.reason == "invalid_item", "content drift is rejected by the domain importer: %s" % str(driftedResult))
	_check(_capture(context) == baseline, "content drift leaves the session untouched")

	var badPattern := payload.duplicate(true)
	badPattern.party.inventory.append(_patternGear("bad_pattern_item", [9, 0]))
	var badPatternResult: Dictionary = context.saveGame.commitPayload(badPattern)
	_check(!badPatternResult.success and badPatternResult.reason == "invalid_state", "a malformed pattern payload is rejected atomically: %s" % str(badPatternResult))
	_check(_capture(context) == baseline, "rejecting a malformed pattern payload leaves the session untouched")

	# A later domain rejects its payload after Party committed: the commit is
	# rolled back instead of half-applied.
	var badQuests := payload.duplicate(true)
	badQuests.quests.states[QUEST_ID].completed_objective_ids = ["not_an_objective"]
	var badQuestsResult: Dictionary = context.saveGame.commitPayload(badQuests)
	_check(!badQuestsResult.success and badQuestsResult.reason == "invalid_state", "an inconsistent objective chain is rejected")
	_check(_capture(context) == baseline, "a rejected quest payload rolls the committed domains back")

	var badBank := payload.duplicate(true)
	badBank.vendors.bank = [{ "instanceId": "bank_relic", "definitionId": "paregoric", "itemType": "consumable", "quantity": 1 }]
	var badBankResult: Dictionary = context.saveGame.commitPayload(badBank)
	_check(!badBankResult.success and badBankResult.reason == "invalid_state", "an invalid Bank entry is rejected by the vendor importer")
	_check(_capture(context) == baseline, "a rejected vendor payload rolls the committed domains back")

	var badPokerRoster := payload.duplicate(true)
	badPokerRoster.poker.players.erase("player4")
	var badPokerRosterResult: Dictionary = context.saveGame.commitPayload(badPokerRoster)
	_check(!badPokerRosterResult.success and badPokerRosterResult.reason == "invalid_state", "an incomplete Poker roster is rejected by the domain importer")
	_check(_capture(context) == baseline, "a rejected Poker payload rolls the committed Party back")
	var badPokerContent := payload.duplicate(true)
	badPokerContent.poker.players["player2"]["personality"]["raiseLimit"] = 99
	var badPokerContentResult: Dictionary = context.saveGame.commitPayload(badPokerContent)
	_check(!badPokerContentResult.success and badPokerContentResult.reason == "invalid_state", "authored Poker personality drift is rejected")
	_check(_capture(context) == baseline, "a Poker content rejection leaves every domain at baseline")

	# A version-1 quest snapshot (linear current_objective_id) commits through the
	# save service and re-exports as quest format version 2.
	var legacyQuests := payload.duplicate(true)
	legacyQuests.quests = {
		"formatVersion": 1,
		"currentMainQuestLevel": (payload.quests.currentMainQuestLevel as Dictionary).duplicate(true),
		"states": {
			QUEST_ID: {
				"status": "active",
				"current_objective_id": "find_aiyana",
				"completed_objective_ids": ["find_gwyneth"],
			},
		},
	}
	var legacyQuestsResult: Dictionary = context.saveGame.commitPayload(legacyQuests)
	_check(bool(legacyQuestsResult.get("success", false)), "a version-1 quest snapshot commits through the save service: %s" % str(legacyQuestsResult))
	_check(int(context.quests.exportState().formatVersion) == 2, "the committed legacy quest snapshot re-exports as format version 2")
	_check(context.quests.getCurrentObjectiveId(QUEST_ID) == "find_aiyana", "the migrated quest objective is projected")

	_writeRaw(JSON.stringify(payload))
	_check(context.saveGame.loadSave().success, "the intact session restores after the rejection cases")
	_release(context)


func testMigration() -> void:
	print("")
	print("--- Legacy payload migration ---")
	var context := _makeContext()
	_writeRaw(JSON.stringify(_legacyPayload()))
	var result: Dictionary = context.saveGame.loadSave()
	_check(result.success, "the legacy vendor-audit payload migrates: %s" % str(result))
	_check(int(result.get("migratedFrom", -1)) == context.saveGame.LEGACY_FORMAT_VERSION, "the load reports the source format version")
	_check(context.party.money == 777, "the migrated Party money is restored")
	_check(context.party.inventory.size() == 2, "the migrated carried stacks are restored")
	_check(int(context.party.inventory[0].quantity) == 2, "the migrated stacks keep their quantities")
	_check(int(context.party.exportState().nextInstanceNumber) == 6, "the instance-id counter is raised past every carried id")
	_check(int(context.locations.trailDepartureId) == 2, "the migrated departure cycle is restored")
	_check(!context.locations.isOnTrail(), "a legacy payload cannot restore an active Trail")
	_check(context.locations.getLastTownId() == "", "a legacy payload records no last Town")
	_check(int(context.vendors.exportState().baseSeed) == 1234, "the migrated vendor seed is restored")
	_check(context.discovery.exportState().revealedIds.is_empty(), "a legacy payload without reveals restores none")
	_check(context.overworld.spawnChunk == OverworldScript.DEFAULT_SPAWN_CHUNK and context.overworld.spawnTile == OverworldScript.DEFAULT_SPAWN_TILE, "a legacy payload keeps the default Overworld entry anchor")
	var belt: Dictionary = context.party.getBeltSnapshot("Walker Langley")
	_check(belt.entries.size() == 1 and belt.entries[0].instanceId == "starter_paregoric", "the starter reservation is reconciled onto a carried stack")

	var emptyInventoryLegacy := _legacyPayload()
	emptyInventoryLegacy.party.inventory = []
	_writeRaw(JSON.stringify(emptyInventoryLegacy))
	_check(context.saveGame.loadSave().success, "a legacy payload with no carried stacks still loads")
	var emptyBelt: Dictionary = context.party.getBeltSnapshot("Walker Langley")
	_check(emptyBelt.entries.is_empty(), "a reservation with no carried stack is dropped by the migration")

	var unresolvable := _legacyPayload()
	unresolvable.vendors.bank = [{ "instanceId": "old_relic", "definitionId": "retired_relic", "itemType": "weapon" }]
	_writeRaw(JSON.stringify(unresolvable))
	_resetToNewGame(context)
	_dirtySession(context)
	var before := _capture(context)
	var refused: Dictionary = context.saveGame.loadSave()
	_check(!refused.success, "a legacy payload with unresolvable content ids is refused: %s" % str(refused))
	_check(_capture(context) == before, "a refused legacy payload leaves the session untouched")

	print("")
	print("--- Pre-loadout payload migration ---")
	_dirtySession(context)
	var stored: Dictionary = context.saveGame.exportPayload()
	stored.formatVersion = 2
	stored.party.formatVersion = 1
	for memberValue in stored.party.members.values():
		memberValue.erase("moves")
	_writeRaw(JSON.stringify(stored))
	_check(!context.saveGame.validatePayload(stored).success, "a pre-loadout payload is not a current payload")
	_resetToNewGame(context)
	var migrated: Dictionary = context.saveGame.loadSave()
	_check(migrated.success, "a pre-loadout payload migrates: %s" % str(migrated))
	_check(int(migrated.get("migratedFrom", -1)) == 2, "the load reports the pre-loadout source version")
	_check(context.party.party["Walker Langley"].moves == ["Sharp Shot", "Hold Steady"], "the migrated loadout defaults to the canonical selection")
	_check(context.party.getMoveLoadoutSnapshot("Walker Langley").active == ["Sharp Shot", "Hold Steady"], "the migrated selection resolves through the loadout projection")
	_check(int(context.saveGame.readPayload().payload.party.formatVersion) == context.party.STATE_FORMAT_VERSION, "the migrated Party payload carries the current domain version")

	print("")
	print("--- Pre-fund payload migration ---")
	_dirtySession(context)
	var preFund: Dictionary = context.saveGame.exportPayload()
	preFund.formatVersion = 4
	preFund.erase("fund")
	preFund.erase("expedition")
	_writeRaw(JSON.stringify(preFund))
	_resetToNewGame(context)
	var migratedEconomy: Dictionary = context.saveGame.loadSave()
	_check(migratedEconomy.success, "a pre-fund payload migrates: %s" % str(migratedEconomy))
	_check(int(migratedEconomy.get("migratedFrom", -1)) == 4, "the load reports the pre-fund source version")
	_check(int(context.fund.exportState().formatVersion) == QuestFundScript.STATE_FORMAT_VERSION, "the migrated fund carries the current domain version")
	_check(context.fund.getFund("bank_robbery") == 0, "a pre-fund save restores no fund balance")
	_check(!context.expedition.hasExpedition(), "a pre-fund save restores no expedition")

	print("")
	print("--- Pre-formation payload migration ---")
	_dirtySession(context)
	context.party.recruitMember("Gwyneth Remington")
	var preFormation: Dictionary = context.saveGame.exportPayload()
	preFormation.formatVersion = 8
	preFormation.party.formatVersion = 2
	preFormation.party.erase("formation")
	preFormation.party.erase("departedMembers")
	_writeRaw(JSON.stringify(preFormation))
	_resetToNewGame(context)
	var migratedFormation: Dictionary = context.saveGame.loadSave()
	_check(migratedFormation.success, "a format-8 payload migrates: %s" % str(migratedFormation))
	_check(int(migratedFormation.get("migratedFrom", -1)) == 8, "the load reports the format-8 source")
	_check(context.party.formation == ["Walker Langley", "Gwyneth Remington", "Aiyana", "Manuel Cárdenas"], "a format-8 save receives the first four available members in canonical order, got %s" % [context.party.formation])
	_check(int(context.party.exportState().formatVersion) == PartyScript.STATE_FORMAT_VERSION, "the migrated Party payload carries the formation domain version")
	_check(context.party.exportState().departedMembers.is_empty(), "a format-8 save has no invented archived member state")

	print("")
	print("--- Pre-event-modifier payload migration ---")
	_dirtySession(context)
	var preModifiers: Dictionary = context.saveGame.exportPayload()
	preModifiers.formatVersion = 9
	preModifiers.party.formatVersion = 3
	preModifiers.party.erase("eventModifiers")
	preModifiers.party.erase("nextEventModifierNumber")
	_writeRaw(JSON.stringify(preModifiers))
	_resetToNewGame(context)
	var migratedModifiers: Dictionary = context.saveGame.loadSave()
	_check(migratedModifiers.success, "a format-9 payload migrates: %s" % str(migratedModifiers))
	_check(int(migratedModifiers.get("migratedFrom", -1)) == 9, "the load reports the format-9 source")
	_check(int(context.party.exportState().formatVersion) == PartyScript.STATE_FORMAT_VERSION, "the migrated Party payload carries the event-modifier domain version")
	_check(context.party.getEventModifierSnapshot().is_empty() and int(context.party.exportState().nextEventModifierNumber) == 1, "a format-9 save receives canonical empty modifiers and counter 1")

	print("")
	print("--- Pre-Supplies payload migration ---")
	_dirtySession(context)
	var preSupplies: Dictionary = context.saveGame.exportPayload()
	preSupplies.formatVersion = 10
	preSupplies.erase("supplies")
	_writeRaw(JSON.stringify(preSupplies))
	_resetToNewGame(context)
	var migratedSupplies: Dictionary = context.saveGame.loadSave()
	_check(migratedSupplies.success, "a format-10 payload migrates: %s" % str(migratedSupplies))
	_check(int(migratedSupplies.get("migratedFrom", -1)) == 10, "the load reports the format-10 source")
	_check(int(context.saveGame.readPayload().payload.formatVersion) == context.saveGame.SAVE_FORMAT_VERSION, "a format-10 save carries the current save format")
	_check(context.supplies.exportState() == SuppliesScript.canonicalState(int(context.locations.trailDepartureId)), "a format-10 save receives canonical Supplies state aligned to the Trail cycle")
	_check(int(context.supplies.wagonDamageLevel) == 0 and context.supplies.activeMeal.is_empty() and context.supplies.activeLeisure.is_empty(), "a format-10 save receives a clean Supply domain")

	print("")
	print("--- Pre-poker payload migration ---")
	_dirtySession(context)
	var prePoker: Dictionary = context.saveGame.exportPayload()
	prePoker.formatVersion = 7
	prePoker.erase("poker")
	_writeRaw(JSON.stringify(prePoker))
	_resetToNewGame(context)
	var migratedPoker: Dictionary = context.saveGame.loadSave()
	_check(migratedPoker.success, "a format-7 payload migrates: %s" % str(migratedPoker))
	_check(int(migratedPoker.get("migratedFrom", -1)) == 7, "the load reports the format-7 source")
	_check(int(context.poker.exportState().formatVersion) == PokerScript.STATE_FORMAT_VERSION, "the migrated Poker payload carries the current domain version")
	_check(int(context.poker.players["player2"]["money"]) == PokerScript.DEFAULT_PLAYER_MONEY, "a format-7 save receives default Poker stacks")
	_check(context.poker.rotation == PokerScript.DEFAULT_ROTATION and !context.poker.ai_reset_pending and context.poker.table_town_id.is_empty(), "a format-7 save receives the default Poker rotation and reset state")
	_check(int(context.saveGame.readPayload().payload.formatVersion) == context.saveGame.SAVE_FORMAT_VERSION, "the migrated payload carries the current save format")
	_release(context)


func testResumeAndNarrative() -> void:
	print("")
	print("--- Location resume and narrative audit ---")
	var context := _makeContext()
	context.locations.currentLocation = { "location": "Pine Meadows", "playerPosition": Vector2i(600, 125) }
	context.locations.currentQuest = "Pistoleros Regroup"
	_check(context.locations.captureResumeCheckpoint("location", Vector2(610.5, 130.25)), "a Location checkpoint captures the typed resume")
	_check(context.saveGame.save().success, "a Location resume session saves")
	context.locations.captureResumeCheckpoint("overworld")
	_check(context.saveGame.loadSave().success, "the Location resume session restores")
	var resume: Dictionary = context.locations.getResumeContext()
	_check(str(resume.get("sceneKey", "")) == "location", "Continue resolves to the recorded Location")
	_check(str((resume.get("context", {}).get("location", {}) as Dictionary).get("location", "")) == "Pine Meadows", "the resume context keeps the Location id")
	var resumedContext: Dictionary = resume.get("context", {})
	var resumedPosition: Vector2 = resumedContext.get("playerPosition", Vector2.ZERO)
	_check(resumedPosition.is_equal_approx(Vector2(610.5, 130.25)), "the resume context keeps the exact player position")
	_check(context.locations.currentQuest == "Pistoleros Regroup", "the resume context restores the Location selector")

	var oldVersion: Dictionary = context.saveGame.exportPayload()
	oldVersion.formatVersion = 3
	oldVersion.locations.formatVersion = 1
	oldVersion.locations.erase("resume")
	_writeRaw(JSON.stringify(oldVersion))
	_resetToNewGame(context)
	var migrated: Dictionary = context.saveGame.loadSave()
	_check(migrated.success, "a v3 save migrates to v4: %s" % str(migrated))
	_check(int(migrated.get("migratedFrom", -1)) == 3, "the load reports the v3 source")
	_check(str(context.locations.getResumeContext().get("sceneKey", "")) == "overworld", "a v3 save defaults to the Overworld resume")
	_check(int(context.locations.exportState().formatVersion) == LocationsScript.STATE_FORMAT_VERSION, "the migrated Locations payload carries the current domain version")

	var payload: Dictionary = context.saveGame.exportPayload()
	payload.cutscene.playedCutscenes["Finch Pond"] = true
	var rejected: Dictionary = context.saveGame.commitPayload(payload)
	_check(rejected.reason == "narrative_inconsistent", "a contradictory narrative payload fails before domain imports")
	_check(str(context.saveGame.migrationNotice("narrative_inconsistent")).contains("new game"), "the narrative failure explains the required recovery")
	_release(context)


func testAtomicReplacementAndDelete() -> void:
	print("")
	print("--- Atomic replacement and delete ---")
	var context := _makeContext()
	_check(context.saveGame.save().success, "the first save writes the file")
	var firstText := _readRaw()
	_dirtySession(context)
	_check(context.saveGame.save().success, "a second save replaces the file")
	_check(_readRaw() != firstText, "the replacement holds the newer payload")
	_check(!FileAccess.file_exists(_savePath() + ".tmp") and !FileAccess.file_exists(_savePath() + ".bak"), "the replacement cleans up its temp and backup files")

	# A crash between the backup rename and the replacement leaves only the
	# backup; the service recovers from it instead of reporting no save.
	DirAccess.rename_absolute(_savePath(), _savePath() + ".bak")
	_check(!context.saveGame.readPayload(false).success, "the main file is gone before the recovery check")
	_check(context.saveGame.hasValidSave(), "a leftover backup counts as a valid save")
	_check(context.saveGame.loadSave().success, "the leftover backup restores")
	DirAccess.remove_absolute(_savePath() + ".bak")

	_check(context.saveGame.save().success, "a new save writes the file again")
	_check(context.saveGame.deleteSave(), "deleteSave removes the save")
	_check(!FileAccess.file_exists(_savePath()) and !context.saveGame.hasValidSave(), "a deleted save reports no valid save")
	_check(!context.saveGame.deleteSave(), "deleting a missing save is a no-op")
	_release(context)


## Save slots live under the injected slotDirectory with an active-slot index.
## The payload schema is untouched; each context owns a private slot directory.
func testSaveSlots() -> void:
	print("")
	print("--- Save slots ---")
	var context := _makeContext()
	var saveGame = context.saveGame
	_check(saveGame.listSlots().is_empty(), "no slots exist before the first save")
	_check(!saveGame.hasValidSave(), "an empty slot store reports no valid save")

	var created: Dictionary = saveGame.createSlot()
	_check(bool(created.get("success", false)) and str(created.get("activeSlot", "")) == "slot1", "createSlot picks the first free id")
	_check(saveGame.getActivePath().ends_with("slot1.json"), "the active path points into the slot directory")
	_check(saveGame.listSlots().is_empty(), "a created slot appears in listings only after its first save")
	_check(!saveGame.hasValidSave(), "a fresh slot has no valid save yet")
	_check(bool(saveGame.save().get("success", false)), "a checkpoint save writes into the active slot")
	_check(FileAccess.file_exists(saveGame.getActivePath()), "the slot file exists under the injected slot directory")
	var slots: Array = saveGame.listSlots()
	_check(slots.size() == 1 and str(slots[0].id) == "slot1" and bool(slots[0].valid), "the saved slot lists as valid, got %s" % [slots])
	var moneyA: int = context.party.money

	_check(bool(saveGame.createSlot("run B").get("success", false)), "an explicit id with a space is honored")
	_check(saveGame.getActivePath().ends_with("run B.json"), "the explicit slot becomes the active path")
	_dirtySession(context, false)
	_check(bool(saveGame.save().get("success", false)), "the second slot saves independently")
	slots = saveGame.listSlots()
	_check(slots.size() == 2, "both slots list, got %d" % slots.size())

	_check(str(saveGame.selectSlot("missing_slot").get("reason", "")) == "unknown_slot", "selecting an unknown slot fails closed")
	_check(saveGame.getActivePath().ends_with("run B.json"), "a failed selection keeps the active slot")
	_check(bool(saveGame.selectSlot("slot1").get("success", false)), "selecting slot1 succeeds")
	_check(bool(saveGame.loadSave().get("success", false)), "the selected slot restores")
	_check(context.party.money == moneyA, "the restore matches slot1's session, not slot2's")

	_check(str(saveGame.createSlot("../evil").get("reason", "")) == "invalid_slot_id", "path traversal ids are rejected")
	_check(str(saveGame.createSlot("slot1").get("reason", "")) == "slot_exists", "creating over an existing slot file is rejected")

	var deleted: Dictionary = saveGame.deleteSlot("run B")
	_check(bool(deleted.get("success", false)) and !FileAccess.file_exists(saveGame.slotDirectory.path_join("run B.json")), "deleting a slot removes its file")
	_check(saveGame.getActivePath().ends_with("slot1.json"), "deleting a non-active slot keeps the selection")
	deleted = saveGame.deleteSlot("slot1")
	_check(bool(deleted.get("success", false)) and str(saveGame.activeSlot) == "", "deleting the active slot clears the selection")
	_check(!saveGame.hasValidSave(), "no slot left means no valid save")

	_check(str(saveGame.migrationNotice("unsupported_version")).contains("newer"), "a future-version slot explains itself")
	_check(str(saveGame.migrationNotice("malformed_save")).contains("damaged"), "a damaged slot explains itself")
	_check(saveGame.migrationNotice("no_save").is_empty(), "a missing slot needs no notice")
	_release(context)

	# Legacy import: a pre-slot save is adopted as slot1 on the first listing.
	var legacy := _makeContext()
	_check(bool(legacy.saveGame.save().get("success", false)), "the legacy single-file save is written")
	var importer := _makeContext()
	var imported: Array = importer.saveGame.listSlots()
	_check(imported.size() == 1 and str(imported[0].id) == "slot1" and bool(imported[0].valid), "the legacy save is imported as slot1, got %s" % [imported])
	_check(str(importer.saveGame.activeSlot) == "slot1", "the imported slot becomes active")
	_check(bool(importer.saveGame.loadSave().get("success", false)), "the imported slot restores")
	_release(importer)
	_release(legacy)
	_check(!FileAccess.file_exists(_savePath()), "the legacy test file is cleaned up")


func testSlotDirectoryIsolation() -> void:
	print("")
	print("--- Slot directories are isolated between service instances ---")
	var first := _makeContext()
	var second := _makeContext()
	_check(first.saveGame.slotDirectory != second.saveGame.slotDirectory, "the two services use distinct slot directories")
	_check(first.saveGame.getSlotIndexPath() != second.saveGame.getSlotIndexPath(), "the two services use distinct active-slot indexes")
	_check(bool(first.saveGame.createSlot("slot1").get("success", false)), "the first service creates a slot")
	_check(bool(first.saveGame.save().get("success", false)), "the first service writes its slot")
	var firstFile: String = str(first.saveGame.getActivePath())
	_check(second.saveGame.listSlots().is_empty(), "the second service cannot see the first service's slot")
	_check(second.saveGame.createSlot("slot1").success, "the second service can create the same slot id independently")
	_check(bool(second.saveGame.save().get("success", false)), "the second service writes its own slot")
	_check(first.saveGame.listSlots().size() == 1 and FileAccess.file_exists(firstFile), "the second write does not replace the first slot")
	_check(bool(second.saveGame.deleteSlot("slot1").get("success", false)), "the second service deletes its own slot")
	_check(FileAccess.file_exists(firstFile) and str(first.saveGame.activeSlot) == "slot1", "deleting the second slot leaves the first service's slot and selection intact")
	_check(first.saveGame.listSlots().size() == 1, "the first service still lists its slot after the other service cleanup")
	_release(second)
	_check(FileAccess.file_exists(firstFile), "cleaning the second context leaves the first slot file")
	_release(first)



## A full save-domain context: real Party/Quests/Cutscene/Locations/Vendors/
## Discovery/Overworld services wired exactly as production does, the production
## reveal data and manifest, a fixture shop catalog and an isolated save path.
func _patternGear(instanceId: String, value) -> Dictionary:
	return {
		"instanceId": instanceId,
		"definitionId": "test_duster",
		"itemType": "equipment",
		"slot": "duster",
		"name": "Pattern Duster",
		"baseName": "Pattern Duster",
		"quantity": 1,
		"stats": { "cylinderIncrease": value },
	}


func _makeContext() -> Dictionary:
	var itemCatalog = ItemCatalogScript.new()
	var party = PartyScript.new()
	party.configureInventory(itemCatalog, _loadDataFolder("res://Data/Shootout/Classes"))
	party.configureCharacterData(
		_loadDataFolder("res://Data/Shootout/Classes"),
		_loadDataFolder("res://Data/Shootout/Rodeos"),
		_loadDataFolder("res://Data/Shootout/Moves"))
	party.setInventoryManagementAllowed(true)
	var poker = PokerScript.new()
	var quests = QuestsScript.new()
	quests.loadCatalog(load(QUEST_CATALOG_PATH))
	var cutscene = CutsceneScript.new()
	var locations = LocationsScript.new()
	var fund = QuestFundScript.new()
	fund.locationsProvider = locations
	var expedition = TrailExpeditionScript.new()
	expedition.locationsProvider = locations
	expedition.fundProvider = fund
	expedition.partyProvider = party
	var coordinates := OverworldCoordinates.makeHeadless()
	var discovery = DiscoveryScript.new()
	discovery.configure(party, SecretMapDataScript.new(), itemCatalog, load(MAP_MANIFEST), coordinates)
	var catalog = VendorCatalogScript.new()
	catalog.vendors = _makeVendors()
	var itemGenerator = ItemGenerationScript.new()
	var vendors = VendorsScript.new()
	vendors.configure(catalog, party, itemGenerator, VendorPricingScript.new(), locations, 4321, discovery, itemCatalog)
	var supplies = SuppliesScript.new()
	supplies.bindLocations(locations)
	var overworld = OverworldScript.new()
	var generated = GeneratedLocationsScript.new()
	generated.expeditionProvider = expedition
	var saveGame = SaveGameScript.new()
	contextNumber += 1
	var contextSlotDirectory: String = str(storage.path("slots-%d" % contextNumber))
	saveGame.configure({
		"party": party,
		"poker": poker,
		"quests": quests,
		"cutscene": cutscene,
		"locations": locations,
		"generated_locations": generated,
		"expedition": expedition,
		"fund": fund,
		"vendors": vendors,
		"supplies": supplies,
		"discovery": discovery,
		"overworld": overworld,
	}, { "savePath": _savePath(), "slotDirectory": contextSlotDirectory })
	_check(storage.isIsolated(saveGame), "save context %d uses isolated disk paths" % contextNumber)
	return {
		"party": party,
		"poker": poker,
		"quests": quests,
		"cutscene": cutscene,
		"locations": locations,
		"generated": generated,
		"expedition": expedition,
		"fund": fund,
		"vendors": vendors,
		"supplies": supplies,
		"discovery": discovery,
		"overworld": overworld,
		"saveGame": saveGame,
		"itemGenerator": itemGenerator,
		"coordinates": coordinates,
		"slotDirectory": contextSlotDirectory,
	}


## Authored content loader matching Globals/Shootout.loadDataFolder so the
## context resolves the real class/Move grants.
func _loadDataFolder(folderPath: String) -> Dictionary:
	var data := {}
	for fileName in DirAccess.get_files_at(folderPath):
		if !fileName.ends_with(".gd"):
			continue
		var entry = load(folderPath + "/" + fileName).new()
		var entryData = entry.get("data")
		if entryData != null:
			data[str(entryData.name)] = entryData
		if entry is Node:
			entry.free()
	return data


func _makeVendors() -> Dictionary:
	return {
		"test_general": {
			"vendorId": "test_general", "kind": "general", "displayName": "Test General",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "fixed", "offers": [
				{ "offerId": "paregoric", "definitionId": "paregoric", "unitPrice": 20 },
				{ "offerId": "frontier_cache_map", "definitionId": "frontier_cache_map", "unitPrice": 75 },
			] },
		},
		"test_gunsmith": {
			"vendorId": "test_gunsmith", "kind": "gun", "displayName": "Test Gunsmith",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "rolled", "itemType": "weapon", "count": 3, "fixedOffers": [
				{ "offerId": "gunpowder_stick", "definitionId": "gunpowder_stick", "stock": 8, "unitPrice": 35 },
				{ "offerId": "liquid_skull_bottle", "definitionId": "liquid_skull_bottle", "stock": 8, "unitPrice": 40 },
				{ "offerId": "shrapnel_kaboom", "definitionId": "shrapnel_kaboom", "stock": 8, "unitPrice": 45 },
				{ "offerId": "cowboy_lasso", "definitionId": "cowboy_lasso", "stock": 1, "unitPrice": 120 },
			] },
		},
		"test_bank": {
			"vendorId": "test_bank", "kind": "bank", "displayName": "Test Bank",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
		},
	}



## A played session: Town purchase, belt reservation, explicit Trail start
## (which rerolls stock), Bank deposit, quest progress, reveal, cutscene flag and
## a walked Overworld position.
func _dirtySession(context: Dictionary, changeRoster := true) -> void:
	context.party.money = 500
	if changeRoster:
		for memberKey in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
			context.party.recruitMember(memberKey)
		context.party.formation = ["Manuel Cárdenas", "Gwyneth Remington", "Aiyana", "Morrison Branson"]
		context.party.party["Gwyneth Remington"]["injuryDamage"] = 4
		context.party.departMember("Gwyneth Remington")
	# One activated class grant: the selected loadout must round-trip and stay
	# resolvable against the real Gunslinger grants.
	context.party.setInventoryManagementAllowed(true)
	var activation: Dictionary = context.party.activateMove("Walker Langley", "Duck Down")
	_check(bool(activation.get("success", false)) or str(activation.get("reason", "")) == "already_active", "dirty setup activates the class grant: %s" % str(activation))
	if !bool(activation.get("success", false)) and str(activation.get("reason", "")) != "already_active":
		return
	var locations = context.locations
	locations.enterTown("Lazysprings")
	locations.startTrail()
	var dirtySupplies: Dictionary = context.supplies.importState(_dirtySuppliesState(int(locations.trailDepartureId)))
	_check(bool(dirtySupplies.get("success", false)), "dirty setup imports the Supply state: %s" % str(dirtySupplies))
	if !bool(dirtySupplies.get("success", false)):
		return
	var dirtyModifiers: Array[Dictionary] = [{
		"instance_id": "event_modifier_1",
		"definition_id": "steady_hands",
		"scope": "member",
		"member": "Walker Langley",
		"remaining_shootouts": 2,
		"source_id": "test:save_roundtrip",
	}]
	context.party._eventModifiers = dirtyModifiers
	context.party._nextEventModifierNumber = 2
	# The active expedition, its generated ids and the pending Trail Return loot
	# are session state and must survive the round trip untouched.
	var started: Dictionary = context.expedition.startExpedition(
		"bank_robbery", 2468, ["ClearwaterGroveExpedition1", "ClearwaterGroveExpedition2", "ClearwaterGroveExpedition3"])
	_check(bool(started.get("success", false)) or str(started.get("reason", "")) == "already_active", "dirty setup starts the expedition: %s" % str(started))
	if !bool(started.get("success", false)) and str(started.get("reason", "")) != "already_active":
		return
	context.expedition.markLocationVisited("ClearwaterGroveExpedition1")
	context.expedition.markLocationCleared("ClearwaterGroveExpedition1")
	context.expedition.recordLoot("bank_robbery", 7, "herb_gathering")
	context.expedition.recordLoot("", 3, "trail_loot")
	context.fund.addFromTrailLoot("bank_robbery", 25, "herb_gathering")
	var purchase: Dictionary = context.vendors.buy("test_general", "paregoric", 2)
	if bool(purchase.get("success", false)):
		var stackId := str(context.party.inventory[0].instanceId)
		context.party.reserveBeltItem("Walker Langley", stackId, 1)
	var mapPurchase: Dictionary = context.vendors.buy("test_general", "frontier_cache_map", 1)
	var accepted = mapPurchase.get("acceptedInstanceIds", [])
	if (accepted as Array).size() > 0:
		context.discovery.useMap(str(accepted[0]))
	var weapon = context.itemGenerator.generateWeapon({ "rarity": "common", "family": "revolver" })
	var added: Dictionary = context.party.addItem(weapon)
	var weaponIds = added.get("acceptedInstanceIds", [])
	if (weaponIds as Array).size() > 0:
		context.vendors.deposit(str(weaponIds[0]))
	# The rolled gunsmith stock must exist so the payload carries a real cycle.
	context.vendors.getVendorSnapshot("test_gunsmith")
	context.quests.startQuest(QUEST_ID)
	context.quests.completeObjective(QUEST_ID, context.quests.getCurrentObjectiveId(QUEST_ID))
	context.cutscene.playedCutscenes["Finch Pond"] = true
	context.cutscene.cutsceneName = "Pine Meadows"
	context.poker.players["player2"]["money"] = 37
	context.poker.rotation = { "first_player": 2, "small_blind": 3, "big_blind": 0 }
	context.poker.ai_reset_pending = true
	context.poker.table_town_id = "Lazysprings"
	var resourceCatalog = ItemCatalogScript.new()
	var resourceResult: Dictionary = context.party.addItems([
		resourceCatalog.makeStackable("rock", 2),
		resourceCatalog.makeStackable("soil", 1),
		resourceCatalog.makeStackable("gold_nugget", 1),
		resourceCatalog.makeStackable("tiny_gold_nugget", 1),
		resourceCatalog.makeStackable("emerald", 1),
		resourceCatalog.makeStackable("rose_quartz", 1),
		resourceCatalog.makeStackable("pelt", 5),
		resourceCatalog.makeStackable("golden_alexander", 1),
	])
	_check(bool(resourceResult.get("success", false)), "dirty setup adds every resource stack: %s" % str(resourceResult))
	if !bool(resourceResult.get("success", false)):
		return
	context.overworld.storeLastKnownPlayerPosition(PLAYER_POSITION)
	# One static generated Location with a recorded layout, discovery, depletion
	# and safe resume; the session is persisted by the generated_locations domain.
	var generatedSession = context.generated.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	if generatedSession != null:
		generatedSession.sessionSeed = 777001
		generatedSession.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
		context.generated.discover("Clearwater Grove", Vector2i(0, 0))
		context.generated.markHarvested("Clearwater Grove", "static:clearwater_grove|0,0|12,7")
		generatedSession.setChunkEventState(Vector2i(0, 0), {
			"arrival_action": "event",
			"event_id": "quiet_spring",
			"allows_shootout": true,
			"resolved": true,
		})
		context.locations.currentLocation = "Clearwater Grove"
		context.locations.currentQuest = QUEST_ID
		context.locations.captureResumeCheckpoint("wfc_location", PLAYER_POSITION)


func _resetToNewGame(context: Dictionary) -> void:
	context.party.resetForNewGame()
	context.poker.resetForNewGame()
	context.quests.resetForNewGame()
	context.locations.resetForNewGame()
	context.generated.resetForNewGame()
	context.expedition.resetForNewGame()
	context.fund.resetForNewGame()
	context.cutscene.resetForNewGame()
	context.discovery.resetForNewGame()
	context.overworld.resetForNewGame()
	context.vendors.resetForNewGame(4242)
	context.supplies.resetForNewGame()


func _dirtySuppliesState(departureId: int) -> Dictionary:
	return {
		"formatVersion": 1,
		"trailDepartureId": departureId,
		"wagonDamageLevel": 2,
		"activeMeal": {
			"sourceId": "meal:1",
			"definitionId": "camp",
			"partyLevel": 2,
			"effects": { "mxHp": 4, "resistances.bleed": 0.2 },
			"targetMemberKeys": ["Walker Langley"],
			"remainingTiles": 70.0,
			"remainingShootouts": 3,
		},
		"activeLeisure": [{
			"sourceId": "leisure:1",
			"instanceId": "saved_whiskey_item",
			"definitionId": "whiskey",
			"targetScope": "member",
			"member": "Walker Langley",
			"effects": { "sand": 2 },
			"cylinder": {},
			"cylinderResult": {},
			"remainingShootouts": 1,
		}],
		"progTravelRemainder": 7.5,
		"settledTriggerIds": ["prog:%d:0" % departureId, "chunk:session:chunk"],
		"rollCounter": 3,
	}


## The pinned pre-service payload shape (Tests/TestVendorPersistence.gd): Party
## money/inventory, vendor and discovery states and one scalar departure id.
func _legacyPayload() -> Dictionary:
	return {
		"formatVersion": 1,
		"party": {
			"money": 777,
			"inventory": [
				{ "instanceId": "starter_paregoric", "definitionId": "paregoric", "itemType": "consumable", "quantity": 2 },
				{ "instanceId": "item_5", "definitionId": "paregoric", "itemType": "consumable", "quantity": 1 },
			],
		},
		"vendors": {
			"formatVersion": 1,
			"baseSeed": 1234,
			"activeDepartureId": 2,
			"stock": {},
			"bank": [],
		},
		"discovery": { "formatVersion": 1, "revealedIds": [] },
		"trailDepartureId": 2,
	}


func _capture(context: Dictionary) -> Dictionary:
	return {
		"party": context.party.exportState(),
		"poker": context.poker.exportState(),
		"quests": context.quests.exportState(),
		"cutscene": context.cutscene.exportState(),
		"locations": context.locations.exportState(),
		"generated_locations": context.generated.exportState(),
		"expedition": context.expedition.exportState(),
		"fund": context.fund.exportState(),
		"vendors": context.vendors.exportState(),
		"supplies": context.supplies.exportState(),
		"discovery": context.discovery.exportState(),
		"overworld": context.overworld.exportState(),
	}


## Payload comparison helper: the timestamp is the only value a save changes.
func _withoutSavedAt(payload: Dictionary) -> Dictionary:
	var copy: Dictionary = payload.duplicate(true)
	copy.erase("savedAt")
	return copy


func _writeRaw(text: String) -> void:
	var file := FileAccess.open(_savePath(), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _readRaw() -> String:
	return FileAccess.get_file_as_string(_savePath())


func _savePath() -> String:
	return storage.savePath


func _release(context: Dictionary) -> void:
	# Free the provider's lazily-created coordinate service first: these test
	# nodes never enter the tree, so their own _exit_tree never runs.
	var overworld = context.get("overworld", null)
	if overworld != null and is_instance_valid(overworld) and overworld._coordinates != null:
		overworld._coordinates.dispose()
		overworld._coordinates = null
	for keyValue in ["party", "poker", "quests", "cutscene", "locations", "generated", "expedition", "fund", "vendors", "supplies", "discovery", "overworld", "saveGame", "itemGenerator"]:
		var node = context.get(keyValue, null)
		if node != null and is_instance_valid(node):
			node.free()
	var coordinateService = context.get("coordinates", null)
	if coordinateService != null:
		coordinateService.dispose()
	var slotDirectory := str(context.get("slotDirectory", ""))
	if !slotDirectory.is_empty():
		storage.removeOwned(slotDirectory)
	_removeSaveFiles()


func _removeSaveFiles() -> void:
	for path in [_savePath(), _savePath() + ".tmp", _savePath() + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
