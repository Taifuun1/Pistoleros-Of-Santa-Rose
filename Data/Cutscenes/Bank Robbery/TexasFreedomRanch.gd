
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "Talk at Texas Freedoms ranch"
	},
	"nextEncounter": {
		"encounterPath": "res://Data/Shootout/Encounters/TexasFreedomStandoff.gd",
		"zoneId": "wild_west",
		"questId": "bank_robbery",
		"objectiveId": "get_horses_from_texas_freedom",
		"band": "early",
		"origin": { "sceneKey": "overworld" }
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(220, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(270, 250)
		},
		{
			"name": "Morrison Branson",
			"type": "Named People",
			"position": Vector2i(320, 240)
		},
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(370, 250)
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
				"actor": "Gwyneth Remington",
				"text": "Now, where might the owner of this fine establishment be?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Let's just wait for the land owner."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Morrison Branson",
				"text": "...I don't really like this."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Hmh?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Morrison Branson",
				"text": "The sovereign citizens in the West don't like when uninvited people wander onto their lands."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Pffft. We'll just talk it out with him, get our horses, and be on our way."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "There's nothing to worry about."
			}
		},
		{
			"object": "wait",
			"data": {
				"time": 1
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "Who the hell are you people?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Allow us to introduce ourselves. We are unemployed cowboys, looking to purchase a few horses for our convenience. Are you the owner of this fine ranch?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "Mah name's Texas Freedom."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "This right here is private property. Mine, in fact."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "I'm gon' have to ask you to leave mah property - and I do mean right the hell now."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Sir, we are simply looking to purchase a few steed. Perhaps we could..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "Get the hell off my land! Before I start blastin' my six-shooter!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "But sir..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Texas Freedom",
				"text": "You asked for it, pardner!"
			}
		}
	]
}
