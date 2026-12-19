extends SceneTree

## Headless validation for the authoritative progression projection
## (Docs/System Design/System Coherence.md §6): the authored table, the derived
## level/rarity/band, the Party level push, the projected item rarity, encounter
## band propagation, save import normalization and New Game reset.
## Run with: godot --headless --script res://Tests/TestProgression.gd

const ProgressionTableScript = preload("res://Data/Progression/ProgressionTable.gd")
const EncounterRequestScript = preload("res://Shootout/EncounterRequest.gd")

const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const PROLOGUE_QUEST := "pistoleros_regroup"
const PROLOGUE_CHAIN := [
	"find_gwyneth", "find_aiyana", "find_manuel", "find_morrison",
	"regroup_pistoleros_of_santa_rose",
]
const BANK_QUEST := "bank_robbery"
const BANK_CHAIN := [
	"arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds",
	"get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats",
	"rob_the_snakeflats_bank", "escape_snakeflats", "return_to_lazysprings",
]
const ENCOUNTER_PATH := "res://Data/Shootout/Encounters/LittlehillApproach.gd"

var failures := 0
var quests: Node
var party: Node


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	quests = root.get_node_or_null("Quests")
	party = root.get_node_or_null("Party")
	_check(quests != null and party != null, "the project autoloads are available")
	if quests == null or party == null:
		quit(1)
		return
	quests.loadCatalog(load(CATALOG_PATH))
	# The 500-money bank objective pays through the Trail-gated reward boundary.
	var locations = root.get_node_or_null("Locations")
	if locations != null:
		locations.enterTown("Lazysprings")
		locations.startTrail()

	_testTableValidation()
	_testFreshProjection()
	_testProgressionDrivesLevel()
	_testItemRarityReadsProjection()
	_testEncounterBand()
	_testImportRecomputesProjection()
	_testResetRestoresBaseline()

	if locations != null:
		locations.endTrail()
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


func _runThrough(questId: String, objectiveIds: Array) -> int:
	quests.startQuest(questId)
	var completed := 0
	for objectiveId in objectiveIds:
		if quests.completeObjective(questId, objectiveId):
			completed += 1
	return completed


## Validates a fixture table and returns its errors.
func _errorsFor(rows: Array) -> Array:
	var table = ProgressionTableScript.new()
	table.data = { "rows": rows }
	var errors := table.validate([PROLOGUE_QUEST, BANK_QUEST])
	table.free()
	return errors

func _testTableValidation() -> void:
	print("\n--- The authored progression table validates ---")
	var table = ProgressionTableScript.new()
	var errors := table.validate([PROLOGUE_QUEST, BANK_QUEST])
	_check(errors.is_empty(), "the production table validates: %s" % [errors])
	_check(table.data.get("rows", []).size() == 3, "the authored ladder ships a base and two main-quest rows")
	table.free()

	print("\n--- The table validation has teeth ---")
	var base := [{ "quest_id": "", "level": 1, "rarity": "common", "band": "early" }]
	_check(_errorsFor(base).is_empty(), "a base-only table validates")
	_check(!_errorsFor([]).is_empty(), "an empty row list is rejected")
	_check(!_errorsFor(base + [{ "quest_id": "missing_quest", "level": 2, "rarity": "common", "band": "early" }]).is_empty(), "an unknown quest id is rejected")
	_check(!_errorsFor(base + [{ "quest_id": PROLOGUE_QUEST, "level": 1, "rarity": "common", "band": "early" }]).is_empty(), "a non-ascending level is rejected")
	_check(!_errorsFor(base + [{ "quest_id": PROLOGUE_QUEST, "level": 2, "rarity": "mythic", "band": "early" }]).is_empty(), "an unauthored rarity is rejected")
	_check(!_errorsFor(base + [{ "quest_id": PROLOGUE_QUEST, "level": 2, "rarity": "common", "band": "ancient" }]).is_empty(), "an unauthored band is rejected")
	_check(!_errorsFor([{ "quest_id": PROLOGUE_QUEST, "level": 2, "rarity": "common", "band": "early" }]).is_empty(), "a missing base row is rejected")


func _testFreshProjection() -> void:
	print("\n--- A fresh session projects the base row ---")
	var projection: Dictionary = quests.getProgression()
	_check(projection == { "level": 1, "rarity": "common", "band": "early" }, "the fresh projection is 1/common/early, got %s" % [projection])
	_check(party.level == 1, "Party starts at the projected level")


func _testProgressionDrivesLevel() -> void:
	print("\n--- Main-quest completion drives the projection ---")
	var completed := _runThrough(PROLOGUE_QUEST, PROLOGUE_CHAIN)
	_check(completed == PROLOGUE_CHAIN.size(), "the prologue chain completes, got %d of %d" % [completed, PROLOGUE_CHAIN.size()])
	var projection: Dictionary = quests.getProgression()
	_check(projection == { "level": 2, "rarity": "uncommon", "band": "early" }, "the prologue projects 2/uncommon/early, got %s" % [projection])
	_check(party.level == 2, "Party follows the projected level, got %d" % party.level)

	completed = _runThrough(BANK_QUEST, BANK_CHAIN)
	_check(completed == BANK_CHAIN.size(), "the bank chain completes, got %d of %d" % [completed, BANK_CHAIN.size()])
	projection = quests.getProgression()
	_check(projection == { "level": 3, "rarity": "rare", "band": "mid" }, "the bank projects 3/rare/mid, got %s" % [projection])
	_check(party.level == 3, "Party follows the bank level, got %d" % party.level)


func _testItemRarityReadsProjection() -> void:
	print("\n--- Rolled items read the projected rarity ---")
	var generator = root.get_node_or_null("ItemGeneration")
	_check(generator != null, "the item generator autoload is available")
	if generator == null:
		return
	_check(generator.rollRarity() == "rare", "rollRarity() returns the projected rarity, got '%s'" % generator.rollRarity())


func _testEncounterBand() -> void:
	print("\n--- Quest encounters carry the projected band ---")
	var options: Dictionary = EncounterRequestScript.questOptions(BANK_QUEST, "rob_the_snakeflats_bank", ENCOUNTER_PATH, "wild_west")
	_check(str((options.progression as Dictionary).band) == "mid", "an unauthored band resolves the projection, got %s" % [options.progression])
	var authored: Dictionary = EncounterRequestScript.questOptions(BANK_QUEST, "rob_the_snakeflats_bank", ENCOUNTER_PATH, "wild_west", "late")
	_check(str((authored.progression as Dictionary).band) == "late", "an authored band wins over the projection")


func _testImportRecomputesProjection() -> void:
	print("\n--- Import recomputes the projection instead of trusting the payload ---")
	var snapshot: Dictionary = quests.exportState()
	_check(snapshot.get("currentMainQuestLevel") == { "level": 3, "rarity": "rare" }, "the snapshot carries the derived level, got %s" % [snapshot.get("currentMainQuestLevel")])

	var stale: Dictionary = snapshot.duplicate(true)
	stale.currentMainQuestLevel = { "level": 9, "rarity": "common" }
	_check(bool(quests.importState(stale).get("success", false)), "a payload with a stale level still imports")
	_check(quests.getProgression().level == 3, "the import recomputes level 3 from the completed quests, got %d" % quests.getProgression().level)
	_check(party.level == 3, "the recomputed level still reaches Party, got %d" % party.level)

	var unauthored: Dictionary = snapshot.duplicate(true)
	unauthored.currentMainQuestLevel = { "level": 3, "rarity": "mythic" }
	_check(str(quests.importState(unauthored).get("reason", "")) == "invalid_state", "an unauthored rarity is rejected")
	_check(quests.getProgression() == { "level": 3, "rarity": "rare", "band": "mid" }, "a rejected payload leaves the projection untouched")


func _testResetRestoresBaseline() -> void:
	print("\n--- New Game restores the base projection ---")
	quests.resetForNewGame()
	_check(quests.getProgression() == { "level": 1, "rarity": "common", "band": "early" }, "New Game projects the base row")
	_check(party.level == 1, "New Game restores the Party level, got %d" % party.level)
