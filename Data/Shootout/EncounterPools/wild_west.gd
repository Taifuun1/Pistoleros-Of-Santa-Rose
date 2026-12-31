extends Node


# Wild West Zone regular-encounter pool (Docs/System Design/Iterative/Location Vendors
# Implementation.md, Newspaper data). The future encounter launcher and
# NewspaperReportBuilder read this same file; weights are authored balance data.
# Only encounters whose enemy composition really exists are listed here.
var data = {
	"entries": [
		{ "encounter": "res://Data/Shootout/Encounters/WildWestRaiders.gd", "weight": 3 },
		{ "encounter": "res://Data/Shootout/Encounters/WildWestRaiderCamp.gd", "weight": 1 },
	]
}