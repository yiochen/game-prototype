extends RefCounted
## How the #109 kits compose (tools/sync_seat_kit.py writes both kit.json files
## beside their ArtBook manifests). A seat draws as several layers, each sorted
## on its own depth row so guests sit between a bench and its back; a belt tile
## is a body, an animated deck and rails that sink where a chair reaches.
const Seats = preload("res://scripts/features/seats.gd")
const SEATS := "res://assets/seats/kit.json"
const BELT := "res://assets/belt/kit.json"
static var _seats: Dictionary = {}
static var _belt: Dictionary = {}
static var _layers: Dictionary = {}

static func seat_kit() -> Dictionary:
	if _seats.is_empty(): _seats = JSON.parse_string(FileAccess.get_file_as_string(SEATS))
	return _seats

static func belt_kit() -> Dictionary:
	if _belt.is_empty(): _belt = JSON.parse_string(FileAccess.get_file_as_string(BELT))
	return _belt

## The kit piece a seat good draws with ("stool", "booth", ...), or "".
static func piece(object: Dictionary) -> String:
	var good := Seats.spec(object)
	var art := str(good.get("art_id", ""))
	return art.trim_prefix("seat-") if art.begins_with("seat-") else ""

## A seat's layers where it stands: [{identity, direction, depth}] with each
## layer's ground depth in floor rows (the room's depth sort), back to front.
static func layers(object: Dictionary) -> Array:
	var name := piece(object)
	if name.is_empty(): return []
	var direction: String = Seats.SIDE_OF.get(str(object.get("facing", "south")), "S")
	var key := "%s|%s" % [name, direction]
	if not _layers.has(key):
		var result: Array = []
		for layer in seat_kit().pieces[name].directions.get(direction, []):
			result.append({"identity": layer.identity, "layer": layer.layer, "middle": (float(layer.north) + float(layer.south)) * 0.5})
		_layers[key] = result
	var centre := Seats.centre(object)
	var placed: Array = []
	for layer in _layers[key]:
		placed.append({"identity": layer.identity, "layer": layer.layer, "direction": direction, "depth": centre.y - float(layer.middle)})
	return placed

## The depth a guest in chair `index` sorts at: just in front of the layer that
## holds the chair (the split layer whose middle is nearest the chair's row).
static func chair_depth(object: Dictionary, index: int) -> float:
	var name := piece(object)
	var chairs := Seats.chairs(object)
	if name.is_empty() or index < 0 or index >= chairs.size(): return float(object.get("y", 0.0))
	var layer_name: String = seat_kit().pieces[name].chairs[index]
	var row := float(chairs[index].cell.y)
	var best := INF
	var depth := row
	for layer in layers(object):
		if layer.layer != layer_name: continue
		if absf(float(layer.depth) - row) < best:
			best = absf(float(layer.depth) - row)
			depth = float(layer.depth)
	return depth + 0.001

## A belt shape's parts for one direction: {body, deck, lips: {part: id}, notches: {part: id}}.
static func belt_parts(shape: String, direction: String) -> Dictionary:
	return belt_kit().get("shapes", {}).get(shape, {}).get(direction, {})
