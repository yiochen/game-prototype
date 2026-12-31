extends SceneTree
## Machines and plates (#101), headless: the port of tests/kitchen-101.test.js
## (merging, ruined plates, the footprint rule, moving, turning) plus the
## session's machine commands, cash and saves.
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
	plates_are_sets()
	joins_serve_nigiri()
	bad_mixes_are_ruined()
	waits_and_holds()
	blocked_middle_stops()
	footprints()
	belt_to_a_join()
	belt_stays_put()
	set_down_on_belt()
	turning()
	work_moves_along()
	drawn_links()
	session_machines()
	saves_are_checked()
	print("kitchen_join_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func K(x: int, y: int) -> String: return Kitchen.key(x, y)

func conn(s: Dictionary, text: String) -> int:
	for c in s.connectors:
		if "%s%d%s" % [c.wall, c.at, c.kind] == text: return int(c.id)
	return -1

func ok(r: Dictionary, what: String) -> Dictionary:
	check(r.ok, "%s: %s" % [what, r.get("why", "")])
	return r

func stroke(s: Dictionary, points: Array) -> void:
	for i in range(1, points.size()): ok(Kitchen.draw(s, points[i - 1], points[i]), "draw %s -> %s" % [points[i - 1], points[i]])

func ticks(s: Dictionary, n: int) -> Array:
	var events: Array = []
	for i in n: events.append_array(Kitchen.tick(s))
	return events

func of_kind(events: Array, kind: String) -> Array: return events.filter(func(e): return e.kind == kind)

func sorted(list: Array) -> Array:
	var copy := list.duplicate()
	copy.sort()
	return copy

## Two inlets into a level Join at 3,3, its middle running down to an outlet.
func line(a: Variant, b: Variant) -> Dictionary:
	var s := Kitchen.create("W3in,E3in,S3out", {0: a, 1: b})
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "place")
	stroke(s, [conn(s, "W3in"), K(0, 3), K(1, 3), K(2, 3)])
	stroke(s, [conn(s, "E3in"), K(6, 3), K(5, 3), K(4, 3)])
	stroke(s, [K(3, 3), K(3, 4), K(3, 5), K(3, 6), conn(s, "S3out")])
	return s

func plates_are_sets() -> void:
	check(Kitchen.plate_on(["salmon"], ["rice"]) == ["rice", "salmon"], "salmon then rice")
	check(Kitchen.plate_on(["rice"], ["salmon"]) == ["rice", "salmon"], "rice then salmon is the same plate")
	check(Kitchen.plate_on(["rice"], ["rice"]) == ["rice"], "a set holds one of each")
	for id in Kitchen.balance().recipes:
		check(Kitchen.recipe_of(Kitchen.balance().recipes[id].has) == id, "%s is found" % id)
	check(Kitchen.value_of(["salmon"]) == 1 and Kitchen.value_of(["rice", "tuna"]) == 4 and Kitchen.value_of(["rice", "tuna"], 0) == 16, "values")

func joins_serve_nigiri() -> void:
	for pair in [["salmon", "rice"], ["rice", "salmon"]]:
		var s := line(pair[0], pair[1])
		check(Kitchen.loose_ends(s).is_empty(), "no loose ends")
		var served := of_kind(ticks(s, 60), "served")
		check(served.size() >= 8, "served %d" % served.size())
		check(served.all(func(e): return e.on == ["rice", "salmon"] and e.value == 3), "all nigiri at the nigiri's value")
		check(int(s.ruined) == 0, "none ruined")

func bad_mixes_are_ruined() -> void:
	for pair in [["salmon", "tuna"], ["egg", "salmon"], ["egg", "tuna"]]:
		var s := line(pair[0], pair[1])
		var served := of_kind(ticks(s, 40), "cleared")
		check(int(s.ruined) > 0 and not served.is_empty(), "%s come out ruined" % [pair])
		check(served.all(func(e): return e.value == 0 and Kitchen.ruined(e.on)) and int(s.served) == 0, "and never enter a pipe (#93)")
	check(not Kitchen.ruined(["rice"]), "one ingredient is never ruined")
	check(Kitchen.ruined(Kitchen.plate_on(["rice", "salmon"], ["egg"])), "a third ingredient ruins a nigiri")
	check(Kitchen.ruined(Kitchen.plate_on(["rice", "salmon", "egg"], ["rice"])), "nothing un-ruins a plate")

func waits_and_holds() -> void:
	var s := line("salmon", null)
	ticks(s, 20)
	check(s.plates.has(K(2, 3)) and s.machines[K(3, 3)].work == null, "the salmon waits at its end")
	check(s.plates.has(K(1, 3)) and s.plates.has(K(0, 3)), "the belt behind backs up")
	Kitchen.set_inlet(s, conn(s, "E3in"), "rice")
	var waited := 0
	while s.machines[K(3, 3)].work == null and waited < 10:
		Kitchen.tick(s); waited += 1
	check(waited < 10 and not s.plates.has(K(2, 3)) and not s.plates.has(K(4, 3)), "both ends are taken together")
	for i in range(1, int(Kitchen.balance().work_ticks)):
		Kitchen.tick(s)
		check(not s.plates.has(K(3, 3)), "the Join holds its plate")
	check(of_kind(Kitchen.tick(s), "merged").size() == 1, "then hands it on")
	check(s.plates[K(3, 3)].on == ["rice", "salmon"], "merged")

func blocked_middle_stops() -> void:
	var s := line("salmon", "rice")
	ok(Kitchen.erase(s, K(3, 4)), "cut the way out")
	check(Kitchen.loose_ends(s) == [K(3, 3)], "the middle is a loose end")
	check(of_kind(ticks(s, 40), "merged").size() == 1, "one plate, then it stops")

func footprints() -> void:
	var s := Kitchen.create("W3in,S3out")
	check(not Kitchen.place_machine(s, "join", K(0, 2), "h").ok, "not through the wall")
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "place")
	check(not Kitchen.place_machine(s, "join", K(4, 4), "v").ok, "not over its east end")
	check(not Kitchen.place_machine(s, "join", K(6, 3), "h").ok, "not through the east wall")
	ok(Kitchen.place_machine(s, "join", K(3, 4), "h"), "touching is fine")
	check(not Kitchen.move_machine(s, K(3, 4), K(3, 3)).ok and s.machines.has(K(3, 4)), "not onto another")
	ok(Kitchen.move_machine(s, K(3, 4), K(4, 4)), "over its own old block")
	check(sorted(s.machines.keys()) == [K(3, 3), K(4, 4)], "both stand")

func ghosts(s: Dictionary, head: Variant) -> Array:
	return Kitchen.ghosts_of(s, head).map(func(g): return [g.to, g.kind])

func belt_to_a_join() -> void:
	var s := Kitchen.create("W3in,S3out")
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "place")
	stroke(s, [conn(s, "W3in"), K(0, 3), K(1, 3), K(1, 2), K(2, 2)])
	check(sorted(ghosts(s, K(2, 2))) == [[K(2, 1), "build"], [K(2, 3), "joint"], [K(3, 2), "build"]], "the end below is a joint")
	ok(Kitchen.draw(s, K(2, 2), K(3, 2)), "on past it")
	check(not Kitchen.draw(s, K(3, 2), K(3, 3)).ok, "not into the middle")
	check(not ghosts(s, K(3, 2)).any(func(g): return g[0] == K(3, 3)), "and no ghost there")
	check(not Kitchen.draw(s, K(2, 3), K(2, 4)).ok and ghosts(s, K(2, 3)).is_empty(), "not out of an end")
	check(ghosts(s, K(3, 3)) == [[K(3, 2), "joint"], [K(3, 4), "build"]], "out of the middle, either side")
	ok(Kitchen.draw(s, K(3, 3), K(3, 4)), "out of the middle")
	check(ghosts(s, K(3, 3)).is_empty() and not Kitchen.draw(s, K(3, 3), K(3, 2)).ok, "one way out")
	check(not Kitchen.erase(s, K(3, 3)).ok, "belt under a machine is not taken up")

func belt_stays_put() -> void:
	var s := line("salmon", "rice")
	ok(Kitchen.move_machine(s, K(3, 3), K(3, 1)), "move away")
	check([K(2, 3), K(3, 3), K(4, 3)].all(func(k): return s.belts.has(k)), "its belt stays")
	check(sorted(Kitchen.loose_ends(s)) == sorted([K(2, 3), K(4, 3), K(3, 1)]), "leaving loose ends: %s" % [Kitchen.loose_ends(s)])
	ok(Kitchen.move_machine(s, K(3, 1), K(3, 3)), "and back")
	check(Kitchen.loose_ends(s).is_empty(), "the line runs again")
	check(not s.belts.has(K(3, 1)), "bare floor clears")
	check(ok(Kitchen.sell_machine(s, K(3, 3)), "sell").id == "join" and s.machines.is_empty(), "sold")

func set_down_on_belt() -> void:
	var s := Kitchen.create("W3in,E1out")
	stroke(s, [conn(s, "W3in")] + range(7).map(func(x): return K(x, 3)))
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "on belt")
	check(s.belts[K(2, 3)].ins == ["W"] and s.belts[K(2, 3)].outs.is_empty(), "the way in stays")
	check(Kitchen.links_of(s.belts[K(3, 3)]).is_empty() and Kitchen.links_of(s.belts[K(4, 3)]).is_empty(), "the rest is cut")
	check(s.belts[K(5, 3)].ins.is_empty(), "on both sides")
	var t := Kitchen.create("N3in,S1out")
	stroke(t, [conn(t, "N3in"), K(3, 0), K(3, 1), K(3, 2)])
	check(Kitchen.best_axis(t, "join", K(3, 3)) == "v" and Kitchen.best_axis(t, "join", K(5, 3)) == "h", "a new one turns to suit the belt under it")

func turning() -> void:
	var s := Kitchen.create("W3in,S3out")
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "place")
	check(ok(Kitchen.turn_machine(s, K(3, 3)), "turn") == {"ok": true, "mid": K(3, 3), "axis": "v"}, "on the spot")
	ok(Kitchen.move_machine(s, K(3, 3), K(0, 3)), "to the wall")
	check(ok(Kitchen.turn_machine(s, K(0, 3)), "turn at the wall").mid == K(1, 3), "steps off the wall")
	ok(Kitchen.move_machine(s, K(1, 3), K(0, 1), "v"), "upright in the corner")
	ok(Kitchen.place_machine(s, "join", K(1, 1), "v"), "one beside it")
	check(not Kitchen.turn_machine(s, K(0, 1)).ok and s.machines[K(0, 1)].axis == "v", "no room to turn")

func work_moves_along() -> void:
	var s := line("salmon", "rice")
	while s.machines[K(3, 3)].work == null: Kitchen.tick(s)
	ok(Kitchen.move_machine(s, K(3, 3), K(3, 1)), "move at work")
	check(of_kind(ticks(s, int(Kitchen.balance().work_ticks)), "merged").size() == 1, "the plate at work moves with its Join")

func drawn_links() -> void:
	var s := line("salmon", "rice")
	check(Kitchen.belt_view(s, K(2, 3)) == {"ins": ["W"], "outs": ["E"]}, "an end runs to the middle")
	check(Kitchen.belt_view(s, K(3, 3)) == {"ins": ["W", "E"], "outs": ["S"]}, "the middle takes from both ends")
	check(s.belts[K(2, 3)].outs.is_empty() and s.belts[K(3, 3)].ins.is_empty(), "neither is stored")

func session_machines() -> void:
	var session := Session.new_session(3, {})
	session._state.coins = 1000
	var plot := ""
	for r in Grid.rows():
		for c in Grid.columns():
			if plot == "" and Grid.shape(c, r) == {"in": 2, "out": 1}: plot = Grid.key(c, r)
	check(plot != "", "a plot with 2 in, 1 out")
	var at := Grid.cell(plot)
	session._state.grid.plots[plot] = {"state": "empty"}
	check(session.command({"type": "grid_build", "c": at.x, "r": at.y, "kind": "kitchen"}).ok, "build a kitchen")
	session._state.coins = 1000
	check(session.command({"type": "grid_link", "c": at.x, "r": at.y, "outlet": 0, "to": "2,3"}).ok, "pipe it to the guest room")
	session._state.coins = 1000
	session._state.entrance_open = false
	var send := func(request: Dictionary): return session.command(request.merged({"kitchen": plot}))
	# W2in,N4in,S2out: salmon and rice into one Join, nigiri out of the south door.
	var placed: Dictionary = send.call({"type": "kitchen_machine_place", "machine": "join", "tile": K(3, 3)})
	check(placed.ok and placed.axis == "h" and int(session._state.coins) == 800, "a Join costs its price: %s" % placed)
	check(not send.call({"type": "kitchen_machine_place", "machine": "join", "tile": K(4, 3)}).ok and int(session._state.coins) == 800, "a refused one costs nothing")
	check(not send.call({"type": "kitchen_machine_place", "machine": "join", "tile": "9,9"}).ok, "off the floor")
	check(not send.call({"type": "kitchen_machine_place", "machine": "oven", "tile": K(1, 1)}).ok, "unknown machine")
	for points in [[0, K(0, 2), K(1, 2), K(2, 2), K(2, 3)], [1, K(4, 0), K(4, 1), K(4, 2), K(4, 3)], [K(3, 3), K(3, 4), K(3, 5), K(2, 5), K(2, 6), 2]]:
		for i in range(1, points.size()): check(send.call({"type": "kitchen_draw", "from": points[i - 1], "to": points[i]}).ok, "draw %s" % [points[i]])
	send.call({"type": "kitchen_set_inlet", "id": 0, "item": "salmon"})
	send.call({"type": "kitchen_set_inlet", "id": 1, "item": "rice"})
	for i in 600: session.advance(0.05)
	var kitchen: Dictionary = session.snapshot().kitchens[plot]
	check(int(kitchen.served) > 0 and int(session._state.pipes.mastery) == int(kitchen.served), "one Join, two inlets: %d nigiri" % int(kitchen.served))
	# Save in the middle of the work.
	while session._state.kitchens[plot].machines[K(3, 3)].work == null: session.advance(0.05)
	var loaded := Session.new_session(9, {})
	check(loaded.restore(JSON.parse_string(JSON.stringify(session.save_data()))), "machines survive a save")
	check(loaded.snapshot().kitchens[plot] == session.snapshot().kitchens[plot], "exactly, work and all")
	var served := int(kitchen.served)
	for i in 300: loaded.advance(0.05)
	check(int(loaded.snapshot().kitchens[plot].served) > served, "and the line goes on")
	# Move, turn, sell; another machine is the only thing in the way.
	check(send.call({"type": "kitchen_machine_move", "tile": K(3, 3), "to": K(3, 1)}).ok, "move")
	check(send.call({"type": "kitchen_machine_turn", "tile": K(3, 1)}).axis == "v", "turn")
	var coins := int(session._state.coins)
	check(send.call({"type": "kitchen_machine_sell", "tile": K(3, 1)}).refund == 200 and int(session._state.coins) == coins + 200, "sell refunds in full")
	session._state.coins = 199
	check(send.call({"type": "kitchen_machine_place", "machine": "join", "tile": K(5, 5)}).reason == "no_cash", "short of cash")
	session._state.coins = 200
	check(send.call({"type": "kitchen_machine_place", "machine": "join", "tile": K(5, 5)}).ok and int(session._state.coins) == 0, "exactly enough")
	var refund := Grid.refund(session._state.grid.plots[plot])
	check(session.command({"type": "grid_demolish", "c": at.x, "r": at.y}).ok and int(session._state.coins) == refund + 200, "demolishing sells its machines for their price")

func saves_are_checked() -> void:
	var good := line("salmon", "rice")
	ticks(good, 7)
	check(Kitchen.valid(good), "a good record")
	var broken := {
		"a machine with no belt under it": func(s): s.belts.erase(K(2, 3)); s.plates.erase(K(2, 3)),
		"an unknown machine": func(s): s.machines[K(3, 3)].id = "oven",
		"overlapping machines": func(s): s.machines[K(4, 3)] = {"id": "join", "axis": "h", "work": null},
		"no way round": func(s): s.machines[K(3, 3)].axis = "x",
		"an unknown ingredient": func(s): s.plates[s.plates.keys()[0]].on = ["gold"],
		"an empty plate": func(s): s.plates[s.plates.keys()[0]].on = [],
		"no machines record": func(s): s.erase("machines"),
	}
	for what in broken:
		var s := good.duplicate(true)
		broken[what].call(s)
		check(not Kitchen.valid(s), "refused: " + what)
