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
		$Fade.playAnimation("Fade Out")
	else:
		match scene.object:
			"dialog":
				playerAction = true
				$Dialog.setDialog(scene.data.text)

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
## { "object": "quest", "data": { "action": "start", "quest_id": ... } } or
## { "object": "quest", "data": { "action": "complete_objective", "quest_id": ...,
## "objective_id": ... } }. The shot changes only quest state; it never blocks,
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
			accepted = Quests.completeCurrentObjective(questId, objectiveId) or Quests.isObjectiveCompleted(questId, objectiveId)
		_:
			narrativeFailed = true
			push_warning("Cutscene: unknown quest action '%s'." % action)
			return
	if !accepted:
		narrativeFailed = true
		push_warning("Cutscene: quest shot rejected (%s, %s, %s)." % [action, questId, objectiveId])


# ── Party shot ────────────────────────────────────────────────────────────────

## Non-blocking party membership boundary (commit 23):
## { "object": "party", "data": { "action": "recruit", "member": "<key>" } }.
## The shot changes only membership; it never blocks the cutscene.
func _playPartyShot(data: Dictionary) -> void:
	var action := str(data.get("action", ""))
	var member := str(data.get("member", ""))
	if action != "recruit":
		narrativeFailed = true
		push_warning("Cutscene: unknown party action '%s'." % action)
		return
	var result: Dictionary = Party.recruitMember(member)
	var reason := str(result.get("reason", ""))
	if !bool(result.get("success", false)) and reason != "already_recruited":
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
		Locations.currentLocation = cutscene.nextLocation
		# Keep the completed cutscene covered long enough that the next Location
		# does not flash in while the SceneManager begins its own transition.
		await get_tree().create_timer(END_HOLD_SECONDS).timeout
		HelperFunctions.changeScene("location")
		return

	wait = false
	advanceScene()
