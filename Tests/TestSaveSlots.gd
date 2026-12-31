extends Node

## Menu-flow validation for save slots (Docs/System Design/Iterative/Next Steps
## Implementation Plan.md). Drives the real Main Menu slots overlay
## against the real SaveGame autoload with an isolated save path. The Scene
## Manager is lifted out of the tree so "Play" proves the slot selection without
## triggering a real scene transition; the Continue restore route itself is
## proven by TestSaveRestart's slot section. Run as TestSaveSlots.tscn.

const MainMenuScene = preload("res://UI/Main Menu/MainMenu.tscn")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")
const UiTestDriver = preload("res://Tests/Support/UiTestDriver.gd")

var failures := 0
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestSaveSlots")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "save slots use the isolated test storage root")
	await _run()
	_cleanup()
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	SaveGame.deleteSave()

	var menu = MainMenuScene.instantiate()
	add_child(menu)
	await get_tree().process_frame

	print("--- The menu starts without a save ---")
	_check(menu.get_node("CenterContainer/VBoxContainer/Continue").disabled, "Continue is disabled without a save")
	_check(!menu.get_node("SavesPanel").visible, "the slots overlay starts hidden")

	print("\n--- The slots overlay lists and creates slots ---")
	var savesButton: Button = menu.get_node("CenterContainer/VBoxContainer/Saves")
	await UiTestDriver.click(get_tree(), savesButton)
	_check(await UiTestDriver.waitUntil(get_tree(), func(): return bool(menu.get_node("SavesPanel").visible), 2000), "Saves opens the overlay through a real click: %s" % UiTestDriver.lastWaitError)
	var savesPanel := menu.get_node("SavesPanel") as Control
	_check(UiTestDriver.visibleInViewport(savesPanel, get_viewport().get_visible_rect()), "the slots overlay stays contained in the 640x360 viewport")
	_check(menu.get_node("SavesPanel").visible and !menu.get_node("CenterContainer").visible, "Saves opens the overlay through a real click")
	_check(str(menu.get_node("SavesPanel/MarginContainer/VBoxContainer/Status").text).contains("No saves yet"), "an empty store explains itself")

	var newSaveButton: Button = menu.get_node("SavesPanel/MarginContainer/VBoxContainer/Buttons/NewSave")
	await UiTestDriver.click(get_tree(), newSaveButton)
	_check(str(SaveGame.activeSlot) == "slot1", "New Save selects a fresh slot id through a real click")
	_check(str(menu.get_node("SavesPanel/MarginContainer/VBoxContainer/Status").text).contains("slot1"), "the status names the new slot")

	print("\n--- A checkpoint makes the slot playable ---")
	_check(SaveGame.save().success, "the checkpoint save writes into the selected slot")
	menu._refreshSlots()
	await get_tree().process_frame
	var slotList := menu.get_node("SavesPanel/MarginContainer/VBoxContainer/SlotList")
	_check(slotList.get_child_count() == 1, "the saved slot renders one row")
	var row := slotList.get_child(0)
	_check(row.get_child_count() == 3, "the row carries its summary and two actions")
	var play: Button = row.get_child(1)
	var delete: Button = row.get_child(2)
	_check(str(play.text) == "Play" and !play.disabled, "the row offers Play on a valid slot")

	print("\n--- Play selects the slot for the Continue route ---")
	await UiTestDriver.click(get_tree(), play)
	await get_tree().process_frame
	_check(str(SaveGame.activeSlot) == "slot1", "Play selects the slot as the Continue target through a real click")

	print("\n--- Delete needs a confirmation and then removes the slot ---")
	await UiTestDriver.click(get_tree(), delete)
	_check(FileAccess.file_exists(storage.slotDirectory.path_join("slot1.json")), "the first press only arms the confirmation")
	_check(str(delete.text).contains("Really delete"), "the armed button asks for confirmation")
	await UiTestDriver.click(get_tree(), delete)
	_check(!FileAccess.file_exists(storage.slotDirectory.path_join("slot1.json")), "the confirmed press removes the slot file")
	_check(str(SaveGame.activeSlot) == "", "deleting the active slot clears the selection")
	_check(str(menu.get_node("SavesPanel/MarginContainer/VBoxContainer/Status").text).contains("Deleted save"), "the deletion is reported")

	print("\n--- Back leaves a truthful menu ---")
	var backButton: Button = menu.get_node("SavesPanel/MarginContainer/VBoxContainer/Buttons/Back")
	await UiTestDriver.click(get_tree(), backButton)
	_check(!menu.get_node("SavesPanel").visible and menu.get_node("CenterContainer").visible, "Back returns to the menu through a real click")
	_check(get_viewport().gui_get_focus_owner() == savesButton, "closing Save Slots restores focus to the Saves button")
	_check(menu.get_node("CenterContainer/VBoxContainer/Continue").disabled, "Continue stays disabled with no slot left")

	menu.queue_free()
	await get_tree().process_frame
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		printerr("%d CHECK(S) FAILED" % failures)


func _cleanup() -> void:
	storage.cleanup()