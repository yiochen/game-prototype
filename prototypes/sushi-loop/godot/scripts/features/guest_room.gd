extends RefCounted
## Guest room (#89): one 7x7 room on the room grid. The belt loop is fixed; the
## door and the pipe hatches are data (`room.door` "S3", `room.hatches`
## ["W3in", ...]), and the chutes, the stools they replace, the entrance and
## the merges into the loop all follow from them. Approved preview:
## design/guest-room-89-preview/. Content: content/guest_room.json.
##
## Room tiles are (x, y) in 0..size-1; floor cells add the backdrop rows.
## Owns the `room` slice:
##   market_elapsed  seconds toward the next market plate (holds while the
##                   hatch's tile is taken, so market plates are never dropped)
##   piped           a pipe feeds the room (the DEV cheat until kitchens cook,
##                   #87); market plates stop while it does
##   piped_elapsed   seconds toward the next piped plate
##   drops           plates dropped because their inlet tile was taken
##   since_drop      seconds since the last drop, or null (drives the signal)
const PATH := "res://content/guest_room.json"
const WALLS := ["N", "E", "S", "W"]
const LIMITS := {"in": 4, "out": 2}
const STEP := {"north": Vector2i.UP, "east": Vector2i.RIGHT, "south": Vector2i.DOWN, "west": Vector2i.LEFT}
## Facing into the room from each wall.
const INWARD := {"N": "south", "S": "north", "W": "east", "E": "west"}
const OPPOSITE := {"north": "south", "south": "north", "east": "west", "west": "east"}

static func content() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PATH))

static func initial() -> Dictionary:
	return {"market_elapsed": 0.0, "piped": false, "piped_elapsed": 0.0, "drops": 0, "since_drop": null}

# ---------------------------------------------------------------- slots

static func parse_slot(text: Variant) -> Dictionary:
	if not text is String or text.length() != 2 or not text[0] in WALLS or not text[1].is_valid_int(): return {}
	return {"wall": text[0], "at": int(text[1])}

static func parse_hatch(text: Variant) -> Dictionary:
	if not text is String or text.length() < 4: return {}
	var slot := parse_slot(str(text).substr(0, 2))
	var kind: String = text.substr(2)
	if slot.is_empty() or not kind in ["in", "out"]: return {}
	slot.kind = kind
	return slot

## A hatch needs a straight chute into the loop: beside rows 2-4 on the side
## walls, above or below columns 1-5 on the north and south walls.
static func hatch_slot(wall: String, at: int) -> bool:
	return at >= 2 and at <= 4 if wall in ["W", "E"] else at >= 1 and at <= 5

## Problems with a room's door and hatches; empty when it is valid.
static func errors(room: Dictionary) -> Array:
	var found: Array = []
	var size := int(room.get("size", 7))
	if size != 7: found.append("size")
	var door := parse_slot(room.get("door"))
	if door.is_empty() or int(door.at) >= size: found.append("door")
	var seen := {}
	var counts := {"in": 0, "out": 0}
	for text in room.get("hatches", []):
		var hatch := parse_hatch(text)
		if hatch.is_empty() or not hatch_slot(hatch.wall, int(hatch.at)):
			found.append("hatch_slot")
			continue
		var key := "%s%d" % [hatch.wall, hatch.at]
		if seen.has(key): found.append("shared_slot")
		seen[key] = true
		counts[hatch.kind] += 1
	if not door.is_empty() and seen.has("%s%d" % [door.wall, door.at]): found.append("door_on_hatch")
	for kind in LIMITS:
		if counts[kind] > LIMITS[kind]: found.append("too_many_" + kind)
	if counts["in"] == 0: found.append("no_inlet")
	return found

static func hatches(room: Dictionary) -> Array:
	return room.get("hatches", []).map(func(text): return parse_hatch(text))

# ---------------------------------------------------------------- geometry

static func loop_tiles() -> Array:
	var ring: Array = []
	for x in range(1, 6): ring.append(Vector2i(x, 2))
	for y in range(3, 5): ring.append(Vector2i(5, y))
	for x in range(4, 0, -1): ring.append(Vector2i(x, 4))
	ring.append(Vector2i(1, 3))
	return ring

## Chute tiles from the wall inward.
static func chute_tiles(hatch: Dictionary) -> Array:
	var at := int(hatch.at)
	match hatch.wall:
		"W": return [Vector2i(0, at)]
		"E": return [Vector2i(6, at)]
		"N": return [Vector2i(at, 0), Vector2i(at, 1)]
		_: return [Vector2i(at, 6), Vector2i(at, 5)]

static func hatch_id(hatch: Dictionary) -> String:
	return "hatch-%s%d" % [hatch.wall, hatch.at]

## The floor cell a guest enters on: the room tile just inside the door.
static func entrance(room: Dictionary, backdrop: int) -> Vector2i:
	var door := parse_slot(room.door)
	var at := int(door.at)
	match door.wall:
		"N": return Vector2i(at, backdrop)
		"S": return Vector2i(at, backdrop + 6)
		"W": return Vector2i(0, backdrop + at)
		_: return Vector2i(6, backdrop + at)

static func _direction(from: Vector2i, to: Vector2i) -> String:
	for key in STEP:
		if STEP[key] == to - from: return key
	return ""

## Layout rows for a new room: the loop first (so its ring links before any
## chute), then the chutes wall-to-loop for inlets and loop-to-wall for
## outlets, then the starting stools (minus any a chute took).
static func objects(room: Dictionary, backdrop: int) -> Array:
	var rows: Array = []
	var ring := loop_tiles()
	var taken := {}
	for i in ring.size():
		var cell: Vector2i = ring[i]
		rows.append({"id": "loop-%d" % i, "kind": "belt", "x": cell.x, "y": cell.y + backdrop, "facing": _direction(cell, ring[(i + 1) % ring.size()])})
		taken[cell] = true
	for hatch in hatches(room):
		var cells := chute_tiles(hatch)
		var facing: String = INWARD[hatch.wall] if hatch.kind == "in" else OPPOSITE[INWARD[hatch.wall]]
		for i in cells.size():
			var cell: Vector2i = cells[i]
			rows.append({"id": "%s-%d" % [hatch_id(hatch), i], "kind": "belt", "x": cell.x, "y": cell.y + backdrop, "facing": facing})
			taken[cell] = true
	var stools := 0
	for value in room.get("stools", []):
		var cell := Vector2i(int(value[0]), int(value[1]))
		if taken.has(cell): continue
		stools += 1
		rows.append({"id": "seat-%d" % stools, "kind": "seat", "x": cell.x, "y": cell.y + backdrop, "facing": "south" if cell.y < 3 else "north"})
	return rows

## Inlets in order, each with the chute tile plates appear on (`start_id`),
## its last tile (`end_id`) and the loop tile it feeds (`loop_id`).
static func inlets(room: Dictionary) -> Array:
	var result: Array = []
	var ring := loop_tiles()
	for hatch in hatches(room):
		if hatch.kind != "in": continue
		var cells := chute_tiles(hatch)
		var last: Vector2i = cells[cells.size() - 1]
		var feeds: Vector2i = last + STEP[INWARD[hatch.wall]]
		result.append({"id": hatch_id(hatch), "wall": hatch.wall, "at": hatch.at, "start_id": "%s-0" % hatch_id(hatch),
			"end_id": "%s-%d" % [hatch_id(hatch), cells.size() - 1], "loop_id": "loop-%d" % ring.find(feeds)})
	return result

## The inlet market plates come out of (the first), and the one a pipe feeds
## (the last; the same hatch when there is only one).
static func market_inlet(room: Dictionary) -> Dictionary:
	var all := inlets(room)
	return all[0] if not all.is_empty() else {}

static func piped_inlet(room: Dictionary) -> Dictionary:
	var all := inlets(room)
	return all[all.size() - 1] if not all.is_empty() else {}

## Builds a new-game configuration's objects and entrance from its room.
static func apply(config: Dictionary) -> bool:
	if not errors(config.room).is_empty(): return false
	var backdrop := int(config.floor.backdrop_rows)
	config.objects = objects(config.room, backdrop)
	var cell := entrance(config.room, backdrop)
	config.floor.entrance = {"x": cell.x, "y": cell.y}
	return true

# ---------------------------------------------------------------- slice

static func valid(state: Dictionary) -> bool:
	var data: Variant = state.get("room")
	if data == null: return true
	if not data is Dictionary: return false
	for key in ["market_elapsed", "piped_elapsed"]:
		if not (data.get(key) is float or data.get(key) is int) or float(data[key]) < 0.0: return false
	if not data.get("piped") is bool: return false
	var drops: Variant = data.get("drops")
	if not (drops is float or drops is int) or float(drops) < 0.0 or float(drops) != floorf(float(drops)): return false
	var since: Variant = data.get("since_drop")
	return since == null or ((since is float or since is int) and float(since) >= 0.0)

static func normalize(state: Dictionary) -> void:
	var data: Variant = state.get("room")
	if not data is Dictionary: return
	data.drops = int(data.drops)

## Whether the drop signal (⚠) shows: within the signal window of the last drop.
static func signal_on(state: Dictionary, room: Dictionary) -> bool:
	var data: Variant = state.get("room")
	return data is Dictionary and data.since_drop != null and float(data.since_drop) < float(room.get("drop_signal_seconds", 10))
