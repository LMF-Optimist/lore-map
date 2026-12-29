extends RefCounted
## Below 1.0 is cheaper for costs. Above 1.0 is stronger for defence and growth.

const TRAITS := {
	"none": {"title": "None", "description": "No special strengths."},
	"aggressive": {"title": "Aggressive", "description": "Cheaper expanding and attacking.", "expandCost": 0.75, "attackCost": 0.75},
	"giants": {"title": "Giants", "description": "Cross hills and mountains easily.", "terrain": [0.0, 1.0, 1.25, 2.0]},
	"stubborn": {"title": "Stubborn", "description": "Their land is harder to take.", "defence": 1.5},
	"fertile": {"title": "Fertile", "description": "Troops grow faster.", "growth": 1.5},
    "aquatic": {"title": "Aquatic", "description": "Lives only in water.", "aquatic": true},
}
