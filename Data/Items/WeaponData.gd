# Weapon base data (Docs/Weapons and affixes.md, Docs/Combat.md,
# Docs/System Design/Shootout/Cylinders.md, Positions and Targeting.md).
#
# Each base authors `baseStats` roll ranges (at least `damage`), `magazine`
# and `ranges`. `magazines`/`ranges` lookup maps are built in `_init()`:
# per-weapon id entries plus the family fallbacks below.

const FAMILY_WEAPON_TYPES = {
	"revolver": "lead",
	"rifle": "lead",
	"shotgun": "lead",
	"lasso": "lasso",
}

const FAMILY_FALLBACK_MAGAZINES = {
	"revolver": [1, -1, 0],
	"rifle": [0, 1, -1],
	"shotgun": [-1, 0, 1],
	"lasso": [1, 0, 0],
	"scratch": [0, 0, 0],
}

const FAMILY_FALLBACK_RANGES = {
	"revolver": { "actorUser": [1, 2, 3], "targets": [1, 2, 3, 4] },
	"rifle": { "actorUser": [3, 4], "targets": [1, 2, 3, 4] },
	"shotgun": { "actorUser": [1, 2, 3], "targets": [1, 2, 3] },
	"lasso": { "actorUser": [1, 2, 3, 4], "targets": [1, 2, 3] },
	"scratch": { "actorUser": [1, 2], "targets": [1, 2] },
}

## Balance placeholder: added to both ends of a weapon's base stat rolls per
## rarity tier (common +0, uncommon +1, rare +2, epic +3).
const RARITY_STAT_BONUS = { "common": 0, "uncommon": 1, "rare": 2, "epic": 3 }

const REVOLVER_RANGES = { "actorUser": [1, 2, 3], "targets": [1, 2, 3, 4] }
const RIFLE_RANGES = { "actorUser": [3, 4], "targets": [1, 2, 3, 4] }
const SHOTGUN_RANGES = { "actorUser": [1, 2, 3], "targets": [1, 2, 3] }
const LASSO_RANGES = { "actorUser": [1, 2, 3, 4], "targets": [1, 2, 3] }
const COWBOY_LASSO_DAMAGE = 3
const COWBOY_LASSO_BASE_VALUE = 35
const DEFENSE_OFFSET_DAMAGE = { "revolver": 5, "rifle": 5, "shotgun": 5 }

var weaponFamilies = {
	"revolver": [
		{"id": "colt_paterson", "name": "Colt Paterson", "sprites": ["res://Assets/Weapons/ColtPatersonRevolver.png"], "baseStats": { "damage": { "min": 2, "max": 3 } }, "magazine": [1, -1, 0], "ranges": REVOLVER_RANGES},
		{"id": "pepper_box", "name": "Pepper-box", "sprites": ["res://Assets/Weapons/Pepper-boxRevolver.png"], "baseStats": { "damage": { "min": 2, "max": 3 } }, "magazine": [0, -1, 1], "ranges": REVOLVER_RANGES},
		{"id": "colt_walker", "name": "Colt Walker", "sprites": ["res://Assets/Weapons/ColtWalkerRevolver.png"], "baseStats": { "damage": { "min": 3, "max": 5 } }, "magazine": [2, -1, 0], "ranges": REVOLVER_RANGES},
		{"id": "colt_1851_navy", "name": "Colt 1851 Navy", "sprites": ["res://Assets/Weapons/Colt1851NavyRevolver.png", "res://Assets/Weapons/ColtNavyRevolver2.png", "res://Assets/Weapons/ColtNavyRevolver3.png", "res://Assets/Weapons/ColtNavyRevolver4.png", "res://Assets/Weapons/ColtNavyWhiteHandleRevolver.png"], "baseStats": { "damage": { "min": 2, "max": 4 } }, "magazine": [1, 0, -1], "ranges": REVOLVER_RANGES},
		{"id": "remington_army", "name": "Remington Army", "sprites": ["res://Assets/Weapons/RemingtonArmyRevolver.png"], "baseStats": { "damage": { "min": 3, "max": 4 } }, "magazine": [1, -1, 1], "ranges": REVOLVER_RANGES},
		{"id": "colt_single_action_army", "name": "Colt Single Action Army", "sprites": ["res://Assets/Weapons/SingleActionRevolver.png"], "baseStats": { "damage": { "min": 4, "max": 5 } }, "magazine": [2, 0, -1], "ranges": REVOLVER_RANGES},
		{"id": "remington_1875", "name": "Remington 1875", "sprites": ["res://Assets/Weapons/Remington187545Revolver.png"], "baseStats": { "damage": { "min": 3, "max": 5 } }, "magazine": [2, -1, -1], "ranges": REVOLVER_RANGES},
		{"id": "smith_wesson", "name": "Smith & Wesson", "sprites": ["res://Assets/Weapons/Smith&WessonRevolver.png"], "baseStats": { "damage": { "min": 3, "max": 4 } }, "magazine": [1, 0, 0], "ranges": REVOLVER_RANGES},
		{"id": "bisley", "name": "Bisley", "sprites": ["res://Assets/Weapons/SingleActionBisleyRevolver.png"], "baseStats": { "damage": { "min": 3, "max": 4 } }, "magazine": [1, 1, -1], "ranges": REVOLVER_RANGES},
		{"id": "lemat", "name": "LeMat", "sprites": ["res://Assets/Weapons/LeMatRevolver.png"], "baseStats": { "damage": { "min": 4, "max": 5 } }, "magazine": [2, -1, 1], "ranges": REVOLVER_RANGES},
		# { "name": "Smith & Wesson Schofield", "sprites": ["res://Assets/Weapons/Smith&WessonSchofieldRevolver.png"] },
		# { "name": "Smith & Wesson Model 3", "sprites": ["res://Assets/Weapons/Smith&WessonModel3Revolver.png"] },
		# { "name": "Smith & Wesson Model 10", "sprites": ["res://Assets/Weapons/Smith&WessonModel10Revolver.png"] },
		{"id": "cattleman", "name": "Cattleman", "sprites": ["res://Assets/Weapons/CattlemanRevolver.png", "res://Assets/Weapons/CattlemanRevolver1.png", "res://Assets/Weapons/CattlemanRevolver2.png", "res://Assets/Weapons/CattlemanRevolver3.png", "res://Assets/Weapons/CattlemanRevolver4.png"], "baseStats": { "damage": { "min": 3, "max": 4 } }, "magazine": [1, 0, -1], "ranges": REVOLVER_RANGES, "grantedMoves": ["Sharp Shot"]},
		{"id": "colt_python", "name": "Colt Python", "sprites": ["res://Assets/Weapons/ColtPythonRevolver.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [2, 0, 0], "ranges": REVOLVER_RANGES},
		{"id": "44_magnum", "name": "44. Magnum", "sprites": ["res://Assets/Weapons/44MagnumRevolver.png", "res://Assets/Weapons/44MagnumRevolverGreyHandle.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [2, 1, -1], "ranges": REVOLVER_RANGES},
		{"id": "500_bushwhacker", "name": "500. Bushwhacker", "sprites": ["res://Assets/Weapons/500BushwhackerGreyHandle.png"], "baseStats": { "damage": { "min": 5, "max": 7 } }, "magazine": [2, 1, 0], "ranges": REVOLVER_RANGES},
		{"id": "taurus", "name": "Taurus", "sprites": ["res://Assets/Weapons/TaurusGreyHandle.png"], "baseStats": { "damage": { "min": 3, "max": 5 } }, "magazine": [1, -1, 1], "ranges": REVOLVER_RANGES},
	],
	"rifle": [
		{"id": "winchester_henry", "name": "Winchester Henry", "sprites": ["res://Assets/Weapons/WinchesterHenryRifle.png"], "baseStats": { "damage": { "min": 5, "max": 6 } }, "magazine": [0, 1, 0], "ranges": RIFLE_RANGES},
		{"id": "repeating_carbine", "name": "Repeating Carbine", "sprites": ["res://Assets/Weapons/RepeatingCarbineRifle.png"], "baseStats": { "damage": { "min": 3, "max": 5 } }, "magazine": [0, 1, -1], "ranges": RIFLE_RANGES},
		{"id": "winchester_hotchkiss", "name": "Winchester Hotchkiss", "sprites": ["res://Assets/Weapons/WinchesterHotchkissRifle.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [0, 2, -1], "ranges": RIFLE_RANGES},
		{"id": "winchester_37", "name": "Winchester 37", "sprites": ["res://Assets/Weapons/Winchester37Rifle.png"], "baseStats": { "damage": { "min": 3, "max": 4 } }, "magazine": [0, 1, -1], "ranges": RIFLE_RANGES},
		{"id": "hawken", "name": "Hawken", "sprites": ["res://Assets/Weapons/HawkenRifle.png"], "baseStats": { "damage": { "min": 4, "max": 5 } }, "magazine": [0, 2, -1], "ranges": RIFLE_RANGES},
		{"id": "sharps_1853", "name": "Sharps 1853", "sprites": ["res://Assets/Weapons/Sharps1853SportingRifle.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [0, 2, -1], "ranges": RIFLE_RANGES},
		{"id": "remington_rolling_block", "name": "Remington Rolling Block", "sprites": ["res://Assets/Weapons/RemingtonRollingBlockRifle.png"], "baseStats": { "damage": { "min": 4, "max": 5 } }, "magazine": [0, 1, -1], "ranges": RIFLE_RANGES},
		{"id": "winchester_69", "name": "Winchester 69", "sprites": ["res://Assets/Weapons/Winchester69Rifle.png"], "baseStats": { "damage": { "min": 3, "max": 5 } }, "magazine": [0, 1, 0], "ranges": RIFLE_RANGES},
		{"id": "sharps_1874", "name": "Sharps 1874", "sprites": ["res://Assets/Weapons/SharpsRifle.png"], "baseStats": { "damage": { "min": 5, "max": 7 } }, "magazine": [0, 2, 0], "ranges": RIFLE_RANGES},
		{"id": "winchester_under_barrel", "name": "Winchester Under Barrel", "sprites": ["res://Assets/Weapons/WinchesterRifleUnderbarrel.png", "res://Assets/Weapons/WinchesterRifleUnderbarrel2.png", "res://Assets/Weapons/WinchesterRifleUnderbarrel4.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [1, 0, -1], "ranges": RIFLE_RANGES},
		{"id": "winchester_wild_west", "name": "Winchester Wild West", "sprites": ["res://Assets/Weapons/WinchesterRifle.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [0, 1, 0], "ranges": RIFLE_RANGES},
		{"id": "winchester_trapper", "name": "Winchester Trapper", "sprites": ["res://Assets/Weapons/WinchesterTrapperRifle.png"], "baseStats": { "damage": { "min": 4, "max": 5 } }, "magazine": [0, 2, -1], "ranges": RIFLE_RANGES},
	],
	"shotgun": [
		{"id": "colt_1839", "name": "Colt 1839", "sprites": ["res://Assets/Weapons/Colt1839Shotgun.png"], "baseStats": { "damage": { "min": 3, "max": 5 } }, "magazine": [-1, 0, 1], "ranges": SHOTGUN_RANGES},
		{"id": "colt_1855_revolving", "name": "Colt 1855 Revolving", "sprites": ["res://Assets/Weapons/Colt1855RevolvingShotgun.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [-1, 1, 1], "ranges": SHOTGUN_RANGES},
		{"id": "ithaca_double_barrel", "name": "Ithaca Double Barrel", "sprites": ["res://Assets/Weapons/IthacaDoubleBarrel.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [-1, 0, 1], "ranges": SHOTGUN_RANGES},
		{"id": "ah_fox_double_barrel", "name": "A.H. Fox Double Barrel", "sprites": ["res://Assets/Weapons/AHFoxDoubleBarrelShotgun.png"], "baseStats": { "damage": { "min": 5, "max": 7 } }, "magazine": [-1, 0, 2], "ranges": SHOTGUN_RANGES},
		{"id": "lc_smith_hammerless", "name": "L.C. Smith Hammerless", "sprites": ["res://Assets/Weapons/LCSmithHammerlessShotgun.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [-1, 0, 1], "ranges": SHOTGUN_RANGES},
		{"id": "ww_greener", "name": "W.W. Greener", "sprites": ["res://Assets/Weapons/WWGreenerShotgun.png"], "baseStats": { "damage": { "min": 5, "max": 8 } }, "magazine": [-1, 0, 2], "ranges": SHOTGUN_RANGES},
		{"id": "ithaca_12_gauge", "name": "Ithaca 12 Gauge", "sprites": ["res://Assets/Weapons/Ithaca12Gauge.png"], "baseStats": { "damage": { "min": 4, "max": 6 } }, "magazine": [-1, 1, 1], "ranges": SHOTGUN_RANGES},
		{"id": "winchester_1887", "name": "Winchester 1887", "sprites": ["res://Assets/Weapons/Winchester1887Shotgun.png"], "baseStats": { "damage": { "min": 5, "max": 7 } }, "magazine": [-1, 0, 1], "ranges": SHOTGUN_RANGES},
		{"id": "winchester_1893", "name": "Winchester 1893", "sprites": ["res://Assets/Weapons/Winchester1893Shotgun.png"], "baseStats": { "damage": { "min": 5, "max": 7 } }, "magazine": [-1, 0, 1], "ranges": SHOTGUN_RANGES},
		{"id": "winchester_1897", "name": "Winchester 1897", "sprites": ["res://Assets/Weapons/Winchester1897Shotgun.png"], "baseStats": { "damage": { "min": 5, "max": 7 } }, "magazine": [-1, 1, 2], "ranges": SHOTGUN_RANGES},
	],
	"lasso": [
		{"id": "cowboy_lasso", "name": "Cowboy Lasso", "sprites": ["res://Assets/Weapons/ColtWalkerRevolver.png"], "baseStats": { "damage": { "min": COWBOY_LASSO_DAMAGE, "max": COWBOY_LASSO_DAMAGE } }, "magazine": [1, 0, 0], "ranges": LASSO_RANGES, "grantedMoves": ["Lasso"]},
	],
}

# Authored base value per rollable weapon id. VendorPricing requires an entry
# for every weapon definition; zero/negative values are data errors. Values are
# balance placeholders, not combat stats.
var baseValues = {
	"colt_paterson": 60,
	"pepper_box": 50,
	"colt_walker": 110,
	"colt_1851_navy": 90,
	"remington_army": 95,
	"colt_single_action_army": 130,
	"remington_1875": 125,
	"smith_wesson": 120,
	"bisley": 115,
	"lemat": 150,
	"cattleman": 100,
	"colt_python": 180,
	"44_magnum": 175,
	"500_bushwhacker": 200,
	"taurus": 140,
	"winchester_henry": 200,
	"repeating_carbine": 160,
	"winchester_hotchkiss": 190,
	"winchester_37": 120,
	"hawken": 150,
	"sharps_1853": 170,
	"remington_rolling_block": 155,
	"winchester_69": 145,
	"sharps_1874": 210,
	"winchester_wild_west": 185,
	"winchester_under_barrel": 195,
	"winchester_trapper": 165,
	"colt_1839": 140,
	"colt_1855_revolving": 180,
	"ithaca_double_barrel": 170,
	"ah_fox_double_barrel": 190,
	"lc_smith_hammerless": 185,
	"ww_greener": 210,
	"ithaca_12_gauge": 175,
	"winchester_1887": 200,
	"winchester_1893": 195,
	"winchester_1897": 205,
	"cowboy_lasso": COWBOY_LASSO_BASE_VALUE,
}


static func weaponTypeForFamily(weaponFamily: String) -> String:
	return str(FAMILY_WEAPON_TYPES.get(weaponFamily, ""))

## Lookup maps for combat: per-weapon id entries plus the family fallbacks.
var magazines = {}
var ranges = {}


func _init() -> void:
	for family in FAMILY_FALLBACK_MAGAZINES:
		magazines[family] = FAMILY_FALLBACK_MAGAZINES[family].duplicate(true)
	for family in FAMILY_FALLBACK_RANGES:
		ranges[family] = FAMILY_FALLBACK_RANGES[family].duplicate(true)
	for family in DEFENSE_OFFSET_DAMAGE:
		var shift = int(DEFENSE_OFFSET_DAMAGE[family])
		for base in weaponFamilies.get(family, []):
			if !(base is Dictionary):
				continue
			var damage = base.get("baseStats", {}).get("damage", {})
			if damage is Dictionary:
				damage["min"] = int(damage.get("min", 0)) + shift
				damage["max"] = int(damage.get("max", 0)) + shift
	for family in weaponFamilies:
		for base in weaponFamilies[family]:
			if !(base is Dictionary):
				continue
			var weaponId := str(base.get("id", ""))
			if weaponId == "":
				continue
			if base.get("magazine", null) is Array:
				magazines[weaponId] = (base["magazine"] as Array).duplicate(true)
			if base.get("ranges", null) is Dictionary:
				ranges[weaponId] = (base["ranges"] as Dictionary).duplicate(true)


## Authored base entry for a weapon id, or {} when unknown.
func getWeaponBase(weaponId: String) -> Dictionary:
	if weaponId == "":
		return {}
	for family in weaponFamilies:
		for base in weaponFamilies[family]:
			if base is Dictionary and str(base.get("id", "")) == weaponId:
				return base
	return {}
