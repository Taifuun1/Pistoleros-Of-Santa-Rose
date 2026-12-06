
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "End of fight with Texas Freedom"
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(230, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(280, 250)
		},
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(330, 240)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(380, 250)
		},
		{
			"name": "Texas Freedom",
			"type": "Named People",
			"position": Vector2i(520, 240)
		}
	],
	"shots": [
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "You ain't gon' drive me off my own land! I got my rights!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "Either you get off my property, or you'll face judgement from God! Castle doctrine!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Dang, this Whiskey Bulldozers got gutts, and the gunslingin' to back it up."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Walker, there's no reason to risk our lives here! We're just here to get some horses!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Time to high tail it. Let's disappear like coyotes into the night!"
			}
		}
	],
	"nextCutscene": {
		"arc": "Bank Robbery",
		"name": "Texas Freedom Escape"
	}
}
