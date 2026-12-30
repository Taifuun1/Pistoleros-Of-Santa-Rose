extends Control

## Camp button and freeform camping/meal screen. Pressing Camp consumes one Camp
## immediately (no cancel/refund); Cook then consumes exact selected Chuck
## stacks and commits the capped party meal once.
## Design source: Docs/Supply Feature.md §§5, 7.6, 10.2.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")

const MEAL_STAT_ORDER := [
	"mxHp", "sixShootin", "highTailin", "taffyin", "style", "sand",
	"resistances.bleed", "resistances.poison",
]
const MEAL_STAT_LABELS := {
	"mxHp": "MxHP",
	"sixShootin": "Six Shootin'",
	"highTailin": "High Tailin'",
	"taffyin": "Taffyin'",
	"style": "Style",
	"sand": "Sand",
	"resistances.bleed": "Bleed resistance",
	"resistances.poison": "Poison resistance",
}
const REASON_TEXT := {
	"off_trail": "Camping is only available On Trail.",
	"overworld": "Camping is available On Trail in the Overworld or a Location.",
	"location_required": "Camping is unavailable here.",
	"shootout": "Camping is unavailable during a Shootout.",
	"transitioning": "Wait for the scene transition to finish.",
	"modal": "Another event is open.",
	"active_meal": "A meal is already active.",
	"no_camp": "No Camp",
	"camp_in_progress": "Camping is already in progress.",
	"camp_not_open": "Press Camp first.",
	"party_unavailable": "Party data is unavailable.",
	"not_ingredient": "Only Chuck ingredients can be cooked.",
	"insufficient_quantity": "Not enough of that ingredient is carried.",
	"invalid_quantity": "Select a valid ingredient quantity.",
	"unknown_item": "That ingredient is unavailable.",
	"definition_mismatch": "That ingredient changed before cooking.",
	"invalid_selection": "Select valid ingredients.",
	"consume_failed": "Those ingredients could no longer be consumed.",
	"invalid_state": "The meal could not be cooked.",
}

var suppliesProvider: Node = null
var inventoryProvider: Node = null
var standaloneBarVisible := true
var _selection: Dictionary = {}
var _ingredient_meta: Dictionary = {}
var _quantityLabels: Dictionary = {}
var _rowNodes: Array = []
var _flowActive := false
var _cooking := false

@onready var campButton: Button = $CampBar/CampButton
@onready var feedbackLabel: RichTextLabel = $CampBar/FeedbackLabel
@onready var campPanel: PanelContainer = $CampPanel
@onready var targetLabel: RichTextLabel = $CampPanel/CampMargin/CampLayout/TargetLabel
@onready var ingredientsScroll: ScrollContainer = $CampPanel/CampMargin/CampLayout/IngredientsScroll
@onready var ingredientsList: VBoxContainer = $CampPanel/CampMargin/CampLayout/IngredientsScroll/IngredientsList
@onready var uncappedLabel: RichTextLabel = $CampPanel/CampMargin/CampLayout/UncappedLabel
@onready var capsLabel: RichTextLabel = $CampPanel/CampMargin/CampLayout/CapsLabel
@onready var effectsLabel: RichTextLabel = $CampPanel/CampMargin/CampLayout/EffectsLabel
@onready var durationLabel: RichTextLabel = $CampPanel/CampMargin/CampLayout/DurationLabel
@onready var reasonsLabel: RichTextLabel = $CampPanel/CampMargin/CampLayout/ReasonsLabel
@onready var cookButton: Button = $CampPanel/CampMargin/CampLayout/Actions/CookButton
@onready var closeButton: Button = $CampPanel/CampMargin/CampLayout/Actions/CloseButton
@onready var tooltip = $Tooltip/Tooltip
var _campTooltipText := ""


func _ready() -> void:
	$CampBar.visible = standaloneBarVisible
	campButton.tooltip_text = ""
	campButton.pressed.connect(_onCampPressed)
	cookButton.pressed.connect(_onCookPressed)
	closeButton.pressed.connect(_onClosePressed)
	campButton.mouse_entered.connect(_show_camp_tooltip)
	campButton.mouse_exited.connect(_hide_camp_tooltip)
	campButton.focus_entered.connect(_show_camp_tooltip)
	campButton.focus_exited.connect(_hide_camp_tooltip)
	campPanel.visible = false
	closeButton.visible = false
	_refresh_availability()


func _show_camp_tooltip() -> void:
	if tooltip == null or _campTooltipText.is_empty():
		return
	tooltip.updateTooltip("Camp", _campTooltipText)
	tooltip.showTooltip()


func _hide_camp_tooltip() -> void:
	if tooltip != null:
		tooltip.hideTooltip()


## Used by the Supply HUD after it already consumed the Camp via startCamp();
## opens the same cooking flow without consuming a second Camp.
func openAfterCampStarted(suppliesNode: Node, inventoryNode: Node = null) -> void:
	suppliesProvider = suppliesNode
	if inventoryNode != null:
		inventoryProvider = inventoryNode
	$CampBar.visible = standaloneBarVisible
	_enterCampFlow()


func isFlowActive() -> bool:
	return _flowActive


func _exit_tree() -> void:
	if _flowActive:
		var supplies := _resolve_supplies()
		if supplies != null and supplies.has_method("closeCampScreen"):
			supplies.closeCampScreen()
		_flowActive = false


## Clears the transient cooking flow when the camping context is left without
## returning any Camp; the consumed Camp remains spent.
func forceCloseFlow() -> void:
	if !_flowActive:
		return
	var supplies := _resolve_supplies()
	if supplies != null and supplies.has_method("closeCampScreen"):
		supplies.closeCampScreen()
	_flowActive = false
	_cooking = false
	_selection.clear()
	_ingredient_meta.clear()
	campPanel.visible = false
	closeButton.visible = false
	cookButton.disabled = false
	_hide_camp_tooltip()
	if is_node_ready():
		_refresh_availability()


func _resolve_supplies() -> Node:
	if suppliesProvider != null and is_instance_valid(suppliesProvider):
		return suppliesProvider
	if is_inside_tree():
		return get_tree().root.get_node_or_null("Supplies")
	return null


func _resolve_inventory() -> Node:
	if inventoryProvider != null and is_instance_valid(inventoryProvider):
		return inventoryProvider
	if is_inside_tree():
		return get_tree().root.get_node_or_null("Party")
	return null


func _refresh_availability() -> void:
	if _flowActive:
		campButton.disabled = true
		return
	var supplies := _resolve_supplies()
	if supplies == null or !supplies.has_method("getCampAvailability"):
		campButton.disabled = false
		feedbackLabel.text = ""
		return
	var availability: Dictionary = supplies.getCampAvailability()
	campButton.disabled = !bool(availability.get("ok", false))
	if !bool(availability.get("ok", false)):
		var code := str(availability.get("reason", availability.get("code", "")))
		var message := _reason_text(code)
		feedbackLabel.text = message
		_campTooltipText = message
	else:
		feedbackLabel.text = ""
		_campTooltipText = "Cook a freeform meal (Camps remaining: %d)" % int(availability.get("campsRemaining", 0))


func _reason_text(code: String) -> String:
	return str(REASON_TEXT.get(code, "Camping is unavailable right now."))


func _onCampPressed() -> void:
	if _flowActive or _cooking:
		return
	var supplies := _resolve_supplies()
	if supplies == null or !supplies.has_method("startCamp"):
		feedbackLabel.text = _reason_text("party_unavailable")
		return
	var result: Dictionary = supplies.startCamp()
	if !bool(result.get("ok", result.get("success", false))):
		var code := str(result.get("code", result.get("reason", "invalid_state")))
		feedbackLabel.text = _reason_text(code)
		_campTooltipText = feedbackLabel.text
		return
	_enterCampFlow()


func _enterCampFlow() -> void:
	_flowActive = true
	_cooking = false
	_selection.clear()
	_ingredient_meta.clear()
	campButton.disabled = true
	campPanel.visible = true
	cookButton.disabled = false
	closeButton.visible = false
	feedbackLabel.text = ""
	reasonsLabel.text = ""
	_rebuildIngredients()
	_refreshPreview()


func _onCookPressed() -> void:
	if !_flowActive or _cooking:
		return
	var supplies := _resolve_supplies()
	if supplies == null or !supplies.has_method("cookMeal"):
		reasonsLabel.text = _reason_text("party_unavailable")
		return
	_cooking = true
	var result: Dictionary = supplies.cookMeal(getSelection())
	_cooking = false
	if !bool(result.get("ok", result.get("success", false))):
		var code := str(result.get("code", result.get("reason", "invalid_state")))
		reasonsLabel.text = _reason_text(code)
		return
	_flowActive = false
	cookButton.disabled = true
	closeButton.visible = true
	reasonsLabel.text = ""
	effectsLabel.text = "Meal cooked: %s" % _format_effects(result.get("effects", {}))
	durationLabel.text = "Duration: %d Overworld tiles or %d completed Shootouts (whichever expires first)." % [
		int((result.get("duration", {}) as Dictionary).get("tiles", 100)),
		int((result.get("duration", {}) as Dictionary).get("shootouts", 4)),
	]
	closeButton.grab_focus()


func _onClosePressed() -> void:
	var supplies := _resolve_supplies()
	if _flowActive and supplies != null and supplies.has_method("closeCampScreen"):
		supplies.closeCampScreen()
	_flowActive = false
	_cooking = false
	_selection.clear()
	_ingredient_meta.clear()
	campPanel.visible = false
	closeButton.visible = false
	cookButton.disabled = false
	feedbackLabel.text = ""
	_refresh_availability()


func getSelection() -> Array:
	var selection := []
	for instanceIdValue in _ingredient_meta:
		var instanceId := str(instanceIdValue)
		var quantity := int(_selection.get(instanceId, 0))
		if quantity <= 0:
			continue
		var meta: Dictionary = _ingredient_meta[instanceIdValue]
		selection.append({
			"instanceId": instanceId,
			"definitionId": str(meta.get("definitionId", "")),
			"quantity": quantity,
		})
	return selection


func _rebuildIngredients() -> void:
	for row in _rowNodes:
		if is_instance_valid(row):
			row.queue_free()
	_rowNodes.clear()
	_quantityLabels.clear()
	_ingredient_meta.clear()
	_selection.clear()
	var inventory := _resolve_inventory()
	if inventory == null or !inventory.has_method("getInventorySnapshot"):
		return
	var snapshot: Dictionary = inventory.getInventorySnapshot()
	var catalog = ItemCatalogScript.new()
	for itemValue in snapshot.get("items", []):
		if !(itemValue is Dictionary):
			continue
		var item: Dictionary = itemValue
		if str(item.get("itemType", "")) != "supply":
			continue
		var definition: Dictionary = catalog.getDefinition(str(item.get("definitionId", "")))
		if str(definition.get("supplyKind", "")) != "chuck":
			continue
		var quantity := int(item.get("quantity", 0))
		if quantity <= 0:
			continue
		var instanceId := str(item.get("instanceId", ""))
		var row := HBoxContainer.new()
		var nameLabel := Label.new()
		nameLabel.text = "%s x%d" % [str(definition.get("name", item.get("name", "Ingredient"))), quantity]
		nameLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nameLabel)
		var minusButton := Button.new()
		minusButton.text = "-"
		minusButton.custom_minimum_size = Vector2(24, 24)
		minusButton.pressed.connect(_adjustSelection.bind(instanceId, str(item.get("definitionId", "")), -1))
		row.add_child(minusButton)
		var quantityLabel := Label.new()
		quantityLabel.text = "0"
		quantityLabel.custom_minimum_size = Vector2(20, 0)
		quantityLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(quantityLabel)
		var plusButton := Button.new()
		plusButton.text = "+"
		plusButton.custom_minimum_size = Vector2(24, 24)
		plusButton.pressed.connect(_adjustSelection.bind(instanceId, str(item.get("definitionId", "")), 1))
		row.add_child(plusButton)
		ingredientsList.add_child(row)
		_rowNodes.append(row)
		_quantityLabels[instanceId] = quantityLabel
		_ingredient_meta[instanceId] = {
			"definitionId": str(item.get("definitionId", "")),
			"maxQuantity": quantity,
		}
		_selection[instanceId] = 0


func _adjustSelection(instanceId: String, definitionId: String, delta: int) -> void:
	if !_flowActive or !_ingredient_meta.has(instanceId):
		return
	var meta: Dictionary = _ingredient_meta[instanceId]
	if str(meta.get("definitionId", "")) != definitionId:
		return
	var next := clampi(int(_selection.get(instanceId, 0)) + delta, 0, int(meta.get("maxQuantity", 0)))
	_selection[instanceId] = next
	if _quantityLabels.has(instanceId):
		(_quantityLabels[instanceId] as Label).text = str(next)
	_refreshPreview()


func _refreshPreview() -> void:
	var supplies := _resolve_supplies()
	if supplies == null or !supplies.has_method("previewMeal"):
		uncappedLabel.text = ""
		capsLabel.text = ""
		effectsLabel.text = ""
		durationLabel.text = ""
		reasonsLabel.text = _reason_text("party_unavailable")
		return
	var preview: Dictionary = supplies.previewMeal(getSelection())
	if !bool(preview.get("ok", false)):
		var code := str(preview.get("reason", "invalid_selection"))
		reasonsLabel.text = _reason_text(code)
		uncappedLabel.text = ""
		capsLabel.text = ""
		effectsLabel.text = ""
		durationLabel.text = _format_duration(preview)
		return
	reasonsLabel.text = ""
	var level := int(preview.get("partyLevel", 1))
	var memberKeys: Array = preview.get("targetMemberKeys", [])
	targetLabel.text = "Affects all recruited members (%d)." % memberKeys.size()
	uncappedLabel.text = "Uncapped: %s" % _format_totals(preview.get("ingredientTotals", {}), false)
	capsLabel.text = "Caps (party level %d): %s" % [level, _format_caps(preview.get("caps", {}))]
	effectsLabel.text = "Meal: %s" % _format_effects(preview.get("effects", {}))
	durationLabel.text = _format_duration(preview)


func _format_duration(preview: Dictionary) -> String:
	var duration: Dictionary = preview.get("duration", {}) if preview.get("duration", {}) is Dictionary else {}
	return "Duration: %d Overworld tiles or %d completed Shootouts (whichever expires first)." % [
		int(duration.get("tiles", 100)),
		int(duration.get("shootouts", 4)),
	]


func _format_totals(values: Dictionary, percentNormalized: bool) -> String:
	var parts := []
	for statKey in MEAL_STAT_ORDER:
		var amount = values.get(statKey, 0)
		if statKey.begins_with("resistances."):
			var percent := roundi(float(amount) * (100.0 if percentNormalized else 1.0))
			if percent != 0:
				parts.append("%s +%d%%" % [str(MEAL_STAT_LABELS.get(statKey, statKey)), percent])
		else:
			var number := int(amount)
			if number != 0:
				parts.append("%s +%d" % [str(MEAL_STAT_LABELS.get(statKey, statKey)), number])
	if parts.is_empty():
		return "none"
	return ", ".join(parts)


func _format_caps(caps: Dictionary) -> String:
	var parts := []
	for statKey in MEAL_STAT_ORDER:
		if statKey.begins_with("resistances."):
			parts.append("%s %d%%" % [str(MEAL_STAT_LABELS.get(statKey, statKey)), int(caps.get(statKey, 0))])
		else:
			parts.append("%s %d" % [str(MEAL_STAT_LABELS.get(statKey, statKey)), int(caps.get(statKey, 0))])
	return ", ".join(parts)


func _format_effects(effectsValue) -> String:
	if !(effectsValue is Dictionary):
		return "none"
	var effects: Dictionary = effectsValue
	var parts := []
	for statKey in MEAL_STAT_ORDER:
		var amount = effects.get(statKey, 0)
		if statKey.begins_with("resistances."):
			var percent := roundi(float(amount) * 100.0)
			if percent != 0:
				parts.append("%s +%d%%" % [str(MEAL_STAT_LABELS.get(statKey, statKey)), percent])
		else:
			var number := int(amount)
			if number != 0:
				parts.append("%s +%d" % [str(MEAL_STAT_LABELS.get(statKey, statKey)), number])
	if parts.is_empty():
		return "none"
	return ", ".join(parts)
