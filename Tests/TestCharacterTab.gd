extends Node

## Scene-run validation of the Journal Character tab (Docs/System Design/Journal/
## Character.md). Uses a fake provider so rendering, states and focus
## are deterministic. Run as TestCharacterTab.tscn.

const CharacterTabScene = preload("res://UI/Journal/Tabs/CharacterTab.tscn")
const PartyMemberArtScript = preload("res://UI/Journal/PartyMemberArt.gd")
const CharacterStatArtScript = preload("res://UI/Journal/CharacterStatArt.gd")
const CharacterStatCalculatorScript = preload("res://Globals/CharacterStatCalculator.gd")
const UiTestDriver = preload("res://Tests/Support/UiTestDriver.gd")

var failures := 0
var provider: FakeProvider
var tab


class FakeProvider:
	extends Node

	signal partyChanged(memberKey: String)

	var available := true
	var snapshot: Dictionary = {}
	var snapshotCalls := 0

	func isCharacterDataAvailable() -> bool:
		return available

	func getCharacterJournalSnapshot() -> Dictionary:
		snapshotCalls += 1
		return snapshot.duplicate(true)

	var moveCalls: Array = []
	var moveFailure := ""
	var formationCalls: Array = []
	var formationFailure := ""

	func toggleActorAtFormationPosition(memberKey: String, column: int) -> Dictionary:
		formationCalls.append([memberKey, column])
		if formationFailure != "":
			return { "success": false, "reason": formationFailure }
		if !bool(snapshot.get("managementAllowed", false)):
			return { "success": false, "reason": "management_unavailable" }
		if _member(memberKey).is_empty():
			return { "success": false, "reason": "unknown_member" }
		if typeof(column) != TYPE_INT or column < 1 or column > 4:
			return { "success": false, "reason": "invalid_position" }
		var formation: Array = snapshot.get("formation", []).duplicate()
		var target := column - 1
		var previous := formation.find(memberKey)
		if previous == target:
			formation[target] = null
		else:
			if previous >= 0:
				formation[previous] = null
			formation[target] = memberKey
		var ordered := []
		for member in snapshot.get("members", []):
			if member is Dictionary:
				ordered.append(str(member.get("key", "")))
		for index in 4:
			if formation[index] == null:
				for candidate in ordered:
					if !formation.has(candidate):
						formation[index] = candidate
						break
		if formation == snapshot.get("formation", []):
			return { "success": true, "reason": "no_change", "changed": false, "memberKey": memberKey }
		snapshot["formation"] = formation
		emitPartyChanged("")
		return { "success": true, "reason": "", "changed": true, "memberKey": memberKey, "formation": formation.duplicate() }

	func getMoveLoadoutSnapshot(memberKey: String) -> Dictionary:
		var loadout = _member(memberKey).get("moveLoadout", null)
		return loadout.duplicate(true) if loadout is Dictionary else {}

	func activateMove(memberKey: String, moveId: String) -> Dictionary:
		moveCalls.append(["activate", memberKey, moveId])
		return _applyMove(memberKey, moveId, true)

	func deactivateMove(memberKey: String, moveId: String) -> Dictionary:
		moveCalls.append(["deactivate", memberKey, moveId])
		return _applyMove(memberKey, moveId, false)

	## Minimal loadout semantics: toggle the row and keep the used count honest.
	func _applyMove(memberKey: String, moveId: String, activate: bool) -> Dictionary:
		if moveFailure != "":
			return { "success": false, "reason": moveFailure }
		var loadout = _member(memberKey).get("moveLoadout", null)
		if !(loadout is Dictionary):
			return { "success": false, "reason": "data_unavailable" }
		for entry in loadout.get("available", []):
			if entry is Dictionary and str(entry.get("name", "")) == moveId:
				entry["active"] = activate
				loadout["used"] = int(loadout.get("used", 0)) + (1 if activate else -1)
				emitPartyChanged(memberKey)
				return { "success": true, "reason": "" }
		return { "success": false, "reason": "move_not_available" }

	func _member(memberKey: String) -> Dictionary:
		for member in snapshot.get("members", []):
			if member is Dictionary and str(member.get("key", "")) == memberKey:
				return member
		return {}

	func emitPartyChanged(memberKey := "") -> void:
		partyChanged.emit(memberKey)


func _ready() -> void:
	provider = FakeProvider.new()
	provider.snapshot = makeSnapshot()
	tab = CharacterTabScene.instantiate()
	tab.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	tab.position = Vector2(40, 60)
	tab.size = Vector2(560, 240)
	tab.characterProvider = provider
	add_child(tab)
	await get_tree().process_frame
	await get_tree().process_frame

	await testUnavailableMalformedAndEmpty()
	await testContentAndSelection()
	await testRodeoAndModifierStates()
	await testMoveLoadout()
	await testFormationRenderingAndCommands()
	await testFormationFailurePolicyAndFocus()
	await testFocusScrollAndLiveUpdates()
	await testLongContentAndLayout()
	await testReferenceViewportStress()

	tab.setTabActive(false)
	tab.free()
	provider.free()
	print("\nTestCharacterTab: %d failure(s)" % failures)
	get_tree().quit(failures)


func refreshTab() -> void:
	tab.setTabActive(true)
	tab.refreshTab()
	await get_tree().process_frame
	await get_tree().process_frame


func makeSnapshot() -> Dictionary:
	return {
		"level": 3,
		"formation": ["walker", "bandit", null, null],
		"managementAllowed": true,
		"members": [
			{
				"key": "walker",
				"actorName": "Walker Langley",
				"characterClass": "Gunslinger",
				"downed": false,
				"hp": 12,
				"mxHp": 15,
				"statRows": statRows(),
				"modifiers": [
					{
						"kind": "class", "sourceId": "Gunslinger", "name": "Gunslinger", "slot": "",
						"effects": [{ "path": "class.explosiveBase", "label": "Explosive base", "amount": 2, "format": "integer" }],
						"shootoutsLeft": 0, "detail": "",
					},
					{
						"kind": "equipment", "sourceId": "belt_1", "name": "Fine Belt", "slot": "belt",
						"effects": [{ "path": "beltSpace", "label": "Belt space", "amount": 1, "format": "integer" }],
						"shootoutsLeft": 0, "detail": "",
					},
				],
				"rodeo": {
					"key": "leaders duck", "available": true, "name": "Leaders Duck",
					"description": "Every other turn, at the end of the turn, move one column backward",
				},
				"moveLoadout": {
					"success": true, "used": 2, "cap": 4, "managementAllowed": true,
					"available": [
						{
							"name": "Sharp Shot", "origin": "class", "slot": "Gunslinger", "active": true,
							"offensive": true, "description": "Fire one steady shot.", "category": "attack_ability",
							"actorUser": [1, 2],
						},
						{ "name": "Hold Steady", "origin": "class", "active": true, "offensive": false },
						{
							"name": "Duck Down", "origin": "class", "slot": "Gunslinger", "active": false,
							"offensive": false, "description": "Take cover.", "category": "duck", "actorUser": [],
						},
					],
				},
			},
			{
				"key": "bandit",
				"actorName": "Pistolero",
				"characterClass": "Dust Whisperer",
				"downed": true,
				"hp": 0,
				"mxHp": 8,
				"statRows": statRows(),
				"modifiers": [
					{
						"kind": "injury", "sourceId": "injury", "name": "Journey injury", "slot": "",
						"effects": [{ "path": "mxHp", "label": "MxHP", "amount": -1, "format": "integer" }],
						"shootoutsLeft": 0, "detail": "Town entry resets journey injuries; camp items reduce them.",
					},
					{
						"kind": "knockout", "sourceId": "knockout:0", "name": "Knockout", "slot": "",
						"effects": [{ "path": "stats.sixShootin", "label": "Six Shootin'", "amount": -1, "format": "integer" }],
						"shootoutsLeft": 2, "detail": "",
					},
				],
				"rodeo": null,
			},
		],
	}


func statRows() -> Array:
	var specs = [
		["Vitality", "mxHp", "MxHP", "integer", 12, 15],
		["Core", "stats.sixShootin", "Six Shootin'", "integer", 3, 3],
		["Core", "stats.highTailin", "High Tailin'", "integer", 6, 7],
		["Core", "stats.taffyin", "Taffyin'", "integer", 2, 2],
		["Lead", "stats.damage.lead.revolver", "Revolver", "integer", 1, 1],
		["Lead", "stats.damage.lead.rifle", "Rifle", "integer", 1, 1],
		["Lead", "stats.damage.lead.shotgun", "Shotgun", "integer", 1, 1],
		["Explosive", "stats.damage.explosive.gunpowder", "Gunpowder", "integer", 1, 1],
		["Explosive", "stats.damage.explosive.liquid", "Liquid", "integer", 1, 1],
		["Explosive", "stats.damage.explosive.shrapnel", "Shrapnel", "integer", 1, 1],
		["Offense", "stats.damage.lasso", "Lasso", "integer", 0, 0],
		["Defense", "stats.defense.style", "Style", "integer", 2, 5],
		["Defense", "stats.defense.sand", "Sand", "integer", 1, 3],
		["Resistances", "stats.resistances.bleed", "Bleed", "percent", 0.0, 0.25],
		["Resistances", "stats.resistances.poison", "Poison", "percent", 0.0, 0.0],
		["Weapon", "weapon.weapon", "Family", "text", "", "rifle"],
		["Weapon", "weapon.baseDamage", "Damage", "integer", 0, 9],
		["Loadout", "beltSpace", "Belt space", "integer", 1, 2],
	]
	var contributions = {
		"mxHp": [
			{ "kind": "injury", "sourceId": "injury", "name": "Journey injury", "amount": -1, "format": "integer", "detail": "Town entry resets journey injuries; camp items reduce them." },
			{ "kind": "equipment", "sourceId": "duster_1", "name": "Test Duster", "amount": 4, "format": "integer", "detail": "" },
		],
		"stats.highTailin": [
			{ "kind": "equipment", "sourceId": "duster_1", "name": "Test Duster", "amount": 1, "format": "integer", "detail": "" },
		],
		"stats.defense.style": [
			{ "kind": "equipment", "sourceId": "duster_1", "name": "Test Duster", "amount": 3, "format": "integer", "detail": "" },
		],
		"stats.defense.sand": [
			{ "kind": "equipment", "sourceId": "duster_1", "name": "Test Duster", "amount": 2, "format": "integer", "detail": "" },
		],
		"stats.resistances.bleed": [
			{ "kind": "equipment", "sourceId": "duster_1", "name": "Test Duster", "amount": 0.25, "format": "percent", "detail": "" },
		],
		"weapon.weapon": [
			{ "kind": "weapon", "sourceId": "weapon_1", "name": "Test Rifle", "amount": "rifle", "format": "text", "detail": "" },
		],
		"weapon.baseDamage": [
			{ "kind": "equipment", "sourceId": "weapon_1", "name": "Test Rifle", "amount": 5, "format": "integer", "detail": "" },
			{ "kind": "weapon", "sourceId": "weapon_1", "name": "Test Rifle", "amount": 4, "format": "integer", "detail": "" },
		],
		"beltSpace": [
			{ "kind": "equipment", "sourceId": "belt_1", "name": "Fine Belt", "amount": 1, "format": "integer", "detail": "" },
		],
	}
	var rows = []
	for spec in specs:
		rows.append({
			"group": spec[0], "path": spec[1], "label": spec[2], "format": spec[3],
			"base": spec[4], "effective": spec[5],
			"contributions": contributions.get(spec[1], []).duplicate(true),
		})
	return rows


func check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	printerr("CHECK FAILED: ", message)


func testUnavailableMalformedAndEmpty() -> void:
	print("--- Unavailable, malformed and empty states ---")
	provider.available = false
	provider.snapshot = makeSnapshot()
	await refreshTab()
	check(!tab.contentView.visible and tab.stateView.visible, "unavailable data shows the state view")
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "unavailable message is explicit")
	check(tab._memberButtons.is_empty() and tab.getFocusTarget() == null, "unavailable data leaves no focus target")

	provider.available = true
	provider.snapshot["members"] = "malformed"
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "malformed members fail closed")

	var broken := Node.new()
	tab.characterProvider = broken
	provider.snapshot = makeSnapshot()
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "provider without the read API fails closed")
	broken.free()
	tab.characterProvider = provider

	provider.snapshot = { "level": 3, "formation": [null, null, null, null], "managementAllowed": true, "members": [] }
	await refreshTab()
	check(!tab.contentView.visible and tab.stateMessageLabel.get_parsed_text() == "No party members", "a valid empty party shows No party members")

	provider.snapshot = { "level": 3, "formation": null, "managementAllowed": true, "members": [] }
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "a missing formation fails closed")

	provider.snapshot = makeSnapshot()
	provider.snapshot.formation = ["walker", "walker", null, null]
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "a duplicate formation member fails closed")

	provider.snapshot = makeSnapshot()
	provider.snapshot.formation = ["walker", "bandit", "ghost", null]
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "an unknown formation member fails closed")

	provider.snapshot = makeSnapshot()
	provider.snapshot.formation = ["walker", "bandit"]
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "a formation with the wrong slot count fails closed")

	provider.snapshot = makeSnapshot()
	provider.snapshot.members[0]["shootoutColumn"] = 2
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "a member column inconsistent with formation fails closed")

	var partial = makeSnapshot()
	partial.members.append(null)
	partial.members.append({})
	partial.members.append({ "key": "Missing Identity" })
	provider.snapshot = partial
	await refreshTab()
	check(tab.contentView.visible and tab.memberButtons.get_child_count() == 2, "partially malformed snapshots keep valid members")

	provider.snapshot = { "level": 3, "formation": [null, null, null, null], "managementAllowed": true, "members": [null, {}] }
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "wholly invalid nonempty members fail closed")

	var badLevel = makeSnapshot()
	badLevel.level = "3"
	provider.snapshot = badLevel
	await refreshTab()
	check(tab.stateMessageLabel.get_parsed_text() == "Character data unavailable", "an invalid level fails closed")
	provider.snapshot = makeSnapshot()
	await refreshTab()


func testContentAndSelection() -> void:
	print("\n--- Content, identity, stat rows and member selection ---")
	provider.snapshot = makeSnapshot()
	await refreshTab()
	check(tab.contentView.visible and !tab.stateView.visible, "valid data shows content")
	check(tab.memberButtons.get_child_count() == 2, "one button per valid member is built")
	check(tab.nameText.get_parsed_text() == "Walker Langley", "identity shows the full actor name")
	check(tab.classText.get_parsed_text() == "Gunslinger", "identity shows class without the party level")
	check(tab.partyLevelText.get_parsed_text() == "Party level 3", "party level is placed separately in the top row")
	check(tab.hpText.get_parsed_text() == "HP 12 / 15", "identity shows current and effective HP")
	check(tab.memberIcon.texture != null and tab.memberButtons.get_child(0).icon != null, "identity and selector use portrait art")
	check(tab.memberButtons.get_child(0).custom_minimum_size == Vector2(24, 24), "member selector buttons match the 24px portrait")

	check(tab.statRows.columns == 5, "stat cells render in a compact five-column grid")
	check(tab.statRows.get_child_count() == 18 and tab._statCells.size() == 18, "all 18 effective-value cells are rendered, got %d" % tab.statRows.get_child_count())
	check(tab.find_child("ColumnHeader", true, false) == null and tab.find_child("BaseHeader", true, false) == null and tab.find_child("EffectiveHeader", true, false) == null, "Base/Effective column headers are absent")
	check(tab.find_child("ConditionsHeader", true, false) == null and tab.find_child("ConditionRows", true, false) == null, "Conditions header and rows are absent from the scene")
	check(_statText("mxHp") == "15", "MxHP renders only its effective value")
	check(_statText("stats.highTailin") == "7", "changed core stats render only effective values")
	check(_statText("stats.resistances.bleed") == "25%", "resistances render as whole percentages")
	check(_statText("weapon.weapon") == "ri", "weapon family text is abbreviated to its first two letters in the grid")
	check(str(tab._statCells["weapon.weapon"].tooltip_text).contains("Effective: rifle"), "the weapon family tooltip keeps the full family name")
	check(_statText("stats.damage.lasso") == "0", "legitimate zero stats render as zero")
	check(_statText("beltSpace") == "2", "belt space cells show class plus gear")
	for rowSpec in CharacterStatCalculatorScript.STAT_ROWS:
		var statPath := str(rowSpec.path)
		check(CharacterStatArtScript.STAT_ICON_PATHS.has(statPath), "every STAT_ROWS path has explicit art: %s" % statPath)
		check(ResourceLoader.exists(CharacterStatArtScript.pathForStatPath(statPath)), "stat art file exists: %s" % statPath)
		check(CharacterStatArtScript.textureForStatPath(statPath) != null and CharacterStatArtScript.textureForStatPath(statPath) != CharacterStatArtScript.FALLBACK, "known stat paths resolve authored non-fallback art: %s" % statPath)
		check(CharacterStatArtScript.textureForStatPath(statPath).get_size() == Vector2(12, 12), "stat art uses a native 12x12 texture: %s" % statPath)
	check(CharacterStatArtScript.textureForStatPath("unknown.path") == CharacterStatArtScript.FALLBACK, "unknown stat paths use the explicit fallback art")
	for path in tab._statCells:
		var cell: Control = tab._statCells[path]
		var icon: TextureRect = cell.get_meta("stat_icon")
		check(icon.texture != null, "stat cell has icon art: %s" % path)
		check(icon.custom_minimum_size == Vector2(12, 12) and icon.texture.get_size() == Vector2(12, 12), "stat icon renders at native 12x12: %s" % path)
		check(str(cell.tooltip_text).contains("Base:") and str(cell.tooltip_text).contains("Effective:"), "stat cell has a Base/Effective tooltip: %s" % path)
	check(str(tab._statCells["mxHp"].tooltip_text).contains("Journey injury: -1") and str(tab._statCells["mxHp"].tooltip_text).contains("Test Duster: +4"), "MxHP tooltip lists injury and equipment contributions")
	check(str(tab._statCells["stats.highTailin"].tooltip_text) == "High Tailin'\nBase: 6\nEffective: 7\nTest Duster: +1", "stat tooltip uses the documented name/Base/Effective/source format")
	check(str(tab._statCells["stats.resistances.bleed"].tooltip_text).contains("Base: 0%") and str(tab._statCells["stats.resistances.bleed"].tooltip_text).contains("Test Duster: +25%"), "resistance tooltip formats fractions as percentages")
	check(str(tab._statCells["weapon.baseDamage"].tooltip_text).contains("Test Rifle: +5") and str(tab._statCells["weapon.baseDamage"].tooltip_text).contains("Test Rifle: +4"), "weapon tooltip explains affix and base damage")
	check(str(tab._statCells["weapon.weapon"].tooltip_text).contains("Test Rifle: rifle"), "weapon family tooltip names the replacement source")
	check(str(tab._statCells["stats.damage.lasso"].tooltip_text).contains("No persistent modifiers"), "unmodified stats state no persistent modifiers")
	check(tab.rodeoNameText.get_parsed_text() == "Leaders Duck", "Rodeo name is visible")
	check(str(tab.rodeoDescriptionText.get_parsed_text()).contains("Every other turn"), "full Rodeo description is visible")
	check(tab.modifierRows.get_child_count() == 2, "class and equipment modifiers render, got %d" % tab.modifierRows.get_child_count())
	check(_containsText(tab.modifierRows, "Explosive base") and _containsText(tab.modifierRows, "Belt space"), "modifier rows explain their effects")
	check(tab.getFocusTarget() == tab._memberButtons["walker"], "the selected member is the focus target")

	var callsBefore = provider.snapshotCalls
	var formationCallsBefore = provider.formationCalls.size()
	tab._onMemberPressed("bandit")
	check(tab._selectedMemberKey == "bandit" and provider.snapshotCalls == callsBefore, "selection rerenders without another snapshot read")
	check(provider.formationCalls.size() == formationCallsBefore, "portrait inspection never changes formation")
	check(tab.hpText.get_parsed_text() == "HP 0 / 8", "identity updates on selection")
	check(tab.getFocusTarget() == tab._memberButtons["bandit"], "focus target follows selection")
	check(_containsText(tab.modifierRows, "Journey injury") and _containsText(tab.modifierRows, "2 Shootouts left"), "second member persistent modifiers render below Moves")

	provider.snapshot = makeSnapshot()
	await refreshTab()
	check(tab._selectedMemberKey == "bandit", "selection key survives a refresh")
	check(tab._memberButtons["bandit"].button_pressed, "selection is reflected by the button group")
	provider.snapshot = makeSnapshot()
	provider.snapshot.members.pop_back()
	provider.snapshot.formation[1] = null
	await refreshTab()
	check(tab._selectedMemberKey == "walker", "a removed selection falls back to the first valid member")

func testRodeoAndModifierStates() -> void:
	print("\n--- Rodeo, condition and modifier inline states ---")
	var snapshot = makeSnapshot()
	snapshot.members[0].rodeo = null
	snapshot.members[0].modifiers = []
	provider.snapshot = snapshot
	await refreshTab()
	check(tab.rodeoNameText.get_parsed_text() == "No Rodeo" and tab.rodeoDescriptionText.get_parsed_text() == "No Rodeo assigned.", "no Rodeo has a distinct inline state")
	check(_containsText(tab.modifierRows, "No persistent modifiers."), "no modifiers has a distinct inline state")

	snapshot = makeSnapshot()
	snapshot.members[0].rodeo = { "key": "mystery", "available": false, "name": "mystery", "description": "" }
	provider.snapshot = snapshot
	await refreshTab()
	check(tab.rodeoNameText.get_parsed_text() == "mystery", "unknown Rodeo keys stay visible")
	check(tab.rodeoDescriptionText.get_parsed_text() == "Rodeo data unavailable.", "unknown Rodeo does not hide the sheet")

	snapshot = makeSnapshot()
	snapshot.members[0].modifiers = [
		{
			"kind": "injury", "sourceId": "injury", "name": "Journey injury", "slot": "",
			"effects": [{ "path": "mxHp", "label": "MxHP", "amount": -1, "format": "integer" }],
			"shootoutsLeft": 0, "detail": "Town entry resets journey injuries; camp items reduce them.",
		},
		{
			"kind": "knockout", "sourceId": "knockout:0", "name": "Knockout", "slot": "",
			"effects": [{ "path": "stats.sixShootin", "label": "Six Shootin'", "amount": -2, "format": "integer" }],
			"shootoutsLeft": 1, "detail": "",
		},
		{
			"kind": "class", "sourceId": "Gunslinger", "name": "Gunslinger", "slot": "",
			"effects": [{ "path": "class.explosiveBase", "label": "Explosive base", "amount": 2, "format": "integer" }],
			"shootoutsLeft": 0, "detail": "",
		},
		{
			"kind": "equipment", "sourceId": "belt_1", "name": "Fine Belt", "slot": "belt",
			"effects": [{ "path": "beltSpace", "label": "Belt space", "amount": 1, "format": "integer" }],
			"shootoutsLeft": 0, "detail": "",
		},
	]
	provider.snapshot = snapshot
	await refreshTab()
	check(tab.modifierRows.get_child_count() == 4, "injury, knockout, class and equipment modifiers render in the detail panel")
	check(_containsText(tab.modifierRows, "-1 MxHP") and _containsText(tab.modifierRows, "Town entry resets"), "injury modifier explains its effect")
	check(_containsText(tab.modifierRows, "-2 Six Shootin'") and _containsText(tab.modifierRows, "1 Shootout left"), "knockout modifier explains penalty and duration")
	check(_containsText(tab.modifierRows, "+2 Explosive base") and _containsText(tab.modifierRows, "+1 Belt space"), "modifier rows show signed effects")

	snapshot.members[0].modifiers = [
		{ "kind": "mystery", "name": "Unknown", "effects": [{ "path": "x", "label": "X", "amount": 1, "format": "integer" }] },
		{ "kind": "class", "name": "Broken", "effects": [{ "path": "x", "label": "X" }] },
		{
			"kind": "injury", "sourceId": "injury", "name": "Journey injury", "slot": "",
			"effects": [{ "path": "mxHp", "label": "MxHP", "amount": 0, "format": "integer" }],
			"shootoutsLeft": 0, "detail": "No MxHP lost yet",
		},
	]
	provider.snapshot = snapshot
	await refreshTab()
	check(tab.modifierRows.get_child_count() == 1, "malformed modifiers are skipped without hiding valid ones")
	check(_containsText(tab.modifierRows, "No MxHP lost yet"), "zero injury detail remains visible")

func testMoveLoadout() -> void:
	print("\n--- Move loadout ---")
	provider.snapshot = makeSnapshot()
	provider.moveCalls.clear()
	provider.moveFailure = ""
	await refreshTab()
	check(tab.movesGrid.get_child_count() == 3, "every granted Move renders an icon button, got %d" % tab.movesGrid.get_child_count())
	var sharp: Button = _moveRow(tab, "Sharp Shot")
	var hold: Button = _moveRow(tab, "Hold Steady")
	var duck: Button = _moveRow(tab, "Duck Down")
	check(sharp != null and hold != null and duck != null, "the projection renders one button per grant")
	check(sharp.text.is_empty() and duck.text.is_empty() and sharp.icon != null and duck.icon != null, "Moves render icons without text rows")
	check(sharp.custom_minimum_size == Vector2(24, 24) and sharp.icon.get_size() == Vector2(24, 24), "Move buttons render their 24px icon at native size")
	var duckTooltip := str(duck.get_meta("move_tooltip", ""))
	var sharpTooltip := str(sharp.get_meta("move_tooltip", ""))
	check(duck.tooltip_text.is_empty(), "Moves use the custom immediate tooltip rather than a delayed built-in tooltip")
	check(duckTooltip.contains("Duck Down") and duckTooltip.contains("Take cover."), "provider descriptions reach the Move tooltip")
	check(duckTooltip.contains("Category: Duck") and duckTooltip.contains("Source: class (Gunslinger)") and duckTooltip.contains("State: Inactive"), "the tooltip shows provider category, origin and state: %s" % duckTooltip)
	check(sharpTooltip.contains("Usable from position 1, 2") and sharpTooltip.contains("State: Active"), "the tooltip shows provider position data and active state")
	duck.mouse_entered.emit()
	var moveTooltip = tab.get_node("MoveTooltip")
	check(moveTooltip.visible, "the Move tooltip opens immediately on hover")
	var tooltipTitle = moveTooltip.get_node("Tooltip/MarginContainer/VBoxContainer/Title")
	var tooltipText = moveTooltip.get_node("Tooltip/MarginContainer/VBoxContainer/Text")
	check(tooltipTitle.get_parsed_text() == "Duck Down", "the instant tooltip shows the Move name")
	check(str(tooltipText.get_parsed_text()).contains("Take cover.") and str(tooltipText.get_parsed_text()).contains("State: Inactive"), "the instant tooltip carries the Move details")
	duck.mouse_exited.emit()
	check(!moveTooltip.visible, "the Move tooltip hides when the pointer leaves")
	check(sharp.get_theme_stylebox("normal") == tab._activeMoveStyle and duck.get_theme_stylebox("normal") != tab._activeMoveStyle, "active Move icons carry the outline style and inactive icons do not")
	check(sharp.disabled, "the last offensive Move is disabled")
	check(!hold.disabled and !duck.disabled, "non-offensive actions stay actionable")

	provider.moveCalls.clear()
	duck.pressed.emit()
	await get_tree().process_frame
	check(provider.moveCalls.size() == 1 and provider.moveCalls[0][0] == "activate" and provider.moveCalls[0][2] == "Duck Down", "pressing an icon sends one activate command: %s" % str(provider.moveCalls))
	var duckAfter: Button = _moveRow(tab, "Duck Down")
	check(duckAfter.get_meta("move_active", false) and duckAfter.get_theme_stylebox("normal") == tab._activeMoveStyle, "the icon re-renders with an active outline after the command")
	check(_moveRow(tab, "Sharp Shot").get_meta("move_active", false) and _moveRow(tab, "Sharp Shot").disabled, "the offensive Move stays active and protected after the command")

	provider.moveFailure = "move_cap_reached"
	var refused = _moveRow(tab, "Hold Steady")
	refused.disabled = false
	refused.pressed.emit()
	await get_tree().process_frame
	check(tab.moveFeedbackText.get_parsed_text().contains("limit"), "a refused command shows a readable reason: %s" % tab.moveFeedbackText.get_parsed_text())

	provider.snapshot = makeSnapshot()
	provider.snapshot.members[0].moveLoadout.managementAllowed = false
	await refreshTab()
	check(_moveRow(tab, "Hold Steady").disabled, "rows are disabled without the management policy")
	check(tab.moveFeedbackText.get_parsed_text().contains("unavailable"), "the tab explains the unavailable policy")

	provider.snapshot = makeSnapshot()
	provider.snapshot.members[0].erase("moveLoadout")
	await refreshTab()
	check(_containsText(tab.movesGrid, "Move data unavailable"), "a missing projection renders the unavailable state")


func testFormationRenderingAndCommands() -> void:
	print("\n--- Formation rendering and commands ---")
	provider.snapshot = makeSnapshot()
	provider.formationCalls.clear()
	provider.formationFailure = ""
	await refreshTab()
	for column in range(1, 5):
		var button: Button = tab.formationButtons.get_node("Position%d" % column)
		check(tab._formationSlotButtons[column - 1] == button, "Position%d is an authored formation button" % column)
	var walkerSlot: Button = tab._formationSlotButtons[0]
	check(walkerSlot.get_meta("formation_member") == "walker" and walkerSlot.icon != null and walkerSlot.icon.get_size() == Vector2(24, 24) and walkerSlot.text.is_empty(), "occupied slot 1 shows Walker's native 24px portrait")
	check(str(walkerSlot.tooltip_text).contains("Walker Langley") and str(walkerSlot.tooltip_text).contains("Position 1"), "occupied slot tooltip names the occupant and position")
	check(tab._formationSlotButtons[2].get_meta("formation_member") == "" and tab._formationSlotButtons[2].icon == null and tab._formationSlotButtons[2].text == "3", "empty slot 3 shows its position number")
	check(tab._formationSlotButtons[3].text == "4" and !tab._formationSlotButtons[3].disabled, "empty slot 4 is focusable and actionable")

	tab._onMemberPressed("bandit")
	var callsBefore = provider.snapshotCalls
	tab._formationSlotButtons[0].pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	check(provider.formationCalls.size() == 1 and provider.formationCalls[0] == ["bandit", 1], "formation click sends one member/column command: %s" % str(provider.formationCalls))
	check(provider.snapshot.formation == ["bandit", "walker", null, null], "the provider applies move and vacancy filling, got %s" % str(provider.snapshot.formation))
	check(tab._selectedMemberKey == "bandit", "formation participation does not change the inspected member")
	check(tab._formationSlotButtons[0].get_meta("formation_member") == "bandit" and tab._formationSlotButtons[1].get_meta("formation_member") == "walker", "slots re-render from the refreshed provider snapshot")
	check(provider.snapshotCalls == callsBefore + 1, "formation success refreshes once through partyChanged")
	check(tab._formationSlotButtons[0].text.is_empty() and tab._formationSlotButtons[0].icon != null, "occupied slots clear their number and show a portrait")

	await UiTestDriver.click(get_tree(), tab._memberButtons["bandit"])
	check(provider.formationCalls.size() == 1 and tab._selectedMemberKey == "bandit", "clicking a portrait remains inspection-only")


func testFormationFailurePolicyAndFocus() -> void:
	print("\n--- Formation failure, management and focus ---")
	provider.snapshot = makeSnapshot()
	provider.formationCalls.clear()
	provider.formationFailure = "invalid_position"
	await refreshTab()
	tab._formationSlotButtons[2].pressed.emit()
	await get_tree().process_frame
	check(tab.moveFeedbackText.get_parsed_text().contains("invalid"), "a rejected formation action shows feedback: %s" % tab.moveFeedbackText.get_parsed_text())
	check(provider.formationCalls.size() == 1 and provider.snapshot.formation == ["walker", "bandit", null, null], "a rejected formation action leaves the snapshot unchanged")
	provider.formationFailure = ""

	provider.snapshot = makeSnapshot()
	provider.snapshot.managementAllowed = false
	provider.snapshot.members[0].moveLoadout.managementAllowed = false
	await refreshTab()
	tab._onMemberPressed("walker")
	for button in tab._formationSlotButtons:
		check(button.disabled and str(button.tooltip_text).contains("unavailable"), "formation buttons are disabled and explained without management")
	check(tab._formationSlotButtons[0].get_meta("formation_member") == "walker", "formation portraits remain visible while management is unavailable")
	provider.formationCalls.clear()
	provider.moveCalls.clear()
	tab._formationSlotButtons[0].pressed.emit()
	check(provider.formationCalls.is_empty() and provider.snapshot.formation == ["walker", "bandit", null, null], "a management-unavailable formation scene cannot issue a command")
	tab._moveButtons["Hold Steady"].pressed.emit()
	check(provider.moveCalls.is_empty() and provider.snapshot.members[0].moveLoadout.used == 2, "a management-unavailable Move scene cannot issue a command")

	provider.snapshot = makeSnapshot()
	await refreshTab()
	tab._memberButtons["walker"].grab_focus()
	await get_tree().process_frame
	var walkerButton: Button = tab._memberButtons["walker"]
	check(walkerButton.get_node(walkerButton.focus_neighbor_right) == tab._formationSlotButtons[0], "member right focus reaches the first formation position")
	check(walkerButton.get_node(walkerButton.focus_neighbor_bottom) == tab.statsScroll, "member down focus reaches Stats")
	check(tab._formationSlotButtons[0].get_node(tab._formationSlotButtons[0].focus_neighbor_left) == walkerButton, "formation left returns to the inspected member")
	check(tab._formationSlotButtons[0].get_node(tab._formationSlotButtons[0].focus_neighbor_right) == tab._formationSlotButtons[1], "formation right advances across the four slots")
	check(tab._formationSlotButtons[3].get_node(tab._formationSlotButtons[3].focus_neighbor_right) == tab._formationSlotButtons[0], "formation right wraps across the four slots")
	check(tab._formationSlotButtons[0].get_node(tab._formationSlotButtons[0].focus_neighbor_top) == walkerButton, "formation up returns to the inspected member")
	var movesDown = tab._formationSlotButtons[0].get_node_or_null(tab._formationSlotButtons[0].focus_neighbor_bottom)
	check(movesDown != null and tab.movesGrid.is_ancestor_of(movesDown), "formation down reaches the Move grid")
	check(tab.statsScroll.get_node(tab.statsScroll.focus_neighbor_left) == walkerButton, "Stats left focus returns to the inspected member")
	var holdFocus: Button = _moveRow(tab, "Hold Steady")
	check(holdFocus.get_node(holdFocus.focus_neighbor_top) == tab._formationSlotButtons[0], "Move up focus returns to formation")

	tab._formationSlotButtons[2].grab_focus()
	await get_tree().process_frame
	await refreshTab()
	check(get_viewport().gui_get_focus_owner() == tab._formationSlotButtons[2], "formation focus survives a refresh")
	holdFocus = _moveRow(tab, "Hold Steady")
	holdFocus.grab_focus()
	await get_tree().process_frame
	await refreshTab()
	check(get_viewport().gui_get_focus_owner() == _moveRow(tab, "Hold Steady"), "Move focus survives a refresh")
	tab.setTabActive(true)


func testFocusScrollAndLiveUpdates() -> void:
	print("\n--- Focus, scroll restoration and live provider signals ---")
	provider.snapshot = makeSnapshot()
	await refreshTab()
	tab._onMemberPressed("walker")
	tab._memberButtons["walker"].grab_focus()
	await get_tree().process_frame
	await refreshTab()
	check(get_viewport().gui_get_focus_owner() == tab._memberButtons["walker"], "member focus survives a refresh")
	check(tab._memberButtons["walker"].get_node(tab._memberButtons["walker"].focus_neighbor_right) == tab._formationSlotButtons[0], "member right focus reaches formation")
	check(tab._memberButtons["walker"].get_node(tab._memberButtons["walker"].focus_neighbor_bottom) == tab.statsScroll, "member down focus reaches Stats")
	check(tab.statsScroll.get_node(tab.statsScroll.focus_neighbor_left) == tab._memberButtons["walker"], "Stats left focus returns to the member")
	check(tab.statsScroll.get_node(tab.statsScroll.focus_neighbor_right) == tab.detailScroll, "Stats right focus reaches Details")
	check(tab.detailScroll.get_node(tab.detailScroll.focus_neighbor_left) == tab.statsScroll, "Details left focus returns to Stats")

	provider.snapshot = makeSnapshot()
	provider.snapshot.members[0].actorName = "Storied Deadeye Walker Langley of the Endless Prairie"
	provider.snapshot.members[0].characterClass = "Trail-Forged Gunslinger of the Western Reach"
	await refreshTab()
	for _frame in 4:
		await get_tree().process_frame
	var statsBar = tab.statsScroll.get_v_scroll_bar()
	check(statsBar.max_value <= tab.statsScroll.size.y + 1.0, "compact five-column stat grid fits without vertical scrolling even beside long identity content, got content %s in %s" % [statsBar.max_value, tab.statsScroll.size.y])
	check(tab.statsScroll.scroll_vertical == 0, "the fully visible stat grid stays at the top after refresh")
	tab.statsScroll.grab_focus()
	await get_tree().process_frame
	await refreshTab()
	check(get_viewport().gui_get_focus_owner() == tab.statsScroll, "Stats focus survives a refresh")
	tab.detailScroll.grab_focus()
	await get_tree().process_frame
	await refreshTab()
	check(get_viewport().gui_get_focus_owner() == tab.detailScroll, "Details focus survives a refresh")

	tab.setTabActive(true)
	var callsBefore = provider.snapshotCalls
	provider.emitPartyChanged("")
	await get_tree().process_frame
	await get_tree().process_frame
	check(provider.snapshotCalls == callsBefore + 1, "partyChanged refreshes the active tab once")
	callsBefore = provider.snapshotCalls
	tab.setTabActive(true)
	tab.setTabActive(true)
	provider.emitPartyChanged("walker")
	await get_tree().process_frame
	await get_tree().process_frame
	check(provider.snapshotCalls == callsBefore + 1, "repeated activation does not duplicate provider connections")
	tab.setTabActive(false)
	callsBefore = provider.snapshotCalls
	provider.emitPartyChanged("")
	await get_tree().process_frame
	check(provider.snapshotCalls == callsBefore, "a hidden tab disconnects from provider signals")
	tab.setTabActive(true)


func testLongContentAndLayout() -> void:
	print("\n--- Long content and layout ---")
	var snapshot = makeSnapshot()
	var walker = snapshot.members[0]
	walker.actorName = "Storied Deadeye Walker Langley of the Endless Prairie"
	walker.characterClass = "Trail-Forged Gunslinger of the Western Reach"
	walker.rodeo.description = "A very long Rodeo description that must wrap across several lines without shrinking the shared pixel font or hiding any of its authored text."
	walker.modifiers[0].name = "Gunslinger Class Training of the Endless Prairie"
	walker.modifiers[0].effects[0].label = "Explosive base damage contribution"
	walker.modifiers[1].detail = "A long modifier explanation that must also wrap instead of clipping."
	provider.snapshot = snapshot
	await refreshTab()
	for _frame in 6:
		await get_tree().process_frame

	check(tab.nameText.get_parsed_text() == walker.actorName, "long identity names are not truncated")
	check(tab.contentMargin.get_theme_constant("margin_left") == 2 and tab.contentMargin.get_theme_constant("margin_top") == 2 and tab.contentMargin.get_theme_constant("margin_right") == 2 and tab.contentMargin.get_theme_constant("margin_bottom") == 2, "content margin is 2px on all sides")
	check(tab.contentMargin.visible, "the content margin hosts the valid view")
	var topRow = tab.get_node("ContentMargin/ContentView/TopRow")
	var memberScroll = topRow.get_node("MemberScroll")
	var topFormation = topRow.get_node("FormationButtons")
	var gap = topRow.get_node("FormationMemberGap")
	var topSpacer = topRow.get_node("TopEndSpacer")
	var topLevel = topRow.get_node("PartyLevelText")
	check(memberScroll.get_index() < gap.get_index() and gap.get_index() < topFormation.get_index() and topFormation.get_index() < topSpacer.get_index() and topSpacer.get_index() < topLevel.get_index(), "top row orders members, 24px gap, formation, spacer and Party level")
	check(gap.custom_minimum_size.x == 24.0, "formation-to-member gap declares a 24px margin")
	var actualGap: float = float(topFormation.position.x) - (float(memberScroll.position.x) + float(memberScroll.size.x))
	check(topFormation.position.x > memberScroll.position.x and is_equal_approx(actualGap, 24.0), "formation sits right of members with a 24px left margin, got %s" % actualGap)
	check(memberScroll.size.x <= memberScroll.get_child(0).size.x + 1.0, "member selector shrinks to the authored member buttons so the gap is adjacent, got %s vs %s" % [memberScroll.size.x, memberScroll.get_child(0).size.x])
	var memberButton: Button = tab._memberButtons["walker"]
	var formationButton: Button = tab._formationSlotButtons[0]
	check(memberButton.size.y == 24.0 and formationButton.size.y == 24.0, "member and formation buttons share the same 24px height, got %s vs %s" % [memberButton.size, formationButton.size])
	check(memberButton.icon.get_size() == formationButton.icon.get_size(), "member and formation portraits use the same icon height, got %s vs %s" % [memberButton.icon.get_size(), formationButton.icon.get_size()])
	check(topLevel.position.x >= topFormation.position.x + topFormation.size.x and topLevel.position.x + topLevel.size.x <= tab.size.x + 0.5, "Party level sits top-right without overflowing the tab: formation_end=%s level=%s level_size=%s tab_size=%s" % [topFormation.position.x + topFormation.size.x, topLevel.position, topLevel.size, tab.size])
	var leftColumn = tab.get_node("ContentMargin/ContentView/BodyColumns/LeftColumn")
	var rightColumn = tab.get_node("ContentMargin/ContentView/BodyColumns/RightColumn")
	check(is_equal_approx(leftColumn.size_flags_stretch_ratio, 0.48) and is_equal_approx(rightColumn.size_flags_stretch_ratio, 0.52), "body columns declare 48/52 stretch ratios")
	check(rightColumn.get_node("MovesPanel").get_global_rect().end.y <= tab.detailScroll.get_global_rect().position.y + 8.0, "Moves sit above the detail scroller")
	check(abs(leftColumn.size.x / rightColumn.size.x - 48.0 / 52.0) <= 0.08, "body columns settle near a 48/52 width ratio, got %s / %s" % [leftColumn.size.x, rightColumn.size.x])
	check(tab.nameText.autowrap_mode != TextServer.AUTOWRAP_OFF, "long identity names wrap")
	check(tab.rodeoDescriptionText.autowrap_mode != TextServer.AUTOWRAP_OFF, "long Rodeo descriptions wrap")
	check(tab.get_combined_minimum_size().x <= 570.0, "tab content minimum width fits the 560px Journal panel, got %s" % tab.get_combined_minimum_size())
	check(tab.get_combined_minimum_size().y <= 280.0, "tab content minimum height fits the Journal content area, got %s" % tab.get_combined_minimum_size())
	check(tab.hpText.custom_minimum_size.x >= 60.0, "HP keeps a readable fixed width")
	check(tab.hpText.size.x >= 60.0 and tab.hpText.size.y <= 20.0, "HP renders on one readable line, got %s" % tab.hpText.size)
	check(tab.get_node("ContentMargin/ContentView/BodyColumns/LeftColumn/IdentityPanel").size.y <= 110.0, "long identity content stays bounded in the wider left column, got %s" % tab.get_node("ContentMargin/ContentView/BodyColumns/LeftColumn/IdentityPanel").size)
	check(tab.statsScroll.size.y >= 40.0, "stat scroller keeps usable vertical space beside long identity content, got %s" % tab.statsScroll.size)
	check(tab.detailScroll.size.y >= 100.0, "detail scroller keeps usable vertical space, got %s" % tab.detailScroll.size)
	check(tab.statRows.columns == 5 and tab.statRows.get_child_count() == 18 and tab._statCells.size() == 18, "18 stat cells fill a five-column grid")
	for path in tab._statCells:
		var cell: Control = tab._statCells[path]
		var valueLabel = cell.get_meta("value_label")
		var statIcon: TextureRect = cell.get_meta("stat_icon")
		check(statIcon.texture != null and statIcon.texture.get_size() == Vector2(12, 12), "stat grid icon resolves at 12x12 for %s" % path)
		check(valueLabel != null and valueLabel.get_parsed_text() != "", "stat grid cell renders an effective value for %s" % path)
		check(str(cell.tooltip_text).begins_with(str(tab._selectedMember().statRows[tab._statCells.keys().find(path)].label)), "stat grid cell tooltip begins with the stat name for %s" % path)
	check(tab.statRows.size.x <= tab.statsScroll.size.x + 1.0, "stat grid fits without horizontal scrolling, got grid %s in scroller %s" % [tab.statRows.size, tab.statsScroll.size])
	check(tab.find_child("EffectiveHeader", true, false) == null, "the Effective header node is absent")
	check(tab.find_child("ConditionsHeader", true, false) == null and tab.find_child("ConditionRows", true, false) == null, "Conditions nodes are absent in long-content layout")
	check(!_hasNativeLabel(tab), "dynamic rows use shared rich-text controls, not native Labels")
	check(!tab.has_method("equipItem") and !tab.has_method("dropItem") and !tab.has_method("applyLoot"), "the read-only tab exposes no mutation commands")

	snapshot = makeSnapshot()
	for rowValue in snapshot.members[0].statRows:
		if rowValue.path == "beltSpace" or rowValue.path == "weapon.weapon":
			rowValue.base = null
			rowValue.effective = null
			rowValue.contributions = []
	provider.snapshot = snapshot
	await refreshTab()
	check(_statText("beltSpace") == "—" and _statText("weapon.weapon") == "—", "unavailable effective values render as an em dash")
	check(str(tab._statCells["beltSpace"].tooltip_text).contains("Base: —") and str(tab._statCells["beltSpace"].tooltip_text).contains("Effective: —") and str(tab._statCells["beltSpace"].tooltip_text).contains("No persistent modifiers"), "unavailable values keep em dashes and explicit empty contributions in tooltips")

	snapshot = makeSnapshot()
	for rowValue in snapshot.members[0].statRows:
		if rowValue.path == "weapon.weapon":
			rowValue.base = ""
			rowValue.effective = ""
			rowValue.contributions = []
	provider.snapshot = snapshot
	await refreshTab()
	check(_statText("weapon.weapon") == "None", "a legitimately empty weapon family reads None")
	check(str(tab._statCells["weapon.weapon"].tooltip_text).contains("Base: None") and str(tab._statCells["weapon.weapon"].tooltip_text).contains("Effective: None"), "empty text tooltip values stay distinct from unavailable null values")

	snapshot = makeSnapshot()
	for rowValue in snapshot.members[0].statRows:
		if rowValue.path == "weapon.weapon":
			rowValue.effective = "shotgun"
	provider.snapshot = snapshot
	await refreshTab()
	check(_statText("weapon.weapon") == "sh", "a longer weapon family abbreviation is still exactly two letters")
	check(str(tab._statCells["weapon.weapon"].tooltip_text).contains("Effective: shotgun"), "the longer weapon family remains complete in the tooltip")

func makeFiveMemberSnapshot() -> Dictionary:
	var base = makeSnapshot().members[0]
	var keys = ["walker", "gwyneth", "aiyana", "manuel", "morrison"]
	var names = [
		"Storied Deadeye Walker Langley of the Endless Prairie",
		"Gwyneth Remington",
		"Aiyana of the Western Reach",
		"Manuel Cárdenas",
		"Morrison Branson",
	]
	var members = []
	for index in keys.size():
		var member = base.duplicate(true)
		member["key"] = keys[index]
		member["actorName"] = names[index]
		if index == 0:
			member["characterClass"] = "Trail-Forged Gunslinger of the Western Reach"
		member["modifiers"] = [
			{
				"kind": "injury", "sourceId": "injury", "name": "Journey injury", "slot": "",
				"effects": [{ "path": "mxHp", "label": "MxHP", "amount": -1, "format": "integer" }],
				"shootoutsLeft": 0, "detail": "Town entry resets journey injuries; camp items reduce them.",
			},
			base.modifiers[0].duplicate(true),
			base.modifiers[1].duplicate(true),
		]
		member["rodeo"]["description"] = "Every other turn, at the end of the turn, move one column backward while carrying the full weight of a long journey."
		member["moveLoadout"]["available"].append({
			"name": "Fan the Hammer", "origin": "class", "slot": "Gunslinger", "active": false,
			"offensive": true, "description": "Fire the whole cylinder in one sweeping volley.",
			"category": "attack_ability", "actorUser": [1, 2, 3, 4],
		})
		member["moveLoadout"]["available"][0]["actorUser"] = [1, 2, 3, 4]
		for row in member["statRows"]:
			if row.path == "stats.damage.lasso":
				row.base = null
				row.effective = null
				row.contributions = []
		members.append(member)
	return {
		"level": 3,
		"formation": ["morrison", "walker", "aiyana", "gwyneth"],
		"managementAllowed": true,
		"members": members,
	}


func testReferenceViewportStress() -> void:
	print("\n--- Reference viewport stress: five members, long content, full Moves ---")
	check(get_viewport().get_visible_rect().size.is_equal_approx(Vector2(640, 360)), "the reference viewport is 640x360, got %s" % get_viewport().get_visible_rect().size)
	provider.snapshot = makeFiveMemberSnapshot()
	await refreshTab()
	for _frame in 6:
		await get_tree().process_frame
	check(tab.memberButtons.get_child_count() == 5, "all five party members render their selector buttons")
	check(tab.partyLevelText.get_parsed_text() == "Party level 3", "Party level remains visible with five members")
	for index in tab._formationSlotButtons.size():
		var slot: Button = tab._formationSlotButtons[index]
		check(slot.icon != null and slot.text.is_empty() and !slot.disabled, "five-member formation slot %d shows an occupied portrait" % (index + 1))
	check(tab._formationSlotButtons[0].get_meta("formation_member") == "morrison" and tab._formationSlotButtons[3].get_meta("formation_member") == "gwyneth", "custom formation order renders exactly")
	check(tab._statCells.size() == 18 and tab.statRows.get_child_count() == 18 and tab.statRows.columns == 5, "all 18 stat cells render in the five-column stress layout")
	check(_statText("stats.damage.lasso") == "—", "an unavailable stat remains an em dash in the stress layout")
	check(str(tab._statCells["stats.damage.lasso"].tooltip_text).contains("Effective: —"), "unavailable stat tooltip stays explicit")
	check(tab.movesGrid.get_child_count() == 4, "a full four-Move list renders in the stress layout")
	var activeMoves := 0
	for child in tab.movesGrid.get_children():
		if child is Button:
			check(child.icon != null and child.text.is_empty(), "stress Move cell is an icon button")
			if child.get_meta("move_active", false):
				activeMoves += 1
	check(activeMoves == 2, "the stress layout keeps active Move outlines on active grants")
	check(tab.statRows.size.x <= tab.statsScroll.size.x + 1.0, "stress layout has no horizontal stat scrolling")
	check(tab.get_node("ContentMargin/ContentView/BodyColumns/RightColumn/MovesPanel").get_global_rect().end.y <= tab.detailScroll.get_global_rect().position.y + 8.0, "stress layout keeps Moves above Detail")
	check(tab.get_combined_minimum_size().x <= 560.0 and tab.get_combined_minimum_size().y <= 240.0, "stress content minimum fits the 560x240 Journal content area, got %s" % tab.get_combined_minimum_size())
	check(tab.detailScroll.size.y >= 80.0, "stress detail scroller keeps usable height, got %s" % tab.detailScroll.size)
	check(tab.movesGrid.get_global_rect().end.x <= tab.size.x, "the stress Move grid stays inside the right column")


func _statText(path: String) -> String:
	var cell = tab._statCells.get(path, null)
	if cell == null:
		return ""
	var label = cell.get_meta("value_label", null)
	return label.get_parsed_text() if label != null else ""


func _containsText(container: Node, needle: String) -> bool:
	for child in container.get_children():
		if child is RichTextLabel and str(child.get_parsed_text()).contains(needle):
			return true
	return false


func _moveRow(tab: Node, moveName: String) -> Button:
	for child in tab.movesGrid.get_children():
		if child is Button and str(child.get_meta("move_name", "")) == moveName:
			return child
	return null


func _hasNativeLabel(node: Node) -> bool:
	if node is Label:
		return true
	for child in node.get_children():
		if _hasNativeLabel(child):
			return true
	return false
