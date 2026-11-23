extends Node


# Wyatt Garrett's priority script (commit 21, Docs/System Design/Shootout/Enemy
# AI.md). Below 75% HP the sheriff stops trading shots and ducks behind cover
# while the deputy works: the first passing rule beats all scoring. With no
# rule applying he falls through to his archetype scoring.
var data = {
	"name": "WyattGarrett",
	"rules": [
		{
			"when": { "hpBelow": 0.75 },
			"act": { "type": "Moves", "name": "Duck Down", "targetName": "self" }
		},
	]
}
