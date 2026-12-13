extends StaticBody2D


func init(sprites: Dictionary, collisionSize: int = 0, collisionPosition: Vector2i = Vector2i()):
	applySprite(str(sprites.type), str(sprites.sprites[randi() % sprites.sprites.size()]))
	if collisionSize != 0:
		$CollisionShape2D.shape.radius = collisionSize
		$CollisionShape2D.position = collisionPosition
	#var swayTween = get_tree().create_tween().set_loops()
	#swayTween.tween_property(self, "skew", skew + -.02, 3)
	#swayTween.tween_interval(.75)
	#swayTween.tween_property(self, "skew", skew +.02, 3)
	#swayTween.tween_interval(.75)


## Applies one authored sprite. Generated vegetation passes the recorded sprite
## identity so rendering never draws a random value.
func applySprite(spriteType: String, spriteName: String) -> void:
	if spriteName.is_empty():
		return
	var texture = load("res://Assets/{type}/{sprite}.png".format({ "type": spriteType, "sprite": spriteName }))
	if texture != null:
		$Sprite2D.texture = texture
