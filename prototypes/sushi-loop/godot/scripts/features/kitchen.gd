extends RefCounted
## Kitchen (#100, #101, #103): a 7x7 room, wall connectors, the belt drawn between them
## and the machines standing on it. Headless; ported from
## design/kitchen-103-preview/engine.js (approved 2026-12-25).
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
## - A plate is a set: `on` lists its ingredients in draw order (`z`), whichever
##   went on first. A set that is part of no recipe is ruined; nothing un-ruins it.
## - A machine stands on belt and covers a block of floor. Blocks stay inside the
##   room and may not overlap: that is the whole spacing rule.
## - The Join covers three tiles in a line. Belt runs into its two ends (from any
##   side but its middle) and one belt runs out of its middle, to either side. It
##   waits for a plate at each end, holds both for `work_ticks`, and hands on one.
## - The Bin covers one tile and ends a line: belt runs into it from any side and none
##   runs out. Like an outlet it is always free, taking a plate from every belt that
##   reaches it every tick, whatever is on it, so nothing backs up behind it.
## - Belt stays where it was drawn. Setting a machine down keeps every link that
##   suits it and cuts the rest; taking it away leaves the belt that was linked.
##   Links between a Join's own tiles are never stored; `belt_view` adds them.
## Cash is the session's: draw() reports `laid`, tick() events carry `value`, and
## the session charges and refunds machines. Tests: tests/kitchen_tests.gd (belt),
## tests/kitchen_join_tests.gd (machines and plates), tests/kitchen_bin_tests.gd.
##
## A kitchen record (saved, JSON-safe):
##   {"tick", "connectors": [{"id", "wall", "at", "kind", "item", "mode", "feed"}],
##    "belts": {"x,y": {"ins": [sides], "outs": [sides], "turn", "take"}},
##    "plates": {"x,y": {"id", "on": [ingredients], "from", "made" (the tick a Join made it)}},
##    "machines": {"x,y" (its middle): {"id", "axis": "h"|"v" ("o" for a Bin: no way round), "work": null|{"left", "a", "b", "on", "began"}}},
##    "next_plate", "served", "cleared", "ruined", "earned", "steps"}
## A guest room's line (GameSession.room_line) is the same record with no machines.
const PATH := "res://content/kitchen.json"
const SIDES := ["N", "E", "S", "W"]
const VEC := {"N": Vector2i(0, -1), "E": Vector2i(1, 0), "S": Vector2i(0, 1), "W": Vector2i(-1, 0)}
const OPP := {"N": "S", "E": "W", "S": "N", "W": "E"}
## Sides of a Join's middle where its ends are, and where its belt may leave.
## "o" is a one-tile machine: no ends, no way out.
const ENDS := {"h": ["W", "E"], "v": ["N", "S"], "o": []}
const WAYS := {"h": ["N", "S"], "v": ["W", "E"], "o": []}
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
	return {"tick": 0, "steps": 0, "connectors": connectors, "belts": {}, "plates": {}, "machines": {}, "next_plate": 1, "served": 0, "cleared": 0, "ruined": 0, "earned": 0}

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

# ---------------------------------------------------------------- plates

## Everything on two plates as one plate's set, in draw order.
static func plate_on(a: Array, b: Array) -> Array:
	var on: Array = a.duplicate()
	for item in b:
		if not on.has(item): on.append(item)
	on.sort_custom(func(x, y): return int(balance().ingredients[x].z) < int(balance().ingredients[y].z))
	return on

## The recipe a plate is, or "".
static func recipe_of(on: Array) -> String:
	for id in balance().recipes:
		var has: Array = balance().recipes[id].has
		if has.size() == on.size() and has.all(func(i): return on.has(i)): return id
	return ""

## No recipe has all of this on it.
static func ruined(on: Array) -> bool:
	if on.size() < 2: return false
	for recipe in balance().recipes.values():
		if on.all(func(i): return recipe.has.has(i)): return false
	return true

static func value_of(on: Array) -> int:
	var recipe := recipe_of(on)
	if recipe != "": return int(balance().recipes[recipe].value)
	return int(balance().ingredients[on[0]].value) if on.size() == 1 else 0

# ---------------------------------------------------------------- machines

static func machine_price(id: String) -> int: return int(balance().machines[id].price)

## The ways round a machine can stand.
static func axes_of(id: String) -> Array: return ["o"] if int(balance().machines[id].size) == 1 else ["h", "v"]

## The floor a machine covers: its middle, then its two ends (none for a Bin).
static func block_of(mid: String, axis: String) -> Array:
	return [mid] + ENDS[axis].map(func(s): return step(mid, s))

## The middle of the machine standing on a tile, or "".
static func machine_at(state: Dictionary, k: String) -> String:
	if state.machines.is_empty(): return ""
	var p := xy(k)
	for mid in state.machines:
		var d := p - xy(mid)
		if d == Vector2i.ZERO: return mid
		match state.machines[mid].axis:
			"h": if d.y == 0 and absi(d.x) == 1: return mid
			"v": if d.x == 0 and absi(d.y) == 1: return mid
	return ""

static func is_bin(state: Dictionary, k: String) -> bool:
	return state.machines.has(k) and state.machines[k].id == "bin"

## A Join's middle.
static func is_middle(state: Dictionary, k: String) -> bool:
	return state.machines.has(k) and not is_bin(state, k)

static func is_end(state: Dictionary, k: String) -> bool:
	return not state.machines.has(k) and machine_at(state, k) != ""

## The footprint rule: inside the room, and on no other machine's block. `own` is
## the machine being moved, which never blocks itself.
static func fits(state: Dictionary, mid: String, axis: String, own := "") -> bool:
	for k in block_of(mid, axis):
		if not inside(xy(k)): return false
		var there := machine_at(state, k)
		if there != "" and there != own: return false
	return true

## A tile's belt with its machine's own links added: a Join's ends run to its
## middle, and its middle takes from both ends. What the screen draws.
static func belt_view(state: Dictionary, k: String) -> Dictionary:
	var b: Dictionary = state.belts[k]
	var mid := machine_at(state, k)
	if mid == "" or is_bin(state, mid): return b
	if mid == k: return {"ins": ENDS[state.machines[mid].axis], "outs": b.outs}
	return {"ins": b.ins, "outs": [side_to(k, mid)]}

static func _unlink(state: Dictionary, k: String, s: String) -> void:
	for pair in [[state.belts[k], s], [belt(state, step(k, s)), OPP[s]]]:
		if pair[0] == null: continue
		pair[0].ins = pair[0].ins.filter(func(x): return x != pair[1])
		pair[0].outs = pair[0].outs.filter(func(x): return x != pair[1])

## Stands a machine on its block: links that suit it stay, the rest are cut.
static func _settle(state: Dictionary, mid: String, machine: Dictionary) -> void:
	for s in ENDS[machine.axis]:
		var k := step(mid, s)
		var end := _ensure(state, k)
		if links_of(end).has(OPP[s]): _unlink(state, k, OPP[s])
		for o in end.outs.duplicate(): _unlink(state, k, o)
	var middle := _ensure(state, mid)
	if machine.id == "bin":
		# It only takes plates, starting with one it is set down on.
		for s in middle.outs.duplicate(): _unlink(state, mid, s)
		state.plates.erase(mid)
	else:
		for s in middle.ins.duplicate(): _unlink(state, mid, s)
		for s in middle.outs.slice(1): _unlink(state, mid, s)
	middle.turn = 0
	state.machines[mid] = machine

## Takes a machine off its block. Belt linked to anything stays; bare tiles clear.
static func _lift(state: Dictionary, mid: String) -> Dictionary:
	var machine: Dictionary = state.machines[mid]
	state.machines.erase(mid)
	for k in block_of(mid, machine.axis):
		if links_of(state.belts[k]).is_empty():
			state.belts.erase(k)
			state.plates.erase(k)
	return machine

## The way round that keeps most of the belt already there, among those that
## fit; "" when neither does. Level wins a tie.
static func best_axis(state: Dictionary, mid: String) -> String:
	var best := ""
	var most := -1
	for axis in ["h", "v"]:
		if not fits(state, mid, axis): continue
		var score := 0
		var middle: Variant = belt(state, mid)
		if middle != null and middle.outs.any(func(s): return WAYS[axis].has(s)): score += 1
		for s in ENDS[axis]:
			var end: Variant = belt(state, step(mid, s))
			if end != null and end.ins.any(func(i): return i != OPP[s]): score += 1
		if score > most: most = score; best = axis
	return best

## Sets a new machine down with its middle on `mid`; "" picks its best axis. A
## one-tile machine has only one.
static func place_machine(state: Dictionary, id: String, mid: String, axis := "") -> Dictionary:
	if not balance().machines.has(id): return _fail("Unknown machine.")
	if axes_of(id) == ["o"]: axis = "o"
	elif axis == "": axis = best_axis(state, mid)
	if not axes_of(id).has(axis) or not fits(state, mid, axis): return _fail("It needs clear floor.")
	_settle(state, mid, {"id": id, "axis": axis, "work": null})
	return {"ok": true, "mid": mid, "axis": axis}

## Moves a machine, with the plate it is working on. Its belt stays put.
static func move_machine(state: Dictionary, from: String, to: String, axis := "") -> Dictionary:
	if not state.machines.has(from): return _fail("No machine here.")
	if axis == "": axis = state.machines[from].axis
	if not axes_of(state.machines[from].id).has(axis) or not fits(state, to, axis, from): return _fail("It needs clear floor.")
	if to != from or axis != state.machines[from].axis:
		var machine := _lift(state, from)
		machine.axis = axis
		_settle(state, to, machine)
	return {"ok": true, "mid": to, "axis": axis}

## Turns on the spot; against a wall it steps along by a tile so it fits.
static func turn_machine(state: Dictionary, mid: String) -> Dictionary:
	if not state.machines.has(mid): return _fail("No machine here.")
	if is_bin(state, mid): return _fail("It is the same from every side.")
	var axis := "v" if state.machines[mid].axis == "h" else "h"
	for k in block_of(mid, axis):
		if fits(state, k, axis, mid): return move_machine(state, mid, k, axis)
	return _fail("No room to turn here.")

## Takes a machine away; `id` says what to refund.
static func sell_machine(state: Dictionary, mid: String) -> Dictionary:
	if not state.machines.has(mid): return _fail("No machine here.")
	return {"ok": true, "id": _lift(state, mid).id}

## Whether a middle's one belt may still leave by side `s`.
static func _can_leave(state: Dictionary, mid: String, s: String) -> bool:
	return WAYS[state.machines[mid].axis].has(s) and state.belts[mid].outs.is_empty()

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
		if is_middle(state, m.tile): return _fail("Belt runs into a Join at its ends.")
		if b != null and b.ins.has(m.side): return {"ok": true, "laid": false}
		if b != null and b.outs.has(m.side): return _fail("That tile already runs into the wall.")
		var t := _ensure(state, m.tile)
		t.ins = _order(t.ins + [m.side])
		return {"ok": true, "laid": b == null}
	var a: Variant = belt(state, from)
	if a == null: return _fail("Start at an inlet or on belt you have laid.")
	if is_end(state, from): return _fail("Plates leave a Join from its middle.")
	if is_bin(state, from): return _fail("Nothing comes out of a Bin.")
	if not to is String:
		var c := connector(state, int(to))
		if c.is_empty(): return _fail("No such connector.")
		var m := mouth_of(c)
		if m.tile != from: return _fail("Not next to that connector.")
		if c.kind != "out": return _fail("Inlets only send plates.")
		if a.outs.has(m.side): return {"ok": true, "laid": false}
		if is_middle(state, from) and not _can_leave(state, from, m.side): return _fail("One belt leaves a Join, from its middle.")
		a.outs = _order(a.outs + [m.side])
		return {"ok": true, "laid": false}
	var s := side_to(from, to)
	if s == "": return _fail("Belt goes one tile at a time.")
	if not inside(xy(to)): return _fail("Belt stays on the kitchen floor.")
	if a.outs.has(s): return {"ok": true, "laid": false}
	if a.ins.has(s): return _fail("The belt already runs the other way here.")
	if is_middle(state, from) and not _can_leave(state, from, s): return _fail("One belt leaves a Join, from its middle.")
	if is_middle(state, to): return _fail("Belt runs into a Join at its ends.")
	var laid: bool = belt(state, to) == null
	a.outs = _order(a.outs + [s])
	var t := _ensure(state, to)
	t.ins = _order(t.ins + [OPP[s]])
	return {"ok": true, "laid": laid}

## Removes a tile's belt and every link to it, and the plate on it.
static func erase(state: Dictionary, k: String) -> Dictionary:
	var b: Variant = belt(state, k)
	if b == null: return _fail("No belt here.")
	if machine_at(state, k) != "": return _fail("A machine stands here.")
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
		if is_middle(state, m.tile): return []
		var b: Variant = belt(state, m.tile)
		if b != null and links_of(b).has(m.side): return []
		return [{"to": m.tile, "side": m.side, "kind": "joint" if b != null else "build"}]
	var b: Variant = belt(state, head)
	if b == null or is_end(state, head) or is_bin(state, head): return []
	var out: Array = []
	for s in SIDES:
		if b.ins.has(s) or b.outs.has(s): continue
		if is_middle(state, head) and not _can_leave(state, head, s): continue
		if to_wall(head, s):
			var c := connector_at(state, head, s)
			if not c.is_empty() and c.kind == "out": out.append({"to": int(c.id), "side": s, "kind": "outlet"})
			continue
		var n := step(head, s)
		if is_middle(state, n): continue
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
	return state.belts.keys().filter(func(k): return exits_of(state, k).is_empty() and not is_end(state, k) and not is_bin(state, k))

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
## Plates on a Join's ends stay for the Join, which works after the plates move.
## Returns this tick's events: {kind: "served"|"cleared", connector, tile, on, value}
## {kind: "merged", tile, on, ruined, value: 0} and {kind: "binned", tile, from, on, value: 0}
## (`from` as a plate's: the tile it left, or "wall:<side>" straight off an inlet).
static func tick(state: Dictionary) -> Array:
	state.tick = int(state.tick) + 1
	var events: Array = []
	var plates: Dictionary = state.plates
	var moving := {}
	var claimed := {}
	var waiting := {}
	for k in plates:
		if not is_end(state, k): waiting[k] = true
	for pass_index in 2:
		var changed := true
		while changed:
			changed = false
			var asks := {}
			for k in waiting.keys():
				var chosen := {}
				for e in _candidates(state, k):
					if _free(state, e, plates, moving, claimed, pass_index > 0): chosen = e; break
				if chosen.is_empty(): continue
				if chosen.has("outlet") or is_bin(state, chosen.tile):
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
		if is_bin(state, e.tile):
			events.append(_binned(e.tile, k, p.on))
			continue
		var t: Dictionary = state.belts[e.tile]
		if t.ins.size() > 1: t.take = (t.ins.find(OPP[e.side]) + 1) % t.ins.size()
		var moved := p.duplicate()
		moved.from = k
		next[e.tile] = moved
	state.plates = next
	_work(state, events)
	# Inlets: one plate every feed_ticks ticks onto a free mouth the belt starts from.
	for c in state.connectors:
		if c.kind != "in" or c.item == null: continue
		c.feed = maxi(0, int(c.feed) - 1)
		var m := mouth_of(c)
		var b: Variant = belt(state, m.tile)
		if int(c.feed) > 0 or b == null or not b.ins.has(m.side) or state.plates.has(m.tile): continue
		if is_bin(state, m.tile): events.append(_binned(m.tile, "wall:" + m.side, [c.item]))
		else: state.plates[m.tile] = {"id": int(state.next_plate), "on": [c.item], "from": "wall:" + m.side}
		state.next_plate = int(state.next_plate) + 1
		c.feed = int(balance().feed_ticks)
	return events

## Joins: finish the plate in hand, else start on the next pair once the middle is clear.
static func _work(state: Dictionary, events: Array) -> void:
	for mid in state.machines:
		var machine: Dictionary = state.machines[mid]
		if machine.id != "join": continue
		if machine.work != null:
			machine.work.left = int(machine.work.left) - 1
			if int(machine.work.left) > 0: continue
			var on: Array = machine.work.on
			var bad := ruined(on)
			state.plates[mid] = {"id": int(state.next_plate), "on": on, "from": mid, "made": int(state.tick)}
			state.next_plate = int(state.next_plate) + 1
			if bad: state.ruined = int(state.ruined) + 1
			machine.work = null
			events.append({"kind": "merged", "tile": mid, "on": on, "ruined": bad, "value": 0})
		elif not state.plates.has(mid):
			var ends := block_of(mid, machine.axis).slice(1)
			if not (state.plates.has(ends[0]) and state.plates.has(ends[1])): continue
			var a: Array = state.plates[ends[0]].on
			var b: Array = state.plates[ends[1]].on
			machine.work = {"left": int(balance().work_ticks), "a": a, "b": b, "on": plate_on(a, b), "began": int(state.tick)}
			state.plates.erase(ends[0])
			state.plates.erase(ends[1])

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

static func _free(state: Dictionary, e: Dictionary, plates: Dictionary, moving: Dictionary, claimed: Dictionary, vacating_ok: bool) -> bool:
	if e.has("outlet") or is_bin(state, e.tile): return true
	if claimed.has(e.tile): return false
	if not plates.has(e.tile): return true
	return vacating_ok and moving.has(e.tile)

static func _binned(tile: String, from: String, on: Array) -> Dictionary:
	return {"kind": "binned", "tile": tile, "from": from, "on": on, "value": 0}

static func _arrive(state: Dictionary, outlet: Dictionary, plate: Dictionary, from: String) -> Dictionary:
	if outlet.mode == "serve":
		var value := value_of(plate.on)
		state.served = int(state.served) + 1
		state.earned = int(state.earned) + value
		return {"kind": "served", "connector": int(outlet.id), "tile": from, "on": plate.on, "value": value, "plate": int(plate.id)}
	state.cleared = int(state.cleared) + 1
	return {"kind": "cleared", "connector": int(outlet.id), "tile": from, "on": plate.on, "value": 0, "plate": int(plate.id)}

# ---------------------------------------------------------------- saves

## Whether a saved kitchen record is well formed.
static func valid(state: Variant) -> bool:
	if not state is Dictionary: return false
	for field in ["tick", "steps", "next_plate", "served", "cleared", "ruined", "earned"]:
		var v: Variant = state.get(field)
		if not (v is int or v is float) or float(v) < 0.0: return false
	if not state.get("connectors") is Array or not state.get("belts") is Dictionary or not state.get("plates") is Dictionary or not state.get("machines") is Dictionary: return false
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
		if not state.belts.has(k) or not p is Dictionary or not _valid_set(p.get("on")): return false
	return _valid_machines(state)

static func _valid_set(on: Variant) -> bool:
	return on is Array and not on.is_empty() and on.all(func(i): return i is String and balance().ingredients.has(i))

## Known machines on belt, inside the room, no two on one tile, their work whole.
static func _valid_machines(state: Dictionary) -> bool:
	var taken := {}
	for mid in state.machines:
		var machine: Variant = state.machines[mid]
		if not mid is String or not machine is Dictionary or not balance().machines.has(machine.get("id")) or not axes_of(machine.id).has(machine.get("axis")): return false
		for k in block_of(mid, machine.axis):
			if taken.has(k) or not state.belts.has(k): return false
			taken[k] = true
		var work: Variant = machine.get("work")
		if work == null: continue
		if not work is Dictionary: return false
		for part in ["a", "b", "on"]:
			if not _valid_set(work.get(part)): return false
		for part in ["left", "began"]:
			if not (work.get(part) is int or work.get(part) is float): return false
	return true

## JSON numbers come back as floats: counters and indices back to ints.
static func normalize(state: Dictionary) -> void:
	for field in ["tick", "steps", "next_plate", "served", "cleared", "ruined", "earned"]: state[field] = int(state[field])
	for c in state.connectors:
		c.id = int(c.id); c.at = int(c.at); c.feed = int(c.feed)
	for b in state.belts.values():
		b.turn = int(b.turn); b.take = int(b.take)
	for p in state.plates.values():
		p.id = int(p.id)
		if p.has("made"): p.made = int(p.made)
	for machine in state.machines.values():
		if machine.work == null: continue
		machine.work.left = int(machine.work.left)
		machine.work.began = int(machine.work.began)
