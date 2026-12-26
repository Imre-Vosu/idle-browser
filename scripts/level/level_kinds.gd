class_name LevelKinds
## Everything that can be placed in a [Level], and what can be set about it.
##
## The level file, the editor's panels and the copy tools all follow this list, so
## a new field only has to be added here and used where it matters. A new kind also
## needs a look in [LevelArt] and, if it is solid, a line in [LevelSolids].
##
## Field types: int, bool, text, choice (one of "options", by its place in the
## list), look (which of its pictures), map (a level or scene it leads to), arrival
## (a marker in that map) and prop (a scene in scenes/props).

const LAYERS: Array[String] = ["Ground marks", "Walls", "Plants and rubble", "Props", "Doorways", "Markers"]

const _LEADS_TO: Array[Dictionary] = [
	{"name": "to", "label": "Leads to", "type": "map", "usual": "", "tip": "While this is empty the way is there, but closed."},
	{"name": "arrive", "label": "Arrives at", "type": "arrival", "usual": "", "tip": "An arrival marker in the place it leads to."},
]
const _AREA: Array[Dictionary] = [
	{"name": "w", "label": "Width", "type": "int", "min": 4, "max": 1000, "usual": 32},
	{"name": "h", "label": "Height", "type": "int", "min": 4, "max": 1000, "usual": 16},
]
const _DEPTH := {"name": "depth", "label": "Draw order", "type": "int", "min": -200, "max": 200, "usual": 0,
	"tip": "Higher is drawn more to the front, without moving it."}

const ALL := {
	"pillar": {"label": "Pillar", "layer": "Walls", "fields": [
		{"name": "h", "label": "Height", "type": "int", "min": 10, "max": 120, "usual": 44},
		{"name": "look", "label": "Look", "type": "look", "min": 0, "max": 11, "usual": 0},
		{"name": "dark", "label": "Runs into the dark", "type": "bool", "usual": false,
			"tip": "On for walls at the edge of the ground, off for ones that stand on it."},
		{"name": "moss", "label": "Moss", "type": "choice", "options": ["None", "A little", "A lot"], "usual": 0},
		{"name": "climb", "label": "Moss at the foot", "type": "bool", "usual": false},
		{"name": "vine", "label": "Vine", "type": "int", "min": 0, "max": 8, "usual": 0, "tip": "0 is none."},
		{"name": "vine_x", "label": "Vine position", "type": "int", "min": -12, "max": 2, "usual": -5},
		_DEPTH,
		{"name": "shadow", "label": "Throws a shadow", "type": "bool", "usual": true},
		{"name": "solid", "label": "Solid", "type": "bool", "usual": true},
	]},
	"stone": {"label": "Stone", "layer": "Plants and rubble", "fields": [
		{"name": "look", "label": "Look", "type": "look", "min": 0, "max": 15, "usual": 0}, _DEPTH]},
	"plant": {"label": "Plant", "layer": "Plants and rubble", "fields": [
		{"name": "look", "label": "Look", "type": "look", "min": 0, "max": 11, "usual": 0}, _DEPTH]},
	"moss": {"label": "Moss patch", "layer": "Ground marks", "fields": [
		{"name": "look", "label": "Look", "type": "look", "min": 0, "max": 7, "usual": 0}]},
	"slab": {"label": "Stone slab", "layer": "Ground marks", "fields": [
		{"name": "look", "label": "Look", "type": "look", "min": 0, "max": 19, "usual": 0}]},
	"prop": {"label": "Prop", "layer": "Props", "fields": [
		{"name": "scene", "label": "Prop", "type": "prop", "usual": "crate"},
		{"name": "solid", "label": "Solid", "type": "bool", "usual": true}]},
	"door": {"label": "Opening in a wall", "layer": "Doorways", "fields": _LEADS_TO},
	"passage": {"label": "Passage into the dark", "layer": "Doorways", "fields": [
		{"name": "way", "label": "Direction", "type": "choice", "options": ["Down", "Left", "Right"], "usual": 0},
		{"name": "w", "label": "Width", "type": "int", "min": 24, "max": 200, "usual": 56},
		_LEADS_TO[0], _LEADS_TO[1]]},
	"exit": {"label": "Exit area", "layer": "Doorways", "fields": [_AREA[0], _AREA[1], _LEADS_TO[0], _LEADS_TO[1]]},
	"block": {"label": "Invisible wall", "layer": "Markers", "fields": _AREA},
	"arrival": {"label": "Arrival marker", "layer": "Markers", "fields": [
		{"name": "name", "label": "Name", "type": "text", "usual": "FromSomewhere",
			"tip": "Doorways in other maps pick this name."}]},
	"spawn": {"label": "Start point", "layer": "Markers", "fields": []},
}


static func completed(object: Dictionary) -> Dictionary:
	var result := {"kind": object.kind, "x": int(object.x), "y": int(object.y)}
	for field: Dictionary in ALL[object.kind].fields:
		var value: Variant = object.get(field.name, field.usual)
		# Files only know one kind of number.
		result[field.name] = int(value) if field.usual is int else value
	return result


static func shortened(object: Dictionary) -> Dictionary:
	var result := {"kind": object.kind, "x": object.x, "y": object.y}
	for field: Dictionary in ALL[object.kind].fields:
		if object[field.name] != field.usual:
			result[field.name] = object[field.name]
	return result


static func layer_of(object: Dictionary) -> String:
	return ALL[object.kind].layer
