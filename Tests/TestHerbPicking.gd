extends Node

## Scene-run validation for Clean Cut
## (Docs/System Design/Iterative/Generated Location Polish.md §12.2, §13).
## The minigame owns timing/results only: bounded deterministic yields, exactly
## one result, held acknowledgement and cancellation before completion. No
## economy writes. Run as TestHerbPicking.tscn.

const HerbPickingScene = preload("res://Minigames/Herb Picking/HerbPicking.tscn")
const QUEST_ID := "bank_robbery"

var failures := 0
var _initial_time_scale := 1.0


func _ready() -> void:
	_initial_time_scale = Engine.time_scale
	await _run()
	Engine.time_scale = _initial_time_scale
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	await _testPresentationBasics()
	await _testCutFeedback()
	await _testOpeningPause()
	await _testCutSpeedup()
	await _testDeterministicTracks()
	await _testPerfectHarvest()
	await _testHarvestWithoutOwner()
	await _testPoorHarvest()
	await _testRefusalAcknowledgement()
	await _testCancellation()


func _testPresentationBasics() -> void:
	print("--- Presentation basics ---")
	var game = await _spawn(101)
	_check(str(game._title.text) == "Golden Alexander", "the title shows the plant name only")
	_check(game._title.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "the title is centred")
	_check(str(game._status.text).is_empty(), "no interaction helper text is shown")
	_check(!str(game._prompt.text).contains("Cut "), "no cut counter is shown")
	var track: ColorRect = game._track
	var good: ColorRect = game._goodBand
	var perfect: ColorRect = game._perfectBand
	var centre: float = float(game._bands[0])
	var width: float = track.size.x
	_check(is_equal_approx(good.size.x, 0.22 * width), "the good band spans the good window")
	_check(is_equal_approx(perfect.size.x, 0.10 * width), "the perfect band spans the perfect window")
	_check(is_equal_approx(good.position.x, (centre - 0.11) * width), "the good band sits on the seeded centre")
	_check(is_equal_approx(perfect.position.x, (centre - 0.05) * width), "the perfect band sits on the seeded centre")
	_check(is_equal_approx(good.position.y, 0.0) and is_equal_approx(perfect.position.y, 0.0), "both bands start at the track top")
	_check(is_equal_approx(good.size.y, track.size.y) and is_equal_approx(perfect.size.y, track.size.y), "both bands fill the track height")
	_check(perfect.position.x >= good.position.x and perfect.position.x + perfect.size.x <= good.position.x + good.size.x, "the perfect band is inset in the good band")
	_check(good.color.is_equal_approx(Color(0.45, 0.78, 0.32)) and perfect.color.is_equal_approx(Color(0.97, 0.84, 0.3)), "good is green and great is yellow")
	_check(game._markerRect.color.is_equal_approx(Color(0.97, 0.95, 0.88)), "the marker contrasts with both bands")
	_check(is_equal_approx(game._markerRect.position.x, track.position.x), "the marker starts at the track's left edge")
	_check(game._herbArt.visible and !game._harvestIcons.visible and !game._harvestCount.visible, "the harvest presentation stays hidden while cutting")
	_check(game._herbArt.texture != null and game._herbArt.texture.get_width() == game._herbArt.texture.get_height(), "the close-up shows one herb, not an animation strip")
	game.queue_free()
	await get_tree().process_frame


func _testCutFeedback() -> void:
	print("\n--- Cut feedback ---")
	var poor = await _spawn(101)
	var poorCentre: float = float(poor._bands[0])
	poor._marker = 0.0 if poorCentre > 0.5 else 1.0
	poor._resolveCut()
	await get_tree().process_frame
	var poorFeedback := _feedbackNodes(poor)
	_check(poorFeedback.size() == 1, "a cut spawns exactly one feedback label")
	_check(poorFeedback.size() == 1 and str(poorFeedback[0].text) == "Poor cut", "a missed cut is labelled poor")
	_check(poorFeedback.size() == 1 and poorFeedback[0].modulate.is_equal_approx(poor._markerRect.color), "poor feedback uses the marker colour")
	_check(poor.burstCount() == 0 and !poor._hitBurst.emitting, "a missed cut triggers no hit particles")
	var perfect = await _spawn(101)
	var perfectHitX: float = perfect._markerRect.position.x + perfect._markerRect.size.x / 2.0
	perfect._marker = float(perfect._bands[0])
	perfect._resolveCut()
	await get_tree().process_frame
	var perfectFeedback := _feedbackNodes(perfect)
	_check(perfectFeedback.size() == 1, "a scoring cut spawns exactly one feedback label")
	_check(perfectFeedback.size() == 1 and str(perfectFeedback[0].text) == "Perfect cut", "a centred cut is labelled perfect")
	_check(perfectFeedback.size() == 1 and perfectFeedback[0].modulate.is_equal_approx(perfect._perfectBand.color), "perfect feedback uses the great-band colour")
	_check(perfectFeedback.size() == 1 and is_equal_approx(perfectFeedback[0].position.x + perfectFeedback[0].size.x / 2.0, perfectHitX), "the feedback floats from the hit position")
	_check(perfect.burstCount() == 1, "a scoring cut bursts hit particles")
	_check(perfect._hitBurst.color.is_equal_approx(perfect._perfectBand.color), "the burst is tinted by quality")
	_check(is_equal_approx(perfect._hitBurst.position.x, perfectHitX), "the burst lands on the hit position")
	_check(perfect._hitBurst.one_shot and perfect._hitBurst.lifetime > 0.0, "the authored burst is a finite one-shot")
	var good = await _spawn(101)
	var goodCentre: float = float(good._bands[0])
	good._marker = clampf(goodCentre + 0.08, 0.0, 1.0)
	good._resolveCut()
	await get_tree().process_frame
	var goodFeedback := _feedbackNodes(good)
	_check(goodFeedback.size() == 1 and str(goodFeedback[0].text) == "Good cut", "an edge-of-centre cut is labelled good")
	_check(goodFeedback.size() == 1 and goodFeedback[0].modulate.is_equal_approx(good._goodBand.color), "good feedback uses the good-band colour")
	_check(good.burstCount() == 1 and good._hitBurst.color.is_equal_approx(good._goodBand.color), "a good cut bursts in the good colour")
	await get_tree().create_timer(0.9).timeout
	_check(_feedbackNodes(perfect).is_empty() and _feedbackNodes(good).is_empty(), "feedback labels free themselves")
	poor.queue_free()
	perfect.queue_free()
	good.queue_free()
	await get_tree().process_frame


func _testOpeningPause() -> void:
	print("\n--- Opening pause ---")
	var priorScale = Engine.time_scale
	Engine.time_scale = minf(priorScale, 0.25)
	var game = await _spawn(96)
	_check(game._playing and !game._sweeping, "the first cut arms without sweeping")
	_check(game._countdown.visible and str(game._countdown.text) == "3", "the opening countdown starts at three")
	game._gui_input(_mouseClickEvent())
	game._unhandled_input(_actionEvent("INTERACT"))
	_check(game._scores.is_empty(), "clicks and INTERACT during the pause resolve nothing")
	await get_tree().create_timer(0.55).timeout
	_check(str(game._countdown.text) == "2", "the countdown steps down to two")
	_check(is_equal_approx(game._marker, 0.0) and !game._sweeping, "the marker holds through the pause")
	await get_tree().create_timer(0.5).timeout
	_check(str(game._countdown.text) == "1", "the countdown steps down to one")
	await get_tree().create_timer(0.6).timeout
	_check(game._sweeping and !game._countdown.visible, "the countdown clears when the sweep starts")
	_check(game._marker > 0.0, "the marker moves once sweeping")
	game._marker = float(game._bands[0])
	game._unhandled_input(_actionEvent("INTERACT"))
	_check(game._scores.size() == 1, "input resolves the cut once the sweep starts")
	Engine.time_scale = priorScale
	if game != null and is_instance_valid(game):
		game.queue_free()
	await get_tree().process_frame


func _testCutSpeedup() -> void:
	print("\n--- Cut speed-up ---")
	var game = await _spawn(101)
	var first: float = game._cutDuration()
	_check(is_equal_approx(first, game.CUT_DURATION), "the first cut uses the base marker duration")
	game._marker = float(game._bands[0])
	game._resolveCut()
	game._startCut()
	var second: float = game._cutDuration()
	_check(is_equal_approx(second, first * game.CUT_SPEEDUP), "the second cut scales by the speed-up factor")
	game._marker = float(game._bands[1])
	game._resolveCut()
	game._startCut()
	var third: float = game._cutDuration()
	_check(is_equal_approx(third, second * game.CUT_SPEEDUP) and third < second, "each later cut sweeps faster")
	game.queue_free()
	await get_tree().process_frame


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
	_check(str(game._status.text).is_empty(), "the completed cut clears the result line until the owner answers")
	_check(game._prompt.text.is_empty(), "the result waits for the owner without a prompt")
	_check(!game._herbArt.visible and game._harvestCount.visible and game._harvestIcons.visible, "the harvest presentation starts with the last cut")
	_check(game._track.visible and game._track.modulate.a > 0.0, "the bar starts fading instead of vanishing")
	game.presentResult(result)
	_check(game._title.text.contains("Golden Alexander"), "the held result names the harvested herb")
	_check(str(game._status.text) == "Quality 8", "owner acceptance keeps the committed quality readable")
	_check(game._prompt.text.contains("INTERACT to continue"), "owner acceptance prompts for acknowledgement")
	_check(!game._herbArt.visible and game._harvestCount.visible and game._harvestIcons.visible, "the harvest presentation replaces the static close-up")
	var counted: bool = await _awaitPresentation(game)
	_check(counted, "the harvest count-up completes")
	_check(str(game._harvestCount.text) == "12", "the centred amount reaches the committed quantity")
	_check(game._harvestIcons.get_child_count() == 12, "one herb icon accumulates per harvested unit")
	_check(game._harvestIcons.get_child(0).texture.get_width() == game._harvestIcons.get_child(0).texture.get_height(), "each harvest icon shows a single herb frame")
	_check(game._harvestCount.scale.is_equal_approx(Vector2.ONE), "the pulse settles back to full size")
	_check(!game._track.visible and !game._markerRect.visible, "the bar finishes fading after the last cut")
	game.presentRefusal("late_refusal")
	_check(game.resultRefusal == "" and str(game._status.text) == "Quality 8", "a presented result cannot be replaced by a refusal")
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


func _testHarvestWithoutOwner() -> void:
	print("\n--- Harvest presentation without an owner ---")
	var game = await _spawn(55)
	for index in 4:
		game._marker = float(game._bands[game._cutIndex])
		game._resolveCut()
		if index < 3:
			game._startCut()
	var counted: bool = await _awaitPresentation(game)
	_check(counted and str(game._harvestCount.text) == "12", "the harvest counts up without an owner response")
	_check(game._harvestIcons.get_child_count() == 12, "the harvest icons accumulate without an owner response")
	_check(str(game._status.text).is_empty() and str(game._prompt.text).is_empty(), "the prompt still waits for the owner")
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
	_check(str(game._status.text) == "Quality 0", "a poor result also stays readable")
	var counted: bool = await _awaitPresentation(game)
	_check(counted and str(game._harvestCount.text) == "4" and game._harvestIcons.get_child_count() == 4, "the base harvest counts up four herbs")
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
	_check(game._prompt.text.contains("INTERACT to continue"), "a refusal waits for acknowledgement")
	_check(!game._harvestIcons.visible and !game._harvestCount.visible, "a refusal shows no harvest amount or icons")
	_check(game.isResultPresentationComplete(), "a refused result needs no count-up")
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
	_check(!game.isResultPresentationComplete(), "cancellation never presents a harvest")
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


func _awaitPresentation(game, timeoutSeconds := 2.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeoutSeconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if game.isResultPresentationComplete():
			return true
		await get_tree().process_frame
	return false


func _feedbackNodes(game) -> Array:
	var found := []
	for child in game.get_children():
		if str(child.name).begins_with("CutFeedback"):
			found.append(child)
	return found


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
