extends RefCounted
class_name SupplyBalance

## Authoritative Supply balance knobs, meal caps, price-tier policy and wagon
## tier effects. Design source: Docs/Supply Feature.md §§4-8 and Docs/System
## Design/Iterative/Supply Feature Implementation Plan.md §4.1.

const SUPPLY_KINDS = ["chuck", "drink", "cigarette", "girlie", "parts", "tools", "camp"]
const SUPPLY_TRACKS = ["prog", "fettle", "kilter", "none"]
const PRICE_TIERS = ["cheap", "medium", "expensive"]
const AUTO_USE_TIERS = ["cheap", "medium"]

const AUTOMATIC_TRACKS = ["prog", "fettle", "kilter"]
const PROG_KINDS = ["chuck"]
const FETTLE_KINDS = ["drink", "cigarette", "girlie"]
const KILTER_KINDS = ["parts"]

const MEAL_STAT_KEYS = [
	"mxHp", "sixShootin", "highTailin", "taffyin", "style", "sand",
	"resistances.bleed", "resistances.poison",
]
const RESISTANCE_STATS = ["resistances.bleed", "resistances.poison"]
const DRINK_STATS = ["style", "sand"]
const GIRLIE_STATS = ["damage.lead.revolver", "damage.lead.rifle", "damage.lead.shotgun"]

# Resolved automatic attrition and duration knobs.
const PROG_TILES_PER_TRIGGER := 20
const PROG_ROLL_CHANCE := 0.5
const FETTLE_ROLL_CHANCE := 0.5
const KILTER_ROLL_CHANCE := 0.5
const EMPTY_PROG_MXHP_PENALTY := 2
const EMPTY_KILTER_DAMAGE := 1
const MEAL_TILE_DURATION := 100
const MEAL_SHOOTOUT_DURATION := 4
const LEISURE_SHOOTOUT_DURATION := 1
const TOOL_REPAIR_AMOUNT := 1
const CAMP_STACK_LIMIT := 1
const CAMP_STOCK_PER_STORE_PER_TRAIL := 2
const CONSUMPTION_FEEDBACK_SECONDS := 1.0
const WAGON_SPEED_FLOOR := 0.85
const BASE_OVERWORLD_SPEED := 350.0

const CAMP_SPRITE := "res://Assets/Comestibles/Meal1.png"
const TOOLS_SPRITE := "res://Assets/Supplies/WagonParts.png"
const HUD_ICON_PATHS := {
	"prog": "res://Assets/Icons/Prog.png",
	"fettle": "res://Assets/Icons/Fettle.png",
	"kilter": "res://Assets/Icons/Kilter.png",
}

const PENALTY_PROG_STARVATION := "prog_starvation"
const PENALTY_KILTER_DAMAGE := "kilter_damage"

const MEAL_BASE_CAPS := {
	1: {
		"mxHp": 4, "sixShootin": 2, "highTailin": 2, "taffyin": 2,
		"style": 3, "sand": 3, "resistances.bleed": 10, "resistances.poison": 10,
	},
	2: {
		"mxHp": 8, "sixShootin": 4, "highTailin": 4, "taffyin": 4,
		"style": 6, "sand": 6, "resistances.bleed": 22, "resistances.poison": 22,
	},
	3: {
		"mxHp": 12, "sixShootin": 6, "highTailin": 6, "taffyin": 6,
		"style": 9, "sand": 9, "resistances.bleed": 34, "resistances.poison": 34,
	},
}
const MEAL_CAP_STEP := {
	"mxHp": 4, "sixShootin": 2, "highTailin": 2, "taffyin": 2,
	"style": 3, "sand": 3, "resistances.bleed": 12, "resistances.poison": 12,
}

const WAGON_MAX_LEVEL := 3
const WAGON_TIERS := {
	0: { "state": "Undamaged", "baseStatModifier": 0, "speedPercent": 0, "styleSandModifier": 0 },
	1: { "state": "Road-worn", "baseStatModifier": -2, "speedPercent": -5, "styleSandModifier": -3 },
	2: { "state": "Rattling", "baseStatModifier": -4, "speedPercent": -15, "styleSandModifier": -6 },
	3: { "state": "Busted", "baseStatModifier": -6, "speedPercent": -25, "styleSandModifier": -9 },
}


static func tierAllowsAutomaticUse(priceTier: String) -> bool:
	return AUTO_USE_TIERS.has(priceTier)


static func mealCapsForLevel(partyLevel: int) -> Dictionary:
	var level := maxi(1, partyLevel)
	if MEAL_BASE_CAPS.has(level):
		return (MEAL_BASE_CAPS[level] as Dictionary).duplicate(true)
	var caps: Dictionary = (MEAL_BASE_CAPS[3] as Dictionary).duplicate(true)
	var extraLevels := level - 3
	for statKey in MEAL_STAT_KEYS:
		caps[statKey] = int(caps.get(statKey, 0)) + int(MEAL_CAP_STEP.get(statKey, 0)) * extraLevels
	return caps


static func wagonTier(level: int) -> Dictionary:
	return (WAGON_TIERS[clampi(level, 0, WAGON_MAX_LEVEL)] as Dictionary).duplicate(true)


static func initialMealDuration() -> Dictionary:
	return {
		"remainingTiles": MEAL_TILE_DURATION,
		"remainingShootouts": MEAL_SHOOTOUT_DURATION,
	}
