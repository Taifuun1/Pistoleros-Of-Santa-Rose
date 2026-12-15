extends Node

## Pistoleros Regroup debug milestones (Docs/System Design/Iterative/Debug Quest State.md).
## Scene jumps are intentionally omitted for the tutorial (its Locations use the
## legacy generic loader); Phase 1 applies state only.

var data = {
	"quest_id": "pistoleros_regroup",
	"cutscene_arc": "Pistoleros Regroup",
	"milestones": [
		{
			"id": "entry",
			"label": "Tutorial started — no objectives",
			"completed_objectives": [],
			"cutscenes": [],
			"commands": [],
			"notes": "Applies the quest entry state without playing the opening beat.",
		},
		{
			"id": "complete",
			"label": "Tutorial complete — gang recruited",
			"completed_objectives": ["find_gwyneth", "find_aiyana", "find_manuel", "find_morrison", "regroup_pistoleros_of_santa_rose"],
			"cutscenes": ["Finch Pond", "Pine Meadows", "Great Fall Ridge", "Blackberry Retreat", "Littlehill Grove"],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
			],
			"notes": "Prologue cutscenes are flagged played, so Bank Robbery entry gates are open.",
		},
	],
}
