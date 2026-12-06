
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "After escaping Texas Freedoms ranch"
	},
	"nextLocation": {
		"overworld": true
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(250, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(300, 250)
		},
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(350, 240)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(400, 250)
		},
		{
			"name": "Morrison Branson",
			"type": "Named People",
			"position": Vector2i(450, 250)
		}
	],
	"shots": [
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "God damn, the citizens here can be fiercer than the desert wind."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "That <i>pistolero</i> was like some of the <i>señoritas</i> back home!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "What a mess. Let's try our luck at another ranch. Perhaps others here won't be as territorial as that land owner."
			}
		}
	]
}
