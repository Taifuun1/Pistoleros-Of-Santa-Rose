extends RefCounted

## Debug milestone state commands (Docs/System Design/Iterative/Debug Quest State.md).
##
## Milestones reference these by type, so later quest mechanics add one branch
## here instead of quest-specific debug code. Validation is pure; apply mutates
## only through domain APIs or debug-guarded setters.

const PartyScript = preload("res://Globals/Party.gd")
const TYPES := ["recruit", "fund", "money", "level"]


## @return { success, reason, errors: Array[String] }
static func validate(commandType: String, command: Dictionary, _context: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	match commandType:
		"recruit":
			var members = command.get("members", null)
			if !(members is Array) or (members as Array).is_empty():
				errors.append("recruit needs a non-empty members Array")
			else:
				for memberValue in members:
					if typeof(memberValue) != TYPE_STRING or str(memberValue).strip_edges().is_empty():
						errors.append("recruit members must be non-empty strings")
						break
					var party = _service("Party")
					var authored := false
					if party != null and party.has_method("isAuthoredMember"):
						authored = bool(party.isAuthoredMember(str(memberValue)))
					else:
						var fallbackParty = PartyScript.new()
						authored = bool(fallbackParty.isAuthoredMember(str(memberValue)))
						fallbackParty.free()
					if !authored:
						errors.append("recruit member '%s' is not authored" % str(memberValue))
						break
		"fund":
			if typeof(command.get("amount", null)) != TYPE_INT or int(command.amount) < 0:
				errors.append("fund needs a non-negative integer amount")
		"money":
			if typeof(command.get("amount", null)) != TYPE_INT or int(command.amount) < 0:
				errors.append("money needs a non-negative integer amount")
		"level":
			if typeof(command.get("amount", null)) != TYPE_INT or int(command.amount) < 1:
				errors.append("level needs an integer amount of at least 1")
		_:
			errors.append("unknown command type '%s'" % commandType)
	if errors.is_empty():
		return { "success": true, "reason": "", "errors": [] }
	return { "success": false, "reason": "invalid_command", "errors": errors }


## @return { success, reason }
static func apply(commandType: String, command: Dictionary, context: Dictionary) -> Dictionary:
	match commandType:
		"recruit":
			var party = _service("Party")
			if party == null or !party.has_method("recruitMember"):
				return { "success": false, "reason": "party_unavailable" }
			for memberValue in command.get("members", []):
				var result: Dictionary = party.recruitMember(str(memberValue))
				if !bool(result.get("success", false)) and str(result.get("reason", "")) != "already_recruited":
					return { "success": false, "reason": str(result.get("reason", "recruit_failed")) }
			return { "success": true, "reason": "" }
		"fund":
			var fund = _service("QuestFund")
			var questId := str(context.get("quest_id", ""))
			if fund == null or !fund.has_method("debugSetFund"):
				return { "success": false, "reason": "fund_unavailable" }
			return fund.debugSetFund(questId, int(command.get("amount", 0)))
		"money":
			var partyForMoney = _service("Party")
			if partyForMoney == null:
				return { "success": false, "reason": "party_unavailable" }
			partyForMoney.money = int(command.get("amount", 0))
			if partyForMoney.has_signal("moneyChanged"):
				partyForMoney.moneyChanged.emit()
			return { "success": true, "reason": "" }
		"level":
			var partyForLevel = _service("Party")
			if partyForLevel == null:
				return { "success": false, "reason": "party_unavailable" }
			partyForLevel.level = int(command.get("amount", 1))
			return { "success": true, "reason": "" }
	return { "success": false, "reason": "unknown_command" }


static func _service(name: String) -> Node:
	if Engine.get_main_loop() == null:
		return null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null(name)
