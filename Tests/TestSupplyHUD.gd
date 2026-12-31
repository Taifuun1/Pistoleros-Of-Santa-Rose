extends Node

## Scene-run Phase 5 HUD validation: top-left layout at 640x360, derived totals,
## visible contexts, focus/mouse zero-penalty help, wagon tier, Camp button flow,
## disabled reasons, scr olling, and 1-second consumed feedback.
## Run as TestSupplyHUD.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const SupplyHudScene = preload("res://UI/Supplies/SupplyHud.tscn")
const UiTestDriver = preload("res://Tests/Support/UiTestDriver.gd")


class FakeSceneManager:
	extends Node
	var currentSceneKey := "overworld"
	var transitioning := false


var failures := 0
var fake_scene_manager = null


func _ready() -> void:
	await get_tree().process_frame
	fake_scene_manager = FakeSceneManager.new()
	fake_scene_manager.name = "SceneManager"
	get_tree().root.add_child(fake_scene_manager)
	await _run()
	_cleanup()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	_reset_context()
	var catalog = ItemCatalogScript.new()
	Party.addItems([
		catalog.makeStackable("apple", 3),
		catalog.makeStackable("bread", 2),
		catalog.makeStackable("carrot", 1),
		catalog.makeStackable("corn", 1),
		catalog.makeStackable("salt", 1),
		catalog.makeStackable("barley", 1),
		catalog.makeStackable("whiskey", 4),
		catalog.makeStackable("wagon_parts", 2),
		catalog.makeStackable("wagon_tools", 1),
		catalog.makeStackable("camp", 3),
	])
	_set_wagon_level(1)
	var hud = SupplyHudScene.instantiate()
	hud.suppliesProvider = Supplies
	hud.partyProvider = Party
	hud.locationsProvider = Locations
	hud.sceneManagerProvider = fake_scene_manager
	add_child(hud)
	await get_tree().process_frame
	hud.refresh()

	print("--- Derived totals, theme, vertical layout and top-left HUD content ---")
	_check(hud.visible, "HUD is visible On Trail in the Overworld")
	_check(hud.theme != null and hud.theme.resource_path == "res://Assets/UI/UI.tres", "HUD uses the project UI theme")
	_check(hud.progButton.text == "9" and hud.fettleButton.text == "4" and hud.kilterButton.text == "2", "HUD shows derived Prog 9, Fettle 4 and Kilter 2 from Party inventory, got %s/%s/%s" % [hud.progButton.text, hud.fettleButton.text, hud.kilterButton.text])
	var prog_row: Control = hud.get_node("HudContent/TrackList/ProgRow")
	var fettle_row: Control = hud.get_node("HudContent/TrackList/FettleRow")
	var kilter_row: Control = hud.get_node("HudContent/TrackList/KilterRow")
	_check(prog_row.position.y < fettle_row.position.y and fettle_row.position.y < kilter_row.position.y, "Prog/Fettle/Kilter supply rows are vertical, got y %s/%s/%s" % [prog_row.position.y, fettle_row.position.y, kilter_row.position.y])
	_check(prog_row.position.x == fettle_row.position.x and fettle_row.position.x == kilter_row.position.x, "vertical supply rows share the same left edge")
	_check(hud.campQuantityButton.icon != null and hud.campQuantityButton.icon.resource_path == "res://Assets/Icons/PlaceholderIcon.png" and hud.campQuantityButton.text == "3", "Camps remaining is an icon (placeholder) with its carried quantity")
	var has_camps_text := false
	for node in hud.find_children("*", "Label", true, false):
		if node is Label and str(node.text).contains("Camps:"):
			has_camps_text = true
	_check(!has_camps_text, "Camps remaining is not rendered as 'Camps: N' text")
	_check(hud.progButton.icon != null and hud.progButton.icon.resource_path == SupplyBalanceScript.HUD_ICON_PATHS.prog, "Prog icon uses the resolved production icon")
	_check(hud.fettleButton.icon.resource_path == SupplyBalanceScript.HUD_ICON_PATHS.fettle and hud.kilterButton.icon.resource_path == SupplyBalanceScript.HUD_ICON_PATHS.kilter, "Fettle and Kilter icons use production art")
	_check(hud.wagonTierButton.text == "Road-worn", "HUD shows only the defined wagon state (no 'Wagon:' prefix), got %s" % hud.wagonTierButton.text)
	_check(hud.find_child("HelpLabel", true, false) == null, "HUD has no inline flashing help text")
	_check(hud.progButton.tooltip_text == "" and hud.fettleButton.tooltip_text == "" and hud.kilterButton.tooltip_text == "" and hud.campButton.tooltip_text == "" and hud.campQuantityButton.tooltip_text == "" and hud.wagonTierButton.tooltip_text == "", "HUD never uses default Control tooltips")
	var content: Control = hud.get_node("HudContent")
	_check(content.get_combined_minimum_size().x <= 640.0 and content.get_combined_minimum_size().y <= 360.0, "HUD content fits the 640x360 viewport")
	_check(content.position.x <= 16.0 and content.position.y <= 16.0, "HUD renders at the top-left")
	_check(not hud.campButton.disabled, "Camp button is enabled when camping is available")
	var tooltip_layer: CanvasLayer = hud.get_node("Tooltip")
	var tooltip_panel = hud.get_node("Tooltip/Tooltip")
	var tooltip_title = tooltip_panel.get_node("MarginContainer/VBoxContainer/Title")
	var tooltip_text = tooltip_panel.get_node("MarginContainer/VBoxContainer/Text")
	_check(not tooltip_layer.visible, "shared Tooltip scene starts hidden")

	print("\n--- Visibility contexts ---")
	fake_scene_manager.currentSceneKey = "location"
	hud.refresh()
	_check(hud.visible, "HUD is visible On Trail in a Location")
	fake_scene_manager.currentSceneKey = "pregenerated_location"
	hud.refresh()
	_check(hud.visible, "HUD is visible On Trail in a pregenerated Location")
	fake_scene_manager.currentSceneKey = "shootout"
	hud.refresh()
	_check(!hud.visible, "HUD is hidden in a Shootout")
	fake_scene_manager.currentSceneKey = "overworld"
	fake_scene_manager.transitioning = true
	hud.refresh()
	_check(!hud.visible, "HUD is hidden during a scene transition")
	fake_scene_manager.transitioning = false
	Locations.enterTown("Lazysprings")
	hud.refresh()
	_check(!hud.visible, "HUD is hidden Off Trail/Town")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)
	_set_wagon_level(1)
	hud.refresh()
	_check(hud.visible, "HUD returns On Trail after departure")

	print("\n--- Focus/mouse zero-penalty help via shared Tooltip and disabled reasons ---")
	hud.progButton.mouse_entered.emit()
	_check(tooltip_layer.visible and tooltip_title.get_parsed_text() == "Prog" and tooltip_text.get_parsed_text().contains("2 x injuryRate") and tooltip_text.get_parsed_text().contains("floor 1"), "hovering Prog shows its zero-supply penalty in the shared Tooltip scene")
	_check(!tooltip_text.get_parsed_text().contains("High Tailin") and !tooltip_text.get_parsed_text().contains("Style"), "hover help is not a flashing stats readout")
	hud.progButton.mouse_exited.emit()
	_check(!tooltip_layer.visible, "leaving the indicator hides the shared Tooltip scene")
	hud.progButton.grab_focus()
	await get_tree().process_frame
	_check(get_viewport().gui_get_focus_owner() == hud.progButton and tooltip_layer.visible and tooltip_title.get_parsed_text() == "Prog", "Prog keyboard/controller focus exposes the same shared Tooltip")
	hud.fettleButton.grab_focus()
	await get_tree().process_frame
	_check(tooltip_title.get_parsed_text() == "Fettle" and tooltip_text.get_parsed_text().contains("no automatic penalty"), "Fettle focus Tooltip explains its zero-stock consequence")
	hud.kilterButton.grab_focus()
	await get_tree().process_frame
	_check(tooltip_title.get_parsed_text() == "Kilter" and tooltip_text.get_parsed_text().contains("Parts prevent"), "Kilter focus Tooltip explains the Parts/wagon rule")
	hud.wagonTierButton.grab_focus()
	await get_tree().process_frame
	_check(tooltip_title.get_parsed_text() == "Wagon" and tooltip_text.get_parsed_text().contains("Road-worn") and tooltip_text.get_parsed_text().contains("Tools repair") and tooltip_text.get_parsed_text().contains("-2") and tooltip_text.get_parsed_text().contains("-3"), "wagon tier Tooltip exposes penalties and Tool repair information")
	hud.campQuantityButton.grab_focus()
	await get_tree().process_frame
	_check(tooltip_title.get_parsed_text() == "Camps" and tooltip_text.get_parsed_text().contains("Carried Camps: 3"), "Camp quantity icon exposes carried Camp help through the shared Tooltip")
	_check(hud.progButton.focus_mode == Control.FOCUS_ALL and hud.fettleButton.focus_mode == Control.FOCUS_ALL and hud.kilterButton.focus_mode == Control.FOCUS_ALL and hud.campButton.focus_mode == Control.FOCUS_ALL and hud.campQuantityButton.focus_mode == Control.FOCUS_ALL and hud.wagonTierButton.focus_mode == Control.FOCUS_ALL, "every HUD control is keyboard/controller focusable")

	var camp_entries := []
	var kept := []
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == "camp":
			camp_entries.append(entry)
		else:
			kept.append(entry)
	Party.inventory = kept
	hud.refresh()
	_check(hud.campButton.disabled and hud.campButton.tooltip_text == "", "zero Camps disables Camp without a default tooltip")
	hud.campButton.mouse_entered.emit()
	_check(tooltip_layer.visible and tooltip_title.get_parsed_text() == "Camp" and tooltip_text.get_parsed_text() == "No Camp", "zero-Camp disabled reason is the design wording via the shared Tooltip, got '%s'" % tooltip_text.get_parsed_text())
	hud.campButton.mouse_exited.emit()
	Party.inventory = kept + camp_entries
	hud.refresh()
	hud.campButton.mouse_entered.emit()
	_check(!hud.campButton.disabled and tooltip_text.get_parsed_text().contains("Consumes one Camp") and tooltip_text.get_parsed_text().contains("Carried Camps: 3"), "restoring a Camp re-enables the button with shared Tooltip help")
	hud.campButton.mouse_exited.emit()

	print("\n--- 1-second consumed feedback (no extra trigger) ---")
	var trigger_id := ""
	var trigger_result := {}
	for index in range(1, 500):
		var candidate := "hud-feedback:%d" % index
		var result: Dictionary = Supplies.consumeForTrigger("prog", candidate)
		if bool(result.get("ok", false)) and bool(result.get("triggered", false)) and !(result.get("consumed", []) as Array).is_empty():
			trigger_id = candidate
			trigger_result = result
			break
	_check(not trigger_result.is_empty(), "an automatic Prog trigger consumes a carried item for feedback")
	_check(!hud.activeFeedback.is_empty(), "consumed item feedback appears immediately")
	var feedbackStartPosition := Vector2.ZERO
	var feedbackStartAlpha := 1.0
	if !hud.activeFeedback.is_empty():
		var feedback: Control = hud.activeFeedback[0]
		feedbackStartPosition = feedback.position
		feedbackStartAlpha = feedback.modulate.a
		var labelText := ""
		var hasSprite := false
		for child in feedback.get_children():
			if child is Label:
				labelText = child.text
			elif child is TextureRect and child.texture != null:
				hasSprite = true
		var consumedDefinition := str((trigger_result.get("consumed", [])[0] as Dictionary).get("definitionId", ""))
		var consumedDefinitionData: Dictionary = ItemCatalogScript.new().getDefinition(consumedDefinition)
		_check(hasSprite and feedback.get_child(0) is TextureRect and feedback.get_child(0).texture != null, "feedback uses the consumed item icon sprite")
		_check(labelText == "-%d" % int((trigger_result.get("consumed", [])[0] as Dictionary).get("quantity", 0)), "feedback shows the signed quantity without item-name text, got %s" % labelText)
		_check(!labelText.contains(str(consumedDefinitionData.get("name", "Apple"))), "feedback uses the icon instead of the item-name text")
		_check(hud.progFeedbackHost.get_child_count() >= 1, "feedback appears beside the affected Prog track")
	var settled_after_trigger: Array = Supplies.settledTriggerIds.duplicate()
	var inventory_after_trigger: Array = Party.inventory.duplicate(true)
	await get_tree().create_timer(0.35).timeout
	_check(!hud.activeFeedback.is_empty(), "feedback remains active midway through its one-second duration")
	if !hud.activeFeedback.is_empty():
		var mid: Control = hud.activeFeedback[0]
		_check(mid.position.y < feedbackStartPosition.y - 0.01 or mid.modulate.a < feedbackStartAlpha - 0.01, "feedback floats upward or fades while active")
	await get_tree().create_timer(0.8).timeout
	_check(hud.activeFeedback.is_empty(), "feedback is removed after its 1-second duration")
	Supplies.supplyConsumed.emit([{ "definitionId": "whiskey", "quantity": 2, "unitPrice": 5 }])
	_check(hud.fettleFeedbackHost.get_child_count() >= 1, "feedback for another supply type appears beside Fettle")
	_check(Supplies.settledTriggerIds == settled_after_trigger and Party.inventory == inventory_after_trigger, "presentation feedback is not another trigger and writes no state")

	print("\n--- Camp button, embedded CampScreen scrolling and active-meal disabled state ---")
	var before_camp := int(Supplies.getHudSnapshot().campQuantity)
	await UiTestDriver.click(get_tree(), hud.campButton)
	await get_tree().process_frame
	_check(int(Supplies.getHudSnapshot().campQuantity) == before_camp - 1, "HUD Camp button consumes exactly one Camp")
	_check(hud.campScreen != null and hud.campScreen.campPanel.visible, "HUD Camp button opens the camping screen immediately")
	_check(hud.campButton.disabled, "HUD Camp button disables while the camp flow is open")
	hud.campButton.mouse_entered.emit()
	_check(tooltip_layer.visible and tooltip_text.get_parsed_text() == "Camping already in progress", "open-camp-flow disabled reason uses the shared Tooltip")
	hud.campButton.mouse_exited.emit()
	_check(hud.campScreen.theme != null and hud.campScreen.theme.resource_path == "res://Assets/UI/UI.tres", "embedded CampScreen also uses the project UI theme")
	var apple_id := ""
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == "apple" and int(entry.get("quantity", 0)) > 0:
			apple_id = str(entry.get("instanceId", ""))
			break
	_check(apple_id != "", "an Apple stack is available in the embedded camping screen")
	var scroll: ScrollContainer = hud.campScreen.ingredientsScroll
	_check(scroll != null and scroll.visible, "embedded CampScreen exposes ingredient scrolling")
	var scrollBar: VScrollBar = scroll.get_v_scroll_bar()
	await get_tree().process_frame
	_check(scroll.get_combined_minimum_size().y <= 360.0, "embedded camping screen fits the 640x360 viewport height")
	var lastPlus: Button = null
	var rows: Array = hud.campScreen._rowNodes
	if !rows.is_empty():
		var lastRow := rows[-1] as Control
		lastPlus = lastRow.get_child(lastRow.get_child_count() - 1) as Button
	_check(lastPlus != null, "the final ingredient row exposes its increment control")
	if lastPlus != null:
		lastPlus.grab_focus()
		await get_tree().process_frame
		await get_tree().process_frame
		_check(lastPlus.has_focus(), "keyboard/controller focus reaches the final ingredient control")
		_check(scroll.get_global_rect().encloses(lastPlus.get_global_rect()), "the final ingredient row stays visible in the scroll viewport")
	hud.campScreen._adjustSelection(apple_id, "apple", 1)
	await UiTestDriver.click(get_tree(), hud.campScreen.cookButton)
	await get_tree().process_frame
	_check(not Supplies.activeMeal.is_empty(), "embedded Cook commits the meal")
	await UiTestDriver.click(get_tree(), hud.campScreen.closeButton)
	var focusAfterCampClose = get_viewport().gui_get_focus_owner()
	_check(focusAfterCampClose == null or !hud.campScreen.campPanel.is_ancestor_of(focusAfterCampClose), "closing Camp leaves no focus trapped inside the hidden panel")
	await get_tree().process_frame
	hud.refresh()
	_check(!hud.campScreen.campPanel.visible and not Supplies.activeMeal.is_empty(), "post-cook Close hides the panel and keeps the meal")
	_check(hud.campButton.disabled, "active meal disables HUD Camp")
	hud.campButton.mouse_entered.emit()
	_check(tooltip_layer.visible and tooltip_text.get_parsed_text() == "Active meal", "active-meal disabled reason uses the shared Tooltip")
	hud.campButton.mouse_exited.emit()
	hud.free()
	await _test_camp_flow_context_cleanup()


func _test_camp_flow_context_cleanup() -> void:
	print("\n--- Leaving camping context clears the transient camp flow without refund ---")
	_reset_context()
	var catalog = ItemCatalogScript.new()
	Party.addItems([catalog.makeStackable("camp", 2)])
	var hud = SupplyHudScene.instantiate()
	hud.suppliesProvider = Supplies
	hud.partyProvider = Party
	hud.locationsProvider = Locations
	hud.sceneManagerProvider = fake_scene_manager
	add_child(hud)
	await get_tree().process_frame
	hud.refresh()
	await UiTestDriver.click(get_tree(), hud.campButton)
	await get_tree().process_frame
	_check(hud.campScreen != null and hud.campScreen.campPanel.visible, "camping flow opens before the context change")
	_check(Supplies.getCampAvailability().reason == "camp_in_progress", "camp flow is active before the context change")
	fake_scene_manager.currentSceneKey = "location"
	hud.refresh()
	_check(!hud.campScreen.campPanel.visible and Supplies.getCampAvailability().reason != "camp_in_progress", "scene change closes the transient camp screen and clears the flow")
	_check(int(Supplies.getHudSnapshot().campQuantity) == 1, "leaving before Cook does not refund the consumed Camp")
	fake_scene_manager.currentSceneKey = "overworld"
	hud.refresh()
	await UiTestDriver.click(get_tree(), hud.campButton)
	await get_tree().process_frame
	_check(hud.campScreen.isFlowActive(), "a second camp can start after the abandoned flow was cleared")
	hud.campScreen.free()
	_check(Supplies.getCampAvailability().reason != "camp_in_progress", "destroying the camp screen also clears the domain flow")
	hud.free()


func _set_wagon_level(level: int) -> void:
	var state: Dictionary = Supplies.canonicalState(int(Locations.trailDepartureId))
	state["wagonDamageLevel"] = int(level)
	var result: Dictionary = Supplies.importState(state)
	_check(bool(result.get("success", false)), "wagon fixture import succeeds")
	Party.reconcileHpToEffectiveMax()


func _reset_context() -> void:
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 200
	for memberValue in Party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
	fake_scene_manager.currentSceneKey = "overworld"
	fake_scene_manager.transitioning = false
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)


func _cleanup() -> void:
	if fake_scene_manager != null and is_instance_valid(fake_scene_manager):
		fake_scene_manager.free()
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
