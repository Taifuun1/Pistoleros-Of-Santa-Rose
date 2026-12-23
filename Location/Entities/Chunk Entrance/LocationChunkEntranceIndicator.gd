extends Node2D
class_name LocationChunkEntranceIndicator

const ANIMATION: StringName = &"default"

var tile := Vector2i.ZERO
var border := ""


## @param tilePosition authored opening cell in the current chunk.
## @param borderName logical chunk border containing the opening.
func configure(tilePosition: Vector2i, borderName: String) -> void:
	tile = tilePosition
	border = borderName
	set_meta("tile", tile)
	set_meta("border", border)
	_play_animation()


func _ready() -> void:
	_play_animation()


func _play_animation() -> void:
	var animatedSprite := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if animatedSprite == null or animatedSprite.sprite_frames == null:
		return
	if !animatedSprite.sprite_frames.has_animation(ANIMATION):
		return
	if !animatedSprite.is_playing():
		animatedSprite.play(ANIMATION)
	animatedSprite.sprite_frames.set_animation_loop(ANIMATION, true)
