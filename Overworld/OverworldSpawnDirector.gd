extends RefCounted
class_name OverworldSpawnDirector

## Seeded pure visual-party planner (Docs/System Design/Overworld Spawns.md).
## Owns the RNG, validation, eligibility, weighted selection, formation offsets
## and placement checks. It returns plan Dictionaries only; no scene-tree,
## autoload or node access.

const SpawnDataScript = preload("res://Data/Overworld/SpawnData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const ActorAnimationRegistryScript = preload("res://Data/Actors/ActorAnimationRegistry.gd")

var data: Dictionary = {}
var zoneCatalog
var errors: Array = []
var rng := RandomNumberGenerator.new()
var _validPartiesByZone: Dictionary = {}
var _nextPartyId := 1


func _init(spawnData = null, catalog = null, seedValue := -1) -> void:
	if spawnData == null:
		spawnData = SpawnDataScript.new().data
	data = (spawnData as Dictionary).duplicate(true) if spawnData is Dictionary else {}
	zoneCatalog = catalog if catalog != null else ZoneCatalogScript.new()
	if seedValue >= 0:
		rng.seed = seedValue
	else:
		rng.randomize()
	validateData()


func seedRng(seedValue: int) -> void:
	if seedValue >= 0:
		rng.seed = seedValue
	_nextPartyId = 1


func tickSeconds() -> float:
	var value = data.get("tick_seconds", 10.0)
	return float(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] and float(value) > 0.0 else 10.0


func positionAttempts() -> int:
	var value = data.get("position_attempts", 12)
	return maxi(1, int(value)) if typeof(value) == TYPE_INT else 12


func offscreenMarginPixels() -> float:
	var value = data.get("offscreen_margin_pixels", 32.0)
	return maxf(0.0, float(value)) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 32.0


func minimumPlayerDistance() -> float:
	var value = data.get("minimum_player_distance", 96.0)
	return maxf(0.0, float(value)) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 96.0


## Validates data and builds the sanitized valid-party tables used by planning.
func validateData() -> Array:
	errors = []
	_validPartiesByZone = {}
	if !(data is Dictionary) or data.is_empty():
		errors.append("spawn data must be a non-empty Dictionary")
		return errors
	_validateTopLevel()
	var zonesValue = data.get("zones", {})
	if !(zonesValue is Dictionary):
		errors.append("zones must be a Dictionary")
		return errors
	var registry = ActorAnimationRegistryScript.new()
	var zoneIds = []
	for zoneIdValue in zonesValue:
		zoneIds.append(str(zoneIdValue))
	zoneIds.sort()
	for zoneId in zoneIds:
		_validateZone(zoneId, zonesValue[zoneId], registry)
	return errors


func _validateTopLevel() -> void:
	for key in ["tick_seconds", "offscreen_margin_pixels", "minimum_player_distance"]:
		var value = data.get(key, null)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or !is_finite(float(value)) or float(value) < 0.0:
			errors.append("%s must be a finite non-negative number" % key)
		elif key == "tick_seconds" and float(value) <= 0.0:
			errors.append("tick_seconds must be positive")
	var attempts = data.get("position_attempts", null)
	if typeof(attempts) != TYPE_INT or int(attempts) <= 0:
		errors.append("position_attempts must be a positive integer")


func _validateZone(zoneId: String, zoneValue, registry) -> void:
	if zoneId == "" or !zoneCatalog.hasZone(zoneId):
		errors.append("zone '%s': unknown canonical Zone id" % zoneId)
		return
	if !(zoneValue is Dictionary):
		errors.append("zone '%s': must be a Dictionary" % zoneId)
		return
	var zoneValid := true
	var chance = zoneValue.get("spawn_chance", null)
	if typeof(chance) not in [TYPE_INT, TYPE_FLOAT] or !is_finite(float(chance)) or float(chance) < 0.0 or float(chance) > 1.0:
		errors.append("zone '%s': spawn_chance must be between 0 and 1" % zoneId)
		zoneValid = false
	var maxParties = zoneValue.get("max_parties", null)
	if typeof(maxParties) != TYPE_INT or int(maxParties) <= 0:
		errors.append("zone '%s': max_parties must be a positive integer" % zoneId)
		zoneValid = false
	var maxActors = zoneValue.get("max_actors", null)
	if typeof(maxActors) != TYPE_INT or int(maxActors) <= 0:
		errors.append("zone '%s': max_actors must be a positive integer" % zoneId)
		zoneValid = false
	var partiesValue = zoneValue.get("parties", null)
	if !(partiesValue is Array):
		errors.append("zone '%s': parties must be an Array" % zoneId)
		return
	var validParties := []
	var seenIds := {}
	for index in partiesValue.size():
		var party = _validateParty(zoneId, index, partiesValue[index], int(maxActors) if typeof(maxActors) == TYPE_INT else 0, registry)
		if party.is_empty():
			continue
		if seenIds.has(party.id):
			errors.append("zone '%s': duplicate party id '%s'" % [zoneId, party.id])
			continue
		seenIds[party.id] = true
		validParties.append(party)
	if zoneValid:
		_validPartiesByZone[zoneId] = {
			"spawn_chance": float(chance),
			"max_parties": int(maxParties),
			"max_actors": int(maxActors),
			"parties": validParties,
		}


func _validateParty(zoneId: String, index: int, partyValue, zoneMaxActors: int, registry) -> Dictionary:
	var prefix := "zone '%s' party %d" % [zoneId, index]
	if !(partyValue is Dictionary):
		errors.append("%s: must be a Dictionary" % prefix)
		return {}
	var partyId := str(partyValue.get("id", "")).strip_edges()
	if partyId == "":
		errors.append("%s: missing id" % prefix)
		return {}
	prefix = "zone '%s' party '%s'" % [zoneId, partyId]
	var weightValue = partyValue.get("weight", null)
	if typeof(weightValue) not in [TYPE_INT, TYPE_FLOAT] or !is_finite(float(weightValue)) or float(weightValue) < 0.0:
		errors.append("%s: weight must be finite and non-negative" % prefix)
		return {}
	var maxAlive := 0
	if partyValue.has("max_alive"):
		var maxAliveValue = partyValue.get("max_alive")
		if typeof(maxAliveValue) != TYPE_INT or int(maxAliveValue) <= 0:
			errors.append("%s: max_alive must be a positive integer" % prefix)
			return {}
		maxAlive = int(maxAliveValue)
	var lifetime = null
	if partyValue.has("lifetime_seconds"):
		var lifetimeValue = partyValue.get("lifetime_seconds")
		if !(lifetimeValue is Array) or lifetimeValue.size() != 2:
			errors.append("%s: lifetime_seconds must be [min, max]" % prefix)
			return {}
		var lifetimeMin = lifetimeValue[0]
		var lifetimeMax = lifetimeValue[1]
		if typeof(lifetimeMin) not in [TYPE_INT, TYPE_FLOAT] or typeof(lifetimeMax) not in [TYPE_INT, TYPE_FLOAT] or !is_finite(float(lifetimeMin)) or !is_finite(float(lifetimeMax)) or float(lifetimeMin) < 0.0 or float(lifetimeMax) < float(lifetimeMin):
			errors.append("%s: lifetime_seconds must be finite with max >= min >= 0" % prefix)
			return {}
		lifetime = [float(lifetimeMin), float(lifetimeMax)]
	var membersValue = partyValue.get("members", null)
	if !(membersValue is Array) or membersValue.is_empty():
		errors.append("%s: members must be a non-empty Array" % prefix)
		return {}
	var members := []
	for memberValue in membersValue:
		if !(memberValue is Dictionary):
			errors.append("%s: member must be a Dictionary" % prefix)
			return {}
		var actorType := str(memberValue.get("type", "")).strip_edges()
		var actorName := str(memberValue.get("name", "")).strip_edges()
		var countValue = memberValue.get("count", null)
		if actorType == "" or actorName == "":
			errors.append("%s: member needs type and name" % prefix)
			return {}
		if typeof(countValue) != TYPE_INT or int(countValue) <= 0:
			errors.append("%s: member count must be a positive integer" % prefix)
			return {}
		if !_hasActorAnimation(registry, actorName):
			errors.append("%s: animation asset missing for actor '%s' (%s)" % [prefix, actorName, actorType])
			return {}
		for _index in int(countValue):
			members.append({ "type": actorType, "name": actorName })
	if zoneMaxActors > 0 and members.size() > zoneMaxActors:
		errors.append("%s: party size %d exceeds zone max_actors %d" % [prefix, members.size(), zoneMaxActors])
		return {}
	return {
		"id": partyId,
		"weight": float(weightValue),
		"max_alive": maxAlive,
		"lifetime_seconds": lifetime,
		"members": members,
		"actorCount": members.size(),
	}


func _hasActorAnimation(registry, actorName: String) -> bool:
	var actorId := actorName.capitalize().replace(" ", "")
	while actorId.length() > 0 and actorId.right(1).is_valid_int():
		actorId = actorId.left(actorId.length() - 1)
	if !registry.hasActor(actorId):
		return false
	var states: Dictionary = registry.getStates(actorId)
	var idleState = states.get(registry.defaultIdleFor(actorId), null)
	if !(idleState is Dictionary):
		return false
	var sheetPath = str(idleState.get("sheet", ""))
	return sheetPath != "" and FileAccess.file_exists(sheetPath)



## Plans at most one party per represented Zone. Pure data in, pure plans out.
## placementContext keys: chunk_size, chunk_tiles, reserved_tiles, visible_rect,
## player_position, coordinates.
func planTick(loadedChunks: Array, partyRecords: Array, nowSeconds: float, placementContext: Dictionary) -> Array:
	var plans := []
	var coordinates = placementContext.get("coordinates", null)
	var chunkTiles: Dictionary = placementContext.get("chunk_tiles", {})
	if coordinates == null or chunkTiles.is_empty():
		return plans
	var chunks := []
	var chunkSeen := {}
	for value in loadedChunks:
		if !(value is Vector2i) or chunkSeen.has(value):
			continue
		if !chunkTiles.has(value) or (chunkTiles[value] as Dictionary).is_empty():
			continue
		chunkSeen[value] = true
		chunks.append(value)
	chunks.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	if chunks.is_empty():
		return plans

	var zoneChunks := {}
	var zoneIds := []
	for chunk in chunks:
		var zoneId: String = zoneCatalog.zoneForChunk(chunk)
		if zoneId == "" or !_validPartiesByZone.has(zoneId):
			continue
		if !zoneChunks.has(zoneId):
			zoneChunks[zoneId] = []
			zoneIds.append(zoneId)
		zoneChunks[zoneId].append(chunk)
	zoneIds.sort()

	var recordsByZone := {}
	for value in partyRecords:
		if !(value is Dictionary):
			continue
		var recordZone := str(value.get("zone", ""))
		if !recordsByZone.has(recordZone):
			recordsByZone[recordZone] = []
		recordsByZone[recordZone].append(value)

	for zoneId in zoneIds:
		var table: Dictionary = _validPartiesByZone[zoneId]
		var records: Array = recordsByZone.get(zoneId, [])
		var partyCount := records.size()
		var actorCount := 0
		for record in records:
			actorCount += int(record.get("actorCount", 1))
		if partyCount >= int(table.max_parties) or actorCount >= int(table.max_actors):
			continue
		var spawnChance := float(table.spawn_chance)
		if spawnChance <= 0.0:
			continue
		if rng.randf() > spawnChance:
			continue
		var eligible := []
		var totalWeight := 0.0
		for party in table.parties:
			if int(party.max_alive) > 0:
				var alive := 0
				for record in records:
					if str(record.get("definitionId", "")) == party.id:
						alive += 1
				if alive >= int(party.max_alive):
					continue
			if actorCount + int(party.actorCount) > int(table.max_actors):
				continue
			eligible.append(party)
			totalWeight += float(party.weight)
		if eligible.is_empty() or totalWeight <= 0.0:
			continue
		var chosen = _weightedPick(eligible, totalWeight)
		if chosen.is_empty():
			continue
		var plan = _tryPlan(zoneId, chosen, zoneChunks[zoneId], nowSeconds, placementContext)
		if !plan.is_empty():
			plans.append(plan)
	return plans


func _weightedPick(eligible: Array, totalWeight: float) -> Dictionary:
	var roll := rng.randf() * totalWeight
	var running := 0.0
	for party in eligible:
		if float(party.weight) <= 0.0:
			continue
		running += float(party.weight)
		if roll <= running:
			return party
	for index in range(eligible.size() - 1, -1, -1):
		if float(eligible[index].weight) > 0.0:
			return eligible[index]
	return {}



func _tryPlan(zoneId: String, party: Dictionary, zoneChunks: Array, nowSeconds: float, placementContext: Dictionary) -> Dictionary:
	var offsets := formationOffsets(int(party.actorCount))
	var members := []
	for index in party.members.size():
		members.append({
			"type": str(party.members[index].type),
			"name": str(party.members[index].name),
			"offset": offsets[index],
		})
	var lifetime = party.lifetime_seconds
	var expiresAt := INF
	if lifetime is Array:
		if is_equal_approx(float(lifetime[0]), float(lifetime[1])):
			expiresAt = nowSeconds + float(lifetime[0])
		else:
			expiresAt = nowSeconds + rng.randf_range(float(lifetime[0]), float(lifetime[1]))
	var coordinates = placementContext.coordinates
	var chunkSize: Vector2i = placementContext.get("chunk_size", Vector2i(64, 64))
	var chunkTiles: Dictionary = placementContext.get("chunk_tiles", {})
	var reservedTiles: Dictionary = placementContext.get("reserved_tiles", {})
	var visibleRect: Rect2 = placementContext.get("visible_rect", Rect2())
	var paddedVisible := visibleRect.grow(offscreenMarginPixels())
	var playerPosition: Vector2 = placementContext.get("player_position", Vector2.ZERO)
	var minDistance := minimumPlayerDistance()
	for _attempt in positionAttempts():
		var chunk: Vector2i = zoneChunks[rng.randi_range(0, zoneChunks.size() - 1)]
		if zoneCatalog.zoneForChunk(chunk) != zoneId:
			continue
		var tile := Vector2i(rng.randi_range(0, chunkSize.x - 1), rng.randi_range(0, chunkSize.y - 1))
		var anchor: Vector2 = coordinates.chunkTileToWorld(chunk, tile)
		var valid := true
		var usedWorld := []
		for member in members:
			var memberWorld: Vector2 = anchor + member.offset
			for other in usedWorld:
				if memberWorld.distance_to(other) < 1.0:
					valid = false
					break
			if !valid:
				break
			usedWorld.append(memberWorld)
			if paddedVisible.has_point(memberWorld) or memberWorld.distance_to(playerPosition) < minDistance:
				valid = false
				break
			var cell: Vector2i = coordinates.worldToCell(memberWorld)
			var local: Dictionary = coordinates.cellToChunkTile(cell)
			if local.chunk != chunk:
				valid = false
				break
			var localTile: Vector2i = local.tile
			if !(chunkTiles.get(chunk, {}) as Dictionary).has(localTile):
				valid = false
				break
			if (reservedTiles.get(chunk, {}) as Dictionary).has(localTile):
				valid = false
				break
		if !valid:
			continue
		var plan := {
			"partyId": _nextPartyId,
			"definitionId": party.id,
			"zone": zoneId,
			"chunk": chunk,
			"anchor": anchor,
			"members": members.duplicate(true),
			"expiresAt": expiresAt,
		}
		_nextPartyId += 1
		return plan
	return {}


## Deterministic local formation offsets: 16 px alternating around the anchor,
## four per row, with later rows stepping down 8 px.
func formationOffsets(count: int) -> Array:
	var offsets := []
	for index in maxi(0, count):
		var row := index >> 2
		var column := index % 4
		var slot := row * 4 + column
		var side := -1.0 if slot % 2 == 0 else 1.0
		var distance := 8.0 + 16.0 * float(slot >> 1)
		offsets.append(Vector2(side * distance, float(row) * 8.0))
	return offsets
