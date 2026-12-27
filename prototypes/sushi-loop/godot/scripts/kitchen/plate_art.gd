extends RefCounted
## A kitchen's plate as sprites, bottom first (#101): shared by the kitchen and by the
## guest rooms its pipes run to (#93). One raw or seared ingredient is its own plate
## sprite, with any add-on on top; more stack in draw order, each lifted by what is under it.
const Kitchen = preload("res://scripts/features/kitchen.gd")
## How high an add-on sits on a plate of one ingredient, in cells.
const LOOSE := {"salmon": 0.075, "salmon.sear": 0.075, "tuna": 0.075, "rice": 0.1, "egg": 0.12}
## Heights on screen: the projection draws a unit of height as 0.7 of a cell.
const HEIGHT := 0.7
static var _kit := {}

static func kit() -> Dictionary:
	if _kit.is_empty(): _kit = JSON.parse_string(FileAccess.get_file_as_string("res://assets/kitchen/join.json"))
	return _kit

## [sprite id, how far up it draws in cells] of each layer; `on` is not ruined.
static func layers(art, on: Array) -> Array:
	var alone: bool = art.objects.has("kitchen-plate-" + str(on[0])) and on.slice(1).all(func(token): return Kitchen.is_add_on(Kitchen.item_of(token)))
	var result := [["kitchen-plate-%s" % on[0] if alone else "kitchen-stack-plate", 0.0]]
	var up := float(LOOSE[on[0]]) if alone else 0.0
	for token in on.slice(1) if alone else on:
		result.append(["kitchen-stack-%s" % token, up * HEIGHT])
		up += float(kit().heights[token])
	return result
