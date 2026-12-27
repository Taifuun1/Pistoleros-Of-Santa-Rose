extends SceneTree

## Headless validation for encounters (Docs/System Design/Shootout/Encounters.md).
## Run with: godot --headless --script res://Tests/TestEncounters.gd

const TurnManagerScript = preload("res://Shootout/ShootoutTurnManager.gd")
const LoadoutProjectorScript = preload("res://Globals/CombatLoadoutProjector.gd")
const EncounterProjectorScript = preload("res://Globals/PartyEncounterProjector.gd")

const SIDES = ["player team", "enemy team"]
const TEST_FORMATION = [
	{ "memberKey": "Walker Langley", "column": 1 },
	{ "memberKey": "Gwyneth Remington", "column": 2 },
	{ "memberKey": "Aiyana", "column": 3 },
	{ "memberKey": "Manuel Cárdenas", "column": 4 },
]

var failures = 0
var shootoutScript: GDScript = null


class FakeActor:
	extends Node2D
	var actorName = ""
	var hp = 10
	var maxHp = 50
	var stats = { "highTailin": 5 }
	var rodeo = null


class FakeRodeoManager:
	extends RefCounted
	func getStatModifier(_actor, _statName, baseValue):
		return baseValue
	func unregisterActor(_actorName):
		pass


class FakeShootout:
	extends Node2D
	var actors = {}
	var rodeoManager = FakeRodeoManager.new()
	func _init():
		actors = {}
	func getActor(actorName):
		return actors.get(actorName, null)


func _init() -> void:
	call_deferred("_run")


func makeManager() -> Dictionary:
	var fake = FakeShootout.new()
	root.add_child(fake)
	var turnManager = TurnManagerScript.new()
	turnManager.init(fake)
	return { "fake": fake, "turnManager": turnManager }


func addActor(ctx: Dictionary, nodeName: String, baseName: String, side: String, hp := 10, maxHp := 50) -> FakeActor:
	var actor = FakeActor.new()
	actor.name = nodeName
	actor.actorName = baseName
	actor.hp = hp
	actor.maxHp = maxHp
	# Keep the actor in the tree so the test owns it like the real shootout does;
	# an orphan Node2D would leak its CanvasItem RID at process exit.
	ctx.fake.add_child(actor)
	ctx.fake.actors[nodeName] = actor
	ctx.turnManager.registerActor(side, nodeName, 1)
	return actor


func validateEncounter(data: Dictionary, fileName: String, movesData: Dictionary) -> void:
	var mode := str(data.get("playerTeamMode", ""))
	_check([EncounterProjectorScript.MODE_PARTY, EncounterProjectorScript.MODE_AUTHORED].has(mode), "%s: explicit playerTeamMode is required" % fileName)
	var rawTeamsValue = data.get("teams", data)
	var rawTeams: Dictionary = rawTeamsValue if rawTeamsValue is Dictionary else {}
	if mode == EncounterProjectorScript.MODE_PARTY:
		_check(!rawTeams.has("player team"), "%s: a Party encounter carries no competing player team" % fileName)
	elif mode == EncounterProjectorScript.MODE_AUTHORED:
		_check(rawTeams.has("player team"), "%s: an authored encounter declares its player team" % fileName)
	var resolved: Dictionary = EncounterProjectorScript.projectEncounter(data, TEST_FORMATION)
	_check(!resolved.is_empty(), "%s: the player team resolves" % fileName)
	if resolved.is_empty():
		return
	var teamsValue = resolved.get("teams", resolved)
	var teams: Dictionary = teamsValue if teamsValue is Dictionary else {}
	for side in teams:
		_check(SIDES.has(side), "%s: unknown side '%s'" % [fileName, side])
		var columns = {}
		for actorType in teams[side]:
			for actorName in teams[side][actorType]:
				var positions = teams[side][actorType][actorName].get("positions", [])
				_check(!positions.is_empty(), "%s: %s has no positions" % [fileName, actorName])
				_check(positions.size() <= 4, "%s: %s has more than 4 copies" % [fileName, actorName])
				for position in positions:
					_check(position >= 1 and position <= 4, "%s: %s position %d out of range" % [fileName, actorName, position])
					_check(!columns.has(position), "%s: two actors on %s position %d" % [fileName, side, position])
					columns[position] = true
				_check(actorHasOffensiveMove(actorType, actorName, movesData), "%s: %s has no legal offensive Move" % [fileName, actorName])
				_check(actorUsesKnownMoves(actorType, actorName, movesData), "%s: %s references an unknown Move" % [fileName, actorName])
	# Colliding node names are silently rejected by Godot, which breaks the
	# per-actor node paths (hover outline, getActor), so the spawn plan must
	# produce unique indexed names even when both teams use the same actor.
	var seen = {}
	for actor in shootoutScript.actorSpawnPlan(teams):
		_check(!seen.has(actor.indexedName), "%s: duplicate indexed actor name %s" % [fileName, actor.indexedName])
		seen[actor.indexedName] = true
	validateWinCondition(data.get("winCondition", {}), teams, fileName)


## Every combat actor must have at least one legal offensive Move; a fighter
## that can only pass or reposition silently stalls the fight. Class and
## equipment grants count, because the Shootout resolves the same union.
func actorHasOffensiveMove(actorType: String, actorName: String, movesData: Dictionary) -> bool:
	var actorData = loadActorData(actorType, actorName)
	if actorData.is_empty():
		return false
	var resolved: Array = LoadoutProjectorScript.resolvedDirectMoves(actorData, loadClassData(actorData))
	return LoadoutProjectorScript.hasOffensiveMove(resolved, movesData)


## Every Move an actor names must resolve to authored Move data; a typo silently
## removes the only offensive option and stalls the fight. Class and equipment
## grants are checked by the content lint.
func actorUsesKnownMoves(actorType: String, actorName: String, movesData: Dictionary) -> bool:
	var actorData = loadActorData(actorType, actorName)
	if actorData.is_empty():
		return false
	for moveName in actorData.get("moves", []):
		if !movesData.has(str(moveName)):
			return false
	return true


## Authored class data for an actor, or {} when the actor has no class.
func loadClassData(actorData: Dictionary) -> Dictionary:
	var className = str(actorData.get("characterClass", ""))
	if className == "":
		return {}
	var path = "res://Data/Shootout/Classes/%s.gd" % className.replace(" ", "")
	if !ResourceLoader.exists(path):
		return {}
	var holder = load(path).new()
	var classData = holder.get("data") if ("data" in holder) else null
	if holder is Node:
		holder.free()
	return classData if classData is Dictionary else {}


func loadActorData(actorType: String, actorName: String) -> Dictionary:
	var path = "res://Data/Actors/{actorType}/{actorName}.gd".format({
		"actorType": actorType,
		"actorName": actorName.capitalize().replace(" ", ""),
	})
	if !ResourceLoader.exists(path):
		# Party members are starter Party data, mirrored by their actor file.
		path = "res://Data/Actors/Named People/{actorName}.gd".format({ "actorName": actorName.capitalize().replace(" ", "") })
	if !ResourceLoader.exists(path):
		return {}
	var holder = load(path).new()
	var data = holder.data if holder != null and ("data" in holder) else {}
	if holder is Node:
		holder.free()
	return data


func validateWinCondition(condition: Dictionary, teams: Dictionary, fileName: String) -> void:
	var errors := winConditionErrors(condition, teams)
	_check(errors.is_empty(), "%s: win condition is valid: %s" % [fileName, errors])


## Pure win-condition checker (so the suite can prove it rejects broken
## conditions). Non-rout conditions must name an enemy that is really in the
## fight; a typo would otherwise leave the fight unable to end on its rule.
func winConditionErrors(condition: Dictionary, teams: Dictionary) -> Array:
	var errors := []
	var actors := []
	for side in teams:
		for actorType in teams[side]:
			for actorName in teams[side][actorType]:
				actors.append(str(actorName))
	var conditionType := str(condition.get("type", "rout"))
	if !(conditionType in ["rout", "defeat_actor", "survive_rounds", "hp_below"]):
		errors.append("unknown win condition type '%s'" % conditionType)
		return errors
	if conditionType == "defeat_actor":
		var defeatName := str(condition.get("actorName", ""))
		if defeatName == "":
			errors.append("defeat_actor requires actorName")
		elif !actors.has(defeatName):
			errors.append("defeat_actor actorName '%s' is not in the encounter" % defeatName)
		if condition.has("winner") and !SIDES.has(str(condition.winner)):
			errors.append("defeat_actor winner must be a known side")
	if conditionType == "survive_rounds":
		if typeof(condition.get("rounds", null)) != TYPE_INT or int(condition.get("rounds", 0)) <= 0:
			errors.append("survive_rounds requires a positive integer rounds")
		if condition.has("winner") and !SIDES.has(str(condition.winner)):
			errors.append("survive_rounds winner must be a known side")
	if conditionType == "hp_below":
		if str(condition.get("actorName", "")) == "":
			errors.append("hp_below requires actorName")
		# Side-total fields contradict a per-actor threshold; they must not coexist.
		for contradictory in ["target", "side", "sideTotal", "team"]:
			if condition.has(contradictory):
				errors.append("hp_below rejects side-total field '%s'" % contradictory)
		if condition.has("fraction") == condition.has("amount"):
			errors.append("hp_below requires exactly one of fraction/amount")
		if condition.has("fraction"):
			var fraction = float(condition.fraction)
			if fraction <= 0.0 or fraction > 1.0:
				errors.append("hp_below fraction out of range")
		if condition.has("amount"):
			if int(condition.amount) <= 0:
				errors.append("hp_below amount must be positive")
		if condition.has("stat") and !(str(condition.stat) in ["hp", "maxHp"]):
			errors.append("hp_below stat must be hp or maxHp")
		if condition.has("winner") and !SIDES.has(str(condition.winner)):
			errors.append("hp_below winner must be a known side")
		if !actors.has(str(condition.get("actorName", ""))):
			errors.append("hp_below actorName is not in the encounter")
	return errors


func loadMovesData() -> Dictionary:
	var movesData = {}
	var folder = "res://Data/Shootout/Moves"
	for fileName in DirAccess.get_files_at(folder):
		if !fileName.ends_with(".gd"):
			continue
		var holder = load("{folder}/{fileName}".format({ "folder": folder, "fileName": fileName })).new()
		if holder != null and ("data" in holder):
			var data = holder.data
			if data is Dictionary and str(data.get("name", "")) != "":
				# Duplicate Move names would silently shadow each other.
				_check(!movesData.has(data.name), "duplicate Move data.name '%s' in %s" % [data.name, fileName])
				movesData[data.name] = data
		if holder is Node:
			holder.free()
	return movesData


func testPartyEncounterProjection() -> void:
	print("\n--- Party encounter projection ---")
	var partyEncounter := {
		"name": "Fixture Party Fight",
		"kind": "dustup",
		"playerTeamMode": "party",
		"teams": {
			"enemy team": { "Bandits": { "Kipley Pistolero": { "positions": [1, 3] } } },
		},
	}
	var partyBefore := partyEncounter.duplicate(true)
	var customFormation := [
		{ "memberKey": "Morrison Branson", "column": 1 },
		{ "memberKey": "Aiyana", "column": 2 },
		{ "memberKey": "Gwyneth Remington", "column": 3 },
		{ "memberKey": "Walker Langley", "column": 4 },
	]
	var formationBefore := customFormation.duplicate(true)
	var resolved: Dictionary = EncounterProjectorScript.projectEncounter(partyEncounter, customFormation)
	_check(not resolved.is_empty(), "a Party fight projects from the selected formation")
	_check(partyEncounter == partyBefore and customFormation == formationBefore, "projection does not mutate encounter data or formation")
	_check(resolved != partyEncounter, "the projected encounter is a copy")
	_check(resolved.teams["player team"] == {
		"Named People": {
			"Morrison Branson": { "positions": [1] },
			"Aiyana": { "positions": [2] },
			"Gwyneth Remington": { "positions": [3] },
			"Walker Langley": { "positions": [4] },
		},
	}, "selected members map one-for-one to their custom starting columns, got %s" % [resolved.teams["player team"]])
	_check(resolved.teams["enemy team"] == partyEncounter.teams["enemy team"], "enemy metadata stays unchanged")
	var spawnPlan: Array = shootoutScript.actorSpawnPlan(resolved.teams)
	var playerPlan := spawnPlan.filter(func(entry): return str(entry.side) == "player team")
	var playerNames := playerPlan.map(func(entry): return str(entry.name))
	_check(playerNames.size() == 4 and playerNames.count("Walker Langley") == 1 and not playerNames.has("Manuel Cárdenas"), "exactly the selected four spawn once each, got %s" % [playerNames])

	var authoredHolder = load("res://Data/Shootout/Encounters/LittlehillApproach.gd").new()
	var authoredEncounter: Dictionary = authoredHolder.data
	authoredHolder.free()
	var authoredResolved: Dictionary = EncounterProjectorScript.projectEncounter(authoredEncounter, customFormation)
	_check(authoredResolved == authoredEncounter, "an authored encounter ignores the active formation")
	_check(authoredResolved.teams["player team"]["Named People"].keys() == ["Walker Langley", "Gwyneth Remington"], "the tutorial keeps its designated two-member team")
	_check(authoredResolved.teams["player team"]["Named People"]["Walker Langley"].positions == [1] and authoredResolved.teams["player team"]["Named People"]["Gwyneth Remington"].positions == [2], "the tutorial members keep distinct authored positions")

	var malformedCases := [
		[{ "teams": partyEncounter.teams }, customFormation, "missing mode"],
		[partyEncounter, [], "empty formation"],
		[partyEncounter, "not an array", "malformed formation container"],
		[partyEncounter, [{ "memberKey": "Walker Langley", "column": 0 }], "column below one"],
		[partyEncounter, [{ "memberKey": "Walker Langley", "column": 5 }], "column above four"],
		[partyEncounter, [{ "memberKey": "Walker Langley", "column": 1.0 }], "noninteger column"],
		[partyEncounter, [{ "memberKey": "", "column": 1 }], "empty member key"],
		[partyEncounter, [{ "memberKey": "Walker Langley", "column": 1 }, { "memberKey": "Walker Langley", "column": 2 }], "duplicate member"],
		[partyEncounter, [{ "memberKey": "Walker Langley", "column": 1 }, { "memberKey": "Aiyana", "column": 1 }], "duplicate column"],
		[partyEncounter, ["not a dictionary"], "malformed formation entry"],
		[{ "playerTeamMode": "party", "teams": { "player team": {} } }, customFormation, "missing enemy team"],
	]
	for item in malformedCases:
		_check(EncounterProjectorScript.projectEncounter(item[0], item[1]).is_empty(), "projection rejects %s" % str(item[2]))


func _run() -> void:
	# Loaded at runtime: Shootout.gd references autoloads, which are not
	# registered while the --script main loop compiles its preloads.
	shootoutScript = load("res://Shootout/Shootout.gd")
	var movesData = loadMovesData()
	testPartyEncounterProjection()
	print("--- Encounter files are valid ---")
	var fileCount = 0
	# Duplicate encounter names would silently shadow each other at runtime.
	var encounterNames = {}
	for fileName in DirAccess.get_files_at("res://Data/Shootout/Encounters"):
		if !fileName.ends_with(".gd"):
			continue
		fileCount += 1
		var encounterInstance = load("res://Data/Shootout/Encounters/{fileName}".format({ "fileName": fileName })).new()
		var data = encounterInstance.data
		_check(data is Dictionary and !data.is_empty(), "%s: empty encounter data" % fileName)
		if data is Dictionary and str(data.get("name", "")) != "":
			_check(!encounterNames.has(data.name), "%s: duplicate encounter data.name '%s'" % [fileName, data.name])
			encounterNames[data.name] = true
		validateEncounter(data, fileName, movesData)
		_check(data.has("winCondition") and data.winCondition.get("type", "rout") in ["rout", "defeat_actor", "survive_rounds", "hp_below"], "%s: bad winCondition" % fileName)
		encounterInstance.free()
	_check(fileCount > 0, "expected at least one encounter file")

	print("\n--- Metadata and legacy defaults ---")
	var ratInstance = load("res://Data/Shootout/Encounters/RatAmbush.gd").new()
	var rat = ratInstance.data
	_check(rat.has("name") and rat.has("kind") and rat.has("teams"), "RatAmbush carries encounter metadata")
	_check(str(rat.get("playerTeamMode", "")) == EncounterProjectorScript.MODE_PARTY, "RatAmbush uses the Party formation")
	var ratResolved: Dictionary = EncounterProjectorScript.projectEncounter(rat, TEST_FORMATION)
	var legacyTeams = ratResolved.get("teams", ratResolved)
	_check(legacyTeams.has("player team") and legacyTeams.has("enemy team"), "teams extraction works for the projected format")
	var legacy = { "player team": {}, "enemy team": {} }
	_check(legacy.get("teams", legacy) == legacy, "legacy format (teams at root) still resolves")
	ratInstance.free()

	print("\n--- Same actor name on both teams stays unique ---")
	var plan = shootoutScript.actorSpawnPlan({
		"player team": { "Named People": { "Walker Langley": { "positions": [1, 2] } } },
		"enemy team": { "Named People": { "Walker Langley": { "positions": [1, 2] } } }
	})
	_check(plan.size() == 4, "one plan entry per actor copy, got %d" % plan.size())
	var names = []
	for actor in plan:
		names.append(actor.indexedName)
	_check(names == ["Walker Langley0", "Walker Langley1", "Walker Langley2", "Walker Langley3"], "the index continues across teams so names never collide, got %s" % [names])

	print("\n--- Win condition: defeat_actor ---")
	var ctx = makeManager()
	var wins = []
	ctx.turnManager.battleEnded.connect(func(side): wins.append(side))
	addActor(ctx, "Player0", "Player", "player team")
	addActor(ctx, "Boss0", "Boss", "enemy team")
	addActor(ctx, "Minion0", "Minion", "enemy team")
	ctx.turnManager.setWinCondition({ "type": "defeat_actor", "actorName": "Boss" })
	var minion = ctx.fake.actors["Minion0"]
	minion.hp = 0
	ctx.turnManager.checkActorDead(minion)
	_check(wins.is_empty(), "killing a minion does not end a defeat_actor fight")
	var boss = ctx.fake.actors["Boss0"]
	boss.hp = 0
	ctx.turnManager.checkActorDead(boss)
	_check(wins == ["player team"], "defeating the named actor wins, got %s" % [wins])

	print("\n--- Win condition: survive_rounds ---")
	ctx = makeManager()
	wins = []
	ctx.turnManager.battleEnded.connect(func(side): wins.append(side))
	addActor(ctx, "Player0", "Player", "player team")
	addActor(ctx, "Enemy0", "Enemy", "enemy team")
	ctx.turnManager.setWinCondition({ "type": "survive_rounds", "rounds": 2 })
	ctx.turnManager.createTurnOrder()
	ctx.turnManager.checkBattleEnd()
	_check(wins.is_empty(), "round 1 of 2 survived")
	ctx.turnManager.turnOrder.clear()
	ctx.turnManager.createTurnOrder()
	ctx.turnManager.checkBattleEnd()
	_check(wins.is_empty(), "round 2 of 2 not over yet")
	ctx.turnManager.turnOrder.clear()
	ctx.turnManager.createTurnOrder()
	ctx.turnManager.checkBattleEnd()
	_check(wins == ["player team"], "surviving the round count wins, got %s" % [wins])

	print("\n--- Win condition: hp_below per actor ---")
	ctx = makeManager()
	wins = []
	ctx.turnManager.battleEnded.connect(func(side): wins.append(side))
	addActor(ctx, "Player0", "Player", "player team", 50, 50)
	var hpBoss = addActor(ctx, "Boss0", "Boss", "enemy team", 30, 50)
	addActor(ctx, "Minion0", "Minion", "enemy team", 1, 50)
	ctx.turnManager.setWinCondition({ "type": "hp_below", "actorName": "Boss", "fraction": 0.5 })
	ctx.turnManager.checkBattleEnd()
	_check(wins.is_empty(), "the side total being low does not trigger a per-actor threshold")
	hpBoss.hp = 20
	ctx.turnManager.checkBattleEnd()
	_check(wins == ["player team"], "the named boss crossing the fraction ends the fight, got %s" % [wins])

	ctx = makeManager()
	wins = []
	ctx.turnManager.battleEnded.connect(func(side): wins.append(side))
	addActor(ctx, "Player0", "Player", "player team", 50, 50)
	hpBoss = addActor(ctx, "Boss0", "Boss", "enemy team", 30, 50)
	ctx.turnManager.setWinCondition({ "type": "hp_below", "actorName": "Boss", "amount": 25 })
	ctx.turnManager.checkBattleEnd()
	_check(wins.is_empty(), "the boss above the absolute amount does not trigger")
	hpBoss.hp = 20
	ctx.turnManager.checkBattleEnd()
	_check(wins == ["player team"], "the boss below the absolute amount ends the fight, got %s" % [wins])
	_check(ctx.turnManager.battleOver, "endBattle sets battleOver")

	ctx = makeManager()
	wins = []
	ctx.turnManager.battleEnded.connect(func(side): wins.append(side))
	addActor(ctx, "Player0", "Player", "player team", 50, 50)
	addActor(ctx, "Boss0", "Boss", "enemy team", 50, 50)
	ctx.turnManager.setWinCondition({ "type": "hp_below", "actorName": "Missing", "fraction": 0.5 })
	ctx.turnManager.checkBattleEnd()
	_check(wins.is_empty(), "an unknown hp_below actor fails closed")

	ctx = makeManager()
	wins = []
	ctx.turnManager.battleEnded.connect(func(side): wins.append(side))
	addActor(ctx, "Player0", "Player", "player team", 10, 50)
	addActor(ctx, "Boss0", "Boss", "enemy team", 50, 50)
	ctx.turnManager.setWinCondition({ "type": "hp_below", "actorName": "Player", "fraction": 0.5, "winner": "enemy team" })
	ctx.turnManager.checkBattleEnd()
	_check(wins == ["enemy team"], "the optional winner overrides the default side, got %s" % [wins])

	print("\n--- Rout remains the default ---")
	ctx = makeManager()
	wins = []
	ctx.turnManager.battleEnded.connect(func(side): wins.append(side))
	addActor(ctx, "Player0", "Player", "player team")
	ctx.turnManager.setWinCondition({})
	ctx.turnManager.checkBattleEnd()
	_check(wins == ["player team"], "wiping the enemy side wins by rout")

	print("\n--- The production boss encounter (commit 21) ---")
	var bossHolder = load("res://Data/Shootout/Encounters/WyattGarrettShowdown.gd").new()
	var bossData: Dictionary = bossHolder.data
	bossHolder.free()
	var bossCondition: Dictionary = bossData.get("winCondition", {})
	_check(str(bossData.get("playerTeamMode", "")) == EncounterProjectorScript.MODE_PARTY and !bossData.get("teams", {}).has("player team"), "the boss encounter uses the selected Party formation")
	_check(str(bossData.get("kind", "")) == "showdown", "the boss fight is a Showdown")
	_check(str(bossCondition.get("type", "")) == "hp_below", "the boss fight uses a non-rout win condition, got %s" % [bossCondition])
	_check(str(bossCondition.get("actorName", "")) == "Wyatt Garrett", "the boss condition names the boss")
	_check(is_equal_approx(float(bossCondition.get("fraction", 0.0)), 0.5), "the boss breaks off at a real half-HP threshold")
	var enemyEntries := 0
	for actorType in bossData.get("teams", {}).get("enemy team", {}):
		enemyEntries += bossData.teams["enemy team"][actorType].size()
	_check(enemyEntries >= 2, "the boss fight fields supporting enemies so the non-rout ending matters")
	_check(winConditionErrors({"type": "defeat_actor", "actorName": "Nobody"}, bossData.teams).size() == 1, "a defeat_actor condition naming an absent actor is rejected")
	_check(winConditionErrors({"type": "survive_rounds", "rounds": 0}, bossData.teams).size() == 1, "survive_rounds requires positive rounds")
	_check(winConditionErrors({"type": "hp_below", "actorName": "Wyatt Garrett"}, bossData.teams).size() == 1, "hp_below without a threshold is rejected")
	_check(winConditionErrors({"type": "defeat_actor", "actorName": "Wyatt Garrett"}, bossData.teams).is_empty(), "a well-formed defeat_actor condition passes")
	_check(winConditionErrors({"type": "rout"}, bossData.teams).is_empty(), "the default rout condition passes")

	# Release the fake shootouts (and their actor children) before quitting so
	# the test process exits without node/RID leaks.
	for child in root.get_children():
		if child is FakeShootout:
			child.free()
	shootoutScript = null

	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
