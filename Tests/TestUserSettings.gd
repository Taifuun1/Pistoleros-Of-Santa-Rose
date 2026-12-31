extends Node

## Scene-run validation for the persisted user settings (Docs/System Design/Iterative/Next
## Steps Implementation Plan.md): defaults, clamped writes, malformed
## payload rejection, atomic persistence, preview/Apply/Revert, the Master-bus
## audio application and the real Settings tab and Main Menu wiring.
## Run as TestUserSettings.tscn.

const UserSettingsScript = preload("res://Globals/UserSettings.gd")
const SettingsTabScene = preload("res://UI/Journal/Tabs/SettingsTab.tscn")
const MainMenuScene = preload("res://UI/Main Menu/MainMenu.tscn")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")
const UiTestDriver = preload("res://Tests/Support/UiTestDriver.gd")

var failures := 0
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestUserSettings")
	DirAccess.make_dir_recursive_absolute(storage.root)
	_wipeFile()
	testDefaultsAndPersistence()
	testClampingAndRejection()
	testPreviewApplyRevert()
	testMalformedPayloads()
	testAudioApplication()
	await testSettingsTab()
	await testMainMenuSettings()
	_wipeFile()
	storage.cleanup()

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


func _makeSettings() -> Node:
	var settings = UserSettingsScript.new()
	settings.configure({ "settingsPath": _settingsPath() })
	return settings


func _settingsPath() -> String:
	return str(storage.path("settings.json"))


func _wipeFile() -> void:
	var settingsPath := _settingsPath()
	if FileAccess.file_exists(settingsPath):
		DirAccess.remove_absolute(settingsPath)


func testDefaultsAndPersistence() -> void:
	print("--- Defaults and round trip ---")
	_wipeFile()
	var settings = _makeSettings()
	_check(is_equal_approx(float(settings.musicVolume), 1.0) and bool(settings.fullscreen), "a missing settings file yields the defaults")
	_check(bool(settings.loadSettings().get("defaults", false)), "loading a missing file reports defaults")
	_check(bool(settings.saveSettings().get("success", false)), "the first write succeeds")
	_check(FileAccess.file_exists(_settingsPath()) and !FileAccess.file_exists(_settingsPath() + ".tmp"), "the write is atomic with no temp leftover")

	settings.musicVolume = 0.3
	settings.fullscreen = false
	_check(bool(settings.saveSettings().get("success", false)), "the direct mutation persists through an explicit save")
	var read = UserSettingsScript.new()
	read.configure({ "settingsPath": _settingsPath() })
	_check(bool(read.loadSettings().get("success", false)), "a written file loads cleanly")
	_check(is_equal_approx(float(read.musicVolume), 0.3) and !bool(read.fullscreen), "the round trip keeps volume and fullscreen")
	_check(!bool(read.loadSettings().get("defaults", true)), "a written file no longer reports defaults")
	read.free()
	settings.free()


func testClampingAndRejection() -> void:
	print("\n--- Clamped writes and invalid input ---")
	_wipeFile()
	var settings = _makeSettings()
	var high: Dictionary = settings.setMusicVolume(5.0)
	_check(bool(high.get("success", false)) and is_equal_approx(float(settings.musicVolume), 1.0), "volume clamps at 1.0")
	var low: Dictionary = settings.setMusicVolume(-3.0)
	_check(bool(low.get("success", false)) and is_equal_approx(float(settings.musicVolume), 0.0), "volume clamps at 0.0")
	var bad: Dictionary = settings.setMusicVolume("loud")
	_check(!bool(bad.get("success", false)) and str(bad.reason) == "invalid_volume", "a non-numeric volume is rejected")
	var badFullscreen: Dictionary = settings.setFullscreen("yes")
	_check(!bool(badFullscreen.get("success", false)), "a non-boolean fullscreen is rejected")
	_check(bool(settings.setFullscreen(false).get("success", false)), "a boolean fullscreen toggle persists")
	settings.free()
	var read = UserSettingsScript.new()
	read.configure({ "settingsPath": _settingsPath() })
	read.loadSettings()
	_check(is_equal_approx(float(read.musicVolume), 0.0) and !bool(read.fullscreen), "the clamped values persist")
	read.free()

	var reset = _makeSettings()
	reset.loadSettings()
	reset.resetToDefaults()
	_check(is_equal_approx(float(reset.musicVolume), 1.0) and bool(reset.fullscreen), "resetToDefaults restores the defaults")
	_wipeFile()
	var afterReset = _makeSettings()
	afterReset.loadSettings()
	_check(is_equal_approx(float(afterReset.musicVolume), 1.0), "the reset persists")
	reset.free()
	afterReset.free()


func testPreviewApplyRevert() -> void:
	print("\n--- Preview, Apply and Revert ---")
	_wipeFile()
	var settings = _makeSettings()
	var preview: Dictionary = settings.previewMusicVolume(0.35)
	_check(bool(preview.get("success", false)) and is_equal_approx(float(settings.musicVolume), 0.35), "preview updates the live volume")
	_check(settings.hasPendingChanges(), "a preview is pending")
	_check(!FileAccess.file_exists(_settingsPath()), "preview does not write the settings file")
	_check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")) - linear_to_db(0.35)) < 0.01, "preview applies to the Master bus")
	settings.revertPending()
	_check(is_equal_approx(float(settings.musicVolume), 1.0) and !settings.hasPendingChanges(), "revert restores the persisted value")
	settings.previewMusicVolume(0.6)
	settings.previewFullscreen(false)
	var applied: Dictionary = settings.applyPending()
	_check(bool(applied.get("success", false)) and !settings.hasPendingChanges(), "apply commits the previewed values")
	var persisted = UserSettingsScript.new()
	persisted.configure({ "settingsPath": _settingsPath() })
	persisted.loadSettings()
	_check(is_equal_approx(float(persisted.musicVolume), 0.6) and !bool(persisted.fullscreen), "apply persists the previewed values")
	persisted.free()
	settings.setMusicVolume(1.0)
	settings.setFullscreen(true)
	settings.free()


func testMalformedPayloads() -> void:
	print("\n--- Malformed payloads fall back to defaults ---")
	var cases := {
		"not_json": "{ this is not json",
		"not_a_dict": "[1, 2, 3]",
		"unknown_key": "{\"formatVersion\": 1, \"musicVolume\": 0.5, \"theme\": \"dark\"}",
		"bad_volume_type": "{\"formatVersion\": 1, \"musicVolume\": \"loud\", \"fullscreen\": true}",
		"bad_fullscreen_type": "{\"formatVersion\": 1, \"musicVolume\": 0.5, \"fullscreen\": 1}",
	}
	for caseName in cases:
		var file := FileAccess.open(_settingsPath(), FileAccess.WRITE)
		file.store_string(cases[caseName])
		file.close()
		var settings = _makeSettings()
		var result: Dictionary = settings.loadSettings()
		_check(!bool(result.get("success", false)) and str(result.reason) == "malformed_settings", "%s is rejected as malformed" % caseName)
		_check(is_equal_approx(float(settings.musicVolume), 1.0) and bool(settings.fullscreen), "%s leaves the defaults untouched" % caseName)
		settings.free()


func testAudioApplication() -> void:
	print("\n--- Master bus audio application ---")
	_wipeFile()
	var settings = _makeSettings()
	settings.setMusicVolume(0.5)
	var expectedDb := linear_to_db(0.5)
	_check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")) - expectedDb) < 0.01, "the volume lands on the Master bus in decibels")
	_check(!AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "a nonzero volume unmutes the bus")
	settings.setMusicVolume(0.0)
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "volume zero mutes the bus instead of writing -inf")
	settings.setMusicVolume(1.0)
	settings.free()


## The real Settings tab wires its shared controls through preview, Apply and
## Revert without writing until Apply.
func testSettingsTab() -> void:
	print("\n--- Settings tab wiring ---")
	_wipeFile()
	var settings = get_node_or_null("/root/UserSettings")
	_check(settings != null, "the UserSettings autoload is available")
	if settings == null:
		return
	settings.configure({ "settingsPath": _settingsPath() })
	settings.resetToDefaults()
	_wipeFile()
	var tab = SettingsTabScene.instantiate()
	add_child(tab)
	await get_tree().process_frame
	tab.refreshTab()
	await get_tree().process_frame

	var slider: HSlider = tab.find_child("MusicVolumeSlider", true, false)
	var toggle: CheckButton = tab.find_child("FullscreenToggle", true, false)
	var applyButton: Button = tab.find_child("ApplyButton", true, false)
	var revertButton: Button = tab.find_child("RevertButton", true, false)
	var quitButton: Button = tab.find_child("QuitToMenuButton", true, false)
	_check(slider != null and toggle != null and applyButton != null and revertButton != null and quitButton != null, "the tab exposes volume, fullscreen, apply, revert and quit controls")
	_check(is_equal_approx(slider.value, 1.0), "the slider starts from the persisted volume")
	_check(tab.getFocusTarget() == slider, "controller focus enters on the volume slider")

	slider.value = 0.4
	await get_tree().process_frame
	_check(is_equal_approx(float(settings.musicVolume), 0.4), "moving the slider previews the volume")
	_check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")) - linear_to_db(0.4)) < 0.01, "the slider preview drives the Master bus")
	_check(!FileAccess.file_exists(_settingsPath()), "the slider preview does not persist before Apply")
	_check(settings.hasPendingChanges() and !applyButton.disabled and !revertButton.disabled, "pending changes enable Apply and Revert")

	revertButton.pressed.emit()
	await get_tree().process_frame
	_check(is_equal_approx(float(settings.musicVolume), 1.0) and is_equal_approx(slider.value, 1.0), "Revert restores the applied volume")
	_check(!settings.hasPendingChanges() and !FileAccess.file_exists(_settingsPath()), "Revert discards the preview without writing")

	slider.value = 0.4
	toggle.button_pressed = false
	await get_tree().process_frame
	_check(is_equal_approx(float(settings.musicVolume), 0.4) and !bool(settings.fullscreen), "both controls stage their preview values")
	applyButton.pressed.emit()
	await get_tree().process_frame
	var persisted = UserSettingsScript.new()
	persisted.configure({ "settingsPath": _settingsPath() })
	persisted.loadSettings()
	_check(FileAccess.file_exists(_settingsPath()) and is_equal_approx(float(persisted.musicVolume), 0.4) and !bool(persisted.fullscreen), "Apply writes both values to disk")
	persisted.free()
	_check(!settings.hasPendingChanges() and applyButton.disabled and revertButton.disabled, "Apply clears the pending state")

	slider.value = 0.7
	await get_tree().process_frame
	revertButton.pressed.emit()
	await get_tree().process_frame
	_check(is_equal_approx(float(settings.musicVolume), 0.4) and is_equal_approx(slider.value, 0.4), "Revert returns to the last applied values")

	_check(quitButton != null and tab.find_child("QuitConfirmation", true, false) != null, "the quit-to-menu confirmation flow is unchanged")

	tab.free()
	settings.setMusicVolume(1.0)
	settings.setFullscreen(true)


func testMainMenuSettings() -> void:
	print("\n--- Main Menu Settings entry ---")
	_wipeFile()
	var settings = get_node_or_null("/root/UserSettings")
	if settings == null:
		return
	settings.configure({ "settingsPath": _settingsPath() })
	settings.resetToDefaults()
	_wipeFile()
	var menu = MainMenuScene.instantiate()
	add_child(menu)
	await get_tree().process_frame
	var settingsButton: Button = menu.get_node("CenterContainer/VBoxContainer/Settings")
	var panel: PanelContainer = menu.get_node("SettingsPanel")
	var center: CenterContainer = menu.get_node("CenterContainer")
	var controls = menu.get_node("SettingsPanel/MarginContainer/VBoxContainer/SettingsControls")
	var slider: HSlider = controls.find_child("MusicVolumeSlider", true, false)
	var toggle: CheckButton = controls.find_child("FullscreenToggle", true, false)
	var applyButton: Button = controls.find_child("ApplyButton", true, false)
	var revertButton: Button = controls.find_child("RevertButton", true, false)
	var backButton: Button = menu.get_node("SettingsPanel/MarginContainer/VBoxContainer/Back")

	await UiTestDriver.click(get_tree(), settingsButton)
	_check(await UiTestDriver.waitUntil(get_tree(), func(): return panel.visible, 2000), "Settings opens the Main Menu settings overlay through a real click: %s" % UiTestDriver.lastWaitError)
	_check(panel.visible and !center.visible, "Settings opens the Main Menu settings overlay through a real click")
	_check(UiTestDriver.visibleInViewport(panel, get_viewport().get_visible_rect()), "the Settings overlay stays inside the 640x360 viewport")
	_check(get_viewport().gui_get_focus_owner() != null and panel.is_ancestor_of(get_viewport().gui_get_focus_owner()), "opening Settings moves focus into the overlay")
	_check(is_equal_approx(slider.value, 1.0) and toggle.button_pressed, "the overlay starts from the persisted settings")

	slider.value = 0.25
	toggle.button_pressed = false
	await get_tree().process_frame
	_check(is_equal_approx(float(settings.musicVolume), 0.25) and !bool(settings.fullscreen), "the overlay controls preview their values")
	_check(!FileAccess.file_exists(_settingsPath()) and settings.hasPendingChanges(), "Main Menu previews without persisting")

	await UiTestDriver.click(get_tree(), revertButton)
	await get_tree().process_frame
	_check(is_equal_approx(float(settings.musicVolume), 1.0) and bool(settings.fullscreen), "Revert restores the applied settings")
	_check(is_equal_approx(slider.value, 1.0) and toggle.button_pressed and !settings.hasPendingChanges(), "Revert restores the overlay controls")
	_check(!FileAccess.file_exists(_settingsPath()), "Revert writes nothing")

	slider.value = 0.6
	await get_tree().process_frame
	await UiTestDriver.click(get_tree(), backButton)
	await get_tree().process_frame
	_check(!panel.visible and center.visible, "Back returns to the Main Menu through a real click")
	_check(get_viewport().gui_get_focus_owner() == settingsButton, "closing Settings restores focus to the Settings button")
	_check(is_equal_approx(float(settings.musicVolume), 1.0) and !settings.hasPendingChanges(), "Back discards unapplied preview changes")
	_check(!FileAccess.file_exists(_settingsPath()), "Back does not persist preview changes")

	await UiTestDriver.click(get_tree(), settingsButton)
	await get_tree().process_frame
	slider.value = 0.3
	toggle.button_pressed = false
	await get_tree().process_frame
	await UiTestDriver.click(get_tree(), applyButton)
	await get_tree().process_frame
	var persisted = UserSettingsScript.new()
	persisted.configure({ "settingsPath": _settingsPath() })
	persisted.loadSettings()
	_check(panel.visible and FileAccess.file_exists(_settingsPath()), "Apply keeps the overlay open and writes the settings")
	_check(is_equal_approx(float(persisted.musicVolume), 0.3) and !bool(persisted.fullscreen), "Apply persists both Main Menu settings")
	_check(!settings.hasPendingChanges() and applyButton.disabled and revertButton.disabled, "Apply clears the Main Menu pending state")
	persisted.free()

	await UiTestDriver.click(get_tree(), backButton)
	await get_tree().process_frame
	menu.queue_free()
	await get_tree().process_frame
	settings.setMusicVolume(1.0)
	settings.setFullscreen(true)
	_wipeFile()

	_wipeFile()