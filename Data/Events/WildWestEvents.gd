extends Node


# Wild West Zone events (Docs/System Design/First Steps Implementation Plan.md,
# commit 2). Choice outcomes are explicit; the encounter choice resolves
# through the shared Wild West encounter pool and SceneManager launcher.
var events = {
	"Canyon Cache Raiders": {
		"text": "Three armed raiders are dragging supplies out of a trail cache. They freeze when they see you, hands dropping toward their irons.",
		"image_type": "encounter",
		"choices": [
			{
				"label": "Draw on the raiders",
				"result": "fight_cache_raiders",
				"outcome": { "kind": "encounter", "poolZone": "wild_west" }
			},
			{
				"label": "Let them scatter",
				"result": "leave_cache_raiders",
				"outcome": { "kind": "none" }
			}
		]
	}
}
