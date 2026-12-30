extends Control

## Top-left Supply HUD: vertical Prog/Fettle/Kilter rows, Camp button with icon
## count, wagon tier, shared Tooltip scene help, and 1-second consumed feedback.
## Design source: Docs/Supply Feature.md §10.1.

const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const CampScreenScene = preload("res://UI/Supplies/CampScreen.tscn")

const FEEDBACK_DURATION := 1.0
const VISIBLE_SCENE_KEYS := ["overworld", "location", "pregenerated_location", "wfc_location"]
const CAMP_REASON_TEXT := {
	"off_trail": "Off Trail",
	"overworld": "Wrong scene",
	"location_required": "Wrong scene",
	"shootout": "Shootout",
	"transitioning": "Transition active",
	"modal": "Modal active",
	"active_meal": "Active meal",
	"no_camp": "No Camp",
	"camp_in_progress": "Camping already in progress",
	"party_unavailable": "Party unavailable",
}
const TRACK_HELP := {
	"prog": "Cheap/Medium Chuck auto-supply. If empty on a successful 20-tile roll, every recruited member gains 2 x injuryRate injury (effective MxHP floor 1).",
	"fettle": "Cheap/Medium Drinks, Cigarettes and Girlies. If empty, no automatic penalty; no Leisure supplies remain to activate.",
	"kilter": "Carried Parts prevent wagon damage. If empty on a successful Event roll, wagon damage increases by 1 (max Busted).",
}

var suppliesProvider: Node = null
var partyProvider: Node = null
var locationsProvider: Node = null
var sceneManagerProvider: Node = null
var campScreen: Control = null
var activeFeedback: Array = []
var _connectedSupplies: Node = null
var _refreshAccumulator := 0.0
var _tooltipOwner: Control = null
var _campTooltipText := ""
var _wagonTooltipText := ""
var _lastSceneContext := ""

@onready var progButton: Button = $HudContent/TrackList/ProgRow/ProgButton
@onready var progFeedbackHost: Control = $HudContent/TrackList/ProgRow/ProgFeedbackHost
@onready var fettleButton: Button = $HudContent/TrackList/FettleRow/FettleButton
@onready var fettleFeedbackHost: Control = $HudContent/TrackList/FettleRow/FettleFeedbackHost
@onready var kilterButton: Button = $HudContent/TrackList/KilterRow/KilterButton
@onready var kilterFeedbackHost: Control = $HudContent/TrackList/KilterRow/KilterFeedbackHost
@onready var campButton: Button = $HudContent/ActionRow/CampButton
@onready var campQuantityButton: Button = $HudContent/ActionRow/CampQuantityButton
@onready var wagonTierButton: Button = $HudContent/ActionRow/WagonTierButton
@onready var tooltip = $Tooltip/Tooltip


func _ready() -> void:
	progButton.icon = _hud_icon("prog")
	fettleButton.icon = _hud_icon("fettle")
	kilterButton.icon = _hud_icon("kilter")
	progButton.tooltip_text = ""
	fettleButton.tooltip_text = ""
	kilterButton.tooltip_text = ""
	campButton.tooltip_text = ""
	campQuantityButton.tooltip_text = ""
	wagonTierButton.tooltip_text = ""
	_attach_tooltip(progButton, "Prog", str(TRACK_HELP["prog"]))
	_attach_tooltip(fettleButton, "Fettle", str(TRACK_HELP["fettle"]))
	_attach_tooltip(kilterButton, "Kilter", str(TRACK_HELP["kilter"]))
	_attach_tooltip(campButton, "Camp", "")
	_attach_tooltip(campQuantityButton, "Camps", "")
	_attach_tooltip(wagonTierButton, "Wagon", "")
	campButton.pressed.connect(_on_camp_pressed)
	_connect_supplies()
	refresh()
	set_process(true)


func _process(delta: float) -> void:
	_refreshAccumulator += delta
	if _refreshAccumulator >= 0.2:
		_refreshAccumulator = 0.0
		refresh()


func _hud_icon(track: String) -> Texture2D:
	var path := str(SupplyBalanceScript.HUD_ICON_PATHS.get(track, ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return null


func _resolve_supplies() -> Node:
	if suppliesProvider != null and is_instance_valid(suppliesProvider):
		return suppliesProvider
	return _root_or_null("Supplies")


func _resolve_party() -> Node:
	if partyProvider != null and is_instance_valid(partyProvider):
		return partyProvider
	return _root_or_null("Party")


func _resolve_locations() -> Node:
	if locationsProvider != null and is_instance_valid(locationsProvider):
		return locationsProvider
	return _root_or_null("Locations")


func _resolve_scene_manager() -> Node:
	if sceneManagerProvider != null and is_instance_valid(sceneManagerProvider):
		return sceneManagerProvider
	return _root_or_null("SceneManager")


func _root_or_null(nodeName: String) -> Node:
	if !is_inside_tree() or get_tree().root == null:
		return null
	return get_tree().root.get_node_or_null(nodeName)


func _attach_tooltip(control: Control, title: String, text: String) -> void:
	control.set_meta("supply_tooltip_title", title)
	control.set_meta("supply_tooltip_text", text)
	control.mouse_entered.connect(_show_tooltip.bind(control))
	control.mouse_exited.connect(_hide_tooltip)
	control.focus_entered.connect(_show_tooltip.bind(control))
	control.focus_exited.connect(_hide_tooltip)


func _set_tooltip(control: Control, title: String, text: String) -> void:
	control.set_meta("supply_tooltip_title", title)
	control.set_meta("supply_tooltip_text", text)
	if _tooltipOwner == control and tooltip != null and tooltip.showing:
		tooltip.updateTooltip(title, text)


func _show_tooltip(control: Control) -> void:
	if tooltip == null or !visible:
		return
	_tooltipOwner = control
	tooltip.updateTooltip(str(control.get_meta("supply_tooltip_title", "")), str(control.get_meta("supply_tooltip_text", "")))
	tooltip.showTooltip()


func _hide_tooltip() -> void:
	_tooltipOwner = null
	if tooltip != null:
		tooltip.hideTooltip()


func _connect_supplies() -> void:
	var supplies := _resolve_supplies()
	if supplies == _connectedSupplies:
		return
	if _connectedSupplies != null and is_instance_valid(_connectedSupplies):
		if _connectedSupplies.has_signal("supplyConsumed") and _connectedSupplies.supplyConsumed.is_connected(_on_supply_consumed):
			_connectedSupplies.supplyConsumed.disconnect(_on_supply_consumed)
		if _connectedSupplies.has_signal("supplyChanged") and _connectedSupplies.supplyChanged.is_connected(_on_supply_changed):
			_connectedSupplies.supplyChanged.disconnect(_on_supply_changed)
		if _connectedSupplies.has_signal("wagonChanged") and _connectedSupplies.wagonChanged.is_connected(_on_wagon_changed):
			_connectedSupplies.wagonChanged.disconnect(_on_wagon_changed)
	_connectedSupplies = supplies
	if _connectedSupplies != null:
		if _connectedSupplies.has_signal("supplyConsumed") and !_connectedSupplies.supplyConsumed.is_connected(_on_supply_consumed):
			_connectedSupplies.supplyConsumed.connect(_on_supply_consumed)
		if _connectedSupplies.has_signal("supplyChanged") and !_connectedSupplies.supplyChanged.is_connected(_on_supply_changed):
			_connectedSupplies.supplyChanged.connect(_on_supply_changed)
		if _connectedSupplies.has_signal("wagonChanged") and !_connectedSupplies.wagonChanged.is_connected(_on_wagon_changed):
			_connectedSupplies.wagonChanged.connect(_on_wagon_changed)


func _should_show() -> bool:
	var locations := _resolve_locations()
	if locations == null:
		return false
	var on_trail := bool(locations.isOnTrail()) if locations.has_method("isOnTrail") else bool(locations.get("onTrail"))
	if !on_trail:
		return false
	var manager := _resolve_scene_manager()
	if manager == null:
		return true
	if bool(manager.get("transitioning")):
		return false
	var key := str(manager.get("currentSceneKey"))
	return VISIBLE_SCENE_KEYS.has(key)


func refresh() -> void:
	_connect_supplies()
	var manager := _resolve_scene_manager()
	var sceneContext := "" if manager == null else "%s|%s" % [str(manager.get("currentSceneKey")), str(manager.get("transitioning"))]
	var sceneChanged := _lastSceneContext != "" and _lastSceneContext != sceneContext
	var show_hud := _should_show()
	if !show_hud or sceneChanged:
		_force_close_active_camp_screen()
	_lastSceneContext = sceneContext
	visible = show_hud
	if !show_hud:
		_hide_tooltip()
		return
	var supplies := _resolve_supplies()
	if supplies == null or !supplies.has_method("getHudSnapshot"):
		return
	var snapshot: Dictionary = supplies.getHudSnapshot()
	progButton.text = str(int(snapshot.get("prog", 0)))
	fettleButton.text = str(int(snapshot.get("fettle", 0)))
	kilterButton.text = str(int(snapshot.get("kilter", 0)))
	var camp_quantity := int(snapshot.get("campQuantity", snapshot.get("campsRemaining", 0)))
	campQuantityButton.text = str(camp_quantity)
	_set_tooltip(campQuantityButton, "Camps", "Carried Camps: %d. Each Camp allows one camping meal." % camp_quantity)
	var wagon_state := str(snapshot.get("wagonState", "Undamaged"))
	var wagon_effects: Dictionary = snapshot.get("wagonEffects", {}) if snapshot.get("wagonEffects", {}) is Dictionary else {}
	wagonTierButton.text = wagon_state
	var base_mod := int(wagon_effects.get("baseStatModifier", 0))
	var style_sand_mod := int(wagon_effects.get("styleSandModifier", 0))
	var speed_percent := int(wagon_effects.get("speedPercent", 0))
	_wagonTooltipText = "%s — base stats %+d, Style/Sand %+d, speed %d%%. %s" % [
		wagon_state, base_mod, style_sand_mod, speed_percent,
		"No penalties." if base_mod == 0 and style_sand_mod == 0 and speed_percent == 0 else "Tools repair one damaged level (one Tool per level) while On Trail.",
	]
	_set_tooltip(wagonTierButton, "Wagon", _wagonTooltipText)
	var availability: Dictionary = snapshot.get("campAvailability", {}) if snapshot.get("campAvailability", {}) is Dictionary else {}
	var can_camp := bool(availability.get("ok", availability.get("success", false)))
	campButton.disabled = !can_camp
	if can_camp:
		_campTooltipText = "Consumes one Camp immediately and opens the cooking screen. Carried Camps: %d." % camp_quantity
	else:
		var code := str(availability.get("reason", availability.get("code", "")))
		_campTooltipText = str(CAMP_REASON_TEXT.get(code, "Camping unavailable"))
	_set_tooltip(campButton, "Camp", _campTooltipText)


func _force_close_active_camp_screen() -> void:
	if campScreen != null and is_instance_valid(campScreen) and campScreen.has_method("isFlowActive") and campScreen.isFlowActive():
		if campScreen.has_method("forceCloseFlow"):
			campScreen.forceCloseFlow()


func _on_supply_changed(_snapshot) -> void:
	refresh()


func _on_wagon_changed(_level: int) -> void:
	refresh()


func _on_camp_pressed() -> void:
	var supplies := _resolve_supplies()
	if supplies == null or !supplies.has_method("startCamp"):
		_campTooltipText = str(CAMP_REASON_TEXT.get("party_unavailable", "Camping unavailable"))
		_set_tooltip(campButton, "Camp", _campTooltipText)
		return
	var availability: Dictionary = supplies.getCampAvailability() if supplies.has_method("getCampAvailability") else { "ok": true }
	if !bool(availability.get("ok", false)):
		var reason := str(availability.get("reason", availability.get("code", "no_camp")))
		_campTooltipText = str(CAMP_REASON_TEXT.get(reason, "Camping unavailable"))
		_set_tooltip(campButton, "Camp", _campTooltipText)
		refresh()
		return
	var result: Dictionary = supplies.startCamp()
	if !bool(result.get("ok", result.get("success", false))):
		var code := str(result.get("code", result.get("reason", "no_camp")))
		_campTooltipText = str(CAMP_REASON_TEXT.get(code, "Camping unavailable"))
		_set_tooltip(campButton, "Camp", _campTooltipText)
		refresh()
		return
	if campScreen == null or !is_instance_valid(campScreen):
		campScreen = CampScreenScene.instantiate()
		campScreen.standaloneBarVisible = false
		campScreen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(campScreen)
	campScreen.visible = true
	campScreen.openAfterCampStarted(supplies, _resolve_party())
	refresh()


func _on_supply_consumed(entries) -> void:
	if !(entries is Array):
		return
	for entryValue in entries:
		if !(entryValue is Dictionary):
			continue
		_spawn_consumption_feedback(entryValue)


func _spawn_consumption_feedback(entry: Dictionary) -> void:
	var definitionId := str(entry.get("definitionId", ""))
	var quantity := int(entry.get("quantity", 0))
	if definitionId == "" or quantity <= 0:
		return
	var catalog = ItemCatalogScript.new()
	var definition: Dictionary = catalog.getDefinition(definitionId)
	if definition.is_empty():
		return
	var track := str(definition.get("supplyTrack", "none"))
	var host: Control = _feedback_host_for_track(track)
	if host == null:
		return
	var feedback := HBoxContainer.new()
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feedback.set_meta("definitionId", definitionId)
	feedback.set_meta("quantity", quantity)
	var spritePath := str(definition.get("sprite", ""))
	if spritePath != "" and ResourceLoader.exists(spritePath):
		var icon := TextureRect.new()
		icon.texture = load(spritePath)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(16, 16)
		feedback.add_child(icon)
	var label := Label.new()
	label.text = "-%d" % quantity
	feedback.add_child(label)
	host.add_child(feedback)
	activeFeedback.append(feedback)
	feedback.position = Vector2(0, 2)
	var startY := feedback.position.y
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(feedback, "position:y", startY - 10.0, FEEDBACK_DURATION)
	tween.tween_property(feedback, "modulate:a", 0.0, FEEDBACK_DURATION)
	var timer := get_tree().create_timer(FEEDBACK_DURATION)
	timer.timeout.connect(_expire_feedback.bind(feedback))


func _feedback_host_for_track(track: String) -> Control:
	match track:
		"prog":
			return progFeedbackHost
		"fettle":
			return fettleFeedbackHost
		"kilter":
			return kilterFeedbackHost
	return null


func _expire_feedback(feedback: Control) -> void:
	activeFeedback.erase(feedback)
	if is_instance_valid(feedback):
		feedback.queue_free()
