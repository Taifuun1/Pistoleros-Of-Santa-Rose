extends VBoxContainer

## Shared Settings controls used by the Main Menu overlay and Journal tab.
## Controls preview immediately without persistence; Apply commits atomically;
## Revert (or leaving the surface) restores the last applied settings.

var settingsProvider := Callable()
var _suppressSignals := false

@onready var volumeSlider: HSlider = $MusicVolumeRow/MusicVolumeSlider
@onready var volumeValue: Label = $MusicVolumeRow/MusicVolumeValue
@onready var fullscreenToggle: CheckButton = $FullscreenToggle
@onready var statusLabel: Label = $Status
@onready var applyButton: Button = $Buttons/ApplyButton
@onready var revertButton: Button = $Buttons/RevertButton


func _ready() -> void:
	volumeSlider.value_changed.connect(_onVolumeChanged)
	fullscreenToggle.toggled.connect(_onFullscreenToggled)
	applyButton.pressed.connect(_onApplyPressed)
	revertButton.pressed.connect(_onRevertPressed)
	refreshFromSettings()


func _settings() -> Node:
	if settingsProvider.is_valid():
		return settingsProvider.call()
	return get_node_or_null("/root/UserSettings")


func refreshFromSettings() -> void:
	var settings := _settings()
	var available := _isAvailable(settings)
	_updateAvailability(available)
	if !available:
		_setStatus("Settings are not available.")
		return
	_writeControls(float(settings.musicVolume), bool(settings.fullscreen))
	_updateButtons(settings, true)
	_setStatus("")


func applyChanges() -> bool:
	var settings := _settings()
	if !_isAvailable(settings) or !settings.has_method("applyPending"):
		_setStatus("Settings are not available.")
		return false
	var result: Dictionary = settings.applyPending()
	if !bool(result.get("success", false)):
		_setStatus("Could not save settings.")
		return false
	_writeControls(float(settings.musicVolume), bool(settings.fullscreen))
	_updateButtons(settings, true)
	_setStatus("Settings applied.")
	return true


func revertChanges() -> void:
	var settings := _settings()
	if !_isAvailable(settings) or !settings.has_method("revertPending"):
		_setStatus("Settings are not available.")
		return
	settings.revertPending()
	_writeControls(float(settings.musicVolume), bool(settings.fullscreen))
	_updateButtons(settings, true)
	_setStatus("Changes reverted.")


func discardPending() -> void:
	var settings := _settings()
	if !_isAvailable(settings) or !settings.has_method("revertPending"):
		return
	if bool(settings.hasPendingChanges()):
		settings.revertPending()
	_writeControls(float(settings.musicVolume), bool(settings.fullscreen))
	_updateButtons(settings, true)
	_setStatus("")


func hasPendingChanges() -> bool:
	var settings := _settings()
	return _isAvailable(settings) and settings.has_method("hasPendingChanges") and bool(settings.hasPendingChanges())


func getFocusTarget() -> Control:
	if volumeSlider == null or !volumeSlider.editable:
		return null
	return volumeSlider


func _isAvailable(settings: Node) -> bool:
	return settings != null and settings.has_method("previewMusicVolume") and settings.has_method("previewFullscreen") and settings.has_method("hasPendingChanges") and settings.has_method("applyPending") and settings.has_method("revertPending")


func _updateAvailability(available: bool) -> void:
	volumeSlider.editable = available
	fullscreenToggle.disabled = !available
	applyButton.disabled = true
	revertButton.disabled = true


func _updateButtons(settings: Node, available: bool) -> void:
	var pending := available and settings != null and bool(settings.hasPendingChanges())
	applyButton.disabled = !available or !pending
	revertButton.disabled = !available or !pending


func _writeControls(volume: float, fullscreenOn: bool) -> void:
	_suppressSignals = true
	volumeSlider.value = volume
	fullscreenToggle.button_pressed = fullscreenOn
	volumeValue.text = "%d%%" % roundi(volume * 100.0)
	_suppressSignals = false


func _setStatus(text: String) -> void:
	statusLabel.text = text


func _onVolumeChanged(value: float) -> void:
	if _suppressSignals:
		return
	var settings := _settings()
	if !_isAvailable(settings):
		return
	var result: Dictionary = settings.previewMusicVolume(value)
	if !bool(result.get("success", false)):
		return
	volumeValue.text = "%d%%" % roundi(float(settings.musicVolume) * 100.0)
	_updateButtons(settings, true)
	_setStatus("Unapplied changes.")


func _onFullscreenToggled(on: bool) -> void:
	if _suppressSignals:
		return
	var settings := _settings()
	if !_isAvailable(settings):
		return
	settings.previewFullscreen(on)
	_updateButtons(settings, true)
	_setStatus("Unapplied changes.")


func _onApplyPressed() -> void:
	applyChanges()


func _onRevertPressed() -> void:
	revertChanges()