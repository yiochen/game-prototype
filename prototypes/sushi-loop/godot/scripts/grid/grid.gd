extends RefCounted
## Room grid (#86): the pier of plots, opened, cleared, built on, demolished
## and linked by pipes, and the shore Workshop's unlock (#97). Owns the `grid` slice;
## cash is the session's `coins`.
## Ported from design/room-grid-preview/engine.js. No drawing and no ticking:
## the whole-restaurant simulation (#87) records each dish the first time a kitchen makes it.
## Balance lives in content/grid.json; design in docs/room-grid-design.md.
##
## Plots are keyed "c,r". A plot never opened has no entry, but its inlet and
## outlet counts are always known from content (shape()) and never saved.
## A plot entry is one of:
##   {"state": "trash", "pieces": [{"id", "price"}], "becomes": ""}
##   {"state": "empty"}
##   {"state": "room", "kind": "guest" | "kitchen", "name", "spent",
##    "outs": [{"to": "" | plot key, "inlet": -1 | the inlet of that room it runs to}], "paid": [plot keys]}
## The dock is not a plot (#97): the Workshop stands on the shore under the rightmost column
## with the submarine beside it. `workshop` is "locked" until the one unlock, then "open";
## the submarine surfaces with it.
## Every check runs before anything changes, so a refused command writes nothing.
const PATH := "res://content/grid.json"
const KINDS := ["guest", "kitchen"]
const WORKSHOP := ["locked", "open"]
const COMMANDS := ["grid_open", "grid_clear", "grid_build", "grid_demolish", "grid_link", "grid_unlock_workshop", "grid_cheat_make"]
## grid_cheat_make is a cheat (the floating menu offers it under --cheats only): a stand-in until #87 kitchens make dishes.
const CHEAT_DISHES := ["nigiri", "seared", "maki", "roe", "tekka", "ika", "unagi"]
static var _definition: Dictionary = {}

static func definition() -> Dictionary:
	if _definition.is_empty(): _definition = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _definition

# ---------------------------------------------------------------- geometry

static func key(c: int, r: int) -> String:
	return "%d,%d" % [c, r]

static func cell(plot_key: String) -> Vector2i:
	var parts := plot_key.split(",")
	return Vector2i(int(parts[0]), int(parts[1])) if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int() else Vector2i(-1, -1)

static func columns() -> int: return int(definition().columns)
static func rows() -> int: return int(definition().rows)
static func shore() -> int: return rows() - 1

static func in_grid(c: int, r: int) -> bool:
	return c >= 0 and r >= 0 and c < columns() and r < rows()

## The authored inlet and outlet counts of a plot, whatever it becomes.
static func shape(c: int, r: int) -> Dictionary:
	var counts: Array = definition().plots[r][c]
	return {"in": int(counts[0]), "out": int(counts[1])}

static func distance(a: String, b: String) -> int:
	var p := cell(a)
	var q := cell(b)
	return absi(p.x - q.x) + absi(p.y - q.y)

static func pipe_cost(a: String, b: String) -> int:
	return int(definition().pipe_per_plot) * distance(a, b)

# ---------------------------------------------------------------- state

static func initial(salt: int) -> Dictionary:
	var start: Dictionary = definition().start
	var grid := {"salt": salt, "opened": 0, "next_piece": 1, "names": {"guest": 0, "kitchen": 0}, "plots": {}, "made": {}, "workshop": "locked"}
	var guest := Vector2i(int(start.guest[0]), int(start.guest[1]))
	grid.plots[key(guest.x, guest.y)] = _room(grid, "guest", guest.x, guest.y, int(definition().build.guest.price))
	return grid

static func _piece(grid: Dictionary, price: int) -> Dictionary:
	var piece := {"id": "trash-%d" % int(grid.next_piece), "price": price}
	grid.next_piece = int(grid.next_piece) + 1
	return piece

static func _room(grid: Dictionary, kind: String, c: int, r: int, spent: int) -> Dictionary:
	var room := {"state": "room", "kind": kind, "spent": spent, "outs": [], "paid": []}
	grid.names[kind] = int(grid.names[kind]) + 1
	room.name = "%s %d" % [definition().build[kind].name, int(grid.names[kind])]
	for i in shape(c, r).out: room.outs.append(_no_pipe())
	return room

static func _no_pipe() -> Dictionary: return {"to": "", "inlet": -1}

static func plot(grid: Dictionary, c: int, r: int) -> Dictionary:
	return grid.plots.get(key(c, r), {})

static func is_room(grid: Dictionary, plot_key: String, kind := "") -> bool:
	var p: Dictionary = grid.plots.get(plot_key, {})
	return p.get("state") == "room" and (kind == "" or p.get("kind") == kind)

static func _neighbours(c: int, r: int) -> Array:
	return [Vector2i(c + 1, r), Vector2i(c - 1, r), Vector2i(c, r + 1), Vector2i(c, r - 1)]

# ---------------------------------------------------------------- variety

## Kinds of dish ever made. A dish counts from the first time a kitchen's last station
## (the Plater) finishes it, and keeps counting forever: demolishing or re-piping never
## lowers variety (user, 2026-11-29). Market plates are never recorded.
static func variety_now(grid: Dictionary) -> int:
	var count := 0
	for dish in grid.made:
		if grid.made[dish]: count += 1
	return count

static func variety_needed(grid: Dictionary) -> int:
	var table: Array = definition().variety
	return int(table[mini(int(grid.opened), table.size() - 1)])

## Called by the simulation (#87) when a Plater finishes a dish. Returns whether it is new.
static func record_made(grid: Dictionary, dish: String) -> bool:
	if grid.made.get(dish, false): return false
	grid.made[dish] = true
	return true

# ---------------------------------------------------------------- opening

## The nth plot opened costs open_prices[n], then the last price grows past the end of the list.
static func open_price(grid: Dictionary) -> int:
	var prices: Array = definition().open_prices
	var n := int(grid.opened)
	if n < prices.size(): return int(prices[n])
	return roundi(float(prices[-1]) * pow(float(definition().open_growth_past_list), n - prices.size() + 1))

static func can_open(state: Dictionary, c: int, r: int) -> Dictionary:
	var grid: Dictionary = state.grid
	if not in_grid(c, r): return _no("off_grid")
	if not plot(grid, c, r).is_empty(): return _no("already_open")
	var beside := false
	for n in _neighbours(c, r):
		if in_grid(n.x, n.y) and not plot(grid, n.x, n.y).is_empty(): beside = true
	if not beside: return _no("not_beside_open")
	var need := variety_needed(grid)
	if variety_now(grid) < need: return _no("needs_variety", {"needed": need, "now": variety_now(grid)})
	if int(state.coins) < open_price(grid): return _no("cash", {"cost": open_price(grid)})
	return {"ok": true, "cost": open_price(grid)}

static func open(state: Dictionary, c: int, r: int) -> Dictionary:
	var can := can_open(state, c, r)
	if not can.ok: return can
	var grid: Dictionary = state.grid
	var trash: Dictionary = definition().trash
	var grow := 1.0 + float(trash.grow) * int(grid.opened)
	var generator := RandomNumberGenerator.new()
	generator.seed = hash([int(grid.salt), int(grid.opened), "trash"])
	state.coins = int(state.coins) - int(can.cost)
	grid.opened = int(grid.opened) + 1
	var pieces := []
	for i in generator.randi_range(int(trash.min), int(trash.max)):
		var raw := generator.randf_range(float(trash.price[0]), float(trash.price[1])) * grow
		pieces.append(_piece(grid, roundi(raw / float(trash.round_to)) * int(trash.round_to)))
	grid.plots[key(c, r)] = {"state": "trash", "pieces": pieces, "becomes": ""}
	return {"ok": true, "changed": true, "cost": can.cost, "pieces": pieces.size()}

## One piece of trash at a time. The last reveals bare floor.
static func clear(state: Dictionary, c: int, r: int) -> Dictionary:
	var grid: Dictionary = state.grid
	var p := plot(grid, c, r)
	if p.get("state") != "trash": return _no("nothing_to_clear")
	var piece: Dictionary = p.pieces[0]
	if int(state.coins) < int(piece.price): return _no("cash", {"cost": int(piece.price)})
	state.coins = int(state.coins) - int(piece.price)
	p.pieces.pop_front()
	if not p.pieces.is_empty(): return {"ok": true, "changed": true, "left": p.pieces.size()}
	grid.plots[key(c, r)] = {"state": "empty"}
	return {"ok": true, "changed": true, "left": 0}

# ---------------------------------------------------------------- building

static func can_build(state: Dictionary, c: int, r: int, kind: String) -> Dictionary:
	if not definition().build.has(kind): return _no("not_buildable")
	if plot(state.grid, c, r).get("state") != "empty": return _no("not_empty")
	var price := int(definition().build[kind].price)
	if int(state.coins) < price: return _no("cash", {"cost": price})
	return {"ok": true, "cost": price}

static func build(state: Dictionary, c: int, r: int, kind: String) -> Dictionary:
	var can := can_build(state, c, r, kind)
	if not can.ok: return can
	state.coins = int(state.coins) - int(can.cost)
	state.grid.plots[key(c, r)] = _room(state.grid, kind, c, r, int(can.cost))
	return {"ok": true, "changed": true, "cost": can.cost}

static func refund(room: Dictionary) -> int:
	return roundi(float(room.spent) * float(definition().demolish_refund))

## Half of everything spent on the room back; bare floor with no trash; its pipes, both ways, gone.
static func demolish(state: Dictionary, c: int, r: int) -> Dictionary:
	var grid: Dictionary = state.grid
	var k := key(c, r)
	var p := plot(grid, c, r)
	if p.get("state") != "room": return _no("nothing_to_demolish")
	var coins := refund(p)
	for other in grid.plots.values():
		for out in other.get("outs", []):
			if out.to == k: out.merge(_no_pipe(), true)
	state.coins = int(state.coins) + coins
	grid.plots[k] = {"state": "empty"}
	return {"ok": true, "changed": true, "refund": coins}

# ---------------------------------------------------------------- pipes

## [from key, outlet index, inlet index] of every pipe into `to`, by inlet.
static func inbound(grid: Dictionary, to: String) -> Array:
	var result := []
	for from in grid.plots:
		var outs: Array = grid.plots[from].get("outs", [])
		for i in outs.size():
			if outs[i].to == to: result.append([from, i, int(outs[i].inlet)])
	result.sort_custom(func(a, b): return a[2] < b[2])
	return result

static func free_inlets(grid: Dictionary, to: String) -> int:
	var c := cell(to)
	return shape(c.x, c.y).in - inbound(grid, to).size()

## Paid once: relinking an outlet to a room this one has piped to before is free.
static func link_cost(grid: Dictionary, from: String, to: String) -> int:
	if to == "" or to in grid.plots[from].paid: return 0
	return pipe_cost(from, to)

static func can_link(state: Dictionary, from: String, outlet: int, to: String) -> Dictionary:
	var grid: Dictionary = state.grid
	var p: Dictionary = grid.plots.get(from, {})
	var outs: Array = p.get("outs", [])
	if outlet < 0 or outlet >= outs.size(): return _no("no_outlet")
	if to == "": return {"ok": true, "cost": 0}
	if to == from: return _no("self_link")
	if not is_room(grid, to, "guest"): return _no("not_guest_room")
	if outs[outlet].to != to and free_inlets(grid, to) <= 0: return _no("no_free_inlet", {"room": grid.plots[to].name})
	var cost := link_cost(grid, from, to)
	if int(state.coins) < cost: return _no("cash", {"cost": cost})
	return {"ok": true, "cost": cost}

## `to` is a guest room's key, or "" to take the pipe out.
static func link(state: Dictionary, c: int, r: int, outlet: int, to: String) -> Dictionary:
	var from := key(c, r)
	var can := can_link(state, from, outlet, to)
	if not can.ok: return can
	var p: Dictionary = state.grid.plots[from]
	var changed: bool = p.outs[outlet].to != to
	state.coins = int(state.coins) - int(can.cost)
	if int(can.cost) > 0:
		p.paid.append(to)
		p.spent = int(p.spent) + int(can.cost)
	if changed:
		# A new pipe takes the room's lowest free inlet and keeps it.
		var used := inbound(state.grid, to).map(func(pipe): return pipe[2]) if to != "" else []
		var inlet := -1
		if to != "":
			inlet = 0
			while used.has(inlet): inlet += 1
		p.outs[outlet].merge({"to": to, "inlet": inlet}, true)
	return {"ok": true, "changed": changed, "cost": can.cost}

# ---------------------------------------------------------------- the shore Workshop

static func workshop_open(grid: Dictionary) -> bool:
	return grid.get("workshop") == "open"

static func unlock_price() -> int:
	return int(definition().workshop.unlock_price)

## One unlock lights the Workshop and raises the submarine (#97). Paid in cash, once.
static func unlock_workshop(state: Dictionary) -> Dictionary:
	if workshop_open(state.grid): return _no("already_open")
	if int(state.coins) < unlock_price(): return _no("cash", {"cost": unlock_price()})
	state.coins = int(state.coins) - unlock_price()
	state.grid.workshop = "open"
	return {"ok": true, "changed": true, "cost": unlock_price()}

# ---------------------------------------------------------------- boundary

static func command(state: Dictionary, request: Dictionary) -> Dictionary:
	var c := int(request.get("c", -1))
	var r := int(request.get("r", -1))
	match str(request.get("type", "")):
		"grid_open": return open(state, c, r)
		"grid_clear": return clear(state, c, r)
		"grid_build": return build(state, c, r, str(request.get("kind", "")))
		"grid_demolish": return demolish(state, c, r)
		"grid_link": return link(state, c, r, int(request.get("outlet", -1)), str(request.get("to", "")))
		"grid_unlock_workshop": return unlock_workshop(state)
		"grid_cheat_make":
			var dish := str(request.get("dish", ""))
			if dish == "": return _no("no_dish")
			return {"ok": true, "changed": record_made(state.grid, dish)}
	return _no("unknown_command")

## Every plot with its shape, state and what may be done with it now, for the grid screen.
static func snapshot(state: Dictionary) -> Dictionary:
	var grid: Dictionary = state.grid
	var plots := []
	for r in rows():
		for c in columns():
			var k := key(c, r)
			var entry: Dictionary = grid.plots.get(k, {"state": "locked"}).duplicate(true)
			entry.merge({"key": k, "c": c, "r": r, "shape": shape(c, r)}, true)
			match entry.state:
				"locked": entry.open = can_open(state, c, r)
				"trash": entry.next_price = int(entry.pieces[0].price)
				"empty": entry.build = {"guest": can_build(state, c, r, "guest"), "kitchen": can_build(state, c, r, "kitchen")}
				"room":
					entry.refund = refund(entry)
					entry.inbound = inbound(grid, k)
			plots.append(entry)
	return {"columns": columns(), "rows": rows(), "plots": plots, "opened": int(grid.opened), "open_price": open_price(grid),
		"variety_now": variety_now(grid), "variety_needed": variety_needed(grid), "made": grid.made.duplicate(),
		"workshop": str(grid.workshop), "unlock_price": unlock_price()}

# ---------------------------------------------------------------- saving

static func valid(state: Dictionary) -> bool:
	var grid: Variant = state.get("grid")
	if not grid is Dictionary: return false
	if not (grid.get("salt") is int or (grid.get("salt") is float and grid.salt == floorf(grid.salt))): return false
	for field in ["opened", "next_piece"]:
		if not _whole(grid.get(field)): return false
	if not grid.get("names") is Dictionary or not grid.get("plots") is Dictionary or not grid.get("made") is Dictionary: return false
	for kind in ["guest", "kitchen"]:
		if not _whole(grid.names.get(kind)): return false
	for dish in grid.made:
		if not dish is String or dish == "" or not grid.made[dish] is bool: return false
	if not grid.get("workshop") in WORKSHOP: return false
	for k in grid.plots:
		var c := cell(str(k))
		if not in_grid(c.x, c.y) or str(k) != key(c.x, c.y): return false
		var p: Variant = grid.plots[k]
		if not p is Dictionary: return false
		match p.get("state"):
			"empty": pass
			"trash":
				if not p.get("pieces") is Array or p.pieces.is_empty() or p.get("becomes") != "": return false
				for piece in p.pieces:
					if not piece is Dictionary or not piece.get("id") is String or not _whole(piece.get("price")): return false
			"room":
				if not p.get("kind") in KINDS or not p.get("name") is String or not _whole(p.get("spent")): return false
				if not p.get("outs") is Array or not p.get("paid") is Array: return false
				if p.outs.size() != shape(c.x, c.y).out: return false
				for out in p.outs:
					if not out is Dictionary or not out.get("to") is String or not (out.get("inlet") is int or out.get("inlet") is float): return false
			_: return false
	# Pipes run from a room's outlet into a guest room, one to an inlet.
	var used := {}
	for k in grid.plots:
		for out in grid.plots[k].get("outs", []):
			if out.to == "":
				if int(out.inlet) != -1: return false
				continue
			if out.to == k or not is_room(grid, out.to, "guest"): return false
			var end := "%s:%d" % [out.to, int(out.inlet)]
			var at := cell(out.to)
			if used.has(end) or int(out.inlet) < 0 or int(out.inlet) >= shape(at.x, at.y).in: return false
			used[end] = true
	return true

## JSON reads whole numbers back as floats.
static func normalize(state: Dictionary) -> void:
	var grid: Dictionary = state.grid
	for field in ["salt", "opened", "next_piece"]: grid[field] = int(grid[field])
	for kind in grid.names: grid.names[kind] = int(grid.names[kind])
	for p in grid.plots.values():
		if p.has("spent"): p.spent = int(p.spent)
		for out in p.get("outs", []): out.inlet = int(out.inlet)
		for piece in p.get("pieces", []): piece.price = int(piece.price)

static func _whole(value: Variant) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floorf(value))) and value >= 0

static func _no(reason: String, extra := {}) -> Dictionary:
	var result := {"ok": false, "reason": reason}
	result.merge(extra, true)
	return result
