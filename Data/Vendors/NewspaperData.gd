extends RefCounted
class_name NewspaperData

## Authored newspaper copy per Overworld Zone (Docs/System Design/Iterative/Location
## Vendors Implementation.md, Newspaper data). It supplies only text: headline,
## editorial, per-encounter tips and general tips. Enemy compositions are never
## copied here — the report builder projects those from the shared encounter
## pools and actor data.

const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")

var zones = {
	"wild_west": {
		"zoneId": "wild_west",
		"headline": "Raiders Work the Wild West Caches",
		"editorial": "Travellers out of the Wild West tell the same story: armed crews are stripping the cache lines and moving before the law can answer. They work in numbers, they know the trails, and they do not wait for dark any more. Keep your hands where you can see them and count the guns before you count the coin.",
		"generalTips": [
			"Everything in a gang dies easier than the gang does: thin them before you get surrounded.",
			"Gunshot wounds add up. Break line of sight and let your wounds clot.",
			"Watch the turn order strip; being last in the round is how a graze becomes a funeral.",
		],
		"encounterTips": {
			"WildWestRaiders": [
				"Three of them, and all three close the distance on their own turn.",
				"Each raider carries a light revolver, so cover and focus fire end them quickly.",
			],
			"WildWestRaiderCamp": [
				"A full camp means four separate attackers, so expect to be outnumbered early.",
				"Raiders shoot from every column: break their formation before they surround you.",
			],
		},
	},
	"kipley_wilds": {
		"zoneId": "kipley_wilds",
		"headline": "Masked Bandits Waylay the Pine Roads",
		"editorial": "The pines have kept their quiet, but the roads through them have not. Hold-up crews work the treeline now: rifles from the deep columns, a taunting bull up front, and somebody in the back who dusts your eyes and your cylinder. Travel armed, travel together, and shoot the marks off you first.",
		"generalTips": [
			"Their guard loves the back columns: a rifle reaches anywhere, so closing distance does not shake him.",
			"Poison and marks stack quietly. Cleanse before you trade shots, not after.",
			"When a big man walks to the front and dares you to shoot, the whisperer behind him is the real problem.",
		],
		"encounterTips": {
			"KipleyWildsPatrol": [
				"Three revolvers, no tricks: they shoot sharp and duck when hurt.",
				"Each carries one paregoric, so a wounded Pistolero can undo your best shot.",
			],
			"KipleyWildsWaylay": [
				"Two pistols keep your front busy while the guard marks and poisons from column three.",
				"His Cylinder Drop rattles your shots; reload beats fighting a dead cylinder.",
			],
			"KipleyWildsStandoff": [
				"The bulldozer taunts and hardens his Sand — aim around him or pierce him.",
				"The rider spurs his own shots through armor; drop him before he settles in.",
				"The whisperer weakens and poisons from the rear; she barely fights, so she dies last or first, your choice.",
			],
		},
	},
	"cassidy_hills": {
		"zoneId": "cassidy_hills",
		"headline": "Claim Jumpers Work the Silver Switchbacks",
		"editorial": "The hills above Twin Creek have gone quiet in the wrong way. Crews that pay their dues are finding their sluices stripped and their shafts caved, and nobody has seen the men who do it. They keep to the high ground, they know every switchback, and they shoot like they have been waiting for company. Travel the low road where you can, and do not walk into a cut with your hands full.",
		"generalTips": [
			"Their guard holds the high columns; a rifle reaches down the whole slope, so cover buys you less than you think.",
			"Poison and marks work quietly in the thin air. Cleanse early, not when the fight turns.",
			"Nothing worth having out here is lying loose. If the ground looks picked over, look up.",
		],
		"encounterTips": {
			"CassidyHillsPatrol": [
				"Three revolvers and no tricks: they shoot sharp and duck behind the rocks when hurt.",
				"Each carries one paregoric, so a wounded hill Pistolero can undo your best shot.",
			],
			"CassidyHillsWaylay": [
				"Two pistols keep your front busy while the guard marks and poisons from column three.",
				"His Cylinder Drop rattles your shots; reload beats fighting a dead cylinder.",
			],
			"CassidyHillsStandoff": [
				"The bulldozer plants himself on the mine road and hardens his Sand — aim around him or pierce him.",
				"The rider spurs his own shots through armor; drop him before he settles on the switchback.",
				"The whisperer weakens and poisons from the rear; she barely fights, so she dies last or first, your choice.",
			],
		},
	},
	"oakley_peak": {
		"zoneId": "oakley_peak",
		"headline": "Mountain Crews Hold the Snowline Pass",
		"editorial": "The high passes above Oakley Peak have become a toll road for anyone who is not carrying enough guns. Crews work the ridge in shifts: rifles over the snowline, a bruiser planted where the road narrows, and a whisperer waiting behind them. The weather is not on your side, and neither is the ground.",
		"generalTips": [
			"Their guard takes the high columns; a rifle reaches down the whole pass, so cover buys you less than you think.",
			"Poison and marks linger in the cold. Cleanse early, not when the fight turns.",
			"If the road is blocked, count the rifles before you count the coin.",
		],
		"encounterTips": {
			"OakleyPeakPatrol": [
				"Three revolvers and no tricks: they shoot sharp and duck behind the rocks when hurt.",
				"Each carries one paregoric, so a wounded mountain Pistolero can undo your best shot.",
			],
			"OakleyPeakWaylay": [
				"Two pistols keep your front busy while the ridge guard marks and poisons from column three.",
				"His Cylinder Drop rattles your shots; reload beats fighting a dead cylinder.",
			],
			"OakleyPeakStandoff": [
				"The bulldozer plants himself in the pass and hardens his Sand — aim around him or pierce him.",
				"The rider spurs his own shots through armor; drop him before he settles on the ridge.",
				"The whisperer weakens and poisons from the rear; she barely fights, so she dies last or first, your choice.",
			],
		},
	},
	"urie_prairie": {
		"zoneId": "urie_prairie",
		"headline": "Dust Road Gangs Charge a Toll",
		"editorial": "The open routes across Urie Prairie have always been lonely, but they are no longer free. Gangs are stringing rope across the dust roads and calling it a toll, with rifles in the shade and a bruiser waiting for anyone who argues. Keep water close, keep your rifle closer, and do not stop where the road narrows.",
		"generalTips": [
			"Their guard works the back columns where the ground is clear; a rifle still reaches the whole road, so cover buys you less than you think.",
			"Poison and marks linger under the prairie sun. Cleanse early, not when the fight turns.",
			"If the road is roped off, count the rifles before you count the coin.",
		],
		"encounterTips": {
			"UriePrairiePatrol": [
				"Three revolvers and no tricks: they shoot sharp and duck behind the wagon ruts when hurt.",
				"Each carries one paregoric, so a wounded prairie Pistolero can undo your best shot.",
			],
			"UriePrairieWaylay": [
				"Two pistols keep your front busy while the prairie guard marks and poisons from column three.",
				"His Cylinder Drop rattles your shots; reload beats fighting a dead cylinder.",
			],
			"UriePrairieStandoff": [
				"The bulldozer plants himself on the dust road and hardens his Sand — aim around him or pierce him.",
				"The rider spurs his own shots through armor; drop him before he settles in the open.",
				"The whisperer weakens and poisons from the rear; she barely fights, so she dies last or first, your choice.",
			],
		},
	},
	"tillhill_marsh": {
		"zoneId": "tillhill_marsh",
		"headline": "Causeway Gangs Rule the Tillhill Reeds",
		"editorial": "The causeways through Tillhill Marsh have become a toll road for anyone who wants to keep dry. Crews drag cypress trunks across the narrow crossings, wait in the reeds, and charge by the rifle. Between the fog, the mud and the men who know both, every crossing is a gamble.",
		"generalTips": [
			"Their guard takes the high reeds along the causeway; a rifle reaches the whole crossing, so cover buys you less than you think.",
			"Poison and marks linger in the damp air. Cleanse early, not when the fight turns.",
			"If the causeway is blocked, count the rifles before you count the coin.",
		],
		"encounterTips": {
			"TillhillMarshPatrol": [
				"Three revolvers and no tricks: they shoot sharp and duck into the reeds when hurt.",
				"Each carries one paregoric, so a wounded marsh Pistolero can undo your best shot.",
			],
			"TillhillMarshWaylay": [
				"Two pistols keep your front busy while the marsh guard marks and poisons from column three.",
				"His Cylinder Drop rattles your shots; reload beats fighting a dead cylinder.",
			],
			"TillhillMarshStandoff": [
				"The bulldozer plants himself across the causeway and hardens his Sand — aim around him or pierce him.",
				"The rider spurs his own shots through armor; drop him before he settles in the reeds.",
				"The whisperer weakens and poisons from the rear; she barely fights, so she dies last or first, your choice.",
			],
		},
	},
}


func hasZone(zoneId: String) -> bool:
	return zones.has(zoneId)


## Deep copy of one Zone's copy, or empty when nothing is authored for it.
func getZone(zoneId: String) -> Dictionary:
	if !zones.has(zoneId):
		return {}
	return zones[zoneId].duplicate(true)


func getHeadline(zoneId: String) -> String:
	return str(getZone(zoneId).get("headline", ""))


func getEditorial(zoneId: String) -> String:
	return str(getZone(zoneId).get("editorial", ""))


func getGeneralTips(zoneId: String) -> Array:
	var tips = getZone(zoneId).get("generalTips", [])
	return tips.duplicate() if tips is Array else []


## Authored per-encounter tips, keyed by encounter file basename.
func getEncounterTips(zoneId: String, encounterId: String) -> Array:
	var tips = getZone(zoneId).get("encounterTips", {}).get(encounterId, [])
	return tips.duplicate() if tips is Array else []


## Validates the authored copy. zoneCatalog enforces canonical Zone ids;
## encounterPools, when provided, rejects tips attached to an encounter the
## Zone's shared pool does not publish.
func validate(zoneCatalog = null, encounterPools = null) -> Array:
	var errors = []
	var catalog = zoneCatalog if zoneCatalog != null else ZoneCatalogScript.new()
	for zoneId in zones:
		var zone = zones[zoneId]
		var prefix := "newspaper '%s'" % zoneId
		if !(zone is Dictionary):
			errors.append("%s must be a Dictionary" % prefix)
			continue
		if str(zone.get("zoneId", "")) != zoneId:
			errors.append("%s: zoneId must match its key" % prefix)
		if !catalog.hasZone(zoneId):
			errors.append("%s: unknown Overworld Zone id" % prefix)
		if str(zone.get("headline", "")) == "":
			errors.append("%s: missing headline" % prefix)
		if str(zone.get("editorial", "")) == "":
			errors.append("%s: missing editorial" % prefix)
		errors.append_array(_validateTips(prefix + " generalTips", zone.get("generalTips", [])))
		var encounterTips = zone.get("encounterTips", {})
		if !(encounterTips is Dictionary):
			errors.append("%s: encounterTips must be a Dictionary" % prefix)
			continue
		var published := {}
		if encounterPools != null:
			for entry in encounterPools.getPublicEntries(zoneId):
				published[str(entry.get("encounter", "")).get_file().get_basename()] = true
		var shared: Dictionary = encounterTips
		for encounterId in shared:
			errors.append_array(_validateTips("%s tips for '%s'" % [prefix, encounterId], shared[encounterId]))
			if encounterPools != null and !published.has(str(encounterId)):
				errors.append("%s: tips reference encounter '%s' that the Zone pool does not publish" % [prefix, encounterId])
	return errors


func _validateTips(prefix: String, tips) -> Array:
	var errors = []
	if !(tips is Array):
		errors.append("%s must be an Array" % prefix)
		return errors
	for index in tips.size():
		if typeof(tips[index]) != TYPE_STRING or str(tips[index]).strip_edges() == "":
			errors.append("%s entry %d must be a non-empty String" % [prefix, index])
	return errors