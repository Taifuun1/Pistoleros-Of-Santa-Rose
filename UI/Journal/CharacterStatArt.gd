extends RefCounted
class_name CharacterStatArt

const FALLBACK_PATH = "res://Assets/Icons/PlaceholderIcon.png"
const FALLBACK = preload("res://Assets/Icons/PlaceholderIcon.png")
const STAT_ICON_PATHS = {
	"maxHp": "res://Assets/Icons/HP.png",
	"stats.sixShootin": "res://Assets/Icons/SixShootinIcon.png",
	"stats.highTailin": "res://Assets/Icons/HighTailinIcon.png",
	"stats.taffyin": "res://Assets/Icons/TaffyinIcon.png",
	"stats.damage.lead.revolver": "res://Assets/Icons/RevolverIcon.png",
	"stats.damage.lead.rifle": "res://Assets/Icons/RifleIcon.png",
	"stats.damage.lead.shotgun": "res://Assets/Icons/ShotgunIcon.png",
	"stats.damage.explosive.gunpowder": "res://Assets/Stats/Gunpowder.png",
	"stats.damage.explosive.liquid": "res://Assets/Stats/Liquid.png",
	"stats.damage.explosive.shrapnel": "res://Assets/Stats/Shrapnel.png",
	"stats.damage.lasso": "res://Assets/Stats/Lasso.png",
	"stats.defense.style": "res://Assets/Stats/Style.png",
	"stats.defense.sand": "res://Assets/Stats/Sand.png",
	"stats.resistances.bleed": "res://Assets/Stats/Bleed.png",
	"stats.resistances.poison": "res://Assets/Stats/Poison.png",
	"weapon.weapon": "res://Assets/Stats/WeaponFamily.png",
	"weapon.baseDamage": "res://Assets/Stats/WeaponDamage.png",
	"beltSpace": "res://Assets/Stats/BeltSpace.png",
}


static func pathForStatPath(path: String) -> String:
	return str(STAT_ICON_PATHS.get(path, FALLBACK_PATH))


static func textureForStatPath(path: String) -> Texture2D:
	var iconPath := pathForStatPath(path)
	if ResourceLoader.exists(iconPath):
		return load(iconPath)
	return FALLBACK
