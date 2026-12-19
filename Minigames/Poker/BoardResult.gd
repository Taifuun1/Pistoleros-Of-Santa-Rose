extends VBoxContainer

signal countdown_finished
signal acknowledged(action: String)

const COUNTDOWN_DURATION := 0.75

var winners: Array = []
var winnerName := ""
var winnerHandName := ""
var winnerTotalStart := 0
var winnerTotalEnd := 0
var winningsAmount := 0
var transferProgress := 0.0
var acknowledgedAction := ""
var winnerMoneyLabel: Label = null
var _acknowledged := false
var _countTween: Tween

@onready var resultSlot: Label = get_node("%ResultSlot")
@onready var dealAgainButton: Button = get_node("%DealAgain")
@onready var leaveButton: Button = get_node("%Leave")


## @param data Dictionary board-result presentation data
## Keys: winners Array, winner_name String, hand_name String,
## winner_total_start int, winner_total_end int, winnings int, result_text String.
func showResult(data: Dictionary) -> void:
	winners = data.get("winners", []).duplicate()
	winnerName = str(data.get("winner_name", winners[0] if not winners.is_empty() else ""))
	winnerHandName = str(data.get("hand_name", ""))
	winnerTotalStart = int(data.get("winner_total_start", 0))
	winnerTotalEnd = int(data.get("winner_total_end", winnerTotalStart))
	winningsAmount = maxi(0, int(data.get("winnings", winnerTotalEnd - winnerTotalStart)))
	transferProgress = 0.0
	acknowledgedAction = ""
	_acknowledged = false
	if resultSlot != null:
		resultSlot.text = str(data.get("result_text", _defaultResultText()))
	if winnerMoneyLabel != null:
		winnerMoneyLabel.text = str(winnerTotalStart)
	if dealAgainButton != null:
		dealAgainButton.disabled = false
	if leaveButton != null:
		leaveButton.disabled = false
	visible = true
	_startCountdown()


## @param action String "deal_again" or "leave"
func acknowledge(action: String) -> void:
	if _acknowledged:
		return
	_acknowledged = true
	acknowledgedAction = action
	if _countTween != null and _countTween.is_valid():
		_countTween.kill()
	_setFinalDisplay()
	if dealAgainButton != null:
		dealAgainButton.disabled = true
	if leaveButton != null:
		leaveButton.disabled = true
	acknowledged.emit(action)


func isAcknowledged() -> bool:
	return _acknowledged


func _startCountdown() -> void:
	if _countTween != null and _countTween.is_valid():
		_countTween.kill()
	if winningsAmount <= 0:
		_onCountdownFinished()
		return
	_countTween = create_tween()
	_countTween.set_trans(Tween.TRANS_LINEAR)
	_countTween.set_ease(Tween.EASE_IN_OUT)
	_countTween.tween_method(_setTransferProgress, 0.0, 1.0, COUNTDOWN_DURATION)
	_countTween.tween_callback(_onCountdownFinished)


func _setTransferProgress(progress: float) -> void:
	transferProgress = clampf(progress, 0.0, 1.0)
	if winnerMoneyLabel != null:
		var moved := int(round(lerpf(0.0, float(winningsAmount), transferProgress)))
		winnerMoneyLabel.text = str(winnerTotalStart + moved)


func _onCountdownFinished() -> void:
	_setFinalDisplay()
	countdown_finished.emit()


func _setFinalDisplay() -> void:
	transferProgress = 1.0
	if winnerMoneyLabel != null:
		winnerMoneyLabel.text = str(winnerTotalEnd)


func _defaultResultText() -> String:
	if winnerName.is_empty():
		return "No winner"
	var text := _displayName(winnerName)
	if not winnerHandName.is_empty():
		text += " (" + winnerHandName + ")"
	return text


func _displayName(playerId: String) -> String:
	if playerId.begins_with("player") and playerId.substr(6).is_valid_int():
		return "Player " + playerId.substr(6)
	return playerId.capitalize()


func _on_deal_again_pressed() -> void:
	acknowledge("deal_again")


func _on_leave_pressed() -> void:
	acknowledge("leave")
