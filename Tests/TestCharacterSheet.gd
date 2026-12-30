extends SceneTree

## Headless validation for the Journal Character tab's read model
## (Docs/System Design/Journal/Character.md).
## Run with: godot --headless --script res://Tests/TestCharacterSheet.gd

const CharacterStatCalculatorScript = preload("res://Globals/CharacterStatCalculator.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const PartyScript = preload("res://Globals/Party.gd")
const CharacterStatArtScript = preload("res://UI/Journal/CharacterStatArt.gd")
const CharacterTabScene = preload("res://UI/Journal/Tabs/CharacterTab.tscn")

var failures = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var calculator = CharacterStatCalculatorScript.new()
	testStatCatalog(calculator)
	testStatContributionParity(calculator)
	testDerivedStatDecisions(calculator)
	testUnavailableValuesAndLegacyWeapon(calculator)
	testNoPersistentKnockout(calculator)
	testPartySnapshot()
	testNotifications()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func testStatCatalog(calculator) -> void:
	print("--- Calculator: full ordered catalog and Base/Effective values ---")
	var member = _member()
	var classData = _classes().Gunslinger
	var sheet = calculator.projectCharacter(member, classData)
	var effective = calculator.calculate(member, classData)
	_check(sheet.statRows.size() == 18, "the catalog has exactly 18 rows, got %d" % sheet.statRows.size())
	_check(_groups(sheet) == [
		"Vitality", "Core", "Core", "Core", "Lead", "Lead", "Lead",
		"Explosive", "Explosive", "Explosive", "Offense", "Defense", "Defense",
		"Resistances", "Resistances", "Weapon", "Weapon", "Loadout",
	], "groups follow the documented display order")
	_check(int(sheet.hp) == 15 and int(sheet.mxHp) == 15, "HP equals effective MxHP outside Shootouts")
	_check(int(sheet.mxHp) == int(effective.mxHp), "sheet MxHP matches calculate()")
	_check(_value(sheet, "mxHp", "base") == 12, "Base MxHP is the stored value without gear/injury")
	_check(_value(sheet, "mxHp", "effective") == 15, "Effective MxHP includes gear and injury")
	_check(_value(sheet, "stats.sixShootin", "base") == 3 and _value(sheet, "stats.sixShootin", "effective") == 3, "Six Shootin' stays unchanged")
	_check(_value(sheet, "stats.highTailin", "base") == 6 and _value(sheet, "stats.highTailin", "effective") == 7, "weapon High Tailin' appears only as Effective")
	_check(_value(sheet, "stats.taffyin", "effective") == 2, "Taffyin' projects from member stats")
	_check(_value(sheet, "stats.damage.lead.rifle", "effective") == 1, "Lead family stats are visible")
	_check(_value(sheet, "stats.damage.explosive.shrapnel", "effective") == 3, "class Explosive base is included in Effective")
	_check(_value(sheet, "stats.damage.lasso", "effective") == 0, "Lasso is part of the catalog")
	_check(_value(sheet, "stats.defense.style", "base") == 3 and _value(sheet, "stats.defense.style", "effective") == 6, "Base/Effective Style include Taffyin' and gear: %s/%s" % [_value(sheet, "stats.defense.style", "base"), _value(sheet, "stats.defense.style", "effective")])
	_check(_value(sheet, "stats.defense.sand", "base") == 1 and _value(sheet, "stats.defense.sand", "effective") == 3, "gear Sand adds to Effective")
	_check(_row(sheet, "stats.resistances.bleed").format == "percent" and _value(sheet, "stats.resistances.bleed", "effective") == 0.0, "resistances use whole-percentage formatting")
	_check(_value(sheet, "weapon.weapon", "base") == "" and _value(sheet, "weapon.weapon", "effective") == "rifle", "canonical members have no Base weapon and an Effective rifle")
	_check(_value(sheet, "weapon.baseDamage", "base") == 0 and _value(sheet, "weapon.baseDamage", "effective") == 9, "weapon damage includes only the matching family affix")
	_check(_value(sheet, "beltSpace", "base") == 1 and _value(sheet, "beltSpace", "effective") == 2, "belt Base/Effective include class plus equipment")

	print("\n--- Calculator: modifier provenance and order ---")
	var kinds = _modifierKinds(sheet)
	_check(kinds == ["injury", "class", "equipment", "equipment", "equipment"], "modifiers are injury, class, then canonical equipment")
	var injury = sheet.modifiers[0]
	_check(injury.effects[0].path == "mxHp" and int(injury.effects[0].amount) == -1, "injury reports the MxHP penalty")
	_check(str(injury.detail).contains("Town entry"), "injury explains recovery without exposing internal rates")
	var classModifier = sheet.modifiers[1]
	_check(classModifier.sourceId == "Gunslinger" and classModifier.effects[0].path == "stats.damage.explosive.gunpowder" and int(classModifier.effects[0].amount) == 2, "class Explosive is attributed to each Explosive path")
	_check(_value(sheet, "stats.damage.explosive.gunpowder", "effective") == 3, "class Explosive base is included in Effective")
	var weaponModifier = sheet.modifiers[2]
	_check(weaponModifier.slot == "weapon" and weaponModifier.name == "Test Weapon", "weapon modifier carries its slot and name")
	_check(weaponModifier.effects.size() == 2 and weaponModifier.effects[0].path == "stats.highTailin" and int(weaponModifier.effects[0].amount) == 1, "weapon core stat is listed")
	_check(weaponModifier.effects[1].path == "weapon.baseDamage" and int(weaponModifier.effects[1].amount) == 5, "only the matching family damage affix is listed")
	var dusterModifier = sheet.modifiers[3]
	_check(dusterModifier.effects.size() == 4, "duster lists its supported affixes only")
	_check(_effectPaths(dusterModifier) == ["stats.defense.style", "stats.defense.sand", "mxHp", "stats.damageTakenReduction"], "duster effect order is deterministic")
	_check(!_allEffectPaths(sheet).has("stats.mxEn") and !_allEffectPaths(sheet).has("stats.turnOrder"), "excluded affixes are not presented as active")
	_check(sheet.modifiers[4].slot == "belt" and sheet.modifiers[4].effects[0].path == "beltSpace", "belt space is a supported equipment modifier")

	print("\n--- Calculator: purity and no shared mutable state ---")
	var beforeHigh = member.stats.highTailin
	var beforeWeapon = member.equipment.weapon.stats.rifleDamage
	sheet.statRows[0]["base"] = 999
	sheet.modifiers[0].effects[0]["amount"] = 999
	var second = calculator.projectCharacter(member, _classes().Gunslinger)
	_check(_value(second, "mxHp", "base") == 12 and int(second.modifiers[0].effects[0].amount) == -1, "each projection is a fresh deep copy")
	_check(member.stats.highTailin == beforeHigh and member.equipment.weapon.stats.rifleDamage == beforeWeapon, "projection never mutates the source member")

func testStatContributionParity(calculator) -> void:
	print("\n--- Calculator: per-stat contribution provenance and art ---")
	var member = _member()
	member.equipment.duster.stats["negativeEffectPotencyReduction"] = 25
	var memberBefore = member.duplicate(true)
	var sheet = calculator.projectCharacter(member, _classes().Gunslinger)
	var expected = calculator.calculate(member, _classes().Gunslinger)
	_check(member == memberBefore, "contribution projection never mutates the source member")
	_check(_value(sheet, "mxHp", "base") == 12 and _value(sheet, "mxHp", "effective") == 15, "MxHP Base/Effective stay unchanged after adding contributions")
	_check(_value(sheet, "stats.highTailin", "base") == 6 and _value(sheet, "stats.highTailin", "effective") == 7, "core Base/Effective stay unchanged")
	_check(_value(sheet, "weapon.baseDamage", "base") == 0 and _value(sheet, "weapon.baseDamage", "effective") == 9, "weapon damage Base/Effective stay unchanged")
	_check(_value(sheet, "weapon.weapon", "base") == "" and _value(sheet, "weapon.weapon", "effective") == "rifle", "weapon family stays unchanged")
	_check(_value(sheet, "stats.resistances.bleed", "base") == 0.0 and _value(sheet, "stats.resistances.bleed", "effective") == 0.25, "resistance Effective adds fractional potency")
	for row in sheet.statRows:
		_check(row.has("contributions") and row.contributions is Array, "every stat row carries a contributions array: %s" % str(row.get("path", "")))
		if str(row.get("format", "")) != "text" and row.base != null and row.effective != null:
			var total = float(row.base)
			var additive := true
			for contribution in row.contributions:
				if str(contribution.format) == "text":
					additive = false
					break
				total += float(contribution.amount)
			if additive:
				var expectedDelta: float = float(row.effective) - float(row.base)
				var contributionDelta: float = total - float(row.base)
				_check(is_equal_approx(contributionDelta, expectedDelta), "contributions explain Base to Effective for %s (%s vs %s)" % [row.path, contributionDelta, expectedDelta])

	var mxHp = _row(sheet, "mxHp")
	_check(_contributionKinds(mxHp) == ["injury", "equipment"], "MxHP lists injury before equipment, got %s" % str(_contributionKinds(mxHp)))
	_check(str(mxHp.contributions[0].name) == "Journey injury" and int(mxHp.contributions[0].amount) == -1 and str(mxHp.contributions[0].detail).contains("Town entry"), "MxHP injury contribution carries its signed amount and recovery detail")
	_check(str(mxHp.contributions[1].name) == "Test Duster" and int(mxHp.contributions[1].amount) == 4, "MxHP equipment contribution names the duster")
	var high = _row(sheet, "stats.highTailin")
	_check(high.contributions.size() == 1 and str(high.contributions[0].name) == "Test Weapon" and int(high.contributions[0].amount) == 1, "High Tailin' maps its equipment modifier to the row")
	var style = _row(sheet, "stats.defense.style")
	_check(style.contributions.size() == 1 and int(style.contributions[0].amount) == 3, "Style maps its equipment modifier to the row")
	var sand = _row(sheet, "stats.defense.sand")
	_check(sand.contributions.size() == 1 and int(sand.contributions[0].amount) == 2, "Sand maps its equipment modifier to the row")
	var bleed = _row(sheet, "stats.resistances.bleed")
	_check(bleed.contributions.size() == 1 and str(bleed.contributions[0].format) == "percent" and is_equal_approx(float(bleed.contributions[0].amount), 0.25), "Bleed resistance contribution stays fractional with percent format")
	var poison = _row(sheet, "stats.resistances.poison")
	_check(poison.contributions.size() == 1 and str(poison.contributions[0].format) == "percent" and is_equal_approx(float(poison.contributions[0].amount), 0.25), "Poison resistance contribution stays fractional with percent format")
	var dusterModifier = sheet.modifiers[3]
	_check(dusterModifier.effects[4].path == "stats.resistances.bleed" and str(dusterModifier.effects[4].format) == "percent" and is_equal_approx(float(dusterModifier.effects[4].amount), 0.25), "persistent modifier display receives normalized resistance units")
	var weaponDamage = _row(sheet, "weapon.baseDamage")
	_check(_contributionKinds(weaponDamage) == ["equipment", "weapon"], "weapon damage lists the matching affix then weapon base, got %s" % str(_contributionKinds(weaponDamage)))
	_check(int(weaponDamage.contributions[0].amount) == 5 and int(weaponDamage.contributions[1].amount) == 4 and str(weaponDamage.contributions[1].name) == "Test Weapon", "weapon damage includes both family affix and equipped base damage")
	var weaponFamily = _row(sheet, "weapon.weapon")
	_check(weaponFamily.contributions.size() == 1 and _contributionKinds(weaponFamily) == ["weapon"] and str(weaponFamily.contributions[0].format) == "text" and str(weaponFamily.contributions[0].amount) == "rifle", "weapon family has an explicit text replacement source")
	var belt = _row(sheet, "beltSpace")
	_check(belt.contributions.size() == 1 and int(belt.contributions[0].amount) == 1 and str(belt.contributions[0].name) == "Test Belt", "belt space maps its equipment contribution")
	var second = calculator.projectCharacter(member, _classes().Gunslinger)
	_check(_row(second, "weapon.baseDamage").contributions == weaponDamage.contributions and _row(second, "mxHp").contributions == mxHp.contributions, "contribution order and contents are deterministic across projections")
	_check(_value(sheet, "mxHp", "effective") == int(expected.mxHp), "contribution additions leave calculate() parity intact")

	var legacy = {
		"hp": 12, "baseMaxHp": 12, "injuryDamage": 0, "injuryRate": 4,
		"stats": { "sixShootin": 3, "highTailin": 6, "taffyin": 2 },
		"weapon": { "type": "lead", "weapon": "revolver", "baseDamage": 3 },
	}
	var legacySheet = calculator.projectCharacter(legacy, _classes().Gunslinger)
	_check(_row(legacySheet, "weapon.weapon").contributions.is_empty() and _row(legacySheet, "weapon.baseDamage").contributions.is_empty(), "legacy weapons keep Base values without duplicate weapon contributions")

	var tab = CharacterTabScene.instantiate()
	for specValue in CharacterStatCalculatorScript.STAT_ROWS:
		var spec = specValue as Dictionary
		var path = str(spec.path)
		_check(CharacterStatArtScript.STAT_ICON_PATHS.has(path), "every STAT_ROWS path has explicit stat art: %s" % path)
		_check(ResourceLoader.exists(CharacterStatArtScript.pathForStatPath(path)), "stat art file exists for %s" % path)
		_check(CharacterStatArtScript.textureForStatPath(path) != null, "stat art resolves for %s" % path)
		_check(CharacterStatArtScript.textureForStatPath(path) != CharacterStatArtScript.FALLBACK, "known stat paths do not silently use fallback art: %s" % path)
		var tooltip = tab._statTooltip(_row(sheet, path))
		_check(tooltip.begins_with(str(spec.label)), "stat tooltip starts with the stat name for %s" % path)
		_check(tooltip.contains("Base:") and tooltip.contains("Effective:"), "stat tooltip includes Base and Effective for %s" % path)
		_check(CharacterStatArtScript.textureForStatPath(path).get_size() == Vector2(12, 12), "stat art uses a native 12x12 texture: %s" % path)
	var highTooltip = tab._statTooltip(high)
	_check(highTooltip == "High Tailin'\nBase: 6\nEffective: 7\nTest Weapon: +1", "stat tooltip matches the documented layout, got:\n%s" % highTooltip)
	var bleedTooltip = tab._statTooltip(bleed)
	_check(bleedTooltip.contains("Base: 0%") and bleedTooltip.contains("Effective: 25%") and bleedTooltip.contains("Test Duster: +25%"), "resistance tooltip formats fractional Base, Effective and contribution as percentages: %s" % bleedTooltip)
	var weaponTooltip = tab._statTooltip(weaponDamage)
	_check(weaponTooltip.contains("Test Weapon: +5") and weaponTooltip.contains("Test Weapon: +4"), "weapon damage tooltip shows affix and base sources: %s" % weaponTooltip)
	var familyTooltip = tab._statTooltip(weaponFamily)
	_check(familyTooltip.contains("Base: None") and familyTooltip.contains("Effective: rifle") and familyTooltip.contains("Test Weapon: rifle"), "weapon family tooltip shows the text replacement source: %s" % familyTooltip)
	var lassoTooltip = tab._statTooltip(_row(sheet, "stats.damage.lasso"))
	_check(lassoTooltip.contains("No persistent modifiers"), "an unmodified stat tooltip says No persistent modifiers")
	var sparse = calculator.projectCharacter({ "hp": 5, "stats": {}, "equipment": {} }, {})
	var unavailable = _row(sparse, "beltSpace")
	var unavailableTooltip = tab._statTooltip(unavailable)
	_check(unavailableTooltip.contains("Base: —") and unavailableTooltip.contains("Effective: —"), "unavailable stat tooltip keeps em dashes instead of fabricating zeroes: %s" % unavailableTooltip)
	_check(CharacterStatArtScript.textureForStatPath("unknown.path") == CharacterStatArtScript.FALLBACK, "unknown stat paths use the explicit fallback art")
	tab.free()


func testDerivedStatDecisions(calculator) -> void:
	print("\n--- Phase 1: D-01/D-02/D-07 derived stats and D-09 Event provenance ---")
	_check(CharacterStatCalculatorScript.lead_value(5) == 2, "fractional Six Shootin' floors Lead")
	_check(CharacterStatCalculatorScript.lead_value(4) == 2, "exact Six Shootin' maps two-for-one")
	_check(CharacterStatCalculatorScript.lead_value(1) == 0, "minimum Six Shootin' can yield zero Lead")
	_check(CharacterStatCalculatorScript.style_value(2, 5) == 4, "fractional Taffyin' floors Style")
	_check(CharacterStatCalculatorScript.style_value(2, 3) == 3, "Taffyin' three adds one Style")
	_check(CharacterStatCalculatorScript.style_value(1, 1) == 1, "minimum Taffyin' adds zero Style")
	_check(CharacterStatCalculatorScript.style_value(2, 1) == 2, "negative-capable Base Style stays intact")
	_check(CharacterStatCalculatorScript.sand_value(1, { "defense": { "sand": 2 } }) == 3, "actor and class Sand add")
	_check(CharacterStatCalculatorScript.explosive_value(1, { "explosiveBase": 2 }) == 3, "actor and class Explosive add")
	_check(CharacterStatCalculatorScript.derived_stat_base("stats.defense.style", { "taffyin": 1, "defense": { "style": 2 } }, {}) == 2, "Style can remain positive when Taffyin' contributes zero")
	_check(CharacterStatCalculatorScript.style_value(-2, 1) == -2, "negative Style values are retained")
	_check(CharacterStatCalculatorScript.sand_value(-2, {}) == -2, "negative Sand values are retained")
	_check(CharacterStatCalculatorScript.lead_value(1) == 0 and CharacterStatCalculatorScript.explosive_value(-5, {}) == 0, "Lead and Explosive floor at zero")

	var member = _member()
	member.stats.damage.lead.rifle = 99
	member.equipment.weapon.stats.rifleDamage = 0
	member.equipment.weapon.baseDamage = 0
	var classData = { "name": "Gunslinger", "beltSpace": 1, "explosiveBase": 2, "defense": { "sand": 2 } }
	var sheet = calculator.projectCharacter(member, classData)
	_check(_value(sheet, "stats.damage.lead.rifle", "base") == 1 and _value(sheet, "stats.damage.lead.rifle", "effective") == 1, "authored Lead is ignored; Six Shootin' derives all Lead families")
	_check(_value(sheet, "stats.defense.style", "base") == 3 and _value(sheet, "stats.defense.style", "effective") == 6, "Base includes intrinsic derivation and Effective adds direct gear: %s/%s" % [_value(sheet, "stats.defense.style", "base"), _value(sheet, "stats.defense.style", "effective")])
	_check(_value(sheet, "stats.defense.sand", "base") == 3 and _value(sheet, "stats.defense.sand", "effective") == 5, "Base includes class Sand and Effective adds gear: %s/%s" % [_value(sheet, "stats.defense.sand", "base"), _value(sheet, "stats.defense.sand", "effective")])
	_check(_value(sheet, "stats.damage.explosive.gunpowder", "base") == 3 and _value(sheet, "stats.damage.explosive.gunpowder", "effective") == 3, "Base and Effective include class Explosive once")

	var events = [
		{ "stat": "sixShootin", "amount": 5, "definition_id": "steady_hands", "instance_id": "event:1", "remaining_shootouts": 2 },
		{ "stat": "damage.lead.revolver", "amount": 2, "definition_id": "steady_hands", "instance_id": "event:1", "remaining_shootouts": 2 },
		{ "stat": "taffyin", "amount": 2, "definition_id": "reinvigorated", "instance_id": "event:2", "remaining_shootouts": 4 },
	]
	var eventSheet = calculator.projectCharacter(member, classData, { "eventStatModifiers": events })
	_check(_value(eventSheet, "stats.sixShootin", "effective") == 8, "Event Six Shootin' modifier reaches Effective")
	_check(_value(eventSheet, "stats.damage.lead.revolver", "effective") == 6, "Lead derives from modified Six and adds direct Lead modifiers on top")
	var revolver = _row(eventSheet, "stats.damage.lead.revolver")
	_check(_contributionKinds(revolver) == ["core-derived", "event"], "Lead records converted Six Shootin' then direct Event modifier")
	_check(int(revolver.contributions[0].amount) == 3 and int(revolver.contributions[1].amount) == 2, "Lead contributions show converted +3 and direct +2")
	_check(str(revolver.contributions[0].detail).contains("Converted to"), "derived contribution explains its conversion")
	var style = _row(eventSheet, "stats.defense.style")
	_check(_value(eventSheet, "stats.defense.style", "effective") == 7, "Event Taffyin' changes effective Style, got %s" % _value(eventSheet, "stats.defense.style", "effective"))
	_check(_contributionKinds(style) == ["core-derived", "equipment"], "Style records derived core change then direct equipment, got %s" % str(_contributionKinds(style)))
	var eventModifiers = []
	for modifierValue in eventSheet.modifiers:
		if str(modifierValue.kind) == "event":
			eventModifiers.append(modifierValue)
	_check(eventModifiers.size() == 2, "active modifier section includes one row per Event instance")
	_check(eventModifiers[0].effects.size() == 2 and eventModifiers[0].shootoutsLeft == 2, "Event modifier groups its stat entries and duration")
	_check(!_contributionKinds(_row(eventSheet, "stats.highTailin")).has("event"), "Event modifier on another core stat does not leak to High Tailin'")

	var mxEventSheet = calculator.projectCharacter(member, classData, { "eventStatModifiers": [
		{ "stat": "mxHp", "amount": 3, "definition_id": "reinvigorated", "instance_id": "event:mx", "remaining_shootouts": 4 },
	] })
	_check(_value(mxEventSheet, "mxHp", "effective") == 18, "Event MxHP is added before the final journey-injury penalty")
	_check(_contributionKinds(_row(mxEventSheet, "mxHp")) == ["injury", "event", "equipment"], "MxHP provenance orders injury, Event, then equipment")

	var clampedSheet = calculator.projectCharacter(member, classData, { "eventStatModifiers": [
		{ "stat": "sixShootin", "amount": -10, "definition_id": "stung", "instance_id": "event:3", "remaining_shootouts": 4 },
	] })
	_check(_value(clampedSheet, "stats.sixShootin", "effective") == 1, "core stat floors at one after a large negative Event")
	var clampedRow = _row(clampedSheet, "stats.sixShootin")
	_check(int(clampedRow.base) + int(clampedRow.contributions[0].amount) + int(clampedRow.contributions[1].amount) == int(clampedRow.effective), "clamp contribution keeps Base-to-Effective arithmetic explainable")


func testUnavailableValuesAndLegacyWeapon(calculator) -> void:
	print("\n--- Calculator: unknown sentinels, empty data and legacy weapons ---")
	var sparse = { "hp": 5, "stats": {}, "equipment": {} }
	var sheet = calculator.projectCharacter(sparse, {})
	_check(sheet.statRows.size() == 18, "sparse members still project the full row catalog")
	_check(_value(sheet, "stats.sixShootin", "base") == 1 and _value(sheet, "stats.sixShootin", "effective") == 1, "missing core stats floor at 1")
	_check(_value(sheet, "stats.damage.lead.revolver", "effective") == 0, "Lead derives from the floored Six Shootin' base")
	_check(_value(sheet, "stats.damage.lasso", "effective") == 0, "Lasso defaults to a legitimate zero")
	_check(_value(sheet, "stats.defense.style", "base") == 0 and _value(sheet, "stats.resistances.bleed", "base") == 0.0, "missing Taffyin' and resistance defaults stay legitimate zeroes")
	_check(_value(sheet, "mxHp", "base") == 5 and _value(sheet, "mxHp", "effective") == 5, "MxHP falls back to stored hp")
	_check(_value(sheet, "weapon.weapon", "base") == "" and _value(sheet, "weapon.baseDamage", "base") == 0, "empty canonical equipment has no weapon values")
	_check(_value(sheet, "beltSpace", "base") == null and _value(sheet, "beltSpace", "effective") == null, "unknown class belt space is unavailable, not unlimited")

	var legacy = {
		"hp": 12, "baseMaxHp": 12, "injuryDamage": 0, "injuryRate": 4,
		"stats": {
			"sixShootin": 3, "highTailin": 6, "taffyin": 2,
			"damage": { "lead": { "revolver": 1, "rifle": 1, "shotgun": 1 } },
			"defense": { "style": 2, "sand": 1 },
		},
		"weapon": { "type": "lead", "weapon": "revolver", "baseDamage": 3 },
	}
	sheet = calculator.projectCharacter(legacy, _classes().Gunslinger)
	_check(_value(sheet, "weapon.weapon", "base") == "revolver" and _value(sheet, "weapon.baseDamage", "base") == 3, "legacy members preserve their Base weapon")
	_check(_value(sheet, "weapon.weapon", "effective") == "revolver" and _value(sheet, "weapon.baseDamage", "effective") == 3, "legacy Effective weapon follows the legacy weapon")
	var canonical = legacy.duplicate(true)
	canonical["equipment"] = {}
	sheet = calculator.projectCharacter(canonical, _classes().Gunslinger)
	_check(_value(sheet, "weapon.weapon", "base") == "" and _value(sheet, "weapon.baseDamage", "base") == 0, "canonical equipment ignores stale legacy Base weapon data")

	print("\n--- Calculator: HP clamping and injury thresholds ---")
	var clamped = _member()
	clamped.hp = 99
	sheet = calculator.projectCharacter(clamped, _classes().Gunslinger)
	_check(int(sheet.hp) == 15 and int(sheet.mxHp) == 15, "current HP clamps to effective MxHP")
	var below = _member()
	below.injuryDamage = 2
	sheet = calculator.projectCharacter(below, _classes().Gunslinger)
	_check(int(sheet.mxHp) == 16 and int(sheet.modifiers[0].effects[0].amount) == 0, "injury below the threshold reports no MxHP loss")
	_check(str(sheet.modifiers[0].detail) == "No MxHP lost yet", "pre-threshold injury has a distinct detail")
	var floored = _member()
	floored.injuryDamage = 200
	_check(int(calculator.projectCharacter(floored, _classes().Gunslinger).mxHp) == 1, "Effective MxHP floors at one")
	var clean = _member()
	clean.injuryDamage = 0
	_check(!_modifierKinds(calculator.projectCharacter(clean, _classes().Gunslinger)).has("injury"), "no injury modifier without journey damage")

func testNoPersistentKnockout(calculator) -> void:
	print("\n--- Calculator: no persistent knockout modifiers ---")
	var member = _member()
	member.injuryDamage = 0
	member["knockoutDebuffs"] = [
		{ "stat": "sixShootin", "amount": -1, "shootoutsLeft": 3 },
		{ "stat": "highTailin", "amount": -2, "shootoutsLeft": 3 },
	]
	var sheet = calculator.projectCharacter(member, _classes().Gunslinger)
	_check(_value(sheet, "stats.sixShootin", "effective") == 3, "knockout fields no longer change effective stats")
	_check(!_modifierKinds(sheet).has("knockout"), "no knockout modifier kind is projected")

func testPartySnapshot() -> void:
	print("\n--- Party: character availability and snapshot ---")
	var party = _party()
	_check(party.isCharacterDataAvailable(), "configured character data is available")
	_check(!party.isInventoryDataAvailable(), "character availability does not require inventory data")
	var snapshot = party.getCharacterJournalSnapshot()
	_check(int(snapshot.level) == 1 and snapshot.members.size() == 1, "snapshot carries level and members")
	var walker = snapshot.members[0]
	_check(walker.key == "Walker Langley" and walker.actorName == "Walker Langley", "stable member identity is projected")
	_check(walker.characterClass == "Gunslinger" and !walker.downed, "class and downed state are projected")
	_check(int(walker.hp) == 12 and int(walker.mxHp) == 12, "HP and MxHP come from the fight projection")
	_check(walker.statRows.size() == 18, "snapshot includes the full row catalog")
	_check(_modifierKinds(walker) == ["class"], "only supported persistent modifiers are included")
	_check(walker.rodeo != null and walker.rodeo.available and walker.rodeo.name == "Leaders Duck", "mixed-case Rodeo lookup resolves display metadata")
	_check(str(walker.rodeo.description).contains("Every other turn"), "Rodeo description is copied")

	print("\n--- Party: snapshot isolation and read-only registries ---")
	snapshot.members[0].statRows[0]["base"] = 999
	snapshot.members[0].modifiers[0]["effects"][0]["amount"] = 999
	snapshot.members[0].rodeo["name"] = "Mutated"
	var fresh = party.getCharacterJournalSnapshot()
	_check(_value(fresh.members[0], "mxHp", "base") == 12 and int(fresh.members[0].modifiers[0].effects[0].amount) == 2, "mutating a snapshot cannot corrupt later snapshots")
	_check(fresh.members[0].rodeo.name == "Leaders Duck", "Rodeo display metadata is deeply copied")
	party.party["Walker Langley"]["stats"]["sixShootin"] = 99
	_check(_value(fresh.members[0], "stats.sixShootin", "base") == 3, "changing Party after a snapshot cannot mutate that snapshot")

	var classes = _classes()
	var rodeos = _rodeos()
	var isolated = _party()
	isolated.configureCharacterData(classes, rodeos)
	classes.Gunslinger.beltSpace = 99
	rodeos["Leaders Duck"]["name"] = "Changed"
	var isolatedSnapshot = isolated.getCharacterJournalSnapshot()
	_check(_value(isolatedSnapshot.members[0], "beltSpace", "base") == 1, "class definitions are deep-copied during configuration")
	_check(isolatedSnapshot.members[0].rodeo.name == "Leaders Duck", "Rodeo definitions are deep-copied during configuration")
	isolated.free()

	print("\n--- Party: empty, malformed, unknown and no Rodeo states ---")
	var unknownRodeo = _party()
	unknownRodeo.party["Walker Langley"]["rodeo"] = "mystery"
	var unknownSnapshot = unknownRodeo.getCharacterJournalSnapshot()
	_check(!unknownSnapshot.members[0].rodeo.available and unknownSnapshot.members[0].rodeo.name == "mystery", "unknown Rodeo keys remain visible without hiding the sheet")
	unknownRodeo.party["Walker Langley"]["rodeo"] = null
	_check(unknownRodeo.getCharacterJournalSnapshot().members[0].rodeo == null, "empty Rodeo projects as no Rodeo")
	unknownRodeo.free()

	var empty = _party()
	empty.party = {}
	_check(empty.getCharacterJournalSnapshot().members.is_empty(), "a valid empty party returns no members")
	empty.free()

	var malformed = _party()
	malformed.party["Bad"] = null
	malformed.party["Also Bad"] = "not a member"
	var malformedSnapshot = malformed.getCharacterJournalSnapshot()
	_check(malformedSnapshot.members.size() == 1 and malformedSnapshot.members[0].key == "Walker Langley", "malformed members are skipped while valid siblings remain")
	var second = malformed.party["Walker Langley"].duplicate(true)
	second["actorName"] = "Second Member"
	malformed.party["Second Member"] = second
	var ordered = malformed.getCharacterJournalSnapshot()
	_check(ordered.members.size() == 2 and ordered.members[0].key == "Walker Langley" and ordered.members[1].key == "Second Member", "members keep authoritative Dictionary order")
	malformed.free()

	var unconfigured = PartyScript.new()
	_check(!unconfigured.isCharacterDataAvailable(), "character data is unavailable before configuration")
	_check(unconfigured.getCharacterJournalSnapshot().members.is_empty(), "unavailable character data returns no members")
	unconfigured.free()

	var independent = _party()
	var brokenCatalog = ItemCatalogScript.new()
	brokenCatalog.definitions["paregoric"]["stackLimit"] = 0
	independent.configureInventory(brokenCatalog, _classes().Gunslinger)
	_check(!independent.isInventoryDataAvailable() and independent.isCharacterDataAvailable(), "invalid inventory catalog does not disable character data")
	independent.free()
	party.free()

func testNotifications() -> void:
	print("\n--- Party: committed mutation notifications ---")
	var party = _party()
	party.configureInventory(ItemCatalogScript.new(), _classes().Gunslinger)
	party.setInventoryManagementAllowed(true)
	party.inventory = []
	party._nextInstanceNumber = 1
	var signals = []
	party.partyChanged.connect(func(key): signals.append(key))
	var added = party.addItem(_duster("Notify Duster", 4))
	_check(added.success and signals.is_empty(), "inventory-only changes do not emit partyChanged")
	var dusterId = added.acceptedInstanceIds[0]
	var result = party.equipItem("Walker Langley", dusterId)
	_check(result.success and signals == ["Walker Langley"], "successful equip emits one member notification")
	signals.clear()
	party.equipItem("Walker Langley", "missing")
	party.equipItem("Missing Member", dusterId)
	_check(signals.is_empty(), "rejected equip commands emit nothing")
	party.free()

	var fight = _party()
	signals = []
	fight.partyChanged.connect(func(key): signals.append(key))
	fight.applyFightResults({ "party": {}, "fled": false })
	_check(signals.is_empty(), "an empty, unchanged fight result emits nothing")
	fight.applyFightResults({ "party": { "Walker Langley": { "hp": 5, "injuryDamage": 2 } }, "fled": false })
	_check(signals == [""], "one fight result emits one whole-party notification")
	fight.free()

	var fleeing = _party()
	signals = []
	fleeing.partyChanged.connect(func(key): signals.append(key))
	fleeing.applyFightResults({ "party": { "Walker Langley": { "hp": 5, "injuryDamage": 0 } }, "fled": true })
	_check(signals == [""], "batched flee cost stays inside the single fight notification")
	_check(int(fleeing.party["Walker Langley"].injuryDamage) > 0, "batched flee cost still mutates injury")
	signals.clear()
	fleeing.applyFleeCost("Walker Langley")
	_check(signals == ["Walker Langley"], "standalone flee emits the member key")
	signals.clear()
	fleeing.applyFleeCost("Missing Member")
	_check(signals.is_empty(), "flee for an unknown member emits nothing")
	fleeing.free()

	var condition = _party()
	signals = []
	condition.partyChanged.connect(func(key): signals.append(key))
	condition.resetInjury()
	_check(signals.is_empty(), "a no-op town reset emits nothing")
	condition.party["Walker Langley"]["injuryDamage"] = 8
	condition.resetInjury()
	_check(signals == [""] and int(condition.party["Walker Langley"].injuryDamage) == 0, "town reset emits once after clearing injuries")
	signals.clear()
	condition.party["Walker Langley"]["injuryDamage"] = 10
	condition.reduceInjury(0)
	_check(signals.is_empty(), "non-positive camp reduction emits nothing")
	condition.reduceInjury(3)
	_check(signals == [""] and int(condition.party["Walker Langley"].injuryDamage) == 7, "camp reduction emits once")
	signals.clear()
	condition.reduceInjury(100)
	_check(signals == [""] and int(condition.party["Walker Langley"].injuryDamage) == 0, "camp reduction clamps at zero and emits once")
	signals.clear()
	condition.reduceInjury(1)
	_check(signals.is_empty(), "zero-injury camp reduction emits nothing")
	condition.money = 100
	condition.vamoose()
	_check(signals == [""] and condition.money == 50 and !condition.party["Walker Langley"].has("downed") and !condition.party["Walker Langley"].has("knockoutDebuffs"), "Vamoose emits once and creates no persistent knockout state")
	condition.free()

func _party():
	var party = PartyScript.new()
	party.configureCharacterData(_classes(), _rodeos())
	return party


func _classes() -> Dictionary:
	return {
		"Gunslinger": {
			"name": "Gunslinger",
			"beltSpace": 1,
			"explosiveBase": 2,
			"magazine": [1, 0, 1, -1],
		},
	}


func _rodeos() -> Dictionary:
	return {
		"Leaders Duck": {
			"name": "Leaders Duck",
			"description": "Every other turn, at the end of the turn, move one column backward",
			"trigger": "turn_end",
		},
	}


func _member() -> Dictionary:
	return {
		"actorName": "Test Member",
		"characterClass": "Gunslinger",
		"rodeo": "leaders duck",
		"hp": 12,
		"baseMaxHp": 12,
		"injuryDamage": 4,
		"injuryRate": 4,
		"stats": {
			"sixShootin": 3, "highTailin": 6, "taffyin": 2,
			"damage": {
				"lead": { "revolver": 1, "rifle": 1, "shotgun": 1 },
				"explosive": { "gunpowder": 1, "liquid": 1, "shrapnel": 1 },
				"lasso": 0,
			},
			"defense": { "style": 2, "sand": 1 },
			"resistances": { "bleed": 0.0, "poison": 0.0 },
		},
		"equipment": {
			"weapon": _weapon("rifle", 4, { "rifleDamage": 5, "revolverDamage": 99, "highTailin": 1 }),
			"headwear": null,
			"bandana": null,
			"duster": _duster("Test Duster", 4, { "style": 3, "sand": 2, "damageTakenReduction": 99 }),
			"belt": _belt(1),
			"trousers": null,
			"justins": null,
		},
	}


func _weapon(family: String, baseDamage: int, stats: Dictionary) -> Dictionary:
	return {
		"instanceId": "test_weapon",
		"definitionId": "test_weapon",
		"quantity": 1,
		"itemType": "weapon",
		"name": "Test Weapon",
		"baseName": "Test Weapon",
		"family": family,
		"baseDamage": baseDamage,
		"stats": stats.duplicate(true),
	}


func _duster(itemName: String, mxHp: int, extraStats := {}) -> Dictionary:
	var stats = { "style": 1, "sand": 1, "mxHp": mxHp }
	for key in extraStats:
		stats[key] = extraStats[key]
	return {
		"instanceId": "test_duster",
		"definitionId": "test_duster",
		"quantity": 1,
		"itemType": "equipment",
		"slot": "duster",
		"name": itemName,
		"baseName": itemName,
		"stats": stats,
	}


func _belt(space: int) -> Dictionary:
	return {
		"instanceId": "test_belt",
		"definitionId": "test_belt",
		"quantity": 1,
		"itemType": "equipment",
		"slot": "belt",
		"name": "Test Belt",
		"baseName": "Test Belt",
		"beltSpace": space,
		"stats": {},
	}


func _row(data: Dictionary, path: String) -> Dictionary:
	for rowValue in data.get("statRows", []):
		if rowValue is Dictionary and str(rowValue.get("path", "")) == path:
			return rowValue
	return {}


func _value(data: Dictionary, path: String, key: String):
	return _row(data, path).get(key, null)


func _groups(sheet: Dictionary) -> Array:
	var groups = []
	for row in sheet.get("statRows", []):
		groups.append(str(row.get("group", "")))
	return groups


func _modifierKinds(data: Dictionary) -> Array:
	var kinds = []
	for modifier in data.get("modifiers", []):
		kinds.append(str(modifier.get("kind", "")))
	return kinds


func _effectPaths(modifier: Dictionary) -> Array:
	var paths = []
	for effect in modifier.get("effects", []):
		paths.append(str(effect.get("path", "")))
	return paths


func _allEffectPaths(data: Dictionary) -> Array:
	var paths = []
	for modifier in data.get("modifiers", []):
		paths.append_array(_effectPaths(modifier))
	return paths


func _contributionKinds(row: Dictionary) -> Array:
	var kinds = []
	for contribution in row.get("contributions", []):
		kinds.append(str(contribution.get("kind", "")))
	return kinds


func _check(condition: bool, message: String) -> void:
	if !condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
