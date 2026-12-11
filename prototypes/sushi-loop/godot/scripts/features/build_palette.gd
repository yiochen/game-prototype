extends RefCounted
## The guest room's build palette (#90): goods are bought as they are placed and
## sold back for their full price; floor paint costs a price for each tile a
## stroke changes. There is no Shop and no inventory in a guest room. Prices
## live in `content/build_palette.json`; the rules here stay free of them.

const PATH := "res://content/build_palette.json"
static var _content: Dictionary = {}

static func definition() -> Dictionary:
	if _content.is_empty(): _content = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _content

static func good(id: String) -> Dictionary:
	for entry in definition().goods:
		if entry.id == id: return entry
	return {}

static func floor_style(id: String) -> Dictionary:
	for entry in definition().floors:
		if entry.id == id: return entry
	return {}

## The good a placed object was bought as, from its saved goods id or its art.
static func good_for(object: Dictionary) -> Dictionary:
	var by_id := good(str(object.get("inventory_id", "")))
	if not by_id.is_empty(): return by_id
	for entry in definition().goods:
		if entry.art_id == str(object.get("art_id", "")) or (entry.kind == "seat" and object.get("kind") == "seat"): return entry
	return {}

## Whether a `once` good (the tip jar) already stands in the room.
static func placed(entry: Dictionary, objects: Array) -> bool:
	if not entry.get("once", false): return false
	for object in objects:
		if str(object.get("inventory_id", "")) == entry.id or str(object.get("art_id", "")) == entry.art_id: return true
	return false

## Why `entry` can't be bought now, or "".
static func refusal(entry: Dictionary, coins: int, objects: Array) -> String:
	if entry.is_empty(): return "unknown_good"
	if placed(entry, objects): return "placed_once"
	if coins < int(entry.price): return "not_enough_coins"
	return ""

## What the palette shows: every good with its price and whether it is short of
## cash or already placed, then every floor pattern with its price a tile.
static func snapshot(coins: int, objects: Array, brush: String) -> Dictionary:
	var goods: Array = []
	for entry in definition().goods:
		var item: Dictionary = entry.duplicate(true)
		item.placed = placed(entry, objects)
		item.short = not item.placed and coins < int(entry.price)
		goods.append(item)
	var floors: Array = []
	for entry in definition().floors:
		var item: Dictionary = entry.duplicate(true)
		item.kind = "floor"
		item.style_id = entry.id
		item.art_id = "floor-" + str(entry.id)
		item.short = coins < int(entry.tile_price)
		item.brush = entry.id == brush
		floors.append(item)
	return {"goods": goods, "floors": floors}

## Points along a paint stroke, one inside every tile it crosses (as fractions
## of the stroke).
static func stroke_samples(start: Vector2, finish: Vector2) -> Array[float]:
	# Sample every crossed cell interior, including very short diagonal slivers.
	# Fixed-distance sampling can miss a tile when the stroke grazes its corner.
	var breaks: Array[float] = [0.0,1.0]
	var delta := finish-start
	for axis in range(2):
		if absf(delta[axis])<.0000001:continue
		for boundary in range(floori(minf(start[axis],finish[axis]))+1,ceili(maxf(start[axis],finish[axis]))):
			var t := (float(boundary)-start[axis])/delta[axis]
			if t>0 and t<1:breaks.append(t)
	breaks.sort()
	var result:Array[float]=[0.0,1.0]
	for i in range(breaks.size()-1):
		if breaks[i+1]-breaks[i]>.00000001:result.append((breaks[i]+breaks[i+1])*.5)
	return result
