extends RefCounted
## Guest room (#89): one 7x7 room on the room grid. The door and the pipe
## hatches are data (`room.door` "S3", `room.hatches` ["W2in", ...]). The belt is
## the player's (room belts, approved 2026-12-24, design/room-belt-preview/): it
## follows the #100 kitchen's rules (scripts/features/kitchen.gd) on the room's
## belt tiles, which carry the kitchen's links (`ins`, `outs`, `turn`, `take`).
## A new room starts with its first inlet feeding the 5x3 loop; every other
## hatch starts unconnected. Approved room art: design/guest-room-89-preview/.
## Content: content/guest_room.json.
##
## Room tiles are (x, y) in 0..size-1; floor cells add the backdrop rows.
## Owns the `room` slice:
##   market_elapsed  seconds toward the next market plate (holds while the
##                   hatch's tile is taken, so market plates are never dropped)
##                   They stop while a pipe feeds the room (#93)
##   drops           piped plates dropped because their inlet's tile was taken
##   lost            inlet index -> the room's `elapsed` when it last dropped one
##                   (drives the signal)
##   came            inlet index -> {dish, at}: the last piped plate it took, which
##                   seats read as the room's menu
const PATH := "res://content/guest_room.json"
const WALLS := ["N", "E", "S", "W"]
const LIMITS := {"in": 4, "out": 3}
const STEP := {"north": Vector2i.UP, "east": Vector2i.RIGHT, "south": Vector2i.DOWN, "west": Vector2i.LEFT}
## Facing into the room from each wall.
const INWARD := {"N": "south", "S": "north", "W": "east", "E": "west"}
const OPPOSITE := {"north": "south", "south": "north", "east": "west", "west": "east"}
const Kitchen = preload("res://scripts/features/kitchen.gd")
## A kitchen side letter to a layout facing.
const NAME := {"N": "north", "E": "east", "S": "south", "W": "west"}

static func content() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PATH))

static func initial() -> Dictionary:
	# `painted`: this room's floor tiles, "x,y" to a pattern id (#90).
	# `belt_elapsed`: seconds into the belt's tick (one tile per tick, #100 rules).
	# `belt_tick`, `returned`: belt ticks run, plates sent back through outlets.
	return {"market_elapsed": 0.0, "drops": 0, "lost": {}, "came": {}, "painted": {},
		"belt_elapsed": 0.0, "belt_tick": 0, "returned": 0}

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

## Where a hatch may sit: beside rows 2-4 on the side walls, above or below
## columns 1-5 on the north and south walls (the #89 slots).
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

## The room on a plot of `ins` inlets and `outs` outlets: `room` with that shape's
## authored hatches (#93). The starting plot keeps `room.hatches`.
static func shaped(room: Dictionary, ins: int, outs: int) -> Dictionary:
	var text: Variant = room.get("layouts", {}).get("%d/%d" % [ins, outs])
	if not text is String: return room
	var result := room.duplicate()
	result.hatches = Array(text.split(","))
	return result

## Whether every authored shape is a valid room with the counts it is named for.
static func layouts_valid(room: Dictionary) -> bool:
	if not room.get("layouts") is Dictionary: return false
	for shape in room.layouts:
		var counts: PackedStringArray = str(shape).split("/")
		if counts.size() != 2 or not room.layouts[shape] is String: return false
		var made := shaped(room, int(counts[0]), int(counts[1]))
		if not errors(made).is_empty(): return false
		for kind in ["in", "out"]:
			if hatches(made).filter(func(h): return h.kind == kind).size() != int(counts[0 if kind == "in" else 1]): return false
	return true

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

## The room's hatches as kitchen connectors (index = id): inlets send nothing
## on their own (the market and pipes place plates), outlets take plates back
## to the kitchen ("clear").
static func connectors(room: Dictionary) -> Array:
	var result: Array = []
	for hatch in hatches(room):
		result.append({"id": result.size(), "wall": hatch.wall, "at": int(hatch.at), "kind": hatch.kind, "item": null,
			"mode": "clear" if hatch.kind == "out" else null, "feed": 0})
	return result

## A belt tile's layout id, from its room tile.
static func belt_id(tile: Vector2i) -> String:
	return "belt-%d-%d" % [tile.x, tile.y]

## A belt layout row for room tile `tile` with kitchen links `links`.
static func belt_row(tile: Vector2i, links: Dictionary, backdrop: int) -> Dictionary:
	var outs: Array = links.outs
	var ins: Array = links.ins
	var facing := "east"
	if not outs.is_empty(): facing = NAME[outs[0]]
	elif not ins.is_empty(): facing = NAME[Kitchen.OPP[ins[0]]]
	return {"id": belt_id(tile), "kind": "belt", "x": tile.x, "y": tile.y + backdrop, "facing": facing,
		"ins": ins.duplicate(), "outs": outs.duplicate(), "turn": int(links.get("turn", 0)), "take": int(links.get("take", 0))}

## The starter belt: the first inlet into the 5x3 loop (user, 2026-12-24).
static func starter_line(room: Dictionary) -> Dictionary:
	var line := {"tick": 0, "connectors": connectors(room), "belts": {}, "plates": {}, "machines": {}, "next_plate": 1, "served": 0, "cleared": 0}
	var ring := loop_tiles()
	for i in ring.size():
		var cell: Vector2i = ring[i]
		var next: Vector2i = ring[(i + 1) % ring.size()]
		var from := Kitchen.key(cell.x, cell.y)
		if not line.belts.has(from): line.belts[from] = {"ins": [], "outs": [], "turn": 0, "take": 0}
		Kitchen.draw(line, from, Kitchen.key(next.x, next.y))
	for c in line.connectors:
		if c.kind != "in": continue
		var mouth: String = Kitchen.mouth_of(c).tile
		Kitchen.draw(line, int(c.id), mouth)
		for s in Kitchen.SIDES:
			var n := Kitchen.step(mouth, s)
			if n != mouth and line.belts.has(n) and Kitchen.links_of(line.belts[n]).size() > 0 and ring.has(Kitchen.xy(n)):
				Kitchen.draw(line, mouth, n)
				break
		break
	return line

## Layout rows for a new room: the starter belt, then the starting stools (minus
## any on belt).
static func objects(room: Dictionary, backdrop: int) -> Array:
	var rows: Array = []
	var line := starter_line(room)
	var taken := {}
	var keys: Array = line.belts.keys()
	keys.sort()
	for k in keys:
		var tile := Kitchen.xy(k)
		rows.append(belt_row(tile, line.belts[k], backdrop))
		taken[tile] = true
	var stools := 0
	for value in room.get("stools", []):
		var cell := Vector2i(int(value[0]), int(value[1]))
		if taken.has(cell): continue
		stools += 1
		rows.append({"id": "seat-%d" % stools, "kind": "seat", "x": cell.x, "y": cell.y + backdrop, "facing": "south" if cell.y < 3 else "north", "inventory_id": "stool-plain"})
	return rows

## Inlets in order: hatch id, connector index and mouth tile (room tile).
static func inlets(room: Dictionary) -> Array:
	var result: Array = []
	for c in connectors(room):
		if c.kind != "in": continue
		var mouth := Kitchen.xy(Kitchen.mouth_of(c).tile)
		result.append({"id": "hatch-%s%d" % [c.wall, c.at], "wall": c.wall, "at": c.at, "connector": int(c.id), "mouth_x": mouth.x, "mouth_y": mouth.y, "side": c.wall})
	return result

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
	for key in ["market_elapsed", "belt_elapsed"]:
		if not (data.get(key) is float or data.get(key) is int) or float(data[key]) < 0.0: return false
	for key in ["drops", "belt_tick", "returned"]:
		var count: Variant = data.get(key)
		if not (count is float or count is int) or float(count) < 0.0 or float(count) != floorf(float(count)): return false
	if not data.get("lost") is Dictionary or not data.get("came") is Dictionary: return false
	for key in data.lost:
		if not str(key).is_valid_int() or not (data.lost[key] is float or data.lost[key] is int): return false
	for key in data.came:
		var last: Variant = data.came[key]
		if not str(key).is_valid_int() or not last is Dictionary or not last.get("dish") is String or not (last.get("at") is float or last.get("at") is int): return false
	var painted: Variant = data.get("painted")
	if not painted is Dictionary: return false
	for key in painted:
		var parts: PackedStringArray = str(key).split(",")
		if not key is String or parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not painted[key] is String: return false
	return true

static func normalize(state: Dictionary) -> void:
	var data: Variant = state.get("room")
	if not data is Dictionary: return
	for key in ["drops", "belt_tick", "returned"]: data[key] = int(data[key])

## The inlets losing plates (⚠): each within the signal window of its last drop.
static func losing(data: Dictionary, elapsed: float, room: Dictionary) -> Array:
	var result: Array = []
	for key in data.lost:
		if elapsed - float(data.lost[key]) < float(room.get("drop_signal_seconds", 10)): result.append(int(key))
	result.sort()
	return result

# ---------------------------------------------------------------- street walk
## Guests walk between the screen's edge and the tile inside the door (user,
## #89): `customer.street_walk` {direction "enter"/"exit", distance, side,
## held} holds them on the entrance tile while the view moves them along the
## path. A south door: down to the street, then along it to the left (side -1)
## or right (side 1) edge, arriving guests on a nearer lane than leaving ones so
## they pass side by side. West and east doors: straight out past that edge.
## A north door opens behind the shoji wall and has no walk.
## The door is one tile wide, so guests take turns: an arriving guest waits on
## the street a tile short of the door while someone is stepping out, and a
## leaving guest waits on the door tile while someone is already coming in.
## Rows below the door tile of the arriving and leaving street lanes.
const STREET_ROW := {"enter": 1.5, "exit": 2.1}
## How far past the room's edge columns a walk starts and ends, off screen.
const OFF_SCREEN := 3.0
## Where an arriving guest waits for the door, in cells before its stretch.
const WAIT_SHORT := 1.0
## Gap between guests stepping out one after another.
const SPACING := 0.8
## A leaving guest this close to the door tile has the door.
const DOOR_CLAIM := 1.5

static func street_walks(room: Variant) -> bool:
	if not room is Dictionary: return false
	return parse_slot(room.get("door")).get("wall", "N") in ["S", "W", "E"]

static func outward(room: Dictionary) -> Vector2:
	return Vector2(STEP[OPPOSITE[INWARD[parse_slot(room.door).wall]]])

## The walk from the door tile out to the screen's edge, in floor cells.
static func walk_path(room: Dictionary, entrance: Vector2, side: int, direction: String) -> Array:
	var step := outward(room)
	if step.y > 0.0:
		var street := entrance + Vector2(0.0, float(STREET_ROW[direction]))
		return [entrance, street, Vector2(-OFF_SCREEN if side < 0 else 6.0 + OFF_SCREEN, street.y)]
	return [entrance, Vector2(-OFF_SCREEN if step.x < 0.0 else 6.0 + OFF_SCREEN, entrance.y)]

static func walk_length(path: Array) -> float:
	var total := 0.0
	for i in range(1, path.size()): total += Vector2(path[i]).distance_to(path[i - 1])
	return total

## The stretch through the door: down to the street lane, or one tile out.
static func door_stretch(room: Dictionary, direction: String) -> float:
	return float(STREET_ROW[direction]) if outward(room).y > 0.0 else 1.0

## Which edge a guest comes from or goes to: fixed per guest and direction, off
## the shared random stream so service draws are unchanged.
static func walk_side(identity: String, direction: String) -> int:
	return -1 if (identity + ":" + direction).hash() % 2 == 0 else 1


static func begin_walk(customer: Dictionary, direction: String) -> void:
	customer.street_walk = {"direction": direction, "distance": 0.0, "side": walk_side(str(customer.id), direction), "held": false}
	customer.render_offset_x = 0.0
	customer.render_offset_y = 0.0

static func _customer_path(customer: Dictionary, room: Dictionary) -> Array:
	var walk: Dictionary = customer.street_walk
	return walk_path(room, Vector2(float(customer.x), float(customer.y)), int(walk.side), str(walk.direction))

## Where an arriving guest stops to wait for the door.
static func wait_point(customer: Dictionary, room: Dictionary) -> float:
	return maxf(0.0, walk_length(_customer_path(customer, room)) - door_stretch(room, "enter") - WAIT_SHORT)

## Whether the door is taken for this walker. `others` are the other guests.
static func door_busy(customer: Dictionary, others: Array, room: Dictionary) -> bool:
	var entrance := Vector2(float(customer.x), float(customer.y))
	var entering: bool = customer.street_walk.direction == "enter"
	for other in others:
		var walk: Variant = other.get("street_walk")
		if entering:
			if walk is Dictionary and walk.direction == "exit" and float(walk.distance) < door_stretch(room, "exit"): return true
			if walk == null and other.get("phase") == "leaving" and Vector2(float(other.x) + float(other.get("render_offset_x", 0.0)), float(other.y) + float(other.get("render_offset_y", 0.0))).distance_to(entrance) < DOOR_CLAIM: return true
		elif walk is Dictionary and walk.direction == "enter" and float(walk.distance) > wait_point(other, room) + 0.000001:
			return true
		# Leaving guests step out one behind another, a guest's width apart.
		# (Two at the door tile at once: the lower id goes first, never both waiting.)
		elif walk is Dictionary and walk.direction == "exit" and float(walk.distance) < SPACING and float(customer.street_walk.distance) <= 0.0 \
				and (float(walk.distance) > 0.0 or str(other.id).naturalnocasecmp_to(str(customer.id)) < 0):
			return true
	return false

## Advances a walk; true once it is over (an arriving guest then carries on
## with their visit, a leaving guest departs). A busy door holds the walker.
static func step_walk(customer: Dictionary, delta: float, speed: float, room: Dictionary, busy: bool) -> bool:
	var walk: Dictionary = customer.street_walk
	var length := walk_length(_customer_path(customer, room))
	var limit := length
	if busy:
		if walk.direction == "exit" and float(walk.distance) <= 0.0: limit = 0.0
		elif walk.direction == "enter":
			var wait := wait_point(customer, room)
			if float(walk.distance) <= wait + 0.000001: limit = wait
	var before := float(walk.distance)
	walk.distance = minf(limit, before + delta * speed)
	walk.held = float(walk.distance) <= before and float(walk.distance) < length
	customer.visual_elapsed = float(customer.get("visual_elapsed", 0.0)) + delta
	return float(walk.distance) + 0.000000001 >= length

static func present_walk(visible: Dictionary, saved: Dictionary, room: Dictionary) -> void:
	if not saved.has("street_walk"): return
	var walk: Dictionary = saved.street_walk
	var path := _customer_path(saved, room)
	if walk.direction == "enter": path.reverse()
	# Walk the path `distance` cells from its start.
	var left := float(walk.distance)
	var at: Vector2 = path[0]
	var heading := Vector2(path[1]) - Vector2(path[0])
	for i in range(1, path.size()):
		var segment := Vector2(path[i]) - Vector2(path[i - 1])
		heading = segment
		if left <= segment.length():
			at = Vector2(path[i - 1]) + segment.normalized() * left
			break
		left -= segment.length()
		at = path[i]
	visible.x = at.x
	visible.y = at.y
	heading = heading.normalized()
	for key in STEP:
		if Vector2(STEP[key]) == heading.round(): visible.facing = key
	visible.visual_phase = "stand" if walk.get("held", false) else "walk"
	visible.doorway = true

static func valid_walk(customer: Dictionary, room: Variant) -> bool:
	if not customer.has("street_walk"): return true
	var walk: Variant = customer.street_walk
	if not street_walks(room) or not walk is Dictionary or not walk.get("direction") in ["enter", "exit"] or not walk.get("side") in [-1, 1, -1.0, 1.0] or not walk.get("held") is bool: return false
	var distance: Variant = walk.get("distance")
	if not (distance is float or distance is int) or not is_finite(float(distance)) or float(distance) < 0.0: return false
	return float(distance) < walk_length(walk_path(room, Vector2(float(customer.get("x", 0)), float(customer.get("y", 0))), int(walk.side), str(walk.direction)))
