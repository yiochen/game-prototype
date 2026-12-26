extends SceneTree
## Guest room (#89) rules, headless: room data, the starter belt, market plates,
## junction turns, piped drops and the signal, the tip-pile cap, saves, time
## away, and editing the room's belt (room belts, 2026-12-24).
const Session = preload("res://scripts/session.gd")
const Away = preload("res://scripts/features/away.gd")
const GuestRoom = preload("res://scripts/features/guest_room.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

## The time-away credit for `seconds`: a settling run of the session as it is (#87).
func estimate(game: GameSession, seconds: float) -> int:
	var job := game.settle_begin()
	game.settle_work(job)
	return Away.credit_for(float(job.rate), seconds)

func room_session(config := {}) -> Session:
	return Session.new_session(7, config)

func run() -> void:
	room_data()
	layout()
	market_plates_reach_guests()
	junction_takes_turns()
	piped_drops()
	belt_editing()
	tip_cap()
	save_round_trip()
	time_away()
	commands_and_locks()
	street_walk()
	edits_reroute_guests()
	belt_edits_reroute_guests()
	belt_never_strands_a_guest()
	print("guest_room_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func room_data() -> void:
	var ok := {"size": 7, "door": "S3", "hatches": ["W3in", "N3in", "E3out"]}
	check(GuestRoom.errors(ok).is_empty(), "the start room is valid")
	check(GuestRoom.errors({"size": 7, "door": "S3", "hatches": ["W1in"]}).has("hatch_slot"), "a side hatch outside rows 2-4 cannot reach the loop")
	check(GuestRoom.errors({"size": 7, "door": "S3", "hatches": ["N0in"]}).has("hatch_slot"), "a north hatch in a corner column cannot reach the loop")
	check(GuestRoom.errors({"size": 7, "door": "E3", "hatches": ["E3in"]}).has("door_on_hatch"), "the door cannot share a hatch's slot")
	check(GuestRoom.errors({"size": 7, "door": "S3", "hatches": ["E3out"]}).has("no_inlet"), "a room needs an inlet for market plates")
	check(GuestRoom.errors({"size": 7, "door": "S3", "hatches": ["W2in", "W3in", "W4in", "E2in", "N2in"]}).has("too_many_in"), "at most four inlets")
	check(GuestRoom.errors({"size": 7, "door": "S3", "hatches": ["W3in", "E2out", "E3out", "E4out"]}).has("too_many_out"), "at most two outlets")
	check(GuestRoom.errors({"size": 7, "door": "S3", "hatches": ["W3in", "W3out"]}).has("shared_slot"), "two hatches cannot share a slot")
	check(GuestRoom.entrance({"door": "W5"}, 3) == Vector2i(0, 8), "a west door admits guests on the room's west column")

func layout() -> void:
	var session := room_session()
	var objects: Array = session._objects()
	var belts := objects.filter(func(o): return o.kind == "belt")
	var seats := objects.filter(func(o): return o.kind == "seat")
	check(belts.size() == 12 + 1, "the starter belt is the 12-tile loop and the first inlet's tile: %d" % belts.size())
	check(seats.size() == 4, "the room starts with four stools: %d" % seats.size())
	check(session._configuration.floor.entrance == {"x": 3, "y": 9}, "the south door S3 admits on room tile (3,6)")
	check(not session._configuration.floor.has("world_columns") or int(session._configuration.floor.world_columns) == 7, "no floor expansion")
	var line := session.room_line()
	check(line.belts.has("0,2") and line.belts["0,2"].ins == ["W"] and line.belts["0,2"].outs == ["E"], "W2 sends plates onto (0,2), which runs into the loop")
	check(line.belts["1,2"].ins.size() == 2 and line.belts["1,2"].outs == ["E"], "the inlet joins the loop at a junction on (1,2)")
	check(not line.belts.has("0,3") and not line.belts.has("0,4"), "the outlet (W3) and the other inlet (W4) start unconnected")
	check(Kitchen.loose_ends(line).is_empty(), "the starter belt has no loose ends")
	check(session._valid_belt_links(session._objects(), session._configuration), "the starter belt's links agree")
	for seat in session._objects().filter(func(o): return o.kind == "seat"):
		check(session._seat_reachable(seat), "%s is reachable from the door" % seat.id)
	check(objects.all(func(o): return o.kind != "chef"), "no chefs in the room")

func market_plates_reach_guests() -> void:
	var session := room_session()
	var plates := 0
	var sales := 0
	for i in range(120):
		for event in session.advance(1.0):
			if event.type == "plate_in" and event.source == "market": plates += 1
	sales = int(session._state.stats.sales)
	check(plates >= 15 and plates <= 24, "about 12 market plates a minute come in: %d in 2 min" % plates)
	check(sales > 0, "guests buy market nigiri: %d sales" % sales)
	check(int(session._state.room.drops) == 0, "market plates are never dropped")
	check(session._state.grid.get("made", {}).values().all(func(v): return not v), "market plates don't count toward variety")
	var per_tile := {}
	for o in session._objects():
		if o.kind == "belt" and o.dish != null:
			check(not per_tile.has(o.dish.id), "a plate is on one tile only")
			per_tile[o.dish.id] = true

## The inlet's plate and the loop's plate both want the junction (1,2): it takes
## them in turn, and nothing drops (#100 rules).
func junction_takes_turns() -> void:
	var session := room_session()
	session._state.entrance_open = false
	var ring := session._object_by_id("belt-1-3")
	var feed := session._object_by_id("belt-0-2")
	ring.dish = {"id": "dish-900", "recipe_id": "market_nigiri"}
	feed.dish = {"id": "dish-901", "recipe_id": "market_nigiri"}
	var duration := float(session._configuration.service.belt_seconds_per_cell)
	session._state.room.market_elapsed = 0.0
	session.advance(duration)
	var junction := session._object_by_id("belt-1-2")
	var first := str(junction.dish.id) if junction.dish != null else ""
	check(first in ["dish-900", "dish-901"], "one of the two plates takes the junction: %s" % first)
	var waiting := feed if first == "dish-900" else ring
	check(waiting.dish != null and str(waiting.dish.id) != first, "the other waits its turn")
	session.advance(duration * 2.0)
	var seen := 0
	for o in session._objects():
		if o.kind == "belt" and o.dish != null and o.dish.id in ["dish-900", "dish-901"]: seen += 1
	check(seen == 2, "both plates stay on the belt after the merge")

func piped_drops() -> void:
	var session := room_session()
	session._state.entrance_open = false
	var piped: Dictionary = session._room_inlets().piped
	check(piped.id == "hatch-W2", "the pipe feeds the last inlet the belt starts from: %s" % piped.get("id"))
	# Fill the belt so every piped plate is dropped.
	var n := 950
	for o in session._objects():
		if o.kind == "belt":
			o.dish = {"id": "dish-%d" % n, "recipe_id": "salmon_nigiri"}
			n += 1
	session._state.room.piped = true
	var drops := 0
	for i in range(10):
		for event in session.advance(1.0):
			if event.type == "plate_dropped": drops += 1
	check(drops >= 9 and int(session._state.room.drops) == drops, "plates arriving at a taken inlet are dropped and counted: %d" % drops)
	check(not session.snapshot().room.is_empty() and session.snapshot().room.piped, "the room reads as piped")
	session._state.room.piped = false
	check(GuestRoom.signal_on(session._state, session._configuration.room), "the drop signal shows after a drop")
	session.advance(11.0)
	check(not GuestRoom.signal_on(session._state, session._configuration.room), "the signal clears 10 s after the last drop")

## The Belt tab's commands: tap-ghost steps, joins, the outlet, taking belt up,
## what belt may not go on; guests never cross it.
func belt_editing() -> void:
	var session := room_session()
	session._state.entrance_open = false
	check(session.command({"type": "editor_layer", "layer": "belt"}).ok, "the palette has a Belt tab")
	var bad := session.command({"type": "editor_select", "id": "belt-1-2"})
	check(not bad.ok and bad.reason == "belt_tab", "belt is never selected as a piece")
	var laid := session.command({"type": "editor_belt_draw", "from": "1,3", "to": "0,3"})
	check(laid.ok and laid.laid, "belt draws from the loop onto free floor: %s" % laid)
	var line := session.room_line()
	check(line.belts["1,3"].outs.size() == 2 and line.belts["0,3"].ins == ["E"], "the loop tile becomes a junction feeding the new tile")
	check(Kitchen.loose_ends(line) == ["0,3"], "the new tile is a loose end until it goes somewhere")
	var outlet := session.command({"type": "editor_belt_draw", "from": "0,3", "to": 1})
	check(outlet.ok and session.room_line().belts["0,3"].outs == ["W"], "the tile runs into the outlet W3 (connector 1)")
	var returned := 0
	for i in range(40):
		for event in session.advance(1.0):
			if event.type == "plate_returned": returned += 1
	check(returned > 0 and int(session._state.room.returned) == returned, "the outlet takes plates back to the kitchen: %d" % returned)
	var seat := session._object_by_id("seat-1")
	var under := session.command({"type": "editor_belt_draw", "from": "1,2", "to": "%d,%d" % [int(seat.x), int(seat.y) - 3 - 0]})
	check(not under.ok and under.get("why", "") == "Belt can't go under pieces", "belt never goes under a piece: %s" % under)
	var stool := session.command({"type": "editor_move", "id": "seat-1", "x": 0, "y": 6})
	check(not stool.ok, "a piece never goes on belt: %s" % stool)
	# Belt up to the doorstep is refused.
	check(session.command({"type": "editor_belt_draw", "from": "3,4", "to": "3,5"}).ok, "belt goes down from the loop's bottom row")
	var door := session.command({"type": "editor_belt_draw", "from": "3,5", "to": "3,6"})
	check(not door.ok and door.get("why", "") == "Keep the doorway clear", "belt never goes on the doorstep: %s" % door)
	var flood := session._door_flood()
	check(not flood.has(Vector2i(3, 8)), "guests never walk on belt")
	var erased := session.command({"type": "editor_belt_erase", "tile": "3,5"})
	check(erased.ok and not session.room_line().belts.has("3,5") and session.room_line().belts["3,4"].outs.size() == 1, "taking a tile up removes it and its links")
	check(session._door_flood().has(Vector2i(3, 8)), "the floor is walkable again")
	check(session.command({"type": "editor_belt_reverse", "tile": "3,2"}).reason == "unknown_command", "there is no reversing (user, 2026-12-25)")
	# A second inlet joined to the belt: the pipe now feeds it.
	var w4 := session.command({"type": "editor_belt_draw", "from": 2, "to": "0,4"})
	var joined := session.command({"type": "editor_belt_draw", "from": "0,4", "to": "1,4"})
	check(w4.ok and joined.ok and session._room_inlets().piped.id == "hatch-W4", "joining W4 makes it the piped inlet")
	check(session._valid_store(session._store, session._configuration), "the edited room is valid")
	var restored := Session.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(session.save_data()))), "an edited belt saves and loads")
	check(restored.room_line().belts.has("0,4"), "the edited belt survives the save")

func tip_cap() -> void:
	var session := room_session()
	for i in range(6): session._state.tips.cash.append({"x": i, "y": 3, "amount": 1})
	var customer := {"id": "customer-1", "tip_evaluated": false, "bill": 40, "tea_phase": "none", "seat_id": "", "x": 3.0, "y": 8.0}
	session._decide_tip(customer)
	check(session._state.tips.cash.size() == 6 and session._pending_events.is_empty(), "a room with six note piles gets no more tips")

func save_round_trip() -> void:
	var session := room_session()
	session.advance(20.0)
	session._state.room.piped = true
	var data := session.save_data()
	var restored := Session.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(data))), "a room game saves and loads")
	check(restored._configuration.has("room") and restored._state.room.piped == true, "the room and its slice survive a save")
	check(int(data.version) == Session.SAVE_VERSION, "the save carries the current version")

func time_away() -> void:
	var session := room_session()
	var amount := estimate(session, 600.0)
	check(amount > 0, "time away earns from market plates: %d in 10 min" % amount)
	# Market plates cap it: 12 a minute at $4 is $480 in 10 minutes (a measured
	# rate may run a plate or so over from the loop's backlog).
	check(amount <= 500, "time away never beats the market supply: %d" % amount)

func commands_and_locks() -> void:
	var session := room_session()
	var filled := session.command({"type": "room_cheat_fill_notes"})
	check(filled.ok and session._state.tips.cash.size() == 6, "Fill notes fills up to the six-pile cap: %d" % session._state.tips.cash.size())
	var coins := int(session._state.coins)
	var collected := session.command({"type": "room_collect"})
	check(collected.ok and int(collected.amount) == 30 and int(session._state.coins) == coins + 30, "Collect takes every pile at full value")
	check(session._state.tips.cash.is_empty() and not session.command({"type": "room_collect"}).ok, "nothing is left to collect")
	check(session.command({"type": "room_cheat_pipe"}).ok and session._state.room.piped, "Pipe plates in turns the pipe on")
	var market_while_piped := 0
	for i in range(20):
		for event in session.advance(1.0):
			if event.type == "plate_in" and event.source == "market": market_while_piped += 1
	check(market_while_piped == 0, "market plates stop while a pipe feeds the room: %d" % market_while_piped)
	check(estimate(session, 600.0) > 0, "time away simulates a piped room, so its piped plates earn too (#87)")
	check(session.command({"type": "room_cheat_pipe"}).ok and not session._state.room.piped, "Pipe plates in turns the pipe off")
	var snap := session.snapshot()
	check(snap.room.inlets.size() == 2 and snap.room.door.wall == "S", "the snapshot carries the room's door and inlets")
	check(not snap.has("shop") and not snap.has("inventory") and not snap.has("staff"), "there is no Shop, inventory or staff")
	check(snap.palette.goods.all(func(g): return g.kind != "belt"), "the palette sells no belts")
	check(not session.command({"type": "staff_place", "inventory_id": "chef-1", "x": 3, "y": 4}).ok, "there are no chefs to place")
	check(session.command({"type": "set_mode", "mode": "edit"}).ok, "Edit opens")
	var moved := session.command({"type": "editor_move", "id": "belt-1-4", "x": 0, "y": 3})
	check(not moved.ok and moved.reason == "fixed_loop", "belt is not moved as a piece: %s" % moved)
	var removed := session.command({"type": "editor_remove", "id": "belt-0-2"})
	check(not removed.ok and removed.reason == "fixed_loop", "belt is not sold as a piece")
	var stool := session.command({"type": "editor_move", "id": "seat-1", "x": 2, "y": 4})
	check(stool.ok, "stools still move: %s" % stool)

func street_walk() -> void:
	var session := room_session()
	var entering := {}
	for i in range(400):
		session.advance(0.05)
		var found := session._customers().filter(func(c): return c.has("street_walk"))
		if not found.is_empty(): entering = found[0]; break
	check(not entering.is_empty() and entering.street_walk.direction == "enter", "a new guest walks in from the street")
	var view: Dictionary = session.snapshot().customers.filter(func(c): return c.id == entering.get("id"))[0]
	check(float(view.y) > float(entering.y) + 1.0 and (float(view.x) < -2.0 or float(view.x) > 8.0) and view.doorway, "they start on the street off the side of the screen: %s, %s" % [view.x, view.y])
	check(view.facing in ["east", "west"] and float(view.get("door_alpha", 1.0)) == 1.0, "they walk along the street in full view, not fading in")
	var path := GuestRoom.walk_path(session._configuration.room, Vector2(float(entering.x), float(entering.y)), int(entering.street_walk.side), "enter")
	var length := GuestRoom.walk_length(path)
	var speed := float(session._configuration.service.walking_cells_per_second)
	session.advance((length - 1.0) / speed)
	view = session.snapshot().customers.filter(func(c): return c.id == entering.id)[0]
	check(is_equal_approx(float(view.x), float(entering.x)) and view.facing == "north", "they turn up the street to the door: %s facing %s" % [view.x, view.facing])
	# Mid-walk saves load.
	var restored := Session.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(session.save_data()))), "a save taken mid-walk loads")
	session.advance(1.0 / speed + 0.1)
	var after := session._customers().filter(func(c): return c.id == entering.id)
	check(not after.is_empty() and not after[0].has("street_walk"), "the walk ends on the tile inside the door")
	var exits := 0
	var departed := 0
	var worst := 0.0
	var leaving := {}
	# Small steps: a guest moves at most 0.125 tiles a step, well under a jump.
	for i in range(12000):
		for event in session.advance(0.05):
			if event.type == "departed": departed += 1
		for c in session._customers():
			if c.phase == "leaving" and not c.has("street_walk"): leaving[c.id] = Vector2(float(c.x), float(c.y))
			elif c.get("street_walk", {}).get("direction") == "exit":
				exits += 1
				if leaving.has(c.id): worst = maxf(worst, leaving[c.id].distance_to(Vector2(float(c.x), float(c.y)))); leaving.erase(c.id)
		if departed >= 2: break
	check(departed >= 1 and exits > 0, "leaving guests walk out onto the street before they go: %d departed" % departed)
	check(worst < 0.2, "a leaving guest reaches the door's centre before stepping out, with no jump: %.2f tiles" % worst)
	# The one-tile door: arriving and leaving guests never walk through each other.
	var busy := room_session()
	var door := Vector2(float(busy._configuration.floor.entrance.x), float(busy._configuration.floor.entrance.y))
	var clashes := 0
	var waits := 0
	for i in range(6000):
		busy.advance(0.05)
		var outside: Array = busy.snapshot().customers.filter(func(c): return float(c.y) > door.y + 0.3)
		for a in outside.size():
			for b in range(a + 1, outside.size()):
				if Vector2(float(outside[a].x), float(outside[a].y)).distance_to(Vector2(float(outside[b].x), float(outside[b].y))) < 0.5: clashes += 1
		waits += busy._customers().filter(func(c): return c.get("street_walk", {}).get("held", false)).size()
	check(clashes == 0, "guests outside the door never overlap in 5 minutes: %d frames" % clashes)
	check(waits > 0, "guests do wait their turn at the door")
	var west := Session.new_session(7, {"room": {"door": "W5"}})
	check(GuestRoom.outward(west._configuration.room) == Vector2.LEFT, "a west door walks guests out to the west")
	check(not GuestRoom.street_walks({"door": "N3"}), "a north door has no street walk")

## A room with only the far stool (seat-1, top left) and a guest walking up the
## east corridor towards it.
func far_stool_walker() -> Array:
	var session := room_session()
	session._state.coins = 10000
	for id in ["seat-2", "seat-3", "seat-4"]: session.command({"type": "editor_remove", "id": id})
	for i in range(2000):
		session.advance(0.05)
		for c in session._customers():
			if c.phase == "walking" and not c.has("street_walk") and float(c.x) >= 5.5 and float(c.y) >= 7.5: return [session, c.id]
	return [session, ""]

func _route_has(customer: Dictionary, cell: Vector2i) -> bool:
	return customer.path.any(func(p): return Vector2i(int(p.x), int(p.y)) == cell)

## Belt laid or taken up re-routes guests like any other edit (user, 2026-12-25:
## a belt tile laid in a walking guest's way left them stuck).
func belt_edits_reroute_guests() -> void:
	var found := far_stool_walker()
	var session: Session = found[0]
	var id: String = found[1]
	if id == "": return
	# Room tile (5,3) is the way up beside the loop; find the belt next to it.
	var line := session.room_line(true)
	var laid := {"ok": false}
	var at := Vector2i.ZERO
	for point in session._customer_by_id(id).path.slice(int(session._customer_by_id(id).path_index) + 1):
		var cell := Vector2i(int(point.x), int(point.y))
		var tile := Vector2i(cell.x, cell.y - int(session._configuration.floor.get("backdrop_rows", 0)))
		for k in line.belts:
			if absi(Kitchen.xy(k).x - tile.x) + absi(Kitchen.xy(k).y - tile.y) != 1: continue
			laid = session.command({"type": "editor_belt_draw", "from": k, "to": Kitchen.key(tile.x, tile.y)})
			if laid.ok: at = cell; break
		if laid.ok: break
	check(laid.ok, "belt goes down in a walking guest's way: %s" % laid)
	var guest := session._customer_by_id(id)
	check(not _route_has(guest, at), "they take another way at once: %s" % [guest.path])
	check(Session.new().restore(JSON.parse_string(JSON.stringify(session.save_data()))), "and the save still loads")
	for i in range(1200):
		session.advance(0.05)
		guest = session._customer_by_id(id)
		if guest.is_empty() or guest.phase != "walking" and guest.phase != "leaving": break
	check(guest.is_empty() or guest.phase in ["waiting", "eating"] or guest.has("street_walk"), "they sit down or leave, never stuck: %s" % guest.get("phase", ""))

## Every belt step a player could lay or take up, at many moments of a visit:
## the save stays valid and no walking guest stops moving.
func belt_never_strands_a_guest() -> void:
	var edits := 0
	var bad: Array = []
	var session: Session = far_stool_walker()[0]
	for moment in 40:
		for i in 7: session.advance(0.05)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(session.save_data()))
		if not session._customers().any(func(c): return c.phase in ["walking", "leaving"] and not c.has("street_walk")): continue
		var line := session.room_line(true)
		var requests: Array = []
		for k in line.belts:
			requests.append({"type": "editor_belt_erase", "tile": k})
			for side in Kitchen.VEC:
				var to: Vector2i = Kitchen.xy(k) + Kitchen.VEC[side]
				if Kitchen.inside(to) and not line.belts.has(Kitchen.key(to.x, to.y)): requests.append({"type": "editor_belt_draw", "from": k, "to": Kitchen.key(to.x, to.y)})
		for request in requests:
			var trial := Session.new()
			trial.restore(saved)
			if not trial.command(request).ok: continue
			edits += 1
			if not Session.new().restore(JSON.parse_string(JSON.stringify(trial.save_data()))): bad.append(["save", request]); continue
			var walkers: Array = trial._customers().filter(func(c): return c.phase in ["walking", "leaving"] and not c.has("street_walk")).map(func(c): return [c.id, Vector2(float(c.x), float(c.y))])
			for i in 40: trial.advance(0.05)
			for walker in walkers:
				var c := trial._customer_by_id(walker[0])
				if not c.is_empty() and c.phase in ["walking", "leaving"] and c.visual_phase == "walk" and not c.has("street_walk") and walker[1].distance_to(Vector2(float(c.x), float(c.y))) < 0.05 and not c.path.is_empty(): bad.append(["stuck", request, c.x, c.y, c.path])
	check(edits > 50 and bad.is_empty(), "no belt edit strands a guest or spoils the save (%d edits): %s" % [edits, bad.slice(0, 3)])

## Placement is never refused for blocking the way (#107): unreachable pieces
## are the player's choice. Guests already walking find a new route, or leave.
func edits_reroute_guests() -> void:
	var found := far_stool_walker()
	var session: Session = found[0]
	var id: String = found[1]
	check(id != "", "a guest walks up the east corridor to the far stool")
	if id == "": return
	check(_route_has(session._customer_by_id(id), Vector2i(5, 4)), "their route crosses (5,4)")
	var placed := session.command({"type": "editor_place", "inventory_id": "crate-wood", "x": 5, "y": 4})
	check(placed.ok, "a crate goes down in their path: %s" % placed)
	var guest := session._customer_by_id(id)
	check(guest.phase == "walking" and guest.navigation_mode == "goal" and not _route_has(guest, Vector2i(5, 4)), "they find a new route around it: %s" % [guest.path])
	for i in range(400):
		session.advance(0.05)
		if session._customer_by_id(id).phase != "walking": break
	guest = session._customer_by_id(id)
	check(guest.phase == "waiting" and guest.seat_id == "seat-1", "and still sit down: %s" % guest.phase)

	found = far_stool_walker()
	session = found[0]
	id = found[1]
	if id == "": return
	var blocking := session.command({"type": "editor_place", "inventory_id": "crate-wood", "x": 6, "y": 6})
	check(blocking.ok, "a crate that cuts off the top row is not refused: %s" % blocking)
	check(not session._seat_reachable(session._object_by_id("seat-1")), "the far stool is now unreachable")
	guest = session._customer_by_id(id)
	check(guest.phase == "leaving" and guest.departure_reason == "seat_unreachable", "the cut-off guest gives up and heads for the door: %s %s" % [guest.phase, guest.departure_reason])
	check(session.command({"type": "editor_remove", "id": blocking.id}).ok and session._seat_reachable(session._object_by_id("seat-1")), "removing the crate opens the way again")

