extends Node

## Scene-run validation for the shared mandatory event modal and held outcomes.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const PlayerScene = preload("res://Actors/Overworld/PlayerOverworldActor.tscn")
const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")


class FakeMusic:
	extends RefCounted
	var pushes := 0
	var pops := 0
	var lastTrack := ""

	func push_music(track, _fadeSeconds := -1.0) -> void:
		pushes += 1
		lastTrack = str(track)

	func pop_music(_fadeSeconds := -1.0) -> void:
		pops += 1


var failures := 0
var sceneManager: Node
var popup: Control
var player: Node2D
var music := FakeMusic.new()
var inventorySignals := 0
var moneySignals := 0


func _ready() -> void:
	Party.inventoryChanged.connect(func(): inventorySignals += 1)
	Party.moneyChanged.connect(func(): moneySignals += 1)
	_resetDomains()
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	sceneManager.currentSceneKey = "overworld"
	popup = sceneManager.eventPopup
	popup.configure(Events, sceneManager._pauseCoordinator, music)
	player = PlayerScene.instantiate()
	player.position = Vector2(100, 100)
	add_child(player)
	await get_tree().process_frame
	await _run()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	await _testMandatoryModalAndHeldLoot()
	_testThreeChoiceNavigation()
	_testEncounterWaitsForContinue()
	_testRejectedEncounterStaysHeld()
	_testExistingOutcomeKindsDispatchOnContinue()
	_testSequenceOutcomeHeldAndRefused()
	_testResourceLossOutcome()
	await _testCapacityRefusalManageAndRetry()
	_testLeaveRewardPreservesInventory()
	await _testViewportLayouts()
	await _testRealInputFlow()


func _testMandatoryModalAndHeldLoot() -> void:
	print("--- Shared popup: pause, no dismissal, held loot ---")
	Party.inventory = []
	Party.money = 25
	var started: Dictionary = _startEvent(_lootEvent(), {})
	_check(started.success and popup.visible and popup.isOpen, "a started event opens the shared popup")
	_check(get_tree().paused, "opening acquires tree pause through the shared coordinator")
	_check(sceneManager.isEventOpen() and !sceneManager.canOpenJournal(), "the event blocks Journal access")
	sceneManager.toggleJournal()
	_check(!sceneManager.journal.isOpen, "direct Journal toggling is rejected while the event is open")
	_check(!_hasButtonText("Close"), "the choice view has no Close button")
	_check(_choice_buttons().size() == 2, "both choices are authored as reusable buttons")
	_check(music.pushes == 1 and music.pops == 0, "the opening view pushes event music once")

	var before: Vector2 = player.position
	Input.action_press("MOVE_RIGHT")
	for _frame in 4:
		await get_tree().physics_frame
	Input.action_release("MOVE_RIGHT")
	_check(player.position.distance_to(before) < 0.001, "the paused tree prevents the wagon from moving")
	_parse_action("ui_cancel")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(Events.isActive() and popup.visible and get_tree().paused, "ui_cancel cannot dismiss the event or release pause")

	var firstChoice: Button = _choice_buttons()[0]
	firstChoice.pressed.emit()
	var held: Dictionary = Events.getView()
	_check(str(held.get("state", "")) == EventSession.RESULT_HELD, "the terminal choice displays a held result")
	_check(popup.resultSummary.visible and popup.resultSummary.text.contains("You take the satchel."), "the authored outcome text is visible")
	_check(popup.continueButton.visible and !popup.continueButton.disabled, "Continue is the only enabled result action")
	_check(Party.money == 25 and Party.inventory.is_empty(), "no money or items move before Continue")
	_check(popup.choiceList.get_child_count() == 0 and !popup.choiceList.visible, "choice controls are replaced by the held result")
	_check(!popup.manageInventoryButton.visible and !popup.leaveRewardButton.visible, "inventory recovery actions stay hidden before a capacity refusal")
	_check(music.pushes == 1, "step/result re-rendering does not push music again")

	popup.continueButton.pressed.emit()
	_check(Party.money == 36 and Party.inventory.size() == 1, "Continue dispatches the retained outcome once")
	_check(!Events.isActive() and !popup.visible and !get_tree().paused, "successful acknowledgement closes the modal and restores the tree")
	_check(music.pushes == 1 and music.pops == 1, "closing pops the event music exactly once")


func _testThreeChoiceNavigation() -> void:
	print("\n--- Three-choice presentation ---")
	_resetDomains()
	var pushedBefore := music.pushes
	var poppedBefore := music.pops
	_check(_startEvent(_threeStepEvent(), {}).success, "a three-choice event starts")
	_check(Events.getView().step_number == 1 and popup.descriptionLabel.text == "Step one.", "the first step is rendered")
	_press_choice("continue")
	_check(Events.getView().step_number == 2 and popup.descriptionLabel.text == "Step two.", "the first next_step renders step two")
	_press_choice("continue")
	_check(Events.getView().step_number == 3 and popup.descriptionLabel.text == "Step three.", "the second next_step renders step three")
	_check(music.pushes == pushedBefore + 1 and music.pops == poppedBefore, "navigation keeps the single music push")
	_press_choice("finish")
	_check(Events.isResultHeld() and popup.resultSummary.text.contains("Finished."), "step three holds its terminal outcome")
	_check(popup.continueButton.visible and popup.continueButton.disabled == false, "Continue is visible and enabled for the terminal result")
	popup.continueButton.pressed.emit()
	_check(!Events.isActive() and !popup.visible and !get_tree().paused, "acknowledging the chained event closes the modal")
	_check(music.pushes == pushedBefore + 1 and music.pops == poppedBefore + 1, "the chained event balances music once")


func _testEncounterWaitsForContinue() -> void:
	print("\n--- Encounter launches only after Continue ---")
	_resetDomains()
	var launches := []
	var launch := func(request): launches.append(request); return true
	var started: Dictionary = _startEvent(_encounterEvent(), { "launchEncounter": launch })
	_check(started.success and popup.visible, "the encounter event opens")
	_press_choice("apply")
	_check(Events.isResultHeld() and launches.is_empty(), "choosing the Shootout option does not launch it")
	_check(popup.resultSummary.text.contains("A Shootout will begin."), "the held result describes the pending Shootout")
	_check(Party.money == 25 and Party.inventory.is_empty(), "holding an encounter changes no Party state")
	popup.continueButton.pressed.emit()
	_check(launches.size() == 1 and launches[0].isValid(), "Continue launches one validated encounter request")
	_check(launches.size() == 1 and launches[0].source == "overworld_event", "the request keeps its overworld event source")
	_check(!Events.isActive() and !popup.visible and !get_tree().paused, "accepted launch closes and unpauses the popup presentation")
	_check(music.pushes == music.pops, "the encounter hand-off balances event music")


func _testRejectedEncounterStaysHeld() -> void:
	print("\n--- Rejected launch remains readable and retryable ---")
	_resetDomains()
	var launch := func(_request): return false
	_check(_startEvent(_encounterEvent(), { "launchEncounter": launch }).success, "the rejection event opens")
	_press_choice("apply")
	popup.continueButton.pressed.emit()
	_check(Events.isResultHeld() and Events.isActive(), "a rejected launch keeps the result held")
	_check(popup.visible and get_tree().paused, "the popup remains open and paused after refusal")
	_check(popup.refusalText.visible and popup.refusalText.text.contains("launch_failed"), "the launch refusal is readable")
	_check(music.pushes == music.pops + 1, "refusal keeps the event music alive")
	Events.cancelActive()
	_check(!popup.visible and !get_tree().paused and music.pushes == music.pops, "cancelling the refused event releases all presentation ownership")


func _testResourceLossOutcome() -> void:
	print("\n--- Resource loss is prepared, held and committed atomically ---")
	_resetDomains()
	var catalog = ItemCatalogScript.new()
	Party.addItems([catalog.makeStackable("pelt", 2)])
	var lossEvent := _singleOutcome("loss_test", {
		"kind": "resource_loss",
		"resources": [{ "definition_id": "pelt", "quantity": 1 }],
	})
	_check(_startEvent(lossEvent, {}).success, "a resource loss event opens")
	_check(Events.getView().choices[0].available, "an affordable resource loss is selectable")
	_press_choice("apply")
	_check(Events.isResultHeld() and Party.getResourceQuantity("pelt") == 2, "resource loss is deferred while its result is held")
	_check(Events.getView().outcome_summary.has("Lose 1 resource(s)."), "the held view summarizes the resource cost")
	popup.continueButton.pressed.emit()
	_check(Party.getResourceQuantity("pelt") == 1 and !Events.isActive(), "Continue removes exactly the authored resources once")

	_resetDomains()
	_check(_startEvent(lossEvent, {}).success, "the resource loss event opens without stock")
	_check(!Events.getView().choices[0].available and Events.getView().choices[0].reason == "insufficient_resources", "an unaffordable resource loss is disabled in CHOOSING")
	_press_choice("apply")
	_check(Events.getState() == EventSession.CHOOSING, "an unavailable resource loss cannot become a held result")
	Events.cancelActive()


func _testCapacityRefusalManageAndRetry() -> void:
	print("\n--- Capacity refusal, Inventory recovery and retry ---")
	_resetDomains()
	_fillInventory()
	var pushedBefore := music.pushes
	var poppedBefore := music.pops
	_check(_startEvent(_lootEvent(), {}).success, "the loot event opens against a full inventory")
	_press_choice("take")
	_check(Events.isResultHeld() and popup.continueButton.visible, "the fitting check has not run while the result is held")
	var before: Dictionary = Party.exportState()
	var invSignalsBefore := inventorySignals
	var moneySignalsBefore := moneySignals
	popup.continueButton.pressed.emit()
	_check(Events.isResultHeld() and Events.getView().refusal_reason == "insufficient_capacity", "Continue reports a held capacity refusal")
	_check(Party.exportState() == before and inventorySignals == invSignalsBefore and moneySignals == moneySignalsBefore, "capacity refusal changes no money, item, id or signal")
	_check(popup.visible and popup.refusalText.visible and popup.refusalText.text.contains("Inventory full"), "the full-space warning is visible")
	_check(popup.manageInventoryButton.visible and popup.leaveRewardButton.visible, "Manage Inventory and Leave Reward become available after refusal")
	_check(popup.manageInventoryButton.is_visible_in_tree() and popup.leaveRewardButton.is_visible_in_tree(), "both recovery controls are shown in the action row")
	_check(music.pushes == pushedBefore + 1 and music.pops == poppedBefore, "refusal keeps the modal and music open")

	popup.manageInventoryButton.pressed.emit()
	_check(sceneManager._eventInventoryOpen and sceneManager.journal.isOpen, "Manage Inventory opens the Journal")
	_check(sceneManager.journal.selectedTabId == "inventory", "the Journal opens directly on Inventory")
	_check(!popup.visible and popup.isOpen and Events.isResultHeld(), "the event stays held while the popup is suspended")
	_check(get_tree().paused and music.pushes == pushedBefore + 1 and music.pops == poppedBefore, "nested Inventory keeps shared pause and event music")
	var dropped: Dictionary = Party.dropItem("filler_0", 1)
	_check(dropped.success and Party.inventory.size() == 23, "the player frees one inventory slot through the canonical drop command")
	await get_tree().process_frame
	sceneManager.closeEventInventory()
	await get_tree().process_frame
	_check(!sceneManager.journal.isOpen and popup.visible and Events.isResultHeld(), "closing Inventory restores the same held result")
	_check(popup.refusalText.visible and popup.manageInventoryButton.visible and popup.leaveRewardButton.visible, "the retry controls remain available after returning")
	popup.continueButton.pressed.emit()
	_check(Party.money == 36 and Party.inventory.size() == 24, "retry grants the full reward after capacity is freed")
	var paregoricFound := false
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == "paregoric":
			paregoricFound = true
	_check(paregoricFound, "the granted item is the authored reward")
	_check(!Events.isActive() and !popup.visible and !get_tree().paused, "successful retry closes the event and releases pause")
	_check(music.pushes == pushedBefore + 1 and music.pops == poppedBefore + 1, "successful retry balances music once")


func _testLeaveRewardPreservesInventory() -> void:
	print("\n--- Leave Reward abandons only the incoming bundle ---")
	_resetDomains()
	_fillInventory()
	var pushedBefore := music.pushes
	var poppedBefore := music.pops
	_check(_startEvent(_lootEvent(), {}).success, "the loot event opens for abandonment")
	_press_choice("take")
	var before: Dictionary = Party.exportState()
	var invSignalsBefore := inventorySignals
	var moneySignalsBefore := moneySignals
	var inventoryBeforeResolve: Array = Party.inventory.duplicate(true)
	var moneyBeforeResolve := int(Party.money)
	var nextIdBeforeResolve := int(Party._nextInstanceNumber)
	var injuryBeforeResolve := {}
	for key in Party.party:
		if Party.party[key] is Dictionary:
			injuryBeforeResolve[key] = int(Party.party[key].get("injuryDamage", 0))
	popup.continueButton.pressed.emit()
	_check(Events.isResultHeld() and Events.getView().refusal_reason == "insufficient_capacity", "capacity refusal enables abandonment")
	_check(popup.leaveRewardButton.visible and popup.leaveRewardButton.disabled == false, "Leave Reward is enabled")
	popup.leaveRewardButton.pressed.emit()
	_check(!Events.isActive() and !popup.visible and !get_tree().paused, "Leave Reward resolves and closes the event")
	_check(Party.inventory == inventoryBeforeResolve and int(Party.money) == moneyBeforeResolve and int(Party._nextInstanceNumber) == nextIdBeforeResolve, "Leave Reward preserves every existing item, money and identifier counter")
	for key in injuryBeforeResolve:
		_check(int(Party.party[key].get("injuryDamage", -1)) == int(injuryBeforeResolve[key]), "Leave Reward preserves journey injury for %s" % str(key))
	_check(Party.exportState() == before or int(Supplies.wagonDamageLevel) > 0, "Leave Reward mutates Party only through the resolved Supply Kilter wagon/MxHP projection")
	_check(inventorySignals == invSignalsBefore and moneySignals == moneySignalsBefore, "Leave Reward emits no inventory or money mutation signal")
	_check(music.pushes == pushedBefore + 1 and music.pops == poppedBefore + 1, "Leave Reward balances event music")
	_check(Events.getState() == EventSession.CLOSED, "the event session closes as abandoned")


func _testExistingOutcomeKindsDispatchOnContinue() -> void:
	print("\n--- Existing outcome kinds dispatch through held results ---")
	_resetDomains()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	_check(_startEvent(_singleOutcome("injury_test", { "kind": "injury", "amount": 3 }), {}).success, "an injury event opens")
	_press_choice("apply")
	_check(Events.isResultHeld() and int(Party.party["Walker Langley"]["injuryDamage"]) == 0, "injury is deferred while the result is held")
	popup.continueButton.pressed.emit()
	_check(int(Party.party["Walker Langley"]["injuryDamage"]) == 3, "Continue applies the canonical injury outcome once")

	_resetDomains()
	_check(_startEvent(_singleOutcome("recover_test", { "kind": "recover", "amount": 2 }), {}).success, "a recovery event opens")
	Party.party["Walker Langley"]["injuryDamage"] = 3
	_press_choice("apply")
	_check(Events.isResultHeld() and int(Party.party["Walker Langley"]["injuryDamage"]) == 3, "recovery is deferred while the result is held")
	popup.continueButton.pressed.emit()
	_check(int(Party.party["Walker Langley"]["injuryDamage"]) == 1, "Continue applies the canonical recovery outcome once")

	_resetDomains()
	var changes := []
	var changeScene := func(scene): changes.append(scene.duplicate(true)); return { "success": true, "reason": "" }
	var sceneOutcome := { "kind": "scene", "sceneKey": "pregenerated_location", "location": "Lazysprings", "isTown": true, "playerPosition": Vector2i(320, 320) }
	_check(_startEvent(_singleOutcome("scene_test", sceneOutcome), { "changeScene": changeScene }).success, "a scene event opens")
	_press_choice("apply")
	_check(Events.isResultHeld() and changes.is_empty(), "a scene transition is deferred while the result is held")
	popup.continueButton.pressed.emit()
	_check(changes.size() == 1 and changes[0].location == "Lazysprings", "Continue performs the typed scene transition once")

	_resetDomains()
	var questCatalog = load("res://Data/Quests/QuestCatalog.tres")
	_check(questCatalog != null and Quests.loadCatalog(questCatalog), "the quest catalog loads for event dispatch")
	Quests.resetForNewGame()
	var questOutcome := { "kind": "quest", "action": "start", "quest_id": "pistoleros_regroup" }
	_check(_startEvent(_singleOutcome("quest_test", questOutcome), {}).success, "a quest event opens")
	_press_choice("apply")
	_check(Events.isResultHeld() and !Quests.isQuestKnown("pistoleros_regroup"), "quest progress waits while the result is held")
	popup.continueButton.pressed.emit()
	_check(Quests.isQuestKnown("pistoleros_regroup"), "Continue routes the quest action through Quests")


func _testSequenceOutcomeHeldAndRefused() -> void:
	print("\n--- Sequence outcomes hold, summarize and recover ---")
	_resetDomains()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	var launches := []
	var launch := func(request): launches.append(request); return true
	var sequenceEvent := _singleOutcome("sequence_combat", {
		"kind": "sequence",
		"outcomes": [
			{ "kind": "injury", "amount": 2 },
			{ "kind": "loot", "money": 5 },
			{ "kind": "encounter", "encounter": "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd", "zoneId": "kipley_wilds" },
		],
	})
	_check(_startEvent(sequenceEvent, { "launchEncounter": launch }).success, "a sequence event opens")
	_check(Events.getView().choices[0].available, "the sequence choice is selectable")
	_press_choice("apply")
	var held: Dictionary = Events.getView()
	_check(Events.isResultHeld(), "the sequence choice becomes a held result")
	_check(
		int(Party.party["Walker Langley"]["injuryDamage"]) == 0 and Party.money == 25 and launches.is_empty(),
		"holding a sequence leaves Party state and Shootout launch untouched"
	)
	_check(
		(
			held.outcome_summary.has("Suffer 2 injury.")
			and held.outcome_summary.has("Gain $5.")
			and held.outcome_summary.has("A Shootout will begin.")
		),
		"the held summary lists every sequence child in order"
	)
	popup.continueButton.pressed.emit()
	_check(
		(
			int(Party.party["Walker Langley"]["injuryDamage"]) == 2
			and Party.money == 30
			and launches.size() == 1
			and !Events.isActive()
		),
		"Continue commits the sequence side effects and launches once"
	)

	_resetDomains()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	var retryLaunches := []
	var retryResults := [false, true]
	var retryLaunch := func(request):
		retryLaunches.append(request)
		return bool(retryResults[retryLaunches.size() - 1])
	var retryEvent := _singleOutcome("sequence_retry", {
		"kind": "sequence",
		"outcomes": [
			{ "kind": "injury", "amount": 2 },
			{ "kind": "encounter", "encounter": "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd", "zoneId": "kipley_wilds" },
		],
	})
	_check(_startEvent(retryEvent, { "launchEncounter": retryLaunch }).success, "the sequence retry event opens")
	_press_choice("apply")
	popup.continueButton.pressed.emit()
	_check(
		(
			Events.isResultHeld()
			and Events.getView().refusal_reason == "launch_failed"
			and int(Party.party["Walker Langley"]["injuryDamage"]) == 2
			and retryLaunches.size() == 1
		),
		"a refused sequence launch keeps the injury applied once and the result held"
	)
	popup.continueButton.pressed.emit()
	_check(
		(
			!Events.isActive()
			and int(Party.party["Walker Langley"]["injuryDamage"]) == 2
			and retryLaunches.size() == 2
		),
		"Continue retries only the refused Shootout child without reapplying the injury"
	)

	_resetDomains()
	_fillInventory()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	var refusalEvent := _singleOutcome("sequence_refusal", {
		"kind": "sequence",
		"outcomes": [
			{ "kind": "loot", "money": 5, "items": [{ "kind": "item", "definition_id": "paregoric", "quantity": 1 }] },
			{ "kind": "injury", "amount": 2 },
		],
	})
	_check(_startEvent(refusalEvent, {}).success, "the capacity-refusal sequence opens")
	_press_choice("apply")
	popup.continueButton.pressed.emit()
	_check(
		Events.getView().refusal_reason == "insufficient_capacity",
		"a full inventory refuses the whole sequence transaction"
	)
	_check(
		Party.money == 25 and Party.inventory.size() == 24 and int(Party.party["Walker Langley"]["injuryDamage"]) == 0,
		"sequence capacity refusal applies neither loot nor injury"
	)
	_check(
		popup.manageInventoryButton.visible and popup.leaveRewardButton.visible,
		"sequence capacity refusal exposes Manage Inventory and Leave Reward"
	)
	popup.leaveRewardButton.pressed.emit()
	_check(
		!Events.isActive() and int(Party.party["Walker Langley"]["injuryDamage"]) == 0,
		"Leave Reward closes the sequence without applying its non-loot children"
	)


func _testViewportLayouts() -> void:
	print("\n--- 640x360 popup layout contract ---")
	var viewport_rect := Rect2(Vector2.ZERO, popup.get_viewport_rect().size)
	_check(viewport_rect.size == Vector2(640, 360), "the layout fixture runs at the authored 640x360 viewport, got %s" % str(viewport_rect.size))

	_resetDomains()
	_check(_startEvent(_longDescriptionEvent(), {}).success, "the long-description three-choice event opens")
	await _settle_layout()
	var panel: Control = popup.get_node("PanelContainer")
	var scroll: ScrollContainer = popup.get_node("PanelContainer/VBox/ContentMargin/ContentScroll")
	_assert_rect_inside_rect("long-description panel", panel, viewport_rect)
	var buttons := _choice_buttons()
	_check(buttons.size() == 3, "the long event renders all three choice buttons")
	_check(popup.descriptionLabel.autowrap_mode != TextServer.AUTOWRAP_OFF, "long descriptions wrap inside their column")
	_assert_rect_horizontally_inside("long description", popup.descriptionLabel, panel)
	_assert_rect_inside("content scroller", scroll, panel)
	var previous_bottom := -INF
	for index in buttons.size():
		var button: Button = buttons[index]
		_check(button.size.y >= button.custom_minimum_size.y, "choice %d keeps its authored row height" % index)
		_assert_rect_horizontally_inside("choice %d" % index, button, scroll)
		_check(button.get_global_rect().position.y >= previous_bottom - 0.5, "choice %d does not overlap the previous row" % index)
		previous_bottom = button.get_global_rect().end.y
	var content: Control = popup.get_node("PanelContainer/VBox/ContentMargin/ContentScroll/EventContent")
	_check(content.size.y > scroll.size.y, "the long description overflows vertically into the scroll area")
	var vbar := scroll.get_v_scroll_bar()
	_check(vbar.visible and vbar.max_value > vbar.page, "the vertical scrollbar exposes the overflow")
	scroll.scroll_vertical = int(ceil(vbar.max_value))
	await _settle_layout()
	var last_button: Button = buttons[buttons.size() - 1]
	var clip_rect: Rect2 = scroll.get_global_rect()
	_check(last_button.get_global_rect().end.y <= clip_rect.end.y + 1.0 and last_button.get_global_rect().position.y >= clip_rect.position.y - 1.0, "scrolling reaches the third choice inside the popup")
	Events.cancelActive()
	await _settle_layout()

	_resetDomains()
	_check(_startEvent(_modifierSummaryEvent(), {}).success, "the modifier-summary event opens")
	await _settle_layout()
	_press_choice("apply")
	await _settle_layout()
	var held_view: Dictionary = Events.getView()
	_check(popup.resultSummary.visible and popup.resultSummary.text.contains("Gain Steady Hands for 2 completed Shootout(s)."), "the held result shows the modifier summary")
	_check(str(held_view.get("result_text", "")).length() > 80, "the modifier fixture carries a long result description")
	_assert_rect_inside("modifier result summary", popup.resultSummary, panel)
	_assert_rect_inside("modifier action row", popup.actionRow, panel)
	_assert_rect_inside("modifier Continue action", popup.continueButton, popup.actionRow)
	_check(popup.resultSummary.get_global_rect().end.y <= popup.actionRow.get_global_rect().position.y + 0.5, "the modifier summary stays above the action row")
	_check(!popup.manageInventoryButton.visible and !popup.leaveRewardButton.visible, "ordinary modifier results keep only Continue")
	Events.cancelActive()
	await _settle_layout()

	_resetDomains()
	_fillInventory()
	_check(_startEvent(_lootEvent(), {}).success, "the capacity-refusal layout event opens")
	await _settle_layout()
	_press_choice("take")
	await _settle_layout()
	popup.continueButton.pressed.emit()
	await _settle_layout()
	_check(popup.refusalText.visible and popup.refusalText.text.contains("Inventory full."), "the capacity refusal warning is visible")
	_check(popup.continueButton.visible and popup.manageInventoryButton.visible and popup.leaveRewardButton.visible, "all three result actions are available after capacity refusal")
	_assert_rect_inside("capacity result summary", popup.resultSummary, panel)
	_assert_rect_inside("capacity refusal text", popup.refusalText, panel)
	_assert_rect_inside("capacity action row", popup.actionRow, panel)
	_check(popup.resultSummary.get_global_rect().end.y <= popup.refusalText.get_global_rect().position.y + 0.5, "the capacity summary sits above the refusal warning")
	_check(popup.refusalText.get_global_rect().end.y <= popup.actionRow.get_global_rect().position.y + 0.5, "the refusal warning sits above the action row")
	var actions := [popup.continueButton, popup.manageInventoryButton, popup.leaveRewardButton]
	var previous_action_right := -INF
	for action in actions:
		_assert_rect_inside("%s action" % action.text, action, popup.actionRow)
		_assert_rect_inside_rect("%s viewport action" % action.text, action, viewport_rect)
		_check(action.get_global_rect().position.x >= previous_action_right - 0.5, "%s does not overlap the previous result action" % action.text)
		previous_action_right = action.get_global_rect().end.x
	Events.cancelActive()
	await _settle_layout()


func _testRealInputFlow() -> void:
	print("\n--- Real keyboard and mouse input pass ---")
	_resetDomains()
	_check(_startEvent(_lootEvent(), {}).success, "the keyboard input event opens")
	await _settle_layout()
	var choices := _choice_buttons()
	var focus_owner := get_viewport().gui_get_focus_owner()
	_check(focus_owner is Button and choices.has(focus_owner), "opening moves keyboard focus to the first available choice")
	_check(focus_owner == choices[0] and !(focus_owner as Button).disabled, "the focused choice is the first enabled option")
	_send_action("ui_accept")
	await _settle_layout()
	_check(Events.isResultHeld(), "keyboard ui_accept activates the focused choice and holds its result")
	_check(get_viewport().gui_get_focus_owner() == popup.continueButton, "the held result moves keyboard focus to Continue")
	_check(Party.money == 25 and Party.inventory.is_empty(), "the keyboard-held result commits nothing before Continue")
	_send_action("ui_accept")
	await _settle_layout()
	_check(Party.money == 36 and Party.inventory.size() == 1, "keyboard ui_accept on Continue commits the held loot once")
	_check(!Events.isActive() and !popup.visible and !get_tree().paused, "keyboard acknowledgement closes the modal and restores the tree")

	_resetDomains()
	_fillInventory()
	_check(_startEvent(_lootEvent(), {}).success, "the mouse recovery event opens")
	await _settle_layout()
	_click_control(_choice_button_by_id("take"))
	await _settle_layout()
	_check(Events.isResultHeld(), "a real mouse click selects the terminal choice")
	_click_control(popup.continueButton)
	await _settle_layout()
	_check(Events.isResultHeld() and Events.getView().refusal_reason == "insufficient_capacity", "a real mouse click on Continue reports the capacity refusal")
	_check(popup.manageInventoryButton.is_visible_in_tree() and popup.leaveRewardButton.is_visible_in_tree(), "mouse refusal exposes Manage Inventory and Leave Reward")
	_click_control(popup.manageInventoryButton)
	await _settle_layout()
	_check(sceneManager._eventInventoryOpen and sceneManager.journal.isOpen and sceneManager.journal.selectedTabId == "inventory", "mouse Manage Inventory opens the canonical Inventory tab")
	var dropped: Dictionary = Party.dropItem("filler_0", 1)
	_check(dropped.success and Party.inventory.size() == 23, "freeing one slot mutates only the player's chosen stack")
	_send_action("ui_cancel")
	await _settle_layout()
	_check(!sceneManager.journal.isOpen and popup.visible and Events.isResultHeld(), "keyboard ui_cancel closes Inventory and restores the held popup")
	_click_control(popup.continueButton)
	await _settle_layout()
	_check(Party.money == 36 and Party.inventory.size() == 24 and !Events.isActive(), "mouse Continue retries and grants the full reward after freeing space")
	_check(!popup.visible and !get_tree().paused, "the retried mouse flow closes the modal and restores pause")

	_resetDomains()
	_fillInventory()
	_check(_startEvent(_lootEvent(), {}).success, "the mouse abandonment event opens")
	await _settle_layout()
	_click_control(_choice_button_by_id("take"))
	await _settle_layout()
	_click_control(popup.continueButton)
	await _settle_layout()
	var before: Dictionary = Party.exportState()
	var inventoryBeforeResolve: Array = Party.inventory.duplicate(true)
	var moneyBeforeResolve := int(Party.money)
	var nextIdBeforeResolve := int(Party._nextInstanceNumber)
	_click_control(popup.leaveRewardButton)
	await _settle_layout()
	_check(!Events.isActive() and !popup.visible and !get_tree().paused, "mouse Leave Reward resolves and closes the event")
	_check(Party.inventory == inventoryBeforeResolve and int(Party.money) == moneyBeforeResolve and int(Party._nextInstanceNumber) == nextIdBeforeResolve, "mouse Leave Reward preserves every existing item, money and identifier counter")
	_check(Party.exportState() == before or int(Supplies.wagonDamageLevel) > 0, "mouse Leave Reward mutates Party only through the resolved Supply Kilter projection")
	_resetDomains()


func _longDescriptionEvent() -> Dictionary:
	var sentence := "The canyon narrows until only one wagon can pass between the red walls. Fresh hoofprints cross the mud ahead, and somewhere above the rim a loose stone skitters down the slope. Every member of the party watches the ridgeline while the horses stamp and pull at their reins. "
	var long_text := sentence + sentence + sentence + sentence + sentence + sentence
	return {
		"id": "layout_long", "title": "The Narrow Canyon Road", "weight": 1, "start_step": "start",
		"steps": { "start": {
			"text": long_text,
			"image_type": "nature", "music": "Test/Event",
			"choices": [
				{ "id": "ridge_route", "label": "Take the safer route toward the ridge", "result_text": "You take the ridge route.", "outcome": { "kind": "none" } },
				{ "id": "canyon_floor", "label": "Keep to the canyon floor and watch the rim", "result_text": "You keep to the floor.", "outcome": { "kind": "none" } },
				{ "id": "turn_back", "label": "Turn the wagon around and find another ford", "result_text": "You turn back.", "outcome": { "kind": "none" } },
			],
		} },
	}


func _modifierSummaryEvent() -> Dictionary:
	return {
		"id": "layout_modifier", "title": "A Steady Hand", "weight": 1, "start_step": "start",
		"steps": { "start": {
			"text": "The travelling physician offers a small amber bottle before the party rides back into the dust.",
			"image_type": "item", "music": "Test/Event",
			"choices": [
				{ "id": "apply", "label": "Accept the steadying draught", "result_text": "The physician wraps the bottle in waxed paper and explains the dose twice. Warmth spreads through the whole party, and for the next two fights every hand feels steadier on the iron.", "outcome": { "kind": "modifier", "modifier_id": "steady_hands", "scope": "party", "shootouts": 2 } },
				{ "id": "leave", "label": "Decline and ride on", "result_text": "You decline the bottle.", "outcome": { "kind": "none" } },
			],
		} },
	}


func _settle_layout() -> void:
	for _frame in 3:
		await get_tree().process_frame


func _assert_rect_inside(label: String, child: Control, parent: Control) -> void:
	var inside := _rect_inside(child.get_global_rect(), parent.get_global_rect())
	_check(inside, "%s stays inside its parent (%s in %s)" % [label, str(child.get_global_rect()), str(parent.get_global_rect())])


func _assert_rect_inside_rect(label: String, child: Control, parent_rect: Rect2) -> void:
	var inside := _rect_inside(child.get_global_rect(), parent_rect)
	_check(inside, "%s stays inside its container (%s in %s)" % [label, str(child.get_global_rect()), str(parent_rect)])


func _assert_rect_horizontally_inside(label: String, child: Control, parent: Control) -> void:
	var child_rect := child.get_global_rect()
	var parent_rect := parent.get_global_rect()
	var inside := child_rect.position.x >= parent_rect.position.x - 0.75 and child_rect.end.x <= parent_rect.end.x + 0.75
	_check(inside, "%s stays within the horizontal bounds of its column (%s in %s)" % [label, str(child_rect), str(parent_rect)])


func _rect_inside(child: Rect2, parent: Rect2, tolerance := 0.75) -> bool:
	return child.position.x >= parent.position.x - tolerance and child.position.y >= parent.position.y - tolerance and child.end.x <= parent.end.x + tolerance and child.end.y <= parent.end.y + tolerance


func _choice_button_by_id(choiceId: String) -> Button:
	for button in _choice_buttons():
		if str(button.get_meta("choice_id", "")) == choiceId:
			return button
	return null


func _send_action(action: String) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _click_control(control: Control) -> void:
	if control == null or !is_instance_valid(control):
		return
	var position := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	Input.parse_input_event(motion)
	var press := InputEventMouseButton.new()
	press.position = position
	press.global_position = position
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventMouseButton.new()
	release.position = position
	release.global_position = position
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	Input.parse_input_event(release)


func _startEvent(definition: Dictionary, runtimeOverrides: Dictionary) -> Dictionary:
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Party.setInventoryManagementAllowed(true)
	var runtime := { "zoneId": "wild_west", "origin": { "sceneKey": "overworld" }, "rng": _seeded(77) }
	for keyValue in runtimeOverrides:
		runtime[keyValue] = runtimeOverrides[keyValue]
	return Events.start({
		"surface": "overworld",
		"event_id": str(definition.id),
		"zone_id": "wild_west",
		"source_id": "test:%s" % str(definition.id),
		"origin": { "sceneKey": "overworld" },
		"definition": definition,
		"runtime_context": runtime,
	})


func _press_choice(choiceId: String) -> void:
	for button in _choice_buttons():
		if str(button.get_meta("choice_id", "")) == choiceId:
			button.pressed.emit()
			return


func _choice_buttons() -> Array:
	var buttons := []
	for child in popup.choiceList.get_children():
		if child is Button:
			buttons.append(child)
	return buttons


func _hasButtonText(text: String) -> bool:
	for node in popup.find_children("*", "Button", true, false):
		if node is Button and (node as Button).text == text:
			return true
	return false


func _parse_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)


func _seeded(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _resetDomains() -> void:
	Input.action_release("MOVE_RIGHT")
	if sceneManager != null and sceneManager.journal != null and sceneManager.journal.isOpen and sceneManager._eventInventoryOpen:
		sceneManager.closeEventInventory()
	if Events.isActive():
		Events.cancelActive()
	Events.resetForNewGame()
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
	Quests.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25
	get_tree().paused = false


func _fillInventory() -> void:
	Party.inventory = []
	for index in 24:
		Party.inventory.append({
			"instanceId": "filler_%d" % index,
			"definitionId": "frontier_cache_map",
			"itemType": "map",
			"quantity": 1,
		})


func _lootEvent() -> Dictionary:
	return {
		"id": "popup_loot", "title": "Popup Loot", "weight": 1, "start_step": "start",
		"steps": { "start": {
			"text": "A dropped satchel lies open.", "image_type": "item", "music": "Test/Event",
			"choices": [
				{ "id": "take", "label": "Take supplies", "result_text": "You take the satchel.", "outcome": { "kind": "loot", "money": 11, "items": [{ "kind": "item", "definition_id": "paregoric", "quantity": 1 }] } },
				{ "id": "leave", "label": "Leave it", "result_text": "You leave it.", "outcome": { "kind": "none" } },
			],
		} },
	}


func _threeStepEvent() -> Dictionary:
	return {
		"id": "popup_three", "title": "Three Steps", "weight": 1, "start_step": "step_1",
		"steps": {
			"step_1": { "text": "Step one.", "image_type": "document", "music": "Test/Event", "choices": [
				{ "id": "continue", "label": "Continue", "next_step": "step_2" },
				{ "id": "stop", "label": "Stop", "result_text": "Stopped.", "outcome": { "kind": "none" } },
			] },
			"step_2": { "text": "Step two.", "image_type": "document", "choices": [
				{ "id": "continue", "label": "Continue", "next_step": "step_3" },
				{ "id": "stop", "label": "Stop", "result_text": "Stopped.", "outcome": { "kind": "none" } },
			] },
			"step_3": { "text": "Step three.", "image_type": "document", "choices": [
				{ "id": "finish", "label": "Finish", "result_text": "Finished.", "outcome": { "kind": "none" } },
				{ "id": "wait", "label": "Wait", "result_text": "Waited.", "outcome": { "kind": "none" } },
			] },
		},
	}


func _encounterEvent() -> Dictionary:
	return _singleOutcome("popup_encounter", { "kind": "encounter", "poolZone": "wild_west", "seed": 1234 }, "Armed riders block the trail.", "Armed riders block the trail.", "encounter")


func _singleOutcome(eventId: String, outcome: Dictionary, title := "", text := "", imageType := "item") -> Dictionary:
	var displayTitle := title if title != "" else eventId.capitalize()
	return {
		"id": eventId, "title": displayTitle, "weight": 1, "start_step": "start",
		"steps": { "start": {
			"text": text if text != "" else "A decision is required.", "image_type": imageType, "music": "Test/Event",
			"choices": [
				{ "id": "apply", "label": "Apply", "result_text": "The outcome resolves.", "outcome": outcome.duplicate(true) },
				{ "id": "leave", "label": "Leave", "result_text": "Nothing happens.", "outcome": { "kind": "none" } },
			],
		} },
	}


func _cleanup() -> void:
	if Events.isActive():
		Events.cancelActive()
	Events.resetForNewGame()
	if sceneManager != null and is_instance_valid(sceneManager):
		var manager: Node = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	if player != null and is_instance_valid(player):
		player.queue_free()
	Input.action_release("MOVE_RIGHT")
	get_tree().paused = false
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
