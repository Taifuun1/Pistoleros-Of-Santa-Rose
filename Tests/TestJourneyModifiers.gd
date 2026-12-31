extends Node

## Scene-run validation for Party-owned journey modifiers, atomic trades, combat
## projection and one-count-per-completed-Shootout expiry.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")
const EventModifierProjectorScript = preload("res://Shootout/EventModifierProjector.gd")
const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")
const ActorBaseScript = preload("res://Actors/BaseActor.gd")
const ShootoutScript = preload("res://Shootout/Shootout.gd")
const ZONE_CATALOG = preload("res://Overworld/OverworldZoneCatalog.gd")

const WALKER := "Walker Langley"
const GWYNETH := "Gwyneth Remington"

var failures := 0
var inventorySignals := 0
var moneySignals := 0
var partySignals := 0


class FakeStatSource:
	extends RefCounted
	var delta := 0

	func getStatModifier(_actor, _statPath: String, value):
		return value + delta


func _ready() -> void:
	Party.inventoryChanged.connect(func(): inventorySignals += 1)
	Party.moneyChanged.connect(func(): moneySignals += 1)
	Party.partyChanged.connect(func(_memberKey: String): partySignals += 1)
	_testDefinitionsAndOutcomePreparation()
	_testAtomicGrantsTradesAndReplacement()
	_testScopeIsolationAndFailureAtomicity()
	_testProjectionAndCombatReadOrder()
	_testShootoutCountdownAndArchivedDormancy()
	_testEventsRuntimeHeldIntegration()
	_cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)



func _testDefinitionsAndOutcomePreparation() -> void:
	print("--- Modifier definitions and outcome preparation ---")
	_check(ModifierDataScript.validateAll().is_empty(), "authored journey modifier definitions validate")
	var badStat := { "display_name": "Bad", "description": "Bad.", "replaces": "", "modifiers": [{ "stat": "unknown.stat", "amount": 1 }] }
	_check(!ModifierDataScript.validateDefinition("bad_stat", badStat).is_empty(), "an unknown combat stat path is rejected")
	var zeroAmount := { "display_name": "Bad", "description": "Bad.", "replaces": "", "modifiers": [{ "stat": "highTailin", "amount": 0 }] }
	_check(!ModifierDataScript.validateDefinition("bad_amount", zeroAmount).is_empty(), "a zero modifier amount is rejected")
	var resolver = ResolverScript.new()
	var catalog = ZONE_CATALOG.new()
	_check(resolver.canResolve({ "outcome": { "kind": "modifier", "modifier_id": "steady_hands", "scope": "party", "shootouts": 2 } }, catalog).success, "a party modifier outcome validates")
	_check(resolver.canResolve({ "outcome": { "kind": "trade", "resources": [{ "definition_id": "pelt", "quantity": 1 }], "modifier_id": "steady_hands", "scope": "member", "member": WALKER, "shootouts": 2 } }, catalog).success, "a resource trade outcome validates")
	var invalidOutcomes := [
		{ "kind": "modifier", "modifier_id": "missing", "scope": "party", "shootouts": 1 },
		{ "kind": "modifier", "modifier_id": "steady_hands", "scope": "member", "member": "", "shootouts": 1 },
		{ "kind": "modifier", "modifier_id": "steady_hands", "scope": "party", "member": WALKER, "shootouts": 1 },
		{ "kind": "modifier", "modifier_id": "steady_hands", "scope": "party", "shootouts": 0 },
		{ "kind": "trade", "resources": [], "modifier_id": "steady_hands", "scope": "party", "shootouts": 1 },
		{ "kind": "trade", "resources": [{ "definition_id": "paregoric", "quantity": 1 }], "modifier_id": "steady_hands", "scope": "party", "shootouts": 1 },
		{ "kind": "trade", "resources": [{ "definition_id": "pelt", "quantity": 1 }], "modifier_id": "steady_hands", "scope": "party", "shootouts": 1, "extra": true },
	]
	for index in invalidOutcomes.size():
		_check(!resolver.canResolve({ "outcome": invalidOutcomes[index] }, catalog).success, "malformed modifier/trade outcome %d is rejected" % index)

	_reset()
	var context := { "party": Party, "zoneCatalog": catalog, "source_id": "test:prepare" }
	var memberChoice := { "outcome": { "kind": "modifier", "modifier_id": "steady_hands", "scope": "member", "member": WALKER, "shootouts": 2 } }
	var prepared: Dictionary = resolver.prepare(memberChoice, context)
	_check(prepared.success and prepared.has("transaction"), "modifier preparation returns a typed transaction")
	_check(prepared.transaction.modifiers.size() == 1 and prepared.transaction.modifiers[0].remaining_shootouts == 2, "the prepared descriptor carries its duration")
	_check(prepared.transaction.modifiers[0].source_id == "test:prepare", "the prepared descriptor carries the diagnostic source id")
	var missingMember := { "outcome": { "kind": "modifier", "modifier_id": "steady_hands", "scope": "member", "member": "Unknown Outlaw", "shootouts": 1 } }
	_check(resolver.prepare(missingMember, context).reason == "unknown_member", "an explicit member-scope grant requires a current Party member")
	_reset()
	Party.recruitMember(GWYNETH)
	var randomChoice := { "id": "random_member", "outcome": { "kind": "modifier", "modifier_id": "steady_hands", "scope": "member", "shootouts": 2 } }
	var previewContext := { "party": Party, "zoneCatalog": catalog, "source_id": "test:preview", "select_member": false }
	var preview: Dictionary = resolver.prepare(randomChoice, previewContext)
	_check(preview.success and !preview.has("transaction"), "a random member outcome previews availability without consuming a target")
	var seenTargets := {}
	for seedValue in range(1, 13):
		var selectionRng := RandomNumberGenerator.new()
		selectionRng.seed = seedValue
		var randomContext := { "party": Party, "zoneCatalog": catalog, "source_id": "test:random", "rng": selectionRng }
		var randomPrepared: Dictionary = resolver.prepare(randomChoice, randomContext)
		if randomPrepared.success:
			seenTargets[str(randomPrepared.outcome.get("member", ""))] = true
		_check(randomPrepared.success and randomPrepared.has("transaction"), "random member preparation %d returns a typed transaction" % seedValue)
		_check(randomPrepared.success and randomPrepared.transaction.modifiers[0].member == randomPrepared.outcome.member, "random member preparation %d stores its selected target" % seedValue)
	_check(seenTargets.has(WALKER) and seenTargets.has(GWYNETH), "seeded random member selection covers the active Party roster")
	_reset()
	Party.recruitMember(GWYNETH)
	Party.applyEventTransaction(_modifierTransaction([_modifier("shaken", "member", GWYNETH, 3, "test:random_replace")]))
	var randomMitigation := { "outcome": { "kind": "trade", "resources": [{ "definition_id": "pelt", "quantity": 1 }], "modifier_id": "shaken_less", "scope": "member", "shootouts": 2 } }
	_seedResource("pelt", 1)
	var mitigationContext := { "party": Party, "zoneCatalog": catalog, "source_id": "test:random_mitigation", "rng": _seededRng(11) }
	var randomMitigationPrepared: Dictionary = resolver.prepare(randomMitigation, mitigationContext)
	_check(randomMitigationPrepared.success and randomMitigationPrepared.outcome.member == GWYNETH, "random member mitigation chooses a member with the matching active modifier")
	_reset()
	var noTradeStock := { "outcome": { "kind": "trade", "resources": [{ "definition_id": "pelt", "quantity": 1 }], "modifier_id": "steady_hands", "scope": "party", "shootouts": 1 } }
	_check(resolver.prepare(noTradeStock, context).reason == "insufficient_resources", "an unaffordable trade is unavailable before commitment")
	var noReplacementTarget := { "outcome": { "kind": "modifier", "modifier_id": "shaken_less", "scope": "party", "shootouts": 1 } }
	_check(resolver.prepare(noReplacementTarget, context).reason == "modifier_not_active", "mitigation requires its matching active modifier")
func _testAtomicGrantsTradesAndReplacement() -> void:
	print("\n--- Atomic grants, stacking and replacement ---")
	_reset()
	var invBefore := inventorySignals
	var moneyBefore := moneySignals
	var partyBefore := partySignals
	var grant: Dictionary = Party.applyEventTransaction(_modifierTransaction([_modifier("steady_hands", "member", WALKER, 2, "test:grant")]))
	_check(grant.success and Party.getEventModifierSnapshot().size() == 1, "a valid modifier transaction grants one instance")
	var instance: Dictionary = Party.getEventModifierSnapshot()[0]
	_check(instance.instance_id == "event_modifier_1" and instance.definition_id == "steady_hands", "the persisted counter allocates the instance id")
	_check(instance.scope == "member" and instance.member == WALKER and instance.remaining_shootouts == 2 and instance.source_id == "test:grant", "the instance keeps scope, target, duration and source")
	_check(partySignals == partyBefore + 1 and inventorySignals == invBefore and moneySignals == moneyBefore, "modifier-only grants emit only one whole-party signal")
	_check(int(Party.exportState().nextEventModifierNumber) == 2, "the modifier counter advances")

	Party.recruitMember(GWYNETH)
	var stacked: Dictionary = Party.applyEventTransaction(_modifierTransaction([
		_modifier("steady_hands", "party", "", 3, "test:party"),
		_modifier("steady_hands", "member", GWYNETH, 1, "test:gwyneth"),
	]))
	_check(stacked.success and Party.getEventModifierSnapshot().size() == 3, "ordinary modifiers stack rather than replacing")
	_check(int(Party.exportState().nextEventModifierNumber) == 4, "every granted instance consumes one counter value")

	_seedResource("pelt", 2)
	var shakenGrant: Dictionary = Party.applyEventTransaction(_modifierTransaction([_modifier("shaken", "party", "", 4, "test:shaken")]))
	_check(shakenGrant.success and Party.getResourceQuantity("pelt") == 2, "a modifier-only grant leaves resources untouched")
	var trade: Dictionary = Party.applyEventTransaction({
		"money": 0, "items": [],
		"consume_resources": [{ "definition_id": "pelt", "quantity": 1 }],
		"modifiers": [_modifier("shaken_less", "party", "", 2, "test:mitigate")],
	})
	_check(trade.success and Party.getResourceQuantity("pelt") == 1, "the mitigation trade consumes its resource cost")
	_check((trade.replaced_modifiers as Array).size() == 1 and (trade.granted_modifiers as Array).size() == 1, "the trade reports replaced and granted instances")
	var snapshot: Array[Dictionary] = Party.getEventModifierSnapshot()
	var hasShaken := false
	var hasMitigation := false
	for active in snapshot:
		if active.definition_id == "shaken":
			hasShaken = true
		if active.definition_id == "shaken_less":
			hasMitigation = active.remaining_shootouts == 2 and active.scope == "party" and active.member == ""
	_check(!hasShaken and hasMitigation, "mitigation replaces only its matching active definition and applies the new duration")



func _testScopeIsolationAndFailureAtomicity() -> void:
	print("\n--- Scope isolation and all-or-nothing refusal ---")
	_reset()
	Party.recruitMember(GWYNETH)
	_seedResource("pelt", 1)
	Party.applyEventTransaction(_modifierTransaction([
		_modifier("shaken", "member", WALKER, 3, "test:walker"),
		_modifier("shaken", "member", GWYNETH, 2, "test:gwyneth"),
		_modifier("shaken", "party", "", 2, "test:party"),
	]))
	var before: Dictionary = Party.exportState()
	var invBefore := inventorySignals
	var partyBefore := partySignals
	var failedResource: Dictionary = Party.applyEventTransaction({
		"money": 0, "items": [],
		"consume_resources": [{ "definition_id": "pelt", "quantity": 2 }],
		"modifiers": [_modifier("steady_hands", "party", "", 1, "test:fail")],
	})
	_check(!failedResource.success and failedResource.reason == "insufficient_resources", "an unaffordable trade transaction is refused")
	_check(Party.exportState() == before and inventorySignals == invBefore and partySignals == partyBefore, "refused trade changes no resource, modifier, counter or signal")
	var failedReplacement: Dictionary = Party.applyEventTransaction({
		"money": 0, "items": [],
		"consume_resources": [{ "definition_id": "pelt", "quantity": 1 }],
		"modifiers": [_modifier("shaken_less", "member", "Unknown Outlaw", 1, "test:fail")],
	})
	_check(!failedReplacement.success and Party.getResourceQuantity("pelt") == 1, "a failed modifier target consumes nothing")
	_check(Party.exportState() == before, "failed replacement leaves Party state exact")

	var mitigation: Dictionary = Party.applyEventTransaction({
		"money": 0, "items": [],
		"consume_resources": [{ "definition_id": "pelt", "quantity": 1 }],
		"modifiers": [_modifier("shaken_less", "member", WALKER, 2, "test:walker_less")],
	})
	_check(mitigation.success and mitigation.replaced_modifiers == ["event_modifier_1"], "mitigation reports the replaced instance id")
	var snapshot: Array[Dictionary] = Party.getEventModifierSnapshot()
	var walkerShaken := 0
	var gwynethShaken := 0
	var partyShaken := 0
	for active in snapshot:
		if active.definition_id == "shaken" and active.member == WALKER:
			walkerShaken += 1
		elif active.definition_id == "shaken" and active.member == GWYNETH:
			gwynethShaken += 1
		elif active.definition_id == "shaken" and active.scope == "party":
			partyShaken += 1
	_check(walkerShaken == 0 and gwynethShaken == 1 and partyShaken == 1, "replacement removes only the same scope and member target")

func _testProjectionAndCombatReadOrder() -> void:
	print("\n--- Party projection and combat stat read order ---")
	_reset()
	Party.recruitMember(GWYNETH)
	Party.applyEventTransaction(_modifierTransaction([
		_modifier("steady_hands", "party", "", 2, "test:party"),
		_modifier("steady_hands", "member", WALKER, 1, "test:walker"),
		_modifier("steady_hands", "member", GWYNETH, 1, "test:gwyneth"),
	]))
	var walkerData: Dictionary = Party.getFightData(WALKER)
	var gwynethData: Dictionary = Party.getFightData(GWYNETH)
	var steadyAmount := _modifierAmount("steady_hands", "damage.lead.revolver")
	_check(steadyAmount != 0, "Steady Hands authors a non-zero revolver modifier")
	_check(EventModifierProjectorScript.totalFor(walkerData.eventStatModifiers, "damage.lead.revolver") == steadyAmount * 2, "party and matching member instances stack the authored Steady Hands amount on Walker")
	_check(EventModifierProjectorScript.totalFor(gwynethData.eventStatModifiers, "damage.lead.revolver") == steadyAmount * 2, "party scope applies the authored Steady Hands amount to each selected Party fighter")
	var walkerBase: int = int(walkerData.stats.damage.lead.revolver)
	var basePartyStats: Dictionary = Party._calculateStats(Party.party[WALKER])
	_check(walkerBase == int(basePartyStats.stats.damage.lead.revolver), "journey projection does not mutate base stats")

	var actor = ActorBaseScript.new()
	actor.init(walkerData)
	_check(actor.eventStatModifiers.size() == 2 and EventModifierProjectorScript.totalFor(actor.eventStatModifiers, "damage.lead.revolver") == steadyAmount * 2, "the spawned actor carries only its projected event entries")
	var shootout = ShootoutScript.new()
	var rodeo := FakeStatSource.new()
	rodeo.delta = 1
	var effect := FakeStatSource.new()
	effect.delta = 2
	shootout.rodeoManager = rodeo
	shootout.effectManager = effect
	var modified = shootout.getModifiedStat(actor, "damage.lead.revolver", walkerBase)
	_check(modified == walkerBase + int(rodeo.delta) + steadyAmount * 2 + int(effect.delta), "stat reads apply Rodeo, then journey modifiers, then fight effects")
	actor.free()
	shootout.free()



func _testShootoutCountdownAndArchivedDormancy() -> void:
	print("\n--- Completed-Shootout countdown and archived dormancy ---")
	_reset()
	Party.recruitMember(GWYNETH)
	Party.applyEventTransaction(_modifierTransaction([
		_modifier("steady_hands", "member", GWYNETH, 2, "test:gwyneth"),
		_modifier("shaken", "party", "", 1, "test:party"),
	]))
	var snapshot: Array[Dictionary] = Party.getEventModifierSnapshot()
	var gwynethId := str(snapshot[0].instance_id)
	var partyId := str(snapshot[1].instance_id)
	_check(Party.departMember(GWYNETH).success, "a modified member can depart")
	var partyBefore := partySignals
	var first: Dictionary = Party.consumeCompletedShootout()
	_check(first.success and int(first.consumed) == 2 and first.expired == [partyId], "one completed Shootout decrements every active instance and expires zero-duration entries")
	_check(partySignals == partyBefore + 1, "one countdown emits one whole-party signal")
	_check(Party.getEventModifierSnapshot().size() == 1 and int(Party.getEventModifierSnapshot()[0].remaining_shootouts) == 1, "the archived member's modifier remains saved with its shorter duration")
	_check(Party.getFightData(GWYNETH).is_empty() and EventModifierProjectorScript.totalFor(Party.getFightData(WALKER).eventStatModifiers, "damage.lead.revolver") == 0, "departed member state is dormant and party scope does not grant its member-only modifier")
	var rejoin: Dictionary = Party.recruitMember(GWYNETH)
	_check(rejoin.success and EventModifierProjectorScript.totalFor(Party.getFightData(GWYNETH).eventStatModifiers, "damage.lead.revolver") == 1, "rejoining restores only the remaining modifier")
	var partyBeforeEmpty := partySignals
	var empty: Dictionary = Party.consumeCompletedShootout()
	_check(empty.success and int(empty.consumed) == 1 and (empty.expired as Array).has(gwynethId), "the second completion expires the rejoined modifier")
	_check(Party.getEventModifierSnapshot().is_empty() and Party.getFightData(GWYNETH).eventStatModifiers.is_empty(), "expired modifiers disappear from state and projection")
	var noModifiers: Dictionary = Party.consumeCompletedShootout()
	_check(noModifiers.success and int(noModifiers.consumed) == 0 and partySignals == partyBeforeEmpty + 1, "an empty modifier list counts down without another signal")

func _testEventsRuntimeHeldIntegration() -> void:
	print("\n--- Events runtime prepares and commits modifier outcomes at Continue ---")
	_reset()
	var modifierEvent := _eventDefinition("journey_modifier", { "kind": "modifier", "modifier_id": "steady_hands", "scope": "party", "shootouts": 2 })
	var started: Dictionary = Events.start(_eventRequest(modifierEvent))
	_check(started.success and Events.getView().choices[0].available, "a modifier event opens with its grant available")
	var chosen: Dictionary = Events.choose("apply")
	_check(chosen.success and Events.isResultHeld() and Party.getEventModifierSnapshot().is_empty(), "the modifier is not granted while its result is held")
	_check(Events.getView().outcome_summary.has("Gain Steady Hands for 2 completed Shootout(s)."), "the held view names the modifier and duration")
	Events.acknowledge()
	var granted: Array[Dictionary] = Party.getEventModifierSnapshot()
	_check(granted.size() == 1 and granted[0].scope == "party" and granted[0].remaining_shootouts == 2, "Continue grants the prepared modifier transaction")
	_check(granted[0].source_id == "test:journey_modifier", "the granted modifier records the session source id")

	_reset()
	Party.recruitMember(GWYNETH)
	var randomMemberEvent := _eventDefinition("journey_random_member", { "kind": "modifier", "modifier_id": "steady_hands", "scope": "member", "shootouts": 2 })
	var randomStarted: Dictionary = Events.start(_eventRequest(randomMemberEvent))
	_check(randomStarted.success and Events.getView().choices[0].available, "a random member modifier event previews as available")
	_check(Events.choose("apply").success and Events.isResultHeld(), "choosing a random member modifier holds its result")
	var randomSummary: Array = Events.getView().outcome_summary
	var randomTarget := ""
	for line in randomSummary:
		var summaryLine := str(line)
		if summaryLine.begins_with("Target: "):
			randomTarget = summaryLine.trim_prefix("Target: ").trim_suffix(".")
	_check([WALKER, GWYNETH].has(randomTarget), "the held modifier summary names its random active member")
	_check(Events.getView().outcome_summary.has("Target: %s." % randomTarget), "the held target stays stable across view refreshes")
	Events.acknowledge()
	var randomGranted: Array[Dictionary] = Party.getEventModifierSnapshot()
	_check(randomGranted.size() == 1 and randomGranted[0].member == randomTarget and randomGranted[0].scope == "member", "Continue grants the held target member, not a rerolled one")
	_check(randomGranted.size() == 1 and randomGranted[0].remaining_shootouts == 2, "the random member grant keeps its duration")

	_reset()
	var tradeEvent := _eventDefinition("journey_trade", { "kind": "trade", "resources": [{ "definition_id": "pelt", "quantity": 1 }], "modifier_id": "steady_hands", "scope": "member", "member": WALKER, "shootouts": 1 })
	Events.start(_eventRequest(tradeEvent))
	var unavailable: Dictionary = Events.getView().choices[0]
	_check(!unavailable.available and unavailable.reason == "insufficient_resources", "an unaffordable trade is disabled in the choosing view")
	_check(!Events.choose("apply").success and Events.getState() == EventSession.CHOOSING, "an unaffordable trade cannot become a held result")
	Events.cancelActive()

	_reset()
	_seedResource("pelt", 1)
	Events.start(_eventRequest(tradeEvent))
	_check(Events.getView().choices[0].available, "the trade becomes available once its resource is carried")
	Events.choose("apply")
	_check(Party.getResourceQuantity("pelt") == 1 and Party.getEventModifierSnapshot().is_empty(), "choosing the trade consumes and grants nothing")
	Events.acknowledge()
	_check(Party.getResourceQuantity("pelt") == 0 and Party.getEventModifierSnapshot().size() == 1, "Continue consumes the resource and grants the member modifier atomically")
	_check(Party.getEventModifierSnapshot()[0].member == WALKER and Party.getEventModifierSnapshot()[0].remaining_shootouts == 1, "the traded modifier keeps its member target and duration")

	_reset()
	_seedResource("pelt", 1)
	var shakenEvent := _eventDefinition("journey_shaken", { "kind": "modifier", "modifier_id": "shaken", "scope": "party", "shootouts": 3 })
	var mitigationEvent := _eventDefinition("journey_mitigation", { "kind": "trade", "resources": [{ "definition_id": "pelt", "quantity": 1 }], "modifier_id": "shaken_less", "scope": "party", "shootouts": 2 })
	Events.start(_eventRequest(mitigationEvent))
	_check(!Events.getView().choices[0].available and Events.getView().choices[0].reason == "modifier_not_active", "mitigation is unavailable without its matching negative modifier")
	Events.cancelActive()
	Events.start(_eventRequest(shakenEvent))
	Events.choose("apply")
	Events.acknowledge()
	_seedResource("pelt", 1)
	Events.start(_eventRequest(mitigationEvent))
	_check(Events.getView().choices[0].available, "mitigation becomes available while the matching modifier is active")
	Events.choose("apply")
	Events.acknowledge()
	var finalSnapshot: Array[Dictionary] = Party.getEventModifierSnapshot()
	_check(finalSnapshot.size() == 1 and finalSnapshot[0].definition_id == "shaken_less" and finalSnapshot[0].remaining_shootouts == 2, "Continue replaces the active negative modifier with the authored mitigation")

	_reset()
	var launchRequests := []
	var encounterEvent := _eventDefinition("journey_encounter", { "kind": "encounter", "poolZone": "wild_west" })
	var runtime := { "launchEncounter": func(request): launchRequests.append(request); return true }
	var locationRequest := _eventRequest(encounterEvent, "location")
	locationRequest.runtime_context["launchEncounter"] = runtime.launchEncounter
	var locationStarted: Dictionary = Events.start(locationRequest)
	_check(locationStarted.success, "a Location-surface event session starts")
	Events.choose("apply")
	Events.acknowledge()
	_check(launchRequests.size() == 1 and launchRequests[0].source == "location_event", "a Location-surface encounter prepares a location_event request")
	_check(launchRequests.size() == 1 and launchRequests[0].sourceId == "test:journey_encounter:apply", "the encounter source id keeps the event source and terminal choice id")


func _reset() -> void:
	if Events.isActive():
		Events.cancelActive()
	Events.resetForNewGame()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25


func _seedResource(definitionId: String, quantity: int) -> void:
	var catalog = ItemCatalogScript.new()
	var result: Dictionary = Party.addItems([catalog.makeStackable(definitionId, quantity)])
	_check(bool(result.get("success", false)), "test resource '%s' seeds" % definitionId)


func _seededRng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _modifierAmount(definitionId: String, statPath: String) -> int:
	var definition: Dictionary = ModifierDataScript.getDefinition(definitionId)
	for modifier in definition.get("modifiers", []):
		if modifier is Dictionary and str(modifier.get("stat", "")) == statPath:
			return int(modifier.get("amount", 0))
	return 0


func _modifier(definitionId: String, scope: String, member: String, shootouts: int, sourceId: String) -> Dictionary:
	return {
		"definition_id": definitionId,
		"scope": scope,
		"member": member,
		"remaining_shootouts": shootouts,
		"source_id": sourceId,
	}


func _modifierTransaction(modifiers: Array, consumes: Array = []) -> Dictionary:
	return { "money": 0, "items": [], "consume_resources": consumes, "modifiers": modifiers }


func _eventDefinition(eventId: String, outcome: Dictionary) -> Dictionary:
	return {
		"id": eventId, "title": eventId.capitalize(), "weight": 1, "start_step": "start",
		"steps": { "start": {
			"text": "A traveller offers a bargain.", "image_type": "item", "music": "",
			"choices": [
				{ "id": "apply", "label": "Accept", "result_text": "The bargain is struck.", "outcome": outcome },
				{ "id": "leave", "label": "Decline", "result_text": "You walk on.", "outcome": { "kind": "none" } },
			],
		} },
	}


func _eventRequest(definition: Dictionary, surface := "overworld") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 73
	return {
		"surface": surface,
		"event_id": str(definition.id),
		"zone_id": "wild_west",
		"source_id": "test:%s" % str(definition.id),
		"origin": { "sceneKey": "overworld" },
		"definition": definition,
		"runtime_context": { "zoneId": "wild_west", "origin": { "sceneKey": "overworld" }, "rng": rng },
	}


func _cleanup() -> void:
	if Events.isActive():
		Events.cancelActive()
	Events.resetForNewGame()
	Party.resetForNewGame()
	Locations.resetForNewGame()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

