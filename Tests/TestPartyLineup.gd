extends SceneTree

## Headless validation for Party formation, archived membership and versioned
## state. Run with Godot --headless --script res://Tests/TestPartyLineup.gd.

const PartyScript = preload("res://Globals/Party.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")

const WALKER := "Walker Langley"
const GWYNETH := "Gwyneth Remington"
const AIYANA := "Aiyana"
const MANUEL := "Manuel Cárdenas"
const MORRISON := "Morrison Branson"
const RECRUITS := [GWYNETH, AIYANA, MANUEL, MORRISON]

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	testFormationDefaultsAndSnapshotIsolation()
	testFormationTransitions()
	testFormationValidationAndSignals()
	testDepartureAndRejoin()
	testVersionedImportAndRoundTrip()
	testVersionedImportRejectionAndNewGame()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _makeParty(recruitAll := true) -> Node:
	var party = PartyScript.new()
	var classes := _loadFolder("res://Data/Shootout/Classes")
	party.configureInventory(ItemCatalogScript.new(), classes)
	party.configureCharacterData(classes, _loadFolder("res://Data/Shootout/Rodeos"), _loadFolder("res://Data/Shootout/Moves"))
	if recruitAll:
		for memberKey in RECRUITS:
			party.recruitMember(memberKey)
	party.setInventoryManagementAllowed(true)
	return party


func _loadFolder(path: String) -> Dictionary:
	var data := {}
	for fileName in DirAccess.get_files_at(path):
		if !fileName.ends_with(".gd"):
			continue
		var holder = load(path + "/" + fileName).new()
		if holder != null and ("data" in holder) and holder.data is Dictionary:
			data[str(holder.data.get("name", ""))] = holder.data
		if holder is Node:
			holder.free()
	return data


func testFormationDefaultsAndSnapshotIsolation() -> void:
	print("--- Defaults, snapshots and canonical order ---")
	var party := _makeParty(true)
	_check(party.formation == [WALKER, GWYNETH, AIYANA, MANUEL], "five available members select the first four canonically, got %s" % [party.formation])
	_check(party.getFightFormation() == [
		{ "memberKey": WALKER, "column": 1 },
		{ "memberKey": GWYNETH, "column": 2 },
		{ "memberKey": AIYANA, "column": 3 },
		{ "memberKey": MANUEL, "column": 4 },
	], "fight formation projects occupied columns in ascending order")
	var snapshot: Dictionary = party.getCharacterJournalSnapshot()
	_check(snapshot.formation == [WALKER, GWYNETH, AIYANA, MANUEL], "the Journal snapshot carries the formation")
	_check(snapshot.managementAllowed and snapshot.members[0].shootoutColumn == 1, "snapshot carries management policy and selected columns")
	_check(snapshot.members[4].shootoutColumn == 0, "the benched member has no starting column")
	snapshot.formation[0] = "Mutated"
	snapshot.members[0].shootoutColumn = 99
	var fresh: Dictionary = party.getCharacterJournalSnapshot()
	_check(fresh.formation[0] == WALKER and fresh.members[0].shootoutColumn == 1, "mutating a snapshot cannot change formation state")
	_check(str(fresh.members[0].actorName) == WALKER, "mutating snapshot fields cannot change source identity")
	party.free()


func testFormationTransitions() -> void:
	print("--- Formation transitions ---")
	var party := _makeParty(true)
	var result: Dictionary = party.toggleActorAtFormationPosition(MORRISON, 2)
	_check(bool(result.get("success", false)) and party.formation == [WALKER, MORRISON, AIYANA, MANUEL], "assigning the benched member replaces the chosen occupant, got %s" % [party.formation])
	party.toggleActorAtFormationPosition(WALKER, 3)
	_check(party.formation == [GWYNETH, MORRISON, WALKER, MANUEL], "moving onto an occupied column fills the vacancy canonically, got %s" % [party.formation])
	party.formation = [AIYANA, GWYNETH, WALKER, MANUEL]
	party.toggleActorAtFormationPosition(MORRISON, 2)
	_check(party.formation == [AIYANA, MORRISON, WALKER, MANUEL], "replacement preserves unrelated custom positions, got %s" % [party.formation])
	party.formation = [MORRISON, GWYNETH, AIYANA, MANUEL]
	party.toggleActorAtFormationPosition(MORRISON, 1)
	_check(party.formation == [WALKER, GWYNETH, AIYANA, MANUEL], "deactivating refills with the first canonical unselected member, got %s" % [party.formation])
	party.formation = [WALKER, GWYNETH, AIYANA, MANUEL]
	result = party.toggleActorAtFormationPosition(WALKER, 1)
	_check(bool(result.get("success", false)) and not bool(result.get("changed", true)) and result.reason == "no_change", "deactivating an actor canonical refill immediately restores reports no_change")
	_check(party.formation == [WALKER, GWYNETH, AIYANA, MANUEL], "a no_change result leaves the formation untouched")
	party.free()


func testFormationValidationAndSignals() -> void:
	print("--- Formation validation, policy and signals ---")
	var party := _makeParty(true)
	var changes := []
	var callback := func(key: String) -> void: changes.append(key)
	party.partyChanged.connect(callback)
	var before: Dictionary = party.exportState()
	_check(party.toggleActorAtFormationPosition("Nobody", 1).reason == "unknown_member", "unknown members are refused")
	_check(party.toggleActorAtFormationPosition(WALKER, 0).reason == "invalid_position", "column zero is refused")
	_check(party.toggleActorAtFormationPosition(WALKER, 5).reason == "invalid_position", "columns above four are refused")
	_check(party.toggleActorAtFormationPosition(WALKER, 1).reason == "no_change", "the canonical default deactivation is a no-op")
	_check(changes.is_empty() and party.exportState() == before, "rejected/no-change commands mutate nothing and emit nothing")
	party.setInventoryManagementAllowed(false)
	_check(party.toggleActorAtFormationPosition(MORRISON, 2).reason == "management_unavailable", "formation follows the management policy")
	_check(changes.is_empty() and party.exportState() == before, "a policy refusal changes nothing")
	party.setInventoryManagementAllowed(true)
	var result: Dictionary = party.toggleActorAtFormationPosition(MORRISON, 2)
	_check(bool(result.get("changed", false)) and changes == [""], "one committed edit emits one whole-party notification, got %s" % [changes])
	_check(result.formation == [WALKER, MORRISON, AIYANA, MANUEL], "command results carry the committed formation")
	result.formation[0] = "Changed"
	_check(party.formation[0] == WALKER, "mutating a command result cannot alter Party")
	party.partyChanged.disconnect(callback)
	party.free()


func testDepartureAndRejoin() -> void:
	print("--- Departure, archived ownership and rejoin ---")
	var party := _makeParty(true)
	party.party[GWYNETH]["injuryDamage"] = 3
	party.party[GWYNETH]["hp"] = 7
	party.activateMove(GWYNETH, "Duck Down")
	party.formation = [MORRISON, GWYNETH, WALKER, MANUEL]
	var archivedWeaponId := "starter_gwyneth_weapon"
	_check(party.hasInstanceId(archivedWeaponId), "the live member owns their starter weapon before departure")
	_check(bool(party.reserveBeltItem(GWYNETH, "starter_paregoric", 1).get("success", false)), "the future archived member reserves a carried stack")
	var changes := []
	party.partyChanged.connect(func(key: String) -> void: changes.append(key))
	var departed: Dictionary = party.departMember(GWYNETH)
	_check(bool(departed.get("success", false)) and changes == [""], "departure succeeds and emits one whole-party change")
	_check(!party.isRecruited(GWYNETH) and !party.party.has(GWYNETH), "a departed member is unavailable")
	_check(party.formation == [MORRISON, AIYANA, WALKER, MANUEL], "departure vacates the slot and refills the first canonical member, got %s" % [party.formation])
	_check(party.getCharacterJournalSnapshot().members.all(func(member): return str(member.key) != GWYNETH), "Character data omits the departed member")
	_check(party.getInventorySnapshot().members.all(func(member): return str(member.key) != GWYNETH), "Inventory data omits the departed member")
	_check(party.getFightData(GWYNETH).is_empty(), "fight projection refuses the departed member")
	_check(party.hasInstanceId(archivedWeaponId), "archived equipment still owns its instance id")
	_check(party.exportState().departedMembers[GWYNETH].beltReservations.size() == 1, "archived belt reservations persist while their stack exists")
	_check(bool(party.consumeItem("starter_paregoric", "consumable").get("success", false)), "the carried stack can be consumed while its owner is archived")
	_check(party.exportState().departedMembers[GWYNETH].beltReservations.is_empty(), "belt reconciliation includes the archived member")
	_check(!party.getCharacterJournalSnapshot().has("departedMembers"), "archived state is never published in the Journal snapshot")
	_check(bool(party.departMember(GWYNETH).get("success", false)) and party.departMember(GWYNETH).reason == "already_departed", "repeat departure is idempotent")
	_check(changes.size() == 1, "idempotent departure emits no additional signal")
	_check(party.departMember("Nobody").reason == "unknown_member", "unknown departure fails closed")
	var rejoined: Dictionary = party.recruitMember(GWYNETH)
	_check(bool(rejoined.get("success", false)), "the archived member can rejoin")
	_check(party.isRecruited(GWYNETH) and int(party.party[GWYNETH].injuryDamage) == 3 and int(party.party[GWYNETH].hp) == 7, "rejoin restores mutable member state")
	_check(party.party[GWYNETH].moves.has("Duck Down"), "rejoin restores the selected Move loadout")
	_check(party.formation == [MORRISON, AIYANA, WALKER, MANUEL], "a rejoin does not evict a valid custom formation, got %s" % [party.formation])
	var rejoinedSnapshot: Dictionary = party.getCharacterJournalSnapshot()
	var rejoinedMember = rejoinedSnapshot.members.filter(func(member): return str(member.key) == GWYNETH)[0]
	_check(rejoinedMember.shootoutColumn == 0, "the rejoined extra member stays benched")
	party.free()



func testVersionedImportAndRoundTrip() -> void:
	print("--- Versioned import, migration and atomic rejection ---")
	var party := _makeParty(true)
	party.party[AIYANA]["injuryDamage"] = 5
	party.party[AIYANA]["hp"] = 6
	party.activateMove(WALKER, "Duck Down")
	party.activateMove(AIYANA, "Duck Down")
	party.formation = [MANUEL, MORRISON, WALKER, AIYANA]
	party.departMember(GWYNETH)
	var snapshot: Dictionary = party.exportState()
	_check(int(snapshot.formatVersion) == party.STATE_FORMAT_VERSION and snapshot.formation == [MANUEL, MORRISON, WALKER, AIYANA], "export records the current version and exact formation")
	_check(snapshot.departedMembers.has(GWYNETH) and !snapshot.members.has(GWYNETH), "export splits archived and available member stores")

	var restored := _makeParty(false)
	var imported: Dictionary = restored.importState(snapshot)
	_check(bool(imported.get("success", false)), "a complete version-3 snapshot imports into a fresh Party: %s" % str(imported))
	_check(restored.exportState() == snapshot, "import/export preserves formation, archive and all mutable state exactly")
	_check(restored.party[AIYANA].moves.has("Duck Down"), "current members keep their Moves")
	_check(restored.party[WALKER].moves.has("Duck Down") and int(restored.party[AIYANA].injuryDamage) == 5, "current member selections and injuries restore")
	var restoredRejoin: Dictionary = restored.recruitMember(GWYNETH)
	_check(bool(restoredRejoin.get("success", false)) and restored.isRecruited(GWYNETH), "an archived member from another process materializes from authored data")
	restored.free()

	var versionTwo: Dictionary = snapshot.duplicate(true)
	versionTwo.formatVersion = 2
	versionTwo.members[GWYNETH] = versionTwo.departedMembers[GWYNETH].duplicate(true)
	versionTwo.erase("formation")
	versionTwo.erase("departedMembers")
	restored = _makeParty(true)
	_check(bool(restored.importState(versionTwo).get("success", false)), "a version-2 member snapshot imports")
	_check(restored.formation == [WALKER, GWYNETH, AIYANA, MANUEL], "version 2 defaults to four canonical available members")
	restored.free()

	var versionOne: Dictionary = versionTwo.duplicate(true)
	versionOne.formatVersion = 1
	for memberState in versionOne.members.values():
		memberState.erase("moves")
	restored = _makeParty(false)
	_check(bool(restored.importState(versionOne).get("success", false)), "a version-1 snapshot imports")
	_check(restored.formation == [WALKER, GWYNETH, AIYANA, MANUEL] and restored.party[WALKER].moves == ["Sharp Shot", "Hold Steady"], "version 1 defaults formation and canonical Moves")
	restored.free()
	party.free()



func testVersionedImportRejectionAndNewGame() -> void:
	print("--- Atomic rejection, incomplete direct import and New Game ---")
	var party := _makeParty(true)
	party.party[AIYANA]["injuryDamage"] = 5
	party.party[AIYANA]["hp"] = 6
	party.formation = [MANUEL, MORRISON, WALKER, AIYANA]
	party.departMember(GWYNETH)
	var snapshot: Dictionary = party.exportState()
	party.free()
	var malformedCases := []
	var shortFormation: Dictionary = snapshot.duplicate(true)
	shortFormation.formation = [WALKER, MORRISON]
	malformedCases.append([shortFormation, "a short formation"])
	var missingArchive: Dictionary = snapshot.duplicate(true)
	missingArchive.erase("departedMembers")
	malformedCases.append([missingArchive, "a version-3 payload without the archived store"])
	var unknownKey: Dictionary = snapshot.duplicate(true)
	unknownKey.formation[0] = "Unknown Outlaw"
	malformedCases.append([unknownKey, "an unknown formation member"])
	var duplicated: Dictionary = snapshot.duplicate(true)
	duplicated.formation[1] = MANUEL
	malformedCases.append([duplicated, "duplicate selected members"])
	var overlap: Dictionary = snapshot.duplicate(true)
	overlap.departedMembers[WALKER] = overlap.members[WALKER].duplicate(true)
	malformedCases.append([overlap, "current/archived overlap"])
	var badArchivedWeapon: Dictionary = snapshot.duplicate(true)
	badArchivedWeapon.departedMembers[GWYNETH].equipment.weapon = null
	malformedCases.append([badArchivedWeapon, "a disarmed archived member"])
	var unknownArchived: Dictionary = snapshot.duplicate(true)
	unknownArchived.departedMembers["Unknown Outlaw"] = snapshot.departedMembers[GWYNETH].duplicate(true)
	malformedCases.append([unknownArchived, "an unauthored archived member"])
	var unknownMove: Dictionary = snapshot.duplicate(true)
	unknownMove.members[AIYANA].moves = ["Missing Move"]
	malformedCases.append([unknownMove, "an ungranted current Move selection"])
	for item in malformedCases:
		var restored := _makeParty(false)
		restored.recruitMember(MORRISON)
		var before: Dictionary = restored.exportState()
		var refused: Dictionary = restored.importState(item[0])
		_check(!bool(refused.get("success", true)) and str(refused.get("reason", "")) != "", "%s is rejected" % str(item[1]))
		_check(restored.exportState() == before, "rejecting %s leaves Party untouched" % str(item[1]))
		restored.free()

	var incomplete: Dictionary = snapshot.duplicate(true)
	incomplete.members[GWYNETH] = snapshot.departedMembers[GWYNETH].duplicate(true)
	incomplete.departedMembers = {}
	incomplete.formation = [null, MORRISON, WALKER, AIYANA]
	var fresh := _makeParty(false)
	_check(bool(fresh.importState(incomplete).get("success", false)), "a valid incomplete direct formation imports")
	_check(fresh.formation == [GWYNETH, MORRISON, WALKER, AIYANA], "direct import fills only vacant slots canonically, got %s" % [fresh.formation])
	fresh.formation = [MANUEL, MORRISON, WALKER, AIYANA]
	fresh.departMember(GWYNETH)
	fresh.resetForNewGame()
	_check(fresh.formation == [WALKER, null, null, null], "New Game restores the starter-only formation")
	_check(fresh.party.size() == 1 and fresh.party.has(WALKER), "New Game restores the starter membership")
	_check(fresh.exportState().departedMembers.is_empty(), "New Game clears the archived store")
	fresh.free()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

