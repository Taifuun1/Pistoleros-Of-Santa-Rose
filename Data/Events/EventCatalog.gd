class_name EventCatalog
extends RefCounted

const OVERWORLD_GENERIC_FILE := "res://Data/Events/Overworld/GenericEvents.gd"
const OVERWORLD_ZONE_FILES: Dictionary = {
	"kipley_wilds": "res://Data/Events/Overworld/KipleyWildsEvents.gd",
	"cassidy_hills": "res://Data/Events/Overworld/CassidyHillsEvents.gd",
	"oakley_peak": "res://Data/Events/Overworld/OakleyPeakEvents.gd",
	"urie_prairie": "res://Data/Events/Overworld/UriePrairieEvents.gd",
	"tillhill_marsh": "res://Data/Events/Overworld/TillhillMarshEvents.gd",
	"wild_west": "res://Data/Events/Overworld/WildWestEvents.gd",
}
const SURFACE_FILES := {
	"overworld":
	{
		"generic": OVERWORLD_GENERIC_FILE,
		"zones": OVERWORLD_ZONE_FILES,
	},
	"location":
	{
		"generic": "res://Data/Events/Locations/GenericLocationEvents.gd",
		"zones":
		{
			"kipley_wilds": "res://Data/Events/Locations/KipleyWildsLocationEvents.gd",
			"cassidy_hills": "res://Data/Events/Locations/CassidyHillsLocationEvents.gd",
			"oakley_peak": "res://Data/Events/Locations/OakleyPeakLocationEvents.gd",
			"urie_prairie": "res://Data/Events/Locations/UriePrairieLocationEvents.gd",
			"tillhill_marsh": "res://Data/Events/Locations/TillhillMarshLocationEvents.gd",
			"wild_west": "res://Data/Events/Locations/WildWestLocationEvents.gd",
		},
	},
}

var _poolCache := {}
var _validator = EventDefinitionValidator.new()
var _zoneCatalog = OverworldZoneCatalog.new()


func getPool(surface: String, zoneId: String) -> Dictionary:
	var cacheKey := "%s:%s" % [surface, zoneId]
	if _poolCache.has(cacheKey):
		return (_poolCache[cacheKey] as Dictionary).duplicate(true)
	if !SURFACE_FILES.has(surface):
		return {}
	var config: Dictionary = SURFACE_FILES[surface]
	var rawPool := {}
	var sources := []
	var genericPath := str(config.get("generic", ""))
	if genericPath != "" and ResourceLoader.exists(genericPath):
		sources.append(genericPath)
		var generic := _loadRawEvents(genericPath)
		for titleValue in generic:
			if rawPool.has(str(titleValue)):
				_poolCache[cacheKey] = {}
				return {}
			rawPool[str(titleValue)] = generic[titleValue]
	var zoneFiles: Dictionary = config.get("zones", {})
	if zoneFiles.has(zoneId):
		var zonePath := str(zoneFiles[zoneId])
		if zonePath != "" and ResourceLoader.exists(zonePath):
			sources.append(zonePath)
			var zoneEvents := _loadRawEvents(zonePath)
			for titleValue in zoneEvents:
				if rawPool.has(str(titleValue)):
					_poolCache[cacheKey] = {}
					return {}
				rawPool[str(titleValue)] = zoneEvents[titleValue]
	var canonical: Dictionary = rawPool
	if (
		!_validator.validatePool(canonical, _zoneCatalog).is_empty()
		or !_canonicalPoolValid(rawPool)
	):
		canonical = {}
	_poolCache[cacheKey] = canonical.duplicate(true)
	return canonical


func getEvent(surface: String, zoneId: String, eventId: String) -> Dictionary:
	var pool := getPool(surface, zoneId)
	var value = pool.get(eventId, null)
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


func getTitlePool(surface: String, zoneId: String) -> Dictionary:
	var result := {}
	var pool := getPool(surface, zoneId)
	for eventId in pool:
		var definition: Dictionary = pool[eventId]
		result[str(definition.get("title", eventId))] = definition.duplicate(true)
	return result


func getEventByTitle(surface: String, zoneId: String, title: String) -> Dictionary:
	var pool := getPool(surface, zoneId)
	for eventId in pool:
		var definition: Dictionary = pool[eventId]
		if str(definition.get("title", "")) == title:
			return definition.duplicate(true)
	return {}


func validateAll(zoneCatalog = null) -> Array[String]:
	var errors: Array[String] = []
	var catalog = zoneCatalog if zoneCatalog != null else _zoneCatalog
	for surfaceValue in SURFACE_FILES:
		var surface := str(surfaceValue)
		var config: Dictionary = SURFACE_FILES[surface]
		var genericFile := str(config.get("generic", ""))
		var genericRaw := {}
		if ResourceLoader.exists(genericFile):
			genericRaw = _loadRawEvents(genericFile)
		else:
			errors.append("missing generic event file '%s'" % genericFile)
		if !genericRaw.is_empty():
			if !_canonicalPoolValid(genericRaw):
				errors.append(
					"%s: generic event ids are empty, mismatched or duplicated" % genericFile
				)
			for error in _validator.validatePool(genericRaw, catalog):
				errors.append("%s: %s" % [genericFile, error])
		var zoneFiles: Dictionary = config.get("zones", {})
		for zoneIdValue in zoneFiles:
			var zoneId := str(zoneIdValue)
			if !catalog.hasZone(zoneId):
				errors.append("%s event file key '%s' is not a canonical Zone" % [surface, zoneId])
				continue
			var zoneFile := str(zoneFiles[zoneIdValue])
			if !ResourceLoader.exists(zoneFile):
				continue
			var zoneRaw := _loadRawEvents(zoneFile)
			for eventIdValue in zoneRaw:
				if genericRaw.has(eventIdValue):
					errors.append(
						"%s: event '%s' shadows a generic event id" % [zoneFile, str(eventIdValue)]
					)
			var combined := genericRaw.duplicate(true)
			for eventIdValue in zoneRaw:
				if !combined.has(eventIdValue):
					combined[eventIdValue] = zoneRaw[eventIdValue]
			if !_canonicalPoolValid(combined):
				errors.append("%s: pooled event ids are empty, mismatched or duplicated" % zoneFile)
			for error in _validator.validatePool(combined, catalog):
				errors.append("%s: %s" % [zoneFile, error])
	return errors


func _canonicalPoolValid(rawPool: Dictionary) -> bool:
	var seen := {}
	for eventIdValue in rawPool:
		if typeof(eventIdValue) != TYPE_STRING:
			return false
		var eventId := str(eventIdValue)
		var definition = rawPool[eventIdValue]
		if eventId == "" or !(definition is Dictionary):
			return false
		if str((definition as Dictionary).get("id", "")) != eventId or seen.has(eventId):
			return false
		seen[eventId] = true
	return true


func _loadRawEvents(path: String) -> Dictionary:
	var script = load(path)
	if script == null:
		return {}
	var holder = script.new()
	if holder == null:
		return {}
	var events = holder.get("events") if "events" in holder else null
	if holder is Node:
		holder.free()
	return events.duplicate(true) if events is Dictionary else {}
