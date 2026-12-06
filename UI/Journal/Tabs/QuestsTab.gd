extends JournalTab

## Journal Quests tab (Docs/System Design/Journal/Quests.md): a
## read-only Active/Completed master list and quest detail view. Quest state is
## read through an injectable provider (the Quests autoload by default) and the
## separate fund balance through an injectable fund provider (the QuestFund
## autoload by default). This tab never mutates quest or fund state and never
## reaches into Journal/Map nodes.

signal showOnMapRequested(request: Dictionary)

const STATUS_ACTIVE := "active"
const STATUS_COMPLETED := "completed"
const STATE_UNAVAILABLE := "Quest data unavailable"
const STATE_EMPTY := "No quests yet"
const STATE_NO_HISTORY := "No progress recorded yet."
const STATE_SELECT_PROMPT := "Select a quest."

const CURRENT_ICON := preload("res://Assets/Journal/CurrentQuestIcon.png")
const ACTIVE_ICON := preload("res://Assets/Journal/ActiveQuestIcon.png")
const COMPLETED_ICON := preload("res://Assets/Journal/CompletedQuestIcon.png")

## Provider Node contract: isQuestDataAvailable() -> bool,
## getQuestJournalEntries() -> Array[Dictionary], and
## signal questStateChanged(questId: String). Null resolves /root/Quests.
var questProvider: Node = null
## Fund provider Node contract: getFund(questId: String) -> int and an optional
## signal fundChanged(questId: String). Null resolves /root/QuestFund.
var fundProvider: Node = null

var _entriesById: Dictionary = {}
var _invalidEntryIds: Dictionary = {}
var _orderedEntries: Array[Dictionary] = []
var _questRows: Dictionary = {}
var _focusOrder: Array[String] = []
## Built Next rows: { objective_id, target_id, label, button }. `button` is null
## for a targetless objective, so its row has no map action.
var _nextRows: Array[Dictionary] = []
var _selectedQuestId := ""
var _connectedProvider: Node = null
var _connectedFundProvider: Node = null
var _pendingListScroll := 0
var _pendingDetailScroll := 0
var _restoreFocusQuestId := ""

@onready var contentView: Control = $ContentView
@onready var listScroll: ScrollContainer = $ContentView/QuestListPanel/QuestListScroll
@onready var activeHeader: Control = $ContentView/QuestListPanel/QuestListScroll/QuestList/ActiveHeader
@onready var activeQuestRows: Control = $ContentView/QuestListPanel/QuestListScroll/QuestList/ActiveQuestRows
@onready var completedHeader: Control = $ContentView/QuestListPanel/QuestListScroll/QuestList/CompletedHeader
@onready var completedQuestRows: Control = $ContentView/QuestListPanel/QuestListScroll/QuestList/CompletedQuestRows
@onready var titleLabel: Label = $ContentView/QuestDetailPanel/DetailLayout/TitleLabel
@onready var questStateLabel: Label = $ContentView/QuestDetailPanel/DetailLayout/QuestStateLabel
@onready var summaryLabel: Label = $ContentView/QuestDetailPanel/DetailLayout/SummaryLabel
@onready var nextPanel: Control = $ContentView/QuestDetailPanel/DetailLayout/NextPanel
@onready var nextEntries: Control = $ContentView/QuestDetailPanel/DetailLayout/NextPanel/NextLayout/NextEntries
@onready var fundPanel: Control = $ContentView/QuestDetailPanel/DetailLayout/FundPanel
@onready var fundLabel: Label = $ContentView/QuestDetailPanel/DetailLayout/FundPanel/FundLabel
@onready var progressScroll: ScrollContainer = $ContentView/QuestDetailPanel/DetailLayout/ProgressScroll
@onready var progressEntries: Control = $ContentView/QuestDetailPanel/DetailLayout/ProgressScroll/ProgressLayout/ProgressEntries
@onready var stateView: Control = $StateView
@onready var stateTabSprite: TabSprite = $StateView/StateLayout/StateTabSprite
@onready var stateMessageLabel: Label = $StateView/StateLayout/StateMessageLabel


func _ready() -> void:
	stateTabSprite.tabIcon = tabIcon
	_showStateMessage(STATE_UNAVAILABLE)


func refreshTab() -> void:
	_captureViewState()
	_entriesById = {}
	_invalidEntryIds = {}
	_orderedEntries = []

	var provider := _resolveQuestProvider()
	if active:
		_connectProvider(provider)
		_connectFundProvider(_resolveFundProvider())
	else:
		_disconnectProvider()
		_disconnectFundProvider()
	if !_providerCanRead(provider):
		_clearView()
		_showStateMessage(STATE_UNAVAILABLE)
		return
	if !bool(provider.isQuestDataAvailable()):
		_clearView()
		_showStateMessage(STATE_UNAVAILABLE)
		return

	var entriesValue = provider.getQuestJournalEntries()
	if !(entriesValue is Array):
		_clearView()
		_showStateMessage(STATE_UNAVAILABLE)
		return
	for entryValue in entriesValue:
		if !(entryValue is Dictionary):
			push_warning("Quests tab: ignored a non-Dictionary journal entry.")
			continue
		var rawEntry := entryValue as Dictionary
		var questId := str(rawEntry.get("quest_id", ""))
		var normalized := _normalizeEntry(rawEntry)
		if normalized.is_empty():
			if !questId.is_empty():
				_invalidEntryIds[questId] = true
			continue
		_orderedEntries.append(normalized)
		_entriesById[normalized["quest_id"]] = normalized

	if _orderedEntries.is_empty():
		_clearView()
		_showStateMessage(STATE_EMPTY if _invalidEntryIds.is_empty() else STATE_UNAVAILABLE)
		return
	_rebuildRows()
	_reconcileSelection()
	_renderSelectedQuest()
	_showContent()
	_restoreViewState()


func setTabActive(tabActive: bool) -> void:
	super.setTabActive(tabActive)
	if tabActive:
		_connectProvider(_resolveQuestProvider())
		_connectFundProvider(_resolveFundProvider())
	else:
		_disconnectProvider()
		_disconnectFundProvider()


## Shell focus handoff contract: the selected row (or the first row).
func getFocusTarget() -> Control:
	var row := _selectedRow()
	if row == null and !_focusOrder.is_empty():
		row = _questRows.get(_focusOrder[0]) as Button
	return row if row != null and row.is_visible_in_tree() else null


func _exit_tree() -> void:
	_disconnectProvider()
	_disconnectFundProvider()


func _resolveQuestProvider() -> Node:
	if questProvider != null:
		return questProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Quests")


func _providerCanRead(provider: Node) -> bool:
	return provider != null and provider.has_method("isQuestDataAvailable") and provider.has_method("getQuestJournalEntries")


func _connectProvider(provider: Node) -> void:
	if _connectedProvider == provider:
		return
	_disconnectProvider()
	if provider == null or !provider.has_signal("questStateChanged"):
		return
	var callback := Callable(self, "_onQuestStateChanged")
	if !provider.is_connected("questStateChanged", callback):
		provider.connect("questStateChanged", callback)
	_connectedProvider = provider


func _disconnectProvider() -> void:
	if _connectedProvider == null:
		return
	var callback := Callable(self, "_onQuestStateChanged")
	if is_instance_valid(_connectedProvider) and _connectedProvider.is_connected("questStateChanged", callback):
		_connectedProvider.disconnect("questStateChanged", callback)
	_connectedProvider = null


func _onQuestStateChanged(_questId: String) -> void:
	if active:
		refreshTab()


func _resolveFundProvider() -> Node:
	if fundProvider != null:
		return fundProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("QuestFund")


## The fund balance is optional presentation: a missing or read-only provider
## simply renders 0 / target instead of failing the whole quest list.
func _connectFundProvider(provider: Node) -> void:
	if _connectedFundProvider == provider:
		return
	_disconnectFundProvider()
	if provider == null or !provider.has_signal("fundChanged"):
		return
	var callback := Callable(self, "_onFundChanged")
	if !provider.is_connected("fundChanged", callback):
		provider.connect("fundChanged", callback)
	_connectedFundProvider = provider


func _disconnectFundProvider() -> void:
	if _connectedFundProvider == null:
		return
	var callback := Callable(self, "_onFundChanged")
	if is_instance_valid(_connectedFundProvider) and _connectedFundProvider.is_connected("fundChanged", callback):
		_connectedFundProvider.disconnect("fundChanged", callback)
	_connectedFundProvider = null


func _onFundChanged(_questId: String) -> void:
	if active:
		refreshTab()


func _captureViewState() -> void:
	_pendingListScroll = 0
	_pendingDetailScroll = 0
	_restoreFocusQuestId = ""
	if !is_inside_tree():
		return
	_pendingListScroll = int(listScroll.scroll_vertical)
	_pendingDetailScroll = int(progressScroll.scroll_vertical)
	if !_focusIsInsideTab():
		return
	var focusOwner := get_viewport().gui_get_focus_owner()
	if focusOwner == null:
		return
	for questId in _questRows:
		var row: Button = _questRows[questId]
		if row == focusOwner or row.is_ancestor_of(focusOwner):
			_restoreFocusQuestId = questId
			return
	if focusOwner == progressScroll:
		_restoreFocusQuestId = _selectedQuestId
		return
	for row in _nextRows:
		if row.get("button") == focusOwner:
			_restoreFocusQuestId = _selectedQuestId
			return


func _restoreViewState() -> void:
	listScroll.scroll_vertical = _pendingListScroll
	progressScroll.scroll_vertical = _pendingDetailScroll
	call_deferred("_applyPendingViewState")


func _applyPendingViewState() -> void:
	listScroll.scroll_vertical = _pendingListScroll
	progressScroll.scroll_vertical = _pendingDetailScroll
	if _restoreFocusQuestId.is_empty() or !active or !is_visible_in_tree():
		_restoreFocusQuestId = ""
		return
	var row: Button = _questRows.get(_restoreFocusQuestId) as Button
	if row != null:
		row.grab_focus()
	else:
		var target := getFocusTarget()
		if target != null:
			target.grab_focus()
	_restoreFocusQuestId = ""


func _focusIsInsideTab() -> bool:
	if !is_inside_tree():
		return false
	var focusOwner := get_viewport().gui_get_focus_owner()
	return focusOwner != null and is_ancestor_of(focusOwner)


func _showStateMessage(message: String) -> void:
	contentView.visible = false
	stateView.visible = true
	stateMessageLabel.text = message
	stateTabSprite.tabIcon = tabIcon


func _showContent() -> void:
	stateView.visible = false
	contentView.visible = true


func _clearView() -> void:
	_clearRows()
	_clearProgress()
	_clearNextRows()
	titleLabel.text = ""
	questStateLabel.text = ""
	summaryLabel.text = ""
	fundLabel.text = ""
	fundPanel.visible = false
	nextPanel.visible = false


## Defensive provider-entry normalization: malformed entries are skipped rather
## than shown as live data. Returns {} and warns on any invalid field.
func _normalizeEntry(rawEntry: Dictionary) -> Dictionary:
	var questId := str(rawEntry.get("quest_id", ""))
	if questId.is_empty():
		push_warning("Quests tab: ignored an entry without quest_id.")
		return {}
	var status := str(rawEntry.get("status", ""))
	if status != STATUS_ACTIVE and status != STATUS_COMPLETED:
		push_warning("Quests tab: entry '%s' has invalid status '%s'." % [questId, status])
		return {}
	var title := str(rawEntry.get("title", ""))
	if title.strip_edges().is_empty():
		push_warning("Quests tab: entry '%s' has an empty title." % questId)
		return {}

	var historyValue = rawEntry.get("history", [])
	if !(historyValue is Array):
		push_warning("Quests tab: entry '%s' has a non-Array history." % questId)
		return {}
	var history: Array[Dictionary] = []
	for historyValueItem in historyValue:
		if !(historyValueItem is Dictionary):
			push_warning("Quests tab: entry '%s' has a malformed history item." % questId)
			return {}
		var historyItem := historyValueItem as Dictionary
		var objectiveId := str(historyItem.get("objective_id", ""))
		var text := str(historyItem.get("text", ""))
		if objectiveId.is_empty() or text.strip_edges().is_empty():
			push_warning("Quests tab: entry '%s' has an incomplete history item." % questId)
			return {}
		history.append({ "objective_id": objectiveId, "text": text })

	var currentValue = rawEntry.get("current_objectives", [])
	if !(currentValue is Array):
		push_warning("Quests tab: entry '%s' has a non-Array current_objectives." % questId)
		return {}
	var currentObjectives: Array[Dictionary] = []
	var seenObjectiveIds := {}
	for currentValueItem in currentValue:
		if !(currentValueItem is Dictionary):
			push_warning("Quests tab: entry '%s' has a malformed current objective." % questId)
			return {}
		var currentRaw := currentValueItem as Dictionary
		var objectiveId := str(currentRaw.get("objective_id", ""))
		var text := str(currentRaw.get("text", ""))
		if objectiveId.is_empty() or text.strip_edges().is_empty() or seenObjectiveIds.has(objectiveId):
			push_warning("Quests tab: entry '%s' has an incomplete current objective." % questId)
			return {}
		seenObjectiveIds[objectiveId] = true
		currentObjectives.append({
			"objective_id": objectiveId,
			"text": text,
			"target_id": str(currentRaw.get("target_id", "")),
		})
	if status == STATUS_ACTIVE and currentObjectives.is_empty():
		push_warning("Quests tab: active entry '%s' has no valid current objective." % questId)
		return {}
	if status == STATUS_COMPLETED and !currentObjectives.is_empty():
		push_warning("Quests tab: completed entry '%s' has current objectives." % questId)
		return {}

	var fundTargetValue = rawEntry.get("fund_target", 0)
	if typeof(fundTargetValue) != TYPE_INT or int(fundTargetValue) < 0:
		push_warning("Quests tab: entry '%s' has an invalid fund target." % questId)
		return {}

	return {
		"quest_id": questId,
		"title": title,
		"summary": str(rawEntry.get("summary", "")),
		"status": status,
		"history": history,
		"current_objectives": currentObjectives,
		"fund_target": int(fundTargetValue),
	}


func _rebuildRows() -> void:
	_clearRows()
	var group := ButtonGroup.new()
	var activeIds: Array[String] = []
	var completedIds: Array[String] = []
	for entry in _orderedEntries:
		var questId := str(entry["quest_id"])
		var isActive := str(entry["status"]) == STATUS_ACTIVE
		var row := Button.new()
		row.text = str(entry["title"])
		row.icon = ACTIVE_ICON if isActive else COMPLETED_ICON
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.focus_mode = Control.FOCUS_ALL
		row.toggle_mode = true
		row.button_group = group
		row.tooltip_text = row.text
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.set_meta("quest_id", questId)
		row.pressed.connect(_onQuestRowPressed.bind(questId))
		if isActive:
			activeQuestRows.add_child(row)
			activeIds.append(questId)
		else:
			completedQuestRows.add_child(row)
			completedIds.append(questId)
		_questRows[questId] = row
	_focusOrder = []
	_focusOrder.append_array(activeIds)
	_focusOrder.append_array(completedIds)
	activeHeader.visible = !activeIds.is_empty()
	completedHeader.visible = !completedIds.is_empty()


func _clearRows() -> void:
	for questId in _questRows:
		var row: Button = _questRows[questId]
		if is_instance_valid(row):
			if row.get_parent() != null:
				row.get_parent().remove_child(row)
			row.free()
	_questRows = {}
	_focusOrder = []


func _clearProgress() -> void:
	for child in progressEntries.get_children():
		progressEntries.remove_child(child)
		child.free()


func _reconcileSelection() -> void:
	if !_selectedQuestId.is_empty() and (_entriesById.has(_selectedQuestId) or _invalidEntryIds.has(_selectedQuestId)):
		return
	_selectedQuestId = ""
	var firstAny := ""
	var firstActive := ""
	for entry in _orderedEntries:
		var questId := str(entry["quest_id"])
		if firstAny.is_empty():
			firstAny = questId
		if firstActive.is_empty() and str(entry["status"]) == STATUS_ACTIVE:
			firstActive = questId
	_selectedQuestId = firstActive if !firstActive.is_empty() else firstAny


func _selectedRow() -> Button:
	if _selectedQuestId.is_empty():
		return null
	return _questRows.get(_selectedQuestId) as Button


func _updateRowSelection() -> void:
	for questId in _questRows:
		var row: Button = _questRows[questId]
		row.button_pressed = questId == _selectedQuestId


func _onQuestRowPressed(questId: String) -> void:
	if !_entriesById.has(questId):
		return
	_selectedQuestId = questId
	_renderSelectedQuest()


## Emits one navigation request built from the pressed Next row, or from the
## first Next row that has a target when called without an objective id.
func _onShowOnMapPressed(objectiveId := "") -> void:
	var entry: Dictionary = _entriesById.get(_selectedQuestId, {})
	if entry.is_empty():
		return
	var chosen: Dictionary = {}
	for row in _nextRows:
		if !objectiveId.is_empty() and str(row["objective_id"]) != objectiveId:
			continue
		if str(row["target_id"]).is_empty():
			continue
		chosen = row
		break
	if chosen.is_empty():
		return
	showOnMapRequested.emit({
		"quest_id": _selectedQuestId,
		"objective_id": str(chosen["objective_id"]),
		"target_id": str(chosen["target_id"]),
	})


func _renderSelectedQuest() -> void:
	if _invalidEntryIds.has(_selectedQuestId) and !_entriesById.has(_selectedQuestId):
		_renderUnavailableDetail()
		_updateRowSelection()
		_wireFocusNeighbours()
		return
	var entry: Dictionary = _entriesById.get(_selectedQuestId, {})
	if entry.is_empty():
		_renderEmptyDetail()
		_updateRowSelection()
		_wireFocusNeighbours()
		return

	var status := str(entry["status"])
	titleLabel.text = str(entry["title"])
	questStateLabel.text = "Active" if status == STATUS_ACTIVE else "Completed"
	summaryLabel.text = str(entry["summary"])
	_clearNextRows()
	var currentObjectives: Array = entry.get("current_objectives", [])
	nextPanel.visible = status == STATUS_ACTIVE and !currentObjectives.is_empty()
	if nextPanel.visible:
		for objective in currentObjectives:
			_addNextRow(objective)
	_renderFund(entry, status)
	var history: Array[Dictionary] = entry.get("history", [])
	_buildProgress(history)
	_updateRowSelection()
	_wireFocusNeighbours()


## One Next row per available objective, in authored order. Only objectives with
## an authored target get a map action; a targetless branch still shows its text.
func _addNextRow(objective: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.text = str(objective.get("text", ""))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var objectiveId := str(objective.get("objective_id", ""))
	var targetId := str(objective.get("target_id", ""))
	var button: Button = null
	if !targetId.is_empty():
		button = Button.new()
		button.text = "Show on map"
		button.tooltip_text = label.text
		button.set_meta("quest_id", _selectedQuestId)
		button.set_meta("objective_id", objectiveId)
		button.set_meta("target_id", targetId)
		button.pressed.connect(_onShowOnMapPressed.bind(objectiveId))
		row.add_child(button)
	nextEntries.add_child(row)
	_nextRows.append({
		"objective_id": objectiveId,
		"target_id": targetId,
		"label": label,
		"button": button,
	})


## The separate quest fund row: authored target plus the live balance read from
## the fund provider. Quests without a fund target show no row.
func _renderFund(entry: Dictionary, status: String) -> void:
	fundPanel.visible = false
	fundLabel.text = ""
	var fundTarget := int(entry.get("fund_target", 0))
	if status != STATUS_ACTIVE or fundTarget <= 0:
		return
	var amount := 0
	var fund := _resolveFundProvider()
	if fund != null and fund.has_method("getFund"):
		amount = maxi(0, int(fund.getFund(str(entry.get("quest_id", "")))))
	fundLabel.text = "%s Fund: %d / %d" % [str(entry.get("title", "")), amount, fundTarget]
	fundPanel.visible = true


func _clearNextRows() -> void:
	for child in nextEntries.get_children():
		nextEntries.remove_child(child)
		child.free()
	_nextRows = []


func _nextActionButtons() -> Array[Button]:
	var buttons: Array[Button] = []
	for row in _nextRows:
		var button = row.get("button")
		if button is Button:
			buttons.append(button as Button)
	return buttons


func _renderUnavailableDetail() -> void:
	titleLabel.text = STATE_UNAVAILABLE
	questStateLabel.text = ""
	summaryLabel.text = ""
	_clearNextRows()
	nextPanel.visible = false
	fundLabel.text = ""
	fundPanel.visible = false
	_clearProgress()


func _renderEmptyDetail() -> void:
	titleLabel.text = STATE_SELECT_PROMPT
	questStateLabel.text = ""
	summaryLabel.text = ""
	_clearNextRows()
	nextPanel.visible = false
	fundLabel.text = ""
	fundPanel.visible = false
	_clearProgress()


func _buildProgress(history: Array[Dictionary]) -> void:
	_clearProgress()
	if history.is_empty():
		_addProgressMessage(STATE_NO_HISTORY)
		return
	for item in history:
		_addProgressRow(str(item["text"]))


func _addProgressMessage(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progressEntries.add_child(label)


func _addProgressRow(text: String) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 4)
	var icon := TextureRect.new()
	icon.texture = COMPLETED_ICON
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	progressEntries.add_child(row)


func _wireFocusNeighbours() -> void:
	var selectedRow := _selectedRow()
	if selectedRow == null and !_focusOrder.is_empty():
		selectedRow = _questRows.get(_focusOrder[0]) as Button
	var buttons := _nextActionButtons()
	var rightTarget: Control = buttons[0] if !buttons.is_empty() else progressScroll
	for index in _focusOrder.size():
		var row: Button = _questRows[_focusOrder[index]]
		row.focus_neighbor_right = row.get_path_to(rightTarget)
		if index > 0:
			row.focus_neighbor_top = row.get_path_to(_questRows[_focusOrder[index - 1]] as Node)
		if index + 1 < _focusOrder.size():
			row.focus_neighbor_bottom = row.get_path_to(_questRows[_focusOrder[index + 1]] as Node)
	for index in buttons.size():
		var button: Button = buttons[index]
		if selectedRow != null:
			button.focus_neighbor_left = button.get_path_to(selectedRow)
		var topTarget: Control = buttons[index - 1] if index > 0 else selectedRow
		if topTarget != null:
			button.focus_neighbor_top = button.get_path_to(topTarget)
		var bottomTarget: Control = buttons[index + 1] if index + 1 < buttons.size() else progressScroll
		button.focus_neighbor_bottom = button.get_path_to(bottomTarget)
	if selectedRow == null:
		return
	progressScroll.focus_neighbor_left = progressScroll.get_path_to(selectedRow)
