extends SceneTree

## Headless validation that the Party roster and combat share one actor source
## (Data/Actors): stats, class, magazine, Moves and the starter weapon come from
## the actor file, and a save payload can never pin or inject definitions.
## Run with: godot --headless --script res://Tests/TestPartyRoster.gd

const ActorDefinitionsScript = preload("res://Globals/ActorDefinitions.gd")

const STARTER := "Walker Langley"
const RECRUITS := ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]

var failures := 0
var party: Node


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	party = root.get_node_or_null("Party")
	_check(party != null, "the Party autoload is available")
	if party == null:
		quit(1)
		return

	_testAuthoredDefinitions()
	_testStarterMember()
	_testRecruits()
	_testImportKeepsAuthoredDefinitions()
	_testMembershipValidation()

	party.resetForNewGame()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _weaponOf(member: Dictionary) -> Dictionary:
	var equipment = member.get("equipment", {})
	if !(equipment is Dictionary):
		return {}
	var weapon = (equipment as Dictionary).get("weapon", {})
	return weapon if weapon is Dictionary else {}


func _testAuthoredDefinitions() -> void:
	print("\n--- Every party member has one authored actor definition ---")
	for memberKey in [STARTER] + RECRUITS:
		var definition: Dictionary = ActorDefinitionsScript.byName(memberKey)
		_check(!definition.is_empty(), "'%s' resolves an authored actor definition" % memberKey)
		_check(str(definition.get("actorName", "")) == memberKey, "'%s' resolves by its own actor name" % memberKey)
	_check(ActorDefinitionsScript.hasName("Kipley Wilds Pistolero"), "enemy actors resolve through the same loader")
	_check(!ActorDefinitionsScript.hasName("Unknown Outlaw"), "an unknown actor name fails closed")
	_check(ActorDefinitionsScript.byName("Unknown Outlaw").is_empty(), "an unknown actor returns no definition")


func _testStarterMember() -> void:
	print("\n--- The starter member is built from the actor file ---")
	_check(party.party.has(STARTER), "the starter is in the canonical party")
	_check(party.party.size() == 1, "the canonical party holds the starter only, got %d" % party.party.size())
	var member: Dictionary = party.party[STARTER]
	var definition: Dictionary = ActorDefinitionsScript.byName(STARTER)
	_check(member.get("stats") == definition.get("stats"), "the starter stats match the actor file")
	_check(str(member.get("characterClass", "")) == str(definition.get("characterClass", "")), "the starter class matches the actor file")
	_check(member.get("magazine") == definition.get("magazine"), "the starter magazine matches the actor file")
	_check(str(member.get("rodeo", "")) == str(definition.get("rodeo", "")), "the starter Rodeo follows the actor file")
	var weapon := _weaponOf(member)
	var actorWeapon: Dictionary = definition.get("weapon", {})
	_check(str(weapon.get("family", "")) == str(actorWeapon.get("weapon", "")), "the starter weapon family matches the actor file, got '%s'" % weapon.get("family", ""))
	_check(int(weapon.get("baseDamage", 0)) == int(actorWeapon.get("baseDamage", 0)), "the starter weapon damage matches the actor file")
	_check(str(weapon.get("definitionId", "")) == str(actorWeapon.get("definitionId", "")), "the starter weapon base id matches the actor file, got '%s'" % weapon.get("definitionId", ""))
	_check(str(weapon.get("instanceId", "")) == "starter_walker_weapon", "the starter weapon keeps a stable instance id, got '%s'" % weapon.get("instanceId", ""))
	var fightData: Dictionary = party.getFightData(STARTER)
	_check(fightData.get("moves", []) == definition.get("moves", []), "the fight loadout is the authored Moves, got %s" % [fightData.get("moves", [])])


func _testRecruits() -> void:
	print("\n--- Recruits are built from the actor files ---")
	for memberKey in RECRUITS:
		var definition: Dictionary = ActorDefinitionsScript.byName(memberKey)
		var result: Dictionary = party.recruitMember(memberKey)
		_check(bool(result.get("success", false)), "'%s' joins the party" % memberKey)
		_check(party.isRecruited(memberKey), "'%s' is a party member" % memberKey)
		var member: Dictionary = party.party[memberKey]
		_check(member.get("stats") == definition.get("stats"), "'%s' stats match the actor file" % memberKey)
		_check(str(member.get("characterClass", "")) == str(definition.get("characterClass", "")), "'%s' class matches the actor file" % memberKey)
		_check(member.get("magazine") == definition.get("magazine"), "'%s' magazine matches the actor file" % memberKey)
		var authoredRodeo = definition.get("rodeo", null)
		_check(authoredRodeo != null, "'%s' has authored Rodeo data and cannot fall back to a test table" % memberKey)
		_check(str(member.get("rodeo", "")) == str(authoredRodeo), "'%s' carries its authored Rodeo, got '%s'" % [memberKey, member.get("rodeo", "")])
		var weapon := _weaponOf(member)
		var actorWeapon: Dictionary = definition.get("weapon", {})
		_check(str(weapon.get("family", "")) == str(actorWeapon.get("weapon", "")), "'%s' starter weapon family matches the actor file, got '%s'" % [memberKey, weapon.get("family", "")])
		_check(str(weapon.get("definitionId", "")) == str(actorWeapon.get("definitionId", "")), "'%s' starter weapon base id matches the actor file, got '%s'" % [memberKey, weapon.get("definitionId", "")])
		var fightData: Dictionary = party.getFightData(memberKey)
		var fightMoves: Array = fightData.get("moves", [])
		_check(!fightMoves.is_empty(), "'%s' fields a fight loadout" % memberKey)
		_check(fightMoves == definition.get("moves", []), "'%s' fights with its authored Moves, got %s" % [memberKey, fightMoves])

	var missingActorResult: Dictionary = party.recruitMember("Unknown Outlaw")
	_check(!bool(missingActorResult.get("success", true)) and !party.party.has("Unknown Outlaw"), "recruiting an actor without authored data fails without adding a member")

	print("\n--- Authored Moves are the direct grants ---")
	_check((party.party["Manuel Cárdenas"].get("innateMoves", []) as Array).has("Sharp Shot"), "Manuel keeps his innate Sharp Shot")
	_check((party.getFightData("Manuel Cárdenas").get("moves", []) as Array).has("Sharp Shot"), "Manuel's fight loadout keeps an attack")
	_check((party.getFightData("Morrison Branson").get("moves", []) as Array).has("Hold Steady"), "Morrison's non-class Move is granted instead of dropped")


func _testImportKeepsAuthoredDefinitions() -> void:
	print("\n--- Save import never pins or injects definitions ---")
	var payload: Dictionary = party.exportState()
	_check(bool(payload.get("members", {}).has("Gwyneth Remington")), "the snapshot carries the recruited member")

	party.party["Gwyneth Remington"]["stats"]["sixShootin"] = 99
	party.party["Gwyneth Remington"]["characterClass"] = "Line Rider"
	var importResult: Dictionary = party.importState(payload)
	_check(bool(importResult.get("success", false)), "the snapshot imports: %s" % str(importResult))
	var definition: Dictionary = ActorDefinitionsScript.byName("Gwyneth Remington")
	_check(party.party["Gwyneth Remington"].get("stats") == definition.get("stats"), "import restores the authored stats")
	_check(str(party.party["Gwyneth Remington"].get("characterClass", "")) == str(definition.get("characterClass", "")), "import restores the authored class")

	var injected: Dictionary = payload.duplicate(true)
	injected.members["Gwyneth Remington"]["stats"] = { "sixShootin": 42, "highTailin": 42, "taffyin": 42 }
	injected.members["Gwyneth Remington"]["characterClass"] = "Bobtail Guard"
	_check(bool(party.importState(injected).get("success", false)), "the injected payload still imports")
	_check(party.party["Gwyneth Remington"].get("stats") == definition.get("stats"), "payload stats never replace the authored stats")
	_check(str(party.party["Gwyneth Remington"].get("characterClass", "")) == str(definition.get("characterClass", "")), "a payload class never replaces the authored class")

	print("\n--- Save import cannot disarm a Party member ---")
	var disarmed: Dictionary = payload.duplicate(true)
	disarmed.members["Gwyneth Remington"].equipment.weapon = null
	var beforeDisarmed: Dictionary = party.exportState()
	var disarmedResult: Dictionary = party.importState(disarmed)
	_check(!bool(disarmedResult.get("success", true)) and str(disarmedResult.get("reason", "")) == "invalid_state", "a null equipped weapon is rejected")
	_check(party.exportState() == beforeDisarmed, "a rejected disarmed payload leaves the complete Party unchanged")
	var missingWeapon: Dictionary = payload.duplicate(true)
	missingWeapon.members["Gwyneth Remington"].equipment.erase("weapon")
	_check(!bool(party.importState(missingWeapon).get("success", true)), "a missing weapon slot is rejected")
	_check(party.exportState() == beforeDisarmed, "the missing-slot rejection is also atomic")


func _testMembershipValidation() -> void:
	print("\n--- Membership is validated on import ---")
	var payload: Dictionary = party.exportState()
	var unknownMember: Dictionary = payload.duplicate(true)
	unknownMember.members["Unknown Outlaw"] = payload.members["Gwyneth Remington"].duplicate(true)
	_check(str(party.importState(unknownMember).get("reason", "")) == "invalid_state", "a payload naming an unauthored member is rejected")
	_check(!party.party.has("Unknown Outlaw"), "the rejected member never joins the party")
	_check(!party.isAuthoredMember("Unknown Outlaw"), "the membership query refuses an unauthored key")
	_check(party.isAuthoredMember(STARTER), "the starter is an authored member")
	for memberKey in RECRUITS:
		_check(party.isAuthoredMember(memberKey), "'%s' is an authored member" % memberKey)
