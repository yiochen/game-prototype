extends SceneTree
## Pipes between rooms (#93), headless: arrivals, drops and their signal, chained guest
## rooms, circles, mastery, ruined plates, changing pipes, frame timing, saves, time away.
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Pipes = preload("res://scripts/features/pipes.gd")
const Help = preload("res://tests/pipes_helper.gd")
const START := "2,3"
const COOK := "2,2"   # 3 in, 2 out, beside the start room
const FAR := "3,3"    # 2 in, 1 out
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	plates_arrive()
	a_taken_inlet_drops()
	unjoined_inlets_drop()
	chained_rooms()
	a_circle_runs()
	mastery_counts_kitchens_only()
	ruined_plates_stay_out()
	changing_a_pipe_loses_its_plates()
	frame_timing_changes_nothing()
	saves()
	time_away()
	print("pipes_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

## A salmon line piped from COOK's first outlet into the start room.
func cooking(linked := true) -> Session:
	var s := Session.new_session(5, {})
	Help.build(s, COOK, "kitchen")
	var outlets: Array = s._state.kitchens[COOK].connectors.filter(func(c): return c.kind == "out")
	check(Help.line(s, COOK, 0, int(outlets[0].id), "salmon"), "a salmon line")
	if linked: check(Help.link(s, COOK, 0, START).ok, "link")
	return s

func run_for(s: Session, seconds: float, step := 0.25) -> Array:
	var events: Array = []
	for i in roundi(seconds / step): events.append_array(s.advance(step))
	return events

func of_type(events: Array, type: String) -> Array: return events.filter(func(e): return e.type == type)

func plates_arrive() -> void:
	var s := cooking()
	var events := run_for(s, 60.0)
	var piped := of_type(events, "plate_in").filter(func(e): return e.source == "piped")
	check(piped.size() > 5, "piped plates arrive: %d" % piped.size())
	check(of_type(events, "plate_in").all(func(e): return e.source == "piped"), "a room with a pipe gets no market plates")
	var sales := of_type(events, "sale")
	check(not sales.is_empty() and sales.all(func(e): return e.recipe_id == "salmon" and e.price == 1), "guests pay the plate's own value: %d" % sales.size())
	var first: Dictionary = s._state.pipes.riding[0]
	check(is_equal_approx(float(first.due) - float(first.left), 1.2 + 1.5), "one plot's ride takes its time")
	check(int(s._state.kitchens[COOK].cleared) == 0 or int(s._state.kitchens[COOK].served) > 0, "the outlet serves")
	check(s.snapshot().objects.filter(func(o): return o.kind == "seat").any(func(o): return o.active), "seats are supplied by the pipe")

func a_taken_inlet_drops() -> void:
	var s := cooking()
	s._state.entrance_open = false
	s.pipe_events.clear()
	var events := run_for(s, 90.0)
	var dropped := of_type(events, "plate_dropped")
	check(dropped.size() > 5 and int(s._state.room.drops) == dropped.size(), "a full belt drops what arrives: %d" % dropped.size())
	check(s.pipe_events.size() > 0 and s.pipe_events[-1] == {"from": COOK, "outlet": 0, "to": START}, "the grid is told which pipe")
	check(s.snapshot().rooms[START].losing == [0], "the room's first inlet shows the warning")
	check(int(s._state.pipes.mastery) == 0, "a loose ingredient is no dish: no mastery (#94)")
	var line := int(s._state.kitchens[COOK].served)
	run_for(s, 10.0)
	check(int(s._state.kitchens[COOK].served) > line, "nothing backs up into the kitchen")
	check(Help.link(s, COOK, 0, "").ok, "take the pipe out")
	check(s.snapshot().rooms[START].losing.is_empty() and s._state.pipes.riding.is_empty(), "no pipe, no warning, no plates in it")

## The second pipe takes the second inlet, which no belt starts from in a new room.
func unjoined_inlets_drop() -> void:
	var s := cooking()
	s._state.entrance_open = false
	var outs: Array = s._state.kitchens[COOK].connectors.filter(func(c): return c.kind == "out")
	check(Help.line(s, COOK, 2, int(outs[1].id), "tuna"), "a second line")
	check(Help.link(s, COOK, 1, START).ok and s._state.grid.plots[COOK].outs[1].inlet == 1, "the second pipe takes inlet 2")
	run_for(s, 12.0)
	check(s.snapshot().rooms[START].losing.has(1), "with no belt from it, its plates drop")
	s.command({"type": "editor_layer", "layer": "belt"})
	check(s.command({"type": "editor_belt_draw", "from": 2, "to": "0,4"}).ok and s.command({"type": "editor_belt_draw", "from": "0,4", "to": "1,4"}).ok, "join inlet 2")
	var came := 0
	for e in run_for(s, 12.0): came += 1 if e.type == "plate_in" and e.hatch_id == "hatch-W4" else 0
	check(came > 0, "joined to the belt, it takes plates")

func chained_rooms() -> void:
	var s := cooking()
	Help.build(s, FAR, "guest")
	check(Help.open_outlet(s, START), "the start room's belt runs out")
	var before := run_for(s, 40.0)
	check(not of_type(before, "plate_returned").is_empty(), "with no pipe the outlet's plates go back")
	var returned := int(s._state.room.returned)
	check(Help.link(s, START, 0, FAR).ok, "pipe the guest room on")
	run_for(s, 60.0)
	check(int(s._state.room.returned) == returned, "piped, none go back")
	s.command({"type": "room_enter", "room": FAR})
	var events := run_for(s, 60.0)
	check(of_type(events, "plate_in").size() > 3 and of_type(events, "plate_in").all(func(e): return e.source == "piped"), "the far room lives on what is passed to it")
	check(of_type(events, "sale").any(func(e): return e.recipe_id == "salmon"), "and sells the kitchen's dish")

func a_circle_runs() -> void:
	var s := cooking()
	Help.build(s, FAR, "guest")
	check(Help.open_outlet(s, START) and Help.open_outlet(s, FAR), "both belts run out")
	check(Help.link(s, START, 0, FAR).ok and Help.link(s, FAR, 0, START).ok, "two guest rooms pipe in a circle")
	var most := 0
	var back := false
	for i in 120:
		run_for(s, 1.0)
		most = maxi(most, s._state.pipes.riding.size())
		back = back or s._state.pipes.riding.any(func(p): return p.from == FAR)
	check(most < 20, "nothing piles up: %d" % most)
	check(back, "plates come back round")

func mastery_counts_kitchens_only() -> void:
	var s := cooking(false)
	run_for(s, 20.0)
	check(int(s._state.pipes.mastery) == 0 and int(s._state.kitchens[COOK].cleared) > 0, "an outlet with no pipe only clears its plates")
	Help.build(s, FAR, "guest")
	Help.open_outlet(s, START)
	Help.link(s, START, 0, FAR)
	s._state.entrance_open = false
	var passed: Array = []
	for i in 60:
		run_for(s, 1.0)
		passed.append_array(s._state.pipes.riding)
	check(int(s._state.pipes.mastery) == 0 and not passed.is_empty(), "plates passed on by a guest room don't count")
	check(passed.all(func(p): return p.dish == "market_nigiri"), "market plates are passed on")
	var kitchen: Dictionary = s._state.kitchens[COOK]
	kitchen.plates.clear()
	Help.link(s, COOK, 0, START)
	for i in 800:
		for p in kitchen.plates.values(): p.on = ["rice", "salmon"]
		s.advance(0.05)
	check(int(s._state.room.drops) > 0, "some are dropped")
	check(int(s._state.pipes.mastery) == int(s._state.kitchens[COOK].served) and int(s._state.pipes.mastery) > 0, "each dish counts once, as it leaves its kitchen, dropped later or not")
	check(s.snapshot().pipes.mastery_part > 0.0, "the bar moves")

func ruined_plates_stay_out() -> void:
	var s := Session.new_session(5, {})
	Help.build(s, COOK, "kitchen")
	var kitchen: Dictionary = s._state.kitchens[COOK]
	var outlet: Dictionary = kitchen.connectors.filter(func(c): return c.kind == "out")[0]
	Help.line(s, COOK, 0, int(outlet.id), "salmon")
	Help.link(s, COOK, 0, START)
	for i in 200:
		for p in kitchen.plates.values(): p.on = ["salmon", "tuna"]
		s.advance(0.05)
	check(int(kitchen.cleared) > 0 and int(kitchen.served) == 0 and s._state.pipes.riding.is_empty() and int(s._state.pipes.mastery) == 0, "a ruined plate is thrown away at the outlet")

func changing_a_pipe_loses_its_plates() -> void:
	var s := cooking()
	Help.build(s, FAR, "guest")
	run_for(s, 20.0)
	check(not s._state.pipes.riding.is_empty(), "plates are riding")
	var coins := int(s._state.coins)
	check(Help.link(s, COOK, 0, FAR).ok and int(s._state.coins) == coins - 120, "two plots away cost two")
	check(s._state.pipes.riding.is_empty(), "the old pipe's plates are lost with it")
	coins = int(s._state.coins)
	check(Help.link(s, COOK, 0, START).ok and int(s._state.coins) == coins, "a paid pipe is free to go back to")
	run_for(s, 20.0)
	var riding: int = s._state.pipes.riding.size()
	check(Help.link(s, COOK, 0, START).ok and s._state.pipes.riding.size() == riding, "choosing the same room again changes nothing")
	check(s.command({"type": "grid_demolish", "c": 2, "r": 2}).ok and s._state.pipes.riding.is_empty(), "demolishing a kitchen takes its pipes")

## The same time in frames of any length, whichever room is open, gives the same game.
func frame_timing_changes_nothing() -> void:
	var saved: Array = []
	for step in [0.05, 0.3, 5.0]:
		var s := cooking()
		Help.build(s, FAR, "guest")
		Help.open_outlet(s, START); Help.open_outlet(s, FAR)
		Help.link(s, START, 0, FAR); Help.link(s, FAR, 0, START)
		s.run_steps(7)
		for i in roundi(60.0 / step): s.run_steps(roundi(step / 0.05))
		var data := s.save_data()
		saved.append(JSON.stringify([data.engine.slices.pipes, data.engine.slices.kitchens, data.engine.slices.core, data.engine.worlds]))
	check(saved[0] == saved[1] and saved[1] == saved[2], "one step, six steps or a hundred at a time")

func saves() -> void:
	var s := cooking()
	run_for(s, 21.3, 0.05)
	check(not s._state.pipes.riding.is_empty(), "saved with plates riding")
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.save_data()))
	var loaded := Session.new()
	check(loaded.restore(data.duplicate(true)), "it loads")
	# Through JSON, so 0 and 0.0 are the same number.
	var held := func(game: Session): return JSON.parse_string(JSON.stringify(game.save_data().engine))
	check(held.call(loaded) == held.call(s), "as it was")
	run_for(s, 30.0, 0.05); run_for(loaded, 30.0, 0.05)
	check(held.call(loaded) == held.call(s), "and goes on the same")
	var broken: Dictionary = data.duplicate(true)
	broken.engine.slices.pipes.data.riding[0].to = "0,0"
	check(not Session.new().restore(broken), "a plate in a pipe that isn't there is refused")
	broken = data.duplicate(true)
	broken.engine.slices.pipes.data.riding[0].dish = "salmon+tuna"
	check(not Session.new().restore(broken), "so is a dish no kitchen can send")

func time_away() -> void:
	var s := cooking()
	run_for(s, 30.0)
	var coins := int(s._state.coins)
	var riding: Array = s._state.pipes.riding.duplicate(true)
	var job := s.settle_begin()
	s.settle_work(job)
	check(float(job.rate) > 0.0, "a piped room earns while away: %.0f a minute" % float(job.rate))
	check(int(s._state.coins) == coins and s._state.pipes.riding == riding, "and stays as it was left")

