extends TextureRect

const CHIP_TEXTURES := {
	1: preload("res://Assets/Cards/ChipRed.png"),
	5: preload("res://Assets/Cards/ChipBlue.png"),
	10: preload("res://Assets/Cards/ChipGreen.png"),
	25: preload("res://Assets/Cards/ChipYellow.png"),
	50: preload("res://Assets/Cards/ChipPink.png"),
	100: preload("res://Assets/Cards/ChipPurple.png"),
}

var value := 1


## @param chipValue int chip denomination represented by this sprite
func init(chipValue: int = 1) -> void:
	value = maxi(1, chipValue)
	texture = CHIP_TEXTURES.get(value, CHIP_TEXTURES[1])
