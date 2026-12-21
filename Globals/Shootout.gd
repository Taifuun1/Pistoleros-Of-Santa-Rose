extends Node


const TEAM_PLAYER = "player team"
const TEAM_ENEMY = "enemy team"

const ACT_TYPE_ATTACK = "Attack"
const ACT_TYPE_MOVES = "Moves"
const ACT_TYPE_ITEMS = "Items"
const ACT_TYPE_REPOSITION = "Reposition"

const RODEO_TRIGGER_FIGHT_START = "fight_start"
const RODEO_TRIGGER_FIGHT_END = "fight_end"
const RODEO_TRIGGER_ROUND_START = "round_start"
const RODEO_TRIGGER_ROUND_END = "round_end"
const RODEO_TRIGGER_TURN_START = "turn_start"
const RODEO_TRIGGER_TURN_END = "turn_end"
const RODEO_TRIGGER_ALWAYS = "always"

# Encounter launcher: SceneManager installs one validated EncounterRequest here
# before switching to the Shootout scene. The scene consumes it exactly once;
# no production request means a direct debug run, never a silent production
# path.
var pendingRequest = null


func setPendingRequest(request) -> bool:
	if pendingRequest != null:
		return false
	pendingRequest = request
	return true


func consumePendingRequest():
	var request = pendingRequest
	pendingRequest = null
	return request


func clearPendingRequest() -> void:
	pendingRequest = null


## Reads the encounter data the next Shootout will consume without consuming or
## clearing the pending request. No pending request resolves the debug default.
func loadPendingEncounterData() -> Dictionary:
	if pendingRequest == null:
		return _loadEncounterScript(DEFAULT_ENCOUNTER_PATH)
	if !pendingRequest.has_method("isValid") or !pendingRequest.isValid():
		return {}
	return _loadEncounterScript(str(pendingRequest.encounterPath))


func _loadEncounterScript(path: String) -> Dictionary:
	if path == "" or !ResourceLoader.exists(path):
		return {}
	var script = load(path)
	if script == null:
		return {}
	var holder = script.new()
	if holder == null or !("data" in holder):
		if holder != null:
			holder.free()
		return {}
	var data: Dictionary = holder.data.duplicate(true)
	holder.free()
	return data


## Encounter-authored flair/flairPool/legacy flavor resolution. Explicit text
## wins, then the resolved pool, then the dustup fallback; punctuation is never
## doubled.
func resolveFlairText(encounterData: Dictionary, rng: RandomNumberGenerator = null) -> String:
	var explicit := str(encounterData.get("flair", "")).strip_edges()
	if explicit == "":
		explicit = str(encounterData.get("flavor", "")).strip_edges()
	if explicit != "":
		return _exclaim(explicit)
	var poolId := str(encounterData.get("flairPool", "")).strip_edges()
	if poolId == "":
		poolId = str(encounterData.get("kind", "dustup")).strip_edges()
	if !FLAIR_POOLS.has(poolId):
		poolId = "dustup"
	var pool: Array = FLAIR_POOLS[poolId]
	if pool.is_empty():
		return FLAIR_FALLBACK
	var index := rng.randi_range(0, pool.size() - 1) if rng != null else randi() % pool.size()
	var text := str(pool[index]).strip_edges()
	return _exclaim(text) if text != "" else FLAIR_FALLBACK


func _exclaim(text: String) -> String:
	var trimmed := text.strip_edges()
	if trimmed == "":
		return FLAIR_FALLBACK
	return trimmed if trimmed.ends_with("!") else trimmed + "!"

const DEFAULT_ENCOUNTER_PATH := "res://Data/Shootout/Encounters/RatAmbush.gd"
const FLAIR_FALLBACK := "Shootout!"
## Canonical pre-Shootout flair pools (Docs/Names.md#shootout-flair-names).
## Kept here as the sole runtime copy; Names.md remains the content source.
const FLAIR_POOLS = {
	"dustup": ["Scuffle!", "Tussle!", "Brawl!", "Scrape!", "Hold-up!"],
	"showdown": ["Draw!", "Sling!", "Duel!", "Shoot!", "Blast!"],
	"quest": ["It's the Feds!", "El duelo!", "He's back!", "Cheats!", "High Noon!"],
}

var shootoutPositions = {
	"player team": {
		1: Vector2i(270, 222),
		2: Vector2i(240, 222),
		3: Vector2i(210, 222),
		4: Vector2i(180, 222)
	},
	"enemy team": {
		1: Vector2i(350, 222),
		2: Vector2i(380, 222),
		3: Vector2i(410, 222),
		4: Vector2i(440, 222)
	}
}

var movesData = {}
var itemsData = {}
var rodeosData = {}
var classesData = {}
var aiData = {}
var lootTablesData = {}


func _ready():
	loadData()

func loadData() -> void:
	movesData = loadDataFolder("res://Data/Shootout/Moves")
	itemsData = loadDataFolder("res://Data/Shootout/Items")
	rodeosData = loadDataFolder("res://Data/Shootout/Rodeos")
	classesData = loadDataFolder("res://Data/Shootout/Classes")
	if DirAccess.dir_exists_absolute("res://Data/Shootout/AI"):
		aiData = loadDataFolder("res://Data/Shootout/AI")
	lootTablesData = loadDataFolder("res://Data/Shootout/LootTables")

func loadDataFolder(folderPath: String) -> Dictionary:
	var data = {}
	for fileName in DirAccess.get_files_at(folderPath):
		if !fileName.ends_with(".gd"):
			continue
		var entry = load("{folderPath}/{fileName}".format({
			"folderPath": folderPath,
			"fileName": fileName
		})).new()
		var entryData = entry.get("data")
		if entryData != null:
			data[entryData.name] = entryData
		if entry is Node:
			entry.free()
	return data

func checkIfActorIsOnSide(actorName, actorSide, shootoutActors):
	return shootoutActors.has(actorSide) and shootoutActors[actorSide].has(actorName)
