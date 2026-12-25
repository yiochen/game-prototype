extends RefCounted
## Kitchen (#100): a 7x7 room, wall connectors and the belt drawn between them.
## Headless; ported from design/kitchen-100-preview/engine.js (approved 2026-12-19).
##
## - Connectors sit in the walls. An inlet sends plates into the floor tile in
##   front of it (its mouth); an outlet takes plates from its mouth. Their places
##   come from the plot's inlet and outlet counts (content/kitchen.json layouts).
## - Belt is a set of one-way links between neighbouring tiles, drawn from a head:
##   an inlet (a connector id, int) or belt already laid (a tile key "x,y").
## - Each tick every plate moves one tile, one plate per tile. A junction takes
##   turns between its ways out and prefers a free tile; a merge takes turns
##   between its ways in. Nothing looks at a plate to decide where it goes.
## - A tile with no way out is a loose end: plates stack up against it.
## - Erasing refunds in full. No reversing (user, 2026-12-25: it gets complicated with joins and splitters).
## Cash is the session's: draw() reports `laid`, erase() `refund`, tick() events
## carry `value`. Tests: tests/kitchen_tests.gd.
##
## A kitchen record (saved, JSON-safe):
##   {"tick", "connectors": [{"id", "wall", "at", "kind", "item", "mode", "feed"}],
##    "belts": {"x,y": {"ins": [sides], "outs": [sides], "turn", "take"}},
##    "plates": {"x,y": {"id", "item", "from"}}, "next_plate", "served", "cleared", "earned", "steps"}
const PATH := "res://content/kitchen.json"
const SIDES := ["N", "E", "S", "W"]
const VEC := {"N": Vector2i(0, -1), "E": Vector2i(1, 0), "S": Vector2i(0, 1), "W": Vector2i(-1, 0)}
const OPP := {"N": "S", "E": "W", "S": "N", "W": "E"}
static var _balance: Dictionary = {}

static func balance() -> Dictionary:
	if _balance.is_empty(): _balance = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _balance

static func size() -> int: return int(balance().size)

# ---------------------------------------------------------------- geometry

static func key(x: int, y: int) -> String: return "%d,%d" % [x, y]

static func xy(k: String) -> Vector2i:
	var parts := k.split(",")
	return Vector2i(int(parts[0]), int(parts[1]))

static func inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < size() and p.y < size()

static func step(k: String, s: String) -> String:
	var p: Vector2i = xy(k) + VEC[s]
	return key(p.x, p.y)

static func side_to(a: String, b: String) -> String:
	for s in SIDES:
		if step(a, s) == b: return s
	return ""

static func _fail(why: String) -> Dictionary: return {"ok": false, "why": why}

static func _order(sides: Array) -> Array:
	return SIDES.filter(func(s): return sides.has(s))

# ---------------------------------------------------------------- connectors

## "W2in,N4out" -> [{wall, at, kind}]; [] if any part is malformed.
static func parse_connectors(text: String) -> Array:
	var out: Array = []
	var pattern := RegEx.create_from_string("^([NESW])(\\d)(in|out)$")
	for part in text.split(",", false):
		var m := pattern.search(part.strip_edges())
		if m == null: return []
		out.append({"wall": m.get_string(1), "at": int(m.get_string(2)), "kind": m.get_string(3)})
	return out

## The floor tile a connector opens onto, and the side of that tile it is on.
static func mouth_of(c: Dictionary) -> Dictionary:
	var last := size() - 1
	var at := int(c.at)
	var tile := ""
	match str(c.wall):
		"W": tile = key(0, at)
		"E": tile = key(last, at)
		"N": tile = key(at, 0)
		_: tile = key(at, last)
	return {"tile": tile, "side": str(c.wall)}

## What a plot asks of its connectors: on the wall, no two on one mouth tile, no
## inlet straight across the room from an outlet, at least one of each.
static func layout_errors(cs: Array) -> Array:
	var errors: Array = []
	var mouths := {}
	for c in cs:
		if int(c.at) < 0 or int(c.at) >= size(): errors.append("%s%d: off the wall." % [c.wall, c.at])
		var m: String = mouth_of(c).tile
		if mouths.has(m): errors.append("%s%d: shares its floor tile with another connector." % [c.wall, c.at])
		mouths[m] = true
	for a in cs:
		for b in cs:
			if a.kind == "in" and b.kind == "out" and a.wall == OPP[b.wall] and int(a.at) == int(b.at):
				errors.append("%s%din faces %s%dout straight across the room." % [a.wall, a.at, b.wall, b.at])
	if not cs.any(func(c): return c.kind == "in"): errors.append("No inlet.")
	if not cs.any(func(c): return c.kind == "out"): errors.append("No outlet.")
	return errors

## The connector text for a plot of `ins` inlets and `outs` outlets ("" if none is authored).
static func layout_for(ins: int, outs: int) -> String:
	return str(balance().layouts.get("%d/%d" % [ins, outs], ""))

# ---------------------------------------------------------------- state

## A new kitchen. `items` maps connector index -> ingredient for inlets (tests).
static func create(connector_text: String, items := {}) -> Dictionary:
	var connectors: Array = []
	var i := 0
	for c in parse_connectors(connector_text):
		connectors.append({"id": i, "wall": c.wall, "at": c.at, "kind": c.kind,
			"item": items.get(i) if c.kind == "in" else null, "mode": "serve" if c.kind == "out" else null, "feed": 0})
		i += 1
	return {"tick": 0, "steps": 0, "connectors": connectors, "belts": {}, "plates": {}, "next_plate": 1, "served": 0, "cleared": 0, "earned": 0}

static func connector(state: Dictionary, id: int) -> Dictionary:
	var list: Array = state.connectors
	return list[id] if id >= 0 and id < list.size() else {}

static func connector_at(state: Dictionary, tile: String, side: String) -> Dictionary:
	for c in state.connectors:
		var m := mouth_of(c)
		if m.tile == tile and m.side == side: return c
	return {}

static func belt(state: Dictionary, k: String) -> Variant:
	return state.belts.get(k)

static func _ensure(state: Dictionary, k: String) -> Dictionary:
	if not state.belts.has(k): state.belts[k] = {"ins": [], "outs": [], "turn": 0, "take": 0}
	return state.belts[k]

static func links_of(b: Variant) -> Array:
	return (b.ins + b.outs) if b is Dictionary else []

## Whether side `s` of tile `k` is the wall.
static func to_wall(k: String, s: String) -> bool:
	return not inside(xy(step(k, s)))

# ---------------------------------------------------------------- drawing

## One step of a stroke: from a head (a tile key, or an inlet's id) to a
## neighbouring tile, or from a tile into an outlet (its id). {ok, laid}.
static func draw(state: Dictionary, from: Variant, to: Variant) -> Dictionary:
	if not from is String:
		var c := connector(state, int(from))
		if c.is_empty() or c.kind != "in": return _fail("Outlets only take plates.")
		var m := mouth_of(c)
		if not to is String or to != m.tile: return _fail("Belt leaves an inlet straight into the room.")
		var b: Variant = belt(state, m.tile)
		if b != null and b.ins.has(m.side): return {"ok": true, "laid": false}
		if b != null and b.outs.has(m.side): return _fail("That tile already runs into the wall.")
		var t := _ensure(state, m.tile)
		t.ins = _order(t.ins + [m.side])
		return {"ok": true, "laid": b == null}
	var a: Variant = belt(state, from)
	if a == null: return _fail("Start at an inlet or on belt you have laid.")
	if not to is String:
		var c := connector(state, int(to))
		if c.is_empty(): return _fail("No such connector.")
		var m := mouth_of(c)
		if m.tile != from: return _fail("Not next to that connector.")
		if c.kind != "out": return _fail("Inlets only send plates.")
		if not a.outs.has(m.side): a.outs = _order(a.outs + [m.side])
		return {"ok": true, "laid": false}
	var s := side_to(from, to)
	if s == "": return _fail("Belt goes one tile at a time.")
	if not inside(xy(to)): return _fail("Belt stays on the kitchen floor.")
	if a.outs.has(s): return {"ok": true, "laid": false}
	if a.ins.has(s): return _fail("The belt already runs the other way here.")
	var laid: bool = belt(state, to) == null
	a.outs = _order(a.outs + [s])
	var t := _ensure(state, to)
	t.ins = _order(t.ins + [OPP[s]])
	return {"ok": true, "laid": laid}

## Removes a tile's belt and every link to it, and the plate on it.
static func erase(state: Dictionary, k: String) -> Dictionary:
	var b: Variant = belt(state, k)
	if b == null: return _fail("No belt here.")
	for s in links_of(b):
		var n: Variant = belt(state, step(k, s))
		if n == null: continue
		n.ins = n.ins.filter(func(x): return x != OPP[s])
		n.outs = n.outs.filter(func(x): return x != OPP[s])
	state.belts.erase(k)
	state.plates.erase(k)
	return {"ok": true}

# ---------------------------------------------------------------- ghosts

## What can be laid next from the active head: from an inlet, its mouth tile;
## from a tile, every side the belt does not already use. A ghost on floor
## builds ("build"), on belt joins ("joint"), into an outlet's hatch connects
## ("outlet", `to` is the outlet id). [{to, side, kind}]
static func ghosts_of(state: Dictionary, head: Variant) -> Array:
	if head == null: return []
	if not head is String:
		var c := connector(state, int(head))
		if c.is_empty() or c.kind != "in": return []
		var m := mouth_of(c)
		var b: Variant = belt(state, m.tile)
		if b != null and links_of(b).has(m.side): return []
		return [{"to": m.tile, "side": m.side, "kind": "joint" if b != null else "build"}]
	var b: Variant = belt(state, head)
	if b == null: return []
	var out: Array = []
	for s in SIDES:
		if b.ins.has(s) or b.outs.has(s): continue
		if to_wall(head, s):
			var c := connector_at(state, head, s)
			if not c.is_empty() and c.kind == "out": out.append({"to": int(c.id), "side": s, "kind": "outlet"})
			continue
		var n := step(head, s)
		out.append({"to": n, "side": s, "kind": "joint" if belt(state, n) != null else "build"})
	return out

## The head that feeds a tile (a tile key or an inlet id), or null.
static func feeder_of(state: Dictionary, k: String) -> Variant:
	var b: Variant = belt(state, k)
	if b == null or b.ins.is_empty(): return null
	var s: String = b.ins[0]
	if to_wall(k, s):
		var c := connector_at(state, k, s)
		return int(c.id) if not c.is_empty() else null
	return step(k, s) if belt(state, step(k, s)) != null else null

# ---------------------------------------------------------------- reading the belt

## Ways out of a tile: [{side, tile}] to belt, or [{side, outlet: id}] into the wall.
static func exits_of(state: Dictionary, k: String) -> Array:
	var b: Variant = belt(state, k)
	if b == null: return []
	var out: Array = []
	for s in b.outs:
		if to_wall(k, s):
			var c := connector_at(state, k, s)
			if not c.is_empty(): out.append({"side": s, "outlet": int(c.id)})
		elif belt(state, step(k, s)) != null:
			out.append({"side": s, "tile": step(k, s)})
	return out

static func loose_ends(state: Dictionary) -> Array:
	return state.belts.keys().filter(func(k): return exits_of(state, k).is_empty())

static func is_junction(state: Dictionary, k: String) -> bool:
	return links_of(belt(state, k)).size() >= 3

## The closed loop through a tile in flow order, or [] if it is not on one.
static func loop_at(state: Dictionary, k: String) -> Array:
	var tiles: Array = []
	var seen := {}
	var at := k
	while not seen.has(at):
		var b: Variant = belt(state, at)
		if b == null or b.ins.size() != 1 or b.outs.size() != 1 or to_wall(at, b.outs[0]) or to_wall(at, b.ins[0]): return []
		seen[at] = true
		tiles.append(at)
		at = step(at, b.outs[0])
	return tiles if at == k else []

# ---------------------------------------------------------------- connectors in play

static func set_inlet(state: Dictionary, id: int, item: Variant) -> Dictionary:
	var c := connector(state, id)
	if c.is_empty() or c.kind != "in": return _fail("Not an inlet.")
	if item != null and not balance().ingredients.has(item): return _fail("Unknown ingredient.")
	c.item = item
	return {"ok": true}

static func toggle_outlet(state: Dictionary, id: int) -> Dictionary:
	var c := connector(state, id)
	if c.is_empty() or c.kind != "out": return _fail("Not an outlet.")
	c.mode = "clear" if c.mode == "serve" else "serve"
	return {"ok": true, "mode": c.mode}

# ---------------------------------------------------------------- one tick

## Every plate moves one tile. A plate takes the first of its tile's ways out,
## starting from the tile's turn, that is free. Rounds: first only empty tiles
## and outlets are free, then tiles whose plate is leaving; a tile two plates
## want takes them in turn. Plates waiting on each other in a ring all move
## together (a packed loop still turns). Then inlets put plates on free mouths.
## Returns this tick's events: {kind: "served"|"cleared", connector, tile, item, value}.
static func tick(state: Dictionary) -> Array:
	state.tick = int(state.tick) + 1
	var events: Array = []
	var plates: Dictionary = state.plates
	var moving := {}
	var claimed := {}
	var waiting := {}
	for k in plates: waiting[k] = true
	for pass_index in 2:
		var changed := true
		while changed:
			changed = false
			var asks := {}
			for k in waiting.keys():
				var chosen := {}
				for e in _candidates(state, k):
					if _free(e, plates, moving, claimed, pass_index > 0): chosen = e; break
				if chosen.is_empty(): continue
				if chosen.has("outlet"):
					moving[k] = chosen
					waiting.erase(k)
					changed = true
					continue
				asks.get_or_add(chosen.tile, []).append({"k": k, "e": chosen})
			for t in asks:
				# The target takes the asker on its next turn of ways in.
				var b: Dictionary = state.belts[t]
				var ins: Array = b.ins
				var start := int(b.take) % maxi(1, ins.size())
				var ranked: Array = ins.slice(start) + ins.slice(0, start)
				var list: Array = asks[t]
				var win: Dictionary = list[0]
				for ask in list:
					if ranked.find(OPP[ask.e.side]) < ranked.find(OPP[win.e.side]): win = ask
				moving[win.k] = win.e
				claimed[t] = win.k
				waiting.erase(win.k)
				changed = true
	# Rings: a waiting plate whose first way out holds a waiting plate, round and back.
	for k in waiting.keys():
		if not waiting.has(k): continue
		var ring: Array = []
		var at_ring := {}
		var cur: Variant = k
		while cur != null and waiting.has(cur) and not at_ring.has(cur):
			var found := {}
			for c in _candidates(state, cur):
				if c.has("tile") and plates.has(c.tile) and waiting.has(c.tile) and not claimed.has(c.tile): found = c; break
			if found.is_empty(): cur = null; break
			ring.append([cur, found])
			at_ring[cur] = true
			cur = found.tile
		if cur != null and at_ring.has(cur):
			var from_index := 0
			while ring[from_index][0] != cur: from_index += 1
			for entry in ring.slice(from_index):
				moving[entry[0]] = entry[1]
				claimed[entry[1].tile] = entry[0]
				waiting.erase(entry[0])
	# Apply every move at once.
	var next := {}
	for k in plates:
		if not moving.has(k):
			var p: Dictionary = plates[k].duplicate()
			p.from = k
			next[k] = p
	for k in moving:
		var e: Dictionary = moving[k]
		var b: Dictionary = state.belts[k]
		var p: Dictionary = plates[k]
		if b.outs.size() > 1: b.turn = (b.outs.find(e.side) + 1) % b.outs.size()
		if e.has("outlet"):
			events.append(_arrive(state, connector(state, int(e.outlet)), p, k))
			continue
		var t: Dictionary = state.belts[e.tile]
		if t.ins.size() > 1: t.take = (t.ins.find(OPP[e.side]) + 1) % t.ins.size()
		var moved := p.duplicate()
		moved.from = k
		next[e.tile] = moved
	state.plates = next
	# Inlets: one plate every feed_ticks ticks onto a free mouth the belt starts from.
	for c in state.connectors:
		if c.kind != "in" or c.item == null: continue
		c.feed = maxi(0, int(c.feed) - 1)
		var m := mouth_of(c)
		var b: Variant = belt(state, m.tile)
		if int(c.feed) > 0 or b == null or not b.ins.has(m.side) or state.plates.has(m.tile): continue
		state.plates[m.tile] = {"id": int(state.next_plate), "item": c.item, "from": "wall:" + m.side}
		state.next_plate = int(state.next_plate) + 1
		c.feed = int(balance().feed_ticks)
	return events

static func _candidates(state: Dictionary, k: String) -> Array:
	var ex := exits_of(state, k)
	if ex.is_empty(): return []
	var outs: Array = state.belts[k].outs
	var start := int(state.belts[k].turn) % outs.size()
	var result: Array = []
	for s in outs.slice(start) + outs.slice(0, start):
		for e in ex:
			if e.side == s: result.append(e)
	return result

static func _free(e: Dictionary, plates: Dictionary, moving: Dictionary, claimed: Dictionary, vacating_ok: bool) -> bool:
	if e.has("outlet"): return true
	if claimed.has(e.tile): return false
	if not plates.has(e.tile): return true
	return vacating_ok and moving.has(e.tile)

static func _arrive(state: Dictionary, outlet: Dictionary, plate: Dictionary, from: String) -> Dictionary:
	if outlet.mode == "serve":
		var value := int(balance().ingredients[plate.item].value)
		state.served = int(state.served) + 1
		state.earned = int(state.earned) + value
		return {"kind": "served", "connector": int(outlet.id), "tile": from, "item": plate.item, "value": value, "plate": int(plate.id)}
	state.cleared = int(state.cleared) + 1
	return {"kind": "cleared", "connector": int(outlet.id), "tile": from, "item": plate.item, "value": 0, "plate": int(plate.id)}

# ---------------------------------------------------------------- saves

## Whether a saved kitchen record is well formed.
static func valid(state: Variant) -> bool:
	if not state is Dictionary: return false
	for field in ["tick", "steps", "next_plate", "served", "cleared", "earned"]:
		var v: Variant = state.get(field)
		if not (v is int or v is float) or float(v) < 0.0: return false
	if not state.get("connectors") is Array or not state.get("belts") is Dictionary or not state.get("plates") is Dictionary: return false
	var i := 0
	for c in state.connectors:
		if not c is Dictionary or int(c.get("id", -1)) != i or not c.get("kind") in ["in", "out"] or not str(c.get("wall")) in SIDES: return false
		if c.kind == "in" and c.get("item") != null and not balance().ingredients.has(c.item): return false
		if c.kind == "out" and not c.get("mode") in ["serve", "clear"]: return false
		i += 1
	for k in state.belts:
		var b: Variant = state.belts[k]
		if not k is String or not inside(xy(k)) or not b is Dictionary or not b.get("ins") is Array or not b.get("outs") is Array: return false
	for k in state.plates:
		var p: Variant = state.plates[k]
		if not state.belts.has(k) or not p is Dictionary or not balance().ingredients.has(p.get("item")): return false
	return true

## JSON numbers come back as floats: counters and indices back to ints.
static func normalize(state: Dictionary) -> void:
	for field in ["tick", "steps", "next_plate", "served", "cleared", "earned"]: state[field] = int(state[field])
	for c in state.connectors:
		c.id = int(c.id); c.at = int(c.at); c.feed = int(c.feed)
	for b in state.belts.values():
		b.turn = int(b.turn); b.take = int(b.take)
	for p in state.plates.values(): p.id = int(p.id)
