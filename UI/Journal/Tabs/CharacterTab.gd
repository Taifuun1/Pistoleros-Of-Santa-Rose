extends JournalTab

## Journal Character tab (Docs/System Design/Journal/Character.md): a
## read-only party character sheet. It reads an injectable provider on
## activation and party changes, never mutates domain state and never reaches
## into Inventory/Journal internals through node paths.

const TextScene = preload("res://UI/RichTextLabel Extended 8px/RichTextLabelExtended8px.tscn")
const PartyMemberArtScript = preload("res://UI/Journal/PartyMemberArt.gd")
const MoveArtScript = preload("res://UI/Journal/MoveArt.gd")
const CharacterStatArtScript = preload("res://UI/Journal/CharacterStatArt.gd")

const STATE_UNAVAILABLE := "Character data unavailable"
const STATE_NO_MEMBERS := "No party members"
const MEMBER_BUTTON_SIZE = Vector2(24, 24)
const MOVE_BUTTON_SIZE = Vector2(24, 24)
const FORMATION_SIZE := 4
const STAT_ICON_SIZE = Vector2(12, 12)
const STAT_VALUE_WIDTH = 28.0
const CONTRIBUTION_KINDS = ["injury", "class", "equipment", "weapon", "core-derived", "event", "rodeo", "fight-effect"]
const MODIFIER_KINDS = ["injury", "knockout", "class", "equipment", "event"]
const STAT_FORMATS = ["integer", "percent", "text"]
const MOVE_CAP := 4
const MOVE_ORIGIN_LABELS = { "direct": "personal", "class": "class", "equipment": "equipment" }
const MOVE_CATEGORY_LABELS = { "attack_ability": "Attack ability", "ability": "Ability", "duck": "Duck" }
const MOVE_REASON_TEXT = {
	"data_unavailable": "Move data unavailable.",
	"management_unavailable": "Loadout changes are unavailable here.",
	"unknown_member": "That party member is unavailable.",
	"unknown_move": "That Move is not authored.",
	"move_not_available": "That Move is not granted to this member.",
	"already_active": "That Move is already active.",
	"not_active": "That Move is not active.",
	"move_cap_reached": "Activated Move limit reached (4).",
	"last_offensive_move": "At least one offensive Move must stay active.",
	"invalid_loadout": "The stored loadout is unavailable.",
}
const FORMATION_REASON_TEXT = {
	"management_unavailable": "Formation changes are unavailable here.",
	"unknown_member": "That party member is unavailable.",
	"invalid_position": "That formation position is invalid.",
}

## Provider Node contract: isCharacterDataAvailable(),
## getCharacterJournalSnapshot(), toggleActorAtFormationPosition(), and
## partyChanged(memberKey: String). Null resolves /root/Party.
var characterProvider: Node = null

var _snapshot: Dictionary = {}
var _membersByKey: Dictionary = {}
var _selectedMemberKey := ""
var _memberButtons: Dictionary = {}
var _formationSlotButtons: Array[Button] = []
var _moveButtons: Dictionary = {}
var _statCells: Dictionary = {}
var _connectedProvider: Node = null
var _pendingStatsScroll := 0
var _pendingDetailScroll := 0
var _focusWasInside := false
var _focusRegion := ""
var _focusFormationIndex := -1
var _focusMoveName := ""
var _activeMoveStyle: StyleBoxFlat = null

@onready var contentMargin: MarginContainer = $ContentMargin
@onready var contentView: Control = $ContentMargin/ContentView
@onready var memberScroll: ScrollContainer = $ContentMargin/ContentView/TopRow/MemberScroll
@onready var memberButtons: Control = $ContentMargin/ContentView/TopRow/MemberScroll/MemberButtons
@onready var formationButtons: HBoxContainer = $ContentMargin/ContentView/TopRow/FormationButtons
@onready var partyLevelText = $ContentMargin/ContentView/TopRow/PartyLevelText
@onready var memberIcon: TextureRect = $ContentMargin/ContentView/BodyColumns/LeftColumn/IdentityPanel/IdentityMargin/IdentityLayout/MemberIcon
@onready var nameText = $ContentMargin/ContentView/BodyColumns/LeftColumn/IdentityPanel/IdentityMargin/IdentityLayout/IdentityTextBox/NameText
@onready var classText = $ContentMargin/ContentView/BodyColumns/LeftColumn/IdentityPanel/IdentityMargin/IdentityLayout/IdentityTextBox/ClassText
@onready var hpText = $ContentMargin/ContentView/BodyColumns/LeftColumn/IdentityPanel/IdentityMargin/IdentityLayout/HpText
@onready var statsScroll: ScrollContainer = $ContentMargin/ContentView/BodyColumns/LeftColumn/StatsPanel/StatsMargin/StatsLayout/StatsScroll
@onready var statRows: GridContainer = $ContentMargin/ContentView/BodyColumns/LeftColumn/StatsPanel/StatsMargin/StatsLayout/StatsScroll/StatRows
@onready var movesGrid: GridContainer = $ContentMargin/ContentView/BodyColumns/RightColumn/MovesPanel/MovesMargin/MovesLayout/MovesGrid
@onready var moveFeedbackText = $ContentMargin/ContentView/BodyColumns/RightColumn/MovesPanel/MovesMargin/MovesLayout/MoveFeedbackText
@onready var detailScroll: ScrollContainer = $ContentMargin/ContentView/BodyColumns/RightColumn/DetailPanel/DetailMargin/DetailLayout/DetailScroll
@onready var rodeoNameText = $ContentMargin/ContentView/BodyColumns/RightColumn/DetailPanel/DetailMargin/DetailLayout/DetailScroll/DetailContent/RodeoNameText
@onready var rodeoDescriptionText = $ContentMargin/ContentView/BodyColumns/RightColumn/DetailPanel/DetailMargin/DetailLayout/DetailScroll/DetailContent/RodeoDescriptionText
@onready var modifierRows: Control = $ContentMargin/ContentView/BodyColumns/RightColumn/DetailPanel/DetailMargin/DetailLayout/DetailScroll/DetailContent/ModifierRows
@onready var moveTooltip = $MoveTooltip/Tooltip
@onready var stateView: Control = $StateView
@onready var stateTabSprite: TabSprite = $StateView/StateLayout/StateTabSprite
@onready var stateMessageLabel = $StateView/StateLayout/StateMessageLabel


func _ready() -> void:
	stateTabSprite.tabIcon = tabIcon
	var activeStyle := StyleBoxFlat.new()
	activeStyle.bg_color = Color(0.14, 0.12, 0.1, 0.85)
	activeStyle.border_color = Color(1.0, 0.85, 0.3, 1.0)
	activeStyle.set_border_width_all(2)
	_activeMoveStyle = activeStyle
	for column in range(1, FORMATION_SIZE + 1):
		var button: Button = formationButtons.get_node("Position%d" % column)
		button.custom_minimum_size = MEMBER_BUTTON_SIZE
		PartyMemberArtScript.applyPortraitButtonStyle(button)
		button.pressed.connect(_onFormationPressed.bind(column))
		_formationSlotButtons.append(button)
	for label in [nameText, classText, partyLevelText, hpText, rodeoNameText, rodeoDescriptionText, moveFeedbackText, stateMessageLabel]:
		label.setRichTextLabel("")
	contentMargin.visible = false
	_showStateMessage(STATE_UNAVAILABLE)


func refreshTab() -> void:
	_captureViewState()
	_clearNormalized()
	var provider := _resolveCharacterProvider()
	if active:
		_connectProvider(provider)
	else:
		_disconnectProvider()
	if !_providerCanRead(provider):
		_clearView()
		_showStateMessage(STATE_UNAVAILABLE)
		return
	if !bool(provider.isCharacterDataAvailable()):
		_clearView()
		_showStateMessage(STATE_UNAVAILABLE)
		return
	var snapshotValue = provider.getCharacterJournalSnapshot()
	if !(snapshotValue is Dictionary) or !_normalizeSnapshot(snapshotValue):
		_clearView()
		_showStateMessage(STATE_UNAVAILABLE)
		return
	if _membersByKey.is_empty():
		_clearView()
		_showStateMessage(STATE_NO_MEMBERS)
		return
	_rebuildViews()
	_showContent()
	_restoreViewState()


func setTabActive(tabActive: bool) -> void:
	super.setTabActive(tabActive)
	if tabActive:
		_connectProvider(_resolveCharacterProvider())
	else:
		_disconnectProvider()


func getFocusTarget() -> Control:
	var selected: Button = _memberButtons.get(_selectedMemberKey, null)
	if selected != null and selected.is_visible_in_tree():
		return selected
	for memberKey in _memberButtons:
		var button: Button = _memberButtons[memberKey]
		if button.is_visible_in_tree():
			return button
	return null


func _exit_tree() -> void:
	_hideMoveTooltip()
	_disconnectProvider()


func _resolveCharacterProvider() -> Node:
	if characterProvider != null:
		return characterProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Party")


func _providerCanRead(provider: Node) -> bool:
	return provider != null and provider.has_method("isCharacterDataAvailable") and provider.has_method("getCharacterJournalSnapshot")


func _connectProvider(provider: Node) -> void:
	if _connectedProvider == provider:
		return
	_disconnectProvider()
	if provider == null:
		return
	if provider.has_signal("partyChanged"):
		var callback := Callable(self, "_onProviderChanged")
		if !provider.is_connected("partyChanged", callback):
			provider.connect("partyChanged", callback)
	_connectedProvider = provider


func _disconnectProvider() -> void:
	if _connectedProvider == null:
		return
	var callback := Callable(self, "_onProviderChanged")
	if _connectedProvider.has_signal("partyChanged") and _connectedProvider.is_connected("partyChanged", callback):
		_connectedProvider.disconnect("partyChanged", callback)
	_connectedProvider = null


func _onProviderChanged(_memberKey = "") -> void:
	if active:
		refreshTab()


func _clearNormalized() -> void:
	_snapshot = {}
	_membersByKey = {}

func _normalizeSnapshot(value: Dictionary) -> bool:
	if !(value.get("members", null) is Array):
		return false
	var levelValue = value.get("level", null)
	if typeof(levelValue) != TYPE_INT and typeof(levelValue) != TYPE_FLOAT:
		return false
	var normalized = []
	for index in value.members.size():
		var member = _normalizeMember(value.members[index])
		if member.is_empty():
			push_warning("Character tab: ignored invalid member at index %d." % index)
			continue
		normalized.append(member)
	if !value.members.is_empty() and normalized.is_empty():
		return false
	_snapshot = {
		"level": int(levelValue),
		"members": normalized,
		"formation": [],
		"managementAllowed": false,
	}
	_membersByKey = {}
	for member in normalized:
		_membersByKey[member.key] = member
	var formationValue = value.get("formation", null)
	if !(formationValue is Array) or (formationValue as Array).size() != FORMATION_SIZE:
		return false
	var normalizedFormation := []
	var occupied := {}
	for slot in formationValue:
		if slot == null:
			normalizedFormation.append(null)
			continue
		if !(slot is String):
			return false
		var memberKey := str(slot)
		if !_membersByKey.has(memberKey) or occupied.has(memberKey):
			return false
		occupied[memberKey] = true
		normalizedFormation.append(memberKey)
	_snapshot.formation = normalizedFormation
	_snapshot.managementAllowed = bool(value.get("managementAllowed", false))
	for memberKey in _membersByKey:
		var member: Dictionary = _membersByKey[memberKey]
		var formationIndex := normalizedFormation.find(memberKey)
		var derivedColumn := formationIndex + 1 if formationIndex >= 0 else 0
		var declared := int(member.get("declaredShootoutColumn", -1))
		if declared >= 0 and declared != derivedColumn:
			return false
		member["shootoutColumn"] = derivedColumn
		member.erase("declaredShootoutColumn")
	return true


func _normalizeMember(value) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var member = value as Dictionary
	var key = str(member.get("key", ""))
	var actorName = str(member.get("actorName", ""))
	if key.is_empty() or actorName.is_empty():
		return {}
	var declaredColumn := -1
	if member.has("shootoutColumn"):
		if typeof(member.shootoutColumn) != TYPE_INT:
			return {}
		declaredColumn = int(member.shootoutColumn)
		if declaredColumn < 0 or declaredColumn > FORMATION_SIZE:
			return {}
	if !(member.get("statRows", null) is Array) or !(member.get("modifiers", null) is Array):
		return {}
	var hp = _numberOrNull(member.get("hp", null))
	var mxHp = _numberOrNull(member.get("mxHp", null))
	if hp == null or mxHp == null:
		return {}
	var rows = []
	for rowValue in member.statRows:
		var row = _normalizeStatRow(rowValue)
		if row.is_empty():
			return {}
		rows.append(row)
	var modifiers = []
	for modifierValue in member.modifiers:
		var modifier = _normalizeModifier(modifierValue)
		if modifier.is_empty():
			continue
		modifiers.append(modifier)
	var rodeo = null
	if member.get("rodeo", null) != null:
		rodeo = _normalizeRodeo(member.rodeo)
		if rodeo.is_empty():
			return {}
	return {
		"key": key,
		"actorName": actorName,
		"declaredShootoutColumn": declaredColumn,
		"characterClass": str(member.get("characterClass", "")),
		"downed": bool(member.get("downed", false)),
		"hp": int(hp),
		"mxHp": int(mxHp),
		"statRows": rows,
		"modifiers": modifiers,
		"rodeo": rodeo,
		"moveLoadout": _normalizeMoveLoadout(member.get("moveLoadout", null)),
	}


## Provider loadout projection, normalized for rendering. A missing or failed
## projection renders the unavailable state instead of invalidating the member.
func _normalizeMoveLoadout(value) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var loadout = value as Dictionary
	if !bool(loadout.get("success", false)):
		return {}
	var available := []
	for entryValue in loadout.get("available", []):
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		var entryName := str(entry.get("name", ""))
		if entryName.is_empty():
			continue
		var actorUser := []
		for columnValue in entry.get("actorUser", []):
			if typeof(columnValue) == TYPE_INT:
				actorUser.append(int(columnValue))
		available.append({
			"name": entryName,
			"origin": str(entry.get("origin", "")),
			"slot": str(entry.get("slot", "")),
			"active": bool(entry.get("active", false)),
			"offensive": bool(entry.get("offensive", false)),
			"description": str(entry.get("description", "")),
			"category": str(entry.get("category", "")),
			"actorUser": actorUser,
			"icon": str(entry.get("icon", "")),
		})
	return {
		"success": true,
		"available": available,
		"used": int(loadout.get("used", 0)),
		"cap": int(loadout.get("cap", MOVE_CAP)),
		"managementAllowed": bool(loadout.get("managementAllowed", false)),
	}


func _normalizeStatRow(value) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var row = value as Dictionary
	for field in ["group", "path", "label", "format"]:
		if !(row.get(field, null) is String):
			return {}
	if !STAT_FORMATS.has(str(row.format)) or !row.has("base") or !row.has("effective"):
		return {}
	var contributions := []
	var contributionsValue = row.get("contributions", null)
	if contributionsValue is Array:
		for contributionValue in contributionsValue:
			var contribution := _normalizeContribution(contributionValue)
			if !contribution.is_empty():
				contributions.append(contribution)
	return {
		"group": str(row.group),
		"path": str(row.path),
		"label": str(row.label),
		"format": str(row.format),
		"base": row.base,
		"effective": row.effective,
		"contributions": contributions,
	}


func _normalizeContribution(value) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var contribution = value as Dictionary
	var kind := str(contribution.get("kind", ""))
	if !CONTRIBUTION_KINDS.has(kind):
		return {}
	var format := str(contribution.get("format", "integer"))
	if !STAT_FORMATS.has(format):
		return {}
	if !(contribution.get("sourceId", null) is String) or !(contribution.get("name", null) is String):
		return {}
	var amount = contribution.get("amount", null)
	if format == "text":
		if !(amount is String):
			return {}
	else:
		amount = _numberOrNull(amount)
		if amount == null:
			return {}
	return {
		"kind": kind,
		"sourceId": str(contribution.sourceId),
		"name": str(contribution.name),
		"amount": amount,
		"format": format,
		"detail": str(contribution.get("detail", "")),
	}


func _normalizeModifier(value) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var modifier = value as Dictionary
	var kind = str(modifier.get("kind", ""))
	if !MODIFIER_KINDS.has(kind):
		return {}
	if !(modifier.get("effects", null) is Array):
		return {}
	var effects = []
	for effectValue in modifier.effects:
		if !(effectValue is Dictionary):
			continue
		var effect = effectValue as Dictionary
		if !(effect.get("path", null) is String) or !(effect.get("label", null) is String):
			continue
		var effectFormat := str(effect.get("format", "integer"))
		if !STAT_FORMATS.has(effectFormat):
			continue
		var amount
		if effectFormat == "text":
			amount = effect.get("amount", null)
			if !(amount is String):
				continue
		else:
			amount = _numberOrNull(effect.get("amount", null))
			if amount == null:
				continue
		effects.append({
			"path": str(effect.path),
			"label": str(effect.label),
			"amount": amount,
			"format": effectFormat,
		})
	if effects.is_empty():
		return {}
	return {
		"kind": kind,
		"sourceId": str(modifier.get("sourceId", "")),
		"name": str(modifier.get("name", "")),
		"slot": str(modifier.get("slot", "")),
		"effects": effects,
		"shootoutsLeft": int(_numberOrZero(modifier.get("shootoutsLeft", 0))),
		"tilesLeft": _numberOrZero(modifier.get("tilesLeft", 0.0)),
		"detail": str(modifier.get("detail", "")),
	}


func _normalizeRodeo(value) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var key = str(value.get("key", ""))
	if key.is_empty():
		return {}
	var rodeoName = str(value.get("name", ""))
	if rodeoName.is_empty():
		rodeoName = key
	return {
		"key": key,
		"available": bool(value.get("available", false)),
		"name": rodeoName,
		"description": str(value.get("description", "")),
	}


func _numberOrNull(value):
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return value
	return null

func _rebuildViews() -> void:
	_reconcileSelection()
	_buildMemberButtons()
	_renderFormation()
	_renderMember()
	_wireFocusNeighbours()


func _reconcileSelection() -> void:
	if _membersByKey.is_empty():
		_selectedMemberKey = ""
		return
	if !_membersByKey.has(_selectedMemberKey):
		_selectedMemberKey = str(_membersByKey.keys()[0])


func _selectedMember() -> Dictionary:
	return _membersByKey.get(_selectedMemberKey, {})


func _buildMemberButtons() -> void:
	_clearChildren(memberButtons)
	_memberButtons = {}
	var group := ButtonGroup.new()
	for memberKey in _membersByKey:
		var member = _membersByKey[memberKey]
		var actorName = str(member.get("actorName", memberKey))
		var button := Button.new()
		button.custom_minimum_size = MEMBER_BUTTON_SIZE
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.icon = PartyMemberArtScript.textureForActorName(actorName)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_ALL
		button.button_pressed = memberKey == _selectedMemberKey
		button.tooltip_text = actorName
		button.pressed.connect(_onMemberPressed.bind(str(memberKey)))
		memberButtons.add_child(button)
		PartyMemberArtScript.applyPortraitButtonStyle(button)
		_memberButtons[str(memberKey)] = button
	var visibleCount := mini(_memberButtons.size(), 5)
	if visibleCount > 0:
		memberScroll.custom_minimum_size.x = visibleCount * MEMBER_BUTTON_SIZE.x + maxi(visibleCount - 1, 0) * 2.0


func _renderFormation() -> void:
	var formation: Array = _snapshot.get("formation", [])
	var managementAllowed := bool(_snapshot.get("managementAllowed", false))
	for index in FORMATION_SIZE:
		var button: Button = _formationSlotButtons[index]
		var memberKey = formation[index] if index < formation.size() else null
		if memberKey is String and _membersByKey.has(memberKey):
			var member: Dictionary = _membersByKey[memberKey]
			var actorName := str(member.get("actorName", memberKey))
			button.text = ""
			button.icon = PartyMemberArtScript.textureForActorName(actorName)
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.tooltip_text = "%s — Position %d" % [actorName, index + 1]
			button.set_meta("formation_member", memberKey)
		else:
			button.icon = null
			button.text = str(index + 1)
			button.tooltip_text = "Empty — Position %d" % (index + 1)
			button.set_meta("formation_member", "")
		button.disabled = !managementAllowed
		if !managementAllowed:
			button.tooltip_text = FORMATION_REASON_TEXT["management_unavailable"]


func _renderMember() -> void:
	var member = _selectedMember()
	if member.is_empty():
		return
	_renderIdentity(member)
	_renderStats(member)
	_renderDetails(member)
	_renderMoves(member)


func _renderIdentity(member: Dictionary) -> void:
	var actorName = str(member.get("actorName", member.key))
	memberIcon.texture = PartyMemberArtScript.textureForActorName(actorName)
	nameText.setRichTextLabel(_escape(actorName))
	var characterClassName = str(member.get("characterClass", ""))
	if characterClassName.is_empty():
		characterClassName = "Class unavailable"
	classText.setRichTextLabel(_escape(characterClassName))
	partyLevelText.setRichTextLabel("Party level %d" % int(_snapshot.get("level", 1)))
	hpText.setRichTextLabel("HP %d / %d" % [int(member.hp), int(member.mxHp)])


func _renderStats(member: Dictionary) -> void:
	_clearChildren(statRows)
	_statCells = {}
	for rowValue in member.statRows:
		if rowValue is Dictionary:
			var row = rowValue as Dictionary
			var cell := _makeStatCell(row)
			statRows.add_child(cell)
			_statCells[str(row.get("path", ""))] = cell


func _makeStatCell(row: Dictionary) -> Control:
	var path := str(row.get("path", ""))
	var cell := HBoxContainer.new()
	cell.name = "Stat_%s" % path.replace(".", "_")
	cell.custom_minimum_size = Vector2(0, 14)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 2)
	cell.tooltip_text = _statTooltip(row)
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.set_meta("stat_path", path)
	var icon := TextureRect.new()
	icon.texture = CharacterStatArtScript.textureForStatPath(path)
	icon.custom_minimum_size = STAT_ICON_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(icon)
	var displayedValue = row.get("effective", null)
	if path == "weapon.weapon" and displayedValue is String and !str(displayedValue).is_empty():
		displayedValue = str(displayedValue).left(2)
	var valueLabel = _newValueLabel()
	valueLabel.setRichTextLabel(_formatValue(displayedValue, str(row.get("format", "integer"))))
	valueLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	valueLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	valueLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(valueLabel)
	cell.set_meta("value_label", valueLabel)
	cell.set_meta("stat_icon", icon)
	return cell


func _newValueLabel():
	var label = TextScene.instantiate()
	label.custom_minimum_size = Vector2(STAT_VALUE_WIDTH, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_END
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


func _statTooltip(row: Dictionary) -> String:
	var statFormat := str(row.get("format", "integer"))
	var lines := [str(row.get("label", "Stat"))]
	lines.append("Base: %s" % _formatValue(row.get("base", null), statFormat, false))
	lines.append("Effective: %s" % _formatValue(row.get("effective", null), statFormat, false))
	var contributionsValue = row.get("contributions", [])
	var contributions: Array = contributionsValue if contributionsValue is Array else []
	if contributions.is_empty():
		lines.append("No persistent modifiers")
	else:
		for contributionValue in contributions:
			if contributionValue is Dictionary:
				lines.append(_formatContribution(contributionValue))
	return "\n".join(lines)


func _formatContribution(contribution: Dictionary) -> String:
	var contributionFormat := str(contribution.get("format", "integer"))
	var amountText := ""
	if contributionFormat == "text":
		amountText = _formatValue(contribution.get("amount", null), "text", false)
	else:
		amountText = _signedAmount(contribution.get("amount", 0), contributionFormat)
	var line := "%s: %s" % [str(contribution.get("name", "")), amountText]
	var detail := str(contribution.get("detail", ""))
	if !detail.is_empty():
		line += " — %s" % detail
	return line

func _renderDetails(member: Dictionary) -> void:
	_clearChildren(modifierRows)
	_renderRodeo(member.get("rodeo", null))
	if member.modifiers.is_empty():
		_addDetailRow(modifierRows, "No persistent modifiers.", null)
		return
	for modifierValue in member.modifiers:
		var modifier = modifierValue as Dictionary
		var colorKey = "status" if str(modifier.kind) == "injury" or str(modifier.kind) == "event" else ("offense" if str(modifier.kind) == "class" else "defense")
		_addDetailRow(modifierRows, _modifierText(modifier), colorKey)


func _renderMoves(member: Dictionary) -> void:
	_clearChildren(movesGrid)
	_moveButtons = {}
	_hideMoveTooltip()
	moveFeedbackText.setRichTextLabel("")
	var loadoutValue = member.get("moveLoadout", null)
	var loadout: Dictionary = loadoutValue if loadoutValue is Dictionary else {}
	if !bool(loadout.get("success", false)):
		_addDetailRow(movesGrid, "Move data unavailable.", null)
		return
	var availableValue = loadout.get("available", null)
	var available: Array = availableValue if availableValue is Array else []
	var managementAllowed := bool(loadout.get("managementAllowed", false))
	var activeCount := int(loadout.get("used", 0))
	var cap := int(loadout.get("cap", MOVE_CAP))
	var offensiveActive := 0
	for entryValue in available:
		if entryValue is Dictionary and bool(entryValue.get("active", false)) and bool(entryValue.get("offensive", false)):
			offensiveActive += 1
	if available.is_empty():
		_addDetailRow(movesGrid, "No granted Moves.", null)
		return
	for entryValue in available:
		if entryValue is Dictionary:
			var button := _makeMoveButton(entryValue, managementAllowed, activeCount, cap, offensiveActive)
			movesGrid.add_child(button)
			_moveButtons[str(entryValue.get("name", ""))] = button
	if !managementAllowed:
		moveFeedbackText.setRichTextLabel(MOVE_REASON_TEXT["management_unavailable"], "defense")


func _makeMoveButton(entry: Dictionary, managementAllowed: bool, activeCount: int, cap: int, offensiveActive: int) -> Button:
	var moveName := str(entry.get("name", ""))
	var isActive := bool(entry.get("active", false))
	var button := Button.new()
	button.custom_minimum_size = MOVE_BUTTON_SIZE
	button.focus_mode = Control.FOCUS_ALL
	button.text = ""
	button.icon = MoveArtScript.textureForMove(moveName, { "icon": str(entry.get("icon", "")) })
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.set_meta("move_name", moveName)
	button.set_meta("move_active", isActive)
	button.pressed.connect(_onMoveRowPressed.bind(moveName))
	PartyMemberArtScript.applyPortraitButtonStyle(button)
	if isActive and _activeMoveStyle != null:
		for state in ["normal", "hover", "pressed", "disabled"]:
			button.add_theme_stylebox_override(state, _activeMoveStyle)
	var reason := ""
	if !managementAllowed:
		reason = MOVE_REASON_TEXT["management_unavailable"]
	elif isActive and bool(entry.get("offensive", false)) and offensiveActive <= 1:
		reason = MOVE_REASON_TEXT["last_offensive_move"]
	elif !isActive and activeCount >= cap:
		reason = MOVE_REASON_TEXT["move_cap_reached"]
	button.disabled = reason != ""
	button.tooltip_text = ""
	button.set_meta("move_tooltip", _moveTooltip(entry, reason))
	button.mouse_entered.connect(_showMoveTooltip.bind(button))
	button.mouse_exited.connect(_hideMoveTooltip)
	return button


func _showMoveTooltip(button: Button) -> void:
	if moveTooltip == null:
		return
	var tooltipValue = button.get_meta("move_tooltip", "")
	var fullText := str(tooltipValue)
	if fullText.is_empty():
		return
	var lines := fullText.split("\n")
	var title := str(lines[0])
	var description := "\n".join(lines.slice(1))
	moveTooltip.updateTooltip(_escape(title), _escape(description))
	moveTooltip.showTooltip()


func _hideMoveTooltip() -> void:
	if moveTooltip != null:
		moveTooltip.hideTooltip()


func _moveTooltip(entry: Dictionary, reason := "") -> String:
	var lines := [str(entry.get("name", ""))]
	var description := str(entry.get("description", ""))
	if !description.is_empty():
		lines.append(description)
	var category := str(entry.get("category", ""))
	if !category.is_empty():
		lines.append("Category: %s" % str(MOVE_CATEGORY_LABELS.get(category, category.capitalize())))
	var origin := str(MOVE_ORIGIN_LABELS.get(str(entry.get("origin", "")), "granted"))
	var source := "Source: %s" % origin
	var slot := str(entry.get("slot", ""))
	if !slot.is_empty():
		source += " (%s)" % slot
	lines.append(source)
	lines.append("State: %s" % ("Active" if bool(entry.get("active", false)) else "Inactive"))
	var actorUser: Array = entry.get("actorUser", [])
	if !actorUser.is_empty():
		var columns := []
		for value in actorUser:
			columns.append(str(value))
		lines.append("Usable from position %s" % ", ".join(columns))
	if !reason.is_empty():
		lines.append(reason)
	return "\n".join(lines)


## One Activate/Deactivate command through the resolved provider; the provider's
## partyChanged signal owns the re-render.
func _onMoveRowPressed(moveName: String) -> void:
	if !bool(_selectedMember().get("moveLoadout", {}).get("managementAllowed", false)):
		moveFeedbackText.setRichTextLabel(MOVE_REASON_TEXT["management_unavailable"], "defense")
		return
	var provider := _resolveCharacterProvider()
	if !_providerCanRead(provider) or !provider.has_method("getMoveLoadoutSnapshot") or _selectedMemberKey == "":
		moveFeedbackText.setRichTextLabel(MOVE_REASON_TEXT["data_unavailable"], "defense")
		return
	var loadout: Dictionary = provider.getMoveLoadoutSnapshot(_selectedMemberKey)
	if !bool(loadout.get("success", false)):
		moveFeedbackText.setRichTextLabel(MOVE_REASON_TEXT["data_unavailable"], "defense")
		return
	var isActive := false
	for entryValue in loadout.get("available", []):
		if entryValue is Dictionary and str(entryValue.get("name", "")) == moveName:
			isActive = bool(entryValue.get("active", false))
	var result := {}
	if isActive and provider.has_method("deactivateMove"):
		result = provider.deactivateMove(_selectedMemberKey, moveName)
	elif !isActive and provider.has_method("activateMove"):
		result = provider.activateMove(_selectedMemberKey, moveName)
	if !bool(result.get("success", false)):
		var reason := str(result.get("reason", ""))
		moveFeedbackText.setRichTextLabel(str(MOVE_REASON_TEXT.get(reason, "That change was refused.")), "defense")
		return


func _renderRodeo(rodeo) -> void:
	if rodeo == null:
		rodeoNameText.setRichTextLabel("No Rodeo")
		rodeoDescriptionText.setRichTextLabel("No Rodeo assigned.")
		return
	var rodeoName = str(rodeo.get("name", rodeo.get("key", "")))
	if !bool(rodeo.get("available", false)):
		rodeoNameText.setRichTextLabel(_escape(rodeoName))
		rodeoDescriptionText.setRichTextLabel("Rodeo data unavailable.")
		return
	var description = str(rodeo.get("description", ""))
	if description.strip_edges().is_empty():
		description = "No description."
	rodeoNameText.setRichTextLabel(_escape(rodeoName))
	rodeoDescriptionText.setRichTextLabel(_escape(description))


func _addDetailRow(container: Node, text: String, colorKey) -> void:
	var label = TextScene.instantiate()
	if colorKey != null:
		label.setRichTextLabel(text, colorKey)
	else:
		label.setRichTextLabel(text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	container.add_child(label)


func _modifierText(modifier: Dictionary) -> String:
	var parts = []
	for effectValue in modifier.effects:
		var effect = effectValue as Dictionary
		var effectFormat := str(effect.get("format", "integer"))
		var rendered := _escape(str(effect.get("amount", ""))) if effectFormat == "text" else _signedAmount(effect.get("amount", 0), effectFormat)
		parts.append("%s %s" % [
			rendered,
			_escape(str(effect.get("label", ""))),
		])
	var text = "%s: %s" % [_escape(str(modifier.get("name", ""))), ", ".join(parts)]
	var shootoutsLeft = int(modifier.get("shootoutsLeft", 0))
	var tilesLeft = float(_numberOrZero(modifier.get("tilesLeft", 0.0)))
	if tilesLeft > 0.0 and shootoutsLeft > 0:
		text += " — %d tiles / %d Shootout%s left" % [int(ceil(tilesLeft)), shootoutsLeft, "" if shootoutsLeft == 1 else "s"]
	elif tilesLeft > 0.0:
		text += " — %d tiles left" % int(ceil(tilesLeft))
	elif shootoutsLeft > 0:
		text += " — %d Shootout%s left" % [shootoutsLeft, "" if shootoutsLeft == 1 else "s"]
	var detail = str(modifier.get("detail", ""))
	if !detail.is_empty():
		text += " — %s" % _escape(detail)
	return text


func _signedAmount(amount, format: String) -> String:
	if format == "percent":
		var percent = roundi(float(amount) * 100.0)
		return "%+d%%" % percent if percent != 0 else "0%"
	var number = int(amount)
	return "%+d" % number if number != 0 else "0"


func _formatValue(value, format: String, escapeText := true) -> String:
	if value == null:
		return "—"
	match format:
		"percent":
			return "%d%%" % roundi(float(value) * 100.0)
		"text":
			var text = str(value)
			if text.is_empty():
				return "None"
			return _escape(text) if escapeText else text
		_:
			return str(int(value))


func _escape(value: String) -> String:
	return value.replace("[", "[lb]")


func _numberOrZero(value) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	return 0.0


func _showStateMessage(message: String) -> void:
	contentMargin.visible = false
	contentView.visible = false
	stateView.visible = true
	stateTabSprite.tabIcon = tabIcon
	stateMessageLabel.setRichTextLabel(message)


func _showContent() -> void:
	stateView.visible = false
	contentMargin.visible = true
	contentView.visible = true


func _clearView() -> void:
	_hideMoveTooltip()
	_clearChildren(memberButtons)
	_clearChildren(statRows)
	_clearChildren(modifierRows)
	_clearChildren(movesGrid)
	_memberButtons = {}
	_moveButtons = {}
	_statCells = {}
	_selectedMemberKey = ""
	nameText.setRichTextLabel("")
	classText.setRichTextLabel("")
	partyLevelText.setRichTextLabel("")
	hpText.setRichTextLabel("")
	rodeoNameText.setRichTextLabel("")
	rodeoDescriptionText.setRichTextLabel("")
	moveFeedbackText.setRichTextLabel("")
	_renderFormation()


## Remove every child and delete it deferred: a refresh can run inside a child's
## own signal (a Move row press), and freeing the emitting node immediately is a
## locked-object error.
func _clearChildren(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _onFormationPressed(column: int) -> void:
	if !bool(_snapshot.get("managementAllowed", false)):
		moveFeedbackText.setRichTextLabel(FORMATION_REASON_TEXT["management_unavailable"], "defense")
		return
	var provider := _resolveCharacterProvider()
	if provider == null or !provider.has_method("toggleActorAtFormationPosition"):
		moveFeedbackText.setRichTextLabel(FORMATION_REASON_TEXT["management_unavailable"], "defense")
		return
	if _selectedMemberKey.is_empty():
		return
	var result: Dictionary = provider.toggleActorAtFormationPosition(_selectedMemberKey, column)
	if !bool(result.get("success", false)):
		var reason := str(result.get("reason", ""))
		moveFeedbackText.setRichTextLabel(str(FORMATION_REASON_TEXT.get(reason, "That formation change was refused.")), "defense")
		return
	if !bool(result.get("changed", true)):
		moveFeedbackText.setRichTextLabel("", "defense")


func _onMemberPressed(memberKey: String) -> void:
	if !_membersByKey.has(memberKey):
		return
	_selectedMemberKey = memberKey
	_renderMember()
	_wireFocusNeighbours()


func _wireFocusNeighbours() -> void:
	var selected: Button = _memberButtons.get(_selectedMemberKey, null)
	if selected == null:
		return
	var firstFormation := _formationSlotButtons[0]
	selected.focus_neighbor_right = selected.get_path_to(firstFormation)
	selected.focus_neighbor_bottom = selected.get_path_to(statsScroll)
	for index in FORMATION_SIZE:
		var button: Button = _formationSlotButtons[index]
		var previous: Button = _formationSlotButtons[(index + FORMATION_SIZE - 1) % FORMATION_SIZE]
		var following: Button = _formationSlotButtons[(index + 1) % FORMATION_SIZE]
		if index == 0:
			button.focus_neighbor_left = button.get_path_to(selected)
		else:
			button.focus_neighbor_left = button.get_path_to(previous)
		button.focus_neighbor_right = button.get_path_to(following)
		button.focus_neighbor_top = button.get_path_to(selected)
		button.focus_neighbor_bottom = button.get_path_to(_firstMoveFocusTarget())
	statsScroll.focus_neighbor_left = statsScroll.get_path_to(selected)
	statsScroll.focus_neighbor_right = statsScroll.get_path_to(detailScroll)
	detailScroll.focus_neighbor_left = detailScroll.get_path_to(statsScroll)
	for moveButton in _moveButtons.values():
		if moveButton is Button:
			moveButton.focus_neighbor_top = moveButton.get_path_to(formationButtons.get_node("Position1"))
			moveButton.focus_neighbor_bottom = moveButton.get_path_to(detailScroll)


func _firstMoveFocusTarget() -> Control:
	for moveName in _moveButtons:
		var button = _moveButtons[moveName]
		if button is Button and !button.disabled:
			return button
	return detailScroll


func _captureViewState() -> void:
	_pendingStatsScroll = int(statsScroll.scroll_vertical)
	_pendingDetailScroll = int(detailScroll.scroll_vertical)
	_focusWasInside = _focusIsInsideTab()
	_focusRegion = ""
	_focusFormationIndex = -1
	_focusMoveName = ""
	if !_focusWasInside:
		return
	var focusOwner := get_viewport().gui_get_focus_owner()
	if focusOwner == null:
		return
	for memberKey in _memberButtons:
		if _memberButtons[memberKey] == focusOwner or _memberButtons[memberKey].is_ancestor_of(focusOwner):
			_focusRegion = "member"
			return
	for index in _formationSlotButtons.size():
		if _formationSlotButtons[index] == focusOwner or _formationSlotButtons[index].is_ancestor_of(focusOwner):
			_focusRegion = "formation"
			_focusFormationIndex = index
			return
	if movesGrid == focusOwner or movesGrid.is_ancestor_of(focusOwner):
		_focusRegion = "moves"
		for moveName in _moveButtons:
			if _moveButtons[moveName] == focusOwner:
				_focusMoveName = str(moveName)
				break
		return
	if focusOwner == statsScroll or statsScroll.is_ancestor_of(focusOwner):
		_focusRegion = "stats"
	elif focusOwner == detailScroll or detailScroll.is_ancestor_of(focusOwner):
		_focusRegion = "detail"


func _restoreViewState() -> void:
	statsScroll.scroll_vertical = _pendingStatsScroll
	detailScroll.scroll_vertical = _pendingDetailScroll
	call_deferred("_applyPendingViewState")


func _applyPendingViewState() -> void:
	statsScroll.scroll_vertical = _pendingStatsScroll
	detailScroll.scroll_vertical = _pendingDetailScroll
	if !_focusWasInside or !active or !is_visible_in_tree():
		_focusWasInside = false
		return
	match _focusRegion:
		"member":
			var selected: Button = _memberButtons.get(_selectedMemberKey, null)
			if selected != null:
				selected.grab_focus()
				_focusWasInside = false
				return
		"formation":
			if _focusFormationIndex >= 0 and _focusFormationIndex < _formationSlotButtons.size():
				var formationButton := _formationSlotButtons[_focusFormationIndex]
				if !formationButton.disabled:
					formationButton.grab_focus()
					_focusWasInside = false
					return
			var fallback := getFocusTarget()
			if fallback != null:
				fallback.grab_focus()
			_focusWasInside = false
			return
		"moves":
			var moveButton = _moveButtons.get(_focusMoveName, null)
			if moveButton is Button and !moveButton.disabled:
				moveButton.grab_focus()
				_focusWasInside = false
				return
			var firstMove := _firstMoveFocusTarget()
			if firstMove != null:
				firstMove.grab_focus()
				_focusWasInside = false
				return
		"stats":
			statsScroll.grab_focus()
			_focusWasInside = false
			return
		"detail":
			detailScroll.grab_focus()
			_focusWasInside = false
			return
	var target := getFocusTarget()
	if target != null:
		target.grab_focus()
	_focusWasInside = false


func _focusIsInsideTab() -> bool:
	if !is_inside_tree():
		return false
	var focusOwner := get_viewport().gui_get_focus_owner()
	return focusOwner != null and is_ancestor_of(focusOwner)
