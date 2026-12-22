extends AnimationPlayer

var cutscene

var fade = null
var playerAction = false
var wait = true

var pendingAnimations: int = 0
var pendingMoves: int = 0

## Narrative transaction state: a cutscene is committed exactly once, and only
## when every required quest/party shot succeeded.
var narrativeFailed := false
var narrativeCommitted := false
## Linked sequential beat waiting for the fade-out (`nextCutscene`).
var pendingNextCutscene: Dictionary = {}
## Brief black-screen hold after the cutscene commits so the final frame does not
## flash into the Location while the scene transition starts.
const END_HOLD_SECONDS := 0.35


func _ready():
	initCutscene(Cutscene.cutsceneArc, Cutscene.cutsceneName)
	initCamera(cutscene.initialCameraPosition)
	$Fade.playAnimation("Fade In")

func initCutscene(cutsceneArc: String = "Pistoleros Regroup", cutsceneName: String = "Finch Pond") -> void:
	cutscene = load("res://Data/Cutscenes/{cutsceneArc}/{cutsceneName}.gd".format({ "cutsceneArc": cutsceneArc, "cutsceneName": cutsceneName.capitalize().replace(" ", "") })).new().data
	# Cutscenes manage their own songs (MusicPlayer): the data "music" field
	# starts one, and "music" shots switch tracks mid-cutscene.
	MusicPlayer.on_cutscene_started(cutscene)
	$Setting.add_child(load("res://Location/Locations/{cutsceneArc}/{cutsceneName}/{cutsceneNameNoWhitespace}.tscn".format({ "cutsceneArc": cutsceneArc, "cutsceneName": cutsceneName, "cutsceneNameNoWhitespace": cutsceneName.capitalize().replace(" ", "") })).instantiate())
	$Setting.get_children()[$Setting.get_child_count() - 1].get_node("Fade/CanvasLayer/ColorRect").visible = false
	for actorData in cutscene.actors:
		var actor = load("res://Actors/Cutscene/CutsceneActor.tscn").instantiate()
		actor.initCutsceneActor(actorData.type, actorData.name, actorData.position, false, "Idle")
		$Actors.add_child(actor)

func initCamera(position) -> void:
	$Camera2D.position = position

func _process(_delta):
	if !wait and !playerAction:
		advanceScene()

func _input(event):
	if event.is_action_pressed("ui_accept"):
		$Dialog.hide()
		playerAction = false

# Returns the Animations node for a named actor.
func getActor(actorName: String) -> Node:
	return $Actors.get_node(actorName).get_node(actorName)

# Finds a node by name anywhere inside the $Setting subtree.
func getSettingNode(nodeName: String) -> Node:
	return _findNodeByName($Setting, nodeName)

func _findNodeByName(parent: Node, nodeName: String) -> Node:
	for child in parent.get_children():
		if child.name == nodeName:
			return child
		var found = _findNodeByName(child, nodeName)
		if found:
			return found
	return null

func advanceScene() -> void:
	var scene = cutscene.shots.pop_front()

	if scene == null:
		wait = true
		_commitNarrative()
		pendingNextCutscene = _nextCutsceneLink()
		$Fade.playAnimation("Fade Out")
	elif scene.object == "dialog":
		playerAction = true
		var speaker := str(scene.data.get("speaker", scene.data.get("actor", "")))
		$Dialog.setDialog(scene.data.text, speaker)
	else:
		match scene.object:
			"camera":
				$Camera2D.position = scene.data.position

			"wait":
				wait = true
				$Waiter.start(scene.data.time)

			"animation":
				_playAnimationShot(scene.data)

			"particles":
				_playParticlesShot(scene.data)

			"move":
				_playMoveShot(scene.data)

			"quest":
				_playQuestShot(scene.data)

			"party":
				_playPartyShot(scene.data)

			"music":
				# Non-blocking song switch (Docs/System Design/Music player.md):
				# { "object": "music", "data": { "name": "<MusicPlayer track id>" } };
				# an empty name fades the music out.
				MusicPlayer.on_cutscene_music_shot(scene.data)

# ── Sequential beats and hand-off ─────────────────────────────────────────────

## Sequential beats: a cutscene may declare
## { "nextCutscene": { "arc": "<arc>", "name": "<cutscene name>" } }.
## The interpreter commits the current beat, fades, swaps the data/setting/actors
## and plays the linked beat in the same scene, so no trigger or Location
## hand-off exists between linked beats.
func _nextCutsceneLink() -> Dictionary:
	var linkValue = cutscene.get("nextCutscene", {})
	if !(linkValue is Dictionary):
		return {}
	var linkName := str((linkValue as Dictionary).get("name", "")).strip_edges()
	if linkName.is_empty():
		return {}
	return { "arc": str((linkValue as Dictionary).get("arc", Cutscene.cutsceneArc)), "name": linkName }


func _startChainedCutscene(link: Dictionary) -> void:
	for child in $Setting.get_children():
		$Setting.remove_child(child)
		child.queue_free()
	for child in $Actors.get_children():
		$Actors.remove_child(child)
		child.queue_free()
	pendingAnimations = 0
	pendingMoves = 0
	narrativeFailed = false
	narrativeCommitted = false
	playerAction = false
	Cutscene.cutsceneArc = str(link.get("arc", Cutscene.cutsceneArc))
	Cutscene.cutsceneName = str(link.get("name", Cutscene.cutsceneName))
	initCutscene(Cutscene.cutsceneArc, Cutscene.cutsceneName)
	initCamera(cutscene.initialCameraPosition)
	$Fade.playAnimation("Fade In")


## Lands the player after the last beat. `nextLocation` supports the legacy arc
## Location form, a pre-generated Location (Town or WFC) hand-off and an
## Overworld exit; `nextEncounter` hands the beat off to an authored quest
## Shootout instead, so a cutscene can end anywhere the beat requires.
func _leaveCutscene() -> void:
	var encounter = cutscene.get("nextEncounter", {})
	if encounter is Dictionary and !(encounter as Dictionary).is_empty():
		_leaveToEncounter(encounter)
		return
	var destination = cutscene.get("nextLocation", {})
	if !(destination is Dictionary):
		HelperFunctions.changeSceneWhenReady("location")
		return
	var next: Dictionary = destination
	if bool(next.get("overworld", false)):
		var chunkValue = next.get("chunk", null)
		var tileValue = next.get("tile", null)
		if typeof(chunkValue) == TYPE_VECTOR2I and typeof(tileValue) == TYPE_VECTOR2I:
			Overworld.setSpawn(chunkValue, tileValue)
		Locations.currentQuest = ""
		Locations.enterOverworld()
		await get_tree().create_timer(END_HOLD_SECONDS).timeout
		HelperFunctions.changeSceneWhenReady("overworld")
		return
	var sceneKey := str(next.get("sceneKey", ""))
	if sceneKey == "pregenerated_location" or sceneKey == "wfc_location":
		var locationId := str(next.get("location", "")).strip_edges()
		var playerPosition = next.get("playerPosition", Vector2i.ZERO)
		if bool(next.get("isTown", false)):
			Locations.enterTown(locationId)
		else:
			Locations.enterNonTownLocation(locationId)
		Locations.currentLocation = { "location": locationId, "playerPosition": playerPosition }
		await get_tree().create_timer(END_HOLD_SECONDS).timeout
		HelperFunctions.changeSceneWhenReady(sceneKey, { "location": locationId, "playerPosition": playerPosition })
		return
	Locations.currentLocation = next
	await get_tree().create_timer(END_HOLD_SECONDS).timeout
	HelperFunctions.changeSceneWhenReady("location")


## Shootout hand-off: a beat whose gameplay aftermath is a quest fight declares
## `{ "nextEncounter": { encounterPath, zoneId, questId, objectiveId, band,
## origin } }` instead of a `nextLocation`. SceneManager validates the request
## and owns the return context; the objective completes from the acknowledged
## Shootout result, never from the cutscene.
## @param encounter Dictionary authored hand-off; `origin` defaults to the
##        Overworld the beat was triggered from
func _leaveToEncounter(encounter: Dictionary) -> void:
	var options: Dictionary = EncounterRequest.questOptions(
		str(encounter.get("questId", "")),
		str(encounter.get("objectiveId", "")),
		str(encounter.get("encounterPath", "")),
		str(encounter.get("zoneId", "")),
		str(encounter.get("band", "early"))
	)
	options["origin"] = encounter.get("origin", { "sceneKey": "overworld" })
	var sceneManager := HelperFunctions.sceneManagerNode()
	if sceneManager != null and sceneManager.has_method("launchShootout") and bool(sceneManager.call("launchShootout", options)):
		return
	push_warning("Cutscene: '%s' could not hand off to its Shootout; returning to the Overworld." % Cutscene.cutsceneName)
	Locations.currentQuest = ""
	Locations.enterOverworld()
	HelperFunctions.changeSceneWhenReady("overworld")

# ── Animation shot ────────────────────────────────────────────────────────────

func _playAnimationShot(data: Dictionary) -> void:
	var blocking: bool = data.get("blocking", true)

	if blocking:
		wait = true
		pendingAnimations = data.animations.size()

	for entry in data.animations:
		var animNode = getActor(entry.actor)
		# One-shot if blocking so the animation doesn't loop forever;
		# non-one-shot if non-blocking (caller likely wants a looping animation).
		animNode.playAnimation(entry.animation, blocking)
		if blocking:
			# Connect a one-shot lambda that decrements the counter.
			animNode.get_node("AnimationPlayer").animation_finished.connect(
				_onAnimationShotFinished, CONNECT_ONE_SHOT
			)

	if !blocking:
		# Non-blocking: advance immediately so the next shot can run in parallel.
		advanceScene()

func _onAnimationShotFinished(_animName: StringName) -> void:
	pendingAnimations -= 1
	if pendingAnimations <= 0:
		pendingAnimations = 0
		wait = false

# ── Particles shot ────────────────────────────────────────────────────────────

func _playParticlesShot(data: Dictionary) -> void:
	var blocking: bool = data.get("blocking", false)
	var particleNode: Node

	match data.source:
		"setting":
			particleNode = getSettingNode(data.node)
		"actor":
			particleNode = getActor(data.actor).get_node(data.node)

	if particleNode == null:
		push_warning("Cutscene: particles node '%s' not found." % data.node)
		if !blocking:
			advanceScene()
		return

	particleNode.restart()
	particleNode.emitting = true

	if blocking:
		wait = true
		particleNode.finished.connect(_onParticlesShotFinished, CONNECT_ONE_SHOT)
	else:
		advanceScene()

func _onParticlesShotFinished() -> void:
	wait = false

# ── Move shot ─────────────────────────────────────────────────────────────────

func _playMoveShot(data: Dictionary) -> void:
	var blocking: bool = data.get("blocking", true)
	var duration: float = data.get("duration", 1.0)

	if blocking:
		wait = true
		pendingMoves = data.moves.size()

	for entry in data.moves:
		var actorNode = $Actors.get_node(entry.actor)
		var tween = create_tween()
		tween.tween_property(actorNode, "position", Vector2(entry.position), duration)
		if blocking:
			tween.finished.connect(_onMoveShotFinished, CONNECT_ONE_SHOT)

	if !blocking:
		advanceScene()

func _onMoveShotFinished() -> void:
	pendingMoves -= 1
	if pendingMoves <= 0:
		pendingMoves = 0
		wait = false

# ── Quest shot ────────────────────────────────────────────────────────────────

## Non-blocking quest progression boundary (Docs/System Design/Journal/Quests.md):
## { "object": "quest", "data": { "action": "start", "quest_id":... } } or
## { "object": "quest", "data": { "action": "complete_objective", "quest_id":...,
## "objective_id":... } }. The shot changes only quest state; it never blocks,
## and the existing _process loop advances on the next tick.
func _playQuestShot(data: Dictionary) -> void:
	var action := str(data.get("action", ""))
	var questId := str(data.get("quest_id", ""))
	var objectiveId := str(data.get("objective_id", ""))
	var accepted := false
	match action:
		"start":
			accepted = Quests.startQuest(questId) or Quests.isQuestKnown(questId)
		"complete_objective":
			accepted = Quests.completeObjective(questId, objectiveId) or Quests.isObjectiveCompleted(questId, objectiveId)
		_:
			narrativeFailed = true
			push_warning("Cutscene: unknown quest action '%s'." % action)
			return
	if !accepted:
		narrativeFailed = true
		push_warning("Cutscene: quest shot rejected (%s, %s, %s)." % [action, questId, objectiveId])


# ── Party shot ────────────────────────────────────────────────────────────────

## Non-blocking party membership boundary:
## recruit: { "action": "recruit", "member": "<key>" }; depart uses the same shape.
## The shot changes only membership; it never blocks the cutscene.
func _playPartyShot(data: Dictionary) -> void:
	var action := str(data.get("action", ""))
	var member := str(data.get("member", ""))
	var result := {}
	match action:
		"recruit":
			result = Party.recruitMember(member)
		"depart":
			result = Party.departMember(member)
		_:
			narrativeFailed = true
			push_warning("Cutscene: unknown party action '%s'." % action)
			return
	var reason := str(result.get("reason", ""))
	var idempotent := reason == "already_recruited" or reason == "already_departed"
	if !bool(result.get("success", false)) and !idempotent:
		narrativeFailed = true
		push_warning("Cutscene: party shot rejected (%s, %s, %s)." % [action, member, reason])


## Commits the played flag only after the terminating shot. A cutscene with a
## rejected gameplay shot stays unplayed so its trigger can be retried.
func _commitNarrative() -> void:
	if narrativeCommitted:
		return
	narrativeCommitted = true
	if narrativeFailed:
		push_warning("Cutscene: narrative transaction failed; '%s' stays unplayed." % Cutscene.cutsceneName)
		return
	if !Cutscene.commitPlayed(Cutscene.cutsceneName):
		push_warning("Cutscene: failed to commit played flag for '%s'." % Cutscene.cutsceneName)


# ── Existing signal handlers ──────────────────────────────────────────────────

func _on_waiter_timeout() -> void:
	wait = false

func _on_fade_animation_finished(animationName: StringName) -> void:
	if animationName == "Fade Out":
		if !pendingNextCutscene.is_empty():
			var link := pendingNextCutscene
			pendingNextCutscene = {}
			_startChainedCutscene(link)
			return
		_leaveCutscene()
		return

	wait = false
	advanceScene()
