
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "In the bank"
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(240, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(290, 250)
		},
		{
			"name": "Morrison Branson",
			"type": "Named People",
			"position": Vector2i(340, 240)
		},
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(390, 250)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(440, 250)
		},
		{
			"name": "Bank Assistant",
			"type": "Named People",
			"position": Vector2i(540, 230)
		}
	],
	"shots": [
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "This is a robbery! Put your hands up!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Bank Assistant",
				"text": "Don't shoot!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Keep your hands where I can see them!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Let's get cracking! Morrison! Bring the dynamite!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Morrison Branson",
				"text": "...I'm coming..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Bank Assistant",
				"text": "Please don't hurt us!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Quiet! We don't want no ruckus!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "The dynamite is in place. Let's blast 'em."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Get to cover! I'm gonna blow it up!"
			}
		},
		{
			"object": "particles",
			"data": {
				"source": "setting",
				"node": "SafeExplosion",
				"blocking": false
			}
		},
		{
			"object": "wait",
			"data": {
				"time": 0.8
			}
		},
		{
			"object": "move",
			"data": {
				"blocking": true,
				"duration": 0.8,
				"moves": [
					{
						"actor": "Walker Langley",
						"position": Vector2i(480, 240)
					},
					{
						"actor": "Aiyana",
						"position": Vector2i(500, 250)
					},
					{
						"actor": "Morrison Branson",
						"position": Vector2i(520, 250)
					},
					{
						"actor": "Gwyneth Remington",
						"position": Vector2i(540, 240)
					},
					{
						"actor": "Manuel Cárdenas",
						"position": Vector2i(560, 250)
					}
				]
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Look at that..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "<i>Riqueza</i> like sand in the desert!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Yes! There's money here for days!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Get it all on the horses. Step on it! And tie it on properly this time!"
			}
		},
		{
			"object": "quest",
			"data": {
				"action": "complete_objective",
				"quest_id": "bank_robbery",
				"objective_id": "rob_the_snakeflats_bank"
			}
		}
	],
	"nextCutscene": {
		"arc": "Bank Robbery",
		"name": "Outside Bank"
	}
}
