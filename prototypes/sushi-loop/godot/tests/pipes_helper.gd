extends RefCounted
## Builds rooms, straight kitchen lines and pipes for the #93 tests.
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")

static func build(session: Session, key: String, kind: String) -> void:
	var at := Grid.cell(key)
	session._state.coins = int(session._state.coins) + 10000
	session._state.grid.plots[key] = {"state": "empty"}
	session.command({"type": "grid_build", "c": at.x, "r": at.y, "kind": kind})

static func link(session: Session, from: String, outlet: int, to: String) -> Dictionary:
	var at := Grid.cell(from)
	return session.command({"type": "grid_link", "c": at.x, "r": at.y, "outlet": outlet, "to": to})

## Belt from connector `inlet` to connector `outlet` over free floor, by the shortest way.
static func line(session: Session, key: String, inlet: int, outlet: int, item: String) -> bool:
	var kitchen: Dictionary = session._state.kitchens[key]
	var goal: String = Kitchen.mouth_of(Kitchen.connector(kitchen, outlet)).tile
	var first: String = Kitchen.mouth_of(Kitchen.connector(kitchen, inlet)).tile
	var came := {first: ""}
	var queue := [first]
	while not queue.is_empty() and not came.has(goal):
		var k: String = queue.pop_front()
		for s in Kitchen.SIDES:
			var n := Kitchen.step(k, s)
			if came.has(n) or not Kitchen.inside(Kitchen.xy(n)) or kitchen.belts.has(n): continue
			came[n] = k
			queue.append(n)
	if not came.has(goal): return false
	var points: Array = [outlet]
	var k := goal
	while k != "":
		points.push_front(k)
		k = came[k]
	points.push_front(inlet)
	for i in range(1, points.size()):
		if not session.command({"type": "kitchen_draw", "kitchen": key, "from": points[i - 1], "to": points[i]}).get("ok", false): return false
	return session.command({"type": "kitchen_set_inlet", "kitchen": key, "id": inlet, "item": item}).ok

## A guest room's loop runs out of outlet hatch W3 as well (every shape but 1/x has it).
static func open_outlet(session: Session, key: String) -> bool:
	var open := session.open_room()
	session.command({"type": "room_enter", "room": key})
	var id := -1
	for c in session.room_line().connectors:
		if c.kind == "out" and c.wall == "W" and int(c.at) == 3: id = int(c.id)
	session.command({"type": "editor_layer", "layer": "belt"})
	var ok: bool = session.command({"type": "editor_belt_draw", "from": "1,3", "to": "0,3"}).ok and session.command({"type": "editor_belt_draw", "from": "0,3", "to": id}).ok
	session.command({"type": "room_enter", "room": open})
	return ok
