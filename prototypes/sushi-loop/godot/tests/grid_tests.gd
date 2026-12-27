extends SceneTree
## Room grid rules (#86), headless. Mirrors the in-scope cases of
## tests/room-grid.test.js; cases that need ticking belong to #87 onward.
## Rules run on a plain state ({coins, grid}); the last cases go through the
## session's command and save boundary.
const Grid = preload("res://scripts/grid/grid.gd")
const Session = preload("res://scripts/session.gd")
const ExpeditionBook = preload("res://scripts/expedition/expedition_book.gd")
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func ok(result: Dictionary, message: String) -> Dictionary:
	check(result.get("ok", false), "%s (%s)" % [message, result.get("reason", "")])
	return result

func refused(result: Dictionary, reason: String, message: String) -> void:
	check(not result.get("ok", true) and result.get("reason") == reason, "%s: expected %s, got %s" % [message, reason, result])

func _initialize() -> void: call_deferred("run")

func fresh(coins := 150, salt := 1) -> Dictionary:
	return {"coins": coins, "grid": Grid.initial(salt)}

func rich(salt := 3) -> Dictionary:
	return fresh(1000000, salt)

func clear_all(s: Dictionary, c: int, r: int) -> void:
	while Grid.plot(s.grid, c, r).get("state") == "trash": ok(Grid.clear(s, c, r), "clear %d,%d" % [c, r])

## Opens and builds a room, skipping the variety gate (gate cases check it on their own).
func room(s: Dictionary, c: int, r: int, kind: String) -> void:
	s.grid.opened = 0
	ok(Grid.open(s, c, r), "open %d,%d" % [c, r])
	clear_all(s, c, r)
	ok(Grid.build(s, c, r, kind), "build %s at %d,%d" % [kind, c, r])

func run() -> void:
	var B: Dictionary = Grid.definition()
	var guest := Vector2i(int(B.start.guest[0]), int(B.start.guest[1]))

	# The game starts with one guest room on the shore; the dock is not a plot (#97): the
	# Workshop and the submarine stand in the sea off the grid, locked.
	var s := fresh()
	check(Grid.plot(s.grid, guest.x, guest.y).kind == "guest", "start room is a guest room")
	check(guest.y == Grid.shore(), "the start room is on the shore")
	check(s.grid.plots.size() == 1, "only the start room is open")
	check(Grid.plot(s.grid, 3, 3).is_empty() and Grid.shape(3, 3) == {"in": 2, "out": 1}, "the old dock plot is an ordinary 2 in / 1 out plot")
	check(s.grid.workshop == "locked" and not Grid.workshop_open(s.grid), "the Workshop starts locked")
	check(Grid.plot(s.grid, guest.x, guest.y).outs.size() == Grid.shape(guest.x, guest.y).out, "start room has its outlets")

	# Every plot has a fixed, authored count of inlets and outlets, known before it opens.
	check(Grid.shape(2, 2) == {"in": int(B.plots[2][2][0]), "out": int(B.plots[2][2][1])}, "shape from content")
	for p in [Vector2i(1, 3), Vector2i(2, 2)]:
		check(Grid.shape(p.x, p.y).in >= 2 and Grid.shape(p.x, p.y).out >= 1, "plot beside the start room suits either kind: %s" % p)
	var a := rich(1)
	var b := rich(99)
	room(a, 2, 2, "kitchen"); room(b, 2, 2, "kitchen")
	check(Grid.plot(a.grid, 2, 2).outs.size() == Grid.plot(b.grid, 2, 2).outs.size(), "the same pier in every game")
	check(not a.grid.plots["2,2"].has("shape"), "shape is never stored")

	# One unlock lights the Workshop and raises the submarine (#97): paid once, in cash.
	var price := Grid.unlock_price()
	check(price == int(B.workshop.unlock_price) and price > 0, "the unlock has a price")
	s = fresh(price - 1)
	refused(Grid.unlock_workshop(s), "cash", "too poor to unlock")
	check(s.grid.workshop == "locked" and s.coins == price - 1, "a refused unlock changes nothing")
	s = fresh(price + 5)
	check(ok(Grid.command(s, {"type": "grid_unlock_workshop"}), "unlock").cost == price, "the unlock reports its price")
	check(s.coins == 5 and Grid.workshop_open(s.grid), "the unlock is paid and opens the Workshop")
	refused(Grid.unlock_workshop(s), "already_open", "a second unlock")
	check(s.coins == 5, "a second unlock costs nothing")
	check(Grid.snapshot(s).workshop == "open" and Grid.snapshot(s).unlock_price == price, "the snapshot shows the Workshop")

	# A plot opens only beside one already open, and each one opened costs more.
	s = rich()
	refused(Grid.can_open(s, 0, 0), "not_beside_open", "far plot")
	refused(Grid.can_open(s, 5, 3), "off_grid", "off the pier")
	refused(Grid.can_open(s, guest.x, guest.y), "already_open", "open plot")
	var before: int = s.coins
	check(ok(Grid.open(s, 2, 2), "open 2,2").cost == int(B.open_prices[0]), "first price")
	check(before - s.coins == int(B.open_prices[0]), "cash paid")
	check(Grid.open_price(s.grid) == int(B.open_prices[1]), "the next costs more")
	s.grid.opened = B.open_prices.size()
	check(Grid.open_price(s.grid) == roundi(float(B.open_prices[-1]) * 1.4), "past the list, x1.4")
	s = fresh(int(B.open_prices[0]) - 1)
	refused(Grid.open(s, 2, 2), "cash", "too poor to open")
	check(s.grid.plots.size() == 1 and s.grid.opened == 0, "a refused open changes nothing")

	# A new plot has 3-5 pieces of trash, each pricier the more plots are open.
	for salt in range(1, 30):
		s = rich(salt)
		ok(Grid.open(s, 2, 2), "open")
		var n: int = Grid.plot(s.grid, 2, 2).pieces.size()
		check(n >= int(B.trash.min) and n <= int(B.trash.max), "trash count %d" % n)
		for piece in Grid.plot(s.grid, 2, 2).pieces:
			check(int(piece.price) % 5 == 0 and int(piece.price) >= 15 and int(piece.price) <= 45, "first plot's trash price %d" % piece.price)
	s = rich(5)
	s.grid.opened = 10
	s.grid.made = {"a": true, "b": true, "c": true, "d": true, "e": true, "f": true, "g": true}
	ok(Grid.open(s, 2, 2), "open the eleventh")
	var highest := 0
	for piece in Grid.plot(s.grid, 2, 2).pieces: highest = maxi(highest, int(piece.price))
	check(highest > 45, "later plots' trash costs more (%d)" % highest)
	s = fresh()
	s.coins = 1000
	ok(Grid.open(s, 2, 2), "open")
	clear_all(s, 2, 2)
	check(Grid.plot(s.grid, 2, 2) == {"state": "empty"}, "the last piece leaves bare floor")

	# Only guest rooms and kitchens can be built, on any plot.
	s = rich()
	room(s, 2, 2, "kitchen")
	s.grid.opened = 0
	ok(Grid.open(s, 1, 3), "open 1,3")
	refused(Grid.can_build(s, 1, 3, "guest"), "not_empty", "build on trash")
	clear_all(s, 1, 3)
	refused(Grid.can_build(s, 1, 3, "dock"), "not_buildable", "build a dock")
	ok(Grid.can_build(s, 1, 3, "guest"), "build a guest room")
	refused(Grid.can_build(s, 2, 2, "guest"), "not_empty", "build on a room")
	before = s.coins
	ok(Grid.build(s, 1, 3, "guest"), "build")
	check(before - s.coins == int(B.build.guest.price) and Grid.plot(s.grid, 1, 3).spent == int(B.build.guest.price), "build price paid and counted")
	check(Grid.plot(s.grid, 1, 3).name == "Guest room 2" and Grid.plot(s.grid, 2, 2).name == "Kitchen 1", "rooms are numbered by kind")
	s.grid.opened = 0
	ok(Grid.open(s, 1, 2), "open 1,2")
	clear_all(s, 1, 2)
	s.coins = int(B.build.kitchen.price) - 1
	refused(Grid.build(s, 1, 2, "kitchen"), "cash", "too poor to build")
	check(Grid.plot(s.grid, 1, 2).state == "empty", "a refused build changes nothing")

	# Variety gates new plots: guest rooms on market plates alone cannot grow.
	s = rich(2)
	ok(Grid.open(s, 2, 2), "the first plot needs no variety")
	clear_all(s, 2, 2)
	ok(Grid.build(s, 2, 2, "guest"), "a second guest room")
	check(Grid.variety_now(s.grid) == 0, "market plates don't count")
	var gate := Grid.can_open(s, 1, 3)
	refused(gate, "needs_variety", "second plot without variety")
	check(gate.get("needed") == 1 and gate.get("now") == 0, "the gate says what it needs")
	check(Grid.record_made(s.grid, "nigiri"), "a first nigiri is new")
	check(Grid.variety_now(s.grid) == 1, "a dish made counts")
	check(s.grid.made == {"nigiri": true}, "the save keeps which dishes were made, not a count")
	s.grid.made["roe"] = false
	check(Grid.variety_now(s.grid) == 1, "a false flag doesn't count")
	s.grid.made.erase("roe")
	ok(Grid.can_open(s, 1, 3), "variety met")

	# Variety is permanent: once made, a dish counts forever, whatever happens to its kitchen.
	check(not Grid.record_made(s.grid, "nigiri"), "making it again is not new")
	check(Grid.variety_now(s.grid) == 1, "one kind of dish counts once")
	s = rich(2)
	room(s, 2, 2, "kitchen")
	Grid.record_made(s.grid, "nigiri")
	ok(Grid.demolish(s, 2, 2), "demolish the kitchen that made it")
	check(Grid.variety_now(s.grid) == 1, "demolishing the kitchen keeps its variety")
	check(not Grid.can_open(s, 1, 3).get("reason", "") == "needs_variety", "the gate stays met after a demolish")

	# An outlet sends down one pipe into one free inlet; pipes cost by distance and are paid once.
	s = rich()
	room(s, 2, 2, "kitchen"); room(s, 1, 2, "guest"); room(s, 0, 2, "guest")
	check(Grid.link_cost(s.grid, "2,2", "0,2") == 2 * int(B.pipe_per_plot), "pipe cost by distance")
	before = s.coins
	ok(Grid.link(s, 2, 2, 0, "0,2"), "link to 0,2")
	check(before - s.coins == 2 * int(B.pipe_per_plot), "pipe paid")
	ok(Grid.link(s, 2, 2, 0, "2,3"), "switch to the start room")
	check(Grid.plot(s.grid, 2, 2).outs[0].to == "2,3" and Grid.inbound(s.grid, "0,2").is_empty(), "an outlet has one pipe")
	check(Grid.link_cost(s.grid, "2,2", "0,2") == 0, "switching back to a paid pipe is free")
	before = s.coins
	ok(Grid.link(s, 2, 2, 0, "0,2"), "switch back")
	check(s.coins == before, "no charge to switch back")
	check(Grid.plot(s.grid, 2, 2).spent == int(B.build.kitchen.price) + 2 * int(B.pipe_per_plot) + int(B.pipe_per_plot), "pipes count as spent once each")
	refused(Grid.link(s, 2, 2, 0, "3,3"), "not_guest_room", "pipe into a locked plot")
	refused(Grid.link(s, 2, 2, 0, "2,2"), "self_link", "pipe to itself")
	refused(Grid.link(s, 2, 2, 9, "2,3"), "no_outlet", "missing outlet")
	refused(Grid.link(s, 4, 0, 0, "2,3"), "no_outlet", "unopened plot")
	ok(Grid.link(s, 1, 2, 0, "0,2"), "a guest room's outlet passes plates on")
	# [0,2] has 2 inlets: they are full now, and a third pipe is refused.
	room(s, 0, 1, "kitchen")
	check(Grid.free_inlets(s.grid, "0,2") == 0, "inlets full")
	var full := Grid.link(s, 0, 1, 0, "0,2")
	refused(full, "no_free_inlet", "third pipe")
	ok(Grid.link(s, 2, 2, 0, "0,2"), "relinking the same outlet to the same room is fine")
	check(Grid.inbound(s.grid, "0,2") == [["2,2", 0, 0], ["1,2", 0, 1]], "pipes take the lowest free inlet, and keep it")
	ok(Grid.link(s, 2, 2, 0, ""), "take a pipe out")
	check(Grid.free_inlets(s.grid, "0,2") == 1, "its inlet is free again")
	ok(Grid.link(s, 0, 1, 0, "0,2"), "the freed inlet takes a new pipe")
	check(Grid.inbound(s.grid, "0,2") == [["0,1", 0, 0], ["1,2", 0, 1]], "at the inlet that was freed")
	s.coins = 0
	refused(Grid.link(s, 2, 2, 1, "0,2"), "no_free_inlet", "full again")
	refused(Grid.link(s, 2, 2, 1, "1,2"), "cash", "too poor for a pipe")
	check(Grid.plot(s.grid, 2, 2).outs[1].to == "", "a refused link changes nothing")

	# Demolishing refunds half, leaves bare floor and takes out its pipes.
	s = rich()
	room(s, 2, 2, "kitchen")
	ok(Grid.link(s, 2, 2, 0, "2,3"), "link")
	var spent: int = Grid.plot(s.grid, 2, 2).spent
	check(spent == int(B.build.kitchen.price) + Grid.pipe_cost("2,2", "2,3"), "spent counts build and pipes")
	before = s.coins
	check(ok(Grid.demolish(s, 2, 3), "demolish the start room").refund == roundi(float(B.build.guest.price) * float(B.demolish_refund)), "half back")
	check(s.coins == before + roundi(float(B.build.guest.price) * 0.5), "refund paid")
	check(Grid.plot(s.grid, 2, 3) == {"state": "empty"}, "bare floor, no trash")
	check(Grid.plot(s.grid, 2, 2).outs[0].to == "", "its pipe is gone")
	check(Grid.shape(2, 3) == {"in": int(B.plots[3][2][0]), "out": int(B.plots[3][2][1])}, "the plot keeps its connector counts")
	before = s.coins
	check(ok(Grid.demolish(s, 2, 2), "demolish the kitchen").refund == roundi(float(spent) * 0.5), "a room's pipes are refunded too")
	ok(Grid.build(s, 2, 2, "guest"), "rebuild as another kind")
	check(Grid.plot(s.grid, 2, 2).spent == int(B.build.guest.price), "a rebuilt room starts its own spending")
	refused(Grid.demolish(s, 0, 0), "nothing_to_demolish", "locked plot")

	# The same seed plays out the same.
	var x := rich(11)
	var y := rich(11)
	for t in [x, y]:
		room(t, 2, 2, "kitchen"); room(t, 1, 3, "guest"); room(t, 2, 1, "guest")
		ok(Grid.link(t, 2, 2, 0, "2,1"), "link")
	check(x == y, "same salt, same pier")

	# Saving: the slice passes its own check and rejects broken pipes.
	s = rich()
	room(s, 2, 2, "kitchen"); ok(Grid.link(s, 2, 2, 0, "2,3"), "link")
	check(Grid.valid(s), "a played grid is valid")
	var round_trip: Dictionary = {"coins": 0, "grid": JSON.parse_string(JSON.stringify(s.grid))}
	check(Grid.valid(round_trip), "valid after JSON")
	Grid.normalize(round_trip)
	check(round_trip.grid == s.grid, "normalized JSON matches")
	var broken: Dictionary = s.duplicate(true)
	broken.grid.plots["2,2"].outs[0].to = "3,3"
	check(not Grid.valid(broken), "a pipe into a non-guest room is rejected")
	broken = s.duplicate(true)
	broken.grid.plots["2,2"].outs.append({"to": "", "inlet": -1})
	check(not Grid.valid(broken), "outlets must match the plot's shape")
	broken = s.duplicate(true)
	broken.grid.plots["2,2"].outs[1] = {"to": "2,3", "inlet": 0}
	check(not Grid.valid(broken), "an inlet takes one pipe")
	broken = s.duplicate(true)
	broken.grid.plots["9,9"] = {"state": "empty"}
	check(not Grid.valid(broken), "plots off the pier are rejected")
	broken = s.duplicate(true)
	broken.grid.workshop = "ajar"
	check(not Grid.valid(broken), "the Workshop is locked or open")
	broken = s.duplicate(true)
	broken.grid.plots["3,3"] = {"state": "room", "kind": "dock", "name": "Dock", "spent": 0, "outs": [], "paid": []}
	check(not Grid.valid(broken), "a dock plot is no longer valid")

	# Through the session: commands are all or nothing, and the grid saves with the game.
	var session := Session.new_session(4)
	var view: Dictionary = session.snapshot().grid
	check(view.plots.size() == 20 and view.columns == 5 and view.rows == 4, "snapshot shows every plot")
	check(view.plots.filter(func(p): return p.state == "locked").size() == 19, "nineteen locked plots")
	var coins: int = session.snapshot().coins
	# The submerged submarine can't dive or make a quick trip until the unlock.
	refused(session.command({"type": "expedition_start", "now": 1000.0}), "workshop_locked", "dive before the unlock")
	refused(session.command({"type": "expedition_trip", "now": 1000.0}), "workshop_locked", "quick trip before the unlock")
	var result: Dictionary = session.command({"type": "grid_unlock_workshop"})
	check(result.get("ok", false) and session.snapshot().coins == coins - price and session.snapshot().grid.workshop == "open", "grid_unlock_workshop spends session cash")
	check(session.command({"type": "grid_unlock_workshop"}).get("reason") == "already_open", "the session unlocks once")

	# The quick trip and the dive share one charge (#97).
	var salvage: int = session.snapshot().expedition.salvage
	var trip: Dictionary = session.command({"type": "expedition_trip", "now": 1000.0})
	var gain: int = int(ExpeditionBook.definition().trip_salvage)
	check(trip.get("ok", false) and trip.salvage == gain and session.snapshot().expedition.salvage == salvage + gain, "the quick trip pays salvage only")
	check(session.snapshot().coins == coins - price, "the quick trip pays no cash")
	refused(session.command({"type": "expedition_trip", "now": 1001.0}), "charging", "a second trip while charging")
	refused(session.command({"type": "expedition_start", "now": 1001.0}), "charging", "a dive after the trip, while charging")
	var recharged := 1000.0 + float(ExpeditionBook.definition().recharge_seconds)
	ok(session.command({"type": "expedition_start", "now": recharged}), "the charge refills, then the dive goes")
	refused(session.command({"type": "expedition_trip", "now": recharged}), "expedition_active", "no trip during a dive")
	ok(session.command({"type": "expedition_pause"}), "pause the dive")
	ok(session.command({"type": "expedition_give_up", "now": recharged + 5.0}), "give up the dive")
	refused(session.command({"type": "expedition_trip", "now": recharged + 6.0}), "results_pending", "no trip while results wait")
	ok(session.command({"type": "expedition_acknowledge"}), "acknowledge the results")
	refused(session.command({"type": "expedition_trip", "now": recharged + 7.0}), "charging", "the dive spent the charge too")
	ok(session.command({"type": "expedition_trip", "now": recharged + 7.0 + float(ExpeditionBook.definition().recharge_seconds)}), "the trip goes once recharged")
	check(session.command({"type": "grid_open", "c": 0, "r": 0}).get("reason") == "not_beside_open", "session refuses a far plot")
	coins = session.snapshot().coins
	check(session.command({"type": "cheat_cash", "amount": 1000}).get("ok", false) and session.snapshot().coins == coins + 1000, "the cash cheat adds cash")
	check(session.command({"type": "grid_cheat_make", "dish": "nigiri"}).get("ok", false) and session.snapshot().grid.variety_now == 1, "the make cheat counts towards variety")
	var data: Dictionary = session.save_data()
	check(data.version == Session.SAVE_VERSION and data.version >= 6, "save version bumped")
	var copy := Session.new_session(4)
	check(copy.restore(JSON.parse_string(JSON.stringify(data))), "the save restores")
	check(copy.snapshot().grid == session.snapshot().grid, "the grid survives a save")
	var old: Dictionary = data.duplicate(true)
	for version in [3, 4, 5]:
		old.version = version
		check(not Session.new_session(4).restore(old), "version %d saves are discarded" % version)
	var flagged: Dictionary = JSON.parse_string(JSON.stringify(data))
	flagged.engine.slices.grid.data.made = {"nigiri": 1}
	check(not Session.new_session(4).restore(flagged), "a made flag must be a boolean")
	var tampered: Dictionary = JSON.parse_string(JSON.stringify(data))
	tampered.engine.slices.grid.data.plots["2,3"].outs = []
	check(not Session.new_session(4).restore(tampered), "a broken grid save is rejected")

	print("grid tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if failures.size() else 0)
