extends Node

## Scene-run validation for Clean Cut
## (Docs/System Design/Iterative/Generated Location Polish.md §12.2, §13).
## The minigame owns timing/results only: bounded deterministic yields, exactly
## one result, held acknowledgement and cancellation before completion. No
## economy writes. Run as TestHerbPicking.tscn.

const HerbPickingScene = preload("res://Minigames/Herb Picking/HerbPicking.tscn")
const QUEST_ID := "bank_robbery"

var failures := 0


func _ready() -> void:
	await _run()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	await _testDeterministicTracks()
	await _testPerfectHarvest()
	await _testPoorHarvest()
	await _testRefusalAcknowledgement()
	await _testCancellation()


func _testDeterministicTracks() -> void:
	print("--- Seeded tracks replay ---")
	var first = await _spawn(101)
	var second = await _spawn(101)
	_check(first._bands == second._bands, "the same seed produces the same cutting bands")
	var other = await _spawn(102)
	_check(first._bands != other._bands, "a different seed produces different bands")
	first.queue_free()
	second.queue_free()
	other.queue_free()
	await get_tree().process_frame


func _testPerfectHarvest() -> void:
	print("\n--- Perfect cuts yield the maximum bounded result ---")
	var moneyBefore: int = int(Party.money)
	var fundBefore: int = QuestFund.getFund(QUEST_ID)
	var pointsBefore: int = int(Locations.minigamePoints["Gathering"])
	var game = await _spawn(55)
	var results := []
	var dismissals := []
	var cancellations := []
	game.finished.connect(func(result): results.append(result))
	game.resultDismissed.connect(func(): dismissals.append(true))
	game.cancelled.connect(func(): cancellations.append(true))
	for index in 4:
		game._marker = float(game._bands[game._cutIndex])
		game._resolveCut()
		if index < 3:
			game._startCut()
	await get_tree().process_frame
	_check(results.size() == 1, "finished is emitted exactly once")
	var result: Dictionary = results[0] if results.size() == 1 else {}
	_check(int(result.get("quality", -1)) == 8, "four perfect cuts reach quality 8")
	_check(int(result.get("quantity", -1)) == 12, "the yield is base 4 + quality 8 = 12")
	_check(str(result.get("herbId", "")) == "golden_alexander", "the result names the herb")
	_check(str(result.get("questId", "")) == QUEST_ID, "the result carries the quest tag")
	_check(str(result.get("sourceId", "")) == "test|source" and str(result.get("sessionId", "")) == "test:session", "the result carries the persistent source identity")
	_check(int(result.get("resultSeed", -1)) == 55, "the result carries its configured track seed")
	_check(is_instance_valid(game) and game.is_inside_tree() and game.visible, "the completed overlay stays open for acknowledgement")
	_check(game._status.text.contains("Quality 8 - 12 units"), "the held overlay shows the bounded quality and quantity")
	_check(game._progress.text.contains("Finalizing"), "the result waits for the owner before offering dismissal")
	game.presentResult(result)
	_check(game._title.text.contains("Golden Alexander"), "the held result names the harvested herb")
	_check(game._status.text.contains("Quality 8 - 12 units"), "owner acceptance keeps the committed values readable")
	_check(game._progress.text.contains("INTERACT to continue"), "owner acceptance prompts for acknowledgement")
	game.presentRefusal("late_refusal")
	_check(game.resultRefusal == "" and game._status.text.contains("Quality 8 - 12 units"), "a presented result cannot be replaced by a refusal")
	game._unhandled_input(_actionEvent("INTERACT"))
	_check(dismissals.size() == 1, "INTERACT acknowledges the result exactly once")
	game._unhandled_input(_actionEvent("INTERACT"))
	_check(dismissals.size() == 1, "a repeated acknowledgement emits nothing")
	game.cancel()
	_check(cancellations.is_empty(), "cancellation cannot replace a completed result")
	game._resolveCut()
	_check(results.size() == 1, "a repeated cut after completion emits nothing")
	_check(int(Party.money) == moneyBefore and QuestFund.getFund(QUEST_ID) == fundBefore, "the minigame never writes money or the fund")
	_check(int(Locations.minigamePoints["Gathering"]) == pointsBefore, "the minigame never writes session points")
	game.queue_free()
	await get_tree().process_frame


func _testPoorHarvest() -> void:
	print("\n--- Poor cuts yield the base amount ---")
	var game = await _spawn(77)
	var results := []
	var dismissals := []
	game.finished.connect(func(result): results.append(result))
	game.resultDismissed.connect(func(): dismissals.append(true))
	for index in 4:
		game._marker = 1.0
		game._resolveCut()
		if index < 3:
			game._startCut()
	await get_tree().process_frame
	var result: Dictionary = results[0] if results.size() == 1 else {}
	_check(int(result.get("quality", -1)) == 0, "missed cuts score no quality")
	_check(int(result.get("quantity", -1)) == 4, "the yield falls back to the base amount")
	game.presentResult(result)
	_check(game._status.text.contains("Quality 0 - 4 units"), "a poor result also stays readable")
	game._gui_input(_mouseClickEvent())
	_check(dismissals.size() == 1, "mouse confirmation acknowledges the result once")
	game.queue_free()
	await get_tree().process_frame


func _testRefusalAcknowledgement() -> void:
	print("\n--- Refused results wait for acknowledgement ---")
	var game = await _spawn(91)
	var results := []
	var dismissals := []
	game.finished.connect(func(result): results.append(result))
	game.resultDismissed.connect(func(): dismissals.append(true))
	for index in 4:
		game._marker = float(game._bands[game._cutIndex])
		game._resolveCut()
		if index < 3:
			game._startCut()
	await get_tree().process_frame
	_check(results.size() == 1, "a refused completion still emits its result once")
	game.presentRefusal("already_harvested")
	_check(game.resultRefusal == "already_harvested", "the refusal reason stays available for diagnostics")
	_check(game._status.text.contains("Harvest unavailable"), "a refusal shows a readable unavailable state")
	_check(game._progress.text.contains("INTERACT to continue"), "a refusal waits for acknowledgement")
	game._unhandled_input(_actionEvent("ui_cancel"))
	_check(dismissals.size() == 1, "ui_cancel acknowledges a refused result once")
	game._unhandled_input(_actionEvent("ui_cancel"))
	_check(dismissals.size() == 1, "a repeated refusal acknowledgement emits nothing")
	game.queue_free()
	await get_tree().process_frame


func _testCancellation() -> void:
	print("\n--- Cancellation consumes nothing ---")
	var game = await _spawn(88)
	var outcomes := { "finished": 0, "cancelled": 0, "dismissed": 0 }
	game.finished.connect(func(_result): outcomes.finished += 1)
	game.cancelled.connect(func(): outcomes.cancelled += 1)
	game.resultDismissed.connect(func(): outcomes.dismissed += 1)
	game._marker = float(game._bands[0])
	game._resolveCut()
	game.cancel()
	await get_tree().process_frame
	_check(outcomes.cancelled == 1 and outcomes.finished == 0, "cancelling before the final cut emits cancelled only")
	game.presentResult({})
	game._unhandled_input(_actionEvent("INTERACT"))
	_check(outcomes.dismissed == 0, "cancellation cannot be acknowledged as a completed result")
	game.cancel()
	_check(outcomes.cancelled == 1, "a repeated cancellation is ignored")
	game.queue_free()
	await get_tree().process_frame


func _actionEvent(action: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _mouseClickEvent() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func _spawn(seedValue: int):
	var game = HerbPickingScene.instantiate()
	game.configure({
		"sourceId": "test|source", "sessionId": "test:session", "herbId": "golden_alexander",
		"questId": QUEST_ID, "seed": seedValue, "baseYield": 4, "maximumQualityBonus": 8,
	})
	add_child(game)
	await get_tree().process_frame
	return game


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
