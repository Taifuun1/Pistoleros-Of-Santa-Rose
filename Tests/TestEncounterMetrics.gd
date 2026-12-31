extends Node

## Headless encounter measurement driver (Docs/System Design/System Coherence.md)
## Runs the real Shootout scene and its
## production managers — loadout, targeting, Cylinder, effects, turns and AI —
## with only the player side substituted by a driver loop that skips the
## presentation waits. Party membership/formation is prepared only to resolve the
## production four-member player team; no loot or save state is touched, and the
## production result handler is disconnected before driving. Run as
## TestEncounterMetrics.tscn.

const ShootoutScene = preload("res://Shootout/Shootout.tscn")
const PartyEncounterProjectorScript = preload("res://Globals/PartyEncounterProjector.gd")
const WildWestRaidersScript = preload("res://Data/Shootout/Encounters/WildWestRaiders.gd")
const BASELINE_PATH := "res://Tests/EncounterMetricsBaseline.json"
const MAX_TURNS := 400

var failures := 0


func _ready() -> void:
	for memberKey in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
		Party.recruitMember(memberKey)
	Party.formation = ["Gwyneth Remington", "Walker Langley", "Aiyana", "Manuel Cárdenas"]
	await _run()
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var wildWestRaidersHolder = WildWestRaidersScript.new()
	var wildWestRaiders: Dictionary = wildWestRaidersHolder.data
	wildWestRaidersHolder.free()
	var showdownDuel := {
		"name": "Metrics Duel", "kind": "showdown", "flavor": "High Noon",
		"background": str(wildWestRaiders.get("background", "")),
		"playerTeamMode": "authored",
		"winCondition": { "type": "rout" },
		"teams": {
			"player team": { "Named People": { "Walker Langley": { "positions": [2] } } },
			"enemy team": { "Bandits": { "Kipley Pistolero": { "positions": [2] } } },
		},
	}

	print("\n--- Determinism: the same seed replays the same encounter ---")
	var first := await measureEncounter(wildWestRaiders, 20261117, MAX_TURNS, "wild_west")
	var replay := await measureEncounter(wildWestRaiders, 20261117, MAX_TURNS, "wild_west")
	_check(not bool(first.get("guardTripped", true)), "WildWestRaiders terminates inside the turn budget (%s turns, %s rounds)" % [str(first.get("turns")), str(first.get("rounds"))])
	_check(str(first.get("outcome", "")) in ["victory", "vamoose"], "the fight reports a real outcome, got '%s'" % str(first.get("outcome")))
	_check(first == replay, "the same seed and request replay identical metrics")

	print("\n--- Baseline fixture: stored metrics stay reproducible ---")
	var baseline := _readBaseline()
	var baselineRun: Dictionary = baseline.get("wildWestRaiders", {})
	if baselineRun.is_empty():
		# First run on a fresh checkout: record the fixture from the verified
		# replay above rather than asserting a handpicked outcome.
		baselineRun = first.duplicate(true)
		baseline["wildWestRaiders"] = baselineRun
		var file := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(baseline, "  "))
			file.close()
		print("NOTE: recorded a new metric baseline from seed %s" % str(baselineRun.get("seed", "?")))
	_check(not baselineRun.is_empty(), "the machine-readable baseline exists")
	_check(str(baselineRun.get("encounter", "")) == "Wild West Raiders" and int(baselineRun.get("seed", -1)) >= 0, "the baseline records real source data")
	var measured := await measureEncounter(wildWestRaiders, int(baselineRun.get("seed", 20261117)), MAX_TURNS, "wild_west")
	_check(measured == baselineRun, "the baseline replays exactly")

	print("\n--- Commit 17 fixture: the new classes field real loadouts ---")
	var kipleyWildsWaylayScript = preload("res://Data/Shootout/Encounters/KipleyWildsWaylay.gd")
	var kipleyWildsWaylayHolder = kipleyWildsWaylayScript.new()
	var kipleyWildsWaylay: Dictionary = kipleyWildsWaylayHolder.data
	kipleyWildsWaylayHolder.free()
	var waylayPath := "res://Data/Shootout/Encounters/KipleyWildsWaylay.gd"
	var firstWaylay := await measureEncounter(kipleyWildsWaylay, 20261119, MAX_TURNS, "kipley_wilds", waylayPath)
	_check(not bool(firstWaylay.get("guardTripped", true)), "KipleyWildsWaylay terminates inside the turn budget (%s turns, %s rounds)" % [str(firstWaylay.get("turns")), str(firstWaylay.get("rounds"))])
	_check(str(firstWaylay.get("outcome", "")) in ["victory", "vamoose"], "the bandit fight reports a real outcome, got '%s'" % str(firstWaylay.get("outcome")))
	var waylayReplay := await measureEncounter(kipleyWildsWaylay, 20261119, MAX_TURNS, "kipley_wilds", waylayPath)
	_check(firstWaylay == waylayReplay, "the same seed replays the bandit fight identically")
	var baselineWaylay: Dictionary = baseline.get("kipleyWildsWaylay", {})
	if baselineWaylay.is_empty():
		# First run on a fresh checkout: record the fixture from the verified
		# replay above rather than asserting a handpicked outcome.
		baselineWaylay = firstWaylay.duplicate(true)
		baseline["kipleyWildsWaylay"] = baselineWaylay
		var file := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(baseline, "  "))
			file.close()
		print("NOTE: recorded a new Kipley Wilds metric fixture from seed %s" % str(baselineWaylay.get("seed", "?")))
	var measuredWaylay := await measureEncounter(kipleyWildsWaylay, int(baselineWaylay.get("seed", 20261119)), MAX_TURNS, "kipley_wilds", waylayPath)
	_check(measuredWaylay == baselineWaylay, "the Kipley Wilds fixture replays exactly")

	print("\n--- Commit 20: the measurement batch covers Cassidy Hills ---")
	var cassidyStandoffScript = preload("res://Data/Shootout/Encounters/CassidyHillsStandoff.gd")
	var cassidyStandoffHolder = cassidyStandoffScript.new()
	var cassidyStandoff: Dictionary = cassidyStandoffHolder.data
	cassidyStandoffHolder.free()
	var cassidyStandoffPath := "res://Data/Shootout/Encounters/CassidyHillsStandoff.gd"
	var firstCassidyStandoff := await measureEncounter(cassidyStandoff, 20261122, MAX_TURNS, "cassidy_hills", cassidyStandoffPath)
	_check(not bool(firstCassidyStandoff.get("guardTripped", true)), "CassidyHillsStandoff terminates inside the turn budget (%s turns, %s rounds)" % [str(firstCassidyStandoff.get("turns")), str(firstCassidyStandoff.get("rounds"))])
	_check(str(firstCassidyStandoff.get("outcome", "")) in ["victory", "vamoose"], "the Cassidy Hills standoff reports a real outcome, got '%s'" % str(firstCassidyStandoff.get("outcome")))
	var cassidyStandoffReplay := await measureEncounter(cassidyStandoff, 20261122, MAX_TURNS, "cassidy_hills", cassidyStandoffPath)
	_check(firstCassidyStandoff == cassidyStandoffReplay, "the same seed replays the Cassidy Hills standoff identically")
	var baselineCassidyStandoff: Dictionary = baseline.get("cassidyHillsStandoff", {})
	if baselineCassidyStandoff.is_empty():
		# First run on a fresh checkout: record the fixture from the verified
		# replay above rather than asserting a handpicked outcome.
		baselineCassidyStandoff = firstCassidyStandoff.duplicate(true)
		baseline["cassidyHillsStandoff"] = baselineCassidyStandoff
		var file := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(baseline, "  "))
			file.close()
		print("NOTE: recorded a new Cassidy Hills standoff fixture from seed %s" % str(baselineCassidyStandoff.get("seed", "?")))
	var measuredCassidyStandoff := await measureEncounter(cassidyStandoff, int(baselineCassidyStandoff.get("seed", 20261122)), MAX_TURNS, "cassidy_hills", cassidyStandoffPath)
	_check(measuredCassidyStandoff == baselineCassidyStandoff, "the Cassidy Hills standoff fixture replays exactly")

	var cassidyPatrolScript = preload("res://Data/Shootout/Encounters/CassidyHillsPatrol.gd")
	var cassidyPatrolHolder = cassidyPatrolScript.new()
	var cassidyPatrol: Dictionary = cassidyPatrolHolder.data
	cassidyPatrolHolder.free()
	var cassidyPatrolPath := "res://Data/Shootout/Encounters/CassidyHillsPatrol.gd"
	var cassidyBatch := []
	for seedValue in [41, 42, 43]:
		cassidyBatch.append(await measureEncounter(cassidyPatrol, seedValue, MAX_TURNS, "cassidy_hills", cassidyPatrolPath))
	_check(cassidyBatch.size() == 3 and not cassidyBatch.any(func(entry): return bool(entry.get("guardTripped", true))), "every batched Cassidy Hills fight terminates on its own")
	for entry in cassidyBatch:
		_check(str(entry.get("encounterPath", "")) == cassidyPatrolPath and str(entry.get("zoneId", "")) == "cassidy_hills", "each Cassidy Hills batch row records its request path and Zone")

	print("\n--- Phase D item 5: the Oakley Peak fixtures ---")
	var oakleyStandoffScript = preload("res://Data/Shootout/Encounters/OakleyPeakStandoff.gd")
	var oakleyStandoffHolder = oakleyStandoffScript.new()
	var oakleyStandoff: Dictionary = oakleyStandoffHolder.data
	oakleyStandoffHolder.free()
	var oakleyStandoffPath := "res://Data/Shootout/Encounters/OakleyPeakStandoff.gd"
	var firstOakleyStandoff := await measureEncounter(oakleyStandoff, 20261221, MAX_TURNS, "oakley_peak", oakleyStandoffPath)
	_check(not bool(firstOakleyStandoff.get("guardTripped", true)), "OakleyPeakStandoff terminates inside the turn budget (%s turns, %s rounds)" % [str(firstOakleyStandoff.get("turns")), str(firstOakleyStandoff.get("rounds"))])
	_check(str(firstOakleyStandoff.get("outcome", "")) in ["victory", "vamoose"], "the Oakley Peak standoff reports a real outcome, got '%s'" % str(firstOakleyStandoff.get("outcome")))
	var oakleyStandoffReplay := await measureEncounter(oakleyStandoff, 20261221, MAX_TURNS, "oakley_peak", oakleyStandoffPath)
	_check(firstOakleyStandoff == oakleyStandoffReplay, "the same seed replays the Oakley Peak standoff identically")
	var baselineOakleyStandoff: Dictionary = baseline.get("oakleyPeakStandoff", {})
	if baselineOakleyStandoff.is_empty():
		baselineOakleyStandoff = firstOakleyStandoff.duplicate(true)
		baseline["oakleyPeakStandoff"] = baselineOakleyStandoff
		var oakleyFile := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if oakleyFile != null:
			oakleyFile.store_string(JSON.stringify(baseline, "  "))
			oakleyFile.close()
		print("NOTE: recorded a new Oakley Peak metric fixture from seed %s" % str(baselineOakleyStandoff.get("seed", "?")))
	var measuredOakleyStandoff := await measureEncounter(oakleyStandoff, int(baselineOakleyStandoff.get("seed", 20261221)), MAX_TURNS, "oakley_peak", oakleyStandoffPath)
	_check(measuredOakleyStandoff == baselineOakleyStandoff, "the Oakley Peak standoff fixture replays exactly")

	var oakleyPatrolScript = preload("res://Data/Shootout/Encounters/OakleyPeakPatrol.gd")
	var oakleyPatrolHolder = oakleyPatrolScript.new()
	var oakleyPatrol: Dictionary = oakleyPatrolHolder.data
	oakleyPatrolHolder.free()
	var oakleyPatrolPath := "res://Data/Shootout/Encounters/OakleyPeakPatrol.gd"
	var oakleyBatch := []
	for seedValue in [51, 52, 53]:
		oakleyBatch.append(await measureEncounter(oakleyPatrol, seedValue, MAX_TURNS, "oakley_peak", oakleyPatrolPath))
	_check(oakleyBatch.size() == 3 and not oakleyBatch.any(func(entry): return bool(entry.get("guardTripped", true))), "every batched Oakley Peak fight terminates on its own")
	for entry in oakleyBatch:
		_check(str(entry.get("encounterPath", "")) == oakleyPatrolPath and str(entry.get("zoneId", "")) == "oakley_peak", "each Oakley Peak batch row records its request path and Zone")

	print("\n--- Phase D item 5: the Urie Prairie fixtures ---")
	var urieStandoffScript = preload("res://Data/Shootout/Encounters/UriePrairieStandoff.gd")
	var urieStandoffHolder = urieStandoffScript.new()
	var urieStandoff: Dictionary = urieStandoffHolder.data
	urieStandoffHolder.free()
	var urieStandoffPath := "res://Data/Shootout/Encounters/UriePrairieStandoff.gd"
	var firstUrieStandoff := await measureEncounter(urieStandoff, 20261222, MAX_TURNS, "urie_prairie", urieStandoffPath)
	_check(not bool(firstUrieStandoff.get("guardTripped", true)), "UriePrairieStandoff terminates inside the turn budget (%s turns, %s rounds)" % [str(firstUrieStandoff.get("turns")), str(firstUrieStandoff.get("rounds"))])
	_check(str(firstUrieStandoff.get("outcome", "")) in ["victory", "vamoose"], "the Urie Prairie standoff reports a real outcome, got '%s'" % str(firstUrieStandoff.get("outcome")))
	var urieStandoffReplay := await measureEncounter(urieStandoff, 20261222, MAX_TURNS, "urie_prairie", urieStandoffPath)
	_check(firstUrieStandoff == urieStandoffReplay, "the same seed replays the Urie Prairie standoff identically")
	var baselineUrieStandoff: Dictionary = baseline.get("uriePrairieStandoff", {})
	if baselineUrieStandoff.is_empty():
		baselineUrieStandoff = firstUrieStandoff.duplicate(true)
		baseline["uriePrairieStandoff"] = baselineUrieStandoff
		var urieFile := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if urieFile != null:
			urieFile.store_string(JSON.stringify(baseline, "  "))
			urieFile.close()
		print("NOTE: recorded a new Urie Prairie metric fixture from seed %s" % str(baselineUrieStandoff.get("seed", "?")))
	var measuredUrieStandoff := await measureEncounter(urieStandoff, int(baselineUrieStandoff.get("seed", 20261222)), MAX_TURNS, "urie_prairie", urieStandoffPath)
	_check(measuredUrieStandoff == baselineUrieStandoff, "the Urie Prairie standoff fixture replays exactly")

	var uriePatrolScript = preload("res://Data/Shootout/Encounters/UriePrairiePatrol.gd")
	var uriePatrolHolder = uriePatrolScript.new()
	var uriePatrol: Dictionary = uriePatrolHolder.data
	uriePatrolHolder.free()
	var uriePatrolPath := "res://Data/Shootout/Encounters/UriePrairiePatrol.gd"
	var urieBatch := []
	for seedValue in [61, 62, 63]:
		urieBatch.append(await measureEncounter(uriePatrol, seedValue, MAX_TURNS, "urie_prairie", uriePatrolPath))
	_check(urieBatch.size() == 3 and not urieBatch.any(func(entry): return bool(entry.get("guardTripped", true))), "every batched Urie Prairie fight terminates on its own")
	for entry in urieBatch:
		_check(str(entry.get("encounterPath", "")) == uriePatrolPath and str(entry.get("zoneId", "")) == "urie_prairie", "each Urie Prairie batch row records its request path and Zone")

	print("\n--- Phase D item 5: the Tillhill Marsh fixtures ---")
	var tillhillStandoffScript = preload("res://Data/Shootout/Encounters/TillhillMarshStandoff.gd")
	var tillhillStandoffHolder = tillhillStandoffScript.new()
	var tillhillStandoff: Dictionary = tillhillStandoffHolder.data
	tillhillStandoffHolder.free()
	var tillhillStandoffPath := "res://Data/Shootout/Encounters/TillhillMarshStandoff.gd"
	var firstTillhillStandoff := await measureEncounter(tillhillStandoff, 20261223, MAX_TURNS, "tillhill_marsh", tillhillStandoffPath)
	_check(not bool(firstTillhillStandoff.get("guardTripped", true)), "TillhillMarshStandoff terminates inside the turn budget (%s turns, %s rounds)" % [str(firstTillhillStandoff.get("turns")), str(firstTillhillStandoff.get("rounds"))])
	_check(str(firstTillhillStandoff.get("outcome", "")) in ["victory", "vamoose"], "the Tillhill Marsh standoff reports a real outcome, got '%s'" % str(firstTillhillStandoff.get("outcome")))
	var tillhillStandoffReplay := await measureEncounter(tillhillStandoff, 20261223, MAX_TURNS, "tillhill_marsh", tillhillStandoffPath)
	_check(firstTillhillStandoff == tillhillStandoffReplay, "the same seed replays the Tillhill Marsh standoff identically")
	var baselineTillhillStandoff: Dictionary = baseline.get("tillhillMarshStandoff", {})
	if baselineTillhillStandoff.is_empty():
		baselineTillhillStandoff = firstTillhillStandoff.duplicate(true)
		baseline["tillhillMarshStandoff"] = baselineTillhillStandoff
		var tillhillFile := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if tillhillFile != null:
			tillhillFile.store_string(JSON.stringify(baseline, "  "))
			tillhillFile.close()
		print("NOTE: recorded a new Tillhill Marsh metric fixture from seed %s" % str(baselineTillhillStandoff.get("seed", "?")))
	var measuredTillhillStandoff := await measureEncounter(tillhillStandoff, int(baselineTillhillStandoff.get("seed", 20261223)), MAX_TURNS, "tillhill_marsh", tillhillStandoffPath)
	_check(measuredTillhillStandoff == baselineTillhillStandoff, "the Tillhill Marsh standoff fixture replays exactly")

	var tillhillPatrolScript = preload("res://Data/Shootout/Encounters/TillhillMarshPatrol.gd")
	var tillhillPatrolHolder = tillhillPatrolScript.new()
	var tillhillPatrol: Dictionary = tillhillPatrolHolder.data
	tillhillPatrolHolder.free()
	var tillhillPatrolPath := "res://Data/Shootout/Encounters/TillhillMarshPatrol.gd"
	var tillhillBatch := []
	for seedValue in [71, 72, 73]:
		tillhillBatch.append(await measureEncounter(tillhillPatrol, seedValue, MAX_TURNS, "tillhill_marsh", tillhillPatrolPath))
	_check(tillhillBatch.size() == 3 and not tillhillBatch.any(func(entry): return bool(entry.get("guardTripped", true))), "every batched Tillhill Marsh fight terminates on its own")
	for entry in tillhillBatch:
		_check(str(entry.get("encounterPath", "")) == tillhillPatrolPath and str(entry.get("zoneId", "")) == "tillhill_marsh", "each Tillhill Marsh batch row records its request path and Zone")

	print("\n--- Commit 21: the boss fixture ---")
	var bossScript = preload("res://Data/Shootout/Encounters/WyattGarrettShowdown.gd")
	var bossHolder = bossScript.new()
	var bossEncounter: Dictionary = bossHolder.data
	bossHolder.free()
	var bossPath := "res://Data/Shootout/Encounters/WyattGarrettShowdown.gd"
	var firstBoss := await measureEncounter(bossEncounter, 20261123, MAX_TURNS, "wild_west", bossPath)
	_check(not bool(firstBoss.get("guardTripped", true)), "the boss fight terminates inside the turn budget (%s turns, %s rounds)" % [str(firstBoss.get("turns")), str(firstBoss.get("rounds"))])
	_check(str(firstBoss.get("outcome", "")) == "victory", "the party wins the boss showdown, got '%s'" % str(firstBoss.get("outcome")))
	var bossHealth: Dictionary = firstBoss.get("remainingHealth", {})
	var bossActorHealth: Dictionary = bossHealth.get("Wyatt Garrett0", {})
	_check(!bossActorHealth.is_empty() and int(bossActorHealth.get("hp", 0)) > 0, "the fight ends on the half-HP break-off with the boss still standing, got %s" % [bossActorHealth])
	var deputyHealth: Dictionary = bossHealth.get("Deputy0", {})
	_check(!deputyHealth.is_empty() and int(deputyHealth.get("hp", 0)) > 0, "the break-off leaves the second enemy standing (non-rout), got %s" % [deputyHealth])
	var bossReplay := await measureEncounter(bossEncounter, 20261123, MAX_TURNS, "wild_west", bossPath)
	_check(firstBoss == bossReplay, "the same seed replays the boss fight identically")
	var baselineBoss: Dictionary = baseline.get("wyattGarrettShowdown", {})
	if baselineBoss.is_empty():
		# First run on a fresh checkout: record the fixture from the verified
		# replay above rather than asserting a handpicked outcome.
		baselineBoss = firstBoss.duplicate(true)
		baseline["wyattGarrettShowdown"] = baselineBoss
		var bossFile := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if bossFile != null:
			bossFile.store_string(JSON.stringify(baseline, "  "))
			bossFile.close()
		print("NOTE: recorded a new boss fixture from seed %s" % str(baselineBoss.get("seed", "?")))
	var measuredBoss := await measureEncounter(bossEncounter, int(baselineBoss.get("seed", 20261123)), MAX_TURNS, "wild_west", bossPath)
	_check(measuredBoss == baselineBoss, "the boss fixture replays exactly")

	print("\n--- Commit 18: the measurement batch covers the new Zone ---")
	var kipleyWildsStandoffScript = preload("res://Data/Shootout/Encounters/KipleyWildsStandoff.gd")
	var kipleyWildsStandoffHolder = kipleyWildsStandoffScript.new()
	var kipleyWildsStandoff: Dictionary = kipleyWildsStandoffHolder.data
	kipleyWildsStandoffHolder.free()
	var standoffPath := "res://Data/Shootout/Encounters/KipleyWildsStandoff.gd"
	var firstStandoff := await measureEncounter(kipleyWildsStandoff, 20261121, MAX_TURNS, "kipley_wilds", standoffPath)
	_check(not bool(firstStandoff.get("guardTripped", true)), "KipleyWildsStandoff terminates inside the turn budget (%s turns, %s rounds)" % [str(firstStandoff.get("turns")), str(firstStandoff.get("rounds"))])
	_check(str(firstStandoff.get("outcome", "")) in ["victory", "vamoose"], "the standoff reports a real outcome, got '%s'" % str(firstStandoff.get("outcome")))
	var standoffReplay := await measureEncounter(kipleyWildsStandoff, 20261121, MAX_TURNS, "kipley_wilds", standoffPath)
	_check(firstStandoff == standoffReplay, "the same seed replays the standoff identically")
	var baselineStandoff: Dictionary = baseline.get("kipleyWildsStandoff", {})
	if baselineStandoff.is_empty():
		# First run on a fresh checkout: record the fixture from the verified
		# replay above rather than asserting a handpicked outcome.
		baselineStandoff = firstStandoff.duplicate(true)
		baseline["kipleyWildsStandoff"] = baselineStandoff
		var file := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(baseline, "  "))
			file.close()
		print("NOTE: recorded a new Kipley Wilds standoff fixture from seed %s" % str(baselineStandoff.get("seed", "?")))
	var measuredStandoff := await measureEncounter(kipleyWildsStandoff, int(baselineStandoff.get("seed", 20261121)), MAX_TURNS, "kipley_wilds", standoffPath)
	_check(measuredStandoff == baselineStandoff, "the Kipley Wilds standoff fixture replays exactly")

	var kipleyWildsPatrolScript = preload("res://Data/Shootout/Encounters/KipleyWildsPatrol.gd")
	var kipleyWildsPatrolHolder = kipleyWildsPatrolScript.new()
	var kipleyWildsPatrol: Dictionary = kipleyWildsPatrolHolder.data
	kipleyWildsPatrolHolder.free()
	var patrolPath := "res://Data/Shootout/Encounters/KipleyWildsPatrol.gd"
	var kipleyWildsBatch := []
	for seedValue in [31, 32, 33]:
		kipleyWildsBatch.append(await measureEncounter(kipleyWildsPatrol, seedValue, MAX_TURNS, "kipley_wilds", patrolPath))
	_check(kipleyWildsBatch.size() == 3 and not kipleyWildsBatch.any(func(entry): return bool(entry.get("guardTripped", true))), "every batched Kipley Wilds fight terminates on its own")
	for entry in kipleyWildsBatch:
		_check(str(entry.get("encounterPath", "")) == patrolPath and str(entry.get("zoneId", "")) == "kipley_wilds", "each Kipley Wilds batch row records its request path and Zone")

	print("\n--- Batch with a max-turn guard ---")
	var batch := []
	for seedValue in [11, 12, 13]:
		batch.append(await measureEncounter(wildWestRaiders, seedValue, MAX_TURNS, "wild_west"))
	_check(batch.size() == 3 and not batch.any(func(entry): return bool(entry.get("guardTripped", true))), "every batched fight terminates on its own")
	var guarded := await measureEncounter(wildWestRaiders, 11, 1, "wild_west")
	_check(int(guarded.get("turns", 0)) == 1 and bool(guarded.get("guardTripped", false)), "the explicit max-turn guard terminates the driver")

	print("\n--- Metrics carry real source data ---")
	for entry in batch:
		_check(str(entry.get("encounterPath", "")).ends_with("WildWestRaiders.gd") and str(entry.get("zoneId", "")) == "wild_west", "each metric row records its request path and Zone")
		_check(int(entry.get("hits", -1)) >= 0 and int(entry.get("knockdowns", -1)) >= 0, "each metric row records combat counters")
		_check(not (entry.get("remainingHealth", {}) as Dictionary).is_empty(), "each metric row records remaining health")

	print("\n--- Profiles measurably differ (commit 13) ---")
	var dustupChoices := await sampleChoices(wildWestRaiders, 6)
	var showdownChoices := await sampleChoices(showdownDuel, 6)
	_check(int(showdownChoices.get("total", 0)) > 0 and showdownChoices.size() == 2, "the Showdown profile always takes one deterministic best act, got %s" % [showdownChoices])
	_check(int(dustupChoices.get("total", 0)) > 0 and dustupChoices.size() > 2, "the wide Dust-up profile spreads its candidates, got %s" % [dustupChoices])
	_check(dustupChoices.size() > showdownChoices.size(), "the profiles produce measurably different decision distributions")

	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		printerr("%d CHECK(S) FAILED" % failures)


## Drives one full fight with the production turn sequence, minus presentation.
func measureEncounter(encounterData: Dictionary, seedValue: int, maxTurns: int, zoneId: String, encounterPath := "res://Data/Shootout/Encounters/WildWestRaiders.gd") -> Dictionary:
	var shootout = ShootoutScene.instantiate()
	shootout.autoInit = false
	add_child(shootout)
	await get_tree().process_frame
	var metrics := {
		"seed": seedValue,
		"encounter": str(encounterData.get("name", "")),
		"kind": str(encounterData.get("kind", "dustup")),
		"encounterPath": encounterPath,
		"zoneId": zoneId,
		"source": "measurement_driver",
	}
	shootout.combatRng = RandomNumberGenerator.new()
	shootout.combatRng.seed = seedValue
	shootout.encounterSeed = seedValue
	if shootout.turnManager.battleEnded.is_connected(shootout._on_battle_ended):
		shootout.turnManager.battleEnded.disconnect(shootout._on_battle_ended)
	var winningSide := [""]
	shootout.turnManager.battleEnded.connect(func(side): winningSide[0] = str(side))
	var resolved: Dictionary = PartyEncounterProjectorScript.projectEncounter(encounterData, Party.getFightFormation())
	_check(not resolved.is_empty(), "metric fixture '%s' resolves a player team" % str(metrics.encounter))
	metrics["teams"] = shootout.actorSpawnPlan(resolved.get("teams", {})).map(func(entry): return str(entry.name))
	shootout.init(encounterData, false)
	var turnResult := await driveFight(shootout, maxTurns)
	metrics["outcome"] = "guard_tripped" if bool(turnResult.guarded) else ("victory" if str(winningSide[0]) == Shootout.TEAM_PLAYER else "vamoose")
	metrics["guardTripped"] = turnResult.guarded
	metrics["turns"] = int(turnResult.turns)
	metrics["rounds"] = int(turnResult.rounds)
	metrics["hits"] = int(turnResult.hits)
	metrics["knockdowns"] = int(turnResult.knockdowns)
	metrics["remainingHealth"] = turnResult.remainingHealth
	shootout.queue_free()
	await shootout.tree_exited
	return metrics


## One production turn: start hooks, the AI chooser, the real resolver and the
## turn/round bookkeeping. No mechanic is reimplemented here.
func driveFight(shootout, maxTurns: int) -> Dictionary:
	var turnManager = shootout.turnManager
	var turns := 0
	var hits := 0
	var knockdowns := 0
	while not turnManager.battleOver and turns < maxTurns:
		turns += 1
		var actorName := str(turnManager.currentActorName())
		var actor = shootout.getActor(actorName)
		if actor == null:
			turnManager.turnOrder.erase(actorName)
			continue
		shootout.effectManager.onTurnStart(actorName)
		if int(actor.hp) <= 0:
			if bool(turnManager.checkActorDead(actor)):
				knockdowns += 1
			turnManager.checkBattleEnd()
			if turnManager.battleOver:
				break
			_advanceTurn(shootout)
			continue
		shootout.rodeoManager.trigger(Shootout.RODEO_TRIGGER_TURN_START, { "actor": actor })
		# The driver substitutes for the player with the production chooser.
		var act: Dictionary = shootout.enemyAI.chooseAct(actorName)
		var resolved := []
		if act.is_empty():
			pass
		elif str(act.get("type", "")) == Shootout.ACT_TYPE_REPOSITION:
			var delta := -1 if str(act.get("direction", "")) == "forward" else 1
			shootout.repositionActor(actor, turnManager.getActorPosition(actor.name) + delta)
		else:
			var targets = shootout.targetNamesToActors(act.get("targetNames", []))
			if targets.is_empty():
				var primary = shootout.getActor(str(act.get("targetName", "")))
				if primary != null:
					targets = [primary]
			if targets.is_empty() and shootout.targetingManager.isMultiTargetAct(act):
				var anchor: String = shootout.enemyAI.firstLegalTarget(act, actorName, shootout.targetingManager)
				if anchor != "":
					for expandedName in shootout.targetingManager.expandTargets(act, anchor, actorName):
						var found = shootout.getActor(str(expandedName))
						if found != null:
							targets.append(found)
			var hpBefore := {}
			for targetActor in targets:
				if targetActor != null:
					hpBefore[targetActor] = int(targetActor.hp)
			resolved = shootout.resolveActTargetSet(str(act.get("type", "")), str(act.get("name", "")), actor, targets)
			for targetActor in resolved:
				if int(targetActor.hp) < int(hpBefore.get(targetActor, 0)):
					hits += 1
		shootout.effectManager.onTurnEnd(actorName)
		for targetActor in resolved:
			if bool(turnManager.checkActorDead(targetActor)):
				knockdowns += 1
		turnManager.checkBattleEnd()
		if turnManager.battleOver:
			break
		_advanceTurn(shootout)
	var remaining := {}
	var registry = turnManager.get("shootoutActors")
	if registry is Dictionary:
		for actorSide in registry:
			for actorName in registry[actorSide]:
				var fighter = shootout.getActor(str(actorName))
				if fighter != null:
					remaining[str(actorName)] = { "hp": int(fighter.hp), "mxHp": int(fighter.mxHp) }
	return {
		"guarded": turns >= maxTurns and not turnManager.battleOver,
		"turns": turns,
		"rounds": int(turnManager.roundNumber),
		"hits": hits,
		"knockdowns": knockdowns,
		"remainingHealth": remaining,
	}


func _advanceTurn(shootout) -> void:
	var turnManager = shootout.turnManager
	turnManager.advanceTurn()
	if turnManager.turnOrder.is_empty():
		shootout.rodeoManager.trigger(Shootout.RODEO_TRIGGER_ROUND_END)
		shootout.effectManager.onRoundEnd()
		turnManager.createTurnOrder()
		shootout.rodeoManager.trigger(Shootout.RODEO_TRIGGER_ROUND_START)
		shootout.effectManager.onRoundStart()
		shootout.checkForEffectDeaths()
		turnManager.checkBattleEnd()


## Samples the produced act distribution of the spawned profiled actor without
## running the fight: re-seed between draws, choose with the production AI.
func sampleChoices(encounterData: Dictionary, draws: int) -> Dictionary:
	var shootout = ShootoutScene.instantiate()
	shootout.autoInit = false
	add_child(shootout)
	await get_tree().process_frame
	shootout.init(encounterData, false)
	var choices := { "total": 0 }
	var enemyNames: Array = shootout.turnManager.shootoutActors.get("enemy team", {}).keys()
	if enemyNames.is_empty():
		shootout.queue_free()
		await shootout.tree_exited
		return choices
	var actorName := str(enemyNames[0])
	for i in draws:
		shootout.combatRng = RandomNumberGenerator.new()
		shootout.combatRng.seed = 7000 + i
		var act: Dictionary = shootout.enemyAI.chooseAct(actorName)
		var actName := str(act.get("name", act.get("type", ""))) + "->" + str(act.get("targetName", ""))
		choices[actName] = int(choices.get(actName, 0)) + 1
		choices["total"] = int(choices["total"]) + 1
	shootout.queue_free()
	await shootout.tree_exited
	return choices


func _readBaseline() -> Dictionary:
	if not FileAccess.file_exists(BASELINE_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(BASELINE_PATH))
	if !(parsed is Dictionary):
		return {}
	# JSON has no int type: coerce the numeric counters of every fixture row
	# back so the comparison is against the measured integer metrics.
	var baseline: Dictionary = parsed
	for fixtureName in baseline.keys():
		var run: Dictionary = baseline[fixtureName] if baseline[fixtureName] is Dictionary else {}
		if run.is_empty():
			continue
		for key in ["seed", "turns", "rounds", "hits", "knockdowns"]:
			run[key] = int(run.get(key, 0))
		var remaining: Dictionary = run.get("remainingHealth", {})
		for actorName in remaining:
			if remaining[actorName] is Dictionary:
				(remaining[actorName] as Dictionary)["hp"] = int((remaining[actorName] as Dictionary).get("hp", 0))
				(remaining[actorName] as Dictionary)["mxHp"] = int((remaining[actorName] as Dictionary).get("mxHp", 0))
		run["remainingHealth"] = remaining
		baseline[fixtureName] = run
	return baseline
