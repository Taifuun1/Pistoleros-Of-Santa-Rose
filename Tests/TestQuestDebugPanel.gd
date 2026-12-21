extends Node

## Scene-run validation for the F10 quest-debug panel (Debug Quest State Phase 3):
## the injectable service contract, milestone and objective-DAG views,
## apply/apply-and-jump, command ledger and SceneManager's debug-only modal
## policy. Run as TestQuestDebugPanel.tscn.

const PanelScene = preload("res://UI/Debug/QuestDebugPanel.tscn")
const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const ModalPauseCoordinatorScript = preload("res://Globals/ModalPauseCoordinator.gd")

var failures := 0
var panel: Control
var fake
var sceneManager: Node
var realPanel: Control


class FakeDebug:
	extends Node

	var enabled := true
	var explorer: Array = []
	var milestones := {}
	var ledger: Array = []
	var milestoneCalls: Array = []
	var objectiveCalls: Array = []
	var jumpResult: Dictionary = {}
	var nextFailure: Dictionary = {}

	func isEnabled() -> bool:
		return enabled

	func getQuestExplorer() -> Array:
		return explorer.duplicate(true)

	func getMilestones(questId: String) -> Array:
		return (milestones.get(questId, []) as Array).duplicate(true)

	func getCommandLedger() -> Array:
		return ledger.duplicate(true)

	func getObjectiveJumpScene(_questId: String, _completed: Array) -> Dictionary:
		if jumpResult.is_empty():
			return { "success": false, "reason": "no_scene" }
		return jumpResult.duplicate(true)

	func applyMilestone(questId: String, milestoneId: String, options := {}) -> Dictionary:
		milestoneCalls.append({ "quest_id": questId, "milestone_id": milestoneId, "options": options.duplicate(true) })
		var result := _result({ "quest_id": questId, "milestone_id": milestoneId })
		var commands := []
		for entryValue in milestones.get(questId, []):
			if entryValue is Dictionary and str((entryValue as Dictionary).get("id", "")) == milestoneId:
				commands = ((entryValue as Dictionary).get("commands", []) as Array).duplicate(true)
		_record(questId, milestoneId, result, [], commands)
		return result

	func applyObjectives(questId: String, completedObjectiveIds: Array, options := {}) -> Dictionary:
		objectiveCalls.append({ "quest_id": questId, "objectives": completedObjectiveIds.duplicate(), "options": options.duplicate(true) })
		var result := _result({ "quest_id": questId, "milestone_id": "ad_hoc" })
		_record(questId, "ad_hoc", result, completedObjectiveIds.duplicate(), [])
		return result

	func _result(base: Dictionary) -> Dictionary:
		var result: Dictionary = base.duplicate(true)
		result["success"] = true
		result["reason"] = ""
		if !nextFailure.is_empty():
			result = nextFailure.duplicate(true)
			nextFailure = {}
		return result

	func _record(questId: String, milestoneId: String, result: Dictionary, objectives: Array, commands: Array) -> void:
		ledger.append({
			"sequence": ledger.size() + 1,
			"quest_id": questId,
			"milestone_id": milestoneId,
			"label": milestoneId,
			"objectives": objectives.duplicate(),
			"commands": commands.duplicate(true),
			"scene": {},
			"success": bool(result.get("success", false)),
			"reason": str(result.get("reason", "")),
		})


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	QuestDebug.enabledOverride = true
	await _testPanelWithFake()
	await _testSceneManagerHotkey()
	QuestDebug.enabledOverride = null
	NewGameCoordinator.resetDomains(get_tree().root, 0)
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run_fake_panel_setup() -> void:
	fake = FakeDebug.new()
	add_child(fake)
	fake.explorer = QuestDebug.getQuestExplorer()
	fake.milestones = {
		"pistoleros_regroup": QuestDebug.getMilestones("pistoleros_regroup"),
		"bank_robbery": QuestDebug.getMilestones("bank_robbery"),
	}
	panel = PanelScene.instantiate()
	add_child(panel)
	panel.debugService = fake
	panel.pauseCoordinator = ModalPauseCoordinatorScript.new(get_tree())

func _testPanelWithFake() -> void:
	print("--- Quest debug panel with an injected service ---")
	_run_fake_panel_setup()
	_check(panel.open(), "the debug panel opens when the service is enabled")
	_check(panel.isOpen and panel.visible, "open shows the panel")
	_check(get_tree().paused, "opening the debug panel acquires the shared pause")
	_check(get_viewport().gui_get_focus_owner() == panel.getFocusTarget(), "the quest selector takes focus")
	_check(panel.questOption.item_count == 2, "the quest selector lists every catalog quest")
	var panelRect := panel.get_node("Center/Panel") as Control
	var panelMinimum := panelRect.get_combined_minimum_size()
	_check(panelMinimum.x <= 640 and panelMinimum.y <= 360, "the debug panel fits the 640x360 viewport (%s)" % panelMinimum)
	_check(panel.getSelectedQuestId() == "pistoleros_regroup", "the first quest is selected initially")
	_check(panel.milestoneList.item_count == 2, "the tutorial milestones are listed")
	_check(panel.selectMilestone("entry"), "a tutorial milestone can be selected")
	_check(panel.applyButton.disabled == false and panel.jumpButton.disabled == true, "tutorial milestones allow Apply but not Apply & Jump")

	_check(panel.selectQuest("bank_robbery"), "the quest selector switches quests")
	_check(panel.milestoneList.item_count >= 10, "all Bank Robbery milestones are listed, got %d" % panel.milestoneList.item_count)
	_check(panel.selectMilestone("join_ready"), "the join milestone can be selected")
	_check(panel.milestoneDetail.text.contains("join trigger"), "the milestone detail shows its notes and commands: %s" % panel.milestoneDetail.text)
	_check(panel.applyButton.disabled == false and panel.jumpButton.disabled == false, "authored scenes enable both apply actions")

	panel.applyButton.pressed.emit()
	_check(fake.milestoneCalls.size() == 1 and fake.milestoneCalls[0].options.get("apply_scene", true) == false, "Apply passes apply_scene=false")
	_check(fake.milestoneCalls[0].milestone_id == "join_ready", "Apply sends the selected milestone")
	_check(panel.statusLabel.text.begins_with("Applied bank_robbery:join_ready"), "success is reported in the status label")
	_check(panel.ledgerText.text.contains("#1 bank_robbery:join_ready — OK · recruit 4, money 25, fund 200"), "the command ledger renders the applied commands: %s" % panel.ledgerText.text)

	panel.jumpButton.pressed.emit()
	_check(fake.milestoneCalls.size() == 2 and bool(fake.milestoneCalls[1].options.get("apply_scene", false)), "Apply & Jump passes apply_scene=true")
	_check(panel.statusLabel.text.contains("and jumped"), "the status reports the scene jump")

	print("\n--- Generic objective explorer (fork/join DAG) ---")
	_check(panel.selectMode("objectives"), "the objective explorer mode can be selected")
	_check(panel.objectiveView.visible and !panel.milestoneView.visible, "the objective view replaces the milestone view")
	_check(panel.objectiveList.item_count == 9, "the explorer lists all Bank Robbery objectives")
	_check(panel.toggleObjective("get_horses_from_texas_freedom"), "an objective can be toggled")
	_check(panel.getSelectedObjectives() == ["arrive_in_lazysprings", "plan_the_continental_robbery", "get_horses_from_texas_freedom"], "selecting a branch objective adds its prerequisite chain, got %s" % [panel.getSelectedObjectives()])
	_check(panel.objectiveList.get_item_text(3).begins_with("[x]"), "completed objective rows are marked")
	_check(panel.applyButton.disabled == false, "an objective selection enables Apply")
	fake.jumpResult = { "success": true, "reason": "", "scene": { "key": "overworld", "chunk": Vector2i(8, 17), "tile": Vector2i(22, 38) } }
	panel.refresh()
	_check(panel.jumpButton.disabled == false, "a selected map-target objective enables Apply & Jump")
	panel.applyButton.pressed.emit()
	_check(fake.objectiveCalls.size() == 1 and fake.objectiveCalls[0].objectives == panel.getSelectedObjectives(), "objective Apply sends the ordered selection")
	_check(!bool(fake.objectiveCalls[0].options.get("apply_scene", true)), "objective Apply stays in place")
	_check(panel.statusLabel.text.begins_with("Applied bank_robbery (3 objectives)"), "objective apply reports its count: %s" % panel.statusLabel.text)
	_check(panel.ledgerText.text.contains("bank_robbery:ad-hoc(3) — OK"), "objective applications appear in the ledger: %s" % panel.ledgerText.text)
	panel.jumpButton.pressed.emit()
	_check(fake.objectiveCalls.size() == 2 and bool(fake.objectiveCalls[1].options.get("apply_scene", false)), "objective Apply & Jump requests the jump")
	_check(str(fake.objectiveCalls[1].options.get("scene", {}).get("key", "")) == "overworld", "objective Apply & Jump passes the resolved Overworld scene")

	_check(panel.toggleObjective("prepare_for_snakeflats"), "selecting the join objective adds both branches")
	_check(panel.getSelectedObjectives() == ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats"], "the join objective pulls both fork prerequisites in authored order, got %s" % [panel.getSelectedObjectives()])
	_check(panel.toggleObjective("get_horses_from_texas_freedom"), "deselecting a fork objective succeeds")
	_check(panel.getSelectedObjectives() == ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds"], "deselecting removes dependent objectives but keeps the other branch, got %s" % [panel.getSelectedObjectives()])
	_check(panel.toggleObjective("arrive_in_lazysprings"), "deselecting the entry objective succeeds")
	_check(panel.getSelectedObjectives().is_empty(), "deselecting the entry objective clears every dependent objective")
	_check(panel.applyButton.disabled and panel.jumpButton.disabled, "an empty objective selection disables both actions")
	_check(panel.toggleObjective("travel_to_snakeflats"), "a late objective can be toggled")
	_check(panel.getSelectedObjectives() == ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats"], "late objectives resolve the complete prerequisite chain, got %s" % [panel.getSelectedObjectives()])


	print("\n--- Failures stay readable and non-destructive ---")
	fake.nextFailure = { "success": false, "reason": "audit_failed", "errors": ["save audit rejected the state"] }
	var failed: Dictionary = panel.applySelected(false)
	_check(!bool(failed.get("success", true)) and panel.statusLabel.text == "Failed: audit_failed", "a service failure is shown in the status label")
	_check(panel.statusLabel.tooltip_text.contains("save audit rejected the state"), "failure details stay available in the tooltip")
	_check(panel.isOpen, "a failed apply keeps the panel open")

	print("\n--- Disabled panel and objective jump absence ---")
	fake.jumpResult = {}
	panel.refresh()
	_check(panel.jumpButton.disabled, "a missing jump scene disables Apply & Jump")
	fake.enabled = false
	_check(!panel.isEnabled(), "the panel follows the service's enabled state")
	_check(str(panel.applySelected(false).get("reason", "")) == "disabled", "a disabled panel refuses to apply")
	panel.close()
	_check(!panel.isOpen and !panel.visible and !get_tree().paused, "closing releases the panel and its pause")
	panel.free()
	fake.free()
	panel = null
	fake = null


func _testSceneManagerHotkey() -> void:
	print("\n--- SceneManager F10 modal policy (debug builds only) ---")
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	add_child(sceneManager)
	await get_tree().process_frame
	realPanel = sceneManager.get_node("DebugLayer/QuestDebugPanel")
	_check(realPanel.debugService == QuestDebug, "SceneManager injects the production QuestDebug service")
	_check(!sceneManager.isQuestDebugOpen(), "the debug panel starts closed")
	sceneManager._unhandled_input(_key_event(KEY_F10))
	_check(realPanel.isOpen and realPanel.visible, "F10 opens the debug panel in a debug session")
	_check(realPanel.questOption.item_count == 2 and realPanel.milestoneList.item_count > 0, "the production panel loads both quests and authored milestones")
	_check(get_tree().paused, "F10 opening the panel pauses the game")
	_check(get_viewport().gui_get_focus_owner() == realPanel.getFocusTarget(), "F10 focus enters the panel's quest selector")
	var toggle := InputEventAction.new()
	toggle.action = "TOGGLE_JOURNAL"
	toggle.pressed = true
	sceneManager._unhandled_input(toggle)
	_check(!sceneManager.journal.isOpen and realPanel.isOpen, "the Journal cannot open over the debug panel")
	realPanel._unhandled_input(_cancel_event())
	_check(!realPanel.isOpen and !realPanel.visible and !get_tree().paused, "ui_cancel closes the panel and releases its pause")

	QuestDebug.enabledOverride = false
	sceneManager._unhandled_input(_key_event(KEY_F10))
	_check(!realPanel.isOpen and !get_tree().paused, "F10 is inert when QuestDebug is disabled (release behavior)")
	QuestDebug.enabledOverride = true

	sceneManager._unhandled_input(_key_event(KEY_F10))
	_check(realPanel.isOpen, "the debug panel reopens")
	sceneManager._on_scene_change_started("main_menu")
	_check(!realPanel.isOpen and !get_tree().paused, "a scene change closes the debug panel and releases its pause")

	sceneManager.free()
	sceneManager = null
	realPanel = null
	await get_tree().process_frame
	await get_tree().process_frame


func _key_event(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _cancel_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	return event


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
