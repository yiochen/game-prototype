extends SceneTree
## #96 headless: what fills a kitchen's rush bar, the rush and what it speeds up, holding at
## full, and saves. The port of tests/rush-96.test.js plus the session's kitchens.
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Rush = preload("res://scripts/features/rush.gd")
const Session = preload("res://scripts/session.gd")
const Help = preload("res://tests/pipes_helper.gd")
const START := "2,3"
const COOK := "2,2"
const OTHER := "1,3"
const STEP := 0.05
var full := 0
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	full = int(Rush.balance().dishes)
	the_bar()
	the_clock()
	dishes_fill_it()
	only_dishes_down_a_pipe()
	holds_at_full()
	twice_the_dishes()
	nothing_charges_meanwhile()
	one_kitchen_at_a_time()
	any_frame_rate()
	saves()
	time_away()
	print("kitchen_rush_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func bar(energy := 0) -> Dictionary: return {"energy": energy, "left": 0.0}

func the_bar() -> void:
	var r := bar()
	check(Rush.phase(r) == "fill" and Rush.level(r) == 0.0 and Rush.start(r).reason == "charging", "empty: no rush")
	for i in full: check(Rush.deliver(r), "dish %d charges" % i)
	check(Rush.phase(r) == "ready" and Rush.level(r) == 1.0, "full")
	check(not Rush.deliver(r) and int(r.energy) == full, "and holds there")
	check(Rush.start(r).ok and Rush.phase(r) == "on" and int(r.energy) == 0 and Rush.level(r) == 1.0, "a rush empties it and drains from full")
	check(Rush.start(r).reason == "running" and not Rush.deliver(r), "one at a time, and nothing charges")

func the_clock() -> void:
	for step in [0.05, 0.25]:
		var keep: float = Rush.balance().speed
		for speed in [2.0, 1.5, 3.0]:
			Rush.balance().speed = speed
			var r := bar(full)
			Rush.start(r)
			var steps := 0
			var work := 0
			while Rush.running(r) and steps < 10000:
				work += Rush.work(r, step); Rush.wear(r, step); steps += 1
			check(steps == roundi(float(Rush.balance().seconds) / step), "it lasts its seconds at %s" % step)
			check(work == floori(steps * speed), "%s times the work: %d in %d" % [speed, work, steps])
			check(Rush.work(r, step) == 1, "then the usual pace")
		Rush.balance().speed = keep

## Salmon and rice into a Join, out of S2 into the guest room.
func cooking(piped := true) -> Session:
	var s := Session.new_session(96)
	Help.build(s, COOK, "kitchen")
	s._state.kitchens[COOK] = Kitchen.create("W2in,N4in,S2out", {0: "salmon", 1: "rice"})
	var at := {"kitchen": COOK}
	check(s.command({"type": "kitchen_machine_place", "machine": "join", "tile": "3,3", "axis": "h"}.merged(at)).ok, "a Join")
	for points in [[0, "0,2", "1,2", "2,2", "2,3"], [1, "4,0", "4,1", "4,2", "4,3"], ["3,3", "3,4", "3,5", "2,5", "2,6", 2]]:
		for i in range(1, points.size()): check(s.command({"type": "kitchen_draw", "from": points[i - 1], "to": points[i]}.merged(at)).ok, "belt")
	# As the session leaves a new kitchen: nothing piped.
	Kitchen.set_piped(s._state.kitchens[COOK], [false])
	if piped: check(Help.link(s, COOK, 0, START).ok, "a pipe")
	return s

func rush(s: Session, key := COOK) -> Dictionary: return Rush.of(s._state.kitchens[key])
func run_for(s: Session, seconds: float) -> void:
	for i in roundi(seconds / STEP): s.advance(STEP)
func mastery(s: Session) -> int: return int(s._state.pipes.mastery)

func dishes_fill_it() -> void:
	var s := cooking()
	run_for(s, 40.0)
	check(mastery(s) > 5 and int(rush(s).energy) == mastery(s), "each dish counts once, as for mastery: %d" % mastery(s))
	var charged: int = s.kitchen_events[COOK].filter(func(e): return e.get("charged", false)).size()
	check(charged > 0, "the screen hears which did")
	var view: Dictionary = s.snapshot().grid.plots.filter(func(p): return p.key == COOK)[0].rush
	check(view.phase == "fill" and is_equal_approx(view.level, float(mastery(s)) / full), "and the grid shows it")

func only_dishes_down_a_pipe() -> void:
	var s := cooking(false)
	run_for(s, 40.0)
	check(int(rush(s).energy) == 0, "an outlet with no pipe charges nothing")
	s = Session.new_session(96)
	Help.build(s, COOK, "kitchen")
	check(Help.line(s, COOK, 0, int(s._state.kitchens[COOK].connectors.filter(func(c): return c.kind == "out")[0].id), "rice"), "loose rice")
	Help.link(s, COOK, 0, START)
	run_for(s, 40.0)
	check(int(s.snapshot().grid.plots.filter(func(p): return p.key == COOK)[0].sent_per_minute) > 0 and int(rush(s).energy) == 0, "nor do loose ingredients")

func holds_at_full() -> void:
	var s := cooking()
	rush(s).energy = full - 2
	run_for(s, 60.0)
	check(mastery(s) > 10 and int(rush(s).energy) == full and Rush.phase(rush(s)) == "ready", "it fills while away and waits, never starting itself")
	check(s.command({"type": "kitchen_rush", "kitchen": COOK}).ok and Rush.running(rush(s)), "until it is started")
	check(not s.command({"type": "kitchen_rush", "kitchen": COOK}).ok, "once")
	check(not s.command({"type": "kitchen_rush", "kitchen": START}).ok, "a guest room has none")

func ticks_in(s: Session, seconds: float, key := COOK) -> int:
	var before := int(s._state.kitchens[key].tick)
	run_for(s, seconds)
	return int(s._state.kitchens[key].tick) - before

func twice_the_dishes() -> void:
	var s := cooking()
	run_for(s, 30.0)
	var seconds := float(Rush.balance().seconds)
	var before := mastery(s)
	var usual := ticks_in(s, seconds)
	var sent := mastery(s) - before
	rush(s).energy = full
	s.command({"type": "kitchen_rush", "kitchen": COOK})
	before = mastery(s)
	var fast := ticks_in(s, seconds)
	check(absi(fast - usual * 2) <= 2, "everything in the kitchen goes twice as fast: %d, usually %d" % [fast, usual])
	check(absi(mastery(s) - before - sent * 2) <= 2, "and so do its dishes: %d, usually %d" % [mastery(s) - before, sent])
	check(not Rush.running(rush(s)) and absi(ticks_in(s, seconds) - usual) <= 1, "then the usual pace")

func nothing_charges_meanwhile() -> void:
	var s := cooking()
	run_for(s, 30.0)
	rush(s).energy = full
	s.command({"type": "kitchen_rush", "kitchen": COOK})
	var before := mastery(s)
	run_for(s, float(Rush.balance().seconds) - STEP)
	check(Rush.running(rush(s)) and mastery(s) > before and int(rush(s).energy) == 0, "a rush's dishes earn mastery but charge nothing")
	run_for(s, 20.0)
	check(int(rush(s).energy) > 0, "after it the bar fills again")

func one_kitchen_at_a_time() -> void:
	var s := cooking()
	Help.build(s, OTHER, "kitchen")
	rush(s).energy = full
	s.command({"type": "kitchen_rush", "kitchen": COOK})
	var other := int(s._state.kitchens[OTHER].tick)
	var fast := ticks_in(s, 9.0)
	check(absi(fast - 2 * (int(s._state.kitchens[OTHER].tick) - other)) <= 1 and int(rush(s, OTHER).energy) == 0, "only the rushing kitchen speeds up")
	s.command({"type": "room_enter", "room": START})
	check(Rush.running(rush(s)), "wherever the player goes")

func any_frame_rate() -> void:
	var a := cooking()
	var b := cooking()
	for s in [a, b]:
		rush(s).energy = full
		s.command({"type": "kitchen_rush", "kitchen": COOK})
	for i in 400: a.advance(STEP)
	for i in 80: b.advance(STEP * 5)
	check(a._state.kitchens[COOK] == b._state.kitchens[COOK] and a._state.pipes == b._state.pipes, "the same rush at any frame rate")

func saves() -> void:
	var s := cooking()
	rush(s).energy = full
	s.command({"type": "kitchen_rush", "kitchen": COOK})
	run_for(s, 6.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(s.save_data()))
	var back := Session.new_session(9, {})
	check(back.restore(saved.duplicate(true)) and rush(back) == rush(s), "a rush survives a save")
	run_for(s, 12.0); run_for(back, 12.0)
	check(back._state.kitchens[COOK] == s._state.kitchens[COOK] and not Rush.running(rush(back)), "and ends when it would have")
	var text := JSON.stringify(saved)
	var part := text.find("\"rush\":{")
	check(part > 0, "saved with the kitchen")
	var kitchen := Kitchen.create("W2in,S2out")
	check(Rush.valid(kitchen) and Kitchen.valid(kitchen), "a kitchen from before rushes loads")
	Rush.normalize(kitchen)
	check(kitchen.rush == {"energy": 0, "left": 0.0}, "with an empty bar")
	for bad in [null, {}, {"energy": 1.5, "left": 0}, {"energy": -1, "left": 0}, {"energy": 1, "left": NAN}]:
		kitchen.rush = bad
		check(not Rush.valid(kitchen), "refused: %s" % [bad])

func time_away() -> void:
	var s := cooking()
	run_for(s, 60.0)
	var job := s.settle_begin(); s.settle_work(job)
	var usual := float(job.rate)
	rush(s).energy = full
	s.command({"type": "kitchen_rush", "kitchen": COOK})
	job = s.settle_begin(); s.settle_work(job)
	check(usual > 0.0 and absf(float(job.rate) - usual) <= usual * 0.15, "leaving mid-rush doesn't pay rush rates all night: %.1f, usually %.1f" % [job.rate, usual])
	check(Rush.level(rush(s)) == 1.0, "the rush itself waits")
