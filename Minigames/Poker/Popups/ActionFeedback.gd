extends Control

signal finished

const FLOAT_DISTANCE := 10.0
const DURATION := 0.75

var actionName := ""
var actionColor := Color.WHITE
var startPosition := Vector2.ZERO
var targetPosition := Vector2.ZERO
var duration := DURATION
var _tween: Tween

@onready var label: Label = $Label


## @param action_name String displayed action text (Pass/Call/Raise/Fold)
## @param color Color per-action font color
## @param seat_position Vector2 actor seat anchor in global coordinates
func showAction(action_name: String, color: Color, seat_position: Vector2) -> void:
	actionName = action_name
	actionColor = color
	startPosition = seat_position
	targetPosition = seat_position + Vector2(0, -FLOAT_DISTANCE)
	global_position = startPosition
	if label == null:
		label = get_node_or_null("Label")
	if label != null:
		label.text = action_name
		label.add_theme_color_override("font_color", color)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_LINEAR)
	_tween.set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "global_position", targetPosition, duration)
	_tween.tween_callback(_finish)


func _finish() -> void:
	hide()
	finished.emit()
	queue_free()
