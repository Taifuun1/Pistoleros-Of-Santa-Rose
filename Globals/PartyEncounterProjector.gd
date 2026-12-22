extends RefCounted
class_name PartyEncounterProjector

const MODE_PARTY := "party"
const MODE_AUTHORED := "authored"


## @param encounterData Dictionary authored encounter definition
## @param formation Array getFightFormation() entries
## @return Dictionary resolved encounter, or {} for invalid input
static func projectEncounter(encounterData: Dictionary, formation) -> Dictionary:
	var mode := str(encounterData.get("playerTeamMode", ""))
	if mode == MODE_AUTHORED:
		return encounterData.duplicate(true)
	if mode != MODE_PARTY or !(formation is Array):
		return {}
	if (formation as Array).is_empty():
		return {}
	var namedPeople := {}
	var occupiedColumns := {}
	for entryValue in formation:
		if !(entryValue is Dictionary):
			return {}
		var memberKey := str((entryValue as Dictionary).get("memberKey", ""))
		var column = (entryValue as Dictionary).get("column", null)
		if memberKey.is_empty() or typeof(column) != TYPE_INT:
			return {}
		if int(column) < 1 or int(column) > 4 or occupiedColumns.has(column) or namedPeople.has(memberKey):
			return {}
		namedPeople[memberKey] = { "positions": [column] }
		occupiedColumns[column] = true
	var projected := encounterData.duplicate(true)
	var teamsValue = projected.get("teams", null)
	if !(teamsValue is Dictionary):
		return {}
	var teams: Dictionary = teamsValue
	var enemyValue = teams.get("enemy team", null)
	if !(enemyValue is Dictionary):
		return {}
	var enemyTeam: Dictionary = enemyValue
	var resolvedTeams := {
		"player team": { "Named People": namedPeople },
		"enemy team": enemyTeam,
	}
	projected["teams"] = resolvedTeams
	return projected
