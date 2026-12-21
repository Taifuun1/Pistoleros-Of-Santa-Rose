extends Node


# Oakley Peak Zone events. A mountain crew holds the snowline pass; the
# encounter choice resolves through the shared Oakley Peak encounter pool.
# Unmapped outcomes stay explicit `none` choices.
var events = {
	"Snowline Lookout": {
		"text": "A rifleman is picking his way down the snowline ridge above the road, with two more guns waiting in the rocks behind him. He stops when he sees you watching and levels the rifle across the pass.",
		"image_type": "encounter",
		"choices": [
			{
				"label": "Draw on the ridge crew",
				"result": "fight_oakley_ridge",
				"outcome": { "kind": "encounter", "poolZone": "oakley_peak" }
			},
			{
				"label": "Keep to the low road",
				"result": "leave_oakley_ridge",
				"outcome": { "kind": "none" }
			}
		]
	},
	"Ridge Shelter": {
		"text": "A windbreak of black rock offers the first real shelter you have seen all day. The wind drops behind it, and there is enough dry wood for a small fire.",
		"image_type": "weather",
		"choices": [
			{ "label": "Make camp and rest", "result": "rest_ridge_shelter", "outcome": { "kind": "recover", "amount": 2 } },
			{ "label": "Push on before the weather turns", "result": "leave_ridge_shelter", "outcome": { "kind": "none" } }
		]
	}
}