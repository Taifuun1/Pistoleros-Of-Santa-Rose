extends Control

## Pre-Shootout flair popup (Docs/System Design/Shootout/Flairs.md). SceneManager
## owns creation/freeing; this node only animates one text and emits finished
## after the exit completes.

signal finished

@export var entranceDuration := 0.18
@export var holdDuration := 1.4
@export var exitDuration := 0.16
@export var overshootScale := 1.08

@onready var motion: Control = $Motion
@onready var background: NinePatchRect = $Motion/Background
@onready var label = $Motion/Text

var _playing := false
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var motionNode = get_node_or_null("Motion")
	if motionNode is Control:
		(motionNode as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


func play(text: String) -> void:
	if _playing:
		push_warning("Flair: play ignored; a flair is already playing.")
		return
	_playing = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	label.setRichTextLabel(text)
	await get_tree().process_frame
	var minimum: Vector2 = label.get_combined_minimum_size()
	var viewportSize: Vector2 = get_viewport_rect().size
	var motionSize := Vector2(maxf(220.0, minimum.x + 48.0), 56.0)
	motion.size = motionSize
	motion.pivot_offset = motionSize * 0.5
	background.size = motionSize
	label.position = Vector2(12.0, 16.0)
	label.size = Vector2(motionSize.x - 24.0, 24.0)
	var center := Vector2((viewportSize.x - motionSize.x) * 0.5, viewportSize.y * 0.42 - motionSize.y * 0.5)
	var start := Vector2(-motionSize.x - 16.0, center.y)
	var end := Vector2(viewportSize.x + 16.0, center.y)
	motion.position = start
	motion.scale = Vector2(0.9, 0.9)
	motion.rotation = -0.04
	motion.modulate = Color.WHITE
	_tween = create_tween()
	_tween.tween_property(motion, "position", center, entranceDuration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(motion, "scale", Vector2(overshootScale, overshootScale), entranceDuration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(motion, "rotation", 0.02, entranceDuration)
	_tween.parallel().tween_property(motion, "modulate", Color(1.15, 1.05, 0.75, 1.0), entranceDuration)
	var settle := minf(0.08, maxf(0.0, holdDuration))
	if settle > 0.0:
		_tween.tween_property(motion, "scale", Vector2.ONE, settle)
		_tween.parallel().tween_property(motion, "rotation", 0.0, settle)
		_tween.parallel().tween_property(motion, "modulate", Color.WHITE, settle)
	var remainingHold := maxf(0.0, holdDuration - settle)
	if remainingHold > 0.0:
		_tween.tween_interval(remainingHold)
	_tween.tween_property(motion, "position", end, exitDuration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(motion, "scale", Vector2(0.92, 0.92), exitDuration)
	await _tween.finished
	_playing = false
	finished.emit()
