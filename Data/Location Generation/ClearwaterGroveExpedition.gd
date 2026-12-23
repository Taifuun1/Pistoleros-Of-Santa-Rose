extends "res://Data/Location Generation/ClearwaterGrove.gd"

## Clearwater Grove expedition generation definition
## (Docs/System Design/Iterative/Generated Location Polish.md §5.5).
##
## Uses Clearwater Grove's production generation configuration and generated
## layout; every expedition Location shares this definition and spawns all three
## trail herbs with rarity-driven chunk counts.

const HerbDataScript = preload("res://Data/Herbs/HerbData.gd")
const HERB_IDS := ["bee_balm", "st_johns_wort", "yarrow"]


func _init() -> void:
	_applyGenerationConfig("ClearwaterGroveExpedition")


func _applyGenerationConfig(definitionId: String) -> void:
	generationVariables = generationVariables.duplicate(true)
	generationVariables["definitionId"] = definitionId
	generationVariables["ensureInteractableCapacity"] = true
	chunkGenerationTypes = chunkGenerationTypes.duplicate(true)
	var types: Dictionary = chunkGenerationTypes["types"]
	for typeName in types:
		var type: Dictionary = types[typeName]
		type["addInteractables"] = _herbInteractables()


func _herbInteractables() -> Array:
	var interactables := []
	for herbId in HERB_IDS:
		var herb: Dictionary = HerbDataScript.getHerb(herbId)
		interactables.append({
			"name": str(herb.get("displayName", herbId)),
			"herbId": herbId,
			"type": "Herbs",
			"count": HerbDataScript.getChunkSpawnCount(herbId),
			"tileType": "ground",
		})
	return interactables
