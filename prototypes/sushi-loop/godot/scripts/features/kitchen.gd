extends RefCounted
## Kitchen (#94, #100, #101, #103-#106): a 7x7 room, wall connectors, the belt drawn between
## them and the machines standing on it. Headless; ported from
## design/plater-94-preview/engine.js (approved 2026-12-27).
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
## - A plate is a set: `on` lists its tokens in draw order (`z`), whichever went on
##   first. A token is an ingredient and the processes it has had: "salmon",
##   "salmon.sear". A plate no recipe has room for, or with a process too many, is
##   ruined; nothing un-ruins it.
## - A machine stands on belt and covers a block of floor. Blocks stay inside the
##   room and may not overlap: that is the whole spacing rule.
## - The Join covers three tiles in a line. Belt runs into its two ends (from any
##   side but its middle) and one belt runs out of its middle, to either side. It
##   waits for a plate at each end, holds both for `work_ticks`, and hands on one.
## - The Bin covers one tile and ends a line: belt runs into it from any side and none
##   runs out. Like an outlet it is always free, taking a plate from every belt that
##   reaches it every tick, whatever is on it, so nothing backs up behind it.
## - A station (Wasabi, Roe, Sear, Press) works on the plate on one belt tile, its work
##   tile, and may cover floor beside it (its body). It holds the plate for `work_ticks`,
##   then the plate goes on. Wasabi and Roe add their ingredient, which no inlet sends;
##   Sear and Press run their process on everything on the plate. A plate it has nothing
##   to do to (it already has it, or it is ruined) goes straight through.
## - Food rides on paper. The Plater, a one-tile station, puts a finished dish on a plate of
##   its own level's colour and lets anything else through. On paper a dish sells for
##   `bare` of its price, on a plate for the plate's `mult` (#94). No station touches a
##   plated dish; a Join tips what it takes off its plate, so its result is on paper.
## - Belt runs into a work tile from any side its body is not on, and one belt leaves; the
##   last open side is kept for that. The Press's body takes two sides that meet at a
##   corner, so belt turns through it. No belt lies under a body: setting a station down
##   takes up the belt its body covers.
## - Belt stays where it was drawn. Setting a machine down keeps every link that
##   suits it and cuts the rest; taking it away leaves the belt that was linked.
##   Links between a Join's own tiles are never stored; `belt_view` adds them.
## Cash is the session's: draw() reports `laid`, tick() events carry `value`, and
## the session charges and refunds machines. Tests: tests/kitchen_tests.gd (belt),
## tests/kitchen_join_tests.gd (machines and plates), tests/kitchen_bin_tests.gd,
## tests/kitchen_station_tests.gd.
##
## A kitchen record (saved, JSON-safe):
##   {"tick", "connectors": [{"id", "wall", "at", "kind", "item", "mode", "feed"}],
##    "belts": {"x,y": {"ins": [sides], "outs": [sides], "turn", "take"}},
##    "plates": {"x,y": {"id", "on": [tokens], "from", "made" (the tick a Join made it), "level" (its plate; none on paper)}},
##    "machines": {"x,y" (a Join's middle, a station's work tile): {"id", "axis": "h"|"v" for a Join, "o" for
##      one tile (no way round), else the sides its body is on ("E", "ES"),
##      "work": null|{"left", "on", "began", and "a", "b" (a Join) or "was" (a station), "level" (a Plater)},
##      and for a Plater "level" (its plate, 0 White to 4 Black) and "last" (the recipe it plated last)}},
##    "next_plate", "served", "cleared", "ruined", "steps"}
## A guest room's line (GameSession.room_line) is the same record with no machines.
const PATH := "res://content/kitchen.json"
const SIDES := ["N", "E", "S", "W"]
const VEC := {"N": Vector2i(0, -1), "E": Vector2i(1, 0), "S": Vector2i(0, 1), "W": Vector2i(-1, 0)}
const OPP := {"N": "S", "E": "W", "S": "N", "W": "E"}
## Sides of a Join's middle where its ends are, and where its belt may leave.
const ENDS := {"h": ["W", "E"], "v": ["N", "S"]}
const WAYS := {"h": ["N", "S"], "v": ["W", "E"]}
## Sides of a station's work tile its body is on; two also take the tile between them.
const BODY := {"N": ["N"], "E": ["E"], "S": ["S"], "W": ["W"], "ES": ["E", "S"], "SW": ["S", "W"], "WN": ["W", "N"], "NE": ["N", "E"]}
## The ways round a machine can stand, by the floor tiles it covers, in Turn's order.
const AXES := {1: ["o"], 2: ["E", "S", "W", "N"], 3: ["h", "v"], 4: ["ES", "SW", "WN", "NE"]}
## No plate: food on paper.
const PAPER := -1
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
	return {"tick": 0, "steps": 0, "connectors": connectors, "belts": {}, "plates": {}, "machines": {}, "next_plate": 1, "served": 0, "cleared": 0, "ruined": 0}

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

static func item_of(token: String) -> String: return token.get_slice(".", 0)

static func procs_of(token: String) -> Array: return Array(token.split(".")).slice(1)

static func _token(item: String, procs: Array) -> String:
	var had: Array = []
	for p in procs:
		if not had.has(p): had.append(p)
	had.sort()
	return ".".join([item] + had)

## "Seared salmon", as a player reads it.
static func name_of(token: String) -> String:
	var name := str(balance().ingredients[item_of(token)].name)
	var procs := procs_of(token).map(func(p): return str(balance().processes[p].name))
	return name if procs.is_empty() else "%s %s" % [", ".join(procs), name.to_lower()]

## Everything on two plates as one plate's set, in draw order. An ingredient on both
## keeps every process either has had.
static func plate_on(a: Array, b: Array) -> Array:
	var had := {}
	for token in a + b: had[item_of(token)] = had.get(item_of(token), []) + procs_of(token)
	var items: Array = had.keys()
	items.sort_custom(func(x, y): return float(balance().ingredients[x].z) < float(balance().ingredients[y].z))
	return items.map(func(i): return _token(i, had[i]))

## The recipe a plate is, or "".
static func recipe_of(on: Array) -> String:
	for id in balance().recipes:
		var has: Array = balance().recipes[id].has
		if has.size() == on.size() and has.all(func(i): return on.has(i)): return id
	return ""

## Whether a token can still become the recipe's: wanted, and no process too many.
static func _wanted(token: String, has: Array) -> bool:
	for want in has:
		if item_of(want) == item_of(token): return procs_of(token).all(func(p): return procs_of(want).has(p))
	return false

## No recipe has room for all of this as it is.
static func ruined(on: Array) -> bool:
	for recipe in balance().recipes.values():
		if on.all(func(token): return _wanted(token, recipe.has)): return false
	return true

## A dish's price on a plate of `level`, or on paper (PAPER).
static func price_of(recipe: String, level := PAPER) -> int:
	return maxi(1, roundi(float(balance().recipes[recipe].value) * float(balance().bare if level < 0 else balance().plates[level].mult)))

static func value_of(on: Array, level := PAPER) -> int:
	var recipe := recipe_of(on)
	if recipe != "": return price_of(recipe, level)
	return int(balance().ingredients[item_of(on[0])].get("value", 0)) if on.size() == 1 and not ruined(on) else 0

# A plate in a guest room or a pipe is named by its set, "rice+salmon" (#93), and the
# level of the plate it is on, "rice+salmon@2" (#94); paper adds nothing.
static var _dishes := {}

static func dish_id(on: Array, level := PAPER) -> String: return "+".join(on) + ("@%d" % level if level >= 0 else "")

static func plate_of(id: String) -> Array: return Array(id.get_slice("@", 0).split("+"))

## The level of the plate a dish is on, or PAPER.
static func level_of(id: String) -> int: return int(id.get_slice("@", 1)) if id.contains("@") else PAPER

## The dish whatever it is on: what a guest asks for.
static func dish_on_any(id: String) -> String: return id.get_slice("@", 0)

static func is_dish(id: Variant) -> bool:
	return id is String and not dish(id).is_empty()

## {name, price} of a kitchen's plate, or {} for an id no kitchen can send.
static func dish(id: String) -> Dictionary:
	if not _dishes.has(id):
		var on := plate_of(id)
		var level := level_of(id)
		_dishes[id] = {}
		if id == dish_id(on, level) and level < balance().plates.size() and (level < 0 or recipe_of(on) != "") and _valid_set(on) and plate_on(on, []) == on and not ruined(on):
			var recipe := recipe_of(on)
			_dishes[id] = {"name": str(balance().recipes[recipe].name) if recipe != "" else ", ".join(on.map(name_of)), "price": value_of(on, level)}
	return _dishes[id]

## Whether only its station puts an ingredient on a plate, never an inlet.
static func is_add_on(item: String) -> bool: return bool(balance().ingredients[item].get("add_on", false))

## What an inlet can send.
static func inlet_items() -> Array: return balance().ingredients.keys().filter(func(i): return not is_add_on(i))

## The creature whose first catch unlocks an ingredient, or "".
static func catch_of(item: String) -> String: return str(balance().ingredients[item].get("catch", ""))

## Whether inlets can send it; `caught` lists the creatures caught so far.
static func unlocked(item: String, caught: Array) -> bool:
	return balance().ingredients.has(item) and not is_add_on(item) and (catch_of(item) == "" or caught.has(catch_of(item)))

## What a station makes of a plate; the same set when it has nothing to do to it.
static func after(id: String, on: Array) -> Array:
	var spec: Dictionary = balance().machines[id]
	if ruined(on): return on
	if spec.has("adds"): return on if on.any(func(token): return item_of(token) == spec.adds) else plate_on(on, [spec.adds])
	if spec.has("applies"): return on.map(func(token): return _token(item_of(token), procs_of(token) + [spec.applies]))
	return on

## What a station makes of the plate in front of it: {on, level}, or {} for nothing to do.
static func work_on(machine: Dictionary, plate: Dictionary) -> Dictionary:
	if plate.has("level"): return {}
	if machine.id == "plater": return {"on": plate.on, "level": int(machine.level)} if recipe_of(plate.on) != "" else {}
	var on := after(machine.id, plate.on)
	return {"on": on} if on != plate.on else {}

# ---------------------------------------------------------------- the Plater's levels (#94)

static func plate_name(level: int) -> String: return str(balance().plates[level].name)

## Whether a Plater can go up a level: {ok, next (its plates entry)} or {ok, why}.
static func can_upgrade(state: Dictionary, mid: String, mastery: int, cash: int) -> Dictionary:
	if not state.machines.has(mid) or state.machines[mid].id != "plater": return _fail("No Plater here.")
	var level := int(state.machines[mid].level) + 1
	if level >= balance().plates.size(): return _fail("This is the best plate.")
	var next: Dictionary = balance().plates[level]
	if mastery < int(next.mastery): return _fail("Send out more dishes first.")
	if cash < int(next.price): return _fail("Not enough cash")
	return {"ok": true, "next": next}

## Everything paid for a machine, levels included: what selling it gives back.
static func worth_of(machine: Dictionary) -> int:
	var worth := machine_price(machine.id)
	for level in int(machine.get("level", 0)) + 1: worth += int(balance().plates[level].price)
	return worth

# ---------------------------------------------------------------- machines

static func machine_price(id: String) -> int: return int(balance().machines[id].price)

static func machine_name(id: String) -> String: return str(balance().machines[id].name)

## The ways round a machine can stand.
static func axes_of(id: String) -> Array: return AXES[int(balance().machines[id].size)]

## A Join's end sides ([] for any other machine).
static func ends_of(axis: String) -> Array: return ENDS.get(axis, [])

## Sides belt may use at a machine's own tile.
static func free_sides(axis: String) -> Array: return SIDES.filter(func(s): return not BODY.get(axis, []).has(s))

## The floor a station covers beside its work tile; the Press's last is the tile between its sides.
static func body_of(mid: String, axis: String) -> Array:
	var sides: Array = BODY.get(axis, [])
	var out := sides.map(func(s): return step(mid, s))
	if sides.size() == 2: out.append(step(out[0], sides[1]))
	return out

## The floor a machine covers: its own tile, then its two ends or its body.
static func block_of(mid: String, axis: String) -> Array:
	return [mid] + ends_of(axis).map(func(s): return step(mid, s)) + body_of(mid, axis)

## Whether a machine covers the tile `d` away from its own.
static func _covers(axis: String, d: Vector2i) -> bool:
	if d == Vector2i.ZERO: return true
	if maxi(absi(d.x), absi(d.y)) > 1: return false
	match axis:
		"o": return false
		"h": return d.y == 0
		"v": return d.x == 0
	var sides: Array = BODY[axis]
	if sides.size() == 1: return d == VEC[sides[0]]
	return d == VEC[sides[0]] or d == VEC[sides[1]] or d == VEC[sides[0]] + VEC[sides[1]]

## The own tile of the machine standing on a tile, or "".
static func machine_at(state: Dictionary, k: String) -> String:
	if state.machines.is_empty(): return ""
	var p := xy(k)
	for mid in state.machines:
		if _covers(state.machines[mid].axis, p - xy(mid)): return mid
	return ""

static func is_bin(state: Dictionary, k: String) -> bool:
	return state.machines.has(k) and state.machines[k].id == "bin"

## A Join's middle.
static func is_middle(state: Dictionary, k: String) -> bool:
	return state.machines.has(k) and state.machines[k].id == "join"

## A station's work tile.
static func is_station(state: Dictionary, k: String) -> bool:
	return state.machines.has(k) and not state.machines[k].id in ["join", "bin"]

static func is_end(state: Dictionary, k: String) -> bool:
	if state.machines.has(k): return false
	var mid := machine_at(state, k)
	return mid != "" and state.machines[mid].id == "join"

## Floor under a station's body, where no belt lies.
static func is_body(state: Dictionary, k: String) -> bool:
	return not state.machines.has(k) and machine_at(state, k) != "" and not is_end(state, k)

## Whether belt may run into tile `k` through its side `s`. A station keeps one open
## side for the way out.
static func _takes(state: Dictionary, k: String, s: String) -> bool:
	if is_middle(state, k) or is_body(state, k): return false
	if not is_station(state, k): return true
	var b: Dictionary = state.belts[k]
	var free := free_sides(state.machines[k].axis)
	return free.has(s) and (b.ins.has(s) or not b.outs.is_empty() or b.ins.size() < free.size() - 1)

static func _refusal(state: Dictionary, k: String) -> String:
	if is_middle(state, k): return "Belt runs into a Join at its ends."
	var name := machine_name(state.machines[machine_at(state, k)].id)
	if is_body(state, k): return "The %s is in the way." % name
	return "Leave the %s a side for its belt to go on." % name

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
	if mid == "" or state.machines[mid].id != "join": return b
	if mid == k: return {"ins": ENDS[state.machines[mid].axis], "outs": b.outs}
	return {"ins": b.ins, "outs": [side_to(k, mid)]}

static func _unlink(state: Dictionary, k: String, s: String) -> void:
	for pair in [[state.belts[k], s], [belt(state, step(k, s)), OPP[s]]]:
		if pair[0] == null: continue
		pair[0].ins = pair[0].ins.filter(func(x): return x != pair[1])
		pair[0].outs = pair[0].outs.filter(func(x): return x != pair[1])

## Stands a machine on its block: links that suit it stay, the rest are cut, and belt
## under a body is taken up. A station starts its work afresh.
static func _settle(state: Dictionary, mid: String, machine: Dictionary) -> void:
	for k in body_of(mid, machine.axis):
		if not state.belts.has(k): continue
		for s in links_of(state.belts[k]): _unlink(state, k, s)
		state.belts.erase(k)
		state.plates.erase(k)
	for s in ends_of(machine.axis):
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
		# A Join's middle only hands plates on; a station's belt keeps clear of its body.
		for s in links_of(middle):
			if (middle.ins.has(s) if machine.id == "join" else not free_sides(machine.axis).has(s)): _unlink(state, mid, s)
		for s in middle.outs.slice(1): _unlink(state, mid, s)
		if machine.id != "join": machine.work = null
	middle.turn = 0
	state.machines[mid] = machine

## Takes a machine off its block. Belt linked to anything stays; bare tiles clear.
static func _lift(state: Dictionary, mid: String) -> Dictionary:
	var machine: Dictionary = state.machines[mid]
	state.machines.erase(mid)
	for k in block_of(mid, machine.axis):
		if state.belts.has(k) and links_of(state.belts[k]).is_empty():
			state.belts.erase(k)
			state.plates.erase(k)
	return machine

## The way round that suits the belt already there best, among those that fit: it keeps
## the most links, then covers the least belt, then is `prefer`, then comes first; ""
## when none fits. `own` is the machine being moved.
static func best_axis(state: Dictionary, id: String, mid: String, prefer := "", own := "") -> String:
	var axes := axes_of(id).duplicate()
	if axes.has(prefer): axes.erase(prefer); axes.push_front(prefer)
	var best := ""
	var most := 0
	for axis in axes:
		if not fits(state, mid, axis, own): continue
		var score := _suits(state, mid, axis)
		if best == "" or score > most: most = score; best = axis
	return best

static func _suits(state: Dictionary, mid: String, axis: String) -> int:
	var own_belt: Variant = belt(state, mid)
	var score := 0
	if ENDS.has(axis):
		if own_belt != null and own_belt.outs.any(func(s): return WAYS[axis].has(s)): score += 1
		for s in ENDS[axis]:
			var end: Variant = belt(state, step(mid, s))
			if end != null and end.ins.any(func(i): return i != OPP[s]): score += 1
		return score
	var free := free_sides(axis)
	for s in links_of(own_belt):
		if free.has(s): score += 10
	for k in body_of(mid, axis):
		if state.belts.has(k): score -= 1
	return score

## Sets a new machine down with its own tile on `mid`; "" picks its best axis. A
## one-tile machine has only one.
static func place_machine(state: Dictionary, id: String, mid: String, axis := "") -> Dictionary:
	if not balance().machines.has(id): return _fail("Unknown machine.")
	if axes_of(id) == ["o"]: axis = "o"
	elif axis == "": axis = best_axis(state, id, mid)
	if not axes_of(id).has(axis) or not fits(state, mid, axis): return _fail("It needs clear floor.")
	var machine := {"id": id, "axis": axis, "work": null}
	if balance().machines[id].get("plates", false): machine.level = 0
	_settle(state, mid, machine)
	return {"ok": true, "mid": mid, "axis": axis}

## Moves a machine; its belt stays put. A Join takes the plate it is making with it, a
## station leaves the plate it was working on, unfinished, on the belt.
static func move_machine(state: Dictionary, from: String, to: String, axis := "") -> Dictionary:
	if not state.machines.has(from): return _fail("No machine here.")
	if axis == "": axis = state.machines[from].axis
	if not axes_of(state.machines[from].id).has(axis) or not fits(state, to, axis, from): return _fail("It needs clear floor.")
	if to != from or axis != state.machines[from].axis:
		var machine := _lift(state, from)
		machine.axis = axis
		_settle(state, to, machine)
	return {"ok": true, "mid": to, "axis": axis}

## Turns on the spot, to the next way round that fits. A Join against a wall steps along
## by a tile so it fits; a station stays on its work tile.
static func turn_machine(state: Dictionary, mid: String) -> Dictionary:
	if not state.machines.has(mid): return _fail("No machine here.")
	var axes := axes_of(state.machines[mid].id)
	if axes.size() == 1: return _fail("It is the same from every side.")
	var at := axes.find(state.machines[mid].axis)
	for i in range(1, axes.size()):
		var axis: String = axes[(at + i) % axes.size()]
		for k in [mid] + ends_of(axis).map(func(s): return step(mid, s)):
			if fits(state, k, axis, mid): return move_machine(state, mid, k, axis)
	return _fail("No room to turn here.")

## Takes a machine away; `worth` is what to refund.
static func sell_machine(state: Dictionary, mid: String) -> Dictionary:
	if not state.machines.has(mid): return _fail("No machine here.")
	var machine := _lift(state, mid)
	return {"ok": true, "id": machine.id, "worth": worth_of(machine)}

## Joins and stations: one belt leaves.
static func _one_out(state: Dictionary, k: String) -> bool: return is_middle(state, k) or is_station(state, k)

## Whether a machine's one belt may still leave by side `s`.
static func _can_leave(state: Dictionary, mid: String, s: String) -> bool:
	var axis: String = state.machines[mid].axis
	return (WAYS[axis] if WAYS.has(axis) else free_sides(axis)).has(s) and state.belts[mid].outs.is_empty()

static func _no_way(state: Dictionary, k: String) -> String:
	if is_middle(state, k): return "One belt leaves a Join, from its middle."
	return "One belt leaves the %s, from an open side." % machine_name(state.machines[k].id)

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
		if not _takes(state, m.tile, m.side): return _fail(_refusal(state, m.tile))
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
		if _one_out(state, from) and not _can_leave(state, from, m.side): return _fail(_no_way(state, from))
		a.outs = _order(a.outs + [m.side])
		return {"ok": true, "laid": false}
	var s := side_to(from, to)
	if s == "": return _fail("Belt goes one tile at a time.")
	if not inside(xy(to)): return _fail("Belt stays on the kitchen floor.")
	if a.outs.has(s): return {"ok": true, "laid": false}
	if a.ins.has(s): return _fail("The belt already runs the other way here.")
	if _one_out(state, from) and not _can_leave(state, from, s): return _fail(_no_way(state, from))
	if not _takes(state, to, OPP[s]): return _fail(_refusal(state, to))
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
		var b: Variant = belt(state, m.tile)
		if b != null and links_of(b).has(m.side): return []
		if not _takes(state, m.tile, m.side): return []
		return [{"to": m.tile, "side": m.side, "kind": "joint" if b != null else "build"}]
	var b: Variant = belt(state, head)
	if b == null or is_end(state, head) or is_bin(state, head): return []
	var out: Array = []
	for s in SIDES:
		if b.ins.has(s) or b.outs.has(s): continue
		if _one_out(state, head) and not _can_leave(state, head, s): continue
		if to_wall(head, s):
			var c := connector_at(state, head, s)
			if not c.is_empty() and c.kind == "out": out.append({"to": int(c.id), "side": s, "kind": "outlet"})
			continue
		var n := step(head, s)
		if not _takes(state, n, OPP[s]): continue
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

## `caught`: the creatures caught so far; their ingredients are unlocked (#94).
static func set_inlet(state: Dictionary, id: int, item: Variant, caught: Array = []) -> Dictionary:
	var c := connector(state, id)
	if c.is_empty() or c.kind != "in": return _fail("Not an inlet.")
	if item != null and not inlet_items().has(item): return _fail("Unknown ingredient.")
	if item != null and not unlocked(item, caught): return _fail("Not unlocked yet.")
	c.item = item
	return {"ok": true}

## An outlet's connector id to its place among the plot's outlets, and back (-1: none).
static func outlet_index(state: Dictionary, id: int) -> int:
	return state.connectors.filter(func(c): return c.kind == "out").map(func(c): return int(c.id)).find(id)

## The outlets with a pipe serve; the others only clear their plates (#93).
static func set_piped(state: Dictionary, piped: Array) -> void:
	var i := 0
	for c in state.connectors:
		if c.kind != "out": continue
		c.mode = "serve" if i < piped.size() and piped[i] else "clear"
		i += 1

# ---------------------------------------------------------------- one tick

## Every plate moves one tile. A plate takes the first of its tile's ways out,
## starting from the tile's turn, that is free. Rounds: first only empty tiles
## and outlets are free, then tiles whose plate is leaving; a tile two plates
## want takes them in turn. Plates waiting on each other in a ring all move
## together (a packed loop still turns). Then inlets put plates on free mouths.
## Plates on a Join's ends stay for the Join, which works after the plates move, and a
## station at work holds its plate. Stations look last, so a plate straight off an inlet
## is held too.
## Returns this tick's events: {kind: "served"|"cleared", connector, tile, on, value, level}
## (`level`: the plate it is on, PAPER for none; also on "binned", and on a Plater's "worked" with `dish`, the recipe)
## {kind: "merged"|"worked", tile, on, ruined, value: 0} (`by` the station's id) and {kind: "binned", tile, from, on, value: 0}
## (`from` as a plate's: the tile it left, or "wall:<side>" straight off an inlet).
static func tick(state: Dictionary) -> Array:
	state.tick = int(state.tick) + 1
	var events: Array = []
	var plates: Dictionary = state.plates
	var moving := {}
	var claimed := {}
	var waiting := {}
	for k in plates:
		if not is_end(state, k) and not (is_station(state, k) and state.machines[k].work != null): waiting[k] = true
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
			events.append(_binned(e.tile, k, p))
			continue
		var t: Dictionary = state.belts[e.tile]
		if t.ins.size() > 1: t.take = (t.ins.find(OPP[e.side]) + 1) % t.ins.size()
		var moved := p.duplicate()
		moved.from = k
		next[e.tile] = moved
	state.plates = next
	_finish_stations(state, events)
	_work(state, events)
	# Inlets: one plate every feed_ticks ticks onto a free mouth the belt starts from.
	for c in state.connectors:
		if c.kind != "in" or c.item == null: continue
		c.feed = maxi(0, int(c.feed) - 1)
		var m := mouth_of(c)
		var b: Variant = belt(state, m.tile)
		if int(c.feed) > 0 or b == null or not b.ins.has(m.side) or state.plates.has(m.tile): continue
		if is_bin(state, m.tile): events.append(_binned(m.tile, "wall:" + m.side, {"on": [c.item]}))
		else: state.plates[m.tile] = {"id": int(state.next_plate), "on": [c.item], "from": "wall:" + m.side}
		state.next_plate = int(state.next_plate) + 1
		c.feed = int(balance().feed_ticks)
	_start_stations(state)
	return events

## Stations: finish the plate in hand. It moves on from the next tick.
static func _finish_stations(state: Dictionary, events: Array) -> void:
	for k in state.machines:
		var machine: Dictionary = state.machines[k]
		if not is_station(state, k) or machine.work == null: continue
		machine.work.left = int(machine.work.left) - 1
		if int(machine.work.left) > 0: continue
		var on: Array = machine.work.on
		var bad := ruined(on)
		var event := {"kind": "worked", "tile": k, "by": machine.id, "on": on, "ruined": bad, "value": 0}
		if state.plates.has(k): state.plates[k].on = on
		if machine.work.has("level"):
			event.level = int(machine.work.level)
			event.dish = recipe_of(on)
			machine.last = event.dish
			if state.plates.has(k): state.plates[k].level = event.level
		if bad: state.ruined = int(state.ruined) + 1
		machine.work = null
		events.append(event)

## Stations: take hold of the plate that is there, if there is something to do to it.
static func _start_stations(state: Dictionary) -> void:
	for k in state.machines:
		var machine: Dictionary = state.machines[k]
		if not is_station(state, k) or machine.work != null or not state.plates.has(k): continue
		var next := work_on(machine, state.plates[k])
		if next.is_empty(): continue
		machine.work = {"left": int(balance().work_ticks), "was": state.plates[k].on, "began": int(state.tick)}
		machine.work.merge(next)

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
			var ends := ends_of(machine.axis).map(func(s): return step(mid, s))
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

static func _binned(tile: String, from: String, plate: Dictionary) -> Dictionary:
	return {"kind": "binned", "tile": tile, "from": from, "on": plate.on, "value": 0, "level": int(plate.get("level", PAPER))}

static func _arrive(state: Dictionary, outlet: Dictionary, plate: Dictionary, from: String) -> Dictionary:
	var level := int(plate.get("level", PAPER))
	# A ruined plate never enters a pipe (#93).
	if outlet.mode == "serve" and not ruined(plate.on):
		state.served = int(state.served) + 1
		return {"kind": "served", "connector": int(outlet.id), "tile": from, "on": plate.on, "value": value_of(plate.on, level), "plate": int(plate.id), "level": level}
	state.cleared = int(state.cleared) + 1
	return {"kind": "cleared", "connector": int(outlet.id), "tile": from, "on": plate.on, "value": 0, "plate": int(plate.id), "level": level}

# ---------------------------------------------------------------- saves

## Whether a saved kitchen record is well formed.
static func valid(state: Variant) -> bool:
	if not state is Dictionary: return false
	for field in ["tick", "steps", "next_plate", "served", "cleared", "ruined"]:
		var v: Variant = state.get(field)
		if not (v is int or v is float) or float(v) < 0.0: return false
	if not state.get("connectors") is Array or not state.get("belts") is Dictionary or not state.get("plates") is Dictionary or not state.get("machines") is Dictionary: return false
	var i := 0
	for c in state.connectors:
		if not c is Dictionary or int(c.get("id", -1)) != i or not c.get("kind") in ["in", "out"] or not str(c.get("wall")) in SIDES: return false
		if c.kind == "in" and c.get("item") != null and not inlet_items().has(c.item): return false
		if c.kind == "out" and not c.get("mode") in ["serve", "clear"]: return false
		i += 1
	for k in state.belts:
		var b: Variant = state.belts[k]
		if not k is String or not inside(xy(k)) or not b is Dictionary or not b.get("ins") is Array or not b.get("outs") is Array: return false
	for k in state.plates:
		var p: Variant = state.plates[k]
		if not state.belts.has(k) or not p is Dictionary or not _valid_set(p.get("on")) or not _valid_level(p, p.on): return false
	return _valid_machines(state)

static func _valid_set(on: Variant) -> bool:
	return on is Array and not on.is_empty() and on.all(_valid_token)

## A plate's level, if it has one: a plate there is, under a finished dish.
static func _valid_level(record: Dictionary, on: Array) -> bool:
	return not record.has("level") or (is_level(record.level) and recipe_of(on) != "")

static func is_level(value: Variant) -> bool:
	return (value is int or value is float) and float(value) == floorf(float(value)) and value >= 0 and value < balance().plates.size()

static func _valid_token(token: Variant) -> bool:
	if not token is String or not balance().ingredients.has(item_of(token)): return false
	return procs_of(token).all(func(p): return balance().processes.has(p)) and _token(item_of(token), procs_of(token)) == token

## Known machines on belt, bodies on bare floor, inside the room, no two on one tile,
## their work whole.
static func _valid_machines(state: Dictionary) -> bool:
	var taken := {}
	for mid in state.machines:
		var machine: Variant = state.machines[mid]
		if not mid is String or not machine is Dictionary or not balance().machines.has(machine.get("id")) or not axes_of(machine.id).has(machine.get("axis")): return false
		if (machine.id == "plater") != machine.has("level") or (machine.has("level") and not is_level(machine.level)): return false
		if machine.has("last") and not balance().recipes.has(machine.last): return false
		var body := body_of(mid, machine.axis)
		for k in block_of(mid, machine.axis):
			if taken.has(k) or not inside(xy(k)) or state.belts.has(k) == body.has(k): return false
			taken[k] = true
		var work: Variant = machine.get("work")
		if work == null: continue
		if not work is Dictionary or machine.id == "bin": return false
		if machine.id != "join" and not state.plates.has(mid): return false
		for part in (["a", "b", "on"] if machine.id == "join" else ["was", "on"]):
			if not _valid_set(work.get(part)): return false
		if (machine.id == "plater") != work.has("level") or not _valid_level(work, work.on): return false
		for part in ["left", "began"]:
			if not (work.get(part) is int or work.get(part) is float): return false
	return true

## JSON numbers come back as floats: counters and indices back to ints.
static func normalize(state: Dictionary) -> void:
	for field in ["tick", "steps", "next_plate", "served", "cleared", "ruined"]: state[field] = int(state[field])
	for c in state.connectors:
		c.id = int(c.id); c.at = int(c.at); c.feed = int(c.feed)
	for b in state.belts.values():
		b.turn = int(b.turn); b.take = int(b.take)
	for p in state.plates.values():
		p.id = int(p.id)
		if p.has("made"): p.made = int(p.made)
		if p.has("level"): p.level = int(p.level)
	for machine in state.machines.values():
		if machine.has("level"): machine.level = int(machine.level)
		if machine.work == null: continue
		if machine.work.has("level"): machine.work.level = int(machine.work.level)
		machine.work.left = int(machine.work.left)
		machine.work.began = int(machine.work.began)
