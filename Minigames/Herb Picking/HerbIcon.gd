extends TextureRect

## Accumulating harvested-herb icon
## (Docs/System Design/Iterative/Clean Cut Polish Implementation Plan.md, Phase 3).

const ICON_SIZE := Vector2(24, 24)
const POP_TIME := 0.12


## param: herbTexture Texture2D close-up shown once per harvested unit.
func init(herbTexture: Texture2D) -> void:
	texture = herbTexture
	pivot_offset = ICON_SIZE / 2.0
	scale = Vector2(0.5, 0.5)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2.ONE, POP_TIME)
