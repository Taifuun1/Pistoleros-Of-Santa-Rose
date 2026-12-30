extends Node2D


signal actorDone
signal shootoutEnded(winningSide, results)

const ShootoutActorScene = preload("res://Actors/Shootout/ShootoutActor.tscn")
const DamageNumberScene = preload("res://Nodes/Damage Number/DamageNumber.tscn")
const TurnManagerScript = preload("res://Shootout/ShootoutTurnManager.gd")
const TargetingManagerScript = preload("res://Shootout/ShootoutTargetingManager.gd")
const ActionResolverScript = preload("res://Shootout/ShootoutActionResolver.gd")
const AnimationSequencerScript = preload("res://Shootout/ShootoutAnimationSequencer.gd")
const FocusManagerScript = preload("res://Shootout/ShootoutFocusManager.gd")
const EnemyAIScript = preload("res://Shootout/ShootoutEnemyAI.gd")
const RodeoManagerScript = preload("res://Shootout/ShootoutRodeoManager.gd")
const CylinderManagerScript = preload("res://Shootout/ShootoutCylinderManager.gd")
const EffectManagerScript = preload("res://Shootout/ShootoutEffectManager.gd")
const LootGeneratorScript = preload("res://Globals/ItemGeneration.gd")
const CombatLoadoutProjectorScript = preload("res://Globals/CombatLoadoutProjector.gd")
const PartyEncounterProjectorScript = preload("res://Globals/PartyEncounterProjector.gd")
const EventModifierProjectorScript = preload("res://Shootout/EventModifierProjector.gd")
const StatCalculatorScript = preload("res://Globals/CharacterStatCalculator.gd")
const HPIndicatorScene = preload("res://Nodes/HP Indicator/HPIndicator.tscn")

# Let the act presentation settle before the next fighter moves.
const BETWEEN_ACTS_PAUSE = 0.4
# Visual walk between repositioning columns (Docs/Features and Issues.md: the
# Move move needs an animation). Must stay under BETWEEN_ACTS_PAUSE so the
# next act can never capture a mid-slide actor position as its rest anchor.
const REPOSITION_SLIDE_TIME = 0.3
# Beat before a turn-end Rodeo procs, so the act settle and the Rodeo's own
# move read as separate moments instead of one snap.
const RODEO_PROC_PAUSE = 0.25

# Armed-move feedback (Docs/System Design/Shootout/Shootout UI.md): while a
# data move waits for its target click, its valid targets tint warm on the
# field; while the reposition picker is open, the reachable destination
# columns get the turn-marker art at the column spot.
const TARGET_TINT = Color(1.0, 0.9, 0.55)
const COLUMN_MARKER_TEXTURE = preload("res://Assets/UI/Highlight2.png")

@onready var actorsRoot = $Actors
@onready var ui = $CanvasLayer/ShootoutUI

var turnManager
var targetingManager
var actionResolver
var animationSequencer
var focusManager
var enemyAI
var rodeoManager
var cylinderManager
var effectManager

var selectedAct = null
var selectedActor = ""
## Ordered names for the armed act's full target set; selectedActor stays the
## clicked/anchor target for UI compatibility.
var selectedTargets: Array = []
# The enemy's act is chosen when their turn starts (not at the impact frame) so
# the act focus can frame attacker and target together and so the decision
# can't change mid-animation; resolveActOnce reuses it.
var pendingEnemyAct = {}
# Currently hovered actor (indexed name); stale mouse_exited events from a
# previously hovered actor are ignored against it (see clearHoveredActorStats).
var hoveredActorName = ""
var playerHasControl = false
var playerAction = false
var battleOver = false
var pendingResolution = false
var encounterName = ""
var fled = false
var lootTableName = ""
var encounterLootEnabled = true
## Validated launch request consumed from the Shootout autoload.
var encounterRequest = null
var encounterZoneId := ""
var encounterSource := ""
var encounterSourceId := ""
var encounterTrailState: Dictionary = {}
## Combat RNG: one explicit generator consumed by AI picks,
## initiative rolls, random cleanses and flavor names. Seeded from the
## validated EncounterRequest when provided; explicit random fallback keeps
## production behavior. Camera shake never consumes it.
var combatRng := RandomNumberGenerator.new()
var encounterSeed := -1
var lootGenerator
# baseName -> { hp, injuryDamage, downed } for dead party members this fight.
var partyFightState = {}
# Successful Party belt-item uses recorded for the one-shot Party write-back.
var consumedBeltItems = []
# Field markers for the reposition picker (direction -> Sprite2D), parented
# under Actors in front of the background but behind every fighter.
var repositionMarkersRoot = null
var repositionMarkers = {}
# The result screen owns the final acknowledgment; shootoutEnded fires only
# after its Continue/Leave overflow action.
var pendingEndResults = {}
var endScreenAcknowledged = false


func _ready() -> void:
	turnManager = TurnManagerScript.new()
	turnManager.init(self)
	turnManager.battleEnded.connect(_on_battle_ended)
	targetingManager = TargetingManagerScript.new()
	targetingManager.init(turnManager)
	actionResolver = ActionResolverScript.new()
	actionResolver.init(self)
	enemyAI = EnemyAIScript.new()
	enemyAI.init(self)
	rodeoManager = RodeoManagerScript.new()
	rodeoManager.init(self)
	cylinderManager = CylinderManagerScript.new()
	cylinderManager.init(self)
	effectManager = EffectManagerScript.new()
	effectManager.init(self)
	rodeoManager.statsChanged.connect(reconcileAllMxHp)
	effectManager.statsChanged.connect(reconcileAllMxHp)
	lootGenerator = LootGeneratorScript.new()
	add_child(lootGenerator)
	animationSequencer = AnimationSequencerScript.new()
	add_child(animationSequencer)
	animationSequencer.frameHit.connect(resolveActOnce)
	animationSequencer.sequenceDone.connect(resolveActOnce)
	# Darkest-Dungeon style act presentation (Docs/System Design/Shootout/
	# Shootout UI.md): only the fighters an act affects zoom, the background
	# defocuses and the fighters lunge/recoil while it plays. The
	# release hangs off finishTurn rather than sequenceDone: the turn advances on
	# the acting animation's hit frame, so the next act can already have taken the
	# camera by the time the previous sequence ends, and releasing there would
	# undo the new act's focus.
	focusManager = FocusManagerScript.new()
	add_child(focusManager)
	focusManager.init(self, get_node_or_null("Camera2D"), ui)
	ui.move.connect(_on_shootout_ui_move)
	ui.item.connect(_on_shootout_ui_item)
	ui.reposition.connect(_on_shootout_ui_reposition)
	ui.flee.connect(_on_shootout_ui_flee)
	ui.repositionPicker.connect(_on_shootout_ui_reposition_picker)
	ui.turnOrderActorHovered.connect(_on_turn_order_actor_hovered)
	ui.turnOrderActorUnhovered.connect(_on_turn_order_actor_unhovered)
	ui.endScreenContinuePressed.connect(_on_end_screen_continue_pressed)
	# Reposition column markers draw under every fighter: first child of the
	# scene root (tree order puts it before Actors) instead of a z_index,
	# which is global to the canvas layer. It must NOT live under Actors:
	# several systems iterate Actors' children as the fighters themselves
	# (the turn highlight, the focus manager's actor collection).
	repositionMarkersRoot = Node2D.new()
	repositionMarkersRoot.name = "RepositionMarkers"
	add_child(repositionMarkersRoot)
	move_child(repositionMarkersRoot, 0)
	actorDone.connect(_on_actor_done)
	var encounterData: Dictionary = Shootout.loadPendingEncounterData()
	encounterRequest = Shootout.consumePendingRequest()
	setupCombatRandomness(encounterRequest)
	if encounterData.is_empty():
		# A production request is validated before this scene loads. Reject an
		# invalid one instead of silently substituting the debug encounter.
		push_error("Shootout: the launch request is missing or invalid; the encounter will not start.")
		battleOver = true
		ui.showBanner("Encounter unavailable")
		call_deferred("_emitInvalidRequestResult")
		return
	_applyEncounterRequest(encounterRequest)
	if autoInit:
		init(encounterData)


## Measurement drivers clear this before the scene enters the tree
## so _ready skips the debug encounter and they can init their own.
var autoInit := true


func _applyEncounterRequest(request) -> void:
	if request == null:
		encounterZoneId = ""
		encounterSource = "debug"
		encounterSourceId = ""
		encounterTrailState = {}
		return
	encounterZoneId = str(request.zoneId)
	encounterSource = str(request.source)
	encounterSourceId = str(request.sourceId)
	encounterTrailState = request.trailState.duplicate(true)


## Combat randomness: a seeded request makes AI picks, initiative
## rolls, random cleanses and flavor names reproducible. The seed stays inside
## the encounter context (never persisted as session state), and any seeded
## fight logs the seed with its request so results are traceable.
func setupCombatRandomness(request) -> void:
	encounterSeed = int(request.seedValue) if request != null else -1
	combatRng = RandomNumberGenerator.new()
	if encounterSeed >= 0:
		combatRng.seed = encounterSeed
		print("Shootout: seeded combat RNG (%d) for %s [%s/%s]" % [
			encounterSeed,
			str(request.encounterPath),
			str(request.source), str(request.sourceId),
		])
	else:
		combatRng.randomize()


## Rejected production requests return to the launcher without applying Party
## results or falling back to another encounter.
func _emitInvalidRequestResult() -> void:
	shootoutEnded.emit("", {
		"winningSide": "",
		"fled": false,
		"outcome": "invalid_request",
		"party": {},
		"rodeoLoot": {},
		"loot": { "money": 0, "items": [] },
		"lootResult": {},
	})


func init(encounterData: Dictionary, autostart := true) -> void:
	var resolved := PartyEncounterProjectorScript.projectEncounter(encounterData, Party.getFightFormation())
	if resolved.is_empty():
		push_error("Shootout: the encounter could not resolve a valid player team.")
		battleOver = true
		_emitInvalidRequestResult()
		return
	encounterData = resolved
	var teams: Dictionary = encounterData.get("teams", encounterData)
	encounterDataUsed = encounterData.duplicate(true)
	turnManager.setWinCondition(encounterData.get("winCondition", {}))
	turnManager.setEncounterKind(encounterData.get("kind", "dustup"))
	# Encounter music: explicit encounter track > encounter-name registry >
	# authored encounter Zone > launching request Zone > default fight list.
	MusicPlayer.on_shootout_started(encounterData, encounterZoneId)
	lootTableName = encounterData.get("lootTable", "")
	encounterLootEnabled = encounterData.get("loot", true)
	encounterName = encounterData.get("name", "Shootout")
	print("Shootout: %s" % encounterName)
	for actor in actorSpawnPlan(teams):
		spawnActor(actor.side, actor.type, actor.name, actor.position, actor.indexedName)
	rodeoManager.trigger(Shootout.RODEO_TRIGGER_FIGHT_START)
	reconcileAllMxHp()
	turnManager.createTurnOrder()
	rodeoManager.trigger(Shootout.RODEO_TRIGGER_ROUND_START)
	# Measurement drivers drive the production turn loop themselves
	# and skip only the presentation hand-off.
	if autostart:
		startCurrentTurn()

## The encounter data this fight was initialized with (drivers/log readers).
var encounterDataUsed: Dictionary = {}

## One entry per spawned actor: side, type, name, position and the unique
## indexed actor name. The index continues across the whole encounter — the
## same actor name on both teams must never produce colliding node names,
## because Godot silently rejects a colliding name assignment (the node keeps
## an auto-generated name) and per-actor node paths like
## "{name}/AnimationSprite" break.
static func actorSpawnPlan(teams: Dictionary) -> Array:
	var plan = []
	var indexes = {}
	for actorSide in teams:
		for actorType in teams[actorSide]:
			for actorName in teams[actorSide][actorType]:
				var index = int(indexes.get(actorName, 0))
				for actorPosition in teams[actorSide][actorType][actorName].positions:
					plan.append({
						"side": actorSide,
						"type": actorType,
						"name": actorName,
						"position": actorPosition,
						"indexedName": "{actorName}{index}".format({ "actorName": actorName, "index": index }),
					})
					index += 1
				indexes[actorName] = index
	return plan

## The index continues across the whole encounter (see actorSpawnPlan) so the
## same actor name on both teams never produces colliding node names.
func spawnActor(actorSide: String, actorType: String, actorName: String, actorPosition, actorNameIndexed: String) -> void:
	var newShootoutActor = ShootoutActorScene.instantiate()
	actorsRoot.add_child(newShootoutActor)
	var isPartyActor := Party.party.has(actorName)
	var actorData := {}
	if isPartyActor:
		newShootoutActor.init(Party.getFightData(actorName))
	else:
		var actorHolder = load("res://Data/Actors/{actorType}/{actorName}.gd".format({
			"actorType": actorType,
			"actorName": actorName.capitalize().replace(" ", "")
		})).new()
		actorData = actorHolder.get("data")
		if actorHolder is Node:
			actorHolder.free()
		newShootoutActor.init(actorData)
	newShootoutActor.initShootoutActor(actorType, actorNameIndexed, actorPosition, actorSide)
	# World-space HP bar below the actor (Docs/System Design/Shootout/Shootout UI.md).
	var hpIndicator = HPIndicatorScene.instantiate()
	newShootoutActor.add_child(hpIndicator)
	hpIndicator.init(newShootoutActor)
	var classData = cylinderManager.classesData.get(newShootoutActor.characterClass, {})
	if isPartyActor:
		# Party fight data already trims reservations to the effective belt
		# space. One reservation can hold quantity > 1, so belt space must not
		# cap the projected item-name count.
		newShootoutActor.applyLoadoutLimits(-1)
	else:
		# Direct enemy content keeps its authored Move order and gains any class
		# or equipment grants through the same projector.
		newShootoutActor.moves = CombatLoadoutProjectorScript.resolvedDirectMoves(actorData, classData)
		newShootoutActor.applyLoadoutLimits(int(classData.get("beltSpace", -1)))
	newShootoutActor.actorSelected.connect(selectActor.bind(actorNameIndexed))
	newShootoutActor.actorHovered.connect(showHoveredActorStats.bind(actorNameIndexed))
	newShootoutActor.actorUnhovered.connect(clearHoveredActorStats.bind(actorNameIndexed))
	var animations = newShootoutActor.getAnimations()
	if animations != null:
		animations.onAnimationFrameHit.connect(animationSequencer._on_acting_frame_hit)
	turnManager.registerActor(actorSide, actorNameIndexed, actorPosition)
	rodeoManager.registerActor(newShootoutActor, actorSide, actorPosition)
	cylinderManager.registerActor(newShootoutActor)

func getActor(actorName: String) -> Node:
	if actorName == "":
		return null
	return actorsRoot.get_node_or_null(actorName)


## Accepts one actor, an ordered actor set, or null; drops invalid entries but
## preserves intentional duplicates from taunt redirects.
func asActorArray(value) -> Array:
	var actors := []
	if value is Array:
		for actor in value:
			if actor != null and is_instance_valid(actor):
				actors.append(actor)
	elif value != null and is_instance_valid(value):
		actors.append(value)
	return actors


## Resolves ordered target names to the live actor nodes. Unknown names are
## skipped so a stale/dead identity can never crash a resolution.
func targetNamesToActors(targetNames: Array) -> Array:
	var actors := []
	for targetName in targetNames:
		var actor = getActor(str(targetName))
		if actor != null:
			actors.append(actor)
	return actors

func startCurrentTurn() -> void:
	var actorName = turnManager.currentActorName()
	var actor = getActor(actorName)
	if actor == null:
		# The front of the turn order does not resolve to a living actor: drop
		# them and keep the fight moving instead of waiting forever (createTurn
		# Order skips unresolvable names on the rebuild, so this can't loop).
		if !battleOver:
			turnManager.turnOrder.erase(actorName)
			actorDone.emit()
		return
	effectManager.onTurnStart(actorName)
	if actor.hp <= 0:
		# Bleed killed the actor before their turn; move on without them.
		turnManager.checkActorDead(actor)
		if !battleOver:
			actorDone.emit()
		return
	ui.setTurnOrder(turnManager.turnOrder)
	ui.setFleeEnabled(turnManager.canFlee())
	# Clear any icons left from the previous actor before this turn's panel is
	# populated; enemy turns therefore never show the player's Attack/Item acts.
	ui.hideActsPanel()
	rodeoManager.trigger(Shootout.RODEO_TRIGGER_TURN_START, { "actor": actor })
	# Only the current actor carries the turn highlight. Clear
	# every marker before highlighting the new actor so prior actors stay clear
	# and later turns still receive a marker (Docs/System Design/Shootout/Shootout UI.md).
	# get_node_or_null: Actors children are assumed to be fighters, but the
	# loop must survive a non-fighter node slipping in.
	for otherActor in actorsRoot.get_children():
		var highlight = otherActor.get_node_or_null("Highlight2")
		if highlight != null:
			highlight.hide()
	actor.actorTurn.emit()
	if turnManager.isPlayerActing(actorName):
		playerAction = true
		playerHasControl = true
		ui.playerHasControl = true
		setActorCharacterStats(actorName)
		# No act menu: the available moves and belt items render as icons in
		# the Acts row for the whole turn (Docs/System Design/Shootout/Shootout UI.md).
		ui.setPlayerCharacterActs(actor.moves, Shootout.ACT_TYPE_MOVES, targetingManager.moveUsability(actor.moves, actor.name, effectManager.isSilenced(actor.name), Shootout.movesData))
		ui.setPlayerCharacterActs(actor.items, Shootout.ACT_TYPE_ITEMS)
	else:
		playerAction = false
		playerHasControl = false
		ui.playerHasControl = false
		ui.hideActsPanel()
		executeEnemyTurn(actor)

func executeEnemyTurn(actor) -> void:
	pendingResolution = true
	# The act is picked when the turn starts (see pendingEnemyAct): the act
	# focus needs the target to frame attacker and target together, and the
	# enemy's move/item animation steps play the same way the player's do.
	pendingEnemyAct = enemyAI.chooseAct(actor.name)
	var enemyTargets = targetNamesToActors(pendingEnemyAct.get("targetNames", []))
	if enemyTargets.is_empty():
		var primary = getActor(pendingEnemyAct.get("targetName", ""))
		if primary != null:
			enemyTargets = [primary]
	playAct(actSteps(pendingEnemyAct.get("type", ""), pendingEnemyAct.get("name", "")), actor, enemyTargets)

## Single seam that starts an act. The focus (fighter zoom, background defocus,
## lunge) only runs when the sequence has something to show: an act with no
## animation steps resolves on the same frame it starts, so focusing it would
## just flicker the presentation in and out. `targetActors` may be one actor or
## the full ordered target set.
func playAct(steps: Array, actingActor, targetActors) -> void:
	var targets = asActorArray(targetActors)
	if !steps.is_empty() and focusManager != null:
		focusManager.beginAct(actingActor, targets)
	animationSequencer.play(steps, actingActor, targets)

func selectActor(actorName: String = "") -> void:
	if !playerHasControl or !playerAction:
		return
	if ui.isRepositionPickerOpen():
		_commit_field_reposition(actorName)
		return
	if selectedAct == null:
		return
	var actingActorName = turnManager.currentActorName()
	if !targetingManager.isValidTarget(selectedAct, actorName, actingActorName):
		return
	# One click confirms the whole legal set: a multi act expands to every valid
	# living target now, and that same set drives animation, resolution and AI.
	var targets = targetingManager.expandTargets(selectedAct, actorName, actingActorName)
	if targets.is_empty():
		return
	var actingActor = getActor(actingActorName)
	selectedActor = actorName
	selectedTargets = targets.duplicate()
	ui.hideActsPanel()
	_clearTargetHighlights()
	playerHasControl = false
	ui.playerHasControl = false
	actingActor.actorTurn.emit()
	pendingResolution = true
	playAct(buildActSteps(), actingActor, targetNamesToActors(selectedTargets))

func buildActSteps() -> Array:
	return actSteps(selectedAct.type, selectedAct.get("name", ""))

## The data-driven animation steps for a move or item; every other act type
## plays the acting actor's weapon animation.
func actSteps(actType: String, actName: String) -> Array:
	match actType:
		Shootout.ACT_TYPE_MOVES:
			return Shootout.movesData.get(actName, {}).get("animations", [])
		Shootout.ACT_TYPE_ITEMS:
			return Shootout.itemsData.get(actName, {}).get("animations", [])
	return [{ "target": "actingActor" }]

## Applies one act to an already-expanded target set. Taunt redirect resolves
## per name/per protected position before anything is charged, dead entries are
## dropped, and the resolver applies the act's result to the survivors once.
## Returns the actors actually affected so the turn can check their deaths.
func resolveActTargetSet(actType: String, actName: String, actingActor, targetActors: Array) -> Array:
	var candidateNames := []
	for targetActor in targetActors:
		if targetActor != null and is_instance_valid(targetActor) and int(targetActor.get("hp")) > 0:
			candidateNames.append(str(targetActor.name))
	if candidateNames.is_empty():
		return []
	if targetingManager.targetsOpposingSide({ "type": actType, "name": actName }, actingActor.name):
		candidateNames = effectManager.redirectTauntSet(turnManager.sideOfActor(actingActor.name), candidateNames)
	var resolved := []
	var hpBefore := {}
	for targetName in candidateNames:
		var targetActor = getActor(str(targetName))
		if targetActor == null or int(targetActor.hp) <= 0:
			continue
		resolved.append(targetActor)
		hpBefore[targetActor] = int(targetActor.hp)
	if resolved.is_empty():
		return []
	actionResolver.resolveActTargets(actType, actName, actingActor, resolved)
	var damaged := false
	for targetActor in resolved:
		if int(targetActor.hp) < int(hpBefore.get(targetActor, 0)):
			damaged = true
			break
	if focusManager != null:
		focusManager.onActResolved(actingActor, resolved[0], damaged)
	return resolved

func resolveActOnce() -> void:
	if !pendingResolution or battleOver:
		return
	pendingResolution = false
	var actingActor = getActor(turnManager.currentActorName())
	if actingActor == null:
		# The acting actor vanished mid-turn (freed or unregistered): pass the
		# turn instead of leaving the shootout waiting on them forever.
		finishTurn([])
		return
	var resolvedTargets := []
	if playerAction:
		if selectedAct == null:
			finishTurn([])
			return
		var targetNames = selectedTargets if !selectedTargets.is_empty() else [selectedActor]
		resolvedTargets = resolveActTargetSet(selectedAct.type, selectedAct.get("name", ""), actingActor, targetNamesToActors(targetNames))
	else:
		# Enemy acts route through the same resolution path as player acts. The
		# act was chosen when the turn started (so the focus could frame it);
		# choosing again here only happens when nothing was cached.
		var enemyAct = pendingEnemyAct
		if enemyAct.is_empty():
			enemyAct = enemyAI.chooseAct(turnManager.currentActorName())
		if enemyAct.is_empty():
			actingActor.actorTurn.emit()
			finishTurn([])
			return
		if enemyAct.type == Shootout.ACT_TYPE_REPOSITION:
			var delta = -1 if enemyAct.direction == "forward" else 1
			# Same Move animation as the UI picker: slide to the new column.
			repositionActor(actingActor, turnManager.getActorPosition(actingActor.name) + delta)
			actingActor.actorTurn.emit()
			finishTurn([])
			return
		actingActor.actorTurn.emit()
		var enemyNames = enemyAct.get("targetNames", [])
		if !(enemyNames is Array) or enemyNames.is_empty():
			var primaryName = str(enemyAct.get("targetName", ""))
			# A multi act must fall back through the same expansion, never to a
			# single click target whose column the act doesn't allow.
			enemyNames = targetingManager.expandTargets(enemyAct, primaryName, actingActor.name) \
				if targetingManager.isMultiTargetAct(enemyAct) and primaryName != "" \
				else [primaryName]
		resolvedTargets = resolveActTargetSet(enemyAct.type, enemyAct.get("name", ""), actingActor, targetNamesToActors(enemyNames))
	finishTurn(resolvedTargets)

## Accepts one actor or the ordered resolved set; checks every distinct target
## for death and keeps the first target as the Rodeo context.
func finishTurn(targetActors) -> void:
	var targets = asActorArray(targetActors)
	var primaryTarget = targets[0] if !targets.is_empty() else null
	var waitingForAnimation = animationSequencer != null and animationSequencer.running
	if !waitingForAnimation and focusManager != null:
		focusManager.endAct()
	effectManager.onTurnEnd(turnManager.currentActorName())
	# The acting actor is captured before advanceTurn() rolls the turn over:
	# the turn-end Rodeo procs after the settle (below), when the current actor
	# has already changed.
	var turnEndContext = {
		"actor": getActor(turnManager.currentActorName()),
		"target": primaryTarget
	}
	var checkedTargets := {}
	for targetActor in targets:
		if checkedTargets.has(targetActor):
			continue
		checkedTargets[targetActor] = true
		turnManager.checkActorDead(targetActor)
	turnManager.checkBattleEnd()
	turnManager.advanceTurn()
	selectedAct = null
	selectedActor = ""
	selectedTargets = []
	pendingEnemyAct = {}
	_clearTargetHighlights()
	_hideRepositionMarkers()
	if waitingForAnimation:
		if focusManager != null:
			focusManager.syncRestPositionsFromTurnManager()
		if !battleOver and animationSequencer != null and animationSequencer.running:
			await animationSequencer.sequenceDone
		if focusManager != null:
			focusManager.endAct()
	# Turn-end Rodeos proc on a brief beat after the act/reposition animations
	# have settled, and the Rodeo's own move walks the fighter to its new
	# column instead of snapping there — both keep the transition from reading
	# as a jarring jump, and the popup lands on the right fighter.
	var rodeoProcs = not battleOver and rodeoManager != null \
			and rodeoManager.has_method("hasTurnEndRodeo") and rodeoManager.hasTurnEndRodeo()
	if rodeoProcs:
		await get_tree().create_timer(RODEO_PROC_PAUSE).timeout
	var formationBefore := {}
	var actorRegistry = turnManager.get("shootoutActors")
	if actorRegistry is Dictionary:
		for actorSide in actorRegistry:
			for actorName in actorRegistry[actorSide]:
				var fighter = getActor(actorName)
				if fighter != null:
					formationBefore[fighter] = fighter.position
	rodeoManager.trigger(Shootout.RODEO_TRIGGER_TURN_END, turnEndContext)
	for fighter in formationBefore:
		if is_instance_valid(fighter):
			playRepositionSlide(fighter, formationBefore[fighter])
	# Turn effects, deaths and victory resolve immediately; only the hand-off to
	# the next actor waits, giving the focus/recoil a brief moment to settle.
	if !battleOver:
		await get_tree().create_timer(BETWEEN_ACTS_PAUSE).timeout
	actorDone.emit()

func _on_actor_done() -> void:
	if battleOver:
		return
	if turnManager.turnOrder.is_empty():
		rodeoManager.trigger(Shootout.RODEO_TRIGGER_ROUND_END)
		effectManager.onRoundEnd()
		turnManager.createTurnOrder()
		rodeoManager.trigger(Shootout.RODEO_TRIGGER_ROUND_START)
		effectManager.onRoundStart()
		# Poison ticks at round start can kill; clear the dead before acting.
		checkForEffectDeaths()
		turnManager.checkBattleEnd()
	if battleOver:
		return
	startCurrentTurn()

func checkForEffectDeaths() -> void:
	for actorSide in turnManager.shootoutActors.keys():
		for actorName in turnManager.shootoutActors[actorSide].keys():
			var actor = getActor(actorName)
			if actor != null and actor.hp <= 0:
				turnManager.checkActorDead(actor)

func _on_battle_ended(winningSide: String) -> void:
	battleOver = true
	playerHasControl = false
	ui.playerHasControl = false
	ui.hideActsPanel()
	_clearTargetHighlights()
	_hideRepositionMarkers()
	# An act may still be mid-animation when the last fighter drops: release the
	# act focus so the end screen shows the whole street, not a zoomed-in corner.
	if focusManager != null:
		focusManager.endAct()
	rodeoManager.trigger(Shootout.RODEO_TRIGGER_FIGHT_END, { "winningSide": winningSide })
	reconcileAllMxHp()
	var results = {
		"winningSide": winningSide,
		"fled": fled,
		"outcome": fightOutcome(winningSide),
		"party": buildPartyFightState(),
		"beltConsumed": consumedBeltItems.duplicate(true),
		"trailState": encounterTrailState.duplicate(true),
		"rodeoLoot": rodeoManager.consumeLootModifiers()
	}
	results["loot"] = generateLootForFight(results.rodeoLoot, winningSide)
	if encounterSeed >= 0:
		print("Shootout: seeded fight finished — seed %d, request %s [%s/%s], encounter '%s', outcome '%s'" % [
			encounterSeed, str(encounterRequest.encounterPath) if encounterRequest != null else "",
			encounterSource, encounterSourceId, encounterName, str(results.outcome),
		])
	presentFightResults(results)


## Applies the authoritative results and presents the acknowledgment screen.
## Kept independent of scene-tree lookup so the end-flow contract is testable;
## shootoutEnded is not emitted here.
func presentFightResults(results: Dictionary) -> void:
	var applicationResult = Party.applyFightResults(results)
	results["lootResult"] = applicationResult.get("loot", {})
	results["beltResult"] = applicationResult.get("belt", {})
	pendingEndResults = results
	endScreenAcknowledged = false
	# Outcome stinger for the end screen (MusicPlayer; the fight track stops
	# and the scene change after the results brings the next scene's music).
	MusicPlayer.on_shootout_ended(results)
	ui.showEndScreen(results)
	print("Shootout ended. Winner: {winningSide}, outcome: {outcome}".format({
		"winningSide": results.get("winningSide", ""), "outcome": results.get("outcome", "")
	}))


## The result screen is the final confirmation for capacity overflow. Resume
## scene flow only after it is acknowledged, and never emit twice.
func _on_end_screen_continue_pressed() -> void:
	if pendingEndResults.is_empty() or endScreenAcknowledged:
		return
	endScreenAcknowledged = true
	var results = pendingEndResults
	ui.hideEndScreen()
	shootoutEnded.emit(str(results.get("winningSide", "")), results)

## Loot (Docs/System Design/Shootout/Rewards.md): victory only, skipped for
## quest fights that pay out at quest end (encounter "loot": false).
func generateLootForFight(rodeoLoot, winningSide: String) -> Dictionary:
	var empty = { "money": 0, "items": [] }
	if winningSide != Shootout.TEAM_PLAYER or fled or !encounterLootEnabled or lootTableName == "":
		return empty
	# Off-Trail fights produce no reward payload by contract.
	if !bool(encounterTrailState.get("onTrail", false)):
		return empty
	var table = null
	var globals = get_node_or_null("/root/Shootout")
	if globals != null:
		table = globals.lootTablesData.get(lootTableName, null)
	if !(table is Dictionary):
		push_warning("Shootout: unknown loot table {table}".format({ "table": lootTableName }))
		return empty
	return lootGenerator.generateLoot(table, _fightLootModifiers(rodeoLoot), null, encounterZoneId)


## Supported equipment loot affixes merge into the fight's loot
## modifiers. Off-Trail fights returned empty above, so the reward gate is
## never bypassed; rodeo multipliers still compose on top.
func _fightLootModifiers(rodeoLoot: Dictionary) -> Dictionary:
	var itemStatsList := []
	for memberValue in Party.party.values():
		if !(memberValue is Dictionary):
			continue
		var equipment = (memberValue as Dictionary).get("equipment", {})
		if !(equipment is Dictionary):
			continue
		for itemValue in (equipment as Dictionary).values():
			if itemValue is Dictionary and (itemValue as Dictionary).get("stats") is Dictionary:
				itemStatsList.append((itemValue as Dictionary).get("stats"))
	return lootGenerator.mergeLootModifiers(rodeoLoot, lootGenerator.equipmentLootStats(itemStatsList))

func fightOutcome(winningSide: String) -> String:
	if fled:
		return "fled"
	if winningSide == Shootout.TEAM_PLAYER:
		return "victory"
	return "vamoose" if isPartyWiped() else "defeat"

func isPartyWiped() -> bool:
	var state = buildPartyFightState()
	if state.is_empty():
		return false
	for actorName in state:
		if !state[actorName].downed:
			return false
	return true

# Death snapshots so freed actors still report their final state.
func recordActorDeath(actor) -> void:
	if actor != null and Party.party.has(actor.actorName):
		var injury = actor.get("injuryDamage")
		partyFightState[actor.actorName] = {
			"hp": 0,
			"injuryDamage": injury if injury != null else 0,
			"downed": true
		}

## Called only after a successful item resolution. Misses, cancelled acts,
## unknown items and invalid targets never reach here.
func recordBeltConsumption(instanceId: String, combatId: String) -> void:
	consumedBeltItems.append({ "instanceId": instanceId, "combatId": combatId, "quantity": 1 })


func buildPartyFightState() -> Dictionary:
	var state = partyFightState.duplicate(true)
	for actorSide in turnManager.shootoutActors:
		for actorName in turnManager.shootoutActors[actorSide]:
			var actor = getActor(actorName)
			if actor == null or !Party.party.has(actor.actorName) or state.has(actor.actorName):
				continue
			var injury = actor.get("injuryDamage")
			state[actor.actorName] = {
				"hp": actor.hp,
				"injuryDamage": injury if injury != null else 0,
				"downed": actor.hp <= 0
			}
	return state

func spawnDamageNumber(label, color: String, targetPosition: Vector2) -> void:
	var newDamageNumber = DamageNumberScene.instantiate()
	add_child(newDamageNumber)
	newDamageNumber.init(label, color, targetPosition)

func getPositionForColumn(actorSide: String, column) -> Vector2:
	return Shootout.shootoutPositions.get(actorSide, {}).get(column, Vector2.ZERO)

## Single stat-read seam: every modifier source stacks here (Rodeos today,
## effects once that system lands). Used by UI and future systems.
func getModifiedStat(actor, statPath: String, baseValue):
	var value = baseValue
	value = rodeoManager.getStatModifier(actor, statPath, value)
	var eventModifiers = actor.get("eventStatModifiers") if actor != null else null
	if eventModifiers is Array:
		value += EventModifierProjectorScript.totalFor(eventModifiers, statPath)
	if get("effectManager") != null and get("effectManager").has_method("getStatModifier"):
		value = get("effectManager").getStatModifier(actor.name, statPath, value)
	return value


func _classDataForActor(actor) -> Dictionary:
	if actor == null or cylinderManager == null:
		return {}
	var classes = cylinderManager.get("classesData")
	if !(classes is Dictionary):
		return {}
	var classKey = actor.characterClass
	var classData = classes.get(classKey, {})
	return classData if classData is Dictionary else {}


func getEffectiveMxHp(actor) -> int:
	if actor == null:
		return 0
	var baseValue = int(actor.get("baseFightMxHp")) if actor.get("baseFightMxHp") != null else int(actor.mxHp)
	var injuryPenalty = int(actor.get("journeyInjuryPenalty")) if actor.get("journeyInjuryPenalty") != null else 0
	var modifierDelta = int(getModifiedStat(actor, "mxHp", 0))
	return maxi(1, baseValue + modifierDelta - injuryPenalty)


func reconcileMxHp(actor) -> void:
	if actor == null:
		return
	var previousMax = int(actor.mxHp)
	var effective = getEffectiveMxHp(actor)
	actor.mxHp = effective
	if int(actor.hp) >= previousMax or int(actor.hp) > effective:
		actor.hp = effective


func reconcileAllMxHp() -> void:
	if get("turnManager") == null:
		return
	var registry = turnManager.get("shootoutActors")
	if !(registry is Dictionary):
		return
	for side in registry:
		for actorName in registry[side]:
			var actor = registry[side][actorName].get("actor")
			if actor == null and has_method("getActor"):
				actor = getActor(str(actorName))
			reconcileMxHp(actor)


func getCombatStat(actor, statPath: String) -> int:
	if actor == null:
		return 0
	var key = StatCalculatorScript.modifier_stat_path(statPath)
	var stats = actor.stats
	if !(stats is Dictionary):
		stats = {}
	if key == "mxHp":
		return getEffectiveMxHp(actor)
	if key == "sixShootin" or key == "highTailin" or key == "taffyin":
		return maxi(1, int(getModifiedStat(actor, key, int(stats.get(key, -1)))))
	if key.begins_with("damage.lead."):
		var six = maxi(1, int(getModifiedStat(actor, "sixShootin", int(stats.get("sixShootin", -1)))))
		var lead = StatCalculatorScript.lead_value(six)
		return maxi(0, int(getModifiedStat(actor, key, lead)))
	if key == "style":
		var taffyin = maxi(1, int(getModifiedStat(actor, "taffyin", int(stats.get("taffyin", -1)))))
		var defense = stats.get("defense", {})
		var actorStyle = int(defense.get("style", 0)) if defense is Dictionary else 0
		return int(getModifiedStat(actor, key, StatCalculatorScript.style_value(actorStyle, taffyin)))
	if key == "sand":
		var defense = stats.get("defense", {})
		var actorSand = int(defense.get("sand", 0)) if defense is Dictionary else 0
		return int(getModifiedStat(actor, key, StatCalculatorScript.sand_value(actorSand, _classDataForActor(actor))))
	if key.begins_with("damage.explosive."):
		var classData = _classDataForActor(actor)
		var explosive = stats.get("damage", {}).get("explosive", {})
		var amount = int(explosive.get(key.get_slice(".", 2), -1)) if explosive is Dictionary else -1
		var base = StatCalculatorScript.explosive_value(amount, classData)
		return maxi(0, int(getModifiedStat(actor, key, base)))
	return int(getModifiedStat(actor, key, StatCalculatorScript.derived_stat_base(key, stats, _classDataForActor(actor))))


func actorStatsPayload(actor) -> Array:
	return [
		{
			"Name": actor.actorName,
			"HP": actor.hp,
			"Rodeo": rodeoManager.getRodeoDisplayName(actor),
			"Effects": effectManager.displayEffects(actor.name),
			"Cylinder": cylinderManager.getCylinder(actor.name),
			"ChamberIndex": cylinderManager.getChamberIndex(actor.name)
		},
		{
			"SixShootin": getCombatStat(actor, "sixShootin"),
			"HighTailin": getCombatStat(actor, "highTailin"),
			"Taffyin": getCombatStat(actor, "taffyin"),
			"Revolver": getCombatStat(actor, "damage.lead.revolver"),
			"Rifle": getCombatStat(actor, "damage.lead.rifle"),
			"Shotgun": getCombatStat(actor, "damage.lead.shotgun"),
			"Style": getCombatStat(actor, "style"),
			"Sand": getCombatStat(actor, "sand")
		}
	]

func showHoveredActorStats(actorName: String) -> void:
	hoveredActorName = actorName
	var actor = getActor(actorName)
	if actor == null:
		return
	var payload = actorStatsPayload(actor)
	ui.setHoveredActorStats(payload[0], payload[1])

## Stale-exit guard: Godot emits the previous actor's mouse_exited AFTER the
## new actor's mouse_entered when the mouse crosses between touching collision
## boxes in one physics frame (known Viewport._process_picking behavior), so
## an unguarded clear wiped the freshly hovered actor's panel. Only the exit
## of the currently hovered actor clears the panel.
func clearHoveredActorStats(actorName: String = "") -> void:
	if actorName != "" and hoveredActorName != actorName:
		return
	hoveredActorName = ""
	ui.clearHoveredActorStats()

## Turn-order portrait hover mirrors a field hover: outline the matching actor
## and show its stats, so the strip is a readable actor picker even before the
## player moves the mouse over the body.
func _on_turn_order_actor_hovered(actorName: String) -> void:
	var actor = getActor(actorName)
	if actor == null:
		return
	if hoveredActorName != "" and hoveredActorName != actorName:
		var previous = getActor(hoveredActorName)
		if previous != null and previous.has_method("setHovered"):
			previous.setHovered(false)
	if actor.has_method("setHovered"):
		actor.setHovered(true)
	showHoveredActorStats(actorName)

func _on_turn_order_actor_unhovered(actorName: String) -> void:
	var actor = getActor(actorName)
	if actor != null and actor.has_method("setHovered"):
		actor.setHovered(false)
	clearHoveredActorStats(actorName)

func setActorCharacterStats(actorName: String) -> void:
	var actor = getActor(actorName)
	if actor == null:
		return
	var payload = actorStatsPayload(actor)
	ui.setPlayerCharacterStats(payload[0], payload[1])

## Re-reads the panels that display the actor's changing combat state. The
## Cylinder advances during resolution, after the turn-start snapshot, so the
## current-Chamber line and special Chamber mark must update immediately.
func refreshActorStats(actorName: String) -> void:
	if turnManager != null and actorName == turnManager.currentActorName() and turnManager.isPlayerActing(actorName):
		setActorCharacterStats(actorName)
	if hoveredActorName == actorName:
		showHoveredActorStats(actorName)

func _on_shootout_ui_move(moveName: String) -> void:
	if !playerHasControl:
		return
	selectedAct = { "name": moveName, "type": Shootout.ACT_TYPE_MOVES }
	_refreshTargetHighlights()

func _on_shootout_ui_item(itemName: String) -> void:
	if !playerHasControl:
		return
	selectedAct = { "name": itemName, "type": Shootout.ACT_TYPE_ITEMS }
	_refreshTargetHighlights()

## The reposition picker replaced any armed data move: one armed thing at a
## time, so drop the move's target tints and mark the reachable columns.
func _on_shootout_ui_reposition_picker(pickerOpen: bool) -> void:
	_clearTargetHighlights()
	if pickerOpen:
		selectedAct = null
		_showRepositionMarkers()
	else:
		_hideRepositionMarkers()


## Field click while the Move picker is open: the clicked actor's current column
## is the destination. The UI direction buttons remain available, but the field
## actor itself is now the direct reposition target.
func _commit_field_reposition(actorName: String) -> void:
	var actor = getActor(actorName)
	var actingActorName = turnManager.currentActorName()
	var actingActor = getActor(actingActorName)
	if actor == null or actingActor == null:
		return
	var destination = turnManager.getActorPosition(actorName)
	if destination < 0 or destination == turnManager.getActorPosition(actingActorName):
		return
	if !turnManager.canMoveActor(actingActorName, destination):
		return
	ui.hideActsPanel()
	_hideRepositionMarkers()
	playerHasControl = false
	ui.playerHasControl = false
	repositionActor(actingActor, destination)
	actingActor.actorTurn.emit()
	finishTurn(null)


## --- armed-act field feedback ---

## Valid targets of the armed data move/item tint warm on the field (the hover
## outline stays independent: it works on a material, the tint on modulate).
## For a multi act every legal anchor is tinted: clicking any one confirms the
## complete target set that the act will resolve.
func _refreshTargetHighlights() -> void:
	_clearTargetHighlights()
	if selectedAct == null or !playerHasControl:
		return
	if selectedAct.type != Shootout.ACT_TYPE_MOVES and selectedAct.type != Shootout.ACT_TYPE_ITEMS:
		return
	var actingActorName = turnManager.currentActorName()
	for actor in actorsRoot.get_children():
		if !is_instance_valid(actor):
			continue
		if !targetingManager.expandTargets(selectedAct, str(actor.name), actingActorName).is_empty():
			var animations = actor.getAnimations()
			if animations != null:
				animations.modulate = TARGET_TINT
			var targetMarker = actor.get_node_or_null("Highlight")
			if targetMarker != null:
				targetMarker.z_index = -1
				targetMarker.visible = true


func _clearTargetHighlights() -> void:
	for actor in actorsRoot.get_children():
		if !is_instance_valid(actor):
			continue
		var animations = actor.getAnimations()
		if animations != null:
			animations.modulate = Color(1, 1, 1)
		var targetMarker = actor.get_node_or_null("Highlight")
		if targetMarker != null:
			targetMarker.visible = false
			targetMarker.z_index = 0


## A marker on each column the current fighter can slide to; blocked
## directions get no marker (and are greyed out in the picker).
func _showRepositionMarkers() -> void:
	_hideRepositionMarkers()
	var actorName = turnManager.currentActorName()
	var actorSide = turnManager.sideOfActor(actorName)
	if actorSide == "":
		return
	var usability = {}
	for direction in ["forward", "backward"]:
		var delta = -1 if direction == "forward" else 1
		var destination = turnManager.getActorPosition(actorName) + delta
		var reachable = turnManager.canMoveActor(actorName, destination)
		usability[direction.capitalize()] = reachable
		if !reachable:
			continue
		var marker = Sprite2D.new()
		marker.texture = COLUMN_MARKER_TEXTURE
		marker.position = getPositionForColumn(actorSide, destination)
		repositionMarkers[direction] = marker
		repositionMarkersRoot.add_child(marker)
	ui.setDirectionsUsable(usability)


func _hideRepositionMarkers() -> void:
	for marker in repositionMarkers.values():
		if is_instance_valid(marker):
			marker.queue_free()
	repositionMarkers.clear()

# Fleeing is instant in Dust-ups and unlocks after 10 turns in Showdowns
# (decided: enemies never flee). Costs every survivor a portion of MxHp.
func _on_shootout_ui_flee() -> void:
	if !playerHasControl or !playerAction or battleOver or !turnManager.canFlee():
		return
	fled = true
	turnManager.endBattle(Shootout.TEAM_ENEMY)

# Repositioning costs the Move and never advances the Cylinder (decided).
func _on_shootout_ui_reposition(direction: String) -> void:
	if !playerHasControl or !playerAction:
		return
	var actorName = turnManager.currentActorName()
	var actor = getActor(actorName)
	if actor == null:
		return
	var delta = -1 if direction == "forward" else 1
	# Blocked push chains must not spend the Move or close the picker.
	if !turnManager.canMoveActor(actorName, turnManager.getActorPosition(actorName) + delta):
		return
	ui.hideActsPanel()
	_hideRepositionMarkers()
	playerHasControl = false
	ui.playerHasControl = false
	repositionActor(actor, turnManager.getActorPosition(actorName) + delta)
	actor.actorTurn.emit()
	finishTurn(null)


## Reposition act shared by the UI picker and the enemy AI: the turn manager
## commits the squeeze repositioning instantly (positions in the registry are
## the truth), then every fighter the move touched — the mover sliding to the
## new column, the displaced occupants sliding toward the vacated spot —
## travels as a short walk instead of a teleport (Docs/Features and Issues.md).
func repositionActor(actor, column: int) -> bool:
	if actor == null:
		return false
	# Snapshot the whole side: squeeze repositioning also moves everyone
	# between the mover's old and new columns.
	var actorSide = turnManager.sideOfActor(str(actor.name))
	var previousPositions = {}
	for otherName in turnManager.shootoutActors.get(actorSide, {}):
		var other = getActor(otherName)
		if other != null:
			previousPositions[other] = other.position
	if !turnManager.setActorPosition(str(actor.name), column):
		return false
	# playRepositionSlide no-ops on unchanged fighters, so everyone can go
	# through the same path as the mover.
	for other in previousPositions:
		playRepositionSlide(other, previousPositions[other])
	return true


## Short walk tween between the two column spots of the repositioning fighter.
## Purely visual: mechanics resolved already in repositionActor.
func playRepositionSlide(actor, fromPosition: Vector2) -> void:
	if actor == null or !is_instance_valid(actor):
		return
	var toPosition = actor.position
	if toPosition == fromPosition:
		return
	actor.position = fromPosition
	var tween = create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(actor, "position", toPosition, REPOSITION_SLIDE_TIME)

func _on_shootout_ui_item_acts_requested() -> void:
	var actor = getActor(turnManager.currentActorName())
	if actor != null:
		ui.setPlayerCharacterActs(actor.items, Shootout.ACT_TYPE_ITEMS)
