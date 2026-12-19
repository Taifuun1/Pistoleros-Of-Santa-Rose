extends Control

const CHIP_SCENE: PackedScene = preload("res://Minigames/Poker/Chip.tscn")
const CHIP_SIZE := Vector2(12, 10)
const STACK_WIDTH := 24.0
const STACK_HEIGHT := 55.0
const CHIP_VERTICAL_OFFSET := 2.0
const MAX_UNIT_CHIPS := 30
const CHIP_VALUES := [25, 5, 1]
const CHIP_STAGGER_DURATION := 0.02
const CHIP_PULSE_DURATION := 0.18
const CHIP_PULSE_SCALE := 1.35

var playerContribution := 0
var totalPot := 0
var lastChangedStack := ""
var lastChangedStacks: Array = []
var newestChip: Control = null
var newestPlayerChip: Control = null
var newestPotChip: Control = null

@onready var playerStack: Control = $PlayerStack
@onready var potStack: Control = $PotStack
@onready var playerAmountLabel: Label = $PlayerAmount
@onready var totalAmountLabel: Label = $TotalAmount


## @param newPlayerContribution int current player's table contribution
## @param newTotalPot int total of every table contribution
func setBetAmount(newPlayerContribution: int, newTotalPot: int) -> void:
	var normalizedPlayer := maxi(0, newPlayerContribution)
	var normalizedPot := maxi(0, newTotalPot)
	var changed := []
	if normalizedPlayer != playerContribution:
		playerContribution = normalizedPlayer
		_ensureStacks()
		newestPlayerChip = _rebuildStack(playerStack, playerContribution)
		changed.append("player")
	if normalizedPot != totalPot:
		totalPot = normalizedPot
		_ensureStacks()
		newestPotChip = _rebuildStack(potStack, totalPot)
		changed.append("pot")
	lastChangedStacks = changed
	if changed.is_empty():
		lastChangedStack = ""
	elif changed.size() == 1:
		lastChangedStack = str(changed[0])
	else:
		lastChangedStack = "both"
	if changed.has("pot"):
		newestChip = newestPotChip
	elif changed.has("player"):
		newestChip = newestPlayerChip
	_updateAmountLabels()


## @return int summed denomination of the player-contribution stack
func getDisplayedPlayerAmount() -> int:
	_ensureStacks()
	return _stackValue(playerStack)


## @return int summed denomination of the pot stack
func getDisplayedPotAmount() -> int:
	_ensureStacks()
	return _stackValue(potStack)


## @return int number of chip sprites in the player-contribution stack
func getPlayerChipCount() -> int:
	_ensureStacks()
	return playerStack.get_child_count() if playerStack != null else 0


## @return int number of chip sprites in the pot stack
func getPotChipCount() -> int:
	_ensureStacks()
	return potStack.get_child_count() if potStack != null else 0


func _ready() -> void:
	_ensureStacks()
	_layoutExistingChips()
	_updateAmountLabels()


func _ensureStacks() -> void:
	if playerStack == null:
		playerStack = get_node_or_null("PlayerStack")
	if potStack == null:
		potStack = get_node_or_null("PotStack")
	if playerAmountLabel == null:
		playerAmountLabel = get_node_or_null("PlayerAmount")
	if totalAmountLabel == null:
		totalAmountLabel = get_node_or_null("TotalAmount")


func _updateAmountLabels() -> void:
	_ensureStacks()
	if playerAmountLabel != null:
		playerAmountLabel.text = str(playerContribution)
	if totalAmountLabel != null:
		totalAmountLabel.text = str(totalPot)


func _stackValue(stack: Control) -> int:
	if stack == null:
		return 0
	var total := 0
	for child in stack.get_children():
		total += int(child.get("value")) if child.get("value") != null else 1
	return total


func _chipValuesForAmount(amount: int) -> Array:
	var values := []
	if amount <= 0:
		return values
	if amount <= MAX_UNIT_CHIPS:
		for _index in amount:
			values.append(1)
		return values
	var remaining := amount
	for denomination in CHIP_VALUES:
		while remaining >= int(denomination):
			values.append(int(denomination))
			remaining -= int(denomination)
	return values


func _rebuildStack(stack: Control, amount: int) -> Control:
	if stack == null:
		return null
	for child in stack.get_children():
		stack.remove_child(child)
		child.queue_free()
	var values := _chipValuesForAmount(amount)
	var newest: Control = null
	for index in values.size():
		var chip = CHIP_SCENE.instantiate()
		chip.init(int(values[index]))
		stack.add_child(chip)
		chip.position = _chipPosition(index, values.size())
		chip.pivot_offset = chip.size * 0.5
		if is_inside_tree():
			chip.scale = Vector2(0.7, 0.7)
			var appearTween := create_tween()
			appearTween.tween_interval(CHIP_STAGGER_DURATION * float(mini(index, 8)))
			appearTween.tween_property(chip, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			chip.scale = Vector2.ONE
		newest = chip
	if newest != null:
		newest.scale = Vector2(CHIP_PULSE_SCALE, CHIP_PULSE_SCALE)
		if is_inside_tree():
			var pulseTween := create_tween()
			pulseTween.tween_property(newest, "scale", Vector2.ONE, CHIP_PULSE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return newest


func _chipPosition(index: int, chipCount: int = 1) -> Vector2:
	var x := (STACK_WIDTH - CHIP_SIZE.x) * 0.5
	var availableHeight := maxf(0.0, STACK_HEIGHT - CHIP_SIZE.y)
	var spacing := CHIP_VERTICAL_OFFSET
	if chipCount > 1:
		spacing = minf(CHIP_VERTICAL_OFFSET, availableHeight / float(chipCount - 1))
	var y := availableHeight - float(index) * spacing
	return Vector2(x, y)


func _layoutExistingChips() -> void:
	for stack in [playerStack, potStack]:
		if stack == null:
			continue
		for index in stack.get_child_count():
			var child = stack.get_child(index)
			if child is Control:
				child.position = _chipPosition(index, stack.get_child_count())
