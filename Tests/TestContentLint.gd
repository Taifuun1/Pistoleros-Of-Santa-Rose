extends SceneTree

## Production content lint (Docs/System Design/System Coherence.md section 10).
## Fails closed on silent content
## defects: duplicate `data.name` values that would overwrite each other, unknown
## Move/item/effect/class/actor references, non-canonical Zone ids, and reward or
## Location-access producers that are not behind the authoritative Trail gate.
## Run with: godot --headless --script res://Tests/TestContentLint.gd

const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const EffectManagerScript = preload("res://Shootout/ShootoutEffectManager.gd")
const CombatStatRegistryScript = preload("res://Globals/CombatStatRegistry.gd")
const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")
const CombatLoadoutProjectorScript = preload("res://Globals/CombatLoadoutProjector.gd")
const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")
const EquipmentDataScript = preload("res://Data/Items/EquipmentData.gd")
const ShootoutEnemyAIScript = preload("res://Shootout/ShootoutEnemyAI.gd")
const ActorAnimationRegistryScript = preload("res://Data/Actors/ActorAnimationRegistry.gd")
const MusicDataScript = preload("res://Data/Music/MusicData.gd")
const FrameDataScript = preload("res://Globals/FrameData.gd")
const PartyScript = preload("res://Globals/Party.gd")
const PokerTableDataScript = preload("res://Data/Poker/PokerTableData.gd")
const NewGameCoordinatorScript = preload("res://Globals/NewGameCoordinator.gd")
const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const SupplyRulesScript = preload("res://Globals/SupplyRules.gd")
const LocationEventPlannerScript = preload("res://Location/Location Generation/LocationEventPlanner.gd")
const HerbDataScript = preload("res://Data/Herbs/HerbData.gd")

const CUTSCENE_ROOT := "res://Data/Cutscenes"
const MUSIC_ROOT := "res://Assets/Music"
const MUSIC_LIST_KEYS := ["menu_tracks", "shop_tracks", "shootout_tracks"]
const MUSIC_DICTIONARY_KEYS := ["zone_tracks", "location_tracks", "shootout_encounter_tracks", "zone_shootout_tracks", "shootout_outcome_tracks"]
const QUEST_CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const MAP_MANIFEST_PATH := "res://Data/Overworld/OverworldMapData.tres"
const PROLOGUE_ROOT := "res://Location/Locations/Pistoleros Regroup"
const PROLOGUE_QUEST_ID := "pistoleros_regroup"
const FINAL_OVERWORLD_CHUNK := Vector2i(8, 18)
const FINAL_OVERWORLD_TILE := Vector2i(27, 60)
const CUTSCENE_OBJECT_TYPES := ["action", "dialog", "wait", "camera", "animation", "particles", "move", "music", "quest", "party"]

## The five playable prologue Locations and their authored onward exit. The
## `next` value is a Location id, or "" for the final Overworld exit.
const PROLOGUE_LOCATIONS := {
	"Finch Pond": { "previous": "", "next": "Pine Meadows", "cutscene": "Finch Pond" },
	"Pine Meadows": { "previous": "Finch Pond", "next": "Great Fall Ridge", "cutscene": "Pine Meadows" },
	"Great Fall Ridge": { "previous": "Pine Meadows", "next": "Blackberry Retreat", "cutscene": "Great Fall Ridge" },
	"Blackberry Retreat": { "previous": "Great Fall Ridge", "next": "Littlehill Grove", "cutscene": "Blackberry Retreat" },
	"Littlehill Grove": { "previous": "Blackberry Retreat", "next": "", "cutscene": "Littlehill Grove" },
}

## Every folder whose files expose a `data` Dictionary identified by `data.name`.
const CONTENT_FOLDERS := [
	"res://Data/Shootout/Moves",
	"res://Data/Shootout/Items",
	"res://Data/Shootout/Encounters",
	"res://Data/Shootout/LootTables",
	"res://Data/Shootout/Rodeos",
	"res://Data/Shootout/Classes",
	"res://Data/Actors/Bandits",
	"res://Data/Actors/Named People",
]

## Enemy/party actor folders, merged wherever actor content is audited.
const ACTOR_FOLDERS := [
	"res://Data/Actors/Bandits",
	"res://Data/Actors/Named People",
]

## Source roots scanned for Trail-gated reward producers. Tests are excluded:
## they inject fixtures and gates deliberately.
const PRODUCTION_ROOTS := [
	"res://Globals",
	"res://Shootout",
	"res://Overworld",
	"res://Location",
	"res://Minigames",
	"res://Nodes",
	"res://UI",
	"res://Vendors",
	"res://Actors",
	"res://Items",
	"res://Cutscenes",
	"res://Game",
]

const CHUNK_DIR := "res://Overworld/Overworld Chunks"
const GENERIC_EVENT_FILE := "res://Data/Events/Overworld/GenericEvents.gd"
const SUPPORTED_OUTCOME_KINDS := ["none", "text", "random", "encounter", "loot", "resource_loss", "modifier", "trade", "injury", "recover", "quest", "scene", "sequence"]
const REWARD_CALL_TOKENS := ["generateLoot(", ".applyLoot("]
const TRAIL_GATE_TOKENS := ["canGrantLoot", "onTrail", "trailState", "applyAttrition"]
const MOVE_EFFECT_OPS := ["apply_effect", "cleanse_effect", "modify_cylinder", "disrupt_position"]
const RODEO_EFFECT_OPS := ["modify_stat", "move_position", "modify_loot", "set_hit_quality_floor", "cleanse_effect"]
const MIN_WEAPON_MAGAZINE_LENGTH := 2
const MAX_WEAPON_MAGAZINE_LENGTH := 6
const WEAPON_SPECIAL_CHAMBERS := ["reload", "jammed"]
## Moves that are authored for content that does not exist yet (animal Shootout
## actors) and therefore have no production consumer today.
const ANIMAL_ONLY_MOVES := ["Claw"]
const ProgressionTableScript = preload("res://Data/Progression/ProgressionTable.gd")
const QuestCatalogPath := "res://Data/Quests/QuestCatalog.tres"
const QuestDebugCommandsScript = preload("res://Data/Debug/QuestDebugCommands.gd")

var failures := 0

const AffixDataScript = preload("res://Data/Items/AffixData.gd")
const LegendaryDataScript = preload("res://Data/Items/LegendaryData.gd")
const CylinderPatternsScript = preload("res://Globals/CylinderPatterns.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testEffectListSchemaTeeth()
	_testDuplicateNames()
	_testReferenceIntegrity()
	_testZoneReferences()
	_testEventOutcomeLintTeeth()
	_testLocationEventRules()
	_testHerbDefinitionsUseClearwaterGeneration()
	_testTrailAndAccessGates()
	_testMoveGrants()
	_testMoveConsumers()
	_testWeaponData()
	_testAffixSupport()
	_testSupplySchema()
	_testAiProfiles()
	_testActorAnimationRegistry()
	_testCombatHitFrames()
	_testMusicTracks()
	_testNarrativeContent()
	_testQuestMilestones()
	_testPokerContent()
	_testLintHasTeeth()

	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


## Proves the lint has teeth: deliberately broken fixtures must trip it and a
## valid producer must not.
## Class, weapon and equipment Move grants must resolve to authored Moves, and
## no combat actor may lose its only offensive option to a grant union.

## Every rollable or sellable affix has a registry decision, and no
## generation pool or authored legendary references an excluded stat.
func _testAffixSupport() -> void:
	print("\n--- Affix support registry ---")
	var affixData = AffixDataScript.new()
	var decisions := CombatStatRegistryScript.AFFIX_DECISIONS
	for statKey in affixData.stats:
		var decision = decisions.get(statKey, null)
		if !(decision is Dictionary):
			_check(false, "affix stat '%s' has a registry decision" % statKey)
			continue
		var kindMatches := str(decision.get("kind", "")) == str(affixData.stats[statKey].get("kind", ""))
		_check(kindMatches, "affix stat '%s' kind matches its registry decision" % statKey)
		if bool(decision.get("generation", false)):
			_check(!str(decision.get("consumer", "")).is_empty(), "supported affix '%s' names its production consumer" % statKey)
		else:
			_check(!str(decision.get("reason", "")).is_empty(), "excluded affix '%s' records its exclusion reason" % statKey)
	for statKey in decisions:
		_check(affixData.stats.has(statKey), "registry decision '%s' maps to an authored affix stat" % statKey)

	var poolEntries := []
	for category in affixData.prefixes:
		for affixName in affixData.prefixes[category]:
			poolEntries.append([affixName, str(affixData.prefixes[category][affixName])])
	for affixName in affixData.suffixes:
		poolEntries.append([affixName, str(affixData.suffixes[affixName])])
	for statKey in affixData.stats:
		if str(affixData.stats[statKey].get("kind", "")) == "pattern":
			var patternErrors := _patternAffixErrors(str(statKey), affixData.stats[statKey])
			_check(patternErrors.is_empty(), "pattern affix '%s' authors valid patterns and prices: %s" % [str(statKey), patternErrors])
	var brokenPatternErrors := _patternAffixErrors("cylinderIncrease", {
		"value": {
			"common": [
				{ "pattern": [1], "price": 4 },
				{ "pattern": [9, 0], "price": 0 },
				{ "pattern": ["reload", 0], "price": 5 },
			],
		},
	})
	_check(brokenPatternErrors.size() >= 4, "broken pattern fixtures trip the pattern affix lint: %s" % [brokenPatternErrors])
	var legendaryStats := []
	var legendaryPatternErrors := []
	var legendaryData = LegendaryDataScript.new()
	for legendaryKey in legendaryData.legendaries:
		var stats = legendaryData.legendaries[legendaryKey].get("stats", {})
		if stats is Dictionary:
			for statKey in stats:
				legendaryStats.append(str(statKey))
				if str(statKey) == "cylinderIncrease" and !CylinderPatternsScript.isValidPattern(stats[statKey]):
					legendaryPatternErrors.append("legendary '%s' has invalid cylinderIncrease pattern '%s'" % [str(legendaryKey), str(stats[statKey])])
	_check(legendaryPatternErrors.is_empty(), "legendaries author canonical cylinderIncrease patterns: %s" % [legendaryPatternErrors])
	var errors := _affixSupportErrors(decisions, poolEntries, legendaryStats)
	_check(errors.is_empty(), "generation pools and legendaries roll only supported affixes: %s" % [errors])

	var brokenErrors := _affixSupportErrors(
		{ "sixShootin": { "kind": "flat", "generation": true, "consumer": "test" } },
		[["Sundance", "turnOrder"], ["Ghost", "unknown_stat"]],
		["lootGems"])
	_check(brokenErrors.size() == 3, "broken fixtures trip the affix support lint: %s" % [brokenErrors])
	_check(_affixSupportErrors(decisions, [["Cowboys", "sixShootin"]], []).is_empty(), "a supported pool entry passes")


## Validates a pattern-kind affix table: per-rarity candidate pools with
## canonical patterns (length 2-6, int values -3..3) and positive prices.
func _patternAffixErrors(statKey: String, stat: Dictionary) -> Array:
	var errors := []
	var table = stat.get("value", null)
	if !(table is Dictionary) or (table as Dictionary).is_empty():
		return ["pattern affix '%s' authors no per-rarity choices" % statKey]
	for rarityKey in table:
		var choices = table[rarityKey]
		if !(choices is Array) or (choices as Array).is_empty():
			errors.append("pattern affix '%s' rarity '%s' needs at least one pattern" % [statKey, str(rarityKey)])
			continue
		for choice in choices:
			if !(choice is Dictionary):
				errors.append("pattern affix '%s' rarity '%s' choice must be a Dictionary" % [statKey, str(rarityKey)])
				continue
			var pattern = (choice as Dictionary).get("pattern", null)
			if !CylinderPatternsScript.isValidPattern(pattern):
				errors.append("pattern affix '%s' rarity '%s' has an invalid pattern '%s'" % [statKey, str(rarityKey), str(pattern)])
			var price = (choice as Dictionary).get("price", null)
			if typeof(price) != TYPE_INT or int(price) <= 0:
				errors.append("pattern affix '%s' rarity '%s' needs a positive integer price" % [statKey, str(rarityKey)])
	return errors


## Pure per-fixture checker so the lint can prove it rejects broken pools.
func _testSupplySchema() -> void:
	print("\n--- Supply schema lint fixtures ---")
	var catalog = ItemCatalogScript.new()
	var supplyCount := 0
	for definitionIdValue in catalog.definitions:
		var definitionId := str(definitionIdValue)
		var definition: Dictionary = catalog.definitions[definitionIdValue]
		if str(definition.get("itemType", "")) != "supply":
			continue
		supplyCount += 1
		var errors := ItemCatalogScript.supplyDefinitionErrors(definitionId, definition)
		_check(errors.is_empty(), "production supply '%s' passes schema lint: %s" % [definitionId, errors])
	_check(supplyCount > 0, "production catalog authors supply definitions")
	for supplyId in ["apple", "camp", "wagon_tools"]:
		_check(catalog.hasDefinition(supplyId), "required Supply definition '%s' is present" % supplyId)

	# Expensive ineligibility, saloon scope, activation contexts and sprite fallbacks.
	for definitionIdValue in catalog.definitions:
		var definitionId := str(definitionIdValue)
		var definition: Dictionary = catalog.definitions[definitionIdValue]
		if str(definition.get("itemType", "")) != "supply":
			continue
		if str(definition.get("priceTier", "")) == "expensive":
			_check((definition.get("autoUseUnits", []) as Array).is_empty(), "Expensive supply '%s' is activation-only" % definitionId)
		var activation: Dictionary = definition.get("activation", {}) if definition.get("activation", {}) is Dictionary else {}
		var kind := str(definition.get("supplyKind", ""))
		match kind:
			"drink", "cigarette":
				_check(str(activation.get("targetScope", "")) == "member", "%s targets one member" % definitionId)
			"girlie", "camp", "tools":
				_check(str(activation.get("targetScope", "")) == "party", "%s targets the party" % definitionId)
			"chuck":
				_check(str(activation.get("kind", "")) == "meal_ingredient", "%s is a freeform meal ingredient" % definitionId)
	_check(str(catalog.getDefinition("saloon_madam").get("activation", {}).get("effects", null)) == str([
		{ "stat": "damage.lead.revolver", "amount": 4 },
		{ "stat": "damage.lead.rifle", "amount": 4 },
		{ "stat": "damage.lead.shotgun", "amount": 4 },
	]), "Saloon Madam applies +4 only to Revolver/Rifle/Shotgun Lead")
	_check(str(catalog.getDefinition("camp").get("sprite", "")) == SupplyBalanceScript.CAMP_SPRITE and ResourceLoader.exists(SupplyBalanceScript.CAMP_SPRITE), "Camp uses the resolved Meal1 sprite")
	_check(str(catalog.getDefinition("wagon_tools").get("sprite", "")) == SupplyBalanceScript.TOOLS_SPRITE and ResourceLoader.exists(SupplyBalanceScript.TOOLS_SPRITE), "Tools use the documented WagonParts fallback sprite")
	for trackKey in ["prog", "fettle", "kilter"]:
		var iconPath := str(SupplyBalanceScript.HUD_ICON_PATHS.get(trackKey, ""))
		_check(iconPath.begins_with("res://Assets/Icons/") and ResourceLoader.exists(iconPath), "HUD %s icon resolves" % trackKey)

	# Meal cap coverage at every level and later-level formula.
	var previous_caps: Dictionary = {}
	for level in range(1, 11):
		var caps: Dictionary = SupplyBalanceScript.mealCapsForLevel(level)
		for statKey in SupplyBalanceScript.MEAL_STAT_KEYS:
			_check(caps.has(statKey) and int(caps[statKey]) > 0, "meal cap level %d covers %s" % [level, statKey])
			if !previous_caps.is_empty():
				_check(int(caps[statKey]) >= int(previous_caps.get(statKey, 0)), "meal cap level %d does not decrease %s" % [level, statKey])
		if level == 4:
			for statKey in SupplyBalanceScript.MEAL_STAT_KEYS:
				var expected := int(previous_caps.get(statKey, 0)) + int(SupplyBalanceScript.MEAL_CAP_STEP.get(statKey, 0))
				_check(int(caps[statKey]) == expected, "level 4 %s cap extends by the authored step" % statKey)
		previous_caps = caps

	# Trigger references and resolved duration/balance constants.
	_check(int(SupplyRulesScript.TILES_PER_SUPPLY_TRIGGER) == 20 and int(SupplyBalanceScript.PROG_TILES_PER_TRIGGER) == 20, "Prog trigger cadence references 20 actual tiles")
	_check(SupplyBalanceScript.AUTOMATIC_TRACKS == ["prog", "fettle", "kilter"], "automatic tracks are Prog, Fettle and Kilter only")
	_check(is_equal_approx(SupplyBalanceScript.PROG_ROLL_CHANCE, 0.5) and is_equal_approx(SupplyBalanceScript.FETTLE_ROLL_CHANCE, 0.5) and is_equal_approx(SupplyBalanceScript.KILTER_ROLL_CHANCE, 0.5), "automatic trigger roll chances stay at 50%")
	_check(SupplyBalanceScript.MEAL_TILE_DURATION == 100 and SupplyBalanceScript.MEAL_SHOOTOUT_DURATION == 4 and SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION == 1, "Meal and Leisure durations match the resolved limits")
	_check(SupplyBalanceScript.CAMP_STACK_LIMIT == 1 and SupplyBalanceScript.CAMP_STOCK_PER_STORE_PER_TRAIL == 2 and is_equal_approx(SupplyBalanceScript.CONSUMPTION_FEEDBACK_SECONDS, 1.0), "Camp limits and consumption feedback match design")
	_check(is_equal_approx(SupplyBalanceScript.WAGON_SPEED_FLOOR, 0.85), "wagon effective speed floor is 85%")

	var cheapFixture := _supplyFixture(
		"fixture_cheap", "chuck", "prog", "cheap", [1, 3],
		{ "kind": "meal_ingredient", "stat": "mxHp", "amount": 1 }
	)
	var mediumFixture := _supplyFixture(
		"fixture_medium", "cigarette", "fettle", "medium", [1, 2],
		{
			"kind": "leisure", "targetScope": "member", "effects": [],
			"cylinder": { "kind": "quality_floor", "floor": 1, "numericOnly": true },
			"shootouts": 1,
		}
	)
	var expensiveFixture := _supplyFixture(
		"fixture_expensive", "drink", "fettle", "expensive", [],
		{
			"kind": "leisure", "targetScope": "member",
			"effects": [{ "stat": "style", "amount": 4 }], "shootouts": 1,
		}
	)
	_check(ItemCatalogScript.supplyDefinitionErrors("fixture_cheap", cheapFixture).is_empty(), "valid Cheap supply fixture passes")
	_check(ItemCatalogScript.supplyDefinitionErrors("fixture_medium", mediumFixture).is_empty(), "valid Medium supply fixture passes")
	_check(ItemCatalogScript.supplyDefinitionErrors("fixture_expensive", expensiveFixture).is_empty(), "valid Expensive supply fixture passes")

	var badCases := []
	var reversed := cheapFixture.duplicate(true)
	reversed["autoUseUnits"] = [2, 1]
	badCases.append(["reversed auto-use range", reversed])
	var zeroMin := cheapFixture.duplicate(true)
	zeroMin["autoUseUnits"] = [0, 2]
	badCases.append(["zero auto-use minimum", zeroMin])
	var wrongType := cheapFixture.duplicate(true)
	wrongType["autoUseUnits"] = [1, "2"]
	badCases.append(["non-integer auto-use bound", wrongType])
	var wrongLength := cheapFixture.duplicate(true)
	wrongLength["autoUseUnits"] = [1, 2, 3]
	badCases.append(["auto-use range with too many entries", wrongLength])
	var notArray := cheapFixture.duplicate(true)
	notArray["autoUseUnits"] = "1-3"
	badCases.append(["non-array auto-use units", notArray])
	var expensiveAuto := expensiveFixture.duplicate(true)
	expensiveAuto["autoUseUnits"] = [1, 2]
	badCases.append(["Expensive item with auto-use units", expensiveAuto])
	var badPrice := cheapFixture.duplicate(true)
	badPrice["unitPrice"] = 0
	badCases.append(["zero unitPrice", badPrice])
	var nonIntPrice := cheapFixture.duplicate(true)
	nonIntPrice["unitPrice"] = "3"
	badCases.append(["non-integer unitPrice", nonIntPrice])
	var badStack := cheapFixture.duplicate(true)
	badStack["stackLimit"] = 0
	badCases.append(["zero stackLimit", badStack])
	var badTier := cheapFixture.duplicate(true)
	badTier["priceTier"] = "legendary"
	badCases.append(["unsupported priceTier", badTier])
	var badTrack := cheapFixture.duplicate(true)
	badTrack["supplyTrack"] = "none"
	badCases.append(["mismatched kind/track", badTrack])
	var badKind := cheapFixture.duplicate(true)
	badKind["supplyKind"] = "snack"
	badCases.append(["unsupported supplyKind", badKind])
	var missingSprite := cheapFixture.duplicate(true)
	missingSprite["sprite"] = ""
	badCases.append(["missing supply sprite", missingSprite])
	var brokenSprite := cheapFixture.duplicate(true)
	brokenSprite["sprite"] = "res://Assets/Comestibles/DoesNotExist.png"
	badCases.append(["non-existent supply sprite", brokenSprite])
	var badActivation := cheapFixture.duplicate(true)
	badActivation["activation"] = { "kind": "camp", "targetScope": "party" }
	badCases.append(["activation kind mismatch", badActivation])
	var badEffectStat := expensiveFixture.duplicate(true)
	badEffectStat["activation"]["effects"] = [{ "stat": "damage.lead.revolver", "amount": 4 }]
	badCases.append(["drink effect outside Style/Sand", badEffectStat])
	var missingNumericOnly := mediumFixture.duplicate(true)
	missingNumericOnly["activation"]["cylinder"] = { "kind": "quality_floor", "floor": 1 }
	badCases.append(["cigarette effect without numericOnly", missingNumericOnly])
	var wildRange := mediumFixture.duplicate(true)
	wildRange["activation"]["cylinder"] = {
		"kind": "numeric_roll", "min": 0, "max": 4,
		"independent": true, "persist": true, "numericOnly": true,
	}
	badCases.append(["Wild West range beyond 0-3", wildRange])
	var wildNotIndependent := mediumFixture.duplicate(true)
	wildNotIndependent["activation"]["cylinder"] = {
		"kind": "numeric_roll", "min": 0, "max": 3,
		"independent": false, "persist": true, "numericOnly": true,
	}
	badCases.append(["Wild West roll not independent", wildNotIndependent])
	var duplicateShift := mediumFixture.duplicate(true)
	duplicateShift["activation"]["cylinder"] = {
		"kind": "indexed_shift",
		"shifts": [{ "index": 1, "amount": 3 }, { "index": 1, "amount": -3 }],
		"numericOnly": true,
	}
	badCases.append(["duplicate indexed-shift chamber", duplicateShift])
	var partsWrongKind := _supplyFixture(
		"fixture_parts", "parts", "kilter", "medium", [1, 2],
		{ "kind": "repair_wagon", "targetScope": "party", "repairLevels": 1 }
	)
	badCases.append(["Parts with wrong activation kind", partsWrongKind])
	for entry in badCases:
		var badFixture: Dictionary = entry[1]
		var errors := ItemCatalogScript.supplyDefinitionErrors(str(badFixture.get("definitionId", "")), badFixture)
		_check(!errors.is_empty(), "malformed supply fixture '%s' is rejected: %s" % [str(entry[0]), errors])


func _supplyFixture(definitionId: String, kind: String, track: String, tier: String, autoUse: Array, activation: Dictionary) -> Dictionary:
	return {
		"definitionId": definitionId,
		"itemType": "supply",
		"supplyKind": kind,
		"supplyTrack": track,
		"priceTier": tier,
		"unitPrice": 5,
		"stackLimit": 4,
		"autoUseUnits": autoUse,
		"activation": activation,
		"name": "Fixture Supply",
		"category": "supplies",
		"description": "Test fixture.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Apple.png",
	}


func _affixSupportErrors(decisions: Dictionary, poolEntries: Array, legendaryStats: Array) -> Array:
	var errors := []
	for entry in poolEntries:
		var statKey := str(entry[1])
		var decision = decisions.get(statKey, null)
		if !(decision is Dictionary):
			errors.append("pool affix '%s' rolls unknown stat '%s'" % [entry[0], statKey])
		elif !bool(decision.get("generation", false)):
			errors.append("pool affix '%s' rolls excluded stat '%s'" % [entry[0], statKey])
	for statKey in legendaryStats:
		var decision = decisions.get(statKey, null)
		if !(decision is Dictionary):
			errors.append("legendary stat '%s' has no registry decision" % statKey)
		elif !bool(decision.get("generation", false)):
			errors.append("legendary stat '%s' is excluded from generation" % statKey)
	return errors


## Authored `ai` profiles are validated — known archetypes, positive
## selection counts, positive action-family weights, and scripts that resolve to
## real AI data with known Moves and targets. Unprofiled actors stay legal.
func _testAiProfiles() -> void:
	print("\n--- AI profiles resolve ---")
	var moves := _collectData("res://Data/Shootout/Moves")
	var moveNames := {}
	for entry in moves.entries:
		moveNames[str(entry.data.get("name", ""))] = true
	var scriptNames := {}
	for fileName in _gdFiles("res://Data/Shootout/AI"):
		# The loader keys scripts by `data.name` (must match the file id), so the
		# profile check resolves the file's basename, not its full path.
		scriptNames[str(fileName).get_file().get_basename()] = true
	var actorNames := {}
	for folder in ACTOR_FOLDERS:
		for entry in _collectData(folder).entries:
			actorNames[str(entry.data.get("actorName", ""))] = true

	var actors := _collectActors()
	var profiled := 0
	for entry in actors.entries:
		var label := str(entry.data.get("actorName", entry.file))
		var aiBlock = entry.data.get("ai", null)
		if !(aiBlock is Dictionary):
			continue
		profiled += 1
		var errors := _aiProfileErrors(aiBlock, scriptNames, moveNames, actorNames)
		_check(errors.is_empty(), "actor '%s' has a valid AI profile: %s" % [label, errors])
	_check(profiled >= 1, "at least one authored AI profile is linted, got %d" % profiled)

	var broken := _aiProfileErrors(
		{
			"archetype": "assassin", "pickFromTop": 0,
			"weights": { "offense": -1.0, "flanking": 2.0 },
			"script": "Ghost Script",
		},
		{}, { "Real Move": true }, {})
	_check(broken.size() == 5, "a broken profile trips every profile rule: %s" % [broken])
	_check(_aiProfileErrors({ "archetype": "damage", "pickFromTop": 3, "weights": { "offense": 1.0, "support": 0.2, "defense": 0.5, "reposition": 0.5 } }, {}, { "Real Move": true }, {}).is_empty(), "a valid profile passes")

	print("\n--- Boss AI scripts (commit 21) ---")
	var items := _collectData("res://Data/Shootout/Items")
	var aiScripts := _collectData("res://Data/Shootout/AI")
	_check(!aiScripts.entries.is_empty(), "the boss AI folder ships authored scripts")
	for entry in aiScripts.entries:
		var scriptId := str(entry.file.get_basename())
		var scriptErrors := _aiScriptErrors(scriptId, entry.data, moveNames, items.names)
		_check(scriptErrors.is_empty(), "AI script '%s' has valid rules: %s" % [scriptId, scriptErrors])
	var brokenScript := _aiScriptErrors("WyattGarrett", {
		"name": "Wrong Name",
		"rules": [
			{ "when": { "hpBelow": 2.0 }, "act": { "type": "Teleport", "name": "Missing Move", "targetName": "everybody" } },
			{ "when": { "hpAbove": 0.5 }, "act": { "type": "Moves", "name": "Missing Move", "targetName": "self" } },
			{ "when": { "hpBelow": 0.4, "hpAbove": 0.6 }, "act": { "type": "Moves", "name": "Real Move", "targetName": "lowestHpEnemy" } },
		],
	}, { "Real Move": true }, { "Paregoric": true })
	_check(brokenScript.size() == 6, "a broken AI script trips every rule: %s" % [brokenScript])


## Pure per-profile checker so the lint can prove it rejects broken profiles.
func _aiProfileErrors(profile: Dictionary, scriptNames: Dictionary, moveNames: Dictionary, actorNames: Dictionary) -> Array:
	var errors := []
	var archetype = str(profile.get("archetype", "damage"))
	if !(archetype in ShootoutEnemyAIScript.ARCHETYPES):
		errors.append("unknown archetype '%s'" % archetype)
	if profile.has("pickFromTop"):
		var width = profile.get("pickFromTop", null)
		if typeof(width) != TYPE_INT or int(width) <= 0:
			errors.append("pickFromTop must be a positive integer")
	if profile.has("weights"):
		var weights = profile.get("weights", null)
		if !(weights is Dictionary):
			errors.append("weights must be a dictionary")
		else:
			for family in weights:
				if !(str(family) in ShootoutEnemyAIScript.ACTION_FAMILIES):
					errors.append("unknown action family '%s'" % str(family))
				elif typeof(weights[family]) not in [TYPE_INT, TYPE_FLOAT] or float(weights[family]) <= 0.0:
					errors.append("weight '%s' must be a positive number" % str(family))
	var scriptName = str(profile.get("script", ""))
	if scriptName != "":
		if !scriptNames.has(scriptName):
			errors.append("unknown AI script '%s'" % scriptName)
	return errors


## Pure per-script checker for boss priority data: the loader keys
## scripts by `data.name`, so that must match the file id the actor references;
## every rule must key off HP fractions and name a real Move/item and a known
## target selector.
func _aiScriptErrors(scriptId: String, data: Dictionary, moveNames: Dictionary, itemNames: Dictionary) -> Array:
	var errors := []
	if str(data.get("name", "")) != scriptId:
		errors.append("data.name must match the script id '%s'" % scriptId)
	var rules = data.get("rules", null)
	if !(rules is Array) or rules.is_empty():
		errors.append("rules must be a non-empty Array")
		return errors
	for index in rules.size():
		var rule = rules[index]
		if !(rule is Dictionary):
			errors.append("rule %d must be a Dictionary" % index)
			continue
		var when = rule.get("when", null)
		if !(when is Dictionary):
			errors.append("rule %d when must be a Dictionary" % index)
			continue
		for key in when:
			if !(str(key) in ["hpBelow", "hpAbove"]):
				errors.append("rule %d has unknown condition '%s'" % [index, key])
		for key in ["hpBelow", "hpAbove"]:
			if when.has(key):
				var value = when[key]
				if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or float(value) <= 0.0 or float(value) > 1.0:
					errors.append("rule %d %s must be a fraction above 0 and at most 1" % [index, key])
		if when.has("hpBelow") and when.has("hpAbove") and float(when.hpBelow) <= float(when.hpAbove):
			errors.append("rule %d hpBelow must be above hpAbove" % index)
		var act = rule.get("act", null)
		if !(act is Dictionary):
			errors.append("rule %d act must be a Dictionary" % index)
			continue
		var actType := str(act.get("type", ""))
		if !(actType in ["Moves", "Items"]):
			errors.append("rule %d act type '%s' is not scriptable" % [index, actType])
		var actName := str(act.get("name", ""))
		if actType == "Moves" and !moveNames.has(actName):
			errors.append("rule %d references unknown Move '%s'" % [index, actName])
		elif actType == "Items" and !itemNames.has(actName):
			errors.append("rule %d references unknown item '%s'" % [index, actName])
		var targetName := str(act.get("targetName", ""))
		if !(targetName in ["", "self", "lowestHpAlly", "lowestHpEnemy"]):
			errors.append("rule %d target '%s' is not a script target" % [index, targetName])
	return errors


## The animation registry is data, so the lint validates it like
## content — sheets must exist, states must be playable, and the idle
## selections must point at authored states.
func _testActorAnimationRegistry() -> void:
	print("\n--- Actor animation registry ---")
	var registry = ActorAnimationRegistryScript.new()
	var imageSizes := {}
	for actorId in registry.actors:
		var errors := _animationRegistryErrors(actorId, registry.getActor(actorId), registry, imageSizes)
		_check(errors.is_empty(), "actor '%s' has a valid animation registry entry: %s" % [actorId, errors])
	var brokenEntry := {
		"runtime": "cutscene",
		"states": {
			"Ghost": { "sheet": "res://missing_sheet.png", "normalMap": "res://missing_normal.png", "frames": 0, "step": 0.0 },
		},
		"defaultIdle": "Phantom",
		"idleByWeapon": { "revolver": "Phantom" },
	}
	var broken := _animationRegistryErrors("Broken", brokenEntry, registry)
	_check(broken.size() == 7, "a broken registry entry trips every rule: %s" % [broken])
	_check(_animationRegistryErrors("KipleyPistolero", registry.getActor("KipleyPistolero"), registry, imageSizes).is_empty(), "a valid registry actor passes")
	var walkerIdleSheet := "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdle.png"
	var oversliced := _animationRegistryErrors("Oversliced", {
		"defaultIdle": "Idle",
		"states": { "Idle": { "sheet": walkerIdleSheet, "frames": 9 } },
	}, registry)
	_check(oversliced.size() == 1 and str(oversliced[0]).contains("provides 8 frames"), "a declared frame count past the sheet's physical frames is rejected: %s" % [oversliced])
	var badFrameSize := _animationRegistryErrors("BadFrameSize", {
		"defaultIdle": "Idle",
		"states": { "Idle": { "sheet": walkerIdleSheet, "frames": 8, "frameSize": Vector2i(0, 40) } },
	}, registry)
	_check(badFrameSize.size() == 1 and str(badFrameSize[0]).contains("frameSize must be positive"), "a non-positive animation frame size is rejected: %s" % [badFrameSize])
	var badFrameSizeType := _animationRegistryErrors("BadFrameSizeType", {
		"defaultIdle": "Idle",
		"states": { "Idle": { "sheet": walkerIdleSheet, "frames": 8, "frameSize": Vector2(40, 40) } },
	}, registry)
	_check(badFrameSizeType.size() == 1 and str(badFrameSizeType[0]).contains("Vector2i"), "a non-Vector2i animation frame size is rejected: %s" % [badFrameSizeType])


## Pure per-actor checker so the lint can prove it rejects broken entries.
func _animationRegistryErrors(actorId: String, entry: Dictionary, registry, imageSizeCache := {}) -> Array:
	var errors := []
	if entry.is_empty():
		errors.append("actor '%s' is not in the registry" % actorId)
		return errors
	var runtime := str(entry.get("runtime", ""))
	if runtime != "" and runtime != "overworld":
		errors.append("unsupported runtime '%s'" % runtime)
	var states: Dictionary = entry.get("states", {})
	if states.is_empty():
		errors.append("actor '%s' has no states" % actorId)
	for stateName in states:
		var state: Dictionary = states[stateName]
		var sheetPath := str(state.get("sheet", ""))
		var sheetSize := Vector2i.ZERO
		if sheetPath == "" or !FileAccess.file_exists(sheetPath):
			errors.append("state '%s': missing sheet '%s'" % [stateName, sheetPath])
		else:
			sheetSize = _cachedImageSize(sheetPath, imageSizeCache)
			if sheetSize == Vector2i.ZERO:
				errors.append("state '%s': sheet '%s' is not a readable image" % [stateName, sheetPath])
		var normalPath := str(state.get("normalMap", ""))
		if normalPath != "":
			if !FileAccess.file_exists(normalPath):
				errors.append("state '%s': missing normalMap '%s'" % [stateName, normalPath])
			else:
				var normalSize := _cachedImageSize(normalPath, imageSizeCache)
				if normalSize == Vector2i.ZERO:
					errors.append("state '%s': normalMap '%s' is not a readable image" % [stateName, normalPath])
				elif sheetSize != Vector2i.ZERO and normalSize != sheetSize:
					errors.append("state '%s': normalMap size %s does not match sheet size %s" % [stateName, normalSize, sheetSize])
		var wholeSheet := bool(state.get("wholeSheet", false))
		var frameCount := int(state.get("frames", 0))
		if !wholeSheet:
			if frameCount <= 0:
				errors.append("state '%s': frames must be positive" % stateName)
			if runtime == "overworld":
				if frameCount > 0 and sheetSize != Vector2i.ZERO and sheetSize.x % frameCount != 0:
					errors.append("state '%s': sheet width %d is not divisible by the %d overworld frames" % [stateName, sheetSize.x, frameCount])
			else:
				var frameSizeValue = state.get("frameSize", registry.DEFAULT_FRAME_SIZE)
				if !(frameSizeValue is Vector2i):
					errors.append("state '%s': frameSize must be a Vector2i" % stateName)
				else:
					var frameSize := Vector2i(int(frameSizeValue.x), int(frameSizeValue.y))
					if frameSize.x <= 0 or frameSize.y <= 0:
						errors.append("state '%s': frameSize must be positive" % stateName)
					elif sheetSize != Vector2i.ZERO and frameCount > 0:
						if sheetSize.y != frameSize.y:
							errors.append("state '%s': sheet height %d does not match frame height %d" % [stateName, sheetSize.y, frameSize.y])
						elif sheetSize.x % frameSize.x != 0:
							errors.append("state '%s': sheet width %d is not divisible by frame width %d" % [stateName, sheetSize.x, frameSize.x])
						else:
							var physicalFrames := int(sheetSize.x / frameSize.x)
							if frameCount != physicalFrames:
								errors.append("state '%s': sheet '%s' provides %d frames of %dx%d, declared %d" % [stateName, sheetPath, physicalFrames, frameSize.x, frameSize.y, frameCount])
		var sequence = state.get("sequence", null)
		var playedCount := int(state.get("frames", 0))
		if sequence != null:
			if !(sequence is Array) or sequence.is_empty():
				errors.append("state '%s': sequence must be a non-empty Array of frame indices" % stateName)
			else:
				playedCount = sequence.size()
				for sequenceEntry in sequence:
					if int(sequenceEntry) < 0 or int(sequenceEntry) >= int(state.get("frames", 0)):
						errors.append("state '%s': sequence index %d is outside the sheet's %d frames" % [stateName, int(sequenceEntry), int(state.get("frames", 0))])
						break
		var step := float(state.get("step", registry.DEFAULT_STEP))
		if step <= 0.0:
			errors.append("state '%s': step must be positive" % stateName)
		var frameTimes = state.get("frameTimes", null)
		if frameTimes != null:
			if !(frameTimes is Array) or frameTimes.is_empty() or frameTimes.size() != playedCount:
				errors.append("state '%s': frameTimes must list exactly one duration per played frame (%d)" % [stateName, playedCount])
			else:
				for frameTime in frameTimes:
					if float(frameTime) <= 0.0:
						errors.append("state '%s': frameTimes entries must be positive" % stateName)
						break
	var defaultIdle := str(entry.get("defaultIdle", "Idle"))
	if !states.has(defaultIdle):
		errors.append("defaultIdle '%s' is not an authored state" % defaultIdle)
	if entry.has("idleByWeapon"):
		var idleByWeapon: Dictionary = entry.get("idleByWeapon", {})
		for weaponId in idleByWeapon:
			if !states.has(str(idleByWeapon[weaponId])):
				errors.append("idleByWeapon['%s'] is not an authored state" % str(weaponId))
	return errors


func _testCombatHitFrames() -> void:
	print("\n--- Combat hit-frame references ---")
	var registry = ActorAnimationRegistryScript.new()
	var actors := _collectActors()
	var frameHolder = FrameDataScript.new()
	var frameData = frameHolder.get("frameData") if ("frameData" in frameHolder) else null
	if frameHolder is Node:
		frameHolder.free()
	var productionErrors := _combatHitFrameErrors(actors, registry, frameData if frameData is Dictionary else {})
	_check(productionErrors.is_empty(), "every combat actor's weapon family has a reachable FrameData hit frame: %s" % [productionErrors])
	var pistolero := { "entries": [{ "file": "KipleyPistolero.gd", "data": { "actorName": "Pistolero", "weapon": { "weapon": "revolver" } } }] }
	_check(_combatHitFrameErrors(pistolero, registry, { "animationHits": { "revolver": 5 } }).is_empty(), "a valid combat hit-frame reference passes")
	_check(_combatHitFrameErrors(pistolero, registry, { "animationHits": { "revolver": 11 } }).size() == 1, "a hit frame outside the attack animation's played frames is rejected")
	_check(_combatHitFrameErrors(pistolero, registry, { "animationHits": { "rifle": 5 } }).size() == 1, "an actor weapon family missing from FrameData is rejected")
	_check(_combatHitFrameErrors(pistolero, registry, { "animationHits": { "revolver": "five" } }).size() == 1, "a non-integer hit frame is rejected")
	var brokenHits := _combatHitFrameErrors({ "entries": [] }, registry, { "animationHits": { "laser": -1 } })
	_check(brokenHits.size() == 2, "unknown weapon families and negative hit frames are rejected: %s" % [brokenHits])
	var walkerRifle := { "entries": [{ "file": "WalkerLangley.gd", "data": { "actorName": "Walker Langley", "weapon": { "weapon": "rifle" } } }] }
	_check(_combatHitFrameErrors(walkerRifle, registry, { "animationHits": { "rifle": 9 } }).is_empty(), "hit frames index the played sequence frames")
	_check(_combatHitFrameErrors(walkerRifle, registry, { "animationHits": { "rifle": 10 } }).size() == 1, "a hit frame past a sequenced animation's played frames is rejected")
	var unregistered := { "entries": [{ "file": "Ghost.gd", "data": { "actorName": "Ghost Walker", "weapon": { "weapon": "revolver" } } }] }
	_check(_combatHitFrameErrors(unregistered, registry, { "animationHits": { "revolver": 5 } }).size() == 1, "an actor without a registry animation entry is rejected")


func _combatHitFrameErrors(actors: Dictionary, registry, frameData: Dictionary) -> Array:
	var errors := []
	var hitsValue = frameData.get("animationHits", null)
	if !(hitsValue is Dictionary):
		return ["FrameData.animationHits must be a Dictionary"]
	var hits: Dictionary = hitsValue
	var knownFamilies: Array = WeaponDataScript.FAMILY_FALLBACK_MAGAZINES.keys()
	for weaponFamily in hits:
		var family := str(weaponFamily)
		if !knownFamilies.has(family):
			errors.append("FrameData hit references unknown weapon family '%s'" % family)
		var hitValue = hits[weaponFamily]
		if typeof(hitValue) != TYPE_INT:
			errors.append("FrameData hit for '%s' must be an integer" % family)
		elif int(hitValue) < 0:
			errors.append("FrameData hit for '%s' must not be negative" % family)
	var entriesValue = actors.get("entries", [])
	if !(entriesValue is Array):
		return errors + ["actor records must be an Array"]
	for entryValue in entriesValue:
		if !(entryValue is Dictionary):
			continue
		var entry := entryValue as Dictionary
		var dataValue = entry.get("data", {})
		if !(dataValue is Dictionary):
			continue
		var data := dataValue as Dictionary
		var actorName := str(data.get("actorName", ""))
		var weaponValue = data.get("weapon", {})
		var weaponFamily := str((weaponValue as Dictionary).get("weapon", "")) if weaponValue is Dictionary else ""
		if weaponFamily == "":
			errors.append("actor '%s' has no weapon family" % actorName)
			continue
		if !hits.has(weaponFamily):
			errors.append("actor '%s' weapon family '%s' has no FrameData animation hit" % [actorName, weaponFamily])
			continue
		var hitValue = hits[weaponFamily]
		if typeof(hitValue) != TYPE_INT:
			continue
		var actorFile := str(entry.get("file", ""))
		var actorId := actorFile.get_basename() if actorFile != "" else _registryActorId(actorName)
		if !registry.hasActor(actorId):
			errors.append("actor '%s' has no animation registry entry" % actorName)
			continue
		var animationEntry: Dictionary = registry.getActor(actorId)
		var states: Dictionary = animationEntry.get("states", {})
		var attackStateName := _attackAnimationName(weaponFamily)
		if !states.has(attackStateName):
			errors.append("actor '%s' has no '%s' animation state for weapon family '%s'" % [actorName, attackStateName, weaponFamily])
			continue
		var playedCount := _playedFrameCount(states[attackStateName])
		var hit := int(hitValue)
		if hit < 0 or hit >= playedCount:
			errors.append("actor '%s' weapon family '%s' hit frame %d is outside '%s' (%d played frames)" % [actorName, weaponFamily, hit, attackStateName, playedCount])
	return errors


func _registryActorId(actorName: String) -> String:
	var id := str(actorName).capitalize().replace(" ", "")
	while id.length() > 0 and id.right(1).is_valid_int():
		id = id.left(id.length() - 1)
	return id


func _attackAnimationName(weaponFamily: String) -> String:
	if weaponFamily == "revolver":
		return "Shoot Revolver"
	if weaponFamily == "rifle":
		return "Shoot Rifle"
	return "Melee"


func _playedFrameCount(state: Dictionary) -> int:
	if bool(state.get("wholeSheet", false)):
		return 1
	var sequence = state.get("sequence", null)
	if sequence is Array and !(sequence as Array).is_empty():
		return (sequence as Array).size()
	return int(state.get("frames", 0))


func _testMusicTracks() -> void:
	print("\n--- Music and cutscene track assets ---")
	var availableTracks := {}
	_scanMusicTracks(MUSIC_ROOT, "", availableTracks)
	_check(availableTracks.has("Thematic/Adventure/Adventure1"), "the music asset scan finds the prologue track")
	var dataHolder = MusicDataScript.new()
	var musicData = dataHolder.get("data") if ("data" in dataHolder) else null
	if dataHolder is Node:
		dataHolder.free()
	_check(musicData is Dictionary, "MusicData exposes its authored decision Dictionary")
	var musicDataDictionary: Dictionary = musicData if musicData is Dictionary else {}
	for tableKey in MUSIC_LIST_KEYS + MUSIC_DICTIONARY_KEYS:
		_check(musicDataDictionary.has(tableKey), "MusicData keeps its authored '%s' table" % str(tableKey))
	var musicErrors := _musicDataErrors(musicDataDictionary, availableTracks)
	_check(musicErrors.is_empty(), "every MusicData playlist resolves to an authored OGG track: %s" % [musicErrors])
	var cutsceneFiles := _gdFiles(CUTSCENE_ROOT)
	var cutsceneMusicErrors := []
	for path in cutsceneFiles:
		cutsceneMusicErrors.append_array(_cutsceneMusicErrors(path, _loadCutsceneData(path), availableTracks))
	_check(cutsceneMusicErrors.is_empty(), "every cutscene music field and music shot resolves to an authored OGG track: %s" % [cutsceneMusicErrors])
	var prologueValues := 0
	for locationName in PROLOGUE_LOCATIONS:
		var locationTracks = musicDataDictionary.get("location_tracks", {}).get(locationName, null)
		_check(_trackSelectionErrors("prologue Location '%s'" % locationName, locationTracks, availableTracks).is_empty(), "prologue Location '%s' keeps an authored music mapping" % locationName)
		var cutsceneName := str((PROLOGUE_LOCATIONS[locationName] as Dictionary).get("cutscene", ""))
		var path := "%s/Pistoleros Regroup/%s.gd" % [CUTSCENE_ROOT, cutsceneName.capitalize().replace(" ", "")]
		var cutsceneData = _loadCutsceneData(path)
		var musicValue = cutsceneData.get("music", null) if cutsceneData is Dictionary else null
		var fieldValid: bool = typeof(musicValue) == TYPE_STRING and str(musicValue) != "" and availableTracks.has(str(musicValue))
		_check(fieldValid, "prologue cutscene '%s' keeps a playable music field" % cutsceneName)
		if fieldValid:
			prologueValues += 1
	_check(prologueValues == PROLOGUE_LOCATIONS.size(), "all five prologue cutscenes author their shared music field")
	var encounters := _collectData("res://Data/Shootout/Encounters")
	var encounterMusicErrors := []
	for entry in encounters.entries:
		if entry.data.has("music"):
			encounterMusicErrors.append_array(_singleTrackErrors("encounter '%s' music" % str(entry.data.get("name", entry.file)), entry.data.get("music"), availableTracks))
	_check(encounterMusicErrors.is_empty(), "every encounter music override resolves to an authored OGG track: %s" % [encounterMusicErrors])
	var eventPaths := [GENERIC_EVENT_FILE]
	var eventsScript = load("res://Globals/OverworldEvents.gd")
	var zoneFiles: Dictionary = eventsScript.ZONE_EVENT_FILES if eventsScript != null else {}
	for zoneId in zoneFiles:
		eventPaths.append(str(zoneFiles[zoneId]))
	var eventMusicErrors := []
	for path in eventPaths:
		var events := _loadEvents(path)
		for eventId in events:
			var eventValue = events[eventId]
			if !(eventValue is Dictionary):
				continue
			var stepsValue = (eventValue as Dictionary).get("steps", null)
			if !(stepsValue is Dictionary):
				continue
			for stepIdValue in stepsValue:
				var stepValue = (stepsValue as Dictionary)[stepIdValue]
				if stepValue is Dictionary and (stepValue as Dictionary).has("music"):
					eventMusicErrors.append_array(_singleTrackErrors("%s event '%s' step '%s' music" % [path.get_file(), eventId, str(stepIdValue)], (stepValue as Dictionary).get("music"), availableTracks))
	_check(eventMusicErrors.is_empty(), "every event music override resolves to an authored OGG track: %s" % [eventMusicErrors])
	var brokenMusic := _musicDataErrors({
		"zone_tracks": { "kipley_wilds": ["Missing/ZoneTrack"] },
		"location_tracks": { "Finch Pond": [] },
		"menu_tracks": [123],
		"shop_tracks": ["Missing/ShopTrack"],
	}, availableTracks)
	_check(brokenMusic.size() == 4, "broken MusicData fixtures trip missing, empty, wrong-type and unresolved playlist rules: %s" % [brokenMusic])
	var brokenCutscene := _cutsceneMusicErrors("Broken.gd", {
		"music": "Missing/Theme",
		"shots": [
			{ "object": "music", "data": { "name": "Missing/ShotTrack" } },
			{ "object": "music", "data": { "name": "" } },
			{ "object": "music", "data": { "name": 42 } },
		],
	}, availableTracks)
	_check(brokenCutscene.size() == 3, "broken cutscene music fixtures trip unresolved fields, unresolved shots and non-string names: %s" % [brokenCutscene])


func _musicDataErrors(musicData: Dictionary, availableTracks: Dictionary) -> Array:
	var errors := []
	for key in MUSIC_LIST_KEYS:
		if musicData.has(key):
			errors.append_array(_trackSelectionErrors(str(key), musicData[key], availableTracks))
	for key in MUSIC_DICTIONARY_KEYS:
		if !musicData.has(key):
			continue
		var tableValue = musicData[key]
		if !(tableValue is Dictionary) or (tableValue as Dictionary).is_empty():
			errors.append("MusicData '%s' must be a non-empty Dictionary" % str(key))
			continue
		var table: Dictionary = tableValue
		for entryKey in table:
			errors.append_array(_trackSelectionErrors("%s['%s']" % [str(key), str(entryKey)], table[entryKey], availableTracks))
	return errors


func _trackSelectionErrors(label: String, selection, availableTracks: Dictionary) -> Array:
	if selection is Array:
		if (selection as Array).is_empty():
			return ["%s must not be an empty playlist" % label]
		var errors := []
		for index in (selection as Array).size():
			errors.append_array(_singleTrackErrors("%s[%d]" % [label, index], (selection as Array)[index], availableTracks))
		return errors
	if typeof(selection) == TYPE_STRING:
		return _singleTrackErrors(label, selection, availableTracks)
	return ["%s must be a track id String or an Array of track ids" % label]


func _singleTrackErrors(label: String, value, availableTracks: Dictionary) -> Array:
	if typeof(value) != TYPE_STRING:
		return ["%s must be a track id String" % label]
	var trackId := str(value)
	if trackId.is_empty():
		return ["%s must not be empty" % label]
	if !availableTracks.has(trackId):
		return ["%s references missing track '%s'" % [label, trackId]]
	return []


func _cutsceneMusicErrors(path: String, data, availableTracks: Dictionary) -> Array:
	var errors := []
	if !(data is Dictionary):
		return errors
	var dataDictionary: Dictionary = data
	if dataDictionary.has("music"):
		errors.append_array(_singleTrackErrors("%s music field" % str(path).get_file(), dataDictionary.get("music"), availableTracks))
	var shots = dataDictionary.get("shots", [])
	if !(shots is Array):
		return errors
	for index in (shots as Array).size():
		var shotValue = (shots as Array)[index]
		if !(shotValue is Dictionary):
			continue
		var shot: Dictionary = shotValue
		if str(shot.get("object", "")) != "music":
			continue
		var payloadValue = shot.get("data", null)
		if !(payloadValue is Dictionary):
			continue
		var nameValue = (payloadValue as Dictionary).get("name", null)
		if typeof(nameValue) != TYPE_STRING:
			errors.append("%s shot %d (music) name must be a String" % [str(path).get_file(), index])
		elif str(nameValue) != "" and !availableTracks.has(str(nameValue)):
			errors.append("%s shot %d (music) references missing track '%s'" % [str(path).get_file(), index, str(nameValue)])
	return errors


func _scanMusicTracks(folderPath: String, prefix: String, result: Dictionary) -> void:
	if !DirAccess.dir_exists_absolute(folderPath):
		return
	for fileName in DirAccess.get_files_at(folderPath):
		if fileName.ends_with(".ogg"):
			result[prefix + fileName.get_basename()] = folderPath + "/" + fileName
	for dirName in DirAccess.get_directories_at(folderPath):
		_scanMusicTracks(folderPath + "/" + dirName, prefix + dirName + "/", result)


func _imageSize(path: String) -> Vector2i:
	if path == "" or !FileAccess.file_exists(path):
		return Vector2i.ZERO
	var image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null:
		return Vector2i.ZERO
	return image.get_size()


func _cachedImageSize(path: String, cache: Dictionary) -> Vector2i:
	if !cache.has(path):
		cache[path] = _imageSize(path)
	return cache[path]


func _testMoveGrants() -> void:
	print("\n--- Move grants resolve ---")
	var moves := _collectData("res://Data/Shootout/Moves")
	var movesData := _movesDataFor(moves.entries)
	var classes := _collectData("res://Data/Shootout/Classes")
	for entry in classes.entries:
		var errors := _classGrantErrors(entry.data, moves.names)
		_check(errors.is_empty(), "class '%s' has canonical unique Move grants: %s" % [entry.data.get("name", entry.file), errors])

	print("\n--- Phase C: every class ability line is executable ---")
	var executableGrants := {
		"Line Rider": ["Lasso Yank"],
		"Bottle Courage Bulldozer": ["Shoulder Charge"],
		"Gunslinger": ["Fan the Hammer", "Grazing Shot", "Dead Eye", "Shake It Off"],
	}
	for entry in classes.entries:
		var backlogClass := str(entry.data.get("name", entry.file))
		var backlog = entry.data.get("futureAbilities", [])
		_check(backlog is Array and (backlog as Array).is_empty(), "class '%s' has no remaining futureAbilities prose: %s" % [backlogClass, backlog])
	for grantedClassName in executableGrants:
		var classRecord := _recordNamed(classes.entries, grantedClassName)
		_check(!classRecord.is_empty(), "class '%s' is authored" % grantedClassName)
		if classRecord.is_empty():
			continue
		var classMoves = classRecord.data.get("moves", [])
		for moveId in executableGrants[grantedClassName]:
			_check(classMoves is Array and (classMoves as Array).has(moveId), "class '%s' grants its executable Move '%s', got %s" % [grantedClassName, moveId, classMoves])

	var weaponData = WeaponDataScript.new()
	for family in weaponData.weaponFamilies:
		for baseValue in weaponData.weaponFamilies[family]:
			if !(baseValue is Dictionary) or !baseValue.has("grantedMoves"):
				continue
			var errors := _grantErrors(str(baseValue.get("id", "?")), baseValue.get("grantedMoves", null), moves.names)
			_check(errors.is_empty(), "weapon '%s' grants authored Moves: %s" % [baseValue.get("id", "?"), errors])

	var equipmentData = EquipmentDataScript.new()
	for slot in equipmentData.genericBases:
		var base = equipmentData.genericBases[slot]
		if base is Dictionary and base.has("grantedMoves"):
			var errors := _grantErrors(str(base.get("id", slot)), base.get("grantedMoves", null), moves.names)
			_check(errors.is_empty(), "equipment '%s' grants authored Moves: %s" % [base.get("id", slot), errors])
	for zoneId in equipmentData.zones:
		for itemValue in equipmentData.zones[zoneId].get("items", []):
			if itemValue is Dictionary and itemValue.has("grantedMoves"):
				var errors := _grantErrors(str(itemValue.get("id", "?")), itemValue.get("grantedMoves", null), moves.names)
				_check(errors.is_empty(), "equipment '%s' grants authored Moves: %s" % [itemValue.get("id", "?"), errors])

	var actors := _collectActors()
	for entry in actors.entries:
		var actorLabel := str(entry.data.get("actorName", entry.file))
		var classRecord := _recordNamed(classes.entries, str(entry.data.get("characterClass", "")))
		var classData: Dictionary = classRecord.get("data", {}) if !classRecord.is_empty() else {}
		var resolved: Array = CombatLoadoutProjectorScript.resolvedDirectMoves(entry.data, classData)
		_check(CombatLoadoutProjectorScript.hasOffensiveMove(resolved, movesData), "combat actor '%s' keeps a legal offensive Move after grants (resolved %s)" % [actorLabel, resolved])


## Every shipped Move must have a real production consumer (class, actor or
## equipment grant); Claw is the declared exception until animal actors exist.
func _testMoveConsumers() -> void:
	print("\n--- Every shipped Move has a production consumer ---")
	var moves := _collectData("res://Data/Shootout/Moves")
	var referenced := {}
	var classes := _collectData("res://Data/Shootout/Classes")
	for entry in classes.entries:
		for moveName in entry.data.get("moves", []):
			referenced[str(moveName)] = true
	var actors := _collectActors()
	for entry in actors.entries:
		for field in ["moves", "innateMoves"]:
			var moveList = entry.data.get(field, [])
			if moveList is Array:
				for moveName in moveList:
					referenced[str(moveName)] = true
	var weaponData = WeaponDataScript.new()
	for family in weaponData.weaponFamilies:
		for base in weaponData.weaponFamilies[family]:
			if base is Dictionary:
				for moveName in base.get("grantedMoves", []):
					referenced[str(moveName)] = true
	var equipmentData = EquipmentDataScript.new()
	for slot in equipmentData.genericBases:
		var generic = equipmentData.genericBases[slot]
		if generic is Dictionary:
			for moveName in generic.get("grantedMoves", []):
				referenced[str(moveName)] = true
	for zoneId in equipmentData.zones:
		for itemValue in equipmentData.zones[zoneId].get("items", []):
			if itemValue is Dictionary:
				for moveName in itemValue.get("grantedMoves", []):
					referenced[str(moveName)] = true
	for moveName in moves.names:
		if str(moveName) in ANIMAL_ONLY_MOVES:
			_check(!referenced.has(str(moveName)), "animal-only Move '%s' has no production class/actor/equipment consumer" % str(moveName))
			continue
		_check(referenced.has(str(moveName)), "Move '%s' has a production class/actor/equipment consumer" % str(moveName))


func _testWeaponData() -> void:
	print("\n--- Weapon bases own their stats, Magazine and ranges ---")
	var weaponData = WeaponDataScript.new()
	var affixData = AffixDataScript.new()
	for family in weaponData.weaponFamilies:
		for baseValue in weaponData.weaponFamilies[family]:
			var label := str((baseValue as Dictionary).get("id", "?")) if baseValue is Dictionary else "?"
			var errors := _weaponBaseErrors("weapon '%s'" % label, baseValue, affixData.stats)
			_check(errors.is_empty(), "weapon '%s' (%s) has complete per-weapon stats: %s" % [label, str(family), errors])
			if !(baseValue is Dictionary):
				continue
			var weaponId := str(baseValue.get("id", ""))
			_check(weaponData.magazines.has(weaponId) and weaponData.magazines[weaponId] == baseValue.get("magazine", []), "weapon '%s' contributes its own Magazine to the lookup map" % weaponId)
			_check(weaponData.ranges.has(weaponId) and weaponData.ranges[weaponId] == baseValue.get("ranges", {}), "weapon '%s' contributes its own ranges to the lookup map" % weaponId)
	_check(weaponData.magazines.has("revolver") and weaponData.ranges.has("revolver"), "family fallbacks remain available for legacy/synthetic weapon ids")
	var lassoBase := weaponData.getWeaponBase("cowboy_lasso")
	_check(lassoBase.get("sprites", []) == ["res://Assets/Weapons/CowboyLasso.png"], "Cowboy Lasso uses its own CowboyLasso sprite")
	var itemCatalog = ItemCatalogScript.new()
	for thrownId in ["nettle_pouch", "gunpowder_stick", "liquid_skull_bottle", "shrapnel_kaboom"]:
		var thrownSprite := str(itemCatalog.getDefinition(thrownId).get("sprite", ""))
		_check(thrownSprite != "" and ResourceLoader.exists(thrownSprite), "thrown item '%s' shows its sprite in stores/inventory: '%s'" % [thrownId, thrownSprite])

	var actors := _collectActors()
	for entry in actors.entries:
		var actorLabel := str(entry.data.get("actorName", entry.file))
		var actorWeapon = entry.data.get("weapon", {})
		if !(actorWeapon is Dictionary):
			continue
		var weaponId := str(actorWeapon.get("definitionId", ""))
		var family := str(actorWeapon.get("weapon", ""))
		var baseValue := weaponData.getWeaponBase(weaponId)
		_check(!baseValue.is_empty(), "actor '%s' weapon base '%s' resolves in WeaponData" % [actorLabel, weaponId])
		var familyBases = weaponData.weaponFamilies.get(family, null)
		var belongs := false
		if familyBases is Array:
			for candidate in familyBases:
				if candidate is Dictionary and str(candidate.get("id", "")) == weaponId:
					belongs = true
					break
		_check(belongs, "actor '%s' weapon base '%s' belongs to family '%s'" % [actorLabel, weaponId, family])


## Pure class-grant checker: unknown/duplicate/legacy prose grants.
func _weaponBaseErrors(label: String, base, affixStats: Dictionary) -> Array:
	var errors := []
	if !(base is Dictionary):
		return ["%s must be a Dictionary" % label]
	if str(base.get("id", "")) == "":
		errors.append("%s is missing its id" % label)
	if str(base.get("name", "")) == "":
		errors.append("%s is missing its name" % label)
	var sprites = base.get("sprites", null)
	if !(sprites is Array) or (sprites as Array).is_empty():
		errors.append("%s needs at least one sprite" % label)
	else:
		for spritePath in sprites:
			if typeof(spritePath) != TYPE_STRING or !ResourceLoader.exists(str(spritePath)):
				errors.append("%s sprite '%s' does not exist" % [label, str(spritePath)])
	var baseStats = base.get("baseStats", null)
	if !(baseStats is Dictionary) or !(baseStats as Dictionary).has("damage"):
		errors.append("%s needs a baseStats.damage range" % label)
	else:
		for statKey in baseStats:
			var key := str(statKey)
			if key != "damage" and !affixStats.has(key):
				errors.append("%s base stat '%s' is not a known affix stat" % [label, key])
			errors.append_array(_weaponStatRangeErrors("%s base stat '%s'" % [label, key], baseStats[statKey]))
	var magazine = base.get("magazine", null)
	if !(magazine is Array) or int((magazine as Array).size()) < MIN_WEAPON_MAGAZINE_LENGTH or int((magazine as Array).size()) > MAX_WEAPON_MAGAZINE_LENGTH:
		errors.append("%s needs a Magazine Array of %d-%d entries" % [label, MIN_WEAPON_MAGAZINE_LENGTH, MAX_WEAPON_MAGAZINE_LENGTH])
	else:
		for entry in magazine:
			if typeof(entry) == TYPE_INT or typeof(entry) == TYPE_FLOAT:
				if int(entry) < -3 or int(entry) > 3:
					errors.append("%s Magazine entry '%s' is outside -3..3" % [label, str(entry)])
			elif typeof(entry) == TYPE_STRING:
				if !(str(entry) in WEAPON_SPECIAL_CHAMBERS):
					errors.append("%s Magazine special chamber '%s' is unknown" % [label, str(entry)])
			else:
				errors.append("%s Magazine entry '%s' must be an int or a special chamber" % [label, str(entry)])
	var ranges = base.get("ranges", null)
	if !(ranges is Dictionary):
		errors.append("%s needs a ranges Dictionary" % label)
	else:
		errors.append_array(_weaponRangeListErrors("%s ranges.actorUser" % label, ranges.get("actorUser", null)))
		var targets = ranges.get("targets", null)
		if targets is Dictionary:
			errors.append_array(_weaponRangeListErrors("%s ranges.targets.columns" % label, targets.get("columns", null)))
		else:
			errors.append_array(_weaponRangeListErrors("%s ranges.targets" % label, targets))
	return errors


func _weaponStatRangeErrors(label: String, rangeValue) -> Array:
	if !(rangeValue is Dictionary):
		return ["%s range must be a Dictionary" % label]
	var bounds = rangeValue
	if bounds.has("min") or bounds.has("max"):
		if typeof(bounds.get("min", null)) != TYPE_INT or typeof(bounds.get("max", null)) != TYPE_INT:
			return ["%s range min/max must be integers" % label]
		if int(bounds["min"]) < 0 or int(bounds["max"]) < int(bounds["min"]):
			return ["%s range must satisfy 0 <= min <= max" % label]
		return []
	if bounds.is_empty():
		return ["%s range is empty" % label]
	var errors := []
	for rarityKey in bounds:
		errors.append_array(_weaponStatRangeErrors("%s.%s" % [label, str(rarityKey)], bounds[rarityKey]))
	return errors


func _weaponRangeListErrors(label: String, values) -> Array:
	if !(values is Array) or (values as Array).is_empty():
		return ["%s must be a non-empty Array" % label]
	var errors := []
	for value in values:
		if typeof(value) != TYPE_INT or int(value) < 1 or int(value) > 4:
			errors.append("%s entry '%s' must be a column in 1..4" % [label, str(value)])
	return errors


func _classGrantErrors(classData: Dictionary, moveNames: Dictionary) -> Array:
	var errors := _grantErrors(str(classData.get("name", "")), classData.get("moves", []), moveNames)
	if classData.has("abilities"):
		errors.append("legacy 'abilities' prose must move to 'futureAbilities'")
	return errors


## Pure grant checker: a grant list must be an array of unique authored Move ids.
func _grantErrors(label: String, grants, moveNames: Dictionary) -> Array:
	if !(grants is Array):
		return ["%s grant list must be an Array" % label]
	var errors := []
	var seen := {}
	for grantValue in grants:
		var grantId := str(grantValue)
		if grantId == "" or !moveNames.has(grantId):
			errors.append("%s grants unknown Move '%s'" % [label, grantId])
			continue
		if seen.has(grantId):
			errors.append("%s grants Move '%s' twice" % [label, grantId])
		seen[grantId] = true
	return errors


func _movesDataFor(records: Array) -> Dictionary:
	var data := {}
	for record in records:
		data[str(record.data.get("name", ""))] = record.data
	return data


func _recordNamed(records: Array, dataName: String) -> Dictionary:
	if dataName == "":
		return {}
	for record in records:
		if str(record.data.get("name", "")) == dataName:
			return record
	return {}


## Validates every authored cutscene schema and gameplay reference, then scene
## wiring for the playable prologue. Future arcs keep schema checks but are not
## forced to ship placeholder setting scenes or assets.
## Every catalog quest needs a milestone data file whose entries pass the
## debug-state validator (Docs/System Design/Iterative/Debug Quest State.md).
func _testQuestMilestones() -> void:
	print("\n--- Debug quest milestones cover every catalog quest ---")
	var catalog = load(QUEST_CATALOG_PATH)
	_check(catalog is QuestCatalog, "the production quest catalog loads for milestone lint")
	if !(catalog is QuestCatalog):
		return
	var milestoneRoot := "res://Data/Debug/QuestMilestones/"
	for definition in (catalog as QuestCatalog).definitions:
		if definition == null:
			continue
		var questId := str(definition.quest_id)
		var path := milestoneRoot + questId + ".gd"
		_check(ResourceLoader.exists(path), "quest '%s' has a milestone data file" % questId)
		if !ResourceLoader.exists(path):
			continue
		var script = load(path)
		if script == null:
			_check(false, "quest '%s' milestone file loads" % questId)
			continue
		var holder = script.new()
		var data = holder.get("data") if holder != null and ("data" in holder) else null
		_check(data is Dictionary and !(data as Dictionary).is_empty(), "quest '%s' milestone file exposes a non-empty data Dictionary" % questId)
		if data is Dictionary:
			_validateQuestMilestoneData(questId, definition, data as Dictionary)
		if holder is Node:
			holder.free()


func _validateQuestMilestoneData(questId: String, definition, data: Dictionary) -> void:
	_check(str(data.get("quest_id", "")) == questId, "quest '%s' milestone data declares its own quest_id" % questId)
	var arc := str(data.get("cutscene_arc", "")).strip_edges()
	var milestones = data.get("milestones", [])
	_check(milestones is Array and !(milestones as Array).is_empty(), "quest '%s' milestone file authors milestones" % questId)
	if !(milestones is Array):
		return
	var seen := {}
	var objectiveIds := []
	for objective in definition.objectives:
		if objective != null:
			objectiveIds.append(str(objective.objective_id))
	for entryValue in milestones:
		if !(entryValue is Dictionary):
			_check(false, "quest '%s' has a non-Dictionary milestone" % questId)
			continue
		var entry: Dictionary = entryValue
		var milestoneId := str(entry.get("id", "")).strip_edges()
		_check(!milestoneId.is_empty() and !seen.has(milestoneId), "quest '%s' milestone id '%s' is non-empty and unique" % [questId, milestoneId])
		seen[milestoneId] = true
		_check(not str(entry.get("label", "")).strip_edges().is_empty(), "quest '%s' milestone '%s' has a label" % [questId, milestoneId])
		var completed = entry.get("completed_objectives", [])
		_check(completed is Array, "quest '%s' milestone '%s' completed_objectives is an Array" % [questId, milestoneId])
		if completed is Array:
			for objectiveIdValue in completed:
				_check(objectiveIds.has(str(objectiveIdValue)), "quest '%s' milestone '%s' references authored objective '%s'" % [questId, milestoneId, str(objectiveIdValue)])
		var cutscenes = entry.get("cutscenes", [])
		_check(cutscenes is Array, "quest '%s' milestone '%s' cutscenes is an Array" % [questId, milestoneId])
		if cutscenes is Array:
			var entryArc := str(entry.get("cutscene_arc", arc)).strip_edges()
			for cutsceneValue in cutscenes:
				var cutsceneName := str(cutsceneValue).strip_edges()
				var pascal := cutsceneName.capitalize().replace(" ", "")
				_check(!cutsceneName.is_empty() and entryArc != "" and ResourceLoader.exists("res://Data/Cutscenes/%s/%s.gd" % [entryArc, pascal]), "quest '%s' milestone '%s' cutscene '%s' exists under arc '%s'" % [questId, milestoneId, cutsceneName, entryArc])
		var commands = entry.get("commands", [])
		_check(commands is Array, "quest '%s' milestone '%s' commands is an Array" % [questId, milestoneId])
		if commands is Array:
			for commandValue in commands:
				if !(commandValue is Dictionary):
					_check(false, "quest '%s' milestone '%s' command must be a Dictionary" % [questId, milestoneId])
					continue
				var command: Dictionary = commandValue
				_check(QuestDebugCommandsScript.TYPES.has(str(command.get("type", ""))), "quest '%s' milestone '%s' command type '%s' is supported" % [questId, milestoneId, str(command.get("type", ""))])
				var commandCheck: Dictionary = QuestDebugCommandsScript.validate(str(command.get("type", "")), command, { "quest_id": questId, "completed_objectives": completed if completed is Array else [] })
				_check(bool(commandCheck.get("success", false)), "quest '%s' milestone '%s' command validates: %s" % [questId, milestoneId, commandCheck.get("errors", [])])
		var scene = entry.get("scene", null)
		if scene != null:
			_check(scene is Dictionary, "quest '%s' milestone '%s' scene is a Dictionary" % [questId, milestoneId])
			if scene is Dictionary:
				var sceneKey := str((scene as Dictionary).get("key", ""))
				_check(["pregenerated_location", "overworld"].has(sceneKey), "quest '%s' milestone '%s' scene key '%s' is supported" % [questId, milestoneId, sceneKey])
				if sceneKey == "pregenerated_location":
					_check(!str((scene as Dictionary).get("location", "")).strip_edges().is_empty(), "quest '%s' milestone '%s' location scene names a location" % [questId, milestoneId])
				elif sceneKey == "overworld":
					_check(typeof((scene as Dictionary).get("chunk", null)) == TYPE_VECTOR2I and typeof((scene as Dictionary).get("tile", null)) == TYPE_VECTOR2I, "quest '%s' milestone '%s' overworld scene carries chunk/tile" % [questId, milestoneId])


func _testNarrativeContent() -> void:
	print("\n--- Narrative content lint ---")
	var catalog = load(QUEST_CATALOG_PATH)
	_check(catalog is QuestCatalog, "the production quest catalog loads for narrative lint")
	_check(catalog is QuestCatalog and (catalog as QuestCatalog).validate().is_empty(), "the production quest catalog validates, including prerequisites")
	var quests := {}
	if catalog is QuestCatalog:
		for definition in catalog.definitions:
			if definition != null:
				quests[str(definition.quest_id)] = definition
	var party = PartyScript.new()
	var cutsceneFiles := _gdFiles(CUTSCENE_ROOT)
	_check(!cutsceneFiles.is_empty(), "authored cutscene files are discoverable")
	var brokenCutscenes := []
	for path in cutsceneFiles:
		var data = _loadCutsceneData(path)
		var errors := _narrativeCutsceneErrors(data, quests, party)
		if !errors.is_empty():
			brokenCutscenes.append("%s: %s" % [path.get_file(), ", ".join(errors)])
		if path.begins_with(PROLOGUE_ROOT + "/"):
			var prologueErrors := _prologueCutsceneErrors(data, path)
			if !prologueErrors.is_empty():
				brokenCutscenes.append("%s prologue: %s" % [path.get_file(), ", ".join(prologueErrors)])
	_check(brokenCutscenes.is_empty(), "cutscene schemas and gameplay references resolve: %s" % [brokenCutscenes])

	var mapData = load(MAP_MANIFEST_PATH)
	_check(mapData != null and mapData is OverworldMapData, "the generated map manifest loads for narrative lint")
	var mapErrors := _questMapTargetErrors(catalog, mapData)
	_check(mapErrors.is_empty(), "quest map targets resolve through the generated manifest: %s" % [mapErrors])

	var zoneCatalog = ZoneCatalogScript.new()
	var sceneErrors := []
	for locationName in PROLOGUE_LOCATIONS:
		var expected: Dictionary = PROLOGUE_LOCATIONS[locationName]
		sceneErrors.append_array(_prologueSceneErrors(
			str(locationName),
			str(expected.get("next", "")),
			str(expected.get("cutscene", "")),
			catalog,
			zoneCatalog))
	_check(sceneErrors.is_empty(), "the playable prologue scene chain is complete: %s" % [sceneErrors])

	var finalData = _loadCutsceneData("res://Data/Cutscenes/Pistoleros Regroup/LittlehillGrove.gd")
	var encounterErrors := _questEncounterErrors(catalog, zoneCatalog, finalData)
	_check(encounterErrors.is_empty(), "the prologue quest encounter resolves: %s" % [encounterErrors])

	var brokenObjective := _narrativeCutsceneErrors({
		"type": "cutscene",
		"shots": [{ "object": "quest", "data": { "action": "complete_objective", "quest_id": PROLOGUE_QUEST_ID, "objective_id": "missing_objective" } }],
	}, quests, party)
	_check(!brokenObjective.is_empty(), "a cutscene completing an unknown objective is rejected")
	var brokenRecruit := _narrativeCutsceneErrors({
		"type": "cutscene",
		"shots": [{ "object": "party", "data": { "action": "recruit", "member": "Missing Member" } }],
	}, quests, party)
	_check(!brokenRecruit.is_empty(), "a cutscene recruiting an unknown member is rejected")
	var brokenShot := _narrativeCutsceneErrors({
		"type": "cutscene",
		"shots": [{ "object": "", "data": {} }],
	}, quests, party)
	_check(!brokenShot.is_empty(), "a malformed cutscene shot is rejected")
	var brokenExit := _exitTargetErrors(
		{ "location": "Pine Meadows", "playerPosition": Vector2i.ZERO },
		"Unknown Cutscene",
		"Finch Pond",
		"Pine Meadows")
	_check(!brokenExit.is_empty(), "an impossible exit requirement is rejected")
	var brokenScene := _prologueSceneErrors("Missing Location", "Pine Meadows", "Finch Pond", catalog, zoneCatalog)
	_check(!brokenScene.is_empty(), "a missing prologue scene is rejected")
	party.free()


func _loadCutsceneData(path: String):
	var script = load(path)
	if script == null:
		return null
	var holder = script.new()
	var data = holder.get("data") if ("data" in holder) else null
	if holder is Node:
		holder.free()
	return data


func _narrativeCutsceneErrors(data, quests: Dictionary, party: Node) -> Array:
	var errors := []
	if !(data is Dictionary):
		return ["data is not a Dictionary"]
	if str((data as Dictionary).get("type", "")) != "cutscene":
		errors.append("data.type must be 'cutscene'")
	var shotsValue = (data as Dictionary).get("shots", null)
	if !(shotsValue is Array):
		return errors + ["shots must be an Array"]
	var completedObjectives := {}
	var actorNames := _cutsceneActorNames(data)
	for index in (shotsValue as Array).size():
		var shotValue = (shotsValue as Array)[index]
		if !(shotValue is Dictionary):
			errors.append("shot %d is not a Dictionary" % index)
			continue
		var shot := shotValue as Dictionary
		var objectType := str(shot.get("object", ""))
		if objectType.is_empty():
			errors.append("shot %d has no object type" % index)
			continue
		var payload = shot.get("data", null)
		if !(payload is Dictionary):
			errors.append("shot %d (%s) has no data Dictionary" % [index, objectType])
			continue
		var payloadDictionary := payload as Dictionary
		if objectType == "quest":
			errors.append_array(_questShotErrors(payloadDictionary, quests, completedObjectives, index))
		elif objectType == "party":
			errors.append_array(_partyShotErrors(payloadDictionary, party, index))
		elif objectType == "music":
			if typeof(payloadDictionary.get("name", null)) != TYPE_STRING:
				errors.append("shot %d (music) name must be a String" % index)
		elif objectType == "action":
			if str(payloadDictionary.get("description", "")).strip_edges().is_empty():
				errors.append("shot %d (action) needs a description" % index)
		elif objectType == "dialog":
			if str(payloadDictionary.get("text", "")).strip_edges().is_empty():
				errors.append("shot %d (dialog) needs text" % index)
		elif objectType == "wait":
			if !_isNumber(payloadDictionary.get("time", null)) or float(payloadDictionary.get("time", -1.0)) < 0.0:
				errors.append("shot %d (wait) needs a non-negative time" % index)
		elif objectType == "camera":
			if !_isVector(payloadDictionary.get("position", null)):
				errors.append("shot %d (camera) needs a Vector2 position" % index)
		elif objectType == "animation":
			errors.append_array(_animationShotErrors(payloadDictionary, actorNames, index))
		elif objectType == "particles":
			errors.append_array(_particlesShotErrors(payloadDictionary, actorNames, index))
		elif objectType == "move":
			errors.append_array(_moveShotErrors(payloadDictionary, actorNames, index))
		else:
			errors.append("shot %d has unknown object type '%s'" % [index, objectType])
	return errors


func _questShotErrors(data: Dictionary, quests: Dictionary, completed: Dictionary, index: int) -> Array:
	var errors := []
	var action := str(data.get("action", ""))
	var questId := str(data.get("quest_id", ""))
	if action != "start" and action != "complete_objective":
		errors.append("shot %d (quest) has unknown action '%s'" % [index, action])
		return errors
	if questId.is_empty():
		errors.append("shot %d (quest) has no quest_id" % index)
		return errors
	var definition: QuestDefinition = quests.get(questId, null)
	if definition == null:
		errors.append("shot %d (quest) references unknown quest '%s'" % [index, questId])
		return errors
	if action == "complete_objective":
		var objectiveId := str(data.get("objective_id", ""))
		if objectiveId.is_empty():
			errors.append("shot %d (quest) has no objective_id" % index)
		elif definition.objectiveIndex(objectiveId) < 0:
			errors.append("shot %d (quest) references unknown objective '%s:%s'" % [index, questId, objectiveId])
		elif completed.has(questId + ":" + objectiveId):
			errors.append("shot %d (quest) repeats objective '%s:%s'" % [index, questId, objectiveId])
		else:
			completed[questId + ":" + objectiveId] = true
	return errors


func _partyShotErrors(data: Dictionary, party: Node, index: int) -> Array:
	var errors := []
	var action := str(data.get("action", ""))
	var member := str(data.get("member", ""))
	if action != "recruit":
		errors.append("shot %d (party) has unknown action '%s'" % [index, action])
	if member.is_empty():
		errors.append("shot %d (party) has no member" % index)
	elif party == null or !party.call("isAuthoredMember", member):
		errors.append("shot %d (party) recruits unknown member '%s'" % [index, member])
	return errors


func _animationShotErrors(data: Dictionary, actorNames: Dictionary, index: int) -> Array:
	var errors := []
	if typeof(data.get("blocking", null)) != TYPE_BOOL:
		errors.append("shot %d (animation) blocking must be a Boolean" % index)
	var animations = data.get("animations", null)
	if !(animations is Array) or (animations as Array).is_empty():
		errors.append("shot %d (animation) needs a non-empty animations Array" % index)
		return errors
	for entryValue in animations:
		if !(entryValue is Dictionary):
			errors.append("shot %d (animation) entry is not a Dictionary" % index)
			continue
		var entry := entryValue as Dictionary
		var actor := str(entry.get("actor", ""))
		if actor.is_empty() or !actorNames.is_empty() and !actorNames.has(actor):
			errors.append("shot %d (animation) references unknown actor '%s'" % [index, actor])
		if str(entry.get("animation", "")).is_empty():
			errors.append("shot %d (animation) needs an animation name" % index)
	return errors


func _particlesShotErrors(data: Dictionary, actorNames: Dictionary, index: int) -> Array:
	var errors := []
	var source := str(data.get("source", ""))
	if source != "setting" and source != "actor":
		errors.append("shot %d (particles) source must be setting or actor" % index)
	if str(data.get("node", "")).is_empty():
		errors.append("shot %d (particles) needs a node" % index)
	if source == "actor":
		var actor := str(data.get("actor", ""))
		if actor.is_empty() or !actorNames.is_empty() and !actorNames.has(actor):
			errors.append("shot %d (particles) references unknown actor '%s'" % [index, actor])
	if data.has("blocking") and typeof(data.get("blocking", null)) != TYPE_BOOL:
		errors.append("shot %d (particles) blocking must be a Boolean" % index)
	return errors


func _moveShotErrors(data: Dictionary, actorNames: Dictionary, index: int) -> Array:
	var errors := []
	if data.has("blocking") and typeof(data.get("blocking", null)) != TYPE_BOOL:
		errors.append("shot %d (move) blocking must be a Boolean" % index)
	if !_isNumber(data.get("duration", null)) or float(data.get("duration", -1.0)) < 0.0:
		errors.append("shot %d (move) needs a non-negative duration" % index)
	var moves = data.get("moves", null)
	if !(moves is Array) or (moves as Array).is_empty():
		errors.append("shot %d (move) needs a non-empty moves Array" % index)
		return errors
	for entryValue in moves:
		if !(entryValue is Dictionary):
			errors.append("shot %d (move) entry is not a Dictionary" % index)
			continue
		var entry := entryValue as Dictionary
		var actor := str(entry.get("actor", ""))
		if actor.is_empty() or !actorNames.is_empty() and !actorNames.has(actor):
			errors.append("shot %d (move) references unknown actor '%s'" % [index, actor])
		if !_isVector(entry.get("position", null)):
			errors.append("shot %d (move) entry needs a Vector2 position" % index)
	return errors


func _cutsceneActorNames(data: Dictionary) -> Dictionary:
	var names := {}
	var actors = data.get("actors", [])
	if actors is Array:
		for actorValue in actors:
			if actorValue is Dictionary:
				var actorName := str((actorValue as Dictionary).get("name", ""))
				if !actorName.is_empty():
					names[actorName] = true
	return names


func _isNumber(value) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT]


func _isVector(value) -> bool:
	return value is Vector2 or value is Vector2i


func _prologueCutsceneErrors(data, path: String) -> Array:
	var errors := []
	if !(data is Dictionary):
		return ["data is not a Dictionary"]
	var settingValue = (data as Dictionary).get("setting", null)
	if !(settingValue is Dictionary):
		return ["prologue cutscene needs a setting Dictionary"]
	var setting := settingValue as Dictionary
	if str(setting.get("quest", "")) != "Pistoleros Regroup":
		errors.append("setting.quest must be Pistoleros Regroup")
	var locationName := str(setting.get("location", ""))
	if locationName.is_empty():
		errors.append("setting.location is empty")
	elif !ResourceLoader.exists(_prologueScenePath(locationName)):
		errors.append("setting scene '%s' is missing" % locationName)
	var nextValue = (data as Dictionary).get("nextLocation", null)
	if !(nextValue is Dictionary):
		errors.append("nextLocation must be a Dictionary")
	else:
		var next := nextValue as Dictionary
		var nextName := str(next.get("location", ""))
		if nextName.is_empty() or !ResourceLoader.exists(_prologueScenePath(nextName)):
			errors.append("nextLocation scene '%s' is missing" % nextName)
		if !_isVector(next.get("playerPosition", null)):
			errors.append("nextLocation needs a playerPosition")
	var actors = (data as Dictionary).get("actors", [])
	if !(actors is Array):
		errors.append("actors must be an Array")
	else:
		for actorValue in actors:
			if !(actorValue is Dictionary):
				errors.append("actor entry is not a Dictionary")
				continue
			var actor := actorValue as Dictionary
			if str(actor.get("name", "")).is_empty() or str(actor.get("type", "")).is_empty():
				errors.append("actor needs a name and type")
			if !_isVector(actor.get("position", null)):
				errors.append("actor '%s' needs a position" % str(actor.get("name", "")))
	if path.get_file() != "FinchPond.gd":
		return errors
	var scenePath := _prologueScenePath("Finch Pond")
	if !ResourceLoader.exists(scenePath):
		return errors + ["Finch Pond scene is missing"]
	var packed = load(scenePath)
	if packed is PackedScene:
		var instance = (packed as PackedScene).instantiate()
		var trigger = instance.get_node_or_null("Cutscenes/Finch Pond/Cutscene")
		if trigger == null or trigger.position != Vector2(275, 475):
			errors.append("Finch Pond trigger must sit at the New Game start position")
		instance.free()
	return errors


func _prologueScenePath(locationName: String) -> String:
	return "%s/%s/%s.tscn" % [PROLOGUE_ROOT, locationName, locationName.capitalize().replace(" ", "")]


func _prologueSceneErrors(locationName: String, nextName: String, cutsceneName: String, catalog, zoneCatalog) -> Array:
	var errors := []
	var path := _prologueScenePath(locationName)
	if !ResourceLoader.exists(path):
		return ["missing prologue scene '%s'" % locationName]
	var packed = load(path)
	if !(packed is PackedScene):
		return ["prologue scene '%s' is not a PackedScene" % locationName]
	var instance = (packed as PackedScene).instantiate()
	var exits := 0
	var previousName := str(PROLOGUE_LOCATIONS.get(locationName, {}).get("previous", ""))
	for node in instance.find_children("*", "Area2D", true, false):
		if !node.has_method("isUnlocked") or !(node.get("exitTo") is Dictionary):
			continue
		exits += 1
		if node.get_node_or_null("FloatingIcon") == null:
			errors.append("'%s' exit has no visible floating marker" % locationName)
		var exitErrors := _exitTargetErrors(node.get("exitTo"), str(node.get("requiresCutscene")), cutsceneName, nextName)
		if !exitErrors.is_empty() and !previousName.is_empty():
			var reverseErrors := _exitTargetErrors(node.get("exitTo"), str(node.get("requiresCutscene")), cutsceneName, previousName)
			if reverseErrors.is_empty():
				continue
		errors.append_array(exitErrors)
	if exits == 0:
		errors.append("'%s' has no authored exit" % locationName)
	var trigger = instance.get_node_or_null("Cutscenes/%s/Cutscene" % cutsceneName)
	if trigger == null:
		errors.append("'%s' has no '%s' cutscene trigger" % [locationName, cutsceneName])
	elif str(trigger.get("cutsceneName")) != cutsceneName:
		errors.append("'%s' cutscene trigger names '%s'" % [locationName, str(trigger.get("cutsceneName"))])
	if !nextName.is_empty() and !ResourceLoader.exists(_prologueScenePath(nextName)):
		errors.append("'%s' exits to missing scene '%s'" % [locationName, nextName])
	if locationName == "Littlehill Grove":
		var encounter = instance.get_node_or_null("Interaction/LittlehillApproach")
		if encounter == null:
			errors.append("Littlehill Grove has no LittlehillApproach trigger")
		else:
			errors.append_array(_questEncounterTriggerErrors(encounter, catalog, zoneCatalog))
	instance.free()
	return errors


func _exitTargetErrors(exitTo, requiresCutscene: String, currentCutscene: String, nextName: String) -> Array:
	var errors := []
	if requiresCutscene != currentCutscene:
		errors.append("exit requires '%s' instead of '%s'" % [requiresCutscene, currentCutscene])
	if !(exitTo is Dictionary):
		return errors + ["exitTo is not a Dictionary"]
	var target := exitTo as Dictionary
	if nextName.is_empty():
		if !bool(target.get("overworld", false)):
			errors.append("final exit is not an Overworld exit")
		if typeof(target.get("chunk", null)) != TYPE_VECTOR2I:
			errors.append("Overworld exit needs a Vector2i chunk")
		elif Vector2i(target.get("chunk")) != FINAL_OVERWORLD_CHUNK:
			errors.append("Overworld exit chunk is not #8#18")
		if typeof(target.get("tile", null)) != TYPE_VECTOR2I:
			errors.append("Overworld exit needs a Vector2i tile")
		elif Vector2i(target.get("tile")) != FINAL_OVERWORLD_TILE:
			errors.append("Overworld exit tile is not (27, 60)")
		return errors
	if bool(target.get("overworld", false)):
		errors.append("non-final exit is an Overworld exit")
	if str(target.get("location", "")) != nextName:
		errors.append("exit target is '%s' instead of '%s'" % [str(target.get("location", "")), nextName])
	if !_isVector(target.get("playerPosition", null)):
		errors.append("Location exit needs a playerPosition")
	return errors


func _questEncounterTriggerErrors(trigger: Node, catalog, zoneCatalog) -> Array:
	var errors := []
	var questId := str(trigger.get("questId"))
	var objectiveId := str(trigger.get("objectiveId"))
	var encounterPath := str(trigger.get("encounterPath"))
	var zoneId := str(trigger.get("zoneId"))
	if questId != PROLOGUE_QUEST_ID:
		errors.append("quest encounter uses unknown quest '%s'" % questId)
	if catalog == null or !(catalog is QuestCatalog):
		return errors + ["quest catalog is unavailable"]
	var definition: QuestDefinition = null
	for candidate in catalog.definitions:
		if candidate != null and candidate.quest_id == questId:
			definition = candidate
			break
	if definition == null:
		errors.append("quest encounter references unknown quest '%s'" % questId)
		return errors
	if definition.objectiveIndex(objectiveId) < 0:
		errors.append("quest encounter references unknown objective '%s'" % objectiveId)
	var finalData = _loadCutsceneData("res://Data/Cutscenes/Pistoleros Regroup/LittlehillGrove.gd")
	var finalObjective := _finalCompletionObjective(finalData)
	if finalObjective.is_empty():
		errors.append("the final cutscene has no completion objective")
	elif definition.objectiveIndex(objectiveId) != definition.objectiveIndex(finalObjective) - 1:
		errors.append("quest encounter objective '%s' is not immediately before '%s'" % [objectiveId, finalObjective])
	if encounterPath.is_empty() or !ResourceLoader.exists(encounterPath):
		errors.append("quest encounter path '%s' is missing" % encounterPath)
	elif !(_loadCutsceneData(encounterPath) is Dictionary):
		errors.append("quest encounter path '%s' has no data Dictionary" % encounterPath)
	if zoneId.is_empty() or zoneCatalog == null or !zoneCatalog.hasZone(zoneId):
		errors.append("quest encounter Zone '%s' is not canonical" % zoneId)
	return errors


func _questEncounterErrors(catalog, zoneCatalog, finalData) -> Array:
	var path := _prologueScenePath("Littlehill Grove")
	if !ResourceLoader.exists(path):
		return ["Littlehill Grove scene is missing"]
	var packed = load(path)
	if !(packed is PackedScene):
		return ["Littlehill Grove is not a PackedScene"]
	var instance = (packed as PackedScene).instantiate()
	var trigger = instance.get_node_or_null("Interaction/LittlehillApproach")
	var errors := ["Littlehill Grove has no LittlehillApproach trigger"] if trigger == null else _questEncounterTriggerErrors(trigger, catalog, zoneCatalog)
	instance.free()
	if finalData == null:
		errors.append("the final cutscene data is missing")
	return errors


func _finalCompletionObjective(data) -> String:
	if !(data is Dictionary):
		return ""
	var shots = (data as Dictionary).get("shots", [])
	if !(shots is Array):
		return ""
	var result := ""
	for shotValue in shots:
		if !(shotValue is Dictionary):
			continue
		var shot := shotValue as Dictionary
		var payload = shot.get("data", {})
		if str(shot.get("object", "")) == "quest" and payload is Dictionary and str((payload as Dictionary).get("action", "")) == "complete_objective":
			result = str((payload as Dictionary).get("objective_id", ""))
	return result


func _questMapTargetErrors(catalog, mapData) -> Array:
	var errors := []
	if !(catalog is QuestCatalog):
		return ["quest catalog is unavailable"]
	if mapData == null or !(mapData is OverworldMapData):
		return ["map manifest is unavailable"]
	for definition in catalog.definitions:
		if definition == null:
			continue
		for objective in definition.objectives:
			if objective == null or objective.map_target_id.is_empty():
				continue
			if mapData.resolveLocation(objective.map_target_id).is_empty():
				errors.append("objective '%s' map target '%s' is not in the manifest" % [objective.objective_id, objective.map_target_id])
	return errors


func _encounterPlayerModeErrors(data: Dictionary) -> Array:
	var errors := []
	var mode := str(data.get("playerTeamMode", ""))
	if !["party", "authored"].has(mode):
		errors.append("unknown playerTeamMode '%s'" % mode)
	var teamsValue = data.get("teams", {})
	var teams: Dictionary = teamsValue if teamsValue is Dictionary else {}
	if mode == "party" and teams.has("player team"):
		errors.append("Party encounter has a competing player team")
	elif mode == "authored" and !teams.has("player team"):
		errors.append("authored encounter has no player team")
	return errors


func _testLintHasTeeth() -> void:
	print("\n--- The lint rejects broken fixtures ---")
	var missingMode := _encounterPlayerModeErrors({ "teams": { "enemy team": {} } })
	_check(missingMode.size() == 1, "an encounter without a player-team mode is rejected: %s" % [missingMode])
	var competingTeam := _encounterPlayerModeErrors({ "playerTeamMode": "party", "teams": { "player team": {}, "enemy team": {} } })
	_check(competingTeam.size() == 1, "a Party encounter with a hardcoded player team is rejected: %s" % [competingTeam])
	var missingAuthored := _encounterPlayerModeErrors({ "playerTeamMode": "authored", "teams": { "enemy team": {} } })
	_check(missingAuthored.size() == 1, "an authored encounter without its player team is rejected: %s" % [missingAuthored])
	var validParty := _encounterPlayerModeErrors({ "playerTeamMode": "party", "teams": { "enemy team": {} } })
	_check(validParty.is_empty(), "a clean Party encounter passes the mode lint: %s" % [validParty])
	var duplicates := _duplicateNameErrors([
		{ "file": "A.gd", "data": { "name": "Same Name" } },
		{ "file": "B.gd", "data": { "name": "Same Name" } },
	])
	_check(duplicates.size() == 1, "duplicate data.name fixtures are rejected: %s" % [duplicates])

	var ungated := _rewardProducerOffenders("Broken.gd", "extends Node\nfunc grant():\n\tlootGenerator.generateLoot({})\n")
	_check(ungated == ["Broken.gd::grant"], "an ungated reward producer is rejected: %s" % [ungated])

	var gated := _rewardProducerOffenders("Gated.gd", "extends Node\nfunc grant():\n\tif !Locations.canGrantLoot():\n\t\treturn\n\tlootGenerator.generateLoot({})\n")
	_check(gated.is_empty(), "a Trail-gated reward producer passes: %s" % [gated])

	var definition := _rewardProducerOffenders("Producer.gd", "extends Node\nfunc generateLoot(_options):\n\treturn {}\n")
	_check(definition.is_empty(), "a reward producer definition is not mistaken for a caller: %s" % [definition])

	var badStat := _effectStatPathErrors({ "op": "apply_effect", "effect": "stat_modifier", "stat": "not_a_stat", "amount": 1 })
	_check(badStat.size() == 1, "an unknown effect stat path is rejected: %s" % [badStat])
	var percentStat := _effectStatPathErrors({ "op": "apply_effect", "effect": "stat_modifier", "stat": "damageTakenReduction", "amount": 10 })
	_check(percentStat.size() == 1, "a percent path is not a flat stat modifier: %s" % [percentStat])
	var validStat := _effectStatPathErrors({ "op": "apply_effect", "effect": "stat_modifier", "stat": "highTailin", "amount": 2 })
	_check(validStat.is_empty(), "a supported flat stat path passes: %s" % [validStat])
	var validRodeoStat := _effectStatPathErrors({ "op": "modify_stat", "stat": "mxHp", "amount": 2 })
	_check(validRodeoStat.is_empty(), "Rodeo modify_stat uses the shared modifier validator: %s" % [validRodeoStat])
	var badRodeoStat := _effectStatPathErrors({ "op": "modify_stat", "stat": "turnOrder", "amount": 2 })
	_check(badRodeoStat.size() == 1, "excluded Rodeo stat paths are rejected: %s" % [badRodeoStat])

	var badDisrupt := _disruptPositionErrors({ "op": "disrupt_position", "direction": "sideways", "amount": 0 })
	_check(badDisrupt.size() == 2, "an unknown disrupt direction and a non-positive amount are rejected: %s" % [badDisrupt])
	_check(_disruptPositionErrors({ "op": "disrupt_position", "direction": "backward", "amount": 1 }).is_empty(), "a valid disrupt effect passes")

	var knownMoves := { "Sharp Shot": "SharpShot.gd" }
	var classFixture := { "name": "Broken Class", "moves": ["Sharp Shot", "Missing Move", "Sharp Shot"], "abilities": ["legacy prose"] }
	var classErrors := _classGrantErrors(classFixture, knownMoves)
	_check(classErrors.size() == 3, "an unknown, a duplicate and a legacy prose class grant are rejected: %s" % [classErrors])
	var validClass := { "name": "Good Class", "moves": ["Sharp Shot"], "futureAbilities": ["legacy prose"] }
	_check(_classGrantErrors(validClass, knownMoves).is_empty(), "a canonical class grant with backlog prose passes: %s" % [_classGrantErrors(validClass, knownMoves)])
	var weaponErrors := _grantErrors("Broken Weapon", ["Missing Move"], knownMoves)
	_check(weaponErrors.size() == 1, "an unknown weapon grant is rejected: %s" % [weaponErrors])
	_check(_grantErrors("Broken Weapon", "Sharp Shot", knownMoves).size() == 1, "a non-array grant list is rejected: %s" % [_grantErrors("Broken Weapon", "Sharp Shot", knownMoves)])

	var validWeaponFixture := {"id": "valid_weapon", "name": "Valid Weapon", "sprites": ["res://Assets/Weapons/ColtPatersonRevolver.png"], "baseStats": { "damage": { "min": 2, "max": 3 } }, "magazine": [1, -1, 0], "ranges": { "actorUser": [1, 2, 3], "targets": [1, 2, 3, 4] }}
	var affixStats = AffixDataScript.new().stats
	_check(_weaponBaseErrors("Valid Weapon", validWeaponFixture, affixStats).is_empty(), "a complete weapon base passes: %s" % [_weaponBaseErrors("Valid Weapon", validWeaponFixture, affixStats)])
	var missingDamage := validWeaponFixture.duplicate(true)
	missingDamage["baseStats"] = {}
	_check(!_weaponBaseErrors("Missing Damage", missingDamage, affixStats).is_empty(), "a weapon base without a damage range is rejected")
	var badMagazine := validWeaponFixture.duplicate(true)
	badMagazine["magazine"] = [9]
	_check(!_weaponBaseErrors("Bad Magazine", badMagazine, affixStats).is_empty(), "a weapon base with an out-of-range short Magazine is rejected")
	var badRanges := validWeaponFixture.duplicate(true)
	badRanges["ranges"] = { "actorUser": [5], "targets": [1] }
	_check(!_weaponBaseErrors("Bad Ranges", badRanges, affixStats).is_empty(), "a weapon base with an invalid range column is rejected")
	var badBaseStat := validWeaponFixture.duplicate(true)
	badBaseStat["baseStats"] = { "damage": { "min": 2, "max": 3 }, "not_a_stat": { "min": 1, "max": 1 } }
	_check(!_weaponBaseErrors("Bad Base Stat", badBaseStat, affixStats).is_empty(), "a weapon base with an unknown base stat is rejected")

	var movesFixture := {
		"Sharp Shot": { "name": "Sharp Shot", "category": "attack_ability" },
		"Duck Down": { "name": "Duck Down", "category": "duck" },
	}
	var supportOnly := CombatLoadoutProjectorScript.resolvedDirectMoves({ "moves": ["Duck Down"] }, { "moves": ["Duck Down"] })
	_check(!CombatLoadoutProjectorScript.hasOffensiveMove(supportOnly, movesFixture), "a grant union without offense is rejected")
	var withClassGrant := CombatLoadoutProjectorScript.resolvedDirectMoves({ "moves": ["Duck Down"] }, { "moves": ["Sharp Shot"] })
	_check(CombatLoadoutProjectorScript.hasOffensiveMove(withClassGrant, movesFixture), "a class attack grant keeps the actor offensive")


func _testDuplicateNames() -> void:
	print("--- Duplicate data.name values fail closed ---")
	var total := 0
	for folder in CONTENT_FOLDERS:
		var collected := _collectData(folder)
		_check(collected.errors.is_empty(), "content folder '%s' has unique data.name values: %s" % [folder, collected.errors])
		_check(!collected.entries.is_empty(), "content folder '%s' ships content" % folder)
		total += collected.entries.size()
	_check(total > 0, "the content lint sees production data")


func _testReferenceIntegrity() -> void:
	print("\n--- Content references resolve ---")
	var moves := _collectData("res://Data/Shootout/Moves")
	var items := _collectData("res://Data/Shootout/Items")
	var lootTables := _collectData("res://Data/Shootout/LootTables")
	var classes := _collectData("res://Data/Shootout/Classes")
	var rodeos := _collectData("res://Data/Shootout/Rodeos")
	var encounters := _collectData("res://Data/Shootout/Encounters")
	var actors := _collectActors()

	var effectTypes := _knownEffectTypes()
	for entry in moves.entries:
		_validateEffectList("Move '%s'" % entry.data.get("name", entry.file), entry.data.get("effects", []), MOVE_EFFECT_OPS, effectTypes)
	for entry in items.entries:
		_validateEffectList("Item '%s'" % entry.data.get("name", entry.file), entry.data.get("effects", []), MOVE_EFFECT_OPS, effectTypes)
	for entry in classes.entries:
		var jammed = entry.data.get("jammed", {})
		if jammed is Dictionary:
			_validateEffectList("Class '%s' jammed" % entry.data.get("name", entry.file), jammed.get("effects", []), MOVE_EFFECT_OPS, effectTypes)
	for entry in rodeos.entries:
		_validateEffectList("Rodeo '%s'" % entry.data.get("name", entry.file), entry.data.get("effects", []), RODEO_EFFECT_OPS, effectTypes)
		if str(entry.data.get("trigger", "")) != "fight_start":
			for effect in entry.data.get("effects", []):
				if effect is Dictionary and str(effect.get("op", "")) == "modify_stat" and str(effect.get("stat", "")) == "mxHp":
					_check(false, "Rodeo '%s': mxHp modify_stat requires fight_start" % entry.data.get("name", entry.file))

	for entry in actors.entries:
		var actorLabel := str(entry.data.get("actorName", entry.file))
		for moveName in entry.data.get("moves", []):
			_check(moves.names.has(str(moveName)), "actor '%s' references authored Move '%s'" % [actorLabel, moveName])
		var className := str(entry.data.get("characterClass", ""))
		if className != "":
			_check(classes.names.has(className), "actor '%s' references authored class '%s'" % [actorLabel, className])
		for combatId in entry.data.get("items", []):
			_check(items.names.has(str(combatId)), "actor '%s' references authored combat item '%s'" % [actorLabel, combatId])

	var catalog = ItemCatalogScript.new()
	var catalogErrors: Array = catalog.validate()
	_check(catalogErrors.is_empty(), "the item catalog validates: %s" % [catalogErrors])
	for definitionId in catalog.definitions:
		var definition: Dictionary = catalog.definitions[definitionId]
		if str(definition.get("itemType", "")) == "consumable":
			_check(items.names.has(str(definition.get("combatId", ""))), "consumable '%s' resolves combat item '%s'" % [definitionId, definition.get("combatId", "")])

	var actorReferences := {}
	for entry in actors.entries:
		actorReferences[str(entry.data.get("actorName", ""))] = true
		actorReferences[str(entry.file).get_file().get_basename()] = true
	for entry in encounters.entries:
		var encounterName := str(entry.data.get("name", entry.file))
		var lootTable := str(entry.data.get("lootTable", ""))
		if lootTable != "":
			_check(lootTables.names.has(lootTable), "encounter '%s' references authored loot table '%s'" % [encounterName, lootTable])
		var background := str(entry.data.get("background", ""))
		if background != "":
			_check(ResourceLoader.exists(background), "encounter '%s' background exists" % encounterName)
		var teams: Dictionary = entry.data.get("teams", entry.data)
		var modeErrors := _encounterPlayerModeErrors(entry.data)
		_check(modeErrors.is_empty(), "encounter '%s' player-team mode is valid: %s" % [encounterName, modeErrors])
		for side in teams:
			for actorType in teams[side]:
				for referencedName in teams[side][actorType]:
					var actorReferenceKey := str(referencedName)
					var actorFileKey := str(referencedName).capitalize().replace(" ", "")
					_check(
						actorReferences.has(actorReferenceKey) or actorReferences.has(actorFileKey),
						"encounter '%s' actor '%s' has authored data" % [encounterName, referencedName]
					)


func _testZoneReferences() -> void:
	print("\n--- Zone references are canonical ---")
	var catalog = ZoneCatalogScript.new()
	_check(catalog.validate().is_empty(), "the Zone catalog validates: %s" % [catalog.validate()])

	var pools = EncounterPoolDataScript.new()
	var poolErrors: Array = pools.validateAuthoredPools(catalog)
	_check(poolErrors.is_empty(), "authored encounter pools use canonical Zone ids: %s" % [poolErrors])
	_check(pools.hasZone("wild_west"), "the authored pools load (sanity check)")

	var lootTables := _collectData("res://Data/Shootout/LootTables")
	for entry in lootTables.entries:
		var band := str(entry.data.get("band", ""))
		_check(ProgressionTableScript.BANDS.has(band), "loot table '%s' uses an authored progression band, got '%s'" % [entry.file, band])
		for lootEntry in entry.data.get("entries", []):
			if !(lootEntry is Dictionary):
				continue
			var zone := str(lootEntry.get("zone", ""))
			if zone != "":
				_check(zone == "anywhere" or catalog.hasZone(zone), "loot entry in '%s' uses Zone '%s' or anywhere" % [entry.file, zone])

	var progressionTable = ProgressionTableScript.new()
	var progressionErrors: Array = progressionTable.validate(_questIds())
	_check(progressionErrors.is_empty(), "the progression table maps authored quests to authored rarities and bands: %s" % [progressionErrors])
	progressionTable.free()

	var modifierErrors: Array = ModifierDataScript.validateAll()
	_check(modifierErrors.is_empty(), "journey modifier definitions use valid combat stat paths: %s" % [modifierErrors])
	var eventCatalog = EventCatalog.new()
	var eventCatalogErrors: Array[String] = eventCatalog.validateAll(catalog)
	_check(eventCatalogErrors.is_empty(), "the canonical event catalog validates graphs and outcome references: %s" % [eventCatalogErrors])

	var eventsScript = load("res://Globals/OverworldEvents.gd")
	var zoneFiles: Dictionary = eventsScript.ZONE_EVENT_FILES
	_check(!zoneFiles.is_empty(), "the Zone to event-file mapping is authored")
	var generic := _loadEvents(GENERIC_EVENT_FILE)
	for zoneId in zoneFiles:
		_check(catalog.hasZone(zoneId), "event file key '%s' is a canonical Zone id" % zoneId)
		var events := _loadEvents(zoneFiles[zoneId])
		for eventId in events:
			_check(!generic.has(eventId), "Zone event '%s' does not shadow a generic event id" % eventId)
		_validateEventOutcomes(zoneFiles[zoneId], events, catalog)
	_validateEventOutcomes(GENERIC_EVENT_FILE, generic, catalog)


## Authored quest ids from the canonical catalog, for cross-content validation.
func _questIds() -> Array:
	var ids := []
	if !ResourceLoader.exists(QuestCatalogPath):
		return ids
	var catalog = load(QuestCatalogPath)
	if catalog == null:
		return ids
	for definition in catalog.definitions:
		ids.append(str(definition.quest_id))
	return ids


func _testTrailAndAccessGates() -> void:
	print("\n--- Reward and access producers are Trail-gated ---")
	var offenders := _findUngatedRewardProducers()
	_check(offenders.is_empty(), "every reward producer sits in a Trail-gated function: %s" % [offenders])

	var partyBodies := _functionBodies(_readSource("res://Globals/Party.gd"))
	var resultsBody := str(partyBodies.get("applyFightResults", ""))
	_check(resultsBody != "", "Party.applyFightResults exists")
	_check(_bodyHasTrailGate(resultsBody), "Party.applyFightResults reads the authoritative Trail state")

	var overworldBodies := _functionBodies(_readSource("res://Overworld/Overworld.gd"))
	var enterBody := str(overworldBodies.get("enterLocation", ""))
	_check(enterBody != "", "Overworld.enterLocation exists")
	_check(enterBody.contains("canAccessLocation"), "non-town Location entry checks the shared access gate")
	# The transition may live in enterLocation itself or in the destination
	# helper it calls; either way the access gate must run before it.
	var destinationBody := str(overworldBodies.get("_enterDestination", ""))
	var transitionBody := enterBody if enterBody.contains("changeScene") else destinationBody
	_check(transitionBody.contains("changeScene"), "the Location transition is reachable from enterLocation")
	var gateIndex := enterBody.find("canAccessLocation")
	var transitionIndex := enterBody.find("changeScene")
	if transitionIndex < 0:
		transitionIndex = enterBody.find("_enterDestination")
	_check(gateIndex >= 0 and transitionIndex > gateIndex, "the access gate runs before the Location transition")
	var createBody := str(overworldBodies.get("createLocation", ""))
	_check(createBody.contains("body_entered.connect(enterLocation"), "Location collisions route through the gated enterLocation")
	_check(createBody.contains("isTown"), "the Location entrance forwards its authored Town flag")

	var badEntries := []
	var locationCount := 0
	for fileName in DirAccess.get_files_at(CHUNK_DIR):
		if !fileName.ends_with(".gd"):
			continue
		var result := _collectChunkLocations(CHUNK_DIR + "/" + fileName)
		badEntries.append_array(result.errors)
		locationCount += int(result.count)
	_check(badEntries.is_empty(), "authored Location entries declare a boolean isTown flag when present: %s" % [badEntries])
	_check(locationCount > 0, "the access gate guards authored Locations (found %d)" % locationCount)


## Merges every actor folder's data entries for the actor-wide audits.
func _collectActors() -> Dictionary:
	var merged := { "entries": [], "names": {}, "errors": [] }
	for folder in ACTOR_FOLDERS:
		var collected := _collectData(folder)
		merged.entries.append_array(collected.entries)
		merged.errors.append_array(collected.errors)
	merged.names = _namesFor(merged.entries)
	merged.errors.append_array(_duplicateNameErrors(merged.entries))
	return merged


func _collectData(folder: String) -> Dictionary:
	var result := { "entries": [], "names": {}, "errors": [] }
	if !DirAccess.dir_exists_absolute(folder):
		result.errors.append("content folder '%s' is missing" % folder)
		return result
	var files := DirAccess.get_files_at(folder)
	files.sort()
	for fileName in files:
		if !fileName.ends_with(".gd"):
			continue
		var script = load(folder + "/" + fileName)
		if script == null:
			result.errors.append("'%s/%s' could not be loaded" % [folder, fileName])
			continue
		var holder = script.new()
		if holder == null:
			continue
		var data = holder.get("data") if ("data" in holder) else null
		if holder is Node:
			holder.free()
		if !(data is Dictionary):
			continue
		result.entries.append({ "file": fileName, "data": data })
	result.names = _namesFor(result.entries)
	result.errors.append_array(_duplicateNameErrors(result.entries))
	return result


## Pure duplicate detector so the lint can prove it rejects broken fixtures.
func _duplicateNameErrors(records: Array) -> Array:
	var errors := []
	var seen := {}
	for record in records:
		var dataName := str(record.data.get("name", record.data.get("actorName", "")))
		if dataName == "":
			continue
		if seen.has(dataName):
			errors.append("duplicate data.name '%s' in %s and %s" % [dataName, seen[dataName], record.file])
		else:
			seen[dataName] = record.file
	return errors


func _namesFor(records: Array) -> Dictionary:
	var names := {}
	for record in records:
		var dataName := str(record.data.get("name", record.data.get("actorName", "")))
		if dataName != "" and !names.has(dataName):
			names[dataName] = record.file
	return names


func _effectStatPathErrors(effect: Dictionary) -> Array:
	var isStatEffect = str(effect.get("effect", "")) == "stat_modifier" or str(effect.get("op", "")) == "modify_stat"
	if !isStatEffect:
		return []
	var error := CombatStatRegistryScript.validateStatModifierPath(str(effect.get("stat", "")))
	return [error] if !error.is_empty() else []


func _testEffectListSchemaTeeth() -> void:
	_check(!_effectListTypeError({ "not": "an array" }).is_empty(), "a non-Array effects field is rejected by the schema")
	_check(_effectListTypeError([]).is_empty(), "an Array effects field passes the type rule")


func _effectListTypeError(effects) -> String:
	return "effects must be an Array" if !(effects is Array) else ""


func _validateEffectList(label: String, effects, allowedOps: Array, effectTypes: Array) -> void:
	var typeError := _effectListTypeError(effects)
	if !typeError.is_empty():
		_check(false, "%s: %s" % [label, typeError])
		return
	for effect in effects:
		if !(effect is Dictionary):
			_check(false, "%s: effect entry must be a Dictionary" % label)
			continue
		var op := str(effect.get("op", ""))
		_check(allowedOps.has(op), "%s: known effect op '%s'" % [label, op])
		for statError in _effectStatPathErrors(effect):
			_check(false, "%s: %s" % [label, statError])
		for disruptError in _disruptPositionErrors(effect):
			_check(false, "%s: %s" % [label, disruptError])
		var effectType := str(effect.get("effect", ""))
		if effectType == "" or (op == "cleanse_effect" and effectType == "random"):
			continue
		_check(effectTypes.has(effectType), "%s: known effect type '%s'" % [label, effectType])


## Pure positioning-disruption checker: direction and amount are the
## only knobs, and an unknown direction would silently shove backward.
func _disruptPositionErrors(effect: Dictionary) -> Array:
	if str(effect.get("op", "")) != "disrupt_position":
		return []
	var errors := []
	var direction := str(effect.get("direction", "backward"))
	if !(direction in ["forward", "backward"]):
		errors.append("disrupt_position direction '%s' must be forward or backward" % direction)
	var amount = effect.get("amount", 1)
	if typeof(amount) not in [TYPE_INT, TYPE_FLOAT] or int(amount) <= 0:
		errors.append("disrupt_position amount must be a positive number")
	return errors


func _knownEffectTypes() -> Array:
	var types := []
	types.append_array(EffectManagerScript.AFFLICTIONS)
	types.append_array(EffectManagerScript.BENEFICIALS)
	types.append("cylinder")
	return types


func _loadEvents(path: String) -> Dictionary:
	var script = load(path)
	if script == null:
		return {}
	var holder = script.new()
	if holder == null:
		return {}
	var events = holder.get("events") if ("events" in holder) else null
	if holder is Node:
		holder.free()
	return events.duplicate(true) if events is Dictionary else {}


## Generated-Location event rules and broken fixtures.
func _testLocationEventRules() -> void:
	print("\n--- Generated-Location event rules ---")
	for definitionId in ["ClearwaterGrove", "DonnafolkCave", "WestFieldMines", "ClearwaterGroveExpedition"]:
		var path := "res://Data/Location Generation/%s.gd" % definitionId
		var definition = load(path).new()
		var variables = definition.get("generationVariables")
		var rules = variables.get("events", null) if variables is Dictionary else null
		_check(rules is Dictionary, "%s authors an events configuration" % definitionId)
		if rules is Dictionary:
			_check(bool(LocationEventPlannerScript.validateRules(rules).get("success", false)), "%s event rules validate" % definitionId)
		if definition is Node:
			definition.free()
	var catalog = EventCatalog.new()
	var zoneCatalog = ZoneCatalogScript.new()
	for zoneId in zoneCatalog.zoneIds():
		var pool: Dictionary = catalog.getPool("location", zoneId)
		_check(!pool.is_empty(), "Location event pool '%s' authors content" % zoneId)
	var brokenRules := [
		{ "chance": 101, "shootoutChance": 0 },
		{ "chance": -1, "shootoutChance": 0 },
		{ "chance": 35 },
		{ "chance": 35.0, "shootoutChance": 25 },
		{ "chance": 35, "shootoutChance": 25, "extra": true },
	]
	for broken in brokenRules:
		_check(!bool(LocationEventPlannerScript.validateRules(broken).get("success", true)), "broken Location event rules fixture is rejected: %s" % str(broken))


## The shared Bank Robbery herb definition must inherit Clearwater Grove's
## production generation configuration and generated layout, expose all three
## trail herbs with rarity-driven chunk counts, and keep no per-location identity.
func _testHerbDefinitionsUseClearwaterGeneration() -> void:
	print("\n--- Herb definition reuses Clearwater Grove generation ---")
	var definitionId := "ClearwaterGroveExpedition"
	var clearwater = load("res://Data/Location Generation/ClearwaterGrove.gd").new()
	var definition = load("res://Data/Location Generation/%s.gd" % definitionId).new()
	var clearwaterVariables: Dictionary = clearwater.get("generationVariables")
	var clearwaterTypes: Dictionary = clearwater.get("chunkGenerationTypes")
	var variables: Dictionary = definition.get("generationVariables")
	var types: Dictionary = definition.get("chunkGenerationTypes")
	var expectedKeys: Array = clearwaterVariables.keys()
	expectedKeys.append("ensureInteractableCapacity")
	expectedKeys.sort()
	var actualKeys: Array = variables.keys()
	actualKeys.sort()
	_check(actualKeys == expectedKeys, "ClearwaterGroveExpedition adds only ensureInteractableCapacity to Clearwater Grove generationVariables")
	_check(!variables.has("layout"), "ClearwaterGroveExpedition uses the generated Clearwater Grove layout")
	_check(!variables.has("herbId"), "ClearwaterGroveExpedition spawns the full herb pool rather than one herbId")
	var overriddenKeys := ["definitionId", "ensureInteractableCapacity"]
	for key in clearwaterVariables:
		if overriddenKeys.has(str(key)):
			continue
		_check(
			_configurationValue(variables.get(key)) == _configurationValue(clearwaterVariables[key]),
			"ClearwaterGroveExpedition matches Clearwater Grove generationVariables.%s" % str(key)
		)
	_check(str(variables.get("definitionId", "")) == definitionId, "ClearwaterGroveExpedition keeps its runtime definitionId")
	_check(bool(variables.get("ensureInteractableCapacity", false)), "ClearwaterGroveExpedition keeps herb interactable capacity")
	_check(_configurationValue(variables.get("events", {})) == { "chance": 50, "shootoutChance": 25, "directShootoutChance": 0 }, "ClearwaterGroveExpedition inherits Clearwater Grove's 50/25/0 event knobs")
	_check(_configurationValue(types.get("chance", {})) == _configurationValue(clearwaterTypes.get("chance", {})), "ClearwaterGroveExpedition matches Clearwater Grove chunk type weights")
	var expectedHerbs := ["bee_balm", "st_johns_wort", "yarrow"]
	var expectedRarities := { "bee_balm": "common", "st_johns_wort": "uncommon", "yarrow": "rare" }
	var expectedCounts := { "bee_balm": [4, 6], "st_johns_wort": [2, 4], "yarrow": [1, 2] }
	for herbId in expectedHerbs:
		var herb: Dictionary = HerbDataScript.getHerb(herbId)
		_check(str(herb.get("rarity", "")) == str(expectedRarities[herbId]), "%s has the %s rarity" % [herbId, str(expectedRarities[herbId])])
		_check(HerbDataScript.getChunkSpawnCount(herbId) == expectedCounts[herbId], "%s rarity resolves to its chunk spawn count" % herbId)
	_check(int(expectedCounts["bee_balm"][0]) > int(expectedCounts["st_johns_wort"][0]) and int(expectedCounts["st_johns_wort"][0]) > int(expectedCounts["yarrow"][0]), "rarer herbs spawn fewer plants per chunk")
	var clearwaterChunkTypes: Dictionary = clearwaterTypes.get("types", {})
	var herbChunkTypes: Dictionary = types.get("types", {})
	var clearwaterTypeNames: Array = clearwaterChunkTypes.keys()
	clearwaterTypeNames.sort()
	var herbTypeNames: Array = herbChunkTypes.keys()
	herbTypeNames.sort()
	_check(herbTypeNames == clearwaterTypeNames, "ClearwaterGroveExpedition matches Clearwater Grove chunk generation types")
	for typeName in clearwaterChunkTypes:
		var clearwaterType: Dictionary = clearwaterChunkTypes[typeName]
		var herbType: Dictionary = herbChunkTypes.get(typeName, {})
		for typeKey in clearwaterType:
			if str(typeKey) == "addInteractables":
				continue
			_check(
				_configurationValue(herbType.get(typeKey)) == _configurationValue(clearwaterType[typeKey]),
				"ClearwaterGroveExpedition matches Clearwater Grove %s.%s" % [str(typeName), str(typeKey)]
			)
		var additions = herbType.get("addInteractables", null)
		var validHerbTable: bool = additions is Array and (additions as Array).size() == expectedHerbs.size()
		if validHerbTable:
			for index in expectedHerbs.size():
				var herbId := str(expectedHerbs[index])
				var herb: Dictionary = HerbDataScript.getHerb(herbId)
				var entry: Dictionary = (additions as Array)[index]
				validHerbTable = (
					validHerbTable
					and str(entry.get("herbId", "")) == herbId
					and str(entry.get("name", "")) == str(herb.get("displayName", ""))
					and str(entry.get("type", "")) == "Herbs"
					and str(entry.get("tileType", "")) == "ground"
					and _configurationValue(entry.get("count", null)) == HerbDataScript.getChunkSpawnCount(herbId)
				)
		_check(validHerbTable, "ClearwaterGroveExpedition %s spawns all three trail herbs with their rarity counts" % str(typeName))
	if definition is Node:
		definition.free()
	if clearwater is Node:
		clearwater.free()


func _configurationValue(value):
	if value is Resource:
		return value.resource_path
	if value is Dictionary:
		var normalized := {}
		for key in value:
			normalized[key] = _configurationValue(value[key])
		return normalized
	if value is Array:
		var normalized := []
		for entry in value:
			normalized.append(_configurationValue(entry))
		return normalized
	return value


## Broken event-outcome fixtures must trip the same audit production uses.
func _testEventOutcomeLintTeeth() -> void:
	print("\n--- Event outcome validation has teeth ---")
	var zoneCatalog = ZoneCatalogScript.new()
	var itemCatalog = ItemCatalogScript.new()
	var questCatalog = load(QuestCatalogPath) if ResourceLoader.exists(QuestCatalogPath) else null
	var mapData = load(MAP_MANIFEST_PATH) if ResourceLoader.exists(MAP_MANIFEST_PATH) else null
	_check(_eventOutcomeErrors({ "kind": "none" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a valid flavor outcome passes the audit")
	_check(_eventOutcomeErrors({ "kind": "random", "outcomes": [
		{ "id": "one", "weight": 1, "outcome": { "kind": "none" } },
		{ "id": "two", "weight": 2, "outcome": { "kind": "text" } },
		{ "id": "three", "weight": 1, "outcome": { "kind": "loot", "money": 1 } },
	] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "three weighted random branches pass the audit")
	_check(!_eventOutcomeErrors({ "kind": "random", "outcomes": [{ "weight": 0, "outcome": { "kind": "none" } }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "invalid random branches are rejected")
	_check(_eventOutcomeErrors({ "kind": "loot", "table": "res://Data/Shootout/LootTables/KipleyWildsWeaponOrEquipment.gd" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a table-backed event loot outcome passes the audit")
	_check(!_eventOutcomeErrors({ "kind": "loot", "table": "res://Data/Shootout/LootTables/Missing.gd" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a missing event loot table is rejected")
	_check(_eventOutcomeErrors(null, zoneCatalog, itemCatalog, questCatalog, mapData).has("missing outcome"), "a missing outcome is rejected")
	_check(!_eventOutcomeErrors({ "kind": "teleport" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unsupported outcome kind is rejected")
	_check(!_eventOutcomeErrors({ "kind": "loot", "items": [{ "kind": "item", "definition_id": "missing_item", "quantity": 1 }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unknown loot item is rejected")
	_check(_eventOutcomeErrors({ "kind": "loot", "items": [{ "kind": "resource", "definition_id": "bee_balm", "quantity": {"min": 1, "max": 3} }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a ranged loot quantity passes the audit")
	_check(_eventOutcomeErrors({ "kind": "loot", "money": {"min": 20, "max": 35} }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a ranged inline money dictionary passes the audit")
	_check(_eventOutcomeErrors({ "kind": "loot", "money": [{ "min": 20, "max": 35 }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an array-wrapped ranged inline money passes the audit")
	_check(!_eventOutcomeErrors({ "kind": "loot", "money": {"min": 35, "max": 20} }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a reversed ranged inline money is rejected")
	_check(!_eventOutcomeErrors({ "kind": "loot", "money": { "min": 0, "max": 0 } }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a zero-valued ranged inline money is rejected")
	_check(!_eventOutcomeErrors({ "kind": "loot", "items": [{ "kind": "resource", "definition_id": "bee_balm", "quantity": {"min": 3, "max": 1} }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a reversed loot quantity range is rejected")
	_check(_eventOutcomeErrors({ "kind": "resource_loss", "resources": [{ "definition_id": "pelt", "quantity": 1 }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a valid resource loss passes the audit")
	_check(!_eventOutcomeErrors({ "kind": "resource_loss", "resources": [] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an empty resource loss is rejected")
	_check(!_eventOutcomeErrors({ "kind": "resource_loss", "resources": [{ "definition_id": "missing_resource", "quantity": 1 }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unknown resource loss entry is rejected")
	_check(!_eventOutcomeErrors({ "kind": "resource_loss", "resources": [{ "definition_id": "paregoric", "quantity": 1 }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a non-resource item loss is rejected")
	_check(!_eventOutcomeErrors({ "kind": "resource_loss", "resources": [{ "definition_id": "pelt", "quantity": 0 }] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a non-positive resource loss quantity is rejected")
	_check(_eventOutcomeErrors({ "kind": "modifier", "modifier_id": "steady_hands", "scope": "party", "shootouts": 2 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a valid party modifier outcome passes the audit")
	_check(_eventOutcomeErrors({ "kind": "trade", "resources": [{ "definition_id": "pelt", "quantity": 1 }], "modifier_id": "steady_hands", "scope": "member", "member": "Walker Langley", "shootouts": 2 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a valid resource trade passes the audit")
	_check(!_eventOutcomeErrors({ "kind": "modifier", "modifier_id": "missing_modifier", "scope": "party", "shootouts": 1 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unknown modifier definition is rejected")
	_check(_eventOutcomeErrors({ "kind": "modifier", "modifier_id": "steady_hands", "scope": "member", "shootouts": 1 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a member modifier without a member selects a random target and passes the audit")
	_check(!_eventOutcomeErrors({ "kind": "modifier", "modifier_id": "steady_hands", "scope": "member", "member": "", "shootouts": 1 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an explicit empty member is rejected")
	_check(!_eventOutcomeErrors({ "kind": "modifier", "modifier_id": "steady_hands", "scope": "party", "shootouts": 0 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a non-positive modifier duration is rejected")
	_check(!_eventOutcomeErrors({ "kind": "trade", "resources": [{ "definition_id": "paregoric", "quantity": 1 }], "modifier_id": "steady_hands", "scope": "party", "shootouts": 1 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a trade using a non-resource item is rejected")
	_check(!_eventOutcomeErrors({ "kind": "trade", "resources": [], "modifier_id": "steady_hands", "scope": "party", "shootouts": 1 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an empty trade bundle is rejected")
	_check(!_eventOutcomeErrors({ "kind": "injury", "amount": 0 }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a non-positive injury amount is rejected")
	_check(!_eventOutcomeErrors({ "kind": "recover", "amount": 2, "member": "" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an empty recover member is rejected")
	_check(!_eventOutcomeErrors({ "kind": "quest", "action": "complete_objective", "quest_id": "missing_quest", "objective_id": "x" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unknown quest outcome is rejected")
	_check(!_eventOutcomeErrors({ "kind": "quest", "action": "complete_objective", "quest_id": "bank_robbery", "objective_id": "missing_objective" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unknown quest outcome objective is rejected")
	_check(!_eventOutcomeErrors({ "kind": "scene", "sceneKey": "pregenerated_location", "location": "Nowhere", "isTown": true, "playerPosition": Vector2i.ZERO }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unknown scene outcome location is rejected")
	_check(!_eventOutcomeErrors({ "kind": "scene", "sceneKey": "shootout" }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unsupported scene outcome key is rejected")
	_check(!_eventOutcomeErrors({ "kind": "none", "extra": true }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an unknown outcome key is rejected")
	_check(_eventOutcomeErrors({ "kind": "sequence", "outcomes": [
		{ "kind": "injury", "amount": 2 },
		{ "kind": "encounter", "poolZone": "wild_west" },
	] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "an injury plus trailing Shootout sequence passes the audit")
	_check(!_eventOutcomeErrors({ "kind": "sequence", "outcomes": [
		{ "kind": "injury", "amount": 2 },
	] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a single-child sequence is rejected")
	_check(!_eventOutcomeErrors({ "kind": "sequence", "outcomes": [
		{ "kind": "encounter", "poolZone": "wild_west" },
		{ "kind": "injury", "amount": 2 },
	] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "a sequence with a non-trailing Shootout is rejected")
	_check(!_eventOutcomeErrors({ "kind": "sequence", "outcomes": [
		{ "kind": "sequence", "outcomes": [
			{ "kind": "injury", "amount": 1 },
			{ "kind": "loot", "money": 1 },
		] },
		{ "kind": "loot", "money": 1 },
	] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "nested sequences are rejected")
	_check(_eventOutcomeErrors({ "kind": "random", "outcomes": [
		{ "id": "ambush", "weight": 1, "outcome": { "kind": "sequence", "outcomes": [
			{ "kind": "injury", "amount": 1 },
			{ "kind": "loot", "money": 1 },
		] } },
		{ "id": "quiet", "weight": 1, "outcome": { "kind": "none" } },
	] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "sequences inside random branches pass the audit")
	_check(!_eventOutcomeErrors({ "kind": "random", "outcomes": [
		{ "id": "ambush", "weight": 1, "outcome": { "kind": "random", "outcomes": [
			{ "id": "a", "weight": 1, "outcome": { "kind": "none" } },
			{ "id": "b", "weight": 1, "outcome": { "kind": "text" } },
		] } },
		{ "id": "quiet", "weight": 1, "outcome": { "kind": "none" } },
	] }, zoneCatalog, itemCatalog, questCatalog, mapData).is_empty(), "nested random branches are rejected")


func _validateEventOutcomes(filePath: String, events: Dictionary, catalog) -> void:
	_check(!events.is_empty(), "event file '%s' authors events" % filePath)
	var itemCatalog = ItemCatalogScript.new()
	var questCatalog = load(QuestCatalogPath) if ResourceLoader.exists(QuestCatalogPath) else null
	var mapData = load(MAP_MANIFEST_PATH) if ResourceLoader.exists(MAP_MANIFEST_PATH) else null
	for eventId in events:
		var eventData = events[eventId]
		if !(eventData is Dictionary):
			_check(false, "event '%s' must be a Dictionary" % eventId)
			continue
		_check(!(eventData as Dictionary).has("choices"), "event '%s' uses explicit steps instead of legacy flat choices" % eventId)
		var stepsValue = (eventData as Dictionary).get("steps", null)
		_check(stepsValue is Dictionary and !(stepsValue as Dictionary).is_empty(), "event '%s' authors explicit steps" % eventId)
		if !(stepsValue is Dictionary):
			continue
		for stepIdValue in stepsValue:
			var stepValue = (stepsValue as Dictionary)[stepIdValue]
			if !(stepValue is Dictionary):
				_check(false, "event '%s' step '%s' must be a Dictionary" % [eventId, str(stepIdValue)])
				continue
			var choices = (stepValue as Dictionary).get("choices", null)
			_check(choices is Array, "event '%s' step '%s' authors a choice array" % [eventId, str(stepIdValue)])
			if !(choices is Array):
				continue
			for choice in choices:
				if !(choice is Dictionary):
					_check(false, "event '%s' step '%s' choices must be Dictionaries" % [eventId, str(stepIdValue)])
					continue
				if (choice as Dictionary).has("next_step"):
					continue
				var errors := _eventOutcomeErrors(choice.get("outcome", null), catalog, itemCatalog, questCatalog, mapData)
				_check(errors.is_empty(), "event '%s' step '%s' choice '%s' outcome is valid: %s" % [eventId, str(stepIdValue), str(choice.get("label", "")), errors])


func _validEventLootQuantity(value) -> bool:
	if typeof(value) == TYPE_INT:
		return int(value) > 0
	if !(value is Dictionary):
		return false
	for keyValue in value:
		if !["min", "max"].has(str(keyValue)):
			return false
	return typeof(value.get("min", null)) == TYPE_INT and typeof(value.get("max", null)) == TYPE_INT and int(value.min) > 0 and int(value.max) >= int(value.min)


func _validEventLootMoney(value) -> bool:
	if value is Array:
		if (value as Array).is_empty():
			return false
		for entry in value:
			if !_validEventLootMoneyEntry(entry):
				return false
		return true
	return _validEventLootMoneyEntry(value)


func _validEventLootMoneyEntry(value) -> bool:
	if typeof(value) == TYPE_INT:
		return int(value) >= 0
	if !(value is Dictionary):
		return false
	for keyValue in value:
		if !["min", "max"].has(str(keyValue)):
			return false
	return typeof(value.get("min", null)) == TYPE_INT and typeof(value.get("max", null)) == TYPE_INT and int(value.min) >= 0 and int(value.max) >= int(value.min)


func _eventLootMoneyMaximum(value) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if value is Dictionary:
		return int(value.max)
	if value is Array:
		var total := 0
		for entry in value:
			total += _eventLootMoneyMaximum(entry)
		return total
	return 0


## Pure outcome schema/reference audit shared by production lint and the broken
## fixture proof. Unknown kinds/keys, missing references and missing outcomes
## all fail closed.
func _eventOutcomeErrors(outcomeValue, zoneCatalog, itemCatalog, questCatalog, mapData) -> Array[String]:
	var errors: Array[String] = []
	if !(outcomeValue is Dictionary) or (outcomeValue as Dictionary).is_empty():
		errors.append("missing outcome")
		return errors
	var outcome: Dictionary = outcomeValue
	var kind := str(outcome.get("kind", ""))
	if !SUPPORTED_OUTCOME_KINDS.has(kind):
		errors.append("unsupported outcome kind '%s'" % kind)
		return errors
	var allowedByKind := {
		"none": ["kind"],
		"text": ["kind"],
		"random": ["kind", "outcomes"],
		"encounter": ["kind", "encounter", "poolZone", "zone", "zoneId", "sourceId", "seed"],
		"loot": ["kind", "money", "items", "table"],
		"resource_loss": ["kind", "resources"],
		"modifier": ["kind", "modifier_id", "scope", "member", "shootouts"],
		"trade": ["kind", "resources", "modifier_id", "scope", "member", "shootouts"],
		"injury": ["kind", "amount", "member"],
		"recover": ["kind", "amount", "member"],
		"quest": ["kind", "action", "quest_id", "objective_id"],
		"scene": ["kind", "sceneKey", "location", "isTown", "playerPosition", "chunk", "tile"],
		"sequence": ["kind", "outcomes"],
	}
	for keyValue in outcome:
		if !(allowedByKind[kind] as Array).has(str(keyValue)):
			errors.append("outcome kind '%s' has unknown key '%s'" % [kind, str(keyValue)])
	if kind == "loot" and outcome.has("table"):
		if outcome.size() != 2:
			errors.append("table loot cannot mix table, money or items")
		var tablePath := str(outcome.table)
		if !tablePath.begins_with("res://") or !ResourceLoader.exists(tablePath):
			errors.append("loot table '%s' does not exist" % tablePath)
		return errors
	match kind:
		"random":
			var branches = outcome.get("outcomes", null)
			if !(branches is Array) or (branches as Array).size() < 2:
				errors.append("random requires at least two outcomes")
				branches = []
			var branchIds := {}
			for branchValue in branches:
				if !(branchValue is Dictionary):
					errors.append("random branch must be a Dictionary")
					continue
				var branch: Dictionary = branchValue
				for keyValue in branch:
					if !["id", "weight", "result_text", "outcome"].has(str(keyValue)):
						errors.append("random branch has unknown key '%s'" % str(keyValue))
				var branchId := str(branch.get("id", ""))
				if branch.has("id") and (branchId == "" or !branchId.is_valid_identifier() or branchIds.has(branchId)):
					errors.append("random branch id '%s' is empty, invalid or duplicated" % branchId)
				branchIds[branchId] = true
				if typeof(branch.get("weight", null)) != TYPE_INT or int(branch.weight) <= 0:
					errors.append("random branch weight must be a positive integer")
				if branch.has("result_text") and str(branch.result_text).strip_edges() == "":
					errors.append("random branch result_text must not be empty")
				var nested = branch.get("outcome", null)
				if nested is Dictionary and str((nested as Dictionary).get("kind", "")) == "random":
					errors.append("random branches cannot nest random outcomes")
				else:
					errors.append_array(_eventOutcomeErrors(nested, zoneCatalog, itemCatalog, questCatalog, mapData))
		"sequence":
			var children = outcome.get("outcomes", null)
			if !(children is Array) or (children as Array).size() < 2 or (children as Array).size() > 4:
				errors.append("sequence requires two to four outcomes")
				children = []
			var terminalIndex := -1
			for index in (children as Array).size():
				var childValue = (children as Array)[index]
				if !(childValue is Dictionary):
					errors.append("sequence child must be a Dictionary")
					continue
				var childKind := str((childValue as Dictionary).get("kind", ""))
				if !["encounter", "loot", "resource_loss", "modifier", "trade", "injury", "recover", "quest", "scene"].has(childKind):
					errors.append("sequence child kind '%s' is unsupported" % childKind)
					continue
				if ["encounter", "scene"].has(childKind):
					if terminalIndex >= 0:
						errors.append("sequence allows only one encounter or scene outcome")
					terminalIndex = index
				errors.append_array(_eventOutcomeErrors(childValue, zoneCatalog, itemCatalog, questCatalog, mapData))
			if terminalIndex >= 0 and terminalIndex != (children as Array).size() - 1:
				errors.append("sequence encounter or scene outcome must be last")
		"encounter":
			var encounterPath := str(outcome.get("encounter", ""))
			var poolZone := str(outcome.get("poolZone", outcome.get("zone", "")))
			if encounterPath != "":
				if !encounterPath.begins_with("res://") or !ResourceLoader.exists(encounterPath):
					errors.append("encounter path '%s' does not exist" % encounterPath)
			elif poolZone == "" or !zoneCatalog.hasZone(poolZone):
				errors.append("encounter selects no canonical pool Zone")
		"loot":
			var money = outcome.get("money", 0)
			if !_validEventLootMoney(money):
				errors.append("loot money must be a non-negative integer, min/max range, or array of those")
			var items = outcome.get("items", [])
			if !(items is Array):
				errors.append("loot items must be an Array")
				items = []
			if _eventLootMoneyMaximum(money) == 0 and (items as Array).is_empty():
				errors.append("loot must carry money or items")
			for entryValue in items:
				if !(entryValue is Dictionary):
					errors.append("loot item must be a Dictionary")
					continue
				var entry: Dictionary = entryValue
				for keyValue in entry:
					if !["kind", "definition_id", "quantity"].has(str(keyValue)):
						errors.append("loot item has unknown key '%s'" % str(keyValue))
				var entryKind := str(entry.get("kind", ""))
				var definitionId := str(entry.get("definition_id", ""))
				var quantity = entry.get("quantity", null)
				if !["item", "resource"].has(entryKind):
					errors.append("loot item kind '%s' is unsupported" % entryKind)
				if !_validEventLootQuantity(quantity):
					errors.append("loot item '%s' needs a positive quantity or min/max range" % definitionId)
				var definition: Dictionary = itemCatalog.getDefinition(definitionId) if itemCatalog != null else {}
				if definition.is_empty():
					errors.append("loot item '%s' is not a known item" % definitionId)
				elif entryKind == "resource" and str(definition.get("itemType", "")) != "resources":
					errors.append("loot resource '%s' is not a resource" % definitionId)
				elif entryKind == "item" and !["consumable", "map"].has(str(definition.get("itemType", ""))):
					errors.append("loot item '%s' is not a known item" % definitionId)
		"resource_loss":
			var resources = outcome.get("resources", null)
			if !(resources is Array) or (resources as Array).is_empty():
				errors.append("resource_loss requires a nonempty resources Array")
				resources = []
			for resourceValue in resources:
				if !(resourceValue is Dictionary):
					errors.append("resource_loss entry must be a Dictionary")
					continue
				var resource: Dictionary = resourceValue
				for keyValue in resource:
					if !["definition_id", "quantity"].has(str(keyValue)):
						errors.append("resource_loss entry has unknown key '%s'" % str(keyValue))
				var resourceId := str(resource.get("definition_id", ""))
				var resourceQuantity = resource.get("quantity", null)
				if typeof(resourceQuantity) != TYPE_INT or int(resourceQuantity) <= 0:
					errors.append("resource_loss '%s' needs a positive quantity" % resourceId)
				var resourceDefinition: Dictionary = itemCatalog.getDefinition(resourceId) if itemCatalog != null else {}
				if resourceDefinition.is_empty() or str(resourceDefinition.get("itemType", "")) != "resources":
					errors.append("resource_loss '%s' is not a known resource" % resourceId)
		"modifier", "trade":
			var modifierId := str(outcome.get("modifier_id", ""))
			if ModifierDataScript.getDefinition(modifierId).is_empty():
				errors.append("%s references unknown modifier '%s'" % [kind, modifierId])
			var scope := str(outcome.get("scope", ""))
			if !["member", "party"].has(scope):
				errors.append("%s scope '%s' is unsupported" % [kind, scope])
			var shootouts = outcome.get("shootouts", null)
			if typeof(shootouts) != TYPE_INT or int(shootouts) <= 0:
				errors.append("%s shootouts must be a positive integer" % kind)
			var member := ""
			if outcome.has("member"):
				if typeof(outcome.get("member", null)) != TYPE_STRING:
					errors.append("%s member must be a String" % kind)
				else:
					member = str(outcome.get("member", "")).strip_edges()
					if member == "":
						errors.append("%s member must not be empty" % kind)
			if scope == "party" and member != "":
				errors.append("%s party scope cannot name a member" % kind)
			if kind == "trade":
				var tradeResources = outcome.get("resources", null)
				if !(tradeResources is Array) or (tradeResources as Array).is_empty():
					errors.append("trade requires a nonempty resources Array")
					tradeResources = []
				for resourceValue in tradeResources:
					if !(resourceValue is Dictionary):
						errors.append("trade resource must be a Dictionary")
						continue
					var resource: Dictionary = resourceValue
					for keyValue in resource:
						if !["definition_id", "quantity"].has(str(keyValue)):
							errors.append("trade resource has unknown key '%s'" % str(keyValue))
					var resourceId := str(resource.get("definition_id", ""))
					var resourceQuantity = resource.get("quantity", null)
					if typeof(resourceQuantity) != TYPE_INT or int(resourceQuantity) <= 0:
						errors.append("trade resource '%s' needs a positive quantity" % resourceId)
					var resourceDefinition: Dictionary = itemCatalog.getDefinition(resourceId) if itemCatalog != null else {}
					if resourceDefinition.is_empty() or str(resourceDefinition.get("itemType", "")) != "resources":
						errors.append("trade resource '%s' is not a known resource" % resourceId)
		"injury", "recover":
			var amount = outcome.get("amount", null)
			if typeof(amount) != TYPE_INT or int(amount) <= 0:
				errors.append("%s amount must be a positive integer" % kind)
			if outcome.has("member") and (typeof(outcome.get("member", null)) != TYPE_STRING or str(outcome.get("member", "")).strip_edges() == ""):
				errors.append("%s member must be a non-empty String" % kind)
		"quest":
			var action := str(outcome.get("action", ""))
			var questId := str(outcome.get("quest_id", ""))
			var objectiveId := str(outcome.get("objective_id", ""))
			var definition = null
			if questCatalog is QuestCatalog:
				for candidate in (questCatalog as QuestCatalog).definitions:
					if candidate != null and candidate.quest_id == questId:
						definition = candidate
						break
			if definition == null:
				errors.append("quest outcome references unknown quest '%s'" % questId)
			if !["start", "complete_objective"].has(action):
				errors.append("quest outcome action '%s' is unsupported" % action)
			elif action == "complete_objective":
				if objectiveId == "":
					errors.append("complete_objective needs an objective_id")
				elif definition != null and definition.objectiveIndex(objectiveId) < 0:
					errors.append("quest '%s' has no objective '%s'" % [questId, objectiveId])
			elif objectiveId != "":
				errors.append("start action must not carry an objective_id")
		"scene":
			var sceneKey := str(outcome.get("sceneKey", ""))
			if !["pregenerated_location", "overworld"].has(sceneKey):
				errors.append("scene outcome key '%s' is unsupported" % sceneKey)
			elif sceneKey == "pregenerated_location":
				var locationId := str(outcome.get("location", ""))
				if locationId == "":
					errors.append("scene outcome needs a location")
				elif mapData != null and mapData.resolveLocation(locationId).is_empty():
					errors.append("scene location '%s' is not in the manifest" % locationId)
				elif !ResourceLoader.exists("res://Location/Locations/%s/%s.tscn" % [locationId, locationId]):
					errors.append("scene location '%s' has no authored scene" % locationId)
				if typeof(outcome.get("isTown", null)) != TYPE_BOOL:
					errors.append("scene outcome isTown must be a Boolean")
				if typeof(outcome.get("playerPosition", null)) != TYPE_VECTOR2I:
					errors.append("scene outcome playerPosition must be a Vector2i")
			else:
				if outcome.has("chunk") != outcome.has("tile"):
					errors.append("overworld scene needs both chunk and tile")
				elif outcome.has("chunk") and (typeof(outcome.get("chunk")) != TYPE_VECTOR2I or typeof(outcome.get("tile")) != TYPE_VECTOR2I):
					errors.append("overworld scene chunk/tile must be Vector2i")
	return errors


## Authored Location entries must declare `isTown` as a Boolean when present, so
## the single access gate always evaluates a real flag instead of a truthy string.
func _collectChunkLocations(path: String) -> Dictionary:
	var result := { "errors": [], "count": 0 }
	var script = load(path)
	if script == null:
		return result
	var holder = script.new()
	if holder == null:
		return result
	if "locations" in holder and holder.locations is Dictionary:
		for locationName in holder.locations:
			result.count += 1
			var entry = holder.locations[locationName]
			if entry is Dictionary and entry.has("isTown") and typeof(entry["isTown"]) != TYPE_BOOL:
				result.errors.append("%s/%s" % [path.get_file(), locationName])
	if holder is Node:
		holder.free()
	return result


## A reward producer is a function that calls the loot entry points. Each must
## read the Trail state so Off-Trail reward payloads stay empty.
func _findUngatedRewardProducers() -> Array:
	var offenders := []
	for rootPath in PRODUCTION_ROOTS:
		for filePath in _gdFiles(rootPath):
			offenders.append_array(_rewardProducerOffenders(filePath.get_file(), _readSource(filePath)))
	offenders.sort()
	return offenders


## Pure per-source detector so the lint can prove it rejects broken fixtures.
func _rewardProducerOffenders(fileName: String, source: String) -> Array:
	var offenders := []
	var bodies := _functionBodies(source)
	for functionName in bodies:
		var body := str(bodies[functionName])
		if _bodyCallsRewardProducer(body) and !_bodyHasTrailGate(body):
			offenders.append("%s::%s" % [fileName, functionName])
	offenders.sort()
	return offenders


func _gdFiles(path: String) -> Array:
	var files := []
	var directory := DirAccess.open(path)
	if directory == null:
		return files
	directory.list_dir_begin()
	var entryName := directory.get_next()
	while entryName != "":
		if directory.current_is_dir():
			files.append_array(_gdFiles(path + "/" + entryName))
		elif entryName.ends_with(".gd"):
			files.append(path + "/" + entryName)
		entryName = directory.get_next()
	directory.list_dir_end()
	return files


func _readSource(path: String) -> String:
	if !FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


## Maps each function name to its source body. Bodies keep their `func` signature
## line so callers can tell a definition apart from a call site.
func _functionBodies(source: String) -> Dictionary:
	var bodies := {}
	var currentName := ""
	var buffer := ""
	for line in source.split("\n"):
		var trimmed := line.strip_edges()
		if trimmed.begins_with("func ") or trimmed.begins_with("static func "):
			if currentName != "":
				bodies[currentName] = buffer
			currentName = _functionName(trimmed)
			buffer = line + "\n"
		elif currentName != "":
			buffer += line + "\n"
	if currentName != "":
		bodies[currentName] = buffer
	return bodies


func _functionName(signature: String) -> String:
	var open := signature.find("(")
	var declaration := signature if open < 0 else signature.substr(0, open)
	var parts := declaration.strip_edges().split(" ", false)
	return str(parts[parts.size() - 1]) if !parts.is_empty() else ""


## Ignores the signature line so a function defining `generateLoot`/`applyLoot`
## is not mistaken for a caller of itself.
func _bodyCallsRewardProducer(body: String) -> bool:
	var lines := body.split("\n")
	for index in range(1, lines.size()):
		for token in REWARD_CALL_TOKENS:
			if lines[index].contains(token):
				return true
	return false


func _bodyHasTrailGate(body: String) -> bool:
	for token in TRAIL_GATE_TOKENS:
		if body.contains(token):
			return true
	return false


## Poker table card-back mapping, production entrance and autoload removal.
func _testPokerContent() -> void:
	print("\n--- Poker content and wallet ---")
	var defaultBack = PokerTableDataScript.DEFAULT_CARD_BACK
	_check(defaultBack is Texture2D and !defaultBack.resource_path.is_empty() and ResourceLoader.exists(defaultBack.resource_path), "the default Poker card back exists")
	_check(defaultBack is Texture2D and defaultBack.resource_path == "res://Assets/Cards/CardBackRed.png", "the default Poker card back is CardBackRed.png")
	var cardBacks: Dictionary = PokerTableDataScript.CARD_BACK_BY_TOWN
	_check(cardBacks.has("Lazysprings") and cardBacks.has("Snakeflats"), "the authored Poker card-back mapping covers Lazysprings and Snakeflats")
	for townIdValue in cardBacks:
		var back = cardBacks[townIdValue]
		_check(back is Texture2D and !str(back.resource_path).is_empty() and ResourceLoader.exists(str(back.resource_path)), "Poker card back for Town '%s' exists" % str(townIdValue))
	_check(PokerTableDataScript.cardBackForTown("Unknown Town") == defaultBack, "an unknown Town uses the Poker red fallback")
	var sceneManagerSource := FileAccess.get_file_as_string("res://Nodes/Scene Manager/SceneManager.gd")
	_check(sceneManagerSource.contains("\"poker\": \"res://Minigames/Poker/Poker.tscn\""), "SceneManager registers the production Poker scene")
	_check(ResourceLoader.exists("res://Minigames/Poker/Poker.tscn"), "the production Poker scene exists")
	_check(!NewGameCoordinatorScript.DOMAIN_ORDER.has("PokerMoney"), "NewGameCoordinator no longer lists PokerMoney")
	_check(ProjectSettings.get_setting("autoload/PokerMoney", null) == null, "the PokerMoney autoload is removed")
	var saloonSource = _readSource("res://Location/Locations/Lazysprings Saloon/Lazysprings Saloon.tscn")
	_check(saloonSource.contains("[node name=\"Poker Table\"") and saloonSource.contains("town_id = \"Lazysprings\""), "the saloon hosts the production Poker table with its Town id")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
