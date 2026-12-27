extends SceneTree
## Kitchen rules (#100), headless: the port of tests/kitchen-100.test.js plus the
## session's kitchens (built from the plot, ticking, serving, saving).
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	layouts_valid()
	single_line_serves()
	drawn_only_from_a_head()
	plates_follow_the_belt()
	loose_end_stacks()
	junction_takes_turns()
	junction_prefers_free()
	nothing_sorts()
	merge_takes_turns()
	loop_turns()
	erase_removes_links()
	inlets_and_outlets()
	ghosts()
	feeder_after_remove()
	session_kitchens()
	starter_room_joints()
	print("kitchen_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func K(x: int, y: int) -> String: return Kitchen.key(x, y)

func conn(s: Dictionary, text: String) -> int:
	for c in s.connectors:
		if "%s%d%s" % [c.wall, c.at, c.kind] == text: return int(c.id)
	return -1

## A stroke: a head (an inlet id or a tile), then tiles, optionally ending in an outlet id.
func stroke(s: Dictionary, points: Array) -> void:
	for i in range(1, points.size()):
		var r := Kitchen.draw(s, points[i - 1], points[i])
		check(r.ok, "draw %s -> %s: %s" % [points[i - 1], points[i], r.get("why", "")])

func ticks(s: Dictionary, n: int) -> Array:
	var events: Array = []
	for i in n: events.append_array(Kitchen.tick(s))
	return events

func plate_tiles(s: Dictionary) -> Array:
	var keys: Array = s.plates.keys()
	keys.sort()
	return keys

func sorted(list: Array) -> Array:
	var copy := list.duplicate()
	copy.sort()
	return copy

func layouts_valid() -> void:
	for name in Kitchen.balance().layouts:
		check(Kitchen.layout_errors(Kitchen.parse_connectors(Kitchen.balance().layouts[name])).is_empty(), "layout %s is valid" % name)
	# Every plot shape on the grid has a layout.
	for row in Grid.definition().plots:
		for counts in row:
			check(Kitchen.layout_for(int(counts[0]), int(counts[1])) != "", "a layout for %d/%d" % [counts[0], counts[1]])
	check("straight across" in " ".join(Kitchen.layout_errors(Kitchen.parse_connectors("W3in,E3out"))), "across is refused")
	check("shares its floor tile" in " ".join(Kitchen.layout_errors(Kitchen.parse_connectors("W0in,N0out"))), "a shared mouth is refused")

func single_line_serves() -> void:
	var s := Kitchen.create("W1in,S3out", {0: "salmon"})
	stroke(s, [conn(s, "W1in"), K(0, 1), K(1, 1), K(2, 1), K(3, 1), K(3, 2), K(3, 3), K(3, 4), K(3, 5), K(3, 6), conn(s, "S3out")])
	check(Kitchen.loose_ends(s).is_empty(), "no loose ends")
	var events := ticks(s, 40)
	check(int(s.served) >= 10, "served %d" % s.served)
	var value := 0
	for e in events: value += int(e.value)
	check(value == int(s.served) * 6, "each salmon is worth 6")

func drawn_only_from_a_head() -> void:
	var s := Kitchen.create("W1in,S3out")
	check(not Kitchen.draw(s, K(3, 3), K(3, 4)).ok, "not from bare floor")
	check(not Kitchen.draw(s, conn(s, "S3out"), K(3, 6)).ok, "not out of an outlet")
	check(not Kitchen.draw(s, conn(s, "W1in"), K(1, 1)).ok, "an inlet sends into its own mouth")
	stroke(s, [conn(s, "W1in"), K(0, 1), K(1, 1)])
	check(Kitchen.draw(s, K(1, 1), K(1, 2)).ok, "on from belt already laid")
	check(not Kitchen.draw(s, K(1, 2), K(1, 1)).ok, "not back against the flow")
	check(not Kitchen.draw(s, K(1, 2), conn(s, "W1in")).ok, "not into an inlet")

func plates_follow_the_belt() -> void:
	var s := Kitchen.create("E3in,W5out", {0: "tuna"})
	stroke(s, [conn(s, "E3in"), K(6, 3), K(5, 3), K(4, 3), K(4, 4), K(4, 5), K(3, 5)])
	Kitchen.tick(s)
	check(plate_tiles(s) == [K(6, 3)], "first plate on the mouth")
	Kitchen.tick(s)
	check(plate_tiles(s) == [K(5, 3)], "one tile a tick")
	Kitchen.tick(s)
	check(plate_tiles(s) == sorted([K(4, 3), K(6, 3)]), "the next plate follows")
	check(s.plates[K(4, 3)].from == K(5, 3), "a plate remembers where it came from")

func loose_end_stacks() -> void:
	var s := Kitchen.create("W1in,S3out", {0: "rice"})
	stroke(s, [conn(s, "W1in"), K(0, 1), K(1, 1), K(2, 1), K(3, 1)])
	check(Kitchen.loose_ends(s) == [K(3, 1)], "the end is loose")
	ticks(s, 30)
	check(plate_tiles(s) == sorted([K(0, 1), K(1, 1), K(2, 1), K(3, 1)]), "plates stack up")
	check(int(s.served) + int(s.cleared) == 0, "nothing arrives")
	stroke(s, [K(3, 1), K(3, 2), K(3, 3), K(3, 4), K(3, 5), K(3, 6), conn(s, "S3out")])
	check(Kitchen.loose_ends(s).is_empty(), "extending into the outlet ties it off")
	ticks(s, 20)
	check(int(s.served) > 0, "and plates arrive")

func junction_takes_turns() -> void:
	var s := Kitchen.create("W3in,N1out,S1out", {0: "salmon"})
	stroke(s, [conn(s, "W3in"), K(0, 3), K(1, 3), K(1, 2), K(1, 1), K(1, 0), conn(s, "N1out")])
	stroke(s, [K(1, 3), K(1, 4), K(1, 5), K(1, 6), conn(s, "S1out")])
	check(Kitchen.is_junction(s, K(1, 3)), "a junction")
	var sent: Array = []
	for e in ticks(s, 60): sent.append(int(e.connector))
	var north := sent.count(conn(s, "N1out"))
	check(absi(north - (sent.size() - north)) <= 1, "north %d of %d" % [north, sent.size()])
	var alternating := true
	for i in range(1, sent.size()): alternating = alternating and sent[i] != sent[i - 1]
	check(alternating, "strictly alternating while both are free")

func junction_prefers_free() -> void:
	var s := Kitchen.create("W3in,N1out", {0: "egg"})
	stroke(s, [conn(s, "W3in"), K(0, 3), K(1, 3), K(1, 2), K(1, 1), K(1, 0), conn(s, "N1out")])
	stroke(s, [K(1, 3), K(1, 4), K(1, 5)])
	ticks(s, 40)
	check(s.plates.has(K(1, 4)) and s.plates.has(K(1, 5)), "the loose branch filled")
	var before := int(s.served)
	ticks(s, 20)
	check(int(s.served) - before >= 8, "the junction keeps feeding the free way: %d" % (int(s.served) - before))

func nothing_sorts() -> void:
	var s := Kitchen.create("W2in,W4in,N3out,S3out", {0: "salmon", 1: "tuna"})
	stroke(s, [conn(s, "W2in"), K(0, 2), K(1, 2), K(2, 2), K(3, 2), K(3, 3)])
	stroke(s, [conn(s, "W4in"), K(0, 4), K(1, 4), K(2, 4), K(3, 4), K(3, 3)])
	stroke(s, [K(3, 3), K(4, 3), K(4, 2), K(4, 1), K(3, 1), K(3, 0), conn(s, "N3out")])
	stroke(s, [K(3, 3), K(2, 3)])
	var got := {}
	for e in ticks(s, 80):
		if int(e.connector) == conn(s, "N3out"): got[e.on[0]] = true
	check(sorted(got.keys()) == ["salmon", "tuna"], "both ingredients reach the outlet: %s" % [got.keys()])

func merge_takes_turns() -> void:
	var s := Kitchen.create("W2in,W4in,S5out", {0: "salmon", 1: "tuna"})
	stroke(s, [conn(s, "W2in"), K(0, 2), K(1, 2), K(2, 2), K(2, 3)])
	stroke(s, [conn(s, "W4in"), K(0, 4), K(1, 4), K(2, 4), K(2, 3)])
	stroke(s, [K(2, 3), K(3, 3), K(4, 3), K(5, 3), K(5, 4), K(5, 5), K(5, 6), conn(s, "S5out")])
	ticks(s, 30)
	var served: Array = []
	for e in ticks(s, 40): served.append(e.on[0])
	var salmon := served.count("salmon")
	check(absi(salmon * 2 - served.size()) <= 2, "salmon %d of %d" % [salmon, served.size()])

func loop_turns() -> void:
	var s := Kitchen.create("W1in,S5out", {0: "rice"})
	var ring := [K(2, 2), K(3, 2), K(4, 2), K(4, 3), K(3, 3), K(2, 3)]
	stroke(s, [conn(s, "W1in"), K(0, 1), K(1, 1), K(2, 1), K(2, 2)])
	check(Kitchen.erase(s, K(2, 1)).ok, "erase")
	stroke(s, ring + [K(2, 2)])
	check(sorted(Kitchen.loop_at(s, K(3, 3))) == sorted(ring), "a closed loop")
	for i in ring.size(): s.plates[ring[i]] = {"id": 100 + i, "on": ["rice"], "from": ring[i]}
	var before := ring.map(func(k): return s.plates[k].id)
	Kitchen.tick(s)
	check(ring.map(func(k): return s.plates[k].id) == [before[5]] + before.slice(0, 5), "every plate moved one tile on")
	check(Kitchen.loop_at(s, K(0, 1)).is_empty(), "belt from an inlet is not a loop")

func erase_removes_links() -> void:
	var s := Kitchen.create("W1in,S3out", {0: "salmon"})
	stroke(s, [conn(s, "W1in"), K(0, 1), K(1, 1), K(2, 1)])
	check(Kitchen.erase(s, K(1, 1)).ok, "erase")
	check(s.belts[K(0, 1)].outs.is_empty() and s.belts[K(2, 1)].ins.is_empty(), "links to it go")
	check(sorted(Kitchen.loose_ends(s)) == [K(0, 1), K(2, 1)], "two loose ends")

func inlets_and_outlets() -> void:
	var s := Kitchen.create("W1in,W3out")
	stroke(s, [conn(s, "W1in"), K(0, 1), K(1, 1), K(1, 2), K(1, 3), K(0, 3), conn(s, "W3out")])
	ticks(s, 10)
	check(s.plates.is_empty(), "an empty inlet sends nothing")
	check(Kitchen.set_inlet(s, conn(s, "W1in"), "tuna").ok, "pick tuna")
	ticks(s, 10)
	check(int(s.served) > 0, "tuna served")
	Kitchen.set_piped(s, [false])
	check(Kitchen.connector(s, conn(s, "W3out")).mode == "clear", "with no pipe the outlet clears")
	var served := int(s.served)
	ticks(s, 10)
	check(int(s.served) == served and int(s.cleared) > 0, "cleared plates are not sent on")
	check(Kitchen.set_inlet(s, conn(s, "W1in"), null).ok, "pick nothing")
	ticks(s, 12)
	check(s.plates.is_empty(), "the line empties out")

func kinds(s: Dictionary, head: Variant) -> Dictionary:
	var out := {}
	for g in Kitchen.ghosts_of(s, head): out[g.side] = g.kind
	return out

func ghosts() -> void:
	var s := Kitchen.create("W1in,S3out")
	var inlet := conn(s, "W1in")
	check(Kitchen.ghosts_of(s, inlet) == [{"to": K(0, 1), "side": "W", "kind": "build"}], "an inlet lays its mouth tile")
	stroke(s, [inlet, K(0, 1), K(1, 1)])
	check(Kitchen.ghosts_of(s, inlet).is_empty(), "a connected inlet has no ghost")
	check(kinds(s, K(1, 1)) == {"N": "build", "E": "build", "S": "build"}, "never back the way plates came")
	stroke(s, [K(1, 1), K(1, 2), K(2, 2), K(2, 1)])
	check(kinds(s, K(2, 1)) == {"N": "build", "E": "build", "W": "joint"}, "belt beside is a joint")
	check(Kitchen.draw(s, K(2, 1), K(1, 1)).ok and Kitchen.is_junction(s, K(1, 1)), "a joint makes a merge")
	var t := Kitchen.create("W1in,S3out")
	stroke(t, [conn(t, "W1in"), K(0, 1), K(1, 1), K(1, 2), K(1, 3), K(1, 4), K(1, 5), K(1, 6), K(2, 6), K(3, 6), K(4, 6)])
	check(Kitchen.exits_of(t, K(3, 6)).map(func(e): return e.get("tile")) == [K(4, 6)], "belt passing the outlet goes on by")
	var outlet: Array = Kitchen.ghosts_of(t, K(3, 6)).filter(func(g): return g.kind == "outlet")
	check(outlet.size() == 1 and outlet[0].to == conn(t, "S3out"), "an outlet ghost")
	check(Kitchen.draw(t, K(3, 6), conn(t, "S3out")).ok and Kitchen.exits_of(t, K(3, 6)).size() == 2, "now it also runs into the outlet")
	var u := Kitchen.create("W1in,N0in,S3out")
	stroke(u, [conn(u, "N0in"), K(0, 0), K(0, 1), K(0, 2)])
	check(Kitchen.ghosts_of(u, conn(u, "W1in")) == [{"to": K(0, 1), "side": "W", "kind": "joint"}], "an inlet beside passing belt joins it")

func feeder_after_remove() -> void:
	var s := Kitchen.create("W1in,S3out")
	var inlet := conn(s, "W1in")
	stroke(s, [inlet, K(0, 1), K(1, 1)])
	check(Kitchen.feeder_of(s, K(1, 1)) == K(0, 1), "a tile is fed by the tile before")
	check(Kitchen.feeder_of(s, K(0, 1)) == inlet, "the mouth is fed by the inlet")
	check(Kitchen.erase(s, K(1, 1)).ok and Kitchen.ghosts_of(s, K(0, 1)).size() == 3, "the end is free to build again")

## The session builds a kitchen on a kitchen plot with the plot's connectors;
## kitchens tick on their own clock, send plates down their pipes and survive a save.
func session_kitchens() -> void:
	var session := Session.new_session(3, {})
	session._state.coins = 100000
	var plot := ""
	for r in Grid.rows():
		for c in Grid.columns():
			if plot == "" and Grid.shape(c, r) == {"in": 1, "out": 2}: plot = Grid.key(c, r)
	var at := Grid.cell(plot)
	session._state.grid.plots[plot] = {"state": "empty"}
	check(session.command({"type": "grid_build", "c": at.x, "r": at.y, "kind": "kitchen"}).ok, "build a kitchen")
	var view: Dictionary = session.snapshot().kitchens.get(plot, {})
	check(not view.is_empty() and view.connectors.size() == 3, "its connectors follow the plot: 1 in, 2 out")
	# W2in,E4out,S5out: a line from the west inlet to the south outlet.
	var line := [0, K(0, 2), K(1, 2), K(2, 2), K(3, 2), K(4, 2), K(5, 2), K(5, 3), K(5, 4), K(5, 5), K(5, 6), 2]
	for i in range(1, line.size()):
		var r := session.command({"type": "kitchen_draw", "kitchen": plot, "from": line[i - 1], "to": line[i]})
		check(r.get("ok", false), "draw in the session: %s" % r)
	check(not session.command({"type": "kitchen_draw", "kitchen": plot, "from": K(3, 3), "to": K(3, 4)}).ok, "a refused draw")
	check(session.command({"type": "kitchen_set_inlet", "kitchen": plot, "id": 0, "item": "salmon"}).ok, "pick salmon")
	check(session.command({"type": "grid_link", "c": at.x, "r": at.y, "outlet": 1, "to": "2,3"}).ok, "pipe it to the guest room")
	session._state.entrance_open = false
	var coins := int(session._state.coins)
	for i in 400: session.advance(0.05)
	var served := int(session.snapshot().kitchens[plot].served)
	check(served > 0, "the session's kitchen serves (%d)" % served)
	check(int(session._state.coins) == coins and int(session._state.pipes.mastery) == served, "a kitchen earns nothing itself; each dish raises mastery")
	var saved := session.save_data()
	var loaded := Session.new_session(9, {})
	check(loaded.restore(JSON.parse_string(JSON.stringify(saved))), "a kitchen survives a save")
	check(loaded.snapshot().kitchens.get(plot, {}).get("served") == served, "with its counters")
	check(loaded.command({"type": "kitchen_erase", "kitchen": plot, "tile": K(5, 6)}).ok, "erase after loading")
	check(loaded.command({"type": "grid_demolish", "c": at.x, "r": at.y}).ok and not loaded.snapshot().kitchens.has(plot), "demolishing drops the kitchen")

## The starter guest room's chutes meet the loop at real joints (#100).
func starter_room_joints() -> void:
	var session := Session.new_session(3, {})
	var joints: Array = []
	for o in session.snapshot().objects:
		if o.kind == "belt" and o.has("joint"): joints.append(o)
	check(joints.size() == 1, "the starter inlet joins the loop at one junction (%d, room belts 2026-12-24)" % joints.size())
	for o in joints: check(o.joint.ins.size() == 2 and o.joint.outs.size() == 1 and o.joint.ins.has("W"), "the joint takes the ring and the inlet's tile from the west: %s" % o.joint)
	# A stool at the joint's closed side opens its rail there and is served from it.
	session._state.coins = 100000
	for seat in session._objects().filter(func(o): return o.kind == "seat"): session.command({"type": "editor_remove", "id": seat.id})
	var placed := session.command({"type": "editor_place", "inventory_id": "stool-plain", "x": 1, "y": 4, "facing": "south"})
	check(bool(placed.get("ok", false)), "a stool fits over the joint: %s" % placed)
	var opened := []
	for o in session.snapshot().objects:
		if o.kind == "belt" and o.has("joint") and int(o.y) == 5: opened = o.open_rails
	check(opened == ["N"], "the joint opens its north rail for the stool: %s" % [opened])
	var eaten := 0
	for i in 2400:
		for e in session.advance(0.05):
			if e is Dictionary and str(e.get("type", "")) == "eating_started": eaten += 1
	check(eaten > 0, "the stool's guests eat plates taken off the joint (%d)" % eaten)
