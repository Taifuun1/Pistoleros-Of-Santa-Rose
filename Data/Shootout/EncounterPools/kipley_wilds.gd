extends Node


# Kipley Wilds regular-encounter pool, using the same shared pool schema as
# other Zones. The event outcome dispatcher and the NewspaperReportBuilder read
# this same file; weights are authored balance data. Only encounters whose
# enemy composition exists are listed.
var data = {
	"entries": [
		{ "encounter": "res://Data/Shootout/Encounters/KipleyWildsPatrol.gd", "weight": 3 },
		{ "encounter": "res://Data/Shootout/Encounters/KipleyWildsWaylay.gd", "weight": 2 },
		{ "encounter": "res://Data/Shootout/Encounters/KipleyWildsStandoff.gd", "weight": 1 },
	]
}
