extends SceneTree
## The Bin (#103), headless: the port of tests/kitchen-103.test.js plus the
## session's commands, cash and saves.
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
	clears_a_ruined_branch()
	restarts_a_stuck_branch()
	takes_every_side_at_once()
	never_backs_up()
	straight_off_an_inlet()
	belt_runs_in_only()
	footprint()
	saves_are_checked()
	session_bin()
	print("kitchen_bin_tests: %d checks, %d failures" % [count, failures.size()])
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

## Nigiri splits: one way is served, the other meets tuna and is ruined at 4,4's Join.
func branch(with_bin: bool) -> Dictionary:
	var s := Kitchen.create("W2in,N4in,E5in,S2out", {0: "salmon", 1: "rice", 2: "tuna"})
	ok(Kitchen.place_machine(s, "join", K(3, 2), "h"), "join")
	ok(Kitchen.place_machine(s, "join", K(4, 4), "h"), "join")
	for points in [[0, K(0, 2), K(1, 2), K(2, 2)], [1, K(4, 0), K(4, 1), K(4, 2)], [K(3, 2), K(3, 3), K(3, 4)],
			[K(3, 3), K(2, 3), K(2, 4), K(2, 5), K(2, 6), 3], [2, K(6, 5), K(6, 4), K(5, 4)], [K(4, 4), K(4, 5), K(3, 5)]]: stroke(s, points)
	if with_bin: ok(Kitchen.place_machine(s, "bin", K(3, 5)), "bin")
	return s

func clears_a_ruined_branch() -> void:
	var s := branch(true)
	check(Kitchen.loose_ends(s).is_empty(), "a Bin ends a line")
	var events := ticks(s, 200)
	var binned := of_kind(events, "binned")
	var served := of_kind(events, "served")
	check(binned.size() >= 10 and binned.all(func(e): return Kitchen.ruined(e.on) and e.tile == K(3, 5) and e.from == K(4, 5) and e.value == 0), "ruined plates are binned: %d" % binned.size())
	check(served.size() >= 10 and served.all(func(e): return e.value == 12), "the served line never sees one: %d" % served.size())
	check(int(s.ruined) - binned.size() <= 3, "none is left standing")
	check(int(s.earned) == served.size() * 12, "a binned plate earns nothing")

func restarts_a_stuck_branch() -> void:
	var s := branch(false)
	check(Kitchen.loose_ends(s) == [K(3, 5)], "with no Bin it just stops")
	ticks(s, 60)
	check(of_kind(ticks(s, 40), "merged").all(func(e): return not e.ruined), "and backs up")
	ok(Kitchen.place_machine(s, "bin", K(3, 5)), "a Bin on its end")
	check(not s.plates.has(K(3, 5)) and Kitchen.loose_ends(s).is_empty(), "the plate under it is gone")
	check(of_kind(ticks(s, 40), "binned").size() >= 3, "it runs again")
	ok(Kitchen.sell_machine(s, K(3, 5)), "sell")
	check(Kitchen.loose_ends(s) == [K(3, 5)], "taken away, a loose end")

func takes_every_side_at_once() -> void:
	var s := Kitchen.create("W3in,S3out")
	ok(Kitchen.place_machine(s, "bin", K(3, 3)), "bin")
	for side in Kitchen.SIDES:
		var k := Kitchen.step(K(3, 3), side)
		Kitchen._ensure(s, k)
		ok(Kitchen.draw(s, k, K(3, 3)), "in from " + side)
		s.plates[k] = {"id": int(s.next_plate), "on": ["rice", "salmon"], "from": k}
		s.next_plate += 1
	check(of_kind(Kitchen.tick(s), "binned").size() == 4 and s.plates.is_empty(), "four good plates in one tick")

func never_backs_up() -> void:
	var s := Kitchen.create("W3in,S3out", {0: "rice"})
	ok(Kitchen.place_machine(s, "bin", K(3, 3)), "bin")
	stroke(s, [0, K(0, 3), K(1, 3), K(2, 3), K(3, 3)])
	ticks(s, 10)
	check(of_kind(ticks(s, 20 * int(Kitchen.balance().feed_ticks)), "binned").size() == 20, "as fast as the inlet sends")

func straight_off_an_inlet() -> void:
	var s := Kitchen.create("W3in,S3out", {0: "rice"})
	ok(Kitchen.place_machine(s, "bin", K(0, 3)), "bin")
	stroke(s, [0, K(0, 3)])
	var binned := of_kind(ticks(s, 4), "binned")
	check(binned.size() == 2 and binned[0].from == "wall:W" and s.plates.is_empty(), "from the wall into the Bin")

func belt_runs_in_only() -> void:
	var s := Kitchen.create("W3in,S3out")
	ok(Kitchen.place_machine(s, "bin", K(3, 3)), "bin")
	check(Kitchen.ghosts_of(s, K(3, 3)).is_empty() and not Kitchen.draw(s, K(3, 3), K(3, 4)).ok, "nothing out")
	stroke(s, [0, K(0, 3), K(1, 3), K(2, 3)])
	check(Kitchen.ghosts_of(s, K(2, 3)).any(func(g): return g.to == K(3, 3) and g.kind == "joint"), "a joint from beside it")
	ok(Kitchen.place_machine(s, "bin", K(1, 3)), "on a running belt")
	check(s.belts[K(1, 3)].ins == ["W"] and s.belts[K(1, 3)].outs.is_empty() and s.belts[K(2, 3)].ins.is_empty(), "keeps the way in, cuts the way on")
	check(not Kitchen.erase(s, K(1, 3)).ok, "belt under it is not taken up")

func footprint() -> void:
	var s := Kitchen.create("W3in,S3out")
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "join")
	check(not Kitchen.place_machine(s, "bin", K(4, 3)).ok, "not on a Join")
	check(not Kitchen.place_machine(s, "join", K(3, 5), "o").ok, "a Join is never one tile")
	check(ok(Kitchen.place_machine(s, "bin", K(5, 3)), "beside it").axis == "o", "one tile")
	check(not Kitchen.move_machine(s, K(5, 3), K(5, 5), "h").ok, "a Bin is never three")
	ok(Kitchen.move_machine(s, K(3, 3), K(4, 4)), "Join along")
	check(not Kitchen.move_machine(s, K(4, 4), K(4, 3)).ok, "no Join on the Bin")
	check(not Kitchen.turn_machine(s, K(5, 3)).ok, "no way round")
	ok(Kitchen.move_machine(s, K(5, 3), K(0, 0)), "into the corner")
	check(not s.belts.has(K(5, 3)) and Kitchen.machine_at(s, K(0, 0)) == K(0, 0) and Kitchen.machine_at(s, K(1, 0)) == "", "covering only its tile")

func saves_are_checked() -> void:
	var s := branch(true)
	ticks(s, 30)
	check(Kitchen.valid(s), "a good record")
	s.machines[K(3, 5)].axis = "h"
	check(not Kitchen.valid(s), "refused: a Bin with a way round")
	s = branch(true)
	s.machines[K(3, 2)].axis = "o"
	check(not Kitchen.valid(s), "refused: a one-tile Join")

func session_bin() -> void:
	var session := Session.new_session(3, {})
	var plot := ""
	for r in Grid.rows():
		for c in Grid.columns():
			if plot == "" and Grid.shape(c, r) == {"in": 2, "out": 1}: plot = Grid.key(c, r)
	var at := Grid.cell(plot)
	session._state.coins = 5000
	session._state.grid.plots[plot] = {"state": "empty"}
	check(session.command({"type": "grid_build", "c": at.x, "r": at.y, "kind": "kitchen"}).ok, "build a kitchen")
	session._state.coins = 80
	var send := func(request: Dictionary): return session.command(request.merged({"kitchen": plot}))
	check(send.call({"type": "kitchen_machine_place", "machine": "bin", "tile": K(2, 2), "axis": "o"}).ok and int(session._state.coins) == 0, "exactly enough")
	check(send.call({"type": "kitchen_machine_place", "machine": "bin", "tile": K(5, 5)}).reason == "no_cash", "short of cash")
	for points in [[0, K(0, 2)], [K(0, 2), K(1, 2)], [K(1, 2), K(2, 2)]]: check(send.call({"type": "kitchen_draw", "from": points[0], "to": points[1]}).ok, "draw")
	send.call({"type": "kitchen_set_inlet", "id": 0, "item": "salmon"})
	for i in 200: session.advance(0.05)
	check(session.kitchen_events[plot].any(func(e): return e.kind == "binned") and int(session._state.coins) == 0, "it throws plates away for nothing")
	var loaded := Session.new_session(9, {})
	check(loaded.restore(JSON.parse_string(JSON.stringify(session.save_data()))), "a Bin survives a save")
	check(loaded.snapshot().kitchens[plot] == session.snapshot().kitchens[plot], "exactly")
	check(send.call({"type": "kitchen_machine_move", "tile": K(2, 2), "to": K(4, 4), "axis": "o"}).ok, "move")
	check(send.call({"type": "kitchen_machine_sell", "tile": K(4, 4)}).refund == 80 and int(session._state.coins) == 80, "sell refunds in full")
