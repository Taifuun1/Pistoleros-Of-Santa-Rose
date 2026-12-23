extends "res://Nodes/Interaction/LocationInteractable.gd"

## The town's explicit Trail start (Docs/System Design/System Coherence.md)
## Only this interaction starts a Trail and
## resets rolled stock; ordinary scene changes never do. Like vendor doors, the
## marker is the tile the floating arrow points at and the activation circle is
## centred on it.
##
## Bank Robbery B3.5b: an eligible Lazysprings departure (raise_robbery_funds
## available) preflights the three Clearwater Grove expedition Locations and
## seeds their expedition descriptors/sessions before leaving. A preflight
## failure starts no Trail and changes no scene; a failed seed rolls the Trail
## back.

const ClearwaterGroveExpeditionPlan = preload("res://Data/Location Generation/ClearwaterGroveExpeditionPlan.gd")


func activate() -> void:
	if !canActivate():
		return
	if Locations == null or !Locations.has_method("startTrail"):
		push_warning("TrailDeparture: the authoritative Trail state is unavailable.")
		return
	var plan := _buildExpeditionPlan()
	if bool(plan.get("refused", false)):
		return
	var result: Dictionary = Locations.startTrail()
	if !bool(result.get("success", false)):
		push_warning("TrailDeparture: %s" % str(result.get("reason", "start_failed")))
		return
	if !plan.is_empty():
		var expedition = get_node_or_null("/root/TrailExpedition")
		var seeded: Dictionary = expedition.startExpedition(
			ClearwaterGroveExpeditionPlan.QUEST_ID, int(plan.seed), plan.descriptors) if expedition != null else {}
		if !bool(seeded.get("success", false)):
			# Never leave a half-started expedition behind: the Trail ends again
			# and the party stays in the Town.
			Locations.endTrail()
			push_warning("TrailDeparture: Clearwater Grove expedition seeding failed (%s)." % str(seeded.get("reason", "expedition_unavailable")))
			return
	HelperFunctions.changeScene("overworld")
	activated.emit(self)


## Empty for an ordinary Trail departure. Returns { refused: true } without
## changing anything when the eligible Clearwater Grove expedition cannot be
## prepared.
func _buildExpeditionPlan() -> Dictionary:
	if str(Locations.currentLocation) != "Lazysprings" or !Locations.isCurrentLocationTown():
		return {}
	var quests = get_node_or_null("/root/Quests")
	if quests == null or !quests.has_method("isObjectiveAvailable"):
		return {}
	if !quests.isObjectiveAvailable(ClearwaterGroveExpeditionPlan.QUEST_ID, ClearwaterGroveExpeditionPlan.OBJECTIVE_ID):
		return {}
	var expedition = get_node_or_null("/root/TrailExpedition")
	if expedition == null or expedition.hasExpedition():
		return { "refused": true }
	var seedValue: int = ClearwaterGroveExpeditionPlan.departureSeed(Locations.trailDepartureId + 1)
	var descriptors: Array = ClearwaterGroveExpeditionPlan.buildDescriptors(seedValue)
	var check: Dictionary = ClearwaterGroveExpeditionPlan.validateDescriptors(descriptors)
	if !bool(check.get("success", false)):
		push_warning("TrailDeparture: Clearwater Grove expedition preflight failed (%s)." % str(check.get("reason", "")))
		return { "refused": true }
	return { "seed": seedValue, "descriptors": descriptors }
