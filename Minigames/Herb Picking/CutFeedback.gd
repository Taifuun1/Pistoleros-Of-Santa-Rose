extends Label

## Floating Clean Cut cut-quality feedback
## (Docs/System Design/Iterative/Clean Cut Polish Implementation Plan.md, Phase 2).

const RISE_DISTANCE := 10.0
const LIFETIME := 0.5
const FADE_DELAY := 0.2


## param: labelText String cut-quality name.
## param: labelColor Color quality tint matching the bar.
## param: labelPosition Vector2 hit position in the overlay.
func init(labelText: String, labelColor: Color, labelPosition: Vector2) -> void:
	text = labelText
	modulate = labelColor
	reset_size()
	position = labelPosition - size / 2.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:y", position.y - RISE_DISTANCE, LIFETIME)
	tween.tween_property(self, "modulate:a", 0.0, LIFETIME - FADE_DELAY).set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN).set_delay(FADE_DELAY)
	tween.finished.connect(queue_free)
