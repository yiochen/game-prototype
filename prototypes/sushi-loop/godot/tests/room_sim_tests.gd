extends SceneTree
## Whole-restaurant simulation and time away (#87): every guest room is its own
## world on one fixed tick, only the open one is shown, and time away is a
## settling run of a throwaway copy.
const Session = preload("res://scripts/session.gd")
const Away = preload("res://scripts/features/away.gd")
const Rooms = preload("res://tests/rooms_helper.gd")
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	open_room_independence()
	build_demolish_enter()
	frame_cap()
	save_round_trip()
	fill_cheat()
	coarse_step()
	credit_accuracy()
	away_commands()
	print("Room simulation: %s checks, %s failures" % [count, failures.size()])
	quit(0 if failures.is_empty() else 1)

func game(rooms: int, fill := true) -> Session:
	var session := Session.new_session(87, {"workshop": "open"})
	Rooms.build(session, rooms, fill)
	return session

## A room's own world, as compared between sessions.
func world(session: Session, key: String) -> String:
	var name := Session.ROOM_WORLD_PREFIX + key
	if key == session.open_room(): session._park_room()
	var text := JSON.stringify([session._store.table(name, "layout"), session._store.table(name, "customer"), session._store.table(name, Session.ROOM_STATE)])
	if key == session.open_room(): session._bind_open()
	return text

func totals(session: Session) -> Dictionary:
	var result := {}
	var view: Dictionary = session.snapshot().rooms
	for key in view: result[key] = int(view[key].total)
	return result

func run_for(session: Session, seconds: float, frame := 0.25) -> void:
	for i in roundi(seconds / frame): session.advance(frame)

func open_room_independence() -> void:
	var shown := game(2)
	var hidden := game(2)
	check(shown.room_keys().size() == 2 and shown.room_keys() == hidden.room_keys(), "two filled rooms: %s" % [shown.room_keys()])
	# keys[0] is open in the first game; the second game shows keys[1].
	var keys := [shown.open_room()] + shown.room_keys().filter(func(key): return key != shown.open_room())
	check(hidden.command({"type": "room_enter", "room": keys[1]}).ok and hidden.open_room() == keys[1], "the second game shows the other room")
	run_for(shown, 240.0)
	run_for(hidden, 240.0)
	var a := totals(shown)
	var b := totals(hidden)
	check(a[keys[0]] > 0 and a[keys[1]] > 0, "both rooms earn: %s" % [a])
	check(a == b, "each room earns exactly the same open or not (%s vs %s)" % [a, b])
	check(world(shown, keys[0]) == world(hidden, keys[0]) and world(shown, keys[1]) == world(hidden, keys[1]), "and every guest, plate and seat matches")
	# Only the open room's events reach the screen; the others are kept for #88's bubbles.
	check(int(shown.snapshot().rooms[keys[1]].events) > 0 and int(shown.snapshot().rooms[keys[0]].events) == 0, "the other room keeps its own events; the open room's go to the screen")
	# #90: a guest room has no Edit pause; the palette is out while it runs.
	var before := totals(shown)
	var open_world := world(shown, keys[0])
	check(shown.command({"type": "set_mode", "mode": "edit"}).ok, "the palette opens in the open room")
	run_for(shown, 60.0)
	var after := totals(shown)
	check(world(shown, keys[0]) != open_world, "the room keeps running with the palette out")
	check(after[keys[1]] > before[keys[1]], "other rooms keep earning while one is edited (%d > %d)" % [after[keys[1]], before[keys[1]]])

func build_demolish_enter() -> void:
	var plain := game(2)
	var busy := game(2)
	var keys := plain.room_keys()
	run_for(plain, 60.0)
	run_for(busy, 60.0)
	# The busy game builds a third room, enters it, demolishes it and comes back.
	var third := Rooms.build(busy, 3, true)
	var added: String = third.filter(func(key): return not key in keys)[0]
	run_for(plain, 60.0)
	run_for(busy, 60.0)
	check(busy.command({"type": "room_enter", "room": added}).ok, "enter the new room")
	run_for(plain, 60.0)
	run_for(busy, 60.0)
	check(not busy.command({"type": "grid_demolish", "c": Session.Grid.cell(added).x, "r": Session.Grid.cell(added).y}).ok, "the open room cannot be demolished")
	check(busy.command({"type": "room_enter", "room": keys[0]}).ok, "go back")
	var cell := Session.Grid.cell(added)
	check(busy.command({"type": "grid_demolish", "c": cell.x, "r": cell.y}).ok and busy.room_keys() == keys, "demolish drops the room's world")
	check(not Session._room_world_keys(busy._store).has(added), "no world is left behind")
	run_for(plain, 60.0)
	run_for(busy, 60.0)
	var a := totals(plain)
	var b := totals(busy)
	check(a == b, "building, entering and demolishing another room never changes these rooms' earnings (%s vs %s)" % [a, b])
	check(world(plain, keys[0]) == world(busy, keys[0]) and world(plain, keys[1]) == world(busy, keys[1]), "or their guests")
	# A newly built room starts as the starting layout, its own world.
	var fresh := game(1, false)
	Rooms.build(fresh, 2, false)
	var made: String = fresh.room_keys().filter(func(key): return key != fresh.open_room())[0]
	var start := JSON.stringify(fresh._store.table(Session.ROOM_WORLD_PREFIX + made, "layout").keys())
	fresh._park_room()
	check(start == JSON.stringify(fresh._store.table(Session.ROOM_WORLD_PREFIX + fresh.open_room(), "layout").keys()), "a new room starts with the starting layout")
	fresh._bind_open()

func frame_cap() -> void:
	var session := game(2)
	var step := float(session._configuration.service.step_seconds)
	session.advance(0.0)
	var index := int(session._state.step_index)
	session.advance(10.0, 6)
	check(int(session._state.step_index) == index + 6, "a long frame runs at most 6 steps (%d)" % [int(session._state.step_index) - index])
	check(session._remainder == 0.0, "and drops the rest")
	session.advance(step * 2.5, 6)
	check(int(session._state.step_index) == index + 8 and absf(session._remainder - step * 0.5) < 0.000001, "a short frame keeps its fraction")

func save_round_trip() -> void:
	var session := game(3)
	run_for(session, 90.0)
	session.command({"type": "room_enter", "room": session.room_keys()[2]})
	var data: Dictionary = JSON.parse_string(JSON.stringify(session.save_data()))
	check(int(data.version) == Session.SAVE_VERSION and Session.SAVE_VERSION == 15, "the save version is 15 (kitchen machines)")
	var copy := Session.new()
	check(copy.restore(data), "a three-room game saves and loads")
	check(copy.room_keys() == session.room_keys() and copy.open_room() == session.open_room(), "rooms and the open room survive")
	run_for(session, 60.0)
	run_for(copy, 60.0)
	for key in session.room_keys():
		check(world(session, key) == world(copy, key), "room %s runs on identically after a reopen" % key)
	var bad: Dictionary = data.duplicate(true)
	bad = GameSession.flat_view(bad)
	bad.state.open_room = "9,9"
	check(not Session.new().restore(bad), "an open room without a world is rejected")

func fill_cheat() -> void:
	var session := game(1, false)
	var key := session.open_room()
	var seats := int(session.snapshot().rooms[key].seats)
	var filled := session.command({"type": "room_cheat_fill", "room": key})
	check(filled.ok and int(session.snapshot().rooms[key].seats) > seats, "DEV · Fill room adds stools (%d → %d)" % [seats, int(session.snapshot().rooms[key].seats)])
	var copy := Session.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(session.save_data()))), "a filled room still saves and loads")

func settle(session: Session, options := {}) -> Dictionary:
	var job := session.settle_begin(options)
	session.settle_work(job)
	return job

func coarse_step() -> void:
	var session := game(3)
	run_for(session, 120.0)
	var coarse := settle(session)
	var normal := settle(session, {"step": 0.0})
	var gap := absf(float(coarse.rate) - float(normal.rate)) / maxf(1.0, float(normal.rate))
	print("coarse $%.1f/min vs normal $%.1f/min (%.1f%%), settle %d ms vs %d ms" % [coarse.rate, normal.rate, gap * 100.0, coarse.ms, normal.ms])
	check(float(normal.rate) > 0.0 and gap <= 0.05, "the 0.25 s step earns within 5%% of the normal step (%.1f%%)" % [gap * 100.0])

## The away credit against a full simulation of the same time at the normal step.
func credit_accuracy() -> void:
	for rooms in [1, 3, 6]:
		var session := game(rooms)
		# Rooms left running for a while, as a player leaves them.
		run_for(session, 600.0, 0.5)
		var job := settle(session)
		for seconds in [1800.0, 7200.0]:
			var credit := Away.credit_for(float(job.rate), seconds)
			var full := session.copy_for_simulation()
			var step := float(full._configuration.service.step_seconds)
			var before := full.sales_cash()
			var began := Time.get_ticks_msec()
			full.run_steps(roundi(seconds / step))
			var actual := full.sales_cash() - before
			var gap := absf(credit - actual) / maxf(1.0, float(actual))
			print("%d rooms, %d min: credit $%d vs full $%d (%.1f%%); settle %d ms, full %d ms" % [rooms, int(seconds / 60.0), credit, actual, gap * 100.0, job.ms, Time.get_ticks_msec() - began])
			check(actual > 0 and gap <= 0.10, "%d rooms, %d min: the credit is within 10%% of a full simulation (%d vs %d)" % [rooms, int(seconds / 60.0), credit, actual])

func away_commands() -> void:
	var session := game(2)
	run_for(session, 120.0)
	var saved := JSON.stringify(session.save_data())
	var coins := int(session._state.coins)
	var job := settle(session)
	check(JSON.stringify(session.save_data()) == saved, "a settling run leaves the rooms exactly as they were")
	var credit := session.command({"type": "away_credit", "seconds": 1800.0})
	check(credit.ok and int(credit.amount) == Away.credit_for(float(job.rate), 1800.0) and int(session._state.coins) == coins + int(credit.amount), "a frame gap credits rate × time: $%s" % credit.get("amount"))
	check(session.away_report.amount == credit.amount and absf(float(session.away_report.minutes) - 30.0) < 0.0001, "the report keeps the last credit")
	check(not session.command({"type": "away_credit", "seconds": -1.0}).ok, "negative time is refused")
	# A dive freezes the rooms; the return credits a settling run of them.
	var frozen := [world(session, session.room_keys()[0]), world(session, session.room_keys()[1])]
	check(session.command({"type": "expedition_start", "now": 1000.0, "seed": 7}).ok, "a dive starts")
	run_for(session, 30.0)
	check([world(session, session.room_keys()[0]), world(session, session.room_keys()[1])] == frozen, "every room is frozen during the dive")
	check(not session.command({"type": "away_credit", "seconds": 60.0}).ok, "no frame-gap credit while away is open")
	session.command({"type": "expedition_pause"})
	var ended: Dictionary = session.command({"type": "expedition_give_up", "now": 1600.0})
	session.command({"type": "expedition_acknowledge", "id": ended.result.id})
	var expected := Away.credit_for(float(settle(session).rate), 600.0)
	var resumed := session.command({"type": "away_resume", "now": 1600.0})
	check(resumed.ok and int(resumed.amount) == expected and expected > 0, "the return credits the dive the same way (%s vs %d)" % [resumed.get("amount"), expected])
