extends Control

## In-game F10 quest-debug panel (Docs/System Design/Iterative/Debug Quest State.md,
## Phase 3). It presents authored milestones, a generic objective-DAG explorer,
## apply/apply-and-jump actions and the session command ledger through the
## QuestDebug service contract. Inert outside debug builds.

signal opened
signal closed
signal applied(result: Dictionary)

const MODE_MILESTONES := "milestones"
const MODE_OBJECTIVES := "objectives"
const LEDGER_VISIBLE_LIMIT := 8

## Injectable for tests; production resolves /root/QuestDebug.
var debugService: Node = null
## Shared modal/pause coordinator, injected by SceneManager.
var pauseCoordinator = null
var isOpen := false

var _explorer: Array = []
var _questIds: Array = []
var _questId := ""
var _mode := MODE_MILESTONES
var _milestones: Array = []
var _milestoneIds: Array = []
var _selectedMilestoneId := ""
var _questEntry: Dictionary = {}
var _objectiveIds: Array = []
var _selectedObjectives: Array = []
var _highlightedObjectiveId := ""
var _lastResult: Dictionary = {}

@onready var closeButton: Button = $Center/Panel/Margin/Layout/Header/CloseButton
@onready var questOption: OptionButton = $Center/Panel/Margin/Layout/QuestRow/QuestOption
@onready var modeTabs: TabBar = $Center/Panel/Margin/Layout/ModeTabs
@onready var milestoneView: Control = $Center/Panel/Margin/Layout/ContentHost/MilestoneView
@onready var milestoneList: ItemList = $Center/Panel/Margin/Layout/ContentHost/MilestoneView/MilestoneList
@onready var milestoneDetail: Label = $Center/Panel/Margin/Layout/ContentHost/MilestoneView/MilestoneDetail
@onready var objectiveView: Control = $Center/Panel/Margin/Layout/ContentHost/ObjectiveView
@onready var objectiveList: ItemList = $Center/Panel/Margin/Layout/ContentHost/ObjectiveView/ObjectiveList
@onready var objectiveDetail: Label = $Center/Panel/Margin/Layout/ContentHost/ObjectiveView/ObjectiveDetail
@onready var ledgerText: Label = $Center/Panel/Margin/Layout/LedgerScroll/LedgerText
@onready var statusLabel: Label = $Center/Panel/Margin/Layout/Actions/StatusLabel
@onready var applyButton: Button = $Center/Panel/Margin/Layout/Actions/ApplyButton
@onready var jumpButton: Button = $Center/Panel/Margin/Layout/Actions/JumpButton


func _ready() -> void:
	visible = false
	modeTabs.add_tab("Milestones")
	modeTabs.add_tab("Objectives")
	modeTabs.tab_changed.connect(_onModeTabChanged)
	closeButton.pressed.connect(close)
	questOption.item_selected.connect(_onQuestOptionSelected)
	milestoneList.item_selected.connect(_onMilestoneSelected)
	objectiveList.item_selected.connect(_onObjectiveSelected)
	objectiveList.item_activated.connect(_onObjectiveActivated)
	applyButton.pressed.connect(_onApplyPressed.bind(false))
	jumpButton.pressed.connect(_onApplyPressed.bind(true))
	_showModeView()
	_clearDisplay()


func _exit_tree() -> void:
	if isOpen and pauseCoordinator != null:
		pauseCoordinator.releasePause(self)
	isOpen = false


func _unhandled_input(event: InputEvent) -> void:
	if !isOpen:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func isEnabled() -> bool:
	var service = _resolveService()
	return service != null and service.has_method("isEnabled") and bool(service.isEnabled())


func getFocusTarget() -> Control:
	return questOption


func open() -> bool:
	if isOpen:
		return true
	var service = _resolveService()
	if service == null or !isEnabled() or !service.has_method("getQuestExplorer"):
		return false
	_explorer = service.getQuestExplorer()
	if _explorer.is_empty():
		return false
	_questIds = []
	questOption.clear()
	for entryValue in _explorer:
		var entry: Dictionary = entryValue
		var questId := str(entry.get("quest_id", ""))
		_questIds.append(questId)
		questOption.add_item("%s (%s)" % [str(entry.get("title", questId)), questId])
	if _questId == "" or !_questIds.has(_questId):
		_questId = str(_questIds[0])
	_selectedMilestoneId = ""
	_selectedObjectives = []
	_highlightedObjectiveId = ""
	_lastResult = {}
	_setStatus("")
	isOpen = true
	visible = true
	_syncQuestOption()
	_loadQuestData()
	if pauseCoordinator != null:
		pauseCoordinator.acquirePause(self)
	questOption.grab_focus()
	opened.emit()
	return true


func close() -> void:
	if !isOpen:
		return
	isOpen = false
	visible = false
	var focusOwner := get_viewport().gui_get_focus_owner()
	if focusOwner != null:
		focusOwner.release_focus()
	if pauseCoordinator != null:
		pauseCoordinator.releasePause(self)
	closed.emit()


func toggle() -> void:
	if isOpen:
		close()
	else:
		open()


func getSelectedQuestId() -> String:
	return _questId


func getSelectedObjectives() -> Array:
	return _selectedObjectives.duplicate()


func selectMode(mode: String) -> bool:
	if mode != MODE_MILESTONES and mode != MODE_OBJECTIVES:
		return false
	_mode = mode
	var index := 1 if _mode == MODE_OBJECTIVES else 0
	if modeTabs.current_tab != index:
		modeTabs.current_tab = index
	_showModeView()
	_updateActions()
	if isOpen:
		(milestoneList if _mode == MODE_MILESTONES else objectiveList).grab_focus()
	return true


func selectQuest(questId: String) -> bool:
	if !_questIds.has(questId):
		return false
	if _questId == questId:
		return true
	_questId = questId
	_selectedMilestoneId = ""
	_selectedObjectives = []
	_highlightedObjectiveId = ""
	_syncQuestOption()
	_loadQuestData()
	return true


func selectMilestone(milestoneId: String) -> bool:
	var index := _milestoneIds.find(milestoneId)
	if index < 0:
		return false
	if _mode != MODE_MILESTONES:
		selectMode(MODE_MILESTONES)
	_selectedMilestoneId = milestoneId
	milestoneList.select(index)
	_updateMilestoneDetail()
	_updateActions()
	return true


func toggleObjective(objectiveId: String) -> bool:
	if !_objectiveIds.has(objectiveId):
		return false
	_toggleObjectiveSelection(objectiveId)
	_highlightedObjectiveId = objectiveId
	_populateObjectiveList()
	_updateObjectiveDetail()
	_updateActions()
	return true


## Applies the active milestone or objective selection. `jump` passes the
## milestone's authored scene or the objective explorer's Overworld anchor.
func applySelected(jump := false) -> Dictionary:
	if !isOpen:
		return _reject("panel_closed")
	if !isEnabled():
		return _reject("disabled")
	var service = _resolveService()
	if service == null:
		return _reject("data_unavailable")
	var result: Dictionary
	if _mode == MODE_OBJECTIVES:
		if _selectedObjectives.is_empty():
			return _reject("no_selection")
		var options := { "apply_scene": false }
		if jump:
			if !service.has_method("getObjectiveJumpScene"):
				return _reject("no_scene")
			var jumpResult: Dictionary = service.getObjectiveJumpScene(_questId, _selectedObjectives)
			if !bool(jumpResult.get("success", false)):
				return _reject(str(jumpResult.get("reason", "no_scene")))
			options = { "apply_scene": true, "scene": (jumpResult.get("scene", {}) as Dictionary).duplicate(true) }
		result = service.applyObjectives(_questId, _selectedObjectives.duplicate(), options)
	else:
		if _selectedMilestoneId == "":
			return _reject("no_selection")
		result = service.applyMilestone(_questId, _selectedMilestoneId, { "apply_scene": jump })
	_lastResult = (result as Dictionary).duplicate(true)
	_setResultStatus(result, jump)
	refresh()
	applied.emit(result)
	return result


func refresh() -> void:
	if _questId == "":
		return
	_loadQuestData()


func _loadQuestData() -> void:
	var service = _resolveService()
	if service != null and service.has_method("getQuestExplorer"):
		var explorer: Array = service.getQuestExplorer()
		if !explorer.is_empty():
			_explorer = explorer
	_questEntry = _findQuestEntry(_questId)
	_milestones = []
	if service != null and service.has_method("getMilestones"):
		_milestones = service.getMilestones(_questId)
	_milestoneIds = []
	var milestoneLabels := []
	for entryValue in _milestones:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		var milestoneId := str(entry.get("id", ""))
		_milestoneIds.append(milestoneId)
		milestoneLabels.append("%s (%s)" % [str(entry.get("label", milestoneId)), milestoneId])
	if !_milestoneIds.has(_selectedMilestoneId):
		_selectedMilestoneId = str(_milestoneIds[0]) if !_milestoneIds.is_empty() else ""
	milestoneList.clear()
	for labelText in milestoneLabels:
		milestoneList.add_item(str(labelText))
	_syncMilestoneSelection()
	var validObjectiveIds := {}
	for objectiveValue in _questEntry.get("objectives", []):
		if objectiveValue is Dictionary:
			validObjectiveIds[str((objectiveValue as Dictionary).get("objective_id", ""))] = true
	var filtered := []
	for objectiveId in _selectedObjectives:
		if validObjectiveIds.has(str(objectiveId)):
			filtered.append(str(objectiveId))
	_selectedObjectives = _orderObjectives(filtered)
	var objectivesValue = _questEntry.get("objectives", [])
	if !validObjectiveIds.has(_highlightedObjectiveId):
		_highlightedObjectiveId = str((objectivesValue[0] as Dictionary).get("objective_id", "")) if objectivesValue is Array and !(objectivesValue as Array).is_empty() else ""
	_populateObjectiveList()
	_updateMilestoneDetail()
	_updateObjectiveDetail()
	_updateLedger()
	_updateActions()


func _findQuestEntry(questId: String) -> Dictionary:
	for entryValue in _explorer:
		if entryValue is Dictionary and str((entryValue as Dictionary).get("quest_id", "")) == questId:
			return (entryValue as Dictionary).duplicate(true)
	return {}


func _selectedMilestoneEntry() -> Dictionary:
	for entryValue in _milestones:
		if entryValue is Dictionary and str((entryValue as Dictionary).get("id", "")) == _selectedMilestoneId:
			return entryValue as Dictionary
	return {}


func _objectiveEntry(objectiveId: String) -> Dictionary:
	for objectiveValue in _questEntry.get("objectives", []):
		if objectiveValue is Dictionary and str((objectiveValue as Dictionary).get("objective_id", "")) == objectiveId:
			return objectiveValue as Dictionary
	return {}


func _syncQuestOption() -> void:
	var index := _questIds.find(_questId)
	if index >= 0:
		questOption.select(index)


func _syncMilestoneSelection() -> void:
	milestoneList.deselect_all()
	var index := _milestoneIds.find(_selectedMilestoneId)
	if index >= 0:
		milestoneList.select(index)


func _populateObjectiveList() -> void:
	_objectiveIds = []
	objectiveList.clear()
	var objectives: Array = _questEntry.get("objectives", [])
	for objectiveValue in objectives:
		if !(objectiveValue is Dictionary):
			continue
		var objective: Dictionary = objectiveValue
		var objectiveId := str(objective.get("objective_id", ""))
		_objectiveIds.append(objectiveId)
		var mark := "x" if _selectedObjectives.has(objectiveId) else " "
		objectiveList.add_item("[%s] %s" % [mark, str(objective.get("text", objectiveId))])
		var prerequisites := []
		for prerequisiteValue in objective.get("prerequisites", []):
			prerequisites.append(str(prerequisiteValue))
		objectiveList.set_item_tooltip(objectiveList.item_count - 1, "%s\nPrerequisites: %s" % [objectiveId, ", ".join(prerequisites) if !prerequisites.is_empty() else "none"])
	var highlightIndex := _objectiveIds.find(_highlightedObjectiveId)
	if highlightIndex >= 0:
		objectiveList.select(highlightIndex)

func _updateMilestoneDetail() -> void:
	var entry := _selectedMilestoneEntry()
	if entry.is_empty():
		milestoneDetail.text = "No milestones are authored for this quest."
		return
	var lines := [str(entry.get("label", entry.get("id", "")))]
	var notes := str(entry.get("notes", "")).strip_edges()
	if !notes.is_empty():
		lines.append(notes)
	lines.append("Objectives: %d · Commands: %s" % [(entry.get("completed_objectives", []) as Array).size(), _formatCommands(entry.get("commands", []))])
	milestoneDetail.text = "\n".join(lines)


func _updateObjectiveDetail() -> void:
	var objective := _objectiveEntry(_highlightedObjectiveId)
	if objective.is_empty():
		objectiveDetail.text = "Activate an objective to toggle it and its prerequisites."
		return
	var prerequisites := []
	for prerequisiteValue in objective.get("prerequisites", []):
		prerequisites.append(str(prerequisiteValue))
	var marked := "completed" if _selectedObjectives.has(_highlightedObjectiveId) else "not completed"
	objectiveDetail.text = "%s · %s\nPrerequisites: %s" % [
		_highlightedObjectiveId,
		marked,
		", ".join(prerequisites) if !prerequisites.is_empty() else "none",
	]


func _updateLedger() -> void:
	var service = _resolveService()
	var ledger: Array = []
	if service != null and service.has_method("getCommandLedger"):
		ledger = service.getCommandLedger()
	if ledger.is_empty():
		ledgerText.text = "No debug states applied yet."
		return
	var lines := []
	var start := maxi(0, ledger.size() - LEDGER_VISIBLE_LIMIT)
	for index in range(start, ledger.size()):
		var entryValue = ledger[index]
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		var milestoneId := str(entry.get("milestone_id", ""))
		var subject := "%s:%s" % [str(entry.get("quest_id", "")), milestoneId]
		if milestoneId == "ad_hoc":
			subject = "%s:ad-hoc(%d)" % [str(entry.get("quest_id", "")), (entry.get("objectives", []) as Array).size()]
		var status := "OK"
		if !bool(entry.get("success", false)):
			status = "FAILED (%s)" % str(entry.get("reason", "unknown"))
		var commandSummary := _formatCommands(entry.get("commands", []))
		if commandSummary != "none" and bool(entry.get("success", false)):
			status += " · %s" % commandSummary
		lines.append("#%d %s — %s" % [int(entry.get("sequence", index + 1)), subject, status])
	ledgerText.text = "\n".join(lines)


func _updateActions() -> void:
	var hasSelection := false
	var canJump := false
	var jumpReason := ""
	if _mode == MODE_OBJECTIVES:
		hasSelection = !_selectedObjectives.is_empty()
		if hasSelection:
			var service = _resolveService()
			if service != null and service.has_method("getObjectiveJumpScene"):
				var jumpResult: Dictionary = service.getObjectiveJumpScene(_questId, _selectedObjectives)
				canJump = bool(jumpResult.get("success", false))
				if !canJump:
					jumpReason = "No Overworld anchor for the selected objectives."
			else:
				jumpReason = "No Overworld anchor is available."
		else:
			jumpReason = "Select at least one objective first."
	else:
		hasSelection = _selectedMilestoneId != ""
		canJump = hasSelection and _selectedMilestoneEntry().get("scene", null) is Dictionary
		if !hasSelection:
			jumpReason = "Select a milestone first."
		elif !canJump:
			jumpReason = "This milestone authors no scene jump."
	applyButton.disabled = !hasSelection
	jumpButton.disabled = !hasSelection or !canJump
	applyButton.tooltip_text = "" if hasSelection else "Select a milestone or objective first."
	jumpButton.tooltip_text = "" if canJump else jumpReason


func _toggleObjectiveSelection(objectiveId: String) -> void:
	if _selectedObjectives.has(objectiveId):
		var removed := { objectiveId: true }
		var changed := true
		while changed:
			changed = false
			for selectedIdValue in _selectedObjectives:
				var selectedId := str(selectedIdValue)
				if removed.has(selectedId):
					continue
				if _dependsOnAny(selectedId, removed):
					removed[selectedId] = true
					changed = true
		var kept := []
		for selectedIdValue in _selectedObjectives:
			if !removed.has(str(selectedIdValue)):
				kept.append(str(selectedIdValue))
		_selectedObjectives = _orderObjectives(kept)
		return
	var wanted := { objectiveId: true }
	var stack := [objectiveId]
	while !stack.is_empty():
		var current := str(stack.pop_back())
		var objective := _objectiveEntry(current)
		for prerequisiteValue in objective.get("prerequisites", []):
			var prerequisiteId := str(prerequisiteValue)
			if !wanted.has(prerequisiteId):
				wanted[prerequisiteId] = true
				stack.append(prerequisiteId)
	_selectedObjectives = _orderObjectives(wanted.keys())


func _dependsOnAny(objectiveId: String, targets: Dictionary) -> bool:
	var objective := _objectiveEntry(objectiveId)
	for prerequisiteValue in objective.get("prerequisites", []):
		var prerequisiteId := str(prerequisiteValue)
		if targets.has(prerequisiteId) or _dependsOnAny(prerequisiteId, targets):
			return true
	return false


func _orderObjectives(selectedValues: Array) -> Array:
	var wanted := {}
	for idValue in selectedValues:
		wanted[str(idValue)] = true
	var ordered := []
	var placed := {}
	var progress := true
	while progress:
		progress = false
		for objectiveValue in _questEntry.get("objectives", []):
			if !(objectiveValue is Dictionary):
				continue
			var objective: Dictionary = objectiveValue
			var objectiveId := str(objective.get("objective_id", ""))
			if !wanted.has(objectiveId) or placed.has(objectiveId):
				continue
			var ready := true
			for prerequisiteValue in objective.get("prerequisites", []):
				var prerequisiteId := str(prerequisiteValue)
				if wanted.has(prerequisiteId) and !placed.has(prerequisiteId):
					ready = false
					break
			if ready:
				ordered.append(objectiveId)
				placed[objectiveId] = true
				progress = true
	for idValue in selectedValues:
		var objectiveId := str(idValue)
		if wanted.has(objectiveId) and !placed.has(objectiveId):
			ordered.append(objectiveId)
			placed[objectiveId] = true
	return ordered


func _formatCommands(commandsValue) -> String:
	if !(commandsValue is Array) or (commandsValue as Array).is_empty():
		return "none"
	var parts := []
	for commandValue in commandsValue:
		if !(commandValue is Dictionary):
			continue
		var command: Dictionary = commandValue
		var commandType := str(command.get("type", ""))
		match commandType:
			"recruit":
				parts.append("recruit %d" % (command.get("members", []) as Array).size())
			"money", "fund", "level":
				parts.append("%s %d" % [commandType, int(command.get("amount", 0))])
			_:
				parts.append(commandType if commandType != "" else "unknown")
	return ", ".join(parts) if !parts.is_empty() else "none"


func _setResultStatus(result: Dictionary, jumped: bool) -> void:
	if bool(result.get("success", false)):
		var subject := ""
		if _mode == MODE_OBJECTIVES:
			subject = "%s (%d objectives)" % [_questId, _selectedObjectives.size()]
		else:
			subject = "%s:%s" % [_questId, _selectedMilestoneId]
		_setStatus("Applied %s%s." % [subject, " and jumped" if jumped else ""])
		return
	var reason := str(result.get("reason", "apply_failed"))
	var details := [reason]
	for errorValue in result.get("errors", []):
		details.append(str(errorValue))
	_setStatus("Failed: %s" % reason, "\n".join(details))


func _reject(reason: String) -> Dictionary:
	_setStatus("Cannot apply: %s" % reason)
	return { "success": false, "reason": reason }


func _setStatus(message: String, tooltip := "") -> void:
	statusLabel.text = message
	statusLabel.tooltip_text = tooltip if !tooltip.is_empty() else message


func _clearDisplay() -> void:
	milestoneList.clear()
	objectiveList.clear()
	milestoneDetail.text = "Select a milestone."
	objectiveDetail.text = "Activate an objective to toggle it and its prerequisites."
	ledgerText.text = "No debug states applied yet."
	applyButton.disabled = true
	jumpButton.disabled = true


func _showModeView() -> void:
	milestoneView.visible = _mode == MODE_MILESTONES
	objectiveView.visible = _mode == MODE_OBJECTIVES


func _onModeTabChanged(index: int) -> void:
	_mode = MODE_OBJECTIVES if index == 1 else MODE_MILESTONES
	_showModeView()
	_updateActions()


func _onQuestOptionSelected(index: int) -> void:
	if index >= 0 and index < _questIds.size():
		selectQuest(str(_questIds[index]))


func _onMilestoneSelected(index: int) -> void:
	if index < 0 or index >= _milestoneIds.size():
		return
	_selectedMilestoneId = str(_milestoneIds[index])
	_updateMilestoneDetail()
	_updateActions()


func _onObjectiveSelected(index: int) -> void:
	if index < 0 or index >= _objectiveIds.size():
		return
	_highlightedObjectiveId = str(_objectiveIds[index])
	_updateObjectiveDetail()


func _onObjectiveActivated(index: int) -> void:
	if index < 0 or index >= _objectiveIds.size():
		return
	toggleObjective(str(_objectiveIds[index]))


func _onApplyPressed(jump: bool) -> void:
	applySelected(jump)


func _resolveService() -> Node:
	if debugService != null:
		return debugService
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("QuestDebug")
