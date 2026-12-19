extends CanvasLayer

## Trail Return screen (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md).
## Shown when the player walks into the expedition's return Town while the Trail
## is still active and loot is pending. Confirming converts the expedition loot
## exactly once: quest-tagged units become quest-fund units and normal loot
## becomes Party money. The screen is read-only about quest state and never
## reopens after a successful confirmation.

signal resolved(success: bool)

## Town the return belongs to; the conversion refuses a mismatched Town.
var townId := ""
## Last attempt result, for tests and error text.
var last_result: Dictionary = {}

@onready var summaryLabel: RichTextLabel = $Panel/Margin/VBox/SummaryLabel
@onready var statusLabel: Label = $Panel/Margin/VBox/StatusLabel
@onready var confirmButton: Button = $Panel/Margin/VBox/Buttons/ConfirmButton
@onready var leaveButton: Button = $Panel/Margin/VBox/Buttons/LeaveButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	confirmButton.pressed.connect(confirm)
	leaveButton.pressed.connect(leave)
	confirmButton.grab_focus()
	_refresh()


## Fills the screen from the pending expedition loot.
func _refresh() -> void:
	var lines: Array[String] = []
	var questLoot := 0
	var partyLoot := 0
	var resourceMoney := 0
	for entryValue in TrailExpedition.getPendingLoot():
		var entry: Dictionary = entryValue
		var questId := str(entry.get("quest_id", ""))
		var amount := int(entry.get("amount", 0))
		if questId.is_empty():
			partyLoot += amount
			lines.append("Normal loot: %d (added to Party money)" % amount)
		else:
			questLoot += amount
			lines.append("%s trail loot: %d (added to the quest fund)" % [questId.capitalize(), amount])
	var resourceSummary: Dictionary = TrailExpedition.getPartyResourceSummary()
	for resourceValue in resourceSummary.get("resources", []):
		var resource: Dictionary = resourceValue
		var displayName := str(resource.get("name", resource.get("definition_id", "")))
		var quantity := int(resource.get("quantity", 0))
		var earned := int(resource.get("money", 0))
		resourceMoney += earned
		if int(resource.get("value", 0)) <= 0:
			lines.append("%s: %d (removed, no reward)" % [displayName, quantity])
		else:
			lines.append("%s: %d (+%d Party money)" % [displayName, quantity, earned])
	summaryLabel.clear()
	summaryLabel.append_text("Expedition return\n\n" + "\n".join(lines))
	statusLabel.text = "Total: %d quest units, %d Party money" % [questLoot, partyLoot + resourceMoney]


## Applies the Trail Return exactly once. A refusal keeps the screen open and
## reports the reason instead of losing or duplicating loot.
func confirm() -> void:
	last_result = TrailExpedition.confirmTrailReturn({ "townId": townId })
	if !bool(last_result.get("success", false)):
		statusLabel.text = "Return refused: %s" % str(last_result.get("reason", "unknown"))
		return
	statusLabel.text = "Return confirmed."
	_close(true)


## Leaves the Trail Return pending; the player can confirm on a later entry.
func leave() -> void:
	_close(false)


func _close(success: bool) -> void:
	resolved.emit(success)
	queue_free()
