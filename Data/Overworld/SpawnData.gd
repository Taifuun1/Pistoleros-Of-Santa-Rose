extends RefCounted

## Per-Zone dynamic visual party content (Docs/System Design/Overworld Spawns.md).
## Zones absent from this table intentionally spawn nothing. Values are
## first-pass content and remain balance work; actor names must resolve through
## the shared ActorAnimationRegistry.

var data = {
	"tick_seconds": 10.0,
	"position_attempts": 12,
	"offscreen_margin_pixels": 32.0,
	"minimum_player_distance": 96.0,
	"zones": {
		"kipley_wilds": {
			"spawn_chance": 0.35,
			"max_parties": 4,
			"max_actors": 12,
			"parties": [
				{
					"id": "rabbit_single",
					"weight": 3.0,
					"max_alive": 2,
					"lifetime_seconds": [45.0, 90.0],
					"members": [
						{ "type": "Animals", "name": "Fluffy Rabbit", "count": 1 },
					],
				},
				{
					"id": "rabbit_pair",
					"weight": 1.0,
					"max_alive": 1,
					"lifetime_seconds": [60.0, 120.0],
					"members": [
						{ "type": "Animals", "name": "Fluffy Rabbit", "count": 2 },
					],
				},
			],
		},
	},
}
