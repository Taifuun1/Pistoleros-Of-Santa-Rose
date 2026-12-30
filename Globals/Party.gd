extends Node

## Party state (Docs/System Design/Shootout/Death Injury and Retreat.md): one
## shared party level, journey injuries and the money pouch. Fighters start each
## Shootout at effective max HP; persistent knockout/downed state is removed.
## All fighters' post-fight state flows through applyFightResults().
## Inventories/equipment follow Docs/System Design/Journal/Inventory and Equipment.md.
## Vamoose routing/loss and the versioned New Game snapshot land here too.

signal inventoryChanged
signal moneyChanged
signal equipmentChanged(memberKey: String)
## Empty memberKey means the whole party changed (fight results, town reset, Vamoose).
signal partyChanged(memberKey: String)

const InventoryRulesScript = preload("res://Globals/InventoryRules.gd")
const CylinderPatternsScript = preload("res://Globals/CylinderPatterns.gd")
const CharacterStatCalculatorScript = preload("res://Globals/CharacterStatCalculator.gd")
const CombatLoadoutProjectorScript = preload("res://Globals/CombatLoadoutProjector.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")
const ActorDefinitionsScript = preload("res://Globals/ActorDefinitions.gd")
const ResourceConversionScript = preload("res://Globals/ResourceConversion.gd")
const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")
const EventModifierProjectorScript = preload("res://Shootout/EventModifierProjector.gd")
const EVENT_MODIFIER_PREFIX := "event_modifier_"
const INVENTORY_CAPACITY = 24
## Belt entries reference a carried consumable stack. Enemy actor belts are
## separate content and stay name-based.
const RESERVABLE_ITEM_TYPES = ["consumable"]
## Party membership: the canonical starter plus the prologue recruits. Stats,
## classes, magazines, Moves and weapons come from Data/Actors through
## ActorDefinitions, so the roster and the Shootout cannot drift.
const STARTING_MEMBER := "Walker Langley"
const RECRUIT_MEMBERS := ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]
## Membership-owned Rodeos for members whose actor file authors none. An actor
## file that authors `rodeo` is authoritative for that member.
const MEMBER_RODEOS := {
	"Gwyneth Remington": "backpocket check",
	"Aiyana": "happy shot",
	"Manuel Cárdenas": "camaradería",
	"Morrison Branson": "camp caretaker",
}
## Starter belt reservations: Walker carries one Paregoric at New Game. Every
## other member starts with an empty belt.
const STARTER_BELT_RESERVATIONS := {
	"Walker Langley": [{ "instanceId": "starter_paregoric", "combatId": "Paregoric", "quantity": 1 }],
}

# Placeholder: MxHP portion lost when fleeing a fight.
const FLEE_MXHP_LOSS = 0.2
# Placeholder: HP lost per point of MxHP lost to injuries.
const DEFAULT_INJURY_RATE = 4
## Save/New Game snapshot format for Party exportState()/importState(). Version 2
## adds each member's selected active Move loadout. Version 3 adds the ordered
## four-slot formation and the archived departed-member store. Version 4 adds
## persistent journey modifiers and their instance counter.
const STATE_FORMAT_VERSION := 4
## Version 1 carried no selected loadout, which defaults to the canonical moves.
const LEGACY_STATE_FORMAT_VERSION := 1
## Version 2 added selected Move loadouts but no persisted formation.
const MOVE_LOADOUT_STATE_FORMAT_VERSION := 2
const FORMATION_SIZE := 4
## Vamoose carried-inventory loss (Docs/System Design/Content and Balance
## Catalog.md): 15% of occupied carried stacks, rounded up, minimum one while
## non-empty. Named and injectable so balance changes stay in one place.
const VAMOOSE_STACK_LOSS_FRACTION := 0.15

var level = 1
## Provisional New Game balance used for vertical-slice acceptance
## (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md, starting money).
## Reset tests compare against the canonical Party baseline, not this value.
var money = 25
var inventory = [{
	"instanceId": "starter_paregoric",
	"definitionId": "paregoric",
	"itemType": "consumable",
	"quantity": 1,
}]
var inventoryManagementAllowed := false
var classesData = {}
var rodeosData = {}
## Authored Move catalog. The loadout commands and the fight projection both read
## this one source; empty means no Move catalog was resolved (fail closed).
var movesData = {}

var _inventoryRules
var _statCalculator
var _itemCatalog
var _inventoryDataAvailable := false
var _characterDataAvailable := false
var _nextInstanceNumber := 1
var _eventModifiers: Array[Dictionary] = []
var _nextEventModifierNumber := 1
## Process-local settled minigame attempt ids; never part of a save payload.
var _settledMinigameAttempts := {}
## Canonical New Game baseline captured before any gameplay mutation.
var _newGameBaseline := {}

## Walker is the canonical starter; every other member joins through the
## authored recruit roster below. Combat definitions come from Data/Actors.
var party = {}
## Four starting columns (column 1 at index 0), each holding an available member
## key or null. Party owns this state; snapshots and commands return copies.
var formation: Array = [null, null, null, null]
## Recruited members that are currently unavailable. Their complete mutable
## state is retained here for a later recruitMember() restoration.
var _departedMembers = {}


## The authored definition of a party member: the actor file plus the
## Party-owned Rodeo fallback and a starter equipment instance.
## @param memberKey String authored member key (data.actorName)
func _buildMember(memberKey: String) -> Dictionary:
	if !isAuthoredMember(memberKey):
		return {}
	var definition: Dictionary = ActorDefinitionsScript.byName(memberKey)
	if definition.is_empty():
		push_error("Party: no authored actor definition for '%s'." % memberKey)
		return {}
	var moves: Array = _stringArray(definition.get("moves", []))
	var weapon = definition.get("weapon", {})
	var family := ""
	var baseDamage := 0
	var weaponId := ""
	if weapon is Dictionary:
		family = str((weapon as Dictionary).get("weapon", ""))
		baseDamage = int((weapon as Dictionary).get("baseDamage", 0))
		weaponId = str((weapon as Dictionary).get("definitionId", ""))
	var rodeo = definition.get("rodeo", null)
	if rodeo == null:
		rodeo = MEMBER_RODEOS.get(memberKey, null)
	var member := {
		"actorName": str(definition.get("actorName", memberKey)),
		"hp": int(definition.get("hp", 1)),
		"walkingSpeed": int(definition.get("walkingSpeed", 0)),
		"runningSpeed": int(definition.get("runningSpeed", 0)),
		"stats": _duplicateDictionary(definition.get("stats", {})),
		"rodeo": rodeo,
		"baseMaxHp": int(definition.get("hp", 1)),
		"injuryDamage": 0,
		"injuryRate": DEFAULT_INJURY_RATE,
		"characterClass": str(definition.get("characterClass", "")),
		# The authored Moves are both the direct grants and the starter selection.
		"innateMoves": moves.duplicate(),
		"moves": moves.duplicate(),
		"beltReservations": _duplicateArray(STARTER_BELT_RESERVATIONS.get(memberKey, [])),
		"magazine": _duplicateArray(definition.get("magazine", [])),
		"equipment": _starterEquipment("starter_%s_weapon" % _memberSlug(memberKey), family, baseDamage, weaponId),
	}
	var innate = definition.get("innateMoves", [])
	if innate is Array and !(innate as Array).is_empty():
		member["innateMoves"] = _stringArray(innate)
	return member


## @param memberKey String authored member key
## @return Dictionary fresh member definition, or {} for an unknown key
func _recruitData(memberKey: String) -> Dictionary:
	return _buildMember(memberKey)


## Membership source for saves and the Journal: the starter plus the authored
## recruits. Unknown keys fail closed.
func isAuthoredMember(memberKey: String) -> bool:
	return memberKey == STARTING_MEMBER or RECRUIT_MEMBERS.has(memberKey)


func _canonicalMemberOrder() -> Array:
	var order := [STARTING_MEMBER]
	order.append_array(RECRUIT_MEMBERS)
	return order


func _normalizeFormation(candidate: Array, availableMembers: Dictionary) -> Array:
	var result: Array = [null, null, null, null]
	for index in range(mini(candidate.size(), FORMATION_SIZE)):
		var key = candidate[index]
		if !(key is String) or !availableMembers.has(key) or result.has(key):
			continue
		result[index] = key
	for index in FORMATION_SIZE:
		if result[index] != null:
			continue
		for memberKey in _canonicalMemberOrder():
			if availableMembers.has(memberKey) and !result.has(memberKey):
				result[index] = memberKey
				break
	return result


func _formationFailure(reason: String, memberKey: String) -> Dictionary:
	return { "success": false, "reason": reason, "memberKey": memberKey }


func toggleActorAtFormationPosition(memberKey: String, column: int) -> Dictionary:
	if !inventoryManagementAllowed:
		return _formationFailure("management_unavailable", memberKey)
	if !party.has(memberKey):
		return _formationFailure("unknown_member", memberKey)
	if column < 1 or column > FORMATION_SIZE:
		return _formationFailure("invalid_position", memberKey)
	var candidate: Array = formation.duplicate()
	var targetIndex := column - 1
	var previousIndex := candidate.find(memberKey)
	if previousIndex == targetIndex:
		candidate[targetIndex] = null
	else:
		if previousIndex >= 0:
			candidate[previousIndex] = null
		candidate[targetIndex] = memberKey
	var normalized := _normalizeFormation(candidate, party)
	if normalized == formation:
		return { "success": true, "reason": "no_change", "changed": false, "memberKey": memberKey }
	formation = normalized
	partyChanged.emit("")
	return {
		"success": true,
		"reason": "",
		"changed": true,
		"memberKey": memberKey,
		"formation": formation.duplicate(),
	}


func getFightFormation() -> Array:
	var result := []
	for index in FORMATION_SIZE:
		var memberKey = formation[index] if index < formation.size() else null
		if memberKey is String and party.has(memberKey):
			result.append({ "memberKey": memberKey, "column": index + 1 })
	return result


func _allMemberStateStores() -> Array:
	return [party, _departedMembers]


## Stable instance-id slug for a member key ("Manuel Cárdenas" ->
## "manuel"), so starter equipment ids never depend on accents and keep the
## existing short convention.
func _memberSlug(memberKey: String) -> String:
	var folded := memberKey.to_lower().strip_edges().get_slice(" ", 0)
	for pair in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ñ", "n"]]:
		folded = folded.replace(str(pair[0]), str(pair[1]))
	var slug := ""
	for index in folded.length():
		var character := folded[index]
		slug += character if character.is_valid_identifier() or character.is_valid_int() else "_"
	while slug.contains("__"):
		slug = slug.replace("__", "_")
	return slug


## Applies the authoritative progression level pushed by Quests. Refuses values
## below one and emits one whole-party change when the level actually changes.
## @param levelValue int derived main-quest level from Quests
func applyProgressionLevel(levelValue: int) -> bool:
	if levelValue < 1 or levelValue == level:
		return false
	level = levelValue
	partyChanged.emit("")
	return true


## Starter weapon equipment for a recruited member: authored base identity only,
## no rolled affixes (the member equips better gear through the Journal later).
func _starterEquipment(instanceId: String, family: String, baseDamage: int, weaponId := "") -> Dictionary:
	var weaponBase := WeaponDataScript.new().getWeaponBase(weaponId)
	var displayName := family.capitalize()
	if !weaponBase.is_empty():
		displayName = str(weaponBase.get("name", displayName))
	var definitionId := weaponId if weaponId != "" else "starter_" + family
	return {
		"weapon": {
			"instanceId": instanceId,
			"definitionId": definitionId,
			"itemType": "weapon",
			"quantity": 1,
			"name": displayName,
			"baseName": displayName,
			"family": family,
			"familyNoun": family.capitalize(),
			"baseDamage": baseDamage,
			"stats": {},
			"sprite": "",
			"zone": "anywhere",
			"rarity": "common",
			"rarityName": "Trail-Worn",
			"prefix": {},
			"suffix": {},
		},
		"headwear": null,
		"bandana": null,
		"duster": null,
		"belt": null,
		"trousers": null,
		"justins": null,
	}


## New Game baseline: capture the canonical starter state before any gameplay
## mutation so resetForNewGame() can restore it exactly.
func _init() -> void:
	party = { STARTING_MEMBER: _recruitData(STARTING_MEMBER) }
	formation = [STARTING_MEMBER, null, null, null]
	_departedMembers = {}
	_newGameBaseline = {
		"money": money,
		"level": level,
		"inventory": inventory.duplicate(true),
		"nextInstanceNumber": _nextInstanceNumber,
		"eventModifiers": [],
		"nextEventModifierNumber": 1,
		"party": party.duplicate(true),
		"formation": formation.duplicate(),
		"departedMembers": _departedMembers.duplicate(true),
	}


func _ready() -> void:
	var catalog = ItemCatalogScript.new()
	var shootoutGlobals = get_node_or_null("/root/Shootout")
	var classDefinitions = shootoutGlobals.classesData if shootoutGlobals != null else {}
	var rodeoDefinitions = shootoutGlobals.rodeosData if shootoutGlobals != null else {}
	var moveDefinitions = shootoutGlobals.movesData if shootoutGlobals != null else {}
	configureInventory(catalog, classDefinitions)
	configureCharacterData(classDefinitions, rodeoDefinitions, moveDefinitions)
	# Single Town recovery boundary: recovery runs from the Locations command,
	# not from scene loads or vendor-room returns.
	var locations = get_node_or_null("/root/Locations")
	if locations != null and locations.has_signal("townEntered"):
		locations.townEntered.connect(_on_town_entered)


## Test/headless initialization seam: installs the catalog and class definitions
## without touching inventory contents. Invalid catalog data fails closed.
func configureInventory(catalog, classDefinitions := {}) -> void:
	if _inventoryRules == null:
		_inventoryRules = InventoryRulesScript.new()
	if _statCalculator == null:
		_statCalculator = CharacterStatCalculatorScript.new()
	_itemCatalog = catalog
	classesData = classDefinitions
	_inventoryDataAvailable = _itemCatalog != null and _itemCatalog.validate().is_empty()


## Test/headless initialization seam for the Journal Character tab: installs
## immutable class/Rodeo/Move read data independently of inventory availability.
func configureCharacterData(classDefinitions: Dictionary, rodeoDefinitions: Dictionary, moveDefinitions: Dictionary = {}) -> void:
	_ensureStatCalculator()
	classesData = classDefinitions.duplicate(true)
	rodeosData = rodeoDefinitions.duplicate(true)
	movesData = moveDefinitions.duplicate(true)
	_characterDataAvailable = true


func isCharacterDataAvailable() -> bool:
	return _characterDataAvailable and _statCalculator != null


## Move-loadout commands need both the character data and the authored Move
## catalog; a missing catalog fails closed instead of accepting unknown ids.
func isMoveLoadoutDataAvailable() -> bool:
	return isCharacterDataAvailable() and !movesData.is_empty()


## Adds an authored main-party member. Idempotent; unknown ids fail
## closed. Membership is part of the Party snapshot, the Journal roster and the
## fight-data projection.
func recruitMember(memberKey: String) -> Dictionary:
	if !isAuthoredMember(memberKey):
		return { "success": false, "reason": "unknown_member", "memberKey": memberKey }
	if party.has(memberKey):
		return { "success": true, "reason": "already_recruited", "memberKey": memberKey }
	var recruit := {}
	if _departedMembers.has(memberKey):
		recruit = _duplicateDictionary(_departedMembers[memberKey])
	else:
		recruit = _recruitData(memberKey)
	if recruit.is_empty():
		return { "success": false, "reason": "unknown_member", "memberKey": memberKey }
	party[memberKey] = recruit
	_departedMembers.erase(memberKey)
	formation = _normalizeFormation(formation, party)
	partyChanged.emit("")
	return { "success": true, "reason": "", "memberKey": memberKey }


func departMember(memberKey: String) -> Dictionary:
	if !isAuthoredMember(memberKey):
		return { "success": false, "reason": "unknown_member", "memberKey": memberKey }
	if !party.has(memberKey):
		if _departedMembers.has(memberKey):
			return { "success": true, "reason": "already_departed", "memberKey": memberKey }
		return { "success": false, "reason": "unknown_member", "memberKey": memberKey }
	var departing: Dictionary = _duplicateDictionary(party[memberKey])
	var candidateFormation: Array = formation.duplicate()
	for index in candidateFormation.size():
		if candidateFormation[index] == memberKey:
			candidateFormation[index] = null
	party.erase(memberKey)
	_departedMembers[memberKey] = departing
	formation = _normalizeFormation(candidateFormation, party)
	partyChanged.emit("")
	return { "success": true, "reason": "", "memberKey": memberKey }


func isRecruited(memberKey: String) -> bool:
	return party.has(memberKey)


## Read-only active member keys in canonical roster order for random member
## selection and other callers that need the whole current roster.
func getRecruitedMemberKeys() -> Array[String]:
	var result: Array[String] = []
	for memberKey in _canonicalMemberOrder():
		if party.has(memberKey):
			result.append(str(memberKey))
	for memberKey in party:
		var key := str(memberKey)
		if !result.has(key):
			result.append(key)
	return result


## Read-only character-sheet projection (Docs/System Design/Journal/
## Character.md). Returns fresh deep copies in authoritative party order and
## never reads inventory, mutates members, or performs combat work.
func getCharacterJournalSnapshot() -> Dictionary:
	var snapshot = {
		"level": level,
		"members": [],
		"formation": formation.duplicate(),
		"managementAllowed": inventoryManagementAllowed,
	}
	if !isCharacterDataAvailable():
		return snapshot
	for memberKey in party:
		var member = party[memberKey]
		var key = str(memberKey)
		if key.is_empty() or !(member is Dictionary):
			push_warning("Party: ignored invalid character member '%s'." % key)
			continue
		var projection = _statCalculator.projectCharacter(member, _classDataFor(member), _journalContext(member))
		if !(projection is Dictionary) or !(projection.get("statRows", null) is Array) or !(projection.get("modifiers", null) is Array):
			push_warning("Party: ignored invalid character projection for '%s'." % key)
			continue
		snapshot.members.append({
			"key": key,
			"actorName": str(member.get("actorName", key)),
			"characterClass": str(member.get("characterClass", "")),
			# Members are never persistently downed outside combat.
			# The field remains only for Journal compatibility.
			"downed": false,
			# HP is not carried between fights: the Journal shows effective max HP.
			"hp": int(projection.get("mxHp", projection.get("hp", 0))),
			"mxHp": int(projection.get("mxHp", 0)),
			"statRows": projection.get("statRows", []).duplicate(true),
			"modifiers": projection.get("modifiers", []).duplicate(true),
			"rodeo": _projectRodeo(member.get("rodeo", null)),
			# Move activation reads the same projection the fight uses; the tab
			# never owns the loadout itself.
			"moveLoadout": getMoveLoadoutSnapshot(key),
			"shootoutColumn": formation.find(key) + 1,
		})
	return snapshot


## Display metadata only; never scales, registers, or triggers a Rodeo.
func _projectRodeo(rodeoValue):
	if rodeoValue == null:
		return null
	var key = str(rodeoValue)
	if key.strip_edges().is_empty():
		return null
	var definition = _findRodeoDefinition(key)
	if definition == null:
		return { "key": key, "available": false, "name": key, "description": "" }
	return {
		"key": key,
		"available": true,
		"name": str(definition.get("name", key)),
		"description": str(definition.get("description", "")),
	}


func _findRodeoDefinition(rodeoKey: String):
	for dataName in rodeosData:
		if str(dataName).to_lower() == rodeoKey.to_lower():
			var definition = rodeosData[dataName]
			return definition if definition is Dictionary else null
	return null


func isInventoryDataAvailable() -> bool:
	return _inventoryDataAvailable and _inventoryRules != null


func setInventoryManagementAllowed(allowed: bool) -> void:
	inventoryManagementAllowed = allowed


## Lightweight projection for Supply HUD/commands: carried items and member
## identity only, avoiding fight/equipment/belt projection work and warnings.
func getSupplySnapshot() -> Dictionary:
	var snapshot = { "items": [], "members": [] }
	if !isInventoryDataAvailable():
		return snapshot
	for entry in inventory:
		var projected = _inventoryRules.projectItem(entry, _itemCatalog)
		if !projected.is_empty():
			snapshot.items.append(projected)
	for memberKey in party:
		var member = party[memberKey]
		snapshot.members.append({
			"key": memberKey,
			"actorName": str(member.get("actorName", memberKey)) if member is Dictionary else str(memberKey),
		})
	return snapshot


func getInventorySnapshot() -> Dictionary:
	var snapshot = {
		"capacity": INVENTORY_CAPACITY,
		"used": inventory.size(),
		"money": money,
		"managementAllowed": inventoryManagementAllowed,
		"items": [],
		"members": [],
	}
	if !isInventoryDataAvailable():
		return snapshot
	for entry in inventory:
		var projected = _inventoryRules.projectItem(entry, _itemCatalog)
		if projected.is_empty():
			push_warning("Party: ignored invalid inventory entry '%s'." % entry)
			continue
		snapshot.items.append(projected)
	for memberKey in party:
		var member = party[memberKey]
		var equipment = {}
		for slot in InventoryRulesScript.EQUIPMENT_SLOTS:
			var equipped = member.get("equipment", {}).get(slot, null) if member.get("equipment", {}) is Dictionary else null
			equipment[slot] = equipped.duplicate(true) if equipped is Dictionary else null
		snapshot.members.append({
			"key": memberKey,
			"actorName": str(member.get("actorName", memberKey)),
			"equipment": equipment,
			"belt": getBeltSnapshot(memberKey),
			"fightData": _fightDataFor(member),
		})
	return snapshot


## Validates and commits a batch atomically. Capacity overflow is a valid result,
## not a command failure. The private candidate inventory is never returned.
func addItems(items: Array) -> Dictionary:
	if !isInventoryDataAvailable():
		return _addFailure("data_unavailable")
	var plan = _inventoryRules.planAdd(
		inventory,
		items,
		INVENTORY_CAPACITY,
		_itemCatalog,
		_nextInstanceNumber
	)
	if !plan.success:
		return _publicAddResult(plan)
	inventory = plan.inventory
	_nextInstanceNumber = int(plan.nextInstanceNumber)
	if !plan.accepted.is_empty():
		inventoryChanged.emit()
	return _publicAddResult(plan)


func addItem(item: Dictionary) -> Dictionary:
	return addItems([item])


## All-or-nothing capacity pre-check: true when the whole batch
## would be accepted with no overflow and no partial acceptance. Nothing is
## mutated — callers use it to refuse before granting (secret reward claims).
func canAddItems(items: Array) -> bool:
	if !isInventoryDataAvailable():
		return false
	var plan = _inventoryRules.planAdd(
		inventory,
		items,
		INVENTORY_CAPACITY,
		_itemCatalog,
		_nextInstanceNumber
	)
	return bool(plan.success) and (plan.overflow as Array).is_empty() and !(plan.accepted as Array).is_empty()


## Converts one settled minigame attempt to inventory resources exactly once.
## @param attempt Dictionary: { attempt_id, source, outputs: [{definition_id, quantity}] }
func convertMinigameOutputs(attempt) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	var errors: Array = ResourceConversionScript.validateAttempt(attempt, _itemCatalog)
	if !errors.is_empty():
		return { "success": false, "reason": ResourceConversionScript.reasonForErrors(errors), "errors": errors }
	var attemptId := str(attempt.get("attempt_id", ""))
	if _settledMinigameAttempts.has(attemptId):
		return { "success": false, "reason": "already_settled" }
	var locations = _serviceNode("Locations")
	if locations == null or !locations.has_method("canGrantLoot") or !bool(locations.canGrantLoot()):
		return { "success": false, "reason": "off_trail" }
	var stackables := []
	for output in attempt.outputs:
		stackables.append(_itemCatalog.makeStackable(str(output.definition_id), int(output.quantity)))
	if !canAddItems(stackables):
		return { "success": false, "reason": "inventory_full" }
	var result := addItems(stackables)
	if !bool(result.get("success", false)):
		return { "success": false, "reason": str(result.get("reason", "grant_rejected")), "result": result }
	_settledMinigameAttempts[attemptId] = true
	return {
		"success": true,
		"reason": "",
		"granted": (result.get("accepted", []) as Array).duplicate(true),
		"acceptedInstanceIds": (result.get("acceptedInstanceIds", []) as Array).duplicate(),
		"source": str(attempt.get("source", "")),
	}


## Total carried units of one authored inventory resource across every stack.
func getResourceQuantity(definitionId: String) -> int:
	var total := 0
	if !isInventoryDataAvailable():
		return total
	for entryValue in inventory:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		if !_isResourceEntry(entry, definitionId):
			continue
		total += int(entry.get("quantity", 0))
	return total


## All-or-nothing minigame input consumption. Insufficient stock refuses the whole
## request without changing any stack; a successful request consumes the full set once.
## @param inputs Array[{ definition_id: String, quantity: int }]
func consumeMinigameInputs(inputs) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	var errors: Array = ResourceConversionScript.validateInputs(inputs, _itemCatalog)
	if !errors.is_empty():
		return { "success": false, "reason": ResourceConversionScript.reasonForInputErrors(errors), "errors": errors }
	var required := {}
	for inputValue in inputs:
		var input: Dictionary = inputValue
		required[str(input.definition_id)] = int(input.quantity)
	for idValue in required:
		var available := getResourceQuantity(str(idValue))
		if available < int(required[idValue]):
			return {
				"success": false,
				"reason": "insufficient_resources",
				"resource": str(idValue),
				"required": int(required[idValue]),
				"available": available,
			}
	var working: Array = inventory.duplicate(true)
	var remaining: Dictionary = required.duplicate()
	for index in range(working.size() - 1, -1, -1):
		var entry: Dictionary = working[index]
		var definitionId := str(entry.get("definitionId", ""))
		if !remaining.has(definitionId) or int(remaining[definitionId]) <= 0:
			continue
		if !_isResourceEntry(entry, definitionId):
			continue
		var take := mini(int(remaining[definitionId]), int(entry.get("quantity", 0)))
		if take <= 0:
			continue
		var left := int(entry.get("quantity", 0)) - take
		if left <= 0:
			working.remove_at(index)
		else:
			entry["quantity"] = left
		remaining[definitionId] = int(remaining[definitionId]) - take
	inventory = working
	_reconcileBeltReservations(false)
	inventoryChanged.emit()
	var consumed := []
	var ids: Array = required.keys()
	ids.sort()
	for idValue in ids:
		consumed.append({ "definition_id": str(idValue), "quantity": int(required[idValue]) })
	return { "success": true, "reason": "", "consumed": consumed }


## Read-only projection of every carried resource stack for the Trail Return.
## Rock/soil are included with value zero so the return can clean them up.
func getTrailResourceSummary() -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable", "hasResources": false, "money": 0, "resources": [] }
	var counts := {}
	var names := {}
	for entryValue in inventory:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		if !_isResourceEntry(entry):
			continue
		var definitionId := str(entry.get("definitionId", ""))
		counts[definitionId] = int(counts.get(definitionId, 0)) + int(entry.get("quantity", 0))
		if !names.has(definitionId):
			var definition: Dictionary = _itemCatalog.getDefinition(definitionId)
			names[definitionId] = str(definition.get("name", definitionId))
	var resources := []
	var total := 0
	var ids: Array = counts.keys()
	ids.sort()
	for idValue in ids:
		var definitionId := str(idValue)
		var quantity := int(counts[definitionId])
		var value := ResourceConversionScript.trailReturnValueFor(definitionId)
		var earned := quantity * value
		total += earned
		resources.append({
			"definition_id": definitionId,
			"name": str(names[definitionId]),
			"quantity": quantity,
			"value": value,
			"money": earned,
		})
	return { "success": true, "reason": "", "hasResources": !resources.is_empty(), "money": total, "resources": resources }


## Trail Return conversion: removes every carried resource stack once and pays the
## precomputed value; rock/soil are removed with zero reward. The result is computed
## before any stack is removed, so a refusal cannot half-apply.
func convertTrailResources() -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	var summary := getTrailResourceSummary()
	if !bool(summary.get("success", false)):
		return summary
	if !bool(summary.get("hasResources", false)):
		return { "success": true, "reason": "", "money": 0, "removed": [], "resources": [], "changed": false }
	var earned := int(summary.get("money", 0))
	var working := []
	var removed := []
	for entryValue in inventory:
		if !(entryValue is Dictionary):
			working.append(entryValue)
			continue
		var entry: Dictionary = entryValue
		if _isResourceEntry(entry):
			removed.append(entry.duplicate(true))
			continue
		working.append(entry)
	var moneyBefore: int = int(money)
	inventory = working
	money += earned
	_reconcileBeltReservations(false)
	inventoryChanged.emit()
	if money != moneyBefore:
		moneyChanged.emit()
	return {
		"success": true,
		"reason": "",
		"money": earned,
		"removed": removed,
		"resources": (summary.get("resources", []) as Array).duplicate(true),
		"changed": true,
	}


func _isResourceEntry(entry: Dictionary, definitionId := "") -> bool:
	if _itemCatalog == null:
		return false
	var entryId := str(entry.get("definitionId", ""))
	if !definitionId.is_empty() and entryId != definitionId:
		return false
	var definition: Dictionary = _itemCatalog.getDefinition(entryId)
	return !definition.is_empty() and str(definition.get("itemType", "")) == "resources"


## All-or-nothing quest-reward grant: items are capacity-checked first and
## committed together, then money is credited in the same command. Any invalid
## item, overflow or refusal leaves inventory, money and the id counter
## untouched. `moneyAmount` is non-negative. Returns the accepted/overflow-style
## result plus the credited `money` and resulting `moneyAfter`.
func grantRewards(items: Array, moneyAmount: int) -> Dictionary:
	if !isInventoryDataAvailable():
		return _addFailure("data_unavailable")
	if typeof(moneyAmount) != TYPE_INT or moneyAmount < 0:
		return _addFailure("invalid_amount")
	var rewardItems: Array = items
	var result = { "success": true, "reason": "", "accepted": [], "acceptedInstanceIds": [], "overflow": [] }
	var plan = {}
	if !rewardItems.is_empty():
		plan = _inventoryRules.planAdd(
			inventory,
			rewardItems,
			INVENTORY_CAPACITY,
			_itemCatalog,
			_nextInstanceNumber
		)
		if !bool(plan.get("success", false)):
			return _addFailure(str(plan.get("reason", "invalid_item")))
		if !(plan.get("overflow", []) as Array).is_empty():
			return _addFailure("insufficient_capacity")
		if (plan.get("accepted", []) as Array).is_empty():
			return _addFailure("invalid_item")
		result = _publicAddResult(plan)
	if !rewardItems.is_empty():
		inventory = plan.inventory
		_nextInstanceNumber = int(plan.nextInstanceNumber)
	var moneyBefore: int = int(money)
	money += moneyAmount
	if !rewardItems.is_empty():
		inventoryChanged.emit()
	if money != moneyBefore:
		moneyChanged.emit()
	result["money"] = moneyAmount
	result["moneyAfter"] = int(money)
	return result


# transaction: { money: int, items: Array, consume_resources: Array, modifiers: Array }
func applyEventTransaction(transaction: Dictionary) -> Dictionary:
	var allowed := ["money", "items", "consume_resources", "modifiers"]
	for keyValue in transaction:
		if !allowed.has(str(keyValue)):
			return _eventFailure("invalid_transaction")
	if !isInventoryDataAvailable():
		return _eventFailure("data_unavailable")
	if !inventoryManagementAllowed:
		return _eventFailure("management_unavailable")
	var moneyAmount = transaction.get("money", 0)
	if typeof(moneyAmount) != TYPE_INT or int(moneyAmount) < 0:
		return _eventFailure("invalid_transaction")
	var itemsValue = transaction.get("items", [])
	var consumesValue = transaction.get("consume_resources", [])
	var modifiersValue = transaction.get("modifiers", [])
	if !(itemsValue is Array) or !(consumesValue is Array) or !(modifiersValue is Array):
		return _eventFailure("invalid_transaction")
	var modifierPlan: Dictionary = _planEventModifiers(modifiersValue as Array)
	if !bool(modifierPlan.get("success", false)):
		return _eventFailure(str(modifierPlan.get("reason", "invalid_modifier")))
	var items: Array = itemsValue
	var consumes: Array = consumesValue
	var modifiers: Array = modifiersValue
	if int(moneyAmount) == 0 and items.is_empty() and consumes.is_empty() and modifiers.is_empty():
		return _eventFailure("invalid_transaction")
	var locations = _serviceNode("Locations")
	if locations == null or !locations.has_method("canGrantLoot") or !bool(locations.canGrantLoot()):
		return _eventFailure("off_trail")
	var inputErrors: Array = []
	if !consumes.is_empty():
		inputErrors = ResourceConversionScript.validateInputs(consumes, _itemCatalog)
	if !inputErrors.is_empty():
		return _eventFailure(ResourceConversionScript.reasonForInputErrors(inputErrors))
	var required := {}
	for consumeValue in consumes:
		var consume: Dictionary = consumeValue
		var definitionId := str(consume.definition_id)
		required[definitionId] = int(required.get(definitionId, 0)) + int(consume.quantity)
	var working: Array = inventory.duplicate(true)
	var available := {}
	for entryValue in working:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		if !_isResourceEntry(entry):
			continue
		var entryId := str(entry.get("definitionId", ""))
		available[entryId] = int(available.get(entryId, 0)) + int(entry.get("quantity", 0))
	var requiredIds: Array = required.keys()
	requiredIds.sort()
	for idValue in requiredIds:
		var neededId := str(idValue)
		if int(available.get(neededId, 0)) < int(required[neededId]):
			return _eventFailure("insufficient_resources")
	var remaining: Dictionary = required.duplicate()
	for index in range(working.size() - 1, -1, -1):
		var entry: Dictionary = working[index]
		var definitionId := str(entry.get("definitionId", ""))
		if !remaining.has(definitionId) or int(remaining[definitionId]) <= 0:
			continue
		if !_isResourceEntry(entry, definitionId):
			continue
		var take := mini(int(remaining[definitionId]), int(entry.get("quantity", 0)))
		if take <= 0:
			continue
		var left := int(entry.get("quantity", 0)) - take
		if left <= 0:
			working.remove_at(index)
		else:
			entry["quantity"] = left
		remaining[definitionId] = int(remaining[definitionId]) - take
	var accepted: Array = []
	var acceptedIds: Array = []
	var candidateNext := int(_nextInstanceNumber)
	if !items.is_empty():
		var plan = _inventoryRules.planAdd(working, items, INVENTORY_CAPACITY, _itemCatalog, candidateNext)
		if !bool(plan.get("success", false)):
			return _eventFailure(str(plan.get("reason", "invalid_item")))
		if !(plan.get("overflow", []) as Array).is_empty():
			return _eventFailure("insufficient_capacity")
		working = plan.inventory
		candidateNext = int(plan.nextInstanceNumber)
		accepted = (plan.accepted as Array).duplicate(true)
		acceptedIds = (plan.acceptedInstanceIds as Array).duplicate()
	var consumed: Array = []
	for idValue in requiredIds:
		consumed.append({ "definition_id": str(idValue), "quantity": int(required[idValue]) })
	var inventoryBefore: Array = inventory.duplicate(true)
	var moneyBefore := int(money)
	var modifiersChanged := !modifiers.is_empty()
	inventory = working
	_nextInstanceNumber = candidateNext
	money = moneyBefore + int(moneyAmount)
	_eventModifiers = modifierPlan.modifiers
	_nextEventModifierNumber = int(modifierPlan.next_number)
	if !consumed.is_empty():
		_reconcileBeltReservations(false)
	if inventory != inventoryBefore or !consumed.is_empty():
		inventoryChanged.emit()
	if int(money) != moneyBefore:
		moneyChanged.emit()
	if modifiersChanged:
		partyChanged.emit("")
	return {
		"success": true,
		"reason": "",
		"accepted": accepted,
		"acceptedInstanceIds": acceptedIds,
		"consumed": consumed,
		"money": int(moneyAmount),
		"moneyAfter": int(money),
		"granted_modifiers": (modifierPlan.granted as Array).duplicate(true),
		"replaced_modifiers": (modifierPlan.replaced as Array).duplicate(true),
	}


func _eventFailure(reason: String) -> Dictionary:
	return {
		"success": false,
		"reason": reason,
		"accepted": [],
		"acceptedInstanceIds": [],
		"consumed": [],
		"money": 0,
		"moneyAfter": int(money),
		"granted_modifiers": [],
		"replaced_modifiers": [],
	}


func getEventModifierSnapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for modifier in _eventModifiers:
		snapshot.append(modifier.duplicate(true))
	return snapshot


func consumeCompletedShootout() -> Dictionary:
	if _eventModifiers.is_empty():
		return { "success": true, "consumed": 0, "expired": [] }
	var remaining: Array[Dictionary] = []
	var expired: Array[String] = []
	for modifier in _eventModifiers:
		var candidate: Dictionary = modifier.duplicate(true)
		candidate["remaining_shootouts"] = int(candidate.get("remaining_shootouts", 0)) - 1
		if int(candidate.remaining_shootouts) <= 0:
			expired.append(str(candidate.get("instance_id", "")))
		else:
			remaining.append(candidate)
	var consumed := _eventModifiers.size()
	_eventModifiers = remaining
	partyChanged.emit("")
	return { "success": true, "consumed": consumed, "expired": expired }


static func auditEventModifierState(modifiersValue, nextValue, memberKeys: Dictionary) -> Dictionary:
	if !(modifiersValue is Array):
		return { "success": false, "reason": "invalid_state" }
	if typeof(nextValue) != TYPE_INT or int(nextValue) < 1:
		return { "success": false, "reason": "invalid_state" }
	var seen := {}
	var maxNumber := 0
	var allowed := ["instance_id", "definition_id", "scope", "member", "remaining_shootouts", "source_id"]
	for modifierValue in modifiersValue:
		if !(modifierValue is Dictionary):
			return { "success": false, "reason": "invalid_state" }
		var modifier: Dictionary = modifierValue
		for keyValue in modifier:
			if !allowed.has(str(keyValue)):
				return { "success": false, "reason": "invalid_state" }
		var instanceId := str(modifier.get("instance_id", ""))
		var instanceNumber := _eventModifierNumber(instanceId)
		if instanceNumber <= 0 or seen.has(instanceId):
			return { "success": false, "reason": "invalid_state" }
		seen[instanceId] = true
		maxNumber = maxi(maxNumber, instanceNumber)
		var definitionId := str(modifier.get("definition_id", ""))
		if ModifierDataScript.getDefinition(definitionId).is_empty():
			return { "success": false, "reason": "invalid_state" }
		var scope := str(modifier.get("scope", ""))
		var member := str(modifier.get("member", ""))
		if scope == EventModifierProjectorScript.SCOPE_MEMBER:
			if member == "" or !memberKeys.has(member):
				return { "success": false, "reason": "invalid_state" }
		elif scope == EventModifierProjectorScript.SCOPE_PARTY:
			if member != "":
				return { "success": false, "reason": "invalid_state" }
		else:
			return { "success": false, "reason": "invalid_state" }
		var remainingValue = modifier.get("remaining_shootouts", null)
		if typeof(remainingValue) != TYPE_INT or int(remainingValue) <= 0:
			return { "success": false, "reason": "invalid_state" }
		if typeof(modifier.get("source_id", null)) != TYPE_STRING:
			return { "success": false, "reason": "invalid_state" }
	if int(nextValue) <= maxNumber:
		return { "success": false, "reason": "invalid_state" }
	return { "success": true, "reason": "" }


static func _eventModifierNumber(instanceId: String) -> int:
	if !instanceId.begins_with(EVENT_MODIFIER_PREFIX):
		return -1
	var suffix := instanceId.substr(EVENT_MODIFIER_PREFIX.length())
	if suffix == "" or !suffix.is_valid_int():
		return -1
	var number := int(suffix)
	if number < 1 or str(number) != suffix:
		return -1
	return number


func _planEventModifiers(modifiers: Array) -> Dictionary:
	var candidate: Array[Dictionary] = []
	for existing in _eventModifiers:
		candidate.append(_duplicateDictionary(existing))
	var candidateNext := int(_nextEventModifierNumber)
	var granted := []
	var replaced := []
	var allowed := ["definition_id", "scope", "member", "remaining_shootouts", "source_id"]
	for modifierValue in modifiers:
		if !(modifierValue is Dictionary):
			return { "success": false, "reason": "invalid_modifier" }
		var descriptor: Dictionary = modifierValue
		for keyValue in descriptor:
			if !allowed.has(str(keyValue)):
				return { "success": false, "reason": "invalid_modifier" }
		var definitionId := str(descriptor.get("definition_id", ""))
		var definition: Dictionary = ModifierDataScript.getDefinition(definitionId)
		if definition.is_empty():
			return { "success": false, "reason": "invalid_modifier" }
		var scope := str(descriptor.get("scope", ""))
		if scope != EventModifierProjectorScript.SCOPE_MEMBER and scope != EventModifierProjectorScript.SCOPE_PARTY:
			return { "success": false, "reason": "invalid_modifier" }
		var member := str(descriptor.get("member", ""))
		if scope == EventModifierProjectorScript.SCOPE_PARTY:
			if member != "":
				return { "success": false, "reason": "invalid_modifier" }
		elif member == "" or !party.has(member):
			return { "success": false, "reason": "unknown_member" }
		var remainingValue = descriptor.get("remaining_shootouts", null)
		if typeof(remainingValue) != TYPE_INT or int(remainingValue) <= 0:
			return { "success": false, "reason": "invalid_modifier" }
		if typeof(descriptor.get("source_id", "")) != TYPE_STRING:
			return { "success": false, "reason": "invalid_modifier" }
		var replaces := str(definition.get("replaces", ""))
		if replaces != "":
			var matchingIndexes := []
			for index in candidate.size():
				var active: Dictionary = candidate[index]
				if str(active.get("definition_id", "")) != replaces:
					continue
				if str(active.get("scope", "")) != scope or str(active.get("member", "")) != member:
					continue
				matchingIndexes.append(index)
			if matchingIndexes.is_empty():
				return { "success": false, "reason": "modifier_not_active" }
			for index in matchingIndexes:
				replaced.append(str((candidate[index] as Dictionary).get("instance_id", "")))
			for index in range(matchingIndexes.size() - 1, -1, -1):
				candidate.remove_at(int(matchingIndexes[index]))
		var instanceId := "%s%d" % [EVENT_MODIFIER_PREFIX, candidateNext]
		candidateNext += 1
		var instance := {
			"instance_id": instanceId,
			"definition_id": definitionId,
			"scope": scope,
			"member": member,
			"remaining_shootouts": int(remainingValue),
			"source_id": str(descriptor.get("source_id", "")),
		}
		candidate.append(instance)
		granted.append(instance.duplicate(true))
	return {
		"success": true,
		"reason": "",
		"modifiers": candidate,
		"next_number": candidateNext,
		"granted": granted,
		"replaced": replaced,
	}


## Atomic vendor purchase: the whole batch must fit before money or inventory
## changes. Partial acceptance is failure here, unlike loot overflow.
func completePurchase(items: Array, totalPrice: int) -> Dictionary:
	if !isInventoryDataAvailable():
		return _addFailure("data_unavailable")
	if !inventoryManagementAllowed:
		return _addFailure("management_unavailable")
	if typeof(totalPrice) != TYPE_INT or totalPrice < 0:
		return _addFailure("invalid_price")
	if items.is_empty():
		return _addFailure("invalid_item")
	if money < totalPrice:
		return _addFailure("insufficient_money")
	var plan = _inventoryRules.planAdd(
		inventory,
		items,
		INVENTORY_CAPACITY,
		_itemCatalog,
		_nextInstanceNumber
	)
	if !plan.success:
		return _publicAddResult(plan)
	var result = _publicAddResult(plan)
	if !plan.overflow.is_empty():
		result["success"] = false
		result["reason"] = "insufficient_capacity"
		return result
	if plan.accepted.is_empty():
		result["success"] = false
		result["reason"] = "invalid_item"
		return result
	inventory = plan.inventory
	_nextInstanceNumber = int(plan.nextInstanceNumber)
	money -= totalPrice
	inventoryChanged.emit()
	moneyChanged.emit()
	result["totalPrice"] = totalPrice
	result["money"] = money
	return result


## Atomic vendor sale: removes exactly one carried gear instance and credits the
## authoritative quote once. Specialist category/sellable policy lives in the
## vendor service, not here.
func completeSale(instanceId: String, unitPrice: int) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if !inventoryManagementAllowed:
		return { "success": false, "reason": "management_unavailable" }
	if typeof(unitPrice) != TYPE_INT or unitPrice <= 0:
		return { "success": false, "reason": "invalid_price" }
	var index = _inventoryRules.inventoryIndex(inventory, instanceId)
	if index < 0:
		return { "success": false, "reason": "unknown_item" }
	var item = inventory[index]
	if !_inventoryRules.isValidGearEntry(item):
		return { "success": false, "reason": "not_equipment" }
	var sold = item.duplicate(true)
	inventory.remove_at(index)
	money += unitPrice
	inventoryChanged.emit()
	moneyChanged.emit()
	return {
		"success": true,
		"reason": "",
		"instanceId": instanceId,
		"definitionId": str(sold.get("definitionId", "")),
		"item": sold,
		"unitPrice": unitPrice,
		"money": money,
	}


## Bank deposit source: removes one carried gear instance and returns a deep
## copy with its complete rolled data and original instanceId.
func transferGearOut(instanceId: String) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if !inventoryManagementAllowed:
		return { "success": false, "reason": "management_unavailable" }
	var index = _inventoryRules.inventoryIndex(inventory, instanceId)
	if index < 0:
		return { "success": false, "reason": "unknown_item" }
	var item = inventory[index]
	if !_inventoryRules.isValidGearEntry(item):
		return { "success": false, "reason": "not_equipment" }
	var stored = item.duplicate(true)
	inventory.remove_at(index)
	inventoryChanged.emit()
	return { "success": true, "reason": "", "instanceId": instanceId, "item": stored }


## Bank withdrawal sink: inserts complete gear unchanged, preserving its id. The
## Bank service validates its own collection before calling this.
func transferGearIn(item: Dictionary) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if !inventoryManagementAllowed:
		return { "success": false, "reason": "management_unavailable" }
	if !_inventoryRules.isValidGearEntry(item):
		return { "success": false, "reason": "invalid_item" }
	var instanceId = str(item.get("instanceId", ""))
	if hasInstanceId(instanceId):
		return { "success": false, "reason": "duplicate_instance_id" }
	if inventory.size() >= INVENTORY_CAPACITY:
		return { "success": false, "reason": "insufficient_capacity" }
	var stored = item.duplicate(true)
	inventory.append(stored)
	_nextInstanceNumber = _inventoryRules.nextInstanceNumberAfter(instanceId, _nextInstanceNumber)
	inventoryChanged.emit()
	return { "success": true, "reason": "", "instanceId": instanceId, "item": stored }


## Exact one-unit consumption for supported out-of-combat effects. Not a generic
## effect dispatcher; the caller validates the effect before consuming.
func consumeItem(instanceId: String, expectedType: String) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if !inventoryManagementAllowed:
		return { "success": false, "reason": "management_unavailable" }
	var index = _inventoryRules.inventoryIndex(inventory, instanceId)
	if index < 0:
		return { "success": false, "reason": "unknown_item" }
	var entry = inventory[index]
	if str(entry.get("itemType", "")) != expectedType:
		return { "success": false, "reason": "wrong_item_type" }
	if int(entry.get("quantity", 0)) <= 0:
		return { "success": false, "reason": "invalid_quantity" }
	var definitionId = str(entry.get("definitionId", ""))
	if int(entry.quantity) == 1:
		inventory.remove_at(index)
	else:
		entry["quantity"] = int(entry.quantity) - 1
	_reconcileBeltReservations(false)
	inventoryChanged.emit()
	return {
		"success": true,
		"reason": "",
		"instanceId": instanceId,
		"definitionId": definitionId,
		"quantity": 1,
	}


## Canonical all-or-nothing Supply consumption across one or more exact carried
## stacks. Each entry is { "instanceId": String, "quantity": int } and may carry
## "definitionId" for an extra consistency check. Supplies are gameplay-owned
## (not Journal management UI), so the management gate does not apply; every
## stack and quantity is validated before any mutation, then one inventoryChanged
## signal fires.
func consumeSupplyStacks(stacks: Array) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if stacks.is_empty():
		return { "success": false, "reason": "invalid_stacks" }
	var working = inventory.duplicate(true)
	var consumeByInstance := {}
	var planned := []
	for stackValue in stacks:
		if !(stackValue is Dictionary):
			return { "success": false, "reason": "invalid_stacks" }
		var stack: Dictionary = stackValue
		var instanceId = stack.get("instanceId", null)
		if typeof(instanceId) != TYPE_STRING or str(instanceId).strip_edges().is_empty():
			return { "success": false, "reason": "invalid_stacks" }
		var id := str(instanceId)
		if consumeByInstance.has(id):
			return { "success": false, "reason": "invalid_stacks" }
		var quantityValue = stack.get("quantity", null)
		if typeof(quantityValue) != TYPE_INT or int(quantityValue) <= 0:
			return { "success": false, "reason": "invalid_quantity" }
		var expectedDefinition := ""
		if stack.has("definitionId"):
			if typeof(stack.get("definitionId")) != TYPE_STRING:
				return { "success": false, "reason": "invalid_stacks" }
			expectedDefinition = str(stack.get("definitionId"))
		var index = _inventoryRules.inventoryIndex(working, id)
		if index < 0:
			return { "success": false, "reason": "unknown_item" }
		var entry: Dictionary = working[index]
		if str(entry.get("itemType", "")) != "supply":
			return { "success": false, "reason": "wrong_item_type" }
		if expectedDefinition != "" and str(entry.get("definitionId", "")) != expectedDefinition:
			return { "success": false, "reason": "definition_mismatch" }
		if int(entry.get("quantity", 0)) < int(quantityValue):
			return { "success": false, "reason": "insufficient_quantity" }
		consumeByInstance[id] = int(quantityValue)
		planned.append({
			"instanceId": id,
			"definitionId": str(entry.get("definitionId", "")),
			"quantity": int(quantityValue),
		})
	var nextInventory := []
	for entryValue in inventory:
		var entry: Dictionary = (entryValue as Dictionary).duplicate(true)
		var entryId := str(entry.get("instanceId", ""))
		if consumeByInstance.has(entryId):
			var take := int(consumeByInstance[entryId])
			entry["quantity"] = int(entry.get("quantity", 0)) - take
			if int(entry.get("quantity", 0)) <= 0:
				continue
		nextInventory.append(entry)
	inventory = nextInventory
	_reconcileBeltReservations(false)
	inventoryChanged.emit()
	return { "success": true, "reason": "", "consumed": planned }


## True when a carried or equipped instance owns the id. Bank withdrawals use
## this to reject an id that already exists anywhere in Party.
func hasInstanceId(instanceId: String) -> bool:
	if instanceId == "":
		return false
	if _inventoryRules.inventoryIndex(inventory, instanceId) >= 0:
		return true
	for store in _allMemberStateStores():
		for member in store.values():
			if !(member is Dictionary):
				continue
			var equipment = member.get("equipment", {})
			if !(equipment is Dictionary):
				continue
			for slot in equipment:
				var item = equipment[slot]
				if item is Dictionary and str(item.get("instanceId", "")) == instanceId:
					return true
	return false


func dropItem(instanceId: String, quantity: int) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if !inventoryManagementAllowed:
		return { "success": false, "reason": "management_unavailable" }
	var index = _inventoryRules.inventoryIndex(inventory, instanceId)
	if index < 0:
		return { "success": false, "reason": "unknown_item" }
	var entry = inventory[index]
	if typeof(quantity) != TYPE_INT or quantity <= 0 or quantity > int(entry.quantity):
		return { "success": false, "reason": "invalid_quantity" }
	var projected = _inventoryRules.projectItem(entry, _itemCatalog)
	if projected.is_empty():
		return { "success": false, "reason": "data_unavailable" }
	if !bool(projected.get("droppable", false)):
		return { "success": false, "reason": "not_droppable" }
	var definitionId = str(entry.definitionId)
	if quantity == int(entry.quantity):
		inventory.remove_at(index)
	else:
		entry["quantity"] = int(entry.quantity) - quantity
	_reconcileBeltReservations(false)
	inventoryChanged.emit()
	return {
		"success": true,
		"reason": "",
		"instanceId": instanceId,
		"definitionId": definitionId,
		"quantity": quantity,
	}


func _publicAddResult(plan: Dictionary) -> Dictionary:
	var result = plan.duplicate(true)
	result.erase("inventory")
	result.erase("nextInstanceNumber")
	for index in result.overflow.size():
		var projected = _inventoryRules.projectItem(result.overflow[index], _itemCatalog)
		if !projected.is_empty() and projected.has("name"):
			result.overflow[index]["name"] = projected.name
	return result


func _addFailure(reason: String) -> Dictionary:
	return {
		"success": false,
		"reason": reason,
		"accepted": [],
		"acceptedInstanceIds": [],
		"overflow": [],
	}


## Persistent belt reservation (Docs/System Design/System Coherence.md, belt
## transaction boundaries): references an owned consumable stack and reserves a
## positive quantity no greater than the owned amount. Does not create items.
func reserveBeltItem(memberKey: String, instanceId: String, quantity: int) -> Dictionary:
	if !isInventoryDataAvailable():
		return _beltFailure("data_unavailable", memberKey)
	if !inventoryManagementAllowed:
		return _beltFailure("management_unavailable", memberKey)
	if !party.has(memberKey):
		return _beltFailure("unknown_member", memberKey)
	if typeof(quantity) != TYPE_INT or quantity <= 0:
		return _beltFailure("invalid_quantity", memberKey)
	var index = _inventoryRules.inventoryIndex(inventory, instanceId)
	if index < 0:
		return _beltFailure("unknown_item", memberKey)
	var entry = inventory[index]
	var projected = _inventoryRules.projectItem(entry, _itemCatalog)
	if projected.is_empty():
		return _beltFailure("data_unavailable", memberKey)
	if !RESERVABLE_ITEM_TYPES.has(str(projected.get("itemType", ""))):
		return _beltFailure("not_consumable", memberKey)
	var combatId = str(projected.get("combatId", ""))
	if combatId == "":
		return _beltFailure("not_consumable", memberKey)
	var member = party[memberKey]
	var reservations := _memberReservations(member)
	var existingIndex := _reservationIndex(reservations, instanceId)
	var reservedQuantity := int(reservations[existingIndex].get("quantity", 0)) if existingIndex >= 0 else 0
	var ownedQuantity := int(entry.get("quantity", 0))
	if quantity > ownedQuantity - reservedQuantity:
		return _beltFailure("exceeds_owned", memberKey)
	var effectiveBeltSpace := int(_calculateStats(member).get("beltSpace", -1))
	if existingIndex < 0 and effectiveBeltSpace >= 0 and reservations.size() >= effectiveBeltSpace:
		return _beltFailure("belt_full", memberKey)
	if existingIndex >= 0:
		reservations[existingIndex]["quantity"] = reservedQuantity + quantity
		reservations[existingIndex]["combatId"] = combatId
	else:
		reservations.append({ "instanceId": instanceId, "combatId": combatId, "quantity": quantity })
	inventoryChanged.emit()
	return {
		"success": true,
		"reason": "",
		"memberKey": memberKey,
		"instanceId": instanceId,
		"combatId": combatId,
		"quantity": quantity,
		"belt": getBeltSnapshot(memberKey),
	}


func unreserveBeltItem(memberKey: String, instanceId: String) -> Dictionary:
	if !isInventoryDataAvailable():
		return _beltFailure("data_unavailable", memberKey)
	if !inventoryManagementAllowed:
		return _beltFailure("management_unavailable", memberKey)
	if !party.has(memberKey):
		return _beltFailure("unknown_member", memberKey)
	var member = party[memberKey]
	var reservations := _memberReservations(member)
	var index := _reservationIndex(reservations, instanceId)
	if index < 0:
		return _beltFailure("unknown_reservation", memberKey)
	reservations.remove_at(index)
	inventoryChanged.emit()
	return {
		"success": true,
		"reason": "",
		"memberKey": memberKey,
		"instanceId": instanceId,
		"belt": getBeltSnapshot(memberKey),
	}


## UI/read projection. Invalid reservations are reported but never mutate Party.
func getBeltSnapshot(memberKey: String) -> Dictionary:
	if !isInventoryDataAvailable():
		return _beltFailure("data_unavailable", memberKey)
	if !party.has(memberKey):
		return _beltFailure("unknown_member", memberKey)
	var member = party[memberKey]
	var effectiveBeltSpace := int(_calculateStats(member).get("beltSpace", -1))
	var entries := []
	for reservation in _memberReservationsReadonly(member):
		if !(reservation is Dictionary):
			continue
		var instanceId := str(reservation.get("instanceId", ""))
		var combatId := str(reservation.get("combatId", ""))
		var reservedQuantity := int(reservation.get("quantity", 0))
		var index = _inventoryRules.inventoryIndex(inventory, instanceId)
		var ownedQuantity := 0
		var name := combatId
		var itemType := ""
		var combatMatches := false
		if index >= 0:
			ownedQuantity = int(inventory[index].get("quantity", 0))
			var projected = _inventoryRules.projectItem(inventory[index], _itemCatalog)
			if !projected.is_empty():
				name = str(projected.get("name", combatId))
				itemType = str(projected.get("itemType", ""))
				combatMatches = str(projected.get("combatId", "")) == combatId
		entries.append({
			"instanceId": instanceId,
			"combatId": combatId,
			"quantity": reservedQuantity,
			"ownedQuantity": ownedQuantity,
			"name": name,
			"itemType": itemType,
			"valid": index >= 0 and reservedQuantity > 0 and reservedQuantity <= ownedQuantity and combatMatches,
		})
	return {
		"success": true,
		"reason": "",
		"memberKey": memberKey,
		"beltSpace": effectiveBeltSpace,
		"unlimited": effectiveBeltSpace < 0,
		"used": entries.size(),
		"entries": entries,
	}


## Read-only Move loadout projection for the Journal: every grant with its
## origin plus the active selection and cap. It comes from the same projector the
## fight uses, so the UI and combat cannot disagree.
func getMoveLoadoutSnapshot(memberKey: String) -> Dictionary:
	if !isMoveLoadoutDataAvailable():
		return _moveFailure("data_unavailable", memberKey)
	if !party.has(memberKey):
		return _moveFailure("unknown_member", memberKey)
	var projection = CombatLoadoutProjectorScript.project(party[memberKey], _classDataFor(party[memberKey]))
	return {
		"success": true,
		"reason": "",
		"memberKey": memberKey,
		"cap": int(projection.cap),
		"used": (projection.active as Array).size(),
		"active": (projection.active as Array).duplicate(),
		"unavailableActive": (projection.dropped as Array).duplicate(),
		"available": _annotatedMoves(projection),
		"managementAllowed": inventoryManagementAllowed,
	}


## Activates one available granted Move. Validation is atomic: a rejection
## changes no member, loadout or signal.
func activateMove(memberKey: String, moveId: String) -> Dictionary:
	var context := _moveCommandContext(memberKey, moveId)
	if !bool(context.get("success", false)):
		return context
	var member: Dictionary = context.member
	var moveName := str(context.moveId)
	var active: Array = context.active
	if active.has(moveName):
		return _moveFailure("already_active", memberKey)
	if active.size() >= int(context.projection.cap):
		return _moveFailure("move_cap_reached", memberKey)
	member["moves"] = active + [moveName]
	partyChanged.emit(memberKey)
	return _moveCommandSuccess(memberKey, moveName)


## Deactivates one active Move. The last offensive Move cannot be removed, so a
## Party member can never be left without a way to finish a fight.
func deactivateMove(memberKey: String, moveId: String) -> Dictionary:
	var context := _moveCommandContext(memberKey, moveId)
	if !bool(context.get("success", false)):
		return context
	var member: Dictionary = context.member
	var moveName := str(context.moveId)
	var active: Array = context.active
	if !active.has(moveName):
		return _moveFailure("not_active", memberKey)
	var remaining: Array = active.duplicate()
	remaining.erase(moveName)
	if CombatLoadoutProjectorScript.hasOffensiveMove(active, movesData) and !CombatLoadoutProjectorScript.hasOffensiveMove(remaining, movesData):
		return _moveFailure("last_offensive_move", memberKey)
	member["moves"] = remaining
	partyChanged.emit(memberKey)
	return _moveCommandSuccess(memberKey, moveName)


## Shared command validation: data, policy, member, canonical id, availability
## and a currently valid selection.
func _moveCommandContext(memberKey: String, moveId: String) -> Dictionary:
	if !isMoveLoadoutDataAvailable():
		return _moveFailure("data_unavailable", memberKey)
	if !inventoryManagementAllowed:
		return _moveFailure("management_unavailable", memberKey)
	if !party.has(memberKey):
		return _moveFailure("unknown_member", memberKey)
	var moveName := moveId.strip_edges()
	if moveName == "" or !movesData.has(moveName):
		return _moveFailure("unknown_move", memberKey)
	var member: Dictionary = party[memberKey]
	var projection = CombatLoadoutProjectorScript.project(member, _classDataFor(member))
	if !(projection.dropped as Array).is_empty():
		return _moveFailure("invalid_loadout", memberKey)
	if !(projection.availableNames as Dictionary).has(moveName):
		return _moveFailure("move_not_available", memberKey)
	return {
		"success": true,
		"reason": "",
		"memberKey": memberKey,
		"moveId": moveName,
		"member": member,
		"active": (projection.active as Array).duplicate(),
		"projection": projection,
	}


func _annotatedMoves(projection: Dictionary) -> Array:
	var entries := []
	var active: Array = projection.active
	for entryValue in projection.available:
		var entry: Dictionary = entryValue
		var entryName := str(entry.get("name", ""))
		var definition = movesData.get(entryName, {})
		var moveData: Dictionary = definition if definition is Dictionary else {}
		var positions = moveData.get("positions", {})
		var actorUser := []
		if positions is Dictionary and positions.get("actorUser", null) is Array:
			for value in positions.actorUser:
				if typeof(value) == TYPE_INT:
					actorUser.append(value)
		entries.append({
			"name": entryName,
			"origin": str(entry.get("origin", "")),
			"slot": str(entry.get("slot", "")),
			"active": active.has(entryName),
			"offensive": CombatLoadoutProjectorScript.isOffensiveMove(entryName, movesData),
			"description": str(moveData.get("description", "")),
			"category": str(moveData.get("category", "")),
			"actorUser": actorUser,
			"icon": str(moveData.get("icon", "")),
		})
	return entries


func _moveCommandSuccess(memberKey: String, moveId: String) -> Dictionary:
	return {
		"success": true,
		"reason": "",
		"memberKey": memberKey,
		"moveId": moveId,
		"loadout": getMoveLoadoutSnapshot(memberKey),
	}


## Stable command failures so the Journal can show a readable reason.
func _moveFailure(reason: String, memberKey: String) -> Dictionary:
	return { "success": false, "reason": reason, "memberKey": memberKey, "moveId": "" }


func _beltFailure(reason: String, memberKey: String) -> Dictionary:
	return {
		"success": false,
		"reason": reason,
		"memberKey": memberKey,
		"entries": [],
	}


func _memberReservations(member: Dictionary) -> Array:
	if !(member.get("beltReservations") is Array):
		member["beltReservations"] = []
	return member.beltReservations


func _memberReservationsReadonly(member: Dictionary) -> Array:
	var reservations = member.get("beltReservations", [])
	return reservations if reservations is Array else []


func _reservationIndex(reservations: Array, instanceId: String) -> int:
	for index in reservations.size():
		var reservation = reservations[index]
		if reservation is Dictionary and str(reservation.get("instanceId", "")) == instanceId:
			return index
	return -1


## Fight start resolves each reservation into combat item names while retaining
## the source instance id for the one-shot consumption write-back.
func _fightDataFor(member: Dictionary) -> Dictionary:
	var data := _calculateStats(member)
	# Fighters always start a Shootout at effective max HP; HP is not carried
	# between fights.
	data["hp"] = int(data.get("mxHp", data.get("hp", 1)))
	data["baseFightMxHp"] = int(data.get("baseMaxHp", data.get("mxHp", data.get("hp", 1))))
	data["journeyInjuryPenalty"] = int(data.get("injuryPenalty", 0))
	# The fight receives the resolved active loadout, never the raw selection.
	var loadout = CombatLoadoutProjectorScript.project(member, _classDataFor(member))
	if !(loadout.dropped as Array).is_empty():
		push_warning("Party: '%s' has unavailable active Moves %s; they are not sent to the fight." % [str(member.get("actorName", "?")), str(loadout.dropped)])
	data["moves"] = (loadout.active as Array).duplicate()
	var projection := _combatBeltProjection(member, data)
	data["items"] = projection.items
	data["beltReservations"] = projection.reservations
	data["supplyCylinderModifiers"] = _supplyCylinderModifiersFor(str(member.get("actorName", "")))
	var eventModifiers = EventModifierProjectorScript.project(str(member.get("actorName", "")), getEventModifierSnapshot())
	eventModifiers.append_array(_supplyModifierEntries(str(member.get("actorName", ""))))
	data["eventStatModifiers"] = eventModifiers
	_applyResistanceModifiers(data, eventModifiers)
	return data


func _applyResistanceModifiers(data: Dictionary, eventModifiers: Array) -> void:
	var stats = data.get("stats", null)
	if !(stats is Dictionary):
		return
	var resistances = (stats as Dictionary).get("resistances", null)
	if !(resistances is Dictionary):
		return
	for effectType in ["bleed", "poison"]:
		var statKey := "resistances.%s" % effectType
		var delta := 0.0
		for entryValue in eventModifiers:
			if entryValue is Dictionary and str(entryValue.get("stat", "")) == statKey:
				delta += float(entryValue.get("amount", 0.0))
		if !is_zero_approx(delta):
			(resistances as Dictionary)[effectType] = float((resistances as Dictionary).get(effectType, 0.0)) + delta


func _supplyCylinderModifiersFor(actorName: String) -> Array:
	var mainLoop = Engine.get_main_loop()
	if !(mainLoop is SceneTree) or mainLoop.root == null:
		return []
	var supplies = mainLoop.root.get_node_or_null("Supplies")
	if supplies == null or !supplies.has_method("getCylinderModifiersForMember"):
		return []
	var modifiers = supplies.getCylinderModifiersForMember(actorName)
	return modifiers if modifiers is Array else []


func _combatBeltProjection(member: Dictionary, fightData: Dictionary) -> Dictionary:
	var items := []
	var resolved := []
	var effectiveBeltSpace := int(fightData.get("beltSpace", -1))
	for reservationValue in _memberReservationsReadonly(member):
		if !(reservationValue is Dictionary):
			continue
		if effectiveBeltSpace >= 0 and resolved.size() >= effectiveBeltSpace:
			break
		var reservation: Dictionary = reservationValue
		var instanceId := str(reservation.get("instanceId", ""))
		var combatId := str(reservation.get("combatId", ""))
		var index = _inventoryRules.inventoryIndex(inventory, instanceId)
		if index < 0:
			push_warning("Party: belt reservation '%s' references a missing item." % instanceId)
			continue
		var projected = _inventoryRules.projectItem(inventory[index], _itemCatalog)
		if projected.is_empty() or str(projected.get("combatId", "")) != combatId:
			push_warning("Party: belt reservation '%s' no longer matches its combat item." % instanceId)
			continue
		var quantity := mini(int(reservation.get("quantity", 0)), int(inventory[index].get("quantity", 0)))
		if quantity <= 0:
			continue
		resolved.append({ "instanceId": instanceId, "combatId": combatId, "quantity": quantity })
		for _use in quantity:
			items.append(combatId)
	return { "items": items, "reservations": resolved }


func getEquipmentPreview(memberKey: String, instanceId: String) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if !party.has(memberKey):
		return { "success": false, "reason": "unknown_member" }
	var index = _inventoryRules.inventoryIndex(inventory, instanceId)
	if index < 0:
		return { "success": false, "reason": "unknown_item" }
	var candidate = inventory[index].duplicate(true)
	var slot = _inventoryRules.equipmentSlot(candidate)
	if slot == "" or !_isValidEquipItem(candidate):
		return { "success": false, "reason": "not_equipment" }
	var member = party[memberKey]
	var classData = _classDataFor(member)
	var current = _calculateStats(member)
	var projected = _calculateStats(member, slot, candidate)
	var beltValid = int(projected.get("beltSpace", -1)) < 0 or _memberReservationsReadonly(member).size() <= int(projected.beltSpace)
	var loadout = CombatLoadoutProjectorScript.projectWithEquipment(member, classData, slot, candidate)
	var moveValid := (loadout.dropped as Array).is_empty()
	var reason := ""
	if !beltValid:
		reason = "belt_loadout_too_large"
	elif !moveValid:
		reason = "move_grant_lost"
	return {
		"success": true,
		"reason": reason,
		"memberKey": memberKey,
		"slot": slot,
		"current": current,
		"projected": projected,
		"deltas": _statCalculator.compare(current, projected, classData),
		"beltValid": beltValid,
		"moveValid": moveValid,
		"moveLoadout": loadout,
		"managementAllowed": inventoryManagementAllowed,
	}


func equipItem(memberKey: String, instanceId: String) -> Dictionary:
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable" }
	if !inventoryManagementAllowed:
		return { "success": false, "reason": "management_unavailable" }
	if !party.has(memberKey):
		return { "success": false, "reason": "unknown_member" }
	var index = _inventoryRules.inventoryIndex(inventory, instanceId)
	if index < 0:
		return { "success": false, "reason": "unknown_item" }
	var candidate = inventory[index].duplicate(true)
	var slot = _inventoryRules.equipmentSlot(candidate)
	if slot == "" or !_isValidEquipItem(candidate):
		return { "success": false, "reason": "not_equipment" }

	var member = party[memberKey]
	var projected = _calculateStats(member, slot, candidate)
	if int(projected.get("beltSpace", -1)) >= 0 and _memberReservationsReadonly(member).size() > int(projected.beltSpace):
		return { "success": false, "reason": "belt_loadout_too_large" }
	# An active equipment-granted Move must survive the swap: reject atomically
	# instead of silently trimming the loadout (same rule as the belt cap).
	var loadout = CombatLoadoutProjectorScript.projectWithEquipment(member, _classDataFor(member), slot, candidate)
	if !(loadout.dropped as Array).is_empty():
		return { "success": false, "reason": "move_grant_lost" }

	if !(member.get("equipment") is Dictionary):
		member["equipment"] = {}
	var equipment = member.equipment
	var oldItem = equipment.get(slot, null)
	inventory.remove_at(index)
	if oldItem is Dictionary:
		inventory.insert(index, oldItem.duplicate(true))
	equipment[slot] = candidate
	member["hp"] = mini(int(member.get("hp", projected.mxHp)), int(projected.mxHp))

	inventoryChanged.emit()
	equipmentChanged.emit(memberKey)
	partyChanged.emit(memberKey)
	return {
		"success": true,
		"reason": "",
		"memberKey": memberKey,
		"slot": slot,
		"equippedInstanceId": instanceId,
		"returnedInstanceId": str(oldItem.get("instanceId", "")) if oldItem is Dictionary else "",
	}


func _isValidEquipItem(item: Dictionary) -> bool:
	if !(item.get("stats") is Dictionary):
		return false
	if !CylinderPatternsScript.isItemPayloadValid(item):
		return false
	if item.get("itemType") == "weapon":
		return str(item.get("family", "")) != "" and typeof(item.get("baseDamage", null)) == TYPE_INT
	return item.get("itemType") == "equipment"


func _calculateStats(member: Dictionary, replacementSlot := "", replacementItem = null) -> Dictionary:
	_ensureStatCalculator()
	return _statCalculator.calculate(member, _classDataFor(member), replacementSlot, replacementItem, _attritionContext())


func _journalContext(member: Dictionary) -> Dictionary:
	var context := _attritionContext()
	var eventModifiers = EventModifierProjectorScript.project(str(member.get("actorName", "")), getEventModifierSnapshot())
	eventModifiers.append_array(_supplyModifierEntries(str(member.get("actorName", ""))))
	context["eventStatModifiers"] = eventModifiers
	return context


## Supply-owned projections (wagon tiers now; active Meal/Leisure buffs later)
## join the canonical journey modifier lane without being stored in Party.
func _supplyModifierEntries(actorName: String) -> Array:
	var mainLoop = Engine.get_main_loop()
	if !(mainLoop is SceneTree) or mainLoop.root == null:
		return []
	var supplies = mainLoop.root.get_node_or_null("Supplies")
	if supplies == null or !supplies.has_method("getStatModifierEntries"):
		return []
	var entries = supplies.getStatModifierEntries(actorName)
	return entries if entries is Array else []


## Attrition is injected into the pure calculator (Docs/System Design/System
## Coherence.md): Party resolves the authoritative Trail state, the calculator
## never reads Locations. Missing Locations (headless fixtures) stays On Trail.
func _attritionContext() -> Dictionary:
	var locations = null
	var mainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree and mainLoop.root != null:
		locations = mainLoop.root.get_node_or_null("Locations")
	if locations != null and locations.has_method("canApplyAttrition"):
		return { "applyAttrition": bool(locations.canApplyAttrition()) }
	return { "applyAttrition": true }


func _classDataFor(member: Dictionary) -> Dictionary:
	var classData = classesData.get(member.get("characterClass", ""), {})
	return classData if classData is Dictionary else {}


func _ensureStatCalculator() -> void:
	if _statCalculator == null:
		_statCalculator = CharacterStatCalculatorScript.new()


## Effective max HP: base plus Supply modifiers minus journey injuries, floor 1.
func effectiveMaxHp(member: Dictionary) -> int:
	var result := _calculateStats(member)
	var supply_delta := 0
	for entryValue in _supplyModifierEntries(str(member.get("actorName", ""))):
		if entryValue is Dictionary and str(entryValue.get("stat", "")) == "mxHp":
			supply_delta += int(entryValue.get("amount", 0))
	if supply_delta == 0:
		return int(result.get("mxHp", 1))
	var base_max := int(result.get("baseMaxHp", result.get("mxHp", 1)))
	var injury_penalty := int(result.get("injuryPenalty", 0))
	return maxi(1, base_max + supply_delta - injury_penalty)


## Keeps current HP equal to effective MxHP outside Shootouts after Supply state
## changes (wagon tier, meal/Leisure clears) without changing journey injury.
func reconcileHpToEffectiveMax() -> bool:
	var changed := false
	for memberValue in party.values():
		if !(memberValue is Dictionary):
			continue
		var member: Dictionary = memberValue
		var effective := effectiveMaxHp(member)
		if int(member.get("hp", effective)) != effective:
			member["hp"] = effective
			changed = true
	if changed:
		partyChanged.emit("")
	return changed


## The member's data prepared for a fight: effective MxHp, HP set to that max,
## equipment modifiers and belt reservations projected to combat items.
func getFightData(actorName: String) -> Dictionary:
	if !party.has(actorName):
		return {}
	return _fightDataFor(party[actorName])


## Post-fight write-back. Attrition, flee MxHP cost and loot commit only when
## the captured request is On Trail; Off-Trail fights and scene transitions must
## not change MxHP or grant rewards. Fighters return to effective max HP after
## the fight and keep no knockout/downed state. Loot is returned for the end
## screen so capacity overflow cannot be lost silently.
func applyFightResults(results: Dictionary) -> Dictionary:
	var onTrail := _resultsGrantAttrition(results)
	var lootResult = {}
	var beltResult = _commitBeltConsumption(results.get("beltConsumed", []))
	var changed = false
	if _reconcileBeltReservations():
		changed = true
	if onTrail and results.get("loot") is Dictionary:
		lootResult = applyLoot(results.loot)
	for actorName in results.get("party", {}):
		if !party.has(actorName):
			continue
		changed = true
		var state = results.party[actorName]
		var member = party[actorName]
		if onTrail:
			member["injuryDamage"] = int(member.get("injuryDamage", 0)) + int(state.get("injuryDamage", 0))
			if results.get("fled", false):
				_applyFleeCost(actorName)
		# HP is not carried between fights: return at the new effective max.
		member["hp"] = effectiveMaxHp(member)
	if changed:
		partyChanged.emit("")
	return { "loot": lootResult, "belt": beltResult }


## Production results carry the request's Trail snapshot; a missing key is a
## legacy/direct-test call and keeps the previous On-Trail behavior.
func _resultsGrantAttrition(results: Dictionary) -> bool:
	if results.get("trailState") is Dictionary:
		return bool(results.trailState.get("onTrail", false))
	return true


## Commits the Shootout's successful item records exactly once. Records are
## `{instanceId, combatId, quantity}`; multiples for the same instance are summed
## so a reservation quantity above one consumes the matching number of units.
## Any invalid record rejects the whole batch without mutating inventory.
func _commitBeltConsumption(records) -> Dictionary:
	var empty := { "success": true, "reason": "", "consumed": [] }
	if !(records is Array) or records.is_empty():
		return empty
	if !isInventoryDataAvailable():
		return { "success": false, "reason": "data_unavailable", "consumed": [] }
	var totals := {}
	var expectedCombatIds := {}
	for recordValue in records:
		if !(recordValue is Dictionary):
			return { "success": false, "reason": "invalid_item", "consumed": [] }
		var record: Dictionary = recordValue
		var instanceId := str(record.get("instanceId", ""))
		var combatId := str(record.get("combatId", ""))
		var quantity := int(record.get("quantity", 0))
		if instanceId == "" or combatId == "" or quantity <= 0:
			return { "success": false, "reason": "invalid_item", "consumed": [] }
		if expectedCombatIds.has(instanceId) and expectedCombatIds[instanceId] != combatId:
			return { "success": false, "reason": "invalid_item", "consumed": [] }
		expectedCombatIds[instanceId] = combatId
		totals[instanceId] = int(totals.get(instanceId, 0)) + quantity
	var candidate = inventory.duplicate(true)
	var consumed := []
	for instanceId in totals:
		var index = _inventoryRules.inventoryIndex(candidate, instanceId)
		if index < 0:
			return { "success": false, "reason": "unknown_item", "consumed": [] }
		var entry = candidate[index]
		var projected = _inventoryRules.projectItem(entry, _itemCatalog)
		if projected.is_empty() or str(projected.get("combatId", "")) == "":
			return { "success": false, "reason": "invalid_item", "consumed": [] }
		var combatId := str(projected.get("combatId", ""))
		if combatId != str(expectedCombatIds.get(instanceId, "")):
			return { "success": false, "reason": "invalid_item", "consumed": [] }
		var quantity := int(totals[instanceId])
		if quantity > int(entry.get("quantity", 0)):
			return { "success": false, "reason": "invalid_quantity", "consumed": [] }
		if quantity == int(entry.quantity):
			candidate.remove_at(index)
		else:
			entry["quantity"] = int(entry.quantity) - quantity
		consumed.append({ "instanceId": instanceId, "combatId": combatId, "quantity": quantity })
	inventory = candidate
	inventoryChanged.emit()
	return { "success": true, "reason": "", "consumed": consumed }


## Removes reservations whose owned stack is gone and clamps over-reserved
## quantities after consumption, drops, sales or imports. Unconsumed quantity
## stays owned and reserved.
func _reconcileBeltReservations(emitSignal := true) -> bool:
	if !isInventoryDataAvailable():
		return false
	var changed := false
	for store in _allMemberStateStores():
		for member in store.values():
			if !(member is Dictionary) or !(member.get("beltReservations") is Array):
				continue
			var kept := []
			for reservationValue in member.beltReservations:
				if !(reservationValue is Dictionary):
					changed = true
					continue
				var reservation: Dictionary = reservationValue
				var instanceId := str(reservation.get("instanceId", ""))
				var combatId := str(reservation.get("combatId", ""))
				var index = _inventoryRules.inventoryIndex(inventory, instanceId)
				if index < 0:
					changed = true
					continue
				var projected = _inventoryRules.projectItem(inventory[index], _itemCatalog)
				if projected.is_empty() or str(projected.get("combatId", "")) != combatId:
					changed = true
					continue
				var quantity := mini(int(reservation.get("quantity", 0)), int(inventory[index].get("quantity", 0)))
				if quantity <= 0:
					changed = true
					continue
				if quantity != int(reservation.get("quantity", 0)):
					changed = true
					reservation["quantity"] = quantity
				kept.append(reservation)
			if kept.size() != member.beltReservations.size():
				changed = true
			member["beltReservations"] = kept
	if changed and emitSignal:
		inventoryChanged.emit()
	return changed


## Loot from a won fight (Docs/System Design/Shootout/Rewards.md): money goes
## to the pouch and items go through the capacity-aware inventory command. Money
## applies independently when item data is invalid.
func applyLoot(loot: Dictionary) -> Dictionary:
	var moneyAdded = int(loot.get("money", 0))
	var moneyBefore = money
	money += moneyAdded
	var items = loot.get("items", [])
	var result = {}
	if items is Array:
		result = addItems(items)
	else:
		result = _addFailure("invalid_item")
	result["money"] = moneyAdded
	if money != moneyBefore:
		moneyChanged.emit()
	return result


## Signed, validated Party-money transfer for non-loot gambling settlement.
## @param delta int requested balance change; non-integers are rejected
## @return Dictionary { success, reason, delta, money }
func transferMoney(delta) -> Dictionary:
	if typeof(delta) != TYPE_INT:
		return { "success": false, "reason": "invalid_amount", "delta": 0, "money": money }
	var before := int(money)
	var next := maxi(0, before + int(delta))
	money = next
	if next != before:
		moneyChanged.emit()
	return { "success": true, "reason": "", "delta": next - before, "money": money }


## Fleeing costs a portion of MxHp (modeled as journey injury).
func applyFleeCost(actorName: String) -> void:
	if _applyFleeCost(actorName):
		partyChanged.emit(actorName)


## Batch-safe flee mutation: returns whether the member's injury actually changed.
func _applyFleeCost(actorName: String) -> bool:
	if !party.has(actorName):
		return false
	var member = party[actorName]
	var base = int(_calculateStats(member).get("baseMaxHp", member.get("baseMaxHp", member.get("hp", 1))))
	var rate = maxi(1, int(member.get("injuryRate", DEFAULT_INJURY_RATE)))
	var amount = int(ceil(base * FLEE_MXHP_LOSS * rate))
	if amount <= 0:
		return false
	member["injuryDamage"] = int(member.get("injuryDamage", 0)) + amount
	return true


## Town recovery command (single boundary): entering a Town restores injuries
## and full effective MxHP once through the Locations command.
func _on_town_entered(_locationId: String) -> void:
	resetInjury()


## Town entry: injuries reset to full effective MxHP.
func resetInjury() -> void:
	var changed = false
	for member in party.values():
		if int(member.get("injuryDamage", 0)) != 0:
			changed = true
			member["injuryDamage"] = 0
		member["hp"] = effectiveMaxHp(member)
	if changed:
		partyChanged.emit("")


## Event/canonical journey injury: adds injury damage to one member when
## `memberKey` is given, otherwise to the whole party. Trip injuries are
## attrition, so an Off-Trail call is refused before any member changes.
func applyInjury(amount: int, memberKey := "") -> Dictionary:
	if typeof(amount) != TYPE_INT or amount <= 0:
		return { "success": false, "reason": "invalid_amount" }
	if memberKey != "" and !party.has(memberKey):
		return { "success": false, "reason": "unknown_member" }
	if !bool(_attritionContext().get("applyAttrition", true)):
		return { "success": false, "reason": "off_trail" }
	var targets := [memberKey] if memberKey != "" else party.keys()
	for key in targets:
		var member = party[key]
		if !(member is Dictionary):
			continue
		member["injuryDamage"] = int(member.get("injuryDamage", 0)) + amount
		member["hp"] = effectiveMaxHp(member)
	partyChanged.emit(memberKey if memberKey != "" else "")
	return { "success": true, "reason": "", "amount": amount, "member": memberKey, "targets": targets.duplicate() }


## Zero-Prog starvation: every recruited member gains baseAmount × its own
## injuryRate raw injury while On Trail, floored only by effective MxHP 1.
func applyStarvationInjury(baseAmount: int) -> Dictionary:
	if typeof(baseAmount) != TYPE_INT or baseAmount <= 0:
		return { "success": false, "reason": "invalid_amount" }
	if !bool(_attritionContext().get("applyAttrition", true)):
		return { "success": false, "reason": "off_trail" }
	var targets := []
	for key in party.keys():
		var member = party[key]
		if !(member is Dictionary):
			continue
		var rate := maxi(1, int(member.get("injuryRate", DEFAULT_INJURY_RATE)))
		var amount := baseAmount * rate
		member["injuryDamage"] = int(member.get("injuryDamage", 0)) + amount
		member["hp"] = effectiveMaxHp(member)
		targets.append({
			"member": str(key),
			"amount": amount,
			"injuryRate": rate,
			"injuryDamage": int(member.get("injuryDamage", 0)),
			"effectiveMxHp": int(member.get("hp", 1)),
		})
	partyChanged.emit("")
	return { "success": true, "reason": "", "baseAmount": baseAmount, "targets": targets }


## Camp/recovery command: reduces journey injury for the whole party or one
## named member, clamps at zero and raises current HP to the restored effective
## MxHP. Recovery is not attrition, so it is allowed while Off Trail.
func reduceInjury(amount: int, memberKey := "") -> Dictionary:
	if typeof(amount) != TYPE_INT or amount <= 0:
		return { "success": false, "reason": "invalid_amount" }
	if memberKey != "" and !party.has(memberKey):
		return { "success": false, "reason": "unknown_member" }
	var changed := false
	var targets := [memberKey] if memberKey != "" else party.keys()
	for key in targets:
		var member = party[key]
		if !(member is Dictionary):
			continue
		var before = int(member.get("injuryDamage", 0))
		var after = maxi(0, before - amount)
		if after != before:
			changed = true
			member["injuryDamage"] = after
			member["hp"] = effectiveMaxHp(member)
	if changed:
		partyChanged.emit(memberKey if memberKey != "" else "")
	return { "success": true, "reason": "", "amount": amount, "member": memberKey, "changed": changed }


## Full-party-down retreat (Docs/System Design/Shootout/Death Injury and
## Retreat.md). Halves the money pouch once, removes the balance-selected
## carried stacks atomically, never touches equipped gear or the shared Bank,
## creates no knockout/downed state, and returns the active quest checkpoint
## when one exists, otherwise the recorded last Town. `options` may inject
## `rng`, `checkpointId` and `lastTownId` for deterministic tests.
func vamoose(options := {}) -> Dictionary:
	var checkpointId := str(options.get("checkpointId", _resolveQuestCheckpointId()))
	var lastTownId := str(options.get("lastTownId", _lastTownId()))
	var destination := ""
	var destinationKind := ""
	if !checkpointId.is_empty():
		destination = checkpointId
		destinationKind = "quest_checkpoint"
	elif !lastTownId.is_empty():
		destination = lastTownId
		destinationKind = "town"

	var moneyBefore := int(money)
	money = int(floor(money / 2.0))
	var removed := _removeVamooseStacks(options.get("rng", null))
	_reconcileBeltReservations(false)
	inventoryChanged.emit()
	if money != moneyBefore:
		moneyChanged.emit()
	partyChanged.emit("")
	return {
		"success": true,
		"reason": "",
		"destination": destination,
		"destinationKind": destinationKind,
		"moneyLost": moneyBefore - money,
		"money": money,
		"removedItems": removed,
	}


## Number of occupied carried stacks Vamoose removes. Removed stacks stay whole
## and each removal preserves instance-id uniqueness (stacks are whole rows).
static func vamooseLossCount(inventorySize: int) -> int:
	if inventorySize <= 0:
		return 0
	return maxi(1, int(ceil(inventorySize * VAMOOSE_STACK_LOSS_FRACTION)))


## Removes complete carried stacks at deterministic indices; equipment and any
## service-owned storage (the Bank) live outside Party.inventory.
func _removeVamooseStacks(rng) -> Array:
	var removalCount := vamooseLossCount(inventory.size())
	if removalCount <= 0:
		return []
	var generator: RandomNumberGenerator = rng if rng is RandomNumberGenerator else RandomNumberGenerator.new()
	if !(rng is RandomNumberGenerator):
		generator.randomize()
	var indices := []
	for index in inventory.size():
		indices.append(index)
	# Partial Fisher-Yates: deterministic for a seeded RNG, uniform otherwise.
	for position in removalCount:
		var swapIndex := generator.randi_range(position, indices.size() - 1)
		var swapValue = indices[position]
		indices[position] = indices[swapIndex]
		indices[swapIndex] = swapValue
	var targets := indices.slice(0, removalCount)
	targets.sort()
	targets.reverse()
	var removed := []
	for index in targets:
		removed.append((inventory[index] as Dictionary).duplicate(true))
		inventory.remove_at(index)
	return removed


## Quest checkpoint resolution uses authoritative Quests state (the current
## objective's map target), not a second Party flag. Missing services resolve
## to "" so a headless call simply falls back to the last Town.
func _resolveQuestCheckpointId() -> String:
	var quests = _serviceNode("Quests")
	if quests != null and quests.has_method("getCurrentObjectiveTarget"):
		return str(quests.getCurrentObjectiveTarget())
	return ""


func _lastTownId() -> String:
	var locations = _serviceNode("Locations")
	if locations != null and "lastTownId" in locations:
		return str(locations.lastTownId)
	return ""


func _serviceNode(nodeName: String) -> Node:
	var mainLoop = Engine.get_main_loop()
	if mainLoop is SceneTree and mainLoop.root != null:
		return mainLoop.root.get_node_or_null(nodeName)
	return null

## Versioned Party snapshot for the later save service and the New Game reset
## path. Covers money/level, mutable member state, inventory/equipment, belt
## reservations and the instance-id counter.
func exportState() -> Dictionary:
	var members := {}
	for memberKey in party:
		var member = party[memberKey]
		if member is Dictionary:
			members[str(memberKey)] = _exportMemberState(member)
	var departedMembers := {}
	for memberKey in _departedMembers:
		var member = _departedMembers[memberKey]
		if member is Dictionary:
			departedMembers[str(memberKey)] = _exportMemberState(member)
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"level": level,
		"money": money,
		"nextInstanceNumber": _nextInstanceNumber,
		"inventory": inventory.duplicate(true),
		"formation": formation.duplicate(),
		"members": members,
		"eventModifiers": _eventModifiers.duplicate(true),
		"nextEventModifierNumber": _nextEventModifierNumber,
		"departedMembers": departedMembers,
	}


func _exportMemberState(member: Dictionary) -> Dictionary:
	return {
		"hp": int(member.get("hp", 1)),
		"injuryDamage": int(member.get("injuryDamage", 0)),
		"injuryRate": int(member.get("injuryRate", DEFAULT_INJURY_RATE)),
		"equipment": _duplicateDictionary(member.get("equipment", {})),
		"beltReservations": _duplicateArray(member.get("beltReservations", [])),
		"moves": _stringArray(member.get("moves", [])),
	}


func _validateImportedMember(memberKey: String, memberState: Dictionary, legacyLoadout: bool, seenIds: Dictionary) -> Dictionary:
	var baseMember: Dictionary = _recruitData(memberKey)
	if baseMember.is_empty():
		baseMember = _duplicateDictionary(party.get(memberKey, _departedMembers.get(memberKey, {})))
	if baseMember.is_empty():
		return _stateFailure("invalid_state")
	var hpValue = memberState.get("hp", null)
	var injuryValue = memberState.get("injuryDamage", null)
	var injuryRateValue = memberState.get("injuryRate", null)
	if typeof(hpValue) != TYPE_INT or int(hpValue) < 0:
		return _stateFailure("invalid_state")
	if typeof(injuryValue) != TYPE_INT or int(injuryValue) < 0:
		return _stateFailure("invalid_state")
	if typeof(injuryRateValue) != TYPE_INT or int(injuryRateValue) < 1:
		return _stateFailure("invalid_state")
	var equipmentValue = memberState.get("equipment", null)
	if equipmentValue != null and !(equipmentValue is Dictionary):
		return _stateFailure("invalid_state")
	var reservationsValue = memberState.get("beltReservations", null)
	if !(reservationsValue is Array):
		return _stateFailure("invalid_state")
	var equipment := {}
	if equipmentValue is Dictionary:
		for slot in equipmentValue:
			if !InventoryRulesScript.EQUIPMENT_SLOTS.has(str(slot)):
				return _stateFailure("invalid_state")
			var itemValue = equipmentValue[slot]
			if itemValue == null:
				equipment[slot] = null
				continue
			if !(itemValue is Dictionary):
				return _stateFailure("invalid_state")
			var item: Dictionary = itemValue
			var itemId := str(item.get("instanceId", ""))
			if itemId == "" or seenIds.has(itemId) or !_isValidEquipItem(item):
				return _stateFailure("invalid_state")
			seenIds[itemId] = true
			equipment[slot] = item.duplicate(true)
	var reservations := []
	var restoredWeapon = equipment.get("weapon", null)
	if !(restoredWeapon is Dictionary) or str(restoredWeapon.get("itemType", "")) != "weapon":
		return _stateFailure("invalid_state")
	var reservationIds := {}
	for reservationValue in reservationsValue:
		if !(reservationValue is Dictionary):
			return _stateFailure("invalid_state")
		var reservation: Dictionary = reservationValue
		var reservationId := str(reservation.get("instanceId", ""))
		if reservationId == "" or !seenIds.has(reservationId) or reservationIds.has(reservationId):
			return _stateFailure("invalid_state")
		if str(reservation.get("combatId", "")) == "":
			return _stateFailure("invalid_state")
		if typeof(reservation.get("quantity", null)) != TYPE_INT or int(reservation.quantity) <= 0:
			return _stateFailure("invalid_state")
		reservationIds[reservationId] = true
		reservations.append(reservation.duplicate(true))
	var moves: Array = []
	if legacyLoadout:
		moves = _canonicalMovesFor(memberKey)
	else:
		var movesValue = memberState.get("moves", null)
		if !(movesValue is Array):
			return _stateFailure("invalid_state")
		var seenMoves := {}
		for moveValue in movesValue:
			if typeof(moveValue) != TYPE_STRING:
				return _stateFailure("invalid_state")
			var moveName := str(moveValue)
			if moveName == "" or seenMoves.has(moveName) or moves.size() >= CombatLoadoutProjectorScript.MOVE_CAP:
				return _stateFailure("invalid_state")
			if !movesData.is_empty() and !movesData.has(moveName):
				return _stateFailure("invalid_move")
			seenMoves[moveName] = true
			moves.append(moveName)
	var candidateMember: Dictionary = baseMember.duplicate(true)
	candidateMember["equipment"] = equipment
	candidateMember["moves"] = moves
	if !_loadoutResolvable(candidateMember):
		return _stateFailure("invalid_move")
	return {
		"success": true,
		"reason": "",
		"member": {
			"hp": int(hpValue),
			"injuryDamage": int(injuryValue),
			"injuryRate": int(injuryRateValue),
			"equipment": equipment,
			"beltReservations": reservations,
			"moves": moves,
		},
	}


func _candidateMember(memberKey: String, memberState: Dictionary) -> Dictionary:
	var candidate: Dictionary = _recruitData(memberKey)
	if candidate.is_empty():
		candidate = _duplicateDictionary(party.get(memberKey, _departedMembers.get(memberKey, {})))
	if candidate.is_empty():
		return {}
	candidate["hp"] = memberState.hp
	candidate["injuryDamage"] = memberState.injuryDamage
	candidate["injuryRate"] = memberState.injuryRate
	candidate["equipment"] = memberState.equipment.duplicate(true)
	candidate["beltReservations"] = memberState.beltReservations.duplicate(true)
	candidate["moves"] = memberState.moves.duplicate()
	return candidate


func _validateMemberStore(storeValue, legacyLoadout: bool, seenIds: Dictionary) -> Dictionary:
	if !(storeValue is Dictionary):
		return _stateFailure("invalid_state")
	var candidates := {}
	for memberKeyValue in storeValue:
		if typeof(memberKeyValue) != TYPE_STRING:
			return _stateFailure("invalid_state")
		var memberKey := str(memberKeyValue)
		var memberValue = storeValue[memberKeyValue]
		if memberKey == "" or !(memberValue is Dictionary):
			return _stateFailure("invalid_state")
		var validated := _validateImportedMember(memberKey, memberValue, legacyLoadout, seenIds)
		if !bool(validated.get("success", false)):
			return validated
		candidates[memberKey] = validated.member
	return { "success": true, "reason": "", "members": candidates }


## Validates the whole payload (item ids and references included) before
## committing anything; a rejected import leaves Party state untouched.
func importState(state) -> Dictionary:
	if !isInventoryDataAvailable():
		return _stateFailure("data_unavailable")
	if !(state is Dictionary):
		return _stateFailure("invalid_state")
	var stateVersion := int(state.get("formatVersion", -1))
	if stateVersion < LEGACY_STATE_FORMAT_VERSION or stateVersion > STATE_FORMAT_VERSION:
		return _stateFailure("invalid_state")
	var legacyLoadout := stateVersion == LEGACY_STATE_FORMAT_VERSION
	var moneyValue = state.get("money", null)
	var levelValue = state.get("level", null)
	var nextInstanceValue = state.get("nextInstanceNumber", null)
	if typeof(moneyValue) != TYPE_INT or int(moneyValue) < 0:
		return _stateFailure("invalid_state")
	if typeof(levelValue) != TYPE_INT or int(levelValue) < 1:
		return _stateFailure("invalid_state")
	if typeof(nextInstanceValue) != TYPE_INT or int(nextInstanceValue) < 1:
		return _stateFailure("invalid_state")
	var inventoryValue = state.get("inventory", null)
	if !(inventoryValue is Array):
		return _stateFailure("invalid_state")
	var membersValue = state.get("members", null)
	if !(membersValue is Dictionary):
		return _stateFailure("invalid_state")
	var seenIds := {}
	var candidateInventory := []
	for entryValue in inventoryValue:
		if !(entryValue is Dictionary):
			return _stateFailure("invalid_state")
		var entry: Dictionary = entryValue
		var instanceId := str(entry.get("instanceId", ""))
		if instanceId == "" or seenIds.has(instanceId):
			return _stateFailure("invalid_state")
		if typeof(entry.get("quantity", null)) != TYPE_INT or int(entry.quantity) <= 0:
			return _stateFailure("invalid_state")
		if str(entry.get("definitionId", "")) == "":
			return _stateFailure("invalid_state")
		if _inventoryRules.projectItem(entry, _itemCatalog).is_empty():
			return _stateFailure("invalid_item")
		seenIds[instanceId] = true
		candidateInventory.append(entry.duplicate(true))

	var currentResult := _validateMemberStore(membersValue, legacyLoadout, seenIds)
	if !bool(currentResult.get("success", false)):
		return currentResult
	var candidateMembers: Dictionary = currentResult.members
	var departedValue = {}
	if stateVersion >= 3:
		if !state.has("departedMembers") or !(state.get("departedMembers", null) is Dictionary):
			return _stateFailure("invalid_state")
		departedValue = state.get("departedMembers")
	var departedResult := _validateMemberStore(departedValue, legacyLoadout, seenIds)
	if !bool(departedResult.get("success", false)):
		return departedResult
	var candidateDeparted: Dictionary = departedResult.members
	for memberKey in candidateDeparted:
		if candidateMembers.has(memberKey):
			return _stateFailure("invalid_state")

	var candidateFormation := [null, null, null, null]
	if stateVersion >= 3:
		var formationValue = state.get("formation", null)
		if !(formationValue is Array) or (formationValue as Array).size() != FORMATION_SIZE:
			return _stateFailure("invalid_state")
		var occupied := {}
		for slotValue in formationValue:
			if slotValue == null:
				continue
			if !(slotValue is String):
				return _stateFailure("invalid_state")
			var memberKey := str(slotValue)
			if !candidateMembers.has(memberKey) or occupied.has(memberKey):
				return _stateFailure("invalid_state")
			occupied[memberKey] = true
		candidateFormation = _normalizeFormation(formationValue, candidateMembers)
	else:
		candidateFormation = _normalizeFormation([], candidateMembers)

	var materializedCurrent := {}
	for memberKey in candidateMembers:
		var candidate := _candidateMember(memberKey, candidateMembers[memberKey])
		if candidate.is_empty():
			return _stateFailure("invalid_state")
		materializedCurrent[memberKey] = candidate
	var materializedDeparted := {}
	for memberKey in candidateDeparted:
		var candidate := _candidateMember(memberKey, candidateDeparted[memberKey])
		if candidate.is_empty():
			return _stateFailure("invalid_state")
		materializedDeparted[memberKey] = candidate

	var candidateEventModifiers: Array[Dictionary] = []
	var candidateNextEventModifier := 1
	if stateVersion >= 4:
		if !state.has("eventModifiers") or !state.has("nextEventModifierNumber"):
			return _stateFailure("invalid_state")
		var memberKeys := {}
		for memberKey in materializedCurrent:
			memberKeys[str(memberKey)] = true
		for memberKey in materializedDeparted:
			memberKeys[str(memberKey)] = true
		var modifierAudit: Dictionary = auditEventModifierState(state.eventModifiers, state.nextEventModifierNumber, memberKeys)
		if !bool(modifierAudit.get("success", false)):
			return _stateFailure("invalid_state")
		for modifierValue in state.eventModifiers:
			candidateEventModifiers.append((modifierValue as Dictionary).duplicate(true))
		candidateNextEventModifier = int(state.nextEventModifierNumber)

	money = int(moneyValue)
	level = int(levelValue)
	_nextInstanceNumber = int(nextInstanceValue)
	inventory = candidateInventory
	party = materializedCurrent
	_departedMembers = materializedDeparted
	formation = candidateFormation
	_eventModifiers = candidateEventModifiers
	_nextEventModifierNumber = candidateNextEventModifier
	inventoryChanged.emit()
	moneyChanged.emit()
	partyChanged.emit("")
	return { "success": true, "reason": "" }


## New Game: restore the canonical starter state captured at construction.
func resetForNewGame() -> void:
	var baseline: Dictionary = _newGameBaseline
	money = int(baseline.get("money", 0))
	level = int(baseline.get("level", 1))
	_nextInstanceNumber = int(baseline.get("nextInstanceNumber", 1))
	_eventModifiers = []
	_nextEventModifierNumber = 1
	inventory = _duplicateArray(baseline.get("inventory", []))
	_settledMinigameAttempts.clear()
	# Recruited members are removed: the canonical party holds Walker only.
	var baselineParty: Dictionary = baseline.get("party", {})
	party.clear()
	for memberKey in baselineParty:
		party[memberKey] = _duplicateDictionary(baselineParty[memberKey])
	formation = _duplicateArray(baseline.get("formation", [STARTING_MEMBER, null, null, null]))
	_departedMembers = _duplicateDictionary(baseline.get("departedMembers", {}))
	inventoryManagementAllowed = false
	inventoryChanged.emit()
	moneyChanged.emit()
	partyChanged.emit("")



## A candidate loadout is resolvable when its selection fits the member's actual
## grants and keeps a usable, offensive-capable act list. When static class data
## is unavailable (headless fixtures), grants cannot be resolved and the shape
## checks above stand alone.
func _loadoutResolvable(candidateMember: Dictionary) -> bool:
	var classData := _classDataFor(candidateMember)
	var projection = CombatLoadoutProjectorScript.project(candidateMember, classData)
	if !(projection.dropped as Array).is_empty() or !(projection.duplicated as Array).is_empty():
		return false
	var availableNames: Dictionary = projection.availableNames
	var active: Array = projection.active
	if availableNames.is_empty():
		# No resolvable grants: a class that declares no grant list cannot judge
		# the selection, but one that declares an empty list must not claim one.
		return true if !classData.has("moves") else active.is_empty()
	if active.is_empty():
		return false
	var offensiveAvailable := false
	for entryValue in projection.available:
		if CombatLoadoutProjectorScript.isOffensiveMove(str((entryValue as Dictionary).get("name", "")), movesData):
			offensiveAvailable = true
			break
	if offensiveAvailable and !CombatLoadoutProjectorScript.hasOffensiveMove(active, movesData):
		return false
	return true


## Version-1 payload default: the member's canonical New Game selection.
func _canonicalMovesFor(memberKey: String) -> Array:
	var baselineParty: Dictionary = _newGameBaseline.get("party", {})
	var baselineMember = baselineParty.get(memberKey, null)
	if baselineMember is Dictionary:
		return _stringArray((baselineMember as Dictionary).get("moves", []))
	var currentMember = party.get(memberKey, _recruitData(memberKey))
	return _stringArray((currentMember as Dictionary).get("moves", []))


func _stringArray(value) -> Array:
	var names := []
	if value is Array:
		for entry in value:
			if typeof(entry) == TYPE_STRING and str(entry) != "":
				names.append(str(entry))
	return names


func _duplicateDictionary(value) -> Dictionary:
	return value.duplicate(true) if value is Dictionary else {}


func _duplicateArray(value) -> Array:
	return value.duplicate(true) if value is Array else []


func _stateFailure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }

