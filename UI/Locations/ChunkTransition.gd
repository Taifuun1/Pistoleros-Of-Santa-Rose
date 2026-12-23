extends CanvasLayer
class_name ChunkTransition

signal fade_out_finished
signal fade_in_finished

const FADE_SECONDS := 0.5

var fading := false
var _tween: Tween = null
@onready var fade_rect: ColorRect = $FadeRect


func _ready() -> void:
	reset_immediate()


func fade_out() -> void:
	_start_fade(1.0, true)


func fade_in() -> void:
	_start_fade(0.0, false)


func reset_immediate() -> void:
	_kill_tween()
	fading = false
	if fade_rect == null:
		return
	fade_rect.modulate.a = 0.0
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_opaque() -> bool:
	return fade_rect != null and fade_rect.modulate.a >= 0.999


func _start_fade(targetAlpha: float, fadeOut: bool) -> void:
	_kill_tween()
	fading = true
	fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	_tween = tween
	tween.tween_property(fade_rect, "modulate:a", targetAlpha, FADE_SECONDS)
	if fadeOut:
		tween.finished.connect(_finish_fade_out.bind(tween))
	else:
		tween.finished.connect(_finish_fade_in.bind(tween))


func _finish_fade_out(tween: Tween) -> void:
	if _tween != tween:
		return
	_tween = null
	fading = false
	fade_out_finished.emit()


func _finish_fade_in(tween: Tween) -> void:
	if _tween != tween:
		return
	_tween = null
	fading = false
	fade_rect.modulate.a = 0.0
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_in_finished.emit()


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
