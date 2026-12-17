extends SceneTree
## Seats that keep a direction (#108, #109), headless: footprints and turning,
## the touch-the-belt rule, reach-only eating, every chair a seat for one guest
## entering through its own entrances, unreachable chairs left empty, and saves. The room (world cells): loop x 1..5, y 5..7; the door
## (3,9); the top row of floor above the loop is y 4.
const Session = preload("res://scripts/session.gd")
const Seats = preload("res://scripts/features/seats.gd")
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	footprints_turn()
	placing_without_the_belt()
	best_placements()
	turning_any_way()
	reach_only_eating()
	solo_guests_use_single_seats()
	chairs_seat_one_guest_each()
	blocked_entrance_closes_its_chair()
	booth_guests_enter_from_their_ends()
	unreachable_seat_unused()
	snapshot_overlay()
	seat_save_round_trip()
	print("seats_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

## A room with no starting stools and plenty of cash.
func empty_room(seed := 7) -> Session:
	var session := Session.new_session(seed, {})
	session._state.coins = 100000
	for seat in session._objects().filter(func(o): return o.kind == "seat"):
		session.command({"type": "editor_remove", "id": seat.id})
	session._state.coins = 100000
	return session

func place(session: Session, good: String, x: int, y: int, facing: String) -> Dictionary:
	return session.command({"type": "editor_place", "inventory_id": good, "x": x, "y": y, "facing": facing})

func cells(list: Array) -> Array:
	return list.map(func(c): return [c.x, c.y])

func footprints_turn() -> void:
	var glass := {"kind": "seat", "inventory_id": "glass-room", "x": 2, "y": 4, "facing": "south"}
	check(cells(Seats.tiles(glass)) == [[2, 4], [3, 4]], "a south glass room is 2x1: %s" % [cells(Seats.tiles(glass))])
	var chairs := Seats.chairs(glass)
	check(chairs[0].cell == Vector2i(2, 4) and chairs[0].enter == ["W"] and chairs[1].enter == ["E"], "its left chair enters from the west, the right from the east")
	check(Seats.ways(glass, 0).map(func(w): return w.side) == ["W"] and Seats.ways(glass, 1).map(func(w): return w.side) == ["E"], "each glass room chair has its own entrance")
	glass.facing = "north"
	chairs = Seats.chairs(glass)
	check(chairs[0].cell == Vector2i(3, 4) and chairs[0].faces == "N" and chairs[0].reach == ["N"] and chairs[0].enter == ["E"], "turned north, chair 0 is on the right and enters from the east: %s" % [chairs[0]])
	var booth := {"kind": "seat", "inventory_id": "booth", "x": 2, "y": 4, "facing": "east"}
	check(cells(Seats.tiles(booth)) == [[2, 4], [2, 5], [2, 6]], "an east booth is 1x3")
	chairs = Seats.chairs(booth)
	check(chairs[0].cell == Vector2i(2, 6) and chairs[1].cell == Vector2i(2, 4), "its chairs sit at the ends: %s %s" % [chairs[0].cell, chairs[1].cell])
	check(chairs[0].faces == "N" and chairs[1].faces == "S", "facing each other")
	check(chairs[0].reach.has("E") and chairs[0].reach.has("W"), "reaching across the sides")
	var cage := {"kind": "seat", "inventory_id": "bird-cage", "x": 3, "y": 4, "facing": "south"}
	check(Seats.chairs(cage)[0].reach == ["S"], "the bird cage reaches only the tile in front")
	var sides: Array = Seats.chairs(cage)[0].enter.duplicate(); sides.sort()
	check(sides == ["E", "N", "W"], "the bird cage is entered from both sides and the back: %s" % [sides])

## A seat may go anywhere and face any way (user, 2026-12-16); one that reaches
## no belt is placed but never sent a guest.
func placing_without_the_belt() -> void:
	var session := empty_room()
	var far := place(session, "stool-plain", 3, 3, "south")
	check(far.ok, "a stool away from the belt is placed: %s" % far)
	var away := place(session, "bird-cage", 2, 4, "north")
	check(away.ok, "a bird cage turned away from the belt is placed: %s" % away)
	check(session._reached_belts(session._object_by_id(away.id), 0).is_empty(), "and reaches no belt")
	run_until(session, 60.0, func(): return false)
	check(session._customers().all(func(c): return c.seat_id != far.id and c.seat_id != away.id), "no guest is sent to a seat that reaches no belt")
	session.command({"type": "editor_remove", "id": far.id})
	session.command({"type": "editor_remove", "id": away.id})
	for c in session._customers(): session._store.remove_row(session._world, "customer", str(c.id))
	stool_entrances()

func best_placements() -> void:
	var session := empty_room()
	check(session.best_placement("bird-cage", Vector2i(4, 4)).facing == "south", "a bird cage dropped above the belt faces it")
	check(session.best_placement("stool-plain", Vector2i(3, 4)).facing == "south", "a stool dropped above the belt faces it")
	check(session.best_placement("bird-cage", Vector2i(4, 8)).facing == "north", "a bird cage dropped below the belt faces it")
	var booth := session.best_placement("booth", Vector2i(2, 8))
	check(booth == {"x": 1, "y": 8, "facing": "south"}, "a booth dropped below the belt lies along it, centred on the finger: %s" % booth)
	var glass := session.best_placement("glass-room", Vector2i(4, 4))
	check(glass == {"x": 4, "y": 4, "facing": "south"}, "a glass room's finger is its left chair: %s" % glass)
	var placed := place(session, "glass-room", 4, 4, "south")
	check(placed.ok, "a glass room above the belt is placed: %s" % placed)
	check(session._object_at(Vector2i(5, 4)).get("id") == placed.id, "its second tile is taken too")
	check(place(session, "stool-plain", 5, 4, "south").reason == "occupied", "nothing goes on a seat's other tile")
	var sold := session.command({"type": "editor_remove", "id": placed.id})
	check(sold.ok and int(sold.cash) == 420, "a glass room sells back for its own price: %s" % sold)

func turning_any_way() -> void:
	var session := empty_room()
	var cage := place(session, "bird-cage", 3, 4, "south")
	var turned := session.command({"type": "editor_rotate", "id": cage.id})
	check(turned.ok and session._object_by_id(cage.id).facing != "south", "a bird cage can turn away from the belt: %s" % turned)
	var booth := place(session, "booth", 2, 8, "south")
	check(booth.ok, "a booth below the belt: %s" % booth)
	var spun := session.command({"type": "editor_rotate", "id": booth.id})
	var object := session._object_by_id(booth.id)
	check(spun.ok and object.facing == "north" and int(object.x) == 2 and int(object.y) == 8, "an upright booth can't fit, so it turns round to north in place: %s" % object)

## A stool is entered from its sides and front, never over its back (user, 2026-12-16).
func stool_entrances() -> void:
	var sides: Array = Seats.chairs({"kind": "seat", "inventory_id": "stool-plain", "x": 3, "y": 4, "facing": "south"})[0].enter.duplicate()
	sides.sort()
	check(sides == ["E", "S", "W"], "a stool has no entrance behind its back: %s" % [sides])

## Guests take plates only from tiles their chair reaches (#109).
func reach_only_eating() -> void:
	var session := empty_room()
	session._state.entrance_open = false
	var cage := place(session, "bird-cage", 3, 4, "south")
	var guest := seated_guest(session, cage.id)
	var side := session._object_at(Vector2i(4, 5))
	side.dish = {"id": "dish-990", "recipe_id": "market_nigiri"}
	side.travel_elapsed = 0.0
	_hold_belts(session)
	session.advance(0.05)
	check(session._customer_by_id(guest).phase == "waiting", "a bird cage guest leaves a plate beside the tile in front")
	var front := session._object_at(Vector2i(3, 5))
	front.dish = {"id": "dish-991", "recipe_id": "market_nigiri"}
	session.advance(0.05)
	check(session._customer_by_id(guest).phase == "eating", "and takes the one in front")
	var stool_session := empty_room()
	stool_session._state.entrance_open = false
	var stool := place(stool_session, "stool-plain", 3, 4, "east")
	guest = seated_guest(stool_session, stool.id)
	_hold_belts(stool_session)
	var under := stool_session._object_at(Vector2i(3, 5))
	under.dish = {"id": "dish-992", "recipe_id": "market_nigiri"}
	under.travel_elapsed = 0.0
	stool_session.advance(0.05)
	check(stool_session._customer_by_id(guest).phase == "eating", "a side-on stool takes the plate at its side: %s" % stool_session._customer_by_id(guest).phase)

## Stop plates moving so a test places them by hand.
func _hold_belts(session: Session) -> void:
	session._configuration.service.belt_seconds_per_cell = 1000000.0
	session._configuration.room.market.per_minute = 0.0001
	for o in session._objects():
		if o.kind == "belt":
			o.dish = null
			o.travel_elapsed = 0.0

## Seats one guest in `seat_id`'s chair 0, as a test fixture.
func seated_guest(session: Session, seat_id: String, chair := 0) -> String:
	var id := "customer-%s" % session._state.next_customer_id
	session._state.next_customer_id += 1
	var guest := {"id": id, "x": 0.0, "y": 0.0, "seat_id": "", "phase": "waiting", "path": [], "path_index": 0, "meal_dish": null, "meal_elapsed": 0.0, "appearance": 0, "facing": "south", "visual_phase": "seated-wait", "visual_elapsed": 0.0}
	session._new_visit_fields(guest)
	session._initialize_navigation(guest, Vector2.ZERO)
	guest.preferred_recipe_id = "market_nigiri"
	guest.preference_phase = "complete"
	guest.first_dish_received = true
	session._store.set_row(session._world, "customer", id, guest)
	session._seat_customer(session._customer_by_id(id), session._object_by_id(seat_id), chair)
	return id

func run_until(session: Session, seconds: float, done: Callable) -> bool:
	for i in int(seconds / 0.05):
		session.advance(0.05)
		if done.call(): return true
	return false

## #108: solo guests sit on a stool or in a bird cage, eat and leave.
func solo_guests_use_single_seats() -> void:
	var session := empty_room()
	var cage := place(session, "bird-cage", 3, 4, "south")
	check(cage.ok, "a bird cage above the belt")
	var served := run_until(session, 120.0, func(): return int(session._state.stats.sales) >= 2)
	check(served, "a guest sits in the bird cage and eats: %d sales" % session._state.stats.sales)
	var left := run_until(session, 120.0, func(): return session._customers().any(func(c): return c.phase == "leaving" and c.departure_reason == "satisfied"))
	check(left, "and leaves full")

## #109: every chair is a seat for one. Two solo guests share a glass room,
## each on their own chair, each stepping in through their own entrance.
func chairs_seat_one_guest_each() -> void:
	var session := empty_room(11)
	var glass := place(session, "glass-room", 3, 4, "south")
	check(glass.ok, "a glass room above the belt: %s" % glass)
	var seen := {"cells": {}}
	var both := run_until(session, 90.0, func():
		for c in session._customers():
			if c.seat_id == glass.id and c.phase == "walking": seen.cells[c.id] = seen.cells.get(c.id, []) + [Vector2i(roundi(c.x), roundi(c.y))]
		return session._customers().filter(func(c): return c.seat_id == glass.id and c.phase in ["waiting", "eating"]).size() == 2)
	check(both, "two solo guests sit in the glass room")
	var guests := session._customers().filter(func(c): return c.seat_id == glass.id)
	check(guests.size() == 2 and guests[0].chair != guests[1].chair, "one guest per chair")
	var chairs := Seats.chairs(session._object_by_id(glass.id))
	for c in guests:
		var other: Vector2i = chairs[1 - int(c.chair)].cell
		check(not seen.cells.get(c.id, []).has(other), "%s never passes through the other chair" % c.id)
		check(Vector2i(roundi(c.x), roundi(c.y)) == chairs[int(c.chair)].cell, "%s sits on their own chair" % c.id)
	# One leaves on their own; the other keeps eating.
	guests[0].waiting_elapsed = 1000.0
	guests[0].phase = "waiting"
	guests[0].meal_dish = null
	run_until(session, 1.0, func(): return guests[0].phase == "leaving")
	check(guests[0].phase == "leaving" and guests[1].phase in ["waiting", "eating"], "one guest leaves without the other")

## A blocked entrance closes only its own chair: guests never come in through
## the other chair.
func blocked_entrance_closes_its_chair() -> void:
	var session := empty_room(5)
	var glass := place(session, "glass-room", 2, 4, "south")
	place(session, "crate-wood", 1, 4, "south")
	var seat := session._object_by_id(glass.id)
	check(not session._seat_reachable(seat, 0) and session._seat_reachable(seat, 1), "only the right chair has a way in")
	run_until(session, 90.0, func(): return false)
	check(session._customers().all(func(c): return c.seat_id != glass.id or int(c.chair) == 1), "nobody is sent to the blocked chair")
	check(session._customers().any(func(c): return c.seat_id == glass.id and int(c.chair) == 1), "the open chair is used")

func booth_guests_enter_from_their_ends() -> void:
	var session := empty_room(9)
	var booth := place(session, "booth", 2, 8, "south")
	check(booth.ok, "a booth below the belt: %s" % booth)
	var seated := run_until(session, 90.0, func(): return session._customers().filter(func(c): return c.seat_id == booth.id and c.phase in ["waiting", "eating"]).size() == 2)
	check(seated, "two guests sit at the booth")
	var faces := session._customers().filter(func(c): return c.seat_id == booth.id).map(func(c): return c.facing)
	faces.sort()
	check(faces == ["east", "west"], "facing each other: %s" % [faces])

## A seat nobody can walk into is placed (#107) but never used.
func unreachable_seat_unused() -> void:
	var session := empty_room(3)
	var glass := place(session, "glass-room", 2, 4, "south")
	check(place(session, "crate-wood", 1, 4, "south").ok, "a crate blocks the left chair's entrance")
	check(place(session, "crate-wood", 4, 4, "south").ok, "a crate blocks the right chair's entrance")
	check(not session._seat_reachable(session._object_by_id(glass.id)), "the glass room has no way in")
	run_until(session, 40.0, func(): return false)
	check(session._customers().all(func(c): return c.seat_id != glass.id), "no guest is sent to it")

func snapshot_overlay() -> void:
	var session := empty_room()
	session._state.mode = "edit"
	var glass := place(session, "glass-room", 2, 4, "south")
	place(session, "crate-wood", 1, 4, "south")
	var snap := session.snapshot()
	var view: Dictionary = snap.objects.filter(func(o): return o.id == glass.id)[0]
	check(view.tiles.size() == 2 and view.chairs.size() == 2, "the snapshot lists the seat's tiles and chairs")
	check(not view.chairs[0].entrances[0].open and view.chairs[1].entrances[0].open, "the left entrance is blocked, the right is open")
	check(not view.chairs[0].way_in and view.chairs[1].way_in, "the left chair has no way in; the right one has")
	check(view.chairs[0].reach[0].belt_id != "", "each chair's reach names its belt tile")
	var rails := {}
	for o in snap.objects:
		if o.kind == "belt" and not o.open_rails.is_empty(): rails[Vector2i(int(o.x), int(o.y))] = o.open_rails
	check(rails.get(Vector2i(2, 5)) == ["N"] and rails.get(Vector2i(3, 5)) == ["N"], "the belt opens its north rail under each chair: %s" % [rails])

func seat_save_round_trip() -> void:
	var session := empty_room(5)
	place(session, "glass-room", 2, 4, "south")
	var checked := 0
	for i in 1200:
		session.advance(0.05)
		if i % 20 == 0 and session._customers().any(func(c): return c.seat_id != "" and c.phase in ["walking", "leaving"]):
			var copy := Session.new()
			if copy.restore(JSON.parse_string(JSON.stringify(session.save_data()))): checked += 1
			else: check(false, "a save with a guest mid-route restores (step %d)" % i); return
	check(checked > 0, "saves with guests in motion restore: %d" % checked)
