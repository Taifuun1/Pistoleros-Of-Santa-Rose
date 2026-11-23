extends RefCounted
class_name PartyMemberArt

## Pure party portrait lookup shared by the Inventory and Character tabs
## (Docs/System Design/Journal/Character.md). Party portraits follow the
## animation naming (see Shootout/UI/TurnOrderStrip.gd): actor name without the
## turn index, capitalized without spaces, plus "Icon". Missing art falls back
## to the placeholder icon.

const ICON_PATH = "res://Assets/Icons/{actorName}Icon.png"
const FALLBACK = preload("res://Assets/Icons/PlaceholderIcon.png")


static func pathForActorName(actorName: String) -> String:
	return ICON_PATH.format({
		"actorName": actorName.rstrip("0123456789").capitalize().replace(" ", "")
	})


static func textureForActorName(actorName: String) -> Texture2D:
	var iconPath = pathForActorName(actorName)
	if ResourceLoader.exists(iconPath):
		return load(iconPath)
	return FALLBACK


## Party selector buttons are portrait-sized: the shared Button theme carries
## generous text content margins (8px top / 12px bottom), which made a 24px
## portrait sit in a visibly taller button. Keep the theme's state colours but
## pin the content margins so the button matches the portrait it presents.
static func applyPortraitButtonStyle(button: Button) -> void:
	for styleName in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style = button.get_theme_stylebox(styleName)
		if style == null:
			continue
		var compact = style.duplicate()
		compact.content_margin_left = 0
		compact.content_margin_top = 0
		compact.content_margin_right = 0
		compact.content_margin_bottom = 0
		button.add_theme_stylebox_override(styleName, compact)
