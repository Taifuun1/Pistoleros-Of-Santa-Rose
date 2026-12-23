class_name LocationEncounterRequestBuilder
extends RefCounted

## Pure-read direct-Shootout request builder for generated Location chunks
## (WFC 5). Selects the canonical encounter pool and returns one validated
## EncounterRequest without calling SceneManager.

const PURPOSE := "location-chunk-encounter-v1"
const EncounterRequestScript = preload("res://Shootout/EncounterRequest.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")


## @param session GeneratedLocationSession owning the seeded chunk.
## @param chunk Vector2i current logical chunk.
## @param zoneId canonical Zone id for the saved Overworld anchor.
## @param sourceId stable source identity for this chunk's direct Shootout.
## @param origin captured Shootout origin context.
## @param encounterPools EncounterPoolData; production pools load when null.
## @param zoneCatalog OverworldZoneCatalog; a default catalog is built when null.
## @param locationsSource injected trail state source; production resolves autoload.
## @return { success: bool, reason: String, request: EncounterRequest }
static func build(
	session,
	chunk: Vector2i,
	zoneId: String,
	sourceId: String,
	origin: Dictionary,
	encounterPools,
	zoneCatalog = null,
	locationsSource = null
) -> Dictionary:
	if session == null or !session.has_method("hasChunk") or !bool(session.hasChunk(chunk)):
		return _failure("invalid_chunk")
	var zone := zoneId.strip_edges()
	if zone.is_empty():
		return _failure("invalid_zone")
	var catalog = zoneCatalog if zoneCatalog != null else ZoneCatalogScript.new()
	if !catalog.has_method("hasZone") or !bool(catalog.hasZone(zone)):
		return _failure("invalid_zone")
	var identity := sourceId.strip_edges()
	if identity.is_empty():
		return _failure("invalid_source_id")
	var pools = encounterPools
	if pools == null:
		pools = EncounterPoolDataScript.new()
		pools.loadProductionPools()
	var rng: RandomNumberGenerator = session.rngFor(PURPOSE, chunk)
	var selected: Dictionary = pools.selectEncounter(zone, rng, catalog)
	if !bool(selected.get("success", false)):
		return _failure(str(selected.get("reason", "no_pool")))
	var encounterPath := str(selected.get("encounterPath", "")).strip_edges()
	if encounterPath.is_empty():
		return _failure("no_pool")
	var combatSeed := int(rng.randi()) & 0x7fffffff
	var request = EncounterRequestScript.make({
		"encounterPath": encounterPath,
		"zoneId": zone,
		"source": "location_chunk",
		"sourceId": identity,
		"origin": origin.duplicate(true) if origin is Dictionary else {},
		"seed": combatSeed,
	}, catalog, locationsSource)
	if !request.isValid():
		return _failure(request.reason())
	return {
		"success": true,
		"reason": "",
		"request": request,
	}


static func _failure(reason: String) -> Dictionary:
	return {
		"success": false,
		"reason": reason,
		"request": {},
	}
