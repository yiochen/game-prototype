extends RefCounted
## Seats that keep a direction (#108, #109). Approved preview:
## design/seats-109-preview/ (rules in its app.js).
##
## A seat good in content/build_palette.json carries its footprint (`size`, for
## the authored south pose) and its chairs. Every chair is a seat for one guest
## with its own entrances; guests never pass through another chair. Every chair
## names its sides for the south pose:
##   t      its tile in the footprint
##   faces  the side a seated guest looks to
##   reach  sides whose belt tile it takes plates from
##   enter  sides a guest steps in from (only onto floor reachable from the door)
## A placed seat's `facing` turns the footprint and every side with it, and its
## x, y are the top-left tile of the turned footprint. Pure: no session state.
const BuildPalette = preload("res://scripts/features/build_palette.gd")

const SIDES := {"N": Vector2i(0, -1), "E": Vector2i(1, 0), "S": Vector2i(0, 1), "W": Vector2i(-1, 0)}
const OPPOSITE := {"N": "S", "S": "N", "E": "W", "W": "E"}
const SIDE_OF := {"north": "N", "east": "E", "south": "S", "west": "W"}
const FACING_OF := {"N": "north", "E": "east", "S": "south", "W": "west"}
## Quarter turns anticlockwise on screen from the south pose (as the renders).
const TURNS := {"S": 0, "E": 1, "N": 2, "W": 3}
## Bounded memos per placement; seats are read every service step.
static var _chairs_memo: Dictionary = {}
static var _tiles_memo: Dictionary = {}
static var _specs: Dictionary = {}

## The seat good a placed seat was bought as, or {} when it is not a seat.
static func spec(object: Dictionary) -> Dictionary:
	if object.get("kind") != "seat": return {}
	# A seat placed without a goods id (test fixtures) is a stool.
	var id: String = object.get("inventory_id", "stool-plain")
	var found: Variant = _specs.get(id)
	if found == null:
		var good := BuildPalette.good(id)
		found = good if good.get("kind") == "seat" else {}
		_specs[id] = found
	return found

static func _key(object: Dictionary) -> String:
	return str(object.get("inventory_id", "")) + "|" + str(object.x) + "|" + str(object.y) + "|" + str(object.facing)

## Footprint width and height once turned to `facing`.
static func size(good: Dictionary, facing: String) -> Vector2i:
	var authored: Array = good.get("size", [1, 1])
	var w := int(authored[0])
	var h := int(authored[1])
	return Vector2i(h, w) if SIDE_OF.get(facing, "S") in ["E", "W"] else Vector2i(w, h)

## Every tile an object covers: a seat's turned footprint, else its own tile.
static func tiles(object: Dictionary) -> Array[Vector2i]:
	var good := spec(object)
	if good.is_empty(): return [Vector2i(int(object.x), int(object.y))]
	var key := _key(object)
	var found: Variant = _tiles_memo.get(key)
	if found != null: return found
	var result := footprint(good, str(object.facing), Vector2i(int(object.x), int(object.y)))
	result.make_read_only()
	if _tiles_memo.size() > 4096: _tiles_memo.clear()
	_tiles_memo[key] = result
	return result

static func footprint(good: Dictionary, facing: String, origin: Vector2i) -> Array[Vector2i]:
	var turned := size(good, facing)
	var result: Array[Vector2i] = []
	for y in turned.y:
		for x in turned.x: result.append(origin + Vector2i(x, y))
	return result

static func _turn(v: Vector2, side: String) -> Vector2:
	for i in int(TURNS.get(side, 0)): v = Vector2(v.y, -v.x)
	return v

static func turn_side(side: String, facing_side: String) -> String:
	var v := _turn(Vector2(SIDES[side]), facing_side).round()
	for key in SIDES:
		if Vector2(SIDES[key]) == v: return key
	return side

## The footprint's centre in floor cells (a half cell on an even side).
static func centre(object: Dictionary) -> Vector2:
	var good := spec(object)
	var turned := size(good, str(object.facing)) if not good.is_empty() else Vector2i.ONE
	return Vector2(float(object.x), float(object.y)) + Vector2(turned - Vector2i.ONE) * 0.5

## Each chair placed in the room: index, cell, the side it faces and its reach
## and entrance sides, all turned with the seat.
static func chairs(object: Dictionary) -> Array:
	var good := spec(object)
	if good.is_empty(): return []
	var key := _key(object)
	var found: Variant = _chairs_memo.get(key)
	if found != null: return found
	var side: String = SIDE_OF.get(str(object.facing), "S")
	var authored: Array = good.size
	var middle := Vector2(float(authored[0]) - 1.0, float(authored[1]) - 1.0) * 0.5
	var at := centre(object)
	var result: Array = []
	var index := 0
	for chair in good.get("chairs", []):
		var local := Vector2(float(chair.t[0]), float(chair.t[1])) - middle
		var cell := Vector2i((at + _turn(local, side)).round())
		var reach: Array = []
		for s in chair.reach: reach.append(turn_side(str(s), side))
		var enter: Array = []
		for s in chair.enter: enter.append(turn_side(str(s), side))
		result.append({"index": index, "cell": cell, "faces": turn_side(str(chair.faces), side), "reach": reach, "enter": enter})
		index += 1
	result.make_read_only()
	if _chairs_memo.size() > 4096: _chairs_memo.clear()
	_chairs_memo[key] = result
	return result

## The cells a chair's reach sides point at (belt or not).
static func reach_cells(chair: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for s in chair.reach: result.append(chair.cell + SIDES[s])
	return result

## Every way into chair `index`: one per entrance side. [{tile, side}].
static func ways(object: Dictionary, index: int) -> Array:
	var all := chairs(object)
	if index < 0 or index >= all.size(): return []
	var result: Array = []
	for s in all[index].enter: result.append({"tile": all[index].cell + SIDES[s], "side": s})
	return result

## Which chair of `object` sits on `cell`, or -1.
static func chair_at(object: Dictionary, cell: Vector2i) -> int:
	for chair in chairs(object):
		if chair.cell == cell: return int(chair.index)
	return -1

static func chair_count(object: Dictionary) -> int:
	return spec(object).get("chairs", []).size()
