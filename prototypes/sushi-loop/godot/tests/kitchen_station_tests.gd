extends SceneTree
## The stations (#104 Wasabi and Roe, #105 Sear, #106 Press), headless: the port of
## tests/kitchen-104.test.js plus the session's commands, cash and saves.
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const PLOT := "W2in,N4in,E5in,S2out"
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	every_recipe_can_be_built()
	add_ons()
	wrong_order_is_ruined()
	processes()
	passes_straight_through()
	holds_for_the_work_time()
	a_body_takes_its_side()
	one_belt_leaves()
	belt_turns_through_the_press()
	the_press_on_belt()
	blocks_and_turning()
	moving_leaves_the_plate()
	saves_are_checked()
	session_stations()
	print("kitchen_station_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func K(x: int, y: int) -> String: return Kitchen.key(x, y)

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

func bare(s: Dictionary, k: String) -> void: Kitchen._ensure(s, k)

## One line of topping and one of rice into a Join, then out of S2. `before` stands on
## the topping's line at 1,2; `after` on the dish's line at 3,5 and 2,5.
func line(topping: String, before := "", after := []) -> Dictionary:
	var s := Kitchen.create(PLOT, {0: topping, 1: "rice"})
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "join")
	stroke(s, [0, K(0, 2), K(1, 2), K(2, 2), K(2, 3)])
	stroke(s, [1, K(4, 0), K(4, 1), K(4, 2), K(4, 3)])
	stroke(s, [K(3, 3), K(3, 4), K(3, 5), K(2, 5), K(2, 6), 3])
	if before != "": ok(Kitchen.place_machine(s, before, K(1, 2)), before)
	for i in after.size(): ok(Kitchen.place_machine(s, after[i], [K(3, 5), K(2, 5)][i]), after[i])
	return s

## What a line sends out: always the same plate (a ruined one is cleared, #93).
func serves(s: Dictionary, what: String) -> Dictionary:
	var served := ticks(s, 120).filter(func(e): return e.kind in ["served", "cleared"])
	check(served.size() > 8, "%s: served %d" % [what, served.size()])
	check(served.all(func(e): return e.on == served[0].on), what + ": all alike")
	return served[-1]

func every_recipe_can_be_built() -> void:
	var lines := {"spicy": ["salmon", "", ["wasabi"]], "jewel": ["egg", "", ["roe"]], "deluxe": ["salmon", "", ["roe"]],
		"seared": ["salmon", "sear", []], "oshi": ["tuna", "", ["press"]]}
	for id in lines:
		var s := line(lines[id][0], lines[id][1], lines[id][2])
		check(Kitchen.loose_ends(s).is_empty(), id + ": no loose end")
		var e := serves(s, id)
		check(Kitchen.recipe_of(e.on) == id and e.value == int(Kitchen.balance().recipes[id].value), "%s: %s for %d" % [id, e.on, e.value])
		check(int(s.ruined) == 0, id + ": none ruined")

func add_ons() -> void:
	check(Kitchen.recipe_of(serves(line("salmon", "wasabi"), "wasabi first").on) == "spicy", "an add-on may go on before the Join")
	var e := serves(line("salmon", "", ["wasabi", "roe"]), "both add-ons")
	check(e.on == ["rice", "salmon", "roe", "wasabi"] and Kitchen.ruined(e.on) and e.value == 0, "over-adding ruins the plate: %s" % [e.on])
	check(Kitchen.ruined(serves(line("egg", "", ["wasabi"]), "egg and wasabi").on), "so does an add-on no recipe has room for")
	var s := Kitchen.create(PLOT)
	for item in ["wasabi", "roe"]: check(not Kitchen.set_inlet(s, 0, item).ok and not Kitchen.inlet_items().has(item), item + " never comes from an inlet")

func wrong_order_is_ruined() -> void:
	var s := line("salmon", "", ["sear"])
	var e := serves(s, "seared late")
	check(e.on == ["rice.sear", "salmon.sear"] and Kitchen.ruined(e.on) and e.value == 0 and int(s.served) == 0 and int(s.ruined) > 8, "searing after the Join sears the rice too")
	check(Kitchen.ruined(serves(line("salmon", "", ["press"]), "pressed salmon").on), "no dish has pressed salmon")

func processes() -> void:
	for on in [["rice.sear"], ["tuna.sear"], ["egg.press"], ["salmon.press.sear"]]: check(Kitchen.ruined(on) and Kitchen.value_of(on) == 0, "over-processed: %s" % [on])
	for on in [["salmon.sear"], ["tuna.press"], ["rice.press"]]: check(not Kitchen.ruined(on) and Kitchen.value_of(on) > 0, "still good: %s" % [on])
	check(Kitchen.recipe_of(["rice", "tuna.press"]) == "" and Kitchen.value_of(["rice", "tuna.press"]) == 0, "pressed only in part is not the dish")
	check(Kitchen.plate_on(["salmon"], ["salmon.sear"]) == ["salmon.sear"], "a merge keeps what either has had")
	check(Kitchen.after("sear", ["salmon.press"]) == ["salmon.press"], "a ruined plate is left as it is")
	check(Kitchen.name_of("salmon.sear") == "Seared salmon" and Kitchen.name_of("rice") == "Rice", "names")

func passes_straight_through() -> void:
	var s := line("salmon", "", ["wasabi", "wasabi"])
	var worked := of_kind(ticks(s, 120), "worked")
	check(worked.size() > 5 and worked.all(func(e): return e.tile == K(3, 5) and e.by == "wasabi"), "a second one has nothing to do")
	s = line("salmon", "", ["sear", "wasabi"])
	check(of_kind(ticks(s, 100), "worked").all(func(e): return e.by == "sear"), "a ruined plate goes straight through")

func holds_for_the_work_time() -> void:
	var s := Kitchen.create(PLOT, {0: "salmon"})
	stroke(s, [0, K(0, 2), K(1, 2), K(2, 2), K(2, 3), K(2, 4), K(2, 5), K(2, 6), 3])
	ok(Kitchen.place_machine(s, "sear", K(2, 3)), "sear")
	var at := K(2, 3)
	for i in 20:
		if not s.plates.has(at): Kitchen.tick(s)
	var first := int(s.plates[at].id)
	var held := 0
	while s.plates.has(at) and int(s.plates[at].id) == first and held < 20: Kitchen.tick(s); held += 1
	var cycle := int(Kitchen.balance().work_ticks) + 1
	check(held == cycle, "held %d ticks" % held)
	ticks(s, 20)
	check(of_kind(ticks(s, 10 * cycle), "served").size() == 10, "belt behind it backs up")
	s = Kitchen.create(PLOT, {0: "salmon"})
	ok(Kitchen.place_machine(s, "wasabi", K(0, 2)), "at the inlet")
	stroke(s, [0, K(0, 2), K(1, 2)])
	check(of_kind(ticks(s, 10), "worked").size() >= 1 and s.plates[K(1, 2)].on == ["salmon", "wasabi"], "a plate straight off an inlet is held too")

func a_body_takes_its_side() -> void:
	var s := Kitchen.create(PLOT, {0: "salmon"})
	stroke(s, [0, K(0, 2), K(1, 2), K(2, 2), K(3, 2)])
	ok(Kitchen.place_machine(s, "sear", K(3, 2), "E"), "sear")
	check(Kitchen.is_body(s, K(4, 2)) and Kitchen.machine_at(s, K(4, 2)) == K(3, 2) and not s.belts.has(K(4, 2)), "its body stands on bare floor")
	check(Kitchen.ghosts_of(s, K(3, 2)).map(func(g): return g.side) == ["N", "S"], "belt leaves by an open side")
	check(not Kitchen.draw(s, K(3, 2), K(4, 2)).ok, "never into the body")
	stroke(s, [K(2, 2), K(2, 1), K(3, 1), K(4, 1)])
	check(not Kitchen.ghosts_of(s, K(4, 1)).any(func(g): return g.to is String and g.to == K(4, 2)) and not Kitchen.draw(s, K(4, 1), K(4, 2)).ok, "nor from beside it")
	ok(Kitchen.move_machine(s, K(3, 2), K(2, 2), "N"), "onto belt")
	check(not s.belts.has(K(2, 1)) and s.belts[K(3, 1)].ins.is_empty(), "belt under the body is taken up")
	check(s.belts[K(2, 2)].ins == ["W"] and s.belts[K(2, 2)].outs == ["E"], "the rest stays")
	check(Kitchen.valid(s), "a good record")

func one_belt_leaves() -> void:
	var s := Kitchen.create(PLOT)
	ok(Kitchen.place_machine(s, "wasabi", K(3, 3)), "wasabi")
	for from in [K(2, 3), K(3, 2), K(4, 3)]:
		bare(s, from)
		ok(Kitchen.draw(s, from, K(3, 3)), "in from " + from)
	bare(s, K(3, 4))
	var refused := Kitchen.draw(s, K(3, 4), K(3, 3))
	check(not refused.ok and refused.why == "Leave the Wasabi a side for its belt to go on.", "the last side is the way out")
	ok(Kitchen.draw(s, K(3, 3), K(3, 4)), "out")
	check(Kitchen.ghosts_of(s, K(3, 3)).is_empty(), "and only one")

func belt_turns_through_the_press() -> void:
	for axis in Kitchen.axes_of("press"):
		var s := Kitchen.create(PLOT)
		ok(Kitchen.place_machine(s, "press", K(3, 3), axis), axis)
		var xs := {}
		var ys := {}
		for k in Kitchen.block_of(K(3, 3), axis): xs[Kitchen.xy(k).x] = true; ys[Kitchen.xy(k).y] = true
		check(Kitchen.block_of(K(3, 3), axis).size() == 4 and xs.size() == 2 and ys.size() == 2, axis + ": two by two")
		for y in 7:
			for x in 7: check((Kitchen.machine_at(s, K(x, y)) != "") == Kitchen.block_of(K(3, 3), axis).has(K(x, y)), "%s covers %d,%d or not" % [axis, x, y])
		var free := Kitchen.free_sides(axis)
		check(free.size() == 2 and free[0] != Kitchen.OPP[free[1]], axis + ": never straight through")
		var from := Kitchen.step(K(3, 3), free[0])
		bare(s, from)
		ok(Kitchen.draw(s, from, K(3, 3)), "belt in")
		check(Kitchen.ghosts_of(s, K(3, 3)).map(func(g): return g.side) == [free[1]], "one way on, round the corner")
		for side in Kitchen.SIDES:
			if side != free[1]: check(not Kitchen.draw(s, K(3, 3), Kitchen.step(K(3, 3), side)).ok, "not " + side)

func the_press_on_belt() -> void:
	var s := Kitchen.create(PLOT, {0: "tuna"})
	stroke(s, [0, K(0, 2), K(1, 2), K(2, 2), K(3, 2), K(3, 3), K(3, 4)])
	check(ok(Kitchen.place_machine(s, "press", K(3, 2)), "on a corner").axis == "NE", "it turns to suit the corner")
	check(s.belts[K(3, 2)].ins == ["W"] and s.belts[K(3, 2)].outs == ["S"] and Kitchen.loose_ends(s) == [K(3, 4)], "and cuts nothing")
	ok(Kitchen.move_machine(s, K(3, 2), K(1, 2), "NE"), "onto a straight")
	check(s.belts[K(1, 2)].ins == ["W"] and s.belts[K(1, 2)].outs.is_empty(), "a straight belt is cut")

func blocks_and_turning() -> void:
	var s := Kitchen.create(PLOT)
	ok(Kitchen.place_machine(s, "press", K(0, 0), "ES"), "press")
	check(not Kitchen.turn_machine(s, K(0, 0)).ok, "a corner of the room has one way round")
	check(not Kitchen.place_machine(s, "wasabi", K(1, 1)).ok, "not on the Press")
	check(not Kitchen.place_machine(s, "sear", K(6, 3), "E").ok, "not through the wall")
	check(not Kitchen.place_machine(s, "sear", K(3, 3), "h").ok, "a Sear is never three")
	ok(Kitchen.place_machine(s, "roe", K(2, 0), "E"), "roe")
	check(ok(Kitchen.turn_machine(s, K(2, 0)), "turn").axis == "S", "Turn goes round")
	check(ok(Kitchen.turn_machine(s, K(2, 0)), "turn").axis == "E", "past the Press and the wall")
	check(ok(Kitchen.sell_machine(s, K(0, 0)), "sell").id == "press" and not s.belts.has(K(0, 0)), "sold, its floor clears")

func moving_leaves_the_plate() -> void:
	var s := line("salmon", "sear")
	for i in 20:
		if s.machines[K(1, 2)].work == null: Kitchen.tick(s)
	check(s.machines[K(1, 2)].work != null, "at work")
	ok(Kitchen.move_machine(s, K(1, 2), K(5, 5), "N"), "move")
	check(s.plates[K(1, 2)].on == ["salmon"] and s.machines[K(5, 5)].work == null, "the plate stays, unfinished")

func saves_are_checked() -> void:
	var made := func():
		var s := line("salmon", "sear")
		for i in 40:
			if s.machines[K(1, 2)].work == null: Kitchen.tick(s)
		return s
	var s: Dictionary = made.call()
	check(s.machines[K(1, 2)].work != null and Kitchen.valid(s), "a good record, mid-work")
	bare(s, Kitchen.body_of(K(1, 2), s.machines[K(1, 2)].axis)[0])
	check(not Kitchen.valid(s), "refused: belt under a body")
	s = made.call(); s.machines[K(1, 2)].axis = "h"
	check(not Kitchen.valid(s), "refused: a Sear three long")
	s = made.call(); s.machines[K(1, 2)].work.erase("was")
	check(not Kitchen.valid(s), "refused: half a job")
	s = made.call(); s.plates.erase(K(1, 2))
	check(not Kitchen.valid(s), "refused: a job with no plate")
	s = made.call(); s.plates[K(1, 2)].on = ["salmon.boil"]
	check(not Kitchen.valid(s), "refused: an unknown process")
	s = made.call(); s.connectors[2].item = "roe"
	check(not Kitchen.valid(s), "refused: roe from an inlet")
	s = made.call(); s.machines[K(6, 5)] = {"id": "roe", "axis": "E", "work": null}; bare(s, K(6, 5))
	check(not Kitchen.valid(s), "refused: a body in the wall")

func session_stations() -> void:
	var session := Session.new_session(3, {})
	var plot := ""
	for r in Grid.rows():
		for c in Grid.columns():
			if plot == "" and Grid.shape(c, r) == {"in": 2, "out": 1}: plot = Grid.key(c, r)
	var at := Grid.cell(plot)
	session._state.coins = 5000
	session._state.grid.plots[plot] = {"state": "empty"}
	check(session.command({"type": "grid_build", "c": at.x, "r": at.y, "kind": "kitchen"}).ok, "build a kitchen")
	session._state.coins = 3100
	var send := func(request: Dictionary): return session.command(request.merged({"kitchen": plot}))
	for points in [[0, K(0, 2)], [K(0, 2), K(1, 2)], [K(1, 2), K(2, 2)], [K(2, 2), K(3, 2)]]: check(send.call({"type": "kitchen_draw", "from": points[0], "to": points[1]}).ok, "draw")
	check(send.call({"type": "kitchen_machine_place", "machine": "press", "tile": K(5, 5), "axis": "WN"}).ok and int(session._state.coins) == 900, "a Press")
	check(send.call({"type": "kitchen_machine_place", "machine": "roe", "tile": K(2, 5)}).reason == "no_cash", "short of cash for Roe")
	check(send.call({"type": "kitchen_machine_place", "machine": "sear", "tile": K(1, 2), "axis": "Q"}).reason == "invalid_machine", "an unknown way round")
	check(send.call({"type": "kitchen_machine_place", "machine": "sear", "tile": K(1, 2), "axis": "S"}).ok and int(session._state.coins) == 0, "exactly enough for a Sear")
	check(not send.call({"type": "kitchen_set_inlet", "id": 0, "item": "wasabi"}).ok, "no wasabi from an inlet")
	send.call({"type": "kitchen_set_inlet", "id": 0, "item": "salmon"})
	for i in 90: session.advance(0.05)
	for i in 60:
		if session._state.kitchens[plot].machines[K(1, 2)].work == null: session.advance(0.05)
	check(session.kitchen_events[plot].any(func(e): return e.kind == "worked" and e.on == ["salmon.sear"]), "it sears")
	check(session._state.kitchens[plot].machines[K(1, 2)].work != null, "mid-work")
	var loaded := Session.new_session(9, {})
	check(loaded.restore(JSON.parse_string(JSON.stringify(session.save_data()))), "survives a save")
	check(loaded.snapshot().kitchens[plot] == session.snapshot().kitchens[plot], "exactly")
	check(send.call({"type": "kitchen_machine_turn", "tile": K(1, 2)}).axis == "W", "turn")
	check(send.call({"type": "kitchen_machine_move", "tile": K(1, 2), "to": K(3, 5), "axis": "N"}).ok, "move")
	check(send.call({"type": "kitchen_machine_sell", "tile": K(5, 5)}).refund == 2200 and int(session._state.coins) == 2200, "sell refunds in full")
