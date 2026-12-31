extends SceneTree
## #94 headless: plates and their prices, the Plater and its levels, the dish log and the
## ingredients a catch unlocks. The port of tests/plater-94.test.js plus the session's
## commands, guests and saves.
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const RecipeBook = preload("res://scripts/recipe_book.gd")
const Help = preload("res://tests/pipes_helper.gd")
const LINE := "W2in,N4in,E5in,S2out"
const START := "2,3"
const COOK := "2,2"
const CAUGHT := ["storm-eel", "inkfin-cuttlefish", "boulderhead-parrotfish"]
var count := 0
var failures: Array[String] = []

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	every_plate_multiplies()
	paper_and_plate()
	finished_dishes_only()
	the_final_touch()
	a_join_tips_it_off()
	levels()
	catches_unlock()
	catch_dishes()
	dish_names()
	records_are_checked()
	session_levels()
	session_log_and_mastery()
	guests_pay_for_the_plate()
	session_catches()
	print("kitchen_plater_tests: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func K(x: int, y: int) -> String: return Kitchen.key(x, y)

func ok(r: Dictionary, what: String) -> Dictionary:
	check(r.ok, "%s: %s" % [what, r.get("why", r.get("reason", ""))])
	return r

func stroke(s: Dictionary, points: Array) -> void:
	for i in range(1, points.size()): ok(Kitchen.draw(s, points[i - 1], points[i]), "draw %s -> %s" % [points[i - 1], points[i]])

func ticks(s: Dictionary, n: int) -> Array:
	var events: Array = []
	for i in n: events.append_array(Kitchen.tick(s))
	return events

## As in kitchen_station_tests: a topping and rice into a Join, then out of S2, with
## `before` on the topping's line and `after` on the dish's, at 3,5 and 2,5.
func line(topping: String, before := "", after := []) -> Dictionary:
	var s := Kitchen.create(LINE, {0: topping, 1: "rice"})
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "join")
	stroke(s, [0, K(0, 2), K(1, 2), K(2, 2), K(2, 3)])
	stroke(s, [1, K(4, 0), K(4, 1), K(4, 2), K(4, 3)])
	stroke(s, [K(3, 3), K(3, 4), K(3, 5), K(2, 5), K(2, 6), 3])
	if before != "": ok(Kitchen.place_machine(s, before, K(1, 2)), before)
	for i in after.size(): ok(Kitchen.place_machine(s, after[i], [K(3, 5), K(2, 5)][i]), after[i])
	return s

func sale(s: Dictionary) -> Dictionary:
	var served := ticks(s, 120).filter(func(e): return e.kind == "served")
	check(served.size() > 8, "served %d" % served.size())
	return served[-1]

func every_plate_multiplies() -> void:
	for id in Kitchen.balance().recipes:
		var ladder := range(Kitchen.PAPER, 5).map(func(level): return Kitchen.price_of(id, level))
		for i in range(1, 6): check(ladder[i] > ladder[i - 1], "%s: %s" % [id, ladder])
		check(ladder[1] == int(Kitchen.balance().recipes[id].value) and ladder[0] * 3 <= ladder[1], id + ": White is the price, paper far less")
	check(range(Kitchen.PAPER, 5).map(func(level): return Kitchen.price_of("nigiri", level)) == [3, 12, 18, 27, 39, 60], "Salmon nigiri's ladder")

func paper_and_plate() -> void:
	var bare := sale(line("salmon"))
	var plated := sale(line("salmon", "", ["plater"]))
	check(bare.level == Kitchen.PAPER and bare.value == 3, "on paper: %s" % bare)
	check(plated.level == 0 and plated.value == 12, "through a Plater: %s" % plated)

func finished_dishes_only() -> void:
	for on in [["salmon"], ["rice", "tuna.press"], ["rice", "eel"], ["rice.sear", "salmon.sear"]]:
		check(Kitchen.work_on({"id": "plater", "level": 0}, {"on": on}).is_empty(), "not plated: %s" % [on])
	check(ticks(line("salmon", "plater"), 100).all(func(e): return e.get("by") != "plater"), "ingredients go straight through")

func the_final_touch() -> void:
	var early := sale(line("salmon", "", ["plater", "wasabi"]))
	var last := sale(line("salmon", "", ["wasabi", "plater"]))
	check(Kitchen.recipe_of(early.on) == "nigiri" and early.value == 12, "a station after it does nothing")
	check(Kitchen.recipe_of(last.on) == "spicy" and last.value == 24, "last on the line it plates everything")

func a_join_tips_it_off() -> void:
	var s := Kitchen.create("W2in,S3out")
	ok(Kitchen.place_machine(s, "join", K(3, 3), "h"), "join")
	s.plates[K(2, 3)] = {"id": 1, "on": ["rice", "salmon"], "from": K(2, 3), "level": 4}
	s.plates[K(4, 3)] = {"id": 2, "on": ["rice"], "from": K(4, 3)}
	ticks(s, 4)
	check(s.plates[K(3, 3)].on == ["rice", "salmon"] and not s.plates[K(3, 3)].has("level"), "back on paper")

func levels() -> void:
	var s := line("salmon", "", ["plater", "plater"])
	var mid := K(3, 5)
	check(Kitchen.can_upgrade(s, mid, 0, 99999).why == "Send out more dishes first.", "mastery first")
	check(Kitchen.can_upgrade(s, mid, 1, 899).why == "Not enough cash", "then cash")
	check(Kitchen.can_upgrade(s, mid, 1, 900).next.id == "yellow", "then Yellow")
	check(not Kitchen.can_upgrade(s, K(3, 3), 9, 99999).ok, "a Join has no plates")
	s.machines[mid].level = 1
	check(s.machines[K(2, 5)].level == 0 and sale(s).value == 18, "each Plater has its own")
	ok(Kitchen.move_machine(s, mid, K(6, 0)), "move")
	check(s.machines[K(6, 0)].level == 1, "moving keeps the level")
	check(ok(Kitchen.sell_machine(s, K(6, 0)), "sell").worth == 1200, "selling pays the levels back")
	s.machines[K(2, 5)].level = 4
	check(Kitchen.can_upgrade(s, K(2, 5), 9, 99999).why == "This is the best plate.", "Black is the last")
	check(Kitchen.worth_of(s.machines[K(2, 5)]) == 300 + 900 + 2200 + 5000 + 12000 and Kitchen.worth_of({"id": "sear"}) == 900, "worth")

func catches_unlock() -> void:
	var s := Kitchen.create("W2in,S3out")
	var i := 0
	for item in ["eel", "squid", "budai"]:
		check(Kitchen.set_inlet(s, 0, item).get("why") == "Not unlocked yet.", item + " is locked")
		check(ok(Kitchen.set_inlet(s, 0, item, [CAUGHT[i]]), item).ok, item + " unlocks")
		check(not Kitchen.set_inlet(s, 0, item, CAUGHT.slice(0, i) + CAUGHT.slice(i + 1)).ok, item + " needs its own creature")
		i += 1
	check(not Kitchen.set_inlet(s, 0, "roe", CAUGHT).ok, "add-ons never come from an inlet")

func catch_dishes() -> void:
	for dish in [["unagi", "eel", "sear"], ["ika", "squid", ""], ["budai", "budai", ""]]:
		var e := sale(line(dish[1], dish[2], ["plater"]))
		check(Kitchen.recipe_of(e.on) == dish[0] and e.value == int(Kitchen.balance().recipes[dish[0]].value), "%s: %s" % [dish[0], e])

func dish_names() -> void:
	check(Kitchen.dish_id(["rice", "salmon"]) == "rice+salmon" and Kitchen.dish_id(["rice", "salmon"], 2) == "rice+salmon@2", "ids")
	check(Kitchen.plate_of("rice+salmon@2") == ["rice", "salmon"] and Kitchen.level_of("rice+salmon@2") == 2 and Kitchen.level_of("rice+salmon") == Kitchen.PAPER, "and back")
	check(Kitchen.dish("rice+salmon@2") == {"name": "Salmon nigiri", "price": 27} and Kitchen.dish("rice+salmon").price == 3, "priced by the plate")
	for id in ["rice+salmon@5", "rice+salmon@-1", "rice+salmon@", "rice+salmon@x", "salmon@1", "rice+salmon@1@2"]: check(not Kitchen.is_dish(id), "no such dish: " + id)

func records_are_checked() -> void:
	var made := func():
		var s := line("salmon", "", ["plater"])
		for i in 60:
			if s.machines[K(3, 5)].work == null or not s.plates.has(K(2, 5)): Kitchen.tick(s)
		return s
	var s: Dictionary = made.call()
	check(Kitchen.valid(s) and s.machines[K(3, 5)].work != null and s.plates[K(2, 5)].level == 0 and s.machines[K(3, 5)].last == "nigiri", "a good record, mid-work")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(s))
	check(Kitchen.valid(loaded), "survives JSON")
	Kitchen.normalize(loaded)
	check(loaded == s and typeof(loaded.plates[K(2, 5)].level) == TYPE_INT, "exactly")
	s.plates[K(2, 5)].level = 5
	check(not Kitchen.valid(s), "refused: a plate there isn't")
	s = made.call(); s.plates[K(0, 2)].level = 0
	check(not Kitchen.valid(s), "refused: loose salmon on a plate")
	s = made.call(); s.machines[K(3, 5)].erase("level")
	check(not Kitchen.valid(s), "refused: a Plater with no level")
	s = made.call(); s.machines[K(3, 5)].last = "stew"
	check(not Kitchen.valid(s), "refused: an unknown last dish")
	s = made.call(); s.machines[K(3, 3)].level = 1
	check(not Kitchen.valid(s), "refused: a Join with plates")

## A kitchen piped to the start room, making salmon nigiri with a Plater at 2,5.
func cooking() -> Session:
	var session := Session.new_session(5, {})
	Help.build(session, COOK, "kitchen")
	var kitchen := line("salmon", "", ["plater"])
	var fresh: Dictionary = session._state.kitchens[COOK]
	kitchen.connectors = fresh.connectors if fresh.connectors.size() == 4 else kitchen.connectors
	Kitchen.set_piped(kitchen, [false])
	session._state.kitchens[COOK] = kitchen
	return session

func run_for(session: Session, seconds: float) -> Array:
	var events: Array = []
	for i in roundi(seconds / 0.05): events.append_array(session.advance(0.05))
	return events

func session_levels() -> void:
	var s := cooking()
	var mid := K(3, 5)
	var buy := func(level: int): return s.command({"type": "kitchen_plater_upgrade", "kitchen": COOK, "tile": mid, "level": level})
	s._state.coins = 1000
	check(buy.call(1).get("why") == "Send out more dishes first.", "locked by mastery")
	s.command({"type": "cheat_mastery"})
	check(int(s.snapshot().pipes.mastery_level) == 1, "one bar")
	check(buy.call(1).ok and int(s._state.coins) == 100, "Yellow for 900")
	check(buy.call(1).ok == false and int(s._state.coins) == 100, "a repeat pays nothing")
	s.command({"type": "cheat_mastery"})
	check(buy.call(2).get("why") == "Not enough cash", "short of cash")
	s._state.coins = 5000
	check(buy.call(1).get("reason") == "stale" and int(s._state.coins) == 5000, "an old request is refused")
	check(s.command({"type": "kitchen_machine_sell", "kitchen": COOK, "tile": mid}).refund == 1200 and int(s._state.coins) == 6200, "sold with its level")
	s.command({"type": "kitchen_machine_place", "kitchen": COOK, "machine": "plater", "tile": mid})
	buy.call(1)
	var coins := int(s._state.coins)
	var at := Grid.cell(COOK)
	check(s.command({"type": "grid_demolish", "c": at.x, "r": at.y}).ok and int(s._state.coins) >= coins + 200 + 1200, "demolishing refunds the levels too")

func session_log_and_mastery() -> void:
	var s := cooking()
	var firsts := []
	for i in 12:
		s.kitchen_events.clear()
		run_for(s, 2.0)
		firsts.append_array(s.kitchen_events[COOK].filter(func(e): return e.get("first", false)))
	check(firsts.size() == 1 and firsts[0].dish == "nigiri" and firsts[0].level == 0, "discovered once: %s" % [firsts])
	check(s._state.recipe_book.plated == {"nigiri": 0} and s._state.recipe_book.plated_new == ["nigiri"], "in the log")
	s._state.kitchens[COOK].machines[K(3, 5)].level = 3
	run_for(s, 8.0)
	check(s._state.recipe_book.plated == {"nigiri": 3}, "the log keeps the best plate")
	s._state.kitchens[COOK].machines[K(3, 5)].level = 0
	run_for(s, 8.0)
	check(s._state.recipe_book.plated == {"nigiri": 3}, "whatever comes later")
	var loaded := Session.new_session(9, {})
	check(loaded.restore(JSON.parse_string(JSON.stringify(s.save_data()))), "saved")
	check(loaded.snapshot().recipe_book == s.snapshot().recipe_book, "exactly: %s %s" % [loaded.snapshot().recipe_book, s.snapshot().recipe_book])
	s.command({"type": "dish_log_seen"})
	check(s._state.recipe_book.plated_new.is_empty() and s._state.recipe_book.plated == {"nigiri": 3}, "looked at")
	check(int(s._state.pipes.mastery) == 0, "nothing sent, no mastery")
	Help.link(s, COOK, 0, START)
	run_for(s, 20.0)
	var sent := int(s._state.pipes.mastery)
	check(sent > 2, "dishes sent raise it")
	Help.build(s, "1,2", "kitchen")
	s.command({"type": "grid_link", "c": 2, "r": 2, "outlet": 0, "to": ""})
	run_for(s, 2.0)
	sent = int(s._state.pipes.mastery)
	s._state.kitchens[COOK].connectors[1].item = null
	Help.link(s, COOK, 0, START)
	run_for(s, 60.0)
	check(int(s._state.pipes.mastery) - sent < 8, "loose ingredients don't")

func guests_pay_for_the_plate() -> void:
	var s := cooking()
	s._state.kitchens[COOK].machines[K(3, 5)].level = 2
	check(Help.link(s, COOK, 0, START).ok, "pipe")
	run_for(s, 40.0)
	check(s._state.pipes.riding.all(func(p): return p.dish == "rice+salmon@2"), "the plate rides the pipe")
	check(Session.new_session(9, {}).restore(JSON.parse_string(JSON.stringify(s.save_data()))), "and the save")
	var events := run_for(s, 120.0)
	var sales := events.filter(func(e): return e.type == "sale" and e.recipe_id == "rice+salmon@2")
	check(sales.size() > 2 and sales.all(func(e): return e.price == 27), "guests pay for a Red plate: %d" % sales.size())
	check(events.any(func(e): return e.type == "arrived" and e.preferred_recipe_id == "rice+salmon") and events.all(func(e): return e.type != "arrived" or not str(e.preferred_recipe_id).contains("@")), "they ask for the dish, whatever its plate")
	check(events.any(func(e): return e.type == "preference_matched"), "and are happy with it")

func session_catches() -> void:
	var s := cooking()
	var pick := func(item: String): return s.command({"type": "kitchen_set_inlet", "kitchen": COOK, "id": 0, "item": item})
	check(s.snapshot().caught == [] and not pick.call("squid").ok, "no Ika yet")
	s.command({"type": "discover_recipe", "recipe_id": "ika_nigiri"})
	check(s.snapshot().caught == ["inkfin-cuttlefish"] and s._state.recipe_book.new == ["ika_nigiri"], "caught")
	check(pick.call("squid").ok and not pick.call("eel").ok, "Ika at every inlet, no Eel")
	s.command({"type": "ingredients_seen"})
	check(s._state.recipe_book.new.is_empty() and "ika_nigiri" in s._state.recipe_book.discovered, "looked at")
