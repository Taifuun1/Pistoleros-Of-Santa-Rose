extends CenterContainer

signal inventory_requested

const IMAGE_TYPE_PATHS: Dictionary = {
	"encounter": "res://Assets/Icons/RevolverIcon.png",
	"animal": "res://Assets/Icons/HP.png",
	"item": "res://Assets/Icons/MoneyIcon.png",
	"weather": "res://Assets/Icons/HighTailinIcon.png",
	"nature": "res://Assets/Icons/HP.png",
	"document": "res://Assets/Icons/CardIcon.png",
}
const FALLBACK_IMAGE_PATH := "res://Assets/Icons/RevolverIcon.png"

@export var choice_button_scene: PackedScene
var eventsProvider = null
var pauseCoordinator = null
var musicProvider = null
var isOpen := false
var _musicPushed := false
var _views: Array[Dictionary] = []

@onready var header = $PanelContainer/VBox/HeaderMargin/Header
@onready var eventImage = $PanelContainer/VBox/ContentMargin/ContentScroll/EventContent/EventImage
@onready var descriptionLabel: Label = $PanelContainer/VBox/ContentMargin/ContentScroll/EventContent/Description
@onready var choiceList: VBoxContainer = $PanelContainer/VBox/ContentMargin/ContentScroll/EventContent/ChoiceList
@onready var resultSummary: Label = $PanelContainer/VBox/ResultSummary
@onready var refusalText: Label = $PanelContainer/VBox/RefusalText
@onready var actionRow: HBoxContainer = $PanelContainer/VBox/ActionRow
@onready var continueButton: Button = $PanelContainer/VBox/ActionRow/ContinueButton
@onready var manageInventoryButton: Button = $PanelContainer/VBox/ActionRow/ManageInventoryButton
@onready var leaveRewardButton: Button = $PanelContainer/VBox/ActionRow/LeaveRewardButton


func _ready() -> void:
	continueButton.pressed.connect(_on_continue_pressed)
	manageInventoryButton.pressed.connect(_on_manage_inventory_pressed)
	leaveRewardButton.pressed.connect(_on_leave_reward_pressed)


func configure(service, pauseOwner, music) -> void:
	_disconnectProvider()
	eventsProvider = service
	pauseCoordinator = pauseOwner
	musicProvider = music
	if eventsProvider != null:
		eventsProvider.opened.connect(_on_opened)
		eventsProvider.view_changed.connect(_on_view_changed)
		eventsProvider.result_refused.connect(_on_result_refused)
		eventsProvider.closed.connect(_on_closed)


func _exit_tree() -> void:
	_disconnectProvider()
	_releasePresentation()


func _on_opened(view: Dictionary) -> void:
	if !isOpen:
		isOpen = true
		_acquirePause()
		_pushMusic(str(view.get("music", "")))
	_views = [view.duplicate(true)]
	_render(view)
	visible = true


func _on_view_changed(view: Dictionary) -> void:
	if !isOpen:
		return
	_views.append(view.duplicate(true))
	_render(view)


func _on_result_refused(view: Dictionary) -> void:
	if isOpen:
		_render(view)


func _on_closed(_result: Dictionary) -> void:
	closePresentation()


func closePresentation() -> void:
	visible = false
	_releasePresentation()


func suspendForInventory() -> void:
	if !isOpen:
		return
	visible = false


func resumeFromInventory() -> void:
	if !isOpen or eventsProvider == null:
		return
	_render(eventsProvider.getView())
	visible = true


func _releasePresentation() -> void:
	if !isOpen:
		return
	isOpen = false
	_views = []
	_popMusic()
	if pauseCoordinator != null:
		pauseCoordinator.releasePause(self)


func _render(view: Dictionary) -> void:
	header.setRichTextLabel(str(view.get("title", "")))
	descriptionLabel.text = str(view.get("text", ""))
	_renderImage(str(view.get("image_type", "")))
	_clearChoices()
	var state := str(view.get("state", ""))
	var choosing := state == "choosing"
	choiceList.visible = choosing
	actionRow.visible = !choosing
	resultSummary.visible = !choosing
	manageInventoryButton.visible = !choosing and bool(view.get("can_manage_inventory", false))
	leaveRewardButton.visible = !choosing and bool(view.get("can_abandon_reward", false))
	manageInventoryButton.disabled = false
	leaveRewardButton.disabled = false
	continueButton.disabled = !bool(view.get("can_continue", false))
	if choosing:
		resultSummary.text = ""
		resultSummary.visible = false
		actionRow.visible = false
		refusalText.visible = false
		_populateChoices(view.get("choices", []))
		return
	var resultText := str(view.get("result_text", ""))
	var summary: Array = view.get("outcome_summary", [])
	var summaryLines := PackedStringArray()
	if resultText != "":
		summaryLines.append(resultText)
	for line in summary:
		summaryLines.append(str(line))
	resultSummary.text = "\n".join(summaryLines)
	refusalText.visible = false
	continueButton.disabled = true
	if not choosing:
		_setRefusal(str(view.get("refusal_reason", "")))
		continueButton.disabled = !bool(view.get("can_continue", false))
		if continueButton.disabled == false:
			call_deferred("_deferred_focus", continueButton)


func _renderImage(imageType: String) -> void:
	var imagePath := str(IMAGE_TYPE_PATHS.get(imageType, FALLBACK_IMAGE_PATH))
	eventImage.setRichTextLabel("")
	if ResourceLoader.exists(imagePath):
		eventImage.add_image(load(imagePath))


func _clearChoices() -> void:
	for child in choiceList.get_children():
		choiceList.remove_child(child)
		child.queue_free()


func _populateChoices(choices: Array) -> void:
	var firstAvailable: Button = null
	for choiceValue in choices:
		if !(choiceValue is Dictionary):
			continue
		var choice: Dictionary = choiceValue
		var button: Button = choice_button_scene.instantiate()
		button.set_meta("choice_id", str(choice.get("id", "")))
		button.text = str(choice.get("label", ""))
		button.disabled = !bool(choice.get("available", false))
		if button.disabled:
			button.tooltip_text = "Unavailable: %s" % str(choice.get("reason", "choice_unavailable"))
		button.pressed.connect(_on_choice_pressed.bind(str(choice.get("id", ""))))
		choiceList.add_child(button)
		if firstAvailable == null and !button.disabled:
			firstAvailable = button
	if firstAvailable != null:
		call_deferred("_deferred_focus", firstAvailable)


func _deferred_focus(control: Control) -> void:
	if !isOpen or !is_instance_valid(control) or !control.is_inside_tree() or !control.is_visible_in_tree():
		return
	control.grab_focus()


func _on_choice_pressed(choiceId: String) -> void:
	if !isOpen or eventsProvider == null or choiceId == "":
		return
	eventsProvider.choose(choiceId)


func _on_continue_pressed() -> void:
	if !isOpen or eventsProvider == null or continueButton.disabled:
		return
	continueButton.disabled = true
	manageInventoryButton.disabled = true
	leaveRewardButton.disabled = true
	eventsProvider.acknowledge()
	manageInventoryButton.disabled = false
	leaveRewardButton.disabled = false


func _on_manage_inventory_pressed() -> void:
	if !isOpen or !manageInventoryButton.visible:
		return
	inventory_requested.emit()


func _on_leave_reward_pressed() -> void:
	if !isOpen or eventsProvider == null or !leaveRewardButton.visible:
		return
	leaveRewardButton.disabled = true
	var outcome: Dictionary = eventsProvider.abandonReward()
	if !bool(outcome.get("success", false)):
		leaveRewardButton.disabled = false
		_render(eventsProvider.getView())


func _setRefusal(reason: String) -> void:
	var text := ""
	match reason:
		"off_trail":
			text = "This outcome cannot be completed Off Trail."
		"insufficient_capacity":
			text = "Inventory full."
		"insufficient_resources":
			text = "Required resources are missing."
		"modifier_not_active":
			text = "No matching modifier is active."
		"":
			text = ""
		_:
			text = "Outcome unavailable: %s" % reason
	refusalText.text = text
	refusalText.visible = text != ""


func _unhandled_input(event: InputEvent) -> void:
	if !isOpen or !visible:
		return
	if event.is_action_pressed("ui_cancel"):
		var viewport := get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _disconnectProvider() -> void:
	if eventsProvider == null:
		return
	for entry in [
		["opened", _on_opened],
		["view_changed", _on_view_changed],
		["result_refused", _on_result_refused],
		["closed", _on_closed],
	]:
		var callback: Callable = entry[1]
		if eventsProvider.is_connected(entry[0], callback):
			eventsProvider.disconnect(entry[0], callback)


func _acquirePause() -> void:
	if pauseCoordinator != null:
		pauseCoordinator.acquirePause(self)


func _pushMusic(track: String) -> void:
	if _musicPushed or track == "":
		return
	var provider = musicProvider
	if provider == null and is_inside_tree():
		provider = get_tree().root.get_node_or_null("MusicPlayer")
	if provider == null or !provider.has_method("push_music"):
		return
	provider.push_music(track)
	_musicPushed = true


func _popMusic() -> void:
	if !_musicPushed:
		return
	var provider = musicProvider
	if provider == null and is_inside_tree():
		provider = get_tree().root.get_node_or_null("MusicPlayer")
	if provider != null and provider.has_method("pop_music"):
		provider.pop_music()
	_musicPushed = false
