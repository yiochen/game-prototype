class_name GameSession
extends RefCounted
## The restaurant's public command / elapsed-time / save boundary: a game of
## guest rooms on the room grid (#87-#90).
## Construction loads tuneable content; rules have no wall clock or persistence.
## A caller decides when time passes and where snapshots are stored.

## The only save format this game reads; there are no released saves to upgrade.
const SAVE_VERSION := 17
const RecipeBook = preload("res://scripts/recipe_book.gd")
const ExpeditionBook = preload("res://scripts/expedition/expedition_book.gd")
const Store = preload("res://scripts/engine/store.gd")
const Layout = preload("res://scripts/features/layout.gd")
const Customers = preload("res://scripts/features/customers.gd")
const Navigation = preload("res://scripts/features/navigation.gd")
const Tips = preload("res://scripts/features/tips.gd")
const WorkshopBook = preload("res://scripts/workshop_book.gd")
const Tea = preload("res://scripts/features/tea.gd")
const Away = preload("res://scripts/features/away.gd")
const Grid = preload("res://scripts/grid/grid.gd")
const GuestRoom = preload("res://scripts/features/guest_room.gd")
const BuildPalette = preload("res://scripts/features/build_palette.gd")
const Seats = preload("res://scripts/features/seats.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const Pipes = preload("res://scripts/features/pipes.gd")
const Rush = preload("res://scripts/features/rush.gd")
## Self-contained features whose records are store slices. `_state` is the
## session's own `core` slice; it also refers to these slices under their
## names so older code can read them, but never holds a copy.
const SLICES := {"recipe_book": 1, "editor": 1, "expedition": 1, "tips": 1, "workshop": 1, "away": 1, "grid": 1, "room": 1, "kitchens": 1, "pipes": 1}
const EDITOR_LAYERS := ["layout", "floor", "belt"]
const DECOR_ART_IDS := ["plant-angular", "crate-wood", "barrel-wood", "tip-jar"]
const AWAY_COMMANDS := ["away_begin", "away_resume", "away_credit"]
## Guest room (#89): Collect on the room's grid tile, and DEV cheats. A request
## may name another room by plot key (`room`); it runs bound to that room.
## Kitchens (#100): belt drawn in a kitchen plot's room, its inlets and outlets.
## Every request names the kitchen by plot key (`kitchen`).
const KITCHEN_COMMANDS := ["kitchen_draw", "kitchen_erase", "kitchen_set_inlet",
	"kitchen_machine_place", "kitchen_machine_move", "kitchen_machine_turn", "kitchen_machine_sell", "kitchen_plater_upgrade", "kitchen_rush", "kitchen_cheat_rush"]
const ROOM_COMMANDS := ["room_collect", "room_cheat_fill_notes", "room_cheat_fill"]
## Rooms as worlds (#87): see `_world` below.
const ROOM_WORLD_PREFIX := "room:"
const ROOM_STATE := "room_state"
## A room's own values in `_state` while it is bound; the rest of `_state` is
## restaurant-wide (cash, recipe book, grid, mode and editor, ...).
const ROOM_FIELDS := ["step_index", "elapsed", "arrival_remaining", "next_customer_id", "next_dish_id", "next_object_id", "stats", "entrance_open", "discarded_dishes", "camera"]
## Each room keeps its last events for #88's grid bubbles.
const ROOM_EVENT_LIMIT := 40
const TIP_COMMANDS := ["tea_pour_open", "tea_pour_cancel", "tea_pour_finish", "collect_cash", "collect_jar", "tip_jar_upgrade"]
const MAX_EXACT_INTEGER := 9007199254740991
## A new game: one guest room (#89).
const CONTENT_PATH := "res://content/guest_room.json"
const DIRECTIONS := {
	"north": Vector2i(0, -1), "east": Vector2i(1, 0),
	"south": Vector2i(0, 1), "west": Vector2i(-1, 0),
}

var _configuration: Dictionary = {}
var _state: Dictionary = {}
## Features that have moved off the single dictionary keep their state here.
var _store := _new_store()
var _random := RandomNumberGenerator.new()
var _remainder := 0.0
var _seed := 1
var _access_paths: Dictionary = {}
## Usable floor cells, rebuilt when the layout changes.
var _walkable_cells: Dictionary = {}
var _walkable_key: Array = []
## Events decided outside a step's own event list (a tip on leaving); flushed
## into the next advance() or command result.
var _pending_events: Array = []
var _swept_cash: Array = []
## Rooms as worlds (#87). Every guest room plot is its
## own store world, ROOM_WORLD_PREFIX + plot key, holding its layout and
## guests, plus one ROOM_STATE row with that room's clocks, counters, `room`
## and `tips` records and generator state. One room at a time is bound: its
## values sit in `_state` and the `room`/`tips` slices, its generator in
## `_random`, and `_world` names its world. Binding another parks the bound
## room's values back in its row. The open room (the one on screen,
## `_state.open_room`) stays bound between steps and commands.
var _world: String = Layout.WORLD
var _bound := ""
## plot key -> runtime context: {random, access_paths, walkable_cells,
## walkable_key, events, total, sales: [[seconds, cash]], seen}. Never saved.
var _rooms: Dictionary = {}
var _room_keys: Array = []
## plot key -> {room, inlets, outlets}: a room's definition with its plot shape's
## hatches, parsed once (they are read every step). Cleared with the rooms.
var _shapes := {}
## Pipes while time runs (#93): what was sent this stretch, what is due in the bound room,
## the pipes' clock at the step being run and the pipes into each room.
var _sent: Array = []
var _due: Array = []
var _pipe_clock := 0.0
var _inbound: Variant = null
## Plates dropped at a room since the grid last read them: {from, outlet, to}.
var pipe_events: Array = []
## Kitchen plot -> when it sent plates in the last minute ({since, at}); not saved.
var _sends: Dictionary = {}
## Layout rows while service steps run: steps never add or remove layout rows.
var _objects_cache: Variant = null
## The step of each sale in the last _step_world call, in event order.
var _sale_steps: Array[int] = []
## The first layout row per cell while service steps run (`_occupancy`).
var _occupancy_cache: Variant = null
## The last objects array whose cells were indexed, and its index (`_cells_of`).
var _cells_memo: Array = [null, {}]
## Sale cash from every room since this session was built (the settling run measures it).
var _sales_cash := 0
## The latest time-away credit, for the DEV Away report.
var away_report: Dictionary = {}
## Kitchen events since the kitchen screen last read them: {plot key: [events]} (#100).
var kitchen_events: Dictionary = {}

## A new game: one guest room (content/guest_room.json). `configuration`
## overrides content values (tests tune service, customers and the room's
## door, hatches and stools); its `objects` are extra pieces (stools, decor)
## placed in every new room besides the loop, the chutes and the stools. `workshop`
## "open" starts with the shore Workshop unlocked (#97), for tests that dive.
static func new_session(seed_value: int = 1, configuration: Dictionary = {}) -> GameSession:
	var session := GameSession.new()
	var defaults: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTENT_PATH))
	if not defaults is Dictionary:
		push_error("The guest room content could not be read.")
		return null
	var extra: Array = configuration.get("objects", [])
	var overrides := configuration.duplicate(true)
	overrides.erase("objects")
	overrides.erase("workshop")
	session._configuration = session._merge_configuration(defaults, overrides)
	if not session._configuration.get("room") is Dictionary or not GuestRoom.apply(session._configuration):
		push_error("The guest room's door or hatches are invalid.")
		return null
	session._configuration.objects.append_array(extra.duplicate(true))
	if not session._valid_configuration(session._configuration):
		push_error("The guest room configuration is invalid.")
		return null
	session._random.seed = seed_value
	session._seed = seed_value
	session._start()
	if configuration.get("workshop") == "open": session._state.grid.workshop = "open"
	return session

static func _new_store() -> Store:
	var store := Store.new()
	Layout.define(store)
	Customers.define(store)
	for name in SLICES: store.define_slice(name, {"version": SLICES[name], "initial": func(): return null})
	# The session's own values: coins, clock, counters, camera, mode and stats.
	store.define_slice("core", {"owner": "session", "initial": func(): return null, "encode": _encode_core})
	# One row per room world (#87): that room's clocks, counters, `room` and
	# `tips` records and generator state. See `_bind_room`.
	store.define_component(ROOM_STATE, {"owner": "session"})
	store.create_world(Layout.WORLD)
	return store

## Every command is all or nothing for state in the store.
func command(request: Dictionary) -> Dictionary:
	var type := str(request.get("type", ""))
	# A room command may name another room by plot key; it runs with that room
	# bound, and the open room is bound again after.
	var target := str(request.get("room", ""))
	if not _rooms.is_empty() and target != "" and type in ROOM_COMMANDS:
		if not _rooms.has(target): return {"ok": false, "reason": "not_guest_room"}
		_bind_room(target)
	var result := _transact(request, type)
	_bind_open()
	return result

func _transact(request: Dictionary, type: String) -> Dictionary:
	var result := _store.transaction(func():
		for name in _slices_written(type):
			if _store.slice(name) != null: _store.write_slice(name)
		if type.begins_with("editor_"):
			_store.write(_world, "layout")
			_store.write(_world, "customer")
		if type.begins_with("tea_pour_"): _store.write(_world, "customer")
		_swept_cash.clear()
		var outcome := _command(request)
		# Furniture never sits on cash: an edit that covers a pile collects it.
		if outcome.get("ok", false) and (type.begins_with("editor_")):
			_swept_cash.append_array(_sweep_cash())
			if not _swept_cash.is_empty(): outcome.cash_collected = _swept_cash.duplicate(true)
		_swept_cash.clear()
		return outcome)
	if result.get("ok", false) and not _pending_events.is_empty(): result.events = _pending_events.duplicate(true)
	_pending_events.clear()
	# A rollback replaces slices, and older code may replace a whole record.
	if result.get("ok", false): _relink_slices()
	else:
		_bind_slices()
		# Routes computed during a rejected edit described the undone layout.
		if type.begins_with("editor_"): _rebuild_access()
	return result

## Slices a command may change, so a failed command restores them.
static func _slices_written(type: String) -> Array:
	if type.begins_with("floor_"): return ["editor", "room"]
	# Steering and advancing run every frame and never fail after a change.
	if type.begins_with("expedition_"): return [] if type in ["expedition_advance", "expedition_steer"] else ["expedition", "recipe_book", "away"]
	if type in AWAY_COMMANDS: return ["away"]
	# Building or demolishing a guest room creates or drops its world (#87).
	if type in Grid.COMMANDS: return ["grid", "kitchens", "pipes"]
	if type == "room_enter": return ["editor"]
	if type in KITCHEN_COMMANDS: return ["kitchens"]
	if type in ROOM_COMMANDS: return ["room", "tips"]
	if type.begins_with("editor_"): return ["editor", "tips"]
	if type in TIP_COMMANDS: return ["tips"]
	if type.begins_with("workshop_"): return ["workshop", "expedition"]
	match type:
		"set_mode": return ["editor"]
		"cheat_mastery": return ["pipes"]
		"discover_recipe", "dish_log_seen", "ingredients_seen": return ["recipe_book"]
	return []

func _bind_slices() -> void:
	_store.slices["core"] = _state
	for name in SLICES:
		var value: Variant = _store.slice(name)
		if value == null: _state.erase(name)
		else: _state[name] = value

## After a successful command the store adopts any record `_state` replaced.
func _relink_slices() -> void:
	_store.slices["core"] = _state
	for name in SLICES:
		if not is_same(_store.slice(name), _state.get(name)): _store.slices[name] = _state.get(name)

## The saved form of the core slice: no slice references, nothing derived.
static func _encode_core(core: Variant) -> Variant:
	if not core is Dictionary: return null
	var saved := {}
	for key in core:
		if SLICES.has(key) or key in ["elapsed", "next_customer_id"]: continue
		saved[key] = core[key].duplicate(true) if (core[key] is Dictionary or core[key] is Array) else core[key]
	if saved.get("stats") is Dictionary: saved.stats.erase("served")
	return saved

## Moves feature records out of a single-dictionary state into slices.
static func _extract_slices(state: Dictionary, store: Store) -> void:
	for name in SLICES: store.set_slice(name, state.get(name))
	store.set_slice("core", state)

func _command(request: Dictionary) -> Dictionary:
	if str(request.get("type", "")).begins_with("floor_"): return _room_floor(request)
	if str(request.get("type", "")).begins_with("expedition_"):
		# The submarine lies submerged until the shore Workshop's unlock raises it (#97).
		if request.type in ["expedition_start", "expedition_trip"] and _state.get("grid") is Dictionary and not Grid.workshop_open(_state.grid):
			return {"ok": false, "reason": "workshop_locked"}
		var outcome := ExpeditionBook.command(_configuration,_state,request,_store)
		# Start freezes the restaurant: its time away begins with the dive.
		if outcome.get("ok", false) and request.type == "expedition_start": Away.begin(_state, float(request.now))
		# The run's transient world ends with the run.
		if _state.expedition.run == null: _store.drop_world(ExpeditionBook.WORLD)
		return outcome
	if request.get("type") in Grid.COMMANDS:
		# The open room stays standing: enter another before demolishing it.
		if request.type == "grid_demolish" and not _rooms.is_empty() and Grid.key(int(request.get("c", -1)), int(request.get("r", -1))) == open_room():
			return {"ok": false, "reason": "room_open"}
		var built := Grid.command(_state, request)
		if built.get("ok", false) and request.type in ["grid_build", "grid_demolish"]:
			_sync_rooms()
			_sync_kitchens()
		if built.get("ok", false) and request.type in ["grid_build", "grid_demolish", "grid_link"]: _sync_pipes()
		return built
	if request.get("type") == "room_enter": return _enter_room(str(request.get("room", "")))
	if request.get("type") in ROOM_COMMANDS: return _room_command(request)
	if request.get("type") in KITCHEN_COMMANDS: return _kitchen_command(request)
	# A cheat (the floating menu offers it under --cheats only).
	if request.get("type") == "cheat_cash":
		_state.coins = int(_state.coins) + maxi(0, int(request.get("amount", 1000)))
		return {"ok": true, "changed": true}
	if request.get("type") == "cheat_mastery":
		_state.pipes.mastery = (Pipes.mastery_level(_state.pipes) + 1) * int(Grid.definition().mastery_step)
		return {"ok": true, "changed": true}
	if request.get("type") in AWAY_COMMANDS: return _away_command(request)
	if str(request.get("type", "")).begins_with("workshop_"): return WorkshopBook.command(_state, request)
	if request.get("type") in TIP_COMMANDS: return _tip_command(request)
	if request.get("type") in ["discover_recipe", "dish_log_seen", "ingredients_seen"]:
		return RecipeBook.command(_configuration, _state, request)
	if str(request.get("type", "")).begins_with("editor_"):
		return _editor_command(request)
	match request.get("type", ""):
		"set_mode":
			if not request.get("mode") in ["live", "edit"]:
				return {"ok": false, "reason": "invalid_mode"}
			_state.mode = request.mode
			if request.mode == "live":
				_state.editor.erase("floor_brush")
				if not _customer_by_id(_state.editor.selected_id).is_empty(): _state.editor.selected_id = ""
			return {"ok": true}
		"set_camera":
			if not _finite_number(request.get("x")) or not _finite_number(request.get("y")):
				return {"ok": false, "reason": "invalid_camera"}
			_state.camera = {"x": float(request.x), "y": float(request.y)}
			return {"ok": true}
		"set_entrance_open":
			# An environmental control useful to exhibition hosts and deterministic
			# service scenarios. It never removes visitors already in the restaurant.
			if not request.get("open") is bool:
				return {"ok": false, "reason": "invalid_entrance"}
			_state.entrance_open = request.open
			return {"ok": true}
	return {"ok": false, "reason": "unknown_command"}

## Runs fixed service steps for `elapsed` seconds and returns the open room's
## events. `max_steps` > 0 caps the steps (a frame's budget, #87): time past the
## cap is dropped, never banked, so a slow device slows the game down instead
## of falling further behind.
func advance(elapsed: float, max_steps := 0) -> Array:
	var events: Array = []
	# Time away (an expedition, a closed app) freezes service. There is no Edit
	# mode (#90): rooms keep running while you build.
	if not is_finite(elapsed) or elapsed <= 0.0 or _state.is_empty() or Away.is_open(_state): return events
	var step := float(_configuration.service.step_seconds)
	var accumulated := _remainder + elapsed
	var step_count: float = floor((accumulated + 0.000000001) / step)
	if not is_finite(step_count) or step_count > MAX_EXACT_INTEGER - int(_state.step_index):
		return events
	_remainder = accumulated
	# Fixed simulation steps make caller frame rate irrelevant, including across
	# a save made between steps. The fractional remainder is part of the save.
	var count := int(floor((_remainder + 0.000000001) / step))
	_remainder = maxf(0.0, _remainder - count * step)
	if max_steps > 0 and count > max_steps:
		count = max_steps
		_remainder = 0.0
	if count <= 0: return events
	# Rooms share only what rides the pipes (#93). No plate sent in a stretch arrives
	# in it, so each room can run its steps of the stretch together.
	_inbound = {}
	for key in _room_keys:
		var pipes := Grid.inbound(_state.grid, key)
		if not pipes.is_empty(): _inbound[key] = pipes
	var together := count if _inbound.is_empty() else Pipes.steps_together(step)
	while count > 0:
		_run_stretch(mini(count, together), step, events)
		count -= together
	_inbound = null
	_bind_open()
	_store.settle()
	return events

## `count` steps of every kitchen and room, then what they sent joins the pipes.
func _run_stretch(count: int, step: float, events: Array) -> void:
	var pipes: Dictionary = _state.pipes
	var began := float(pipes.clock)
	var ends := _clock_advance(began, step * count)
	_sent = []
	_step_kitchens(count, began)
	# Every room runs every step, in plot-key order, whichever is open, so no
	# room's results depend on which one is on screen. Rooms share nothing a
	# step reads (sales only add to the shared cash), so each room runs its
	# steps together: the same results as interleaving them, bound once.
	var open := open_room()
	for key in _room_keys:
		_bind_room(key)
		var context: Dictionary = _rooms[key]
		var local: Array = []
		var start_seen := float(context.seen)
		_due = Pipes.due(pipes, key, ends) if _inbound.has(key) else []
		_step_world(count, step, local, began)
		context.seen = start_seen + step * count
		var sale := 0
		for event in local:
			if event.type == "sale":
				_record_sale(context, int(event.price), start_seen + step * float(_sale_steps[sale]))
				sale += 1
		if key == open:
			events.append_array(local)
		elif not local.is_empty():
			# Off-screen rooms make no sound, pops or flights; their events wait for #88's bubbles.
			context.events.append_array(local)
			if context.events.size() > ROOM_EVENT_LIMIT: context.events = context.events.slice(context.events.size() - ROOM_EVENT_LIMIT)
	pipes.riding = Pipes.sorted(pipes.riding.filter(func(p): return float(p.due) > ends + Pipes.EPSILON) + _sent)
	pipes.clock = ends

## A plate leaves a room's outlet down its pipe.
func _send_plate(from: String, outlet: int, dish: String, left: float) -> void:
	_sent.append(Pipes.plate(from, outlet, _state.grid.plots[from].outs[outlet], dish, left))

## `count` steps of the bound room: guests, belts, the room's hatches, arrivals.
func _step_world(count: int, step: float, events: Array, began := 0.0) -> void:
	# Belts move dishes along layout rows; guests move every step.
	_store.write(_world, "layout")
	_store.write(_world, "customer")
	_objects_cache = Layout.rows(_store, _world)
	_sale_steps.clear()
	_occupancy_cache = null
	_occupancy_cache = _occupancy()
	for index in range(count):
		var before := events.size()
		_state.step_index += 1
		_state.elapsed = int(_state.step_index) * step
		_pipe_clock = _clock_advance(began, step * (index + 1))
		_step_customers(step, events)
		_step_belts(step, events)
		_step_room(step, events)
		_step_arrivals(step, events)
		events.append_array(_pending_events)
		_pending_events.clear()
		# Which of this call's steps each sale fell in, for the room's rate
		# window. Kept beside the events: they must not depend on frame timing.
		for event_index in range(before, events.size()):
			if events[event_index].type == "sale": _sale_steps.append(index + 1)
	_objects_cache = null
	_occupancy_cache = null

## A room's sale at `seen` seconds of its run: its total since the app opened
## and its last minute of sales.
func _record_sale(context: Dictionary, cash: int, seen: float) -> void:
	_sales_cash += cash
	context.total = int(context.total) + cash
	context.sales.append([seen, cash])
	while not context.sales.is_empty() and float(context.seen) - float(context.sales[0][0]) >= 60.0: context.sales.pop_front()

func snapshot() -> Dictionary:
	if _state.is_empty():
		return {}
	var result := {
		"version": SAVE_VERSION,
		"elapsed": _state.elapsed,
		"coins": _state.coins,
		"camera": _state.camera.duplicate(true),
		"entrance_open": _state.entrance_open,
		"mode": _state.mode,
		"editor": _state.editor.duplicate(true),
		"floor": _configuration.floor.duplicate(true),
		"room": _room_view(),
		"recipes": _configuration.recipes.duplicate(true),
		"loading_seconds": float(_configuration.service.get("loading_seconds", 0.0)),
		"recipe_book": _state.recipe_book.duplicate(true),
		# The open room's painted floor tiles (#90).
		"floor_styles": {"painted": _state.room.get("painted", {}).duplicate(true)},
		"expedition": ExpeditionBook.snapshot(_state, _store),
		"objects": [],
		"customers": [],
		"stats": _state.stats.duplicate(true),
		"tips": Tips.snapshot(_state, _objects()),
		"workshop": WorkshopBook.snapshot(_state),
		"grid": _grid_view(),
		# Every guest room's grid readout (#87).
		"rooms": _rooms_view(),
		"open_room": open_room(),
		# Plates riding between rooms, and mastery (#93).
		"pipes": Pipes.snapshot(_state.pipes),
		# Every kitchen's belt, plates and connectors (#100).
		"kitchens": _state.get("kitchens", {}).duplicate(true),
		"caught": caught_creatures(),
		# What the build palette sells and what each piece costs (#90).
		"palette": BuildPalette.snapshot(int(_state.coins), _objects(), str(_state.editor.get("floor_brush", ""))),
	}
	var index := _service_index()
	# The belt opens its rail on every edge a chair reaches over (#109).
	var rails := {}
	# Entrances say whether they are usable while a piece is selected or placed.
	var reachable := _door_flood() if _state.mode == "edit" or str(_state.editor.get("selected_id", "")) != "" else {}
	var seats := {}
	for original in _objects():
		if original.kind != "seat": continue
		var entry := _seat_view(original, index.cells, reachable)
		seats[original.id] = entry
		for chair in entry.chairs:
			for reach in chair.reach:
				if reach.belt_id != "": rails.get_or_add(reach.belt_id, []).append(Seats.OPPOSITE[reach.side])
	var loose := {}
	for k in Kitchen.loose_ends(room_line()): loose[k] = true
	for original in _objects():
		var object: Dictionary = original.duplicate(true)
		if object.kind == "seat":
			var service := _seat_service(original, index)
			object.active = service.active
			object.inactive_reason = service.reason
			object.merge(seats[original.id], true)
		elif object.kind == "belt":
			object = _belt_view(original)
			object.open_rails = rails.get(object.id, [])
			object.loose = loose.has(_room_tile_key(original))
		result.objects.append(object)
	for customer in _customers():
		var visible := {
			"id": customer.id, "x": customer.x, "y": customer.y,
			"seat_id": customer.seat_id, "phase": customer.phase,
			"chair": customer.chair,
			"meal_progress": clampf(float(customer.meal_elapsed) / float(customer.meal_duration), 0.0, 1.0),
			"meal_dish": customer.meal_dish.duplicate(true) if customer.meal_dish is Dictionary else null,
			"appearance": customer.appearance,
			"facing": customer.facing,
			"visual_phase": customer.visual_phase,
			"visual_elapsed": customer.visual_elapsed,
			"preferred_recipe_id": customer.preferred_recipe_id,
			"preference_phase": customer.preference_phase,
			"preference_phase_elapsed": customer.preference_phase_elapsed,
			"preference_total": _customer_number("preference_seconds"),
			"preference_remaining": maxf(0.0, _customer_number("preference_seconds") - float(customer.preference_elapsed)) if customer.preference_phase in ["pending", "active"] else 0.0,
			"preference_progress": clampf(1.0 - float(customer.preference_elapsed) / maxf(0.000000001, _customer_number("preference_seconds")), 0.0, 1.0) if customer.preference_phase in ["pending", "active"] else 0.0,
			"happy_elapsed": customer.happy_elapsed,
			"happy_duration": _customer_number("happy_seconds"),
			"restless": customer.restless, "waiting_elapsed": customer.waiting_elapsed,
			"yielding": customer.yielding,
			"navigation_mode": customer.navigation_mode,
			"entrance_wait_elapsed": customer.entrance_wait_elapsed,
			"entrance_wait_total": _customer_number("entrance_wait_seconds"),
			"wander_elapsed": customer.wander_elapsed,
			"layout_pending": customer.layout_pending, "standing_elapsed": customer.standing_elapsed,
			"render_offset_x": customer.render_offset_x, "render_offset_y": customer.render_offset_y,
			"tea_phase": customer.tea_phase, "tea_cup": customer.tea_cup,
			"tea_progress": clampf(1.0 - float(customer.tea_elapsed) / maxf(0.001, float(Tips.definition().tea.request_seconds)), 0.0, 1.0) if customer.tea_phase == "requested" else 0.0,
		}
		GuestRoom.present_walk(visible, customer, _configuration.room)
		result.customers.append(visible)
	return result

## What the view draws for a seat (#109): its tiles, and per chair its cell,
## facing, reach (with the belt tile each side touches) and entrances. With a
## door flood (`reachable`, while building) each entrance says whether it can be
## used and each chair whether anyone can get in.
func _seat_view(seat: Dictionary, cells: Dictionary, reachable: Dictionary) -> Dictionary:
	var tiles: Array = []
	for cell in Seats.tiles(seat): tiles.append({"x": cell.x, "y": cell.y})
	var chairs: Array = []
	for chair in Seats.chairs(seat):
		var reach: Array = []
		for side in chair.reach:
			var cell: Vector2i = chair.cell + Seats.SIDES[side]
			var tile: Dictionary = cells.get(cell, {})
			reach.append({"side": side, "x": cell.x, "y": cell.y, "belt_id": str(tile.id) if tile.get("kind") == "belt" else ""})
		var entrances: Array = []
		for side in chair.enter:
			var cell: Vector2i = chair.cell + Seats.SIDES[side]
			entrances.append({"side": side, "x": cell.x, "y": cell.y, "open": reachable.has(cell)})
		var way := false
		if not reachable.is_empty():
			way = Seats.ways(seat, int(chair.index)).any(func(item): return reachable.has(item.tile))
		chairs.append({"index": chair.index, "x": chair.cell.x, "y": chair.cell.y, "faces": chair.faces, "reach": reach, "entrances": entrances, "way_in": way})
	return {"tiles": tiles, "chairs": chairs}

func save_data() -> Dictionary:
	# Each room's values and generator live in its own world's row (#87).
	if not _rooms.is_empty(): _store_random_states()
	return {
		"version": SAVE_VERSION,
		"configuration": _configuration.duplicate(true),
		"engine": _store.save(),
		"remainder": _remainder,
		# JSON numbers cannot exactly hold a 64-bit generator state.
		"random_state": str(_random.state),
	}

## A save in one flat dictionary, for tools, tests and inspection: `state`
## holds the session's values, every slice, and the open room's values (its
## ROOM_FIELDS, `room` and `tips`) and layout and guest lists; `engine` keeps
## the other rooms and the run world. restore() accepts it.
static func flat_view(data: Dictionary) -> Dictionary:
	var store := _new_store()
	if data.get("format") == "flat" or not data.get("engine") is Dictionary or not store.load_saved(data.engine) or not store.slice("core") is Dictionary:
		return data.duplicate(true)
	var state: Dictionary = store.slice("core").duplicate(true)
	for name in SLICES:
		if store.slice(name) != null: state[name] = store.slice(name).duplicate(true)
	var world := ROOM_WORLD_PREFIX + str(state.get("open_room", ""))
	var row: Variant = store.table(world, ROOM_STATE).get("room") if store.worlds.has(world) else null
	if not row is Dictionary: return data.duplicate(true)
	for field in ROOM_FIELDS + ["room", "tips"]: state[field] = row[field].duplicate(true) if row[field] is Dictionary or row[field] is Array else row[field]
	Layout.hydrate(state, store, world)
	Customers.hydrate(state, store, world)
	var engine: Dictionary = data.engine.duplicate(true)
	engine.slices = {}
	for component in ["layout", "customer"]: engine.worlds[world].tables.erase(component)
	return {"format": "flat", "version": data.get("version"), "configuration": data.get("configuration", {}).duplicate(true), "state": state,
		"engine": engine, "remainder": data.get("remainder"), "random_state": data.get("random_state")}

## The save a flat view describes. Pure conversion; restore() validates it.
static func _from_flat(flat: Dictionary) -> Dictionary:
	if not flat.get("state") is Dictionary or not flat.get("engine") is Dictionary: return {}
	var state: Dictionary = flat.state.duplicate(true)
	var engine: Dictionary = flat.engine.duplicate(true)
	var world := ROOM_WORLD_PREFIX + str(state.get("open_room", ""))
	if not engine.get("worlds") is Dictionary or not engine.worlds.get(world) is Dictionary: return {}
	engine.slices = {}
	for name in SLICES:
		if state.has(name): engine.slices[name] = {"version": SLICES[name], "data": state[name]}
		state.erase(name)
	var tables: Dictionary = engine.worlds[world].get("tables", {})
	tables.layout = {"version": 1, "rows": state.get("objects", [])}
	tables.customer = {"version": 1, "rows": state.get("customers", [])}
	var row: Variant = tables.get(ROOM_STATE, {}).get("rows", {}).get("room")
	if not row is Dictionary: return {}
	# The core and slices keep a copy of the open room's values, as saves do.
	for field in ROOM_FIELDS: row[field] = state.get(field)
	for name in ["room", "tips"]: row[name] = engine.slices.get(name, {}).get("data")
	state.erase("objects")
	state.erase("customers")
	engine.slices.core = {"version": 1, "data": state}
	return {"version": flat.get("version"), "configuration": flat.get("configuration"), "engine": engine, "remainder": flat.get("remainder"), "random_state": flat.get("random_state")}

## Values a save leaves out because they follow from others.
func _derive(state: Dictionary, _store_in: Store, config: Dictionary) -> bool:
	if not _nonnegative_integer(state.get("step_index")) or not state.get("stats") is Dictionary or not _nonnegative_integer(state.stats.get("sales")) or not _nonnegative_integer(state.stats.get("arrivals")): return false
	state.elapsed = int(state.step_index) * float(config.service.step_seconds)
	state.stats.served = int(state.stats.sales)
	state.next_customer_id = int(state.stats.arrivals) + 1
	return true

## A saved configuration with the current content's cell scale, or {} if invalid.
func _upgraded_configuration(saved: Dictionary) -> Dictionary:
	var current_content: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTENT_PATH))
	if not current_content is Dictionary or not current_content.get("floor") is Dictionary:
		return {}
	var viewport_columns: Variant = current_content.floor.get("viewport_columns", current_content.floor.get("columns"))
	if not _nonnegative_integer(viewport_columns) or int(viewport_columns) < 1:
		return {}
	var configuration: Dictionary = saved.duplicate(true)
	# Cell scale is presentation, independent of the saved restaurant footprint.
	configuration.floor.viewport_columns = int(viewport_columns)
	return configuration if _valid_configuration(configuration) else {}

## Loads a save (or a flat view of one): everything comes from the store,
## derived values are recalculated, and every feature's rules are checked
## before anything changes. Any other format is rejected.
func restore(data: Dictionary) -> bool:
	if data.get("format") == "flat": data = _from_flat(data)
	if data.get("version") != SAVE_VERSION or not data.get("configuration") is Dictionary or not _valid_configuration(data.configuration) or not data.get("engine") is Dictionary:
		return false
	if not _finite_number(data.get("remainder")) or float(data.remainder) < 0.0 or float(data.remainder) >= float(data.configuration.service.step_seconds):
		return false
	if not data.get("random_state") is String or not data.random_state.is_valid_int() or data.random_state != str(int(data.random_state)):
		return false
	var configuration := _upgraded_configuration(data.configuration)
	if configuration.is_empty(): return false
	var store := _new_store()
	if not store.load_saved(data.engine) or not store.slice("core") is Dictionary: return false
	var state: Dictionary = store.slice("core")
	for name in SLICES:
		if store.slice(name) != null: state[name] = store.slice(name)
	return _restore_rooms(data, configuration, store, state, _room_world_keys(store))

## A guest room game's save (#87): every room world is bound in turn and
## checked by every feature's rules; the grid's guest rooms and the room worlds
## must match. Nothing changes unless all of it is valid.
func _restore_rooms(data: Dictionary, configuration: Dictionary, store: Store, state: Dictionary, rooms: Array) -> bool:
	if rooms.is_empty() or not _derive(state, store, configuration): return false
	if not state.get("grid") is Dictionary or not state.get("open_room") in rooms: return false
	# One kitchen record per kitchen plot (#100).
	if not state.get("kitchens") is Dictionary: return false
	for key in state.grid.get("plots", {}):
		if Grid.is_room(state.grid, key, "kitchen") != state.kitchens.has(key): return false
	for key in state.kitchens:
		if not Kitchen.valid(state.kitchens[key]) or not Rush.valid(state.kitchens[key]): return false
	if not Grid.valid(state) or not Pipes.valid(state, configuration.recipes): return false
	for key in state.grid.get("plots", {}):
		if Grid.is_room(state.grid, key, "guest") != (key in rooms): return false
	for key in rooms:
		if Grid.plot(state.grid, Grid.cell(key).x, Grid.cell(key).y).get("kind") != "guest": return false
		var table: Dictionary = store.table(ROOM_WORLD_PREFIX + key, ROOM_STATE)
		var row: Variant = table.get("room")
		if table.size() != 1 or not row is Dictionary or not row.get("room") is Dictionary or not row.get("tips") is Dictionary: return false
		for field in ROOM_FIELDS:
			if not row.has(field): return false
		var random_state: Variant = row.get("random_state")
		if not random_state is String or not random_state.is_valid_int() or random_state != str(int(random_state)): return false
	var previous := [_configuration, _state, _store, _rooms, _room_keys, _bound, _world, _random, _access_paths, _walkable_cells, _walkable_key, _remainder]
	_configuration = configuration
	_state = state
	_store = store
	_rooms = {}
	_shapes = {}
	_bound = ""
	_world = Layout.WORLD
	for key in rooms:
		var random := RandomNumberGenerator.new()
		random.state = int(store.table(ROOM_WORLD_PREFIX + key, ROOM_STATE).room.random_state)
		_rooms[key] = _new_room_context(random)
	_room_keys = rooms.duplicate()
	_bind_store()
	var valid := true
	for key in rooms:
		_bind_room(key)
		if not _valid_store(_store, _configuration, _state):
			valid = false
			break
		_normalize_restored_numbers()
	if not valid:
		_bound = ""
		_configuration = previous[0]; _state = previous[1]; _store = previous[2]; _rooms = previous[3]; _room_keys = previous[4]; _shapes = {}
		_bound = previous[5]; _world = previous[6]; _random = previous[7]; _access_paths = previous[8]
		_walkable_cells = previous[9]; _walkable_key = previous[10]; _remainder = previous[11]
		return false
	_bind_open()
	_state.editor.erase("floor_brush")
	_remainder = float(data.remainder)
	return true

## Every feature's rules on the store as it is: after loading, and after an
## edit. Reads the live tables and slices; copies nothing.
func _valid_store(store: Store, config: Dictionary, state: Dictionary = {}, world := "") -> bool:
	if world.is_empty(): world = _world
	var view: Dictionary = (_state if state.is_empty() else state).duplicate()
	view.objects = Layout.rows(store, world)
	view.customers = Customers.rows(store, world)
	if not view.get("recipe_book") is Dictionary or not view.get("editor") is Dictionary or not ExpeditionBook.shield_valid(store): return false
	var brush: Variant = view.editor.get("floor_brush", "")
	if not brush is String or (brush != "" and BuildPalette.floor_style(brush).is_empty()): return false
	if not ExpeditionBook.valid(view) or not Tips.valid(view) or not _valid_cash(view, config) or not WorkshopBook.valid(view) or not Away.valid(view) or not Grid.valid(view) or not GuestRoom.valid(view): return false
	if not RecipeBook.valid(config, view): return false
	return _valid_saved_state(view, config, store)

func _normalize_restored_numbers() -> void:
	ExpeditionBook.normalize(_state)
	Tips.normalize(_state)
	WorkshopBook.normalize(_state)
	Away.normalize(_state)
	Grid.normalize(_state)
	for kitchen in _state.get("kitchens", {}).values(): Kitchen.normalize(kitchen); Rush.normalize(kitchen)
	Pipes.normalize(_state)
	RecipeBook.normalize(_state)
	GuestRoom.normalize(_state)
	# A pour sheet is not saved: a guest saved mid-pour is asking again.
	for customer in Customers.rows(_store, _world):
		if customer.get("tea_phase") == "pouring": customer.tea_phase = "requested"
	# JSON represents integers and floats with the same number type. Normalize
	# counters before future ID creation, and cell coordinates before rendering.
	_configuration.starting_coins = int(_configuration.starting_coins)
	for field in ["columns", "rows", "world_columns", "viewport_columns"]:
		if _configuration.floor.has(field):
			_configuration.floor[field] = int(_configuration.floor[field])
	for field in ["x", "y"]:
		_configuration.floor.entrance[field] = int(_configuration.floor.entrance[field])
	for recipe in _configuration.recipes.values():
		recipe.price = int(recipe.price)
	for field in ["coins", "step_index", "next_customer_id", "next_dish_id", "next_object_id", "discarded_dishes"]:
		_state[field] = int(_state[field])
	for field in _state.stats:
		_state.stats[field] = int(_state.stats[field])
	for objects in [_configuration.objects, _objects()]:
		for object in objects:
			object.x = int(object.x)
			object.y = int(object.y)
	for customer in _customers():
		customer.path_index = int(customer.path_index)
		customer.appearance = int(customer.appearance)
		customer.chair = int(customer.chair)
		customer.wander_cursor = int(customer.wander_cursor)
		for point in customer.path:
			point.x = int(point.x)
			point.y = int(point.y)

func _start() -> void:
	_state = {
		"coins": int(_configuration.starting_coins),
		"elapsed": 0.0, "step_index": 0,
		"camera": {"x": 0.0, "y": 0.0}, "entrance_open": true,
		"stats": {"sales": 0, "served": 0, "arrivals": 0},
		"arrival_remaining": float(_configuration.service.first_arrival_seconds),
		"next_customer_id": 1, "next_dish_id": 1,
	}
	_initialize_editor_state(_state)
	RecipeBook.initialize(_configuration, _state)
	_state.tips = Tips.initial(_seed)
	ExpeditionBook.initialize(_state, _seed)
	_state.workshop = WorkshopBook.initial()
	_state.away = Away.initial()
	_state.grid = Grid.initial(_seed)
	_state.kitchens = {}
	_state.pipes = Pipes.initial()
	_state.room = GuestRoom.initial()
	_store = _new_store()
	_rooms = {}
	_shapes = {}
	_room_keys = []
	_bound = ""
	_world = Layout.WORLD
	_extract_slices(_state, _store)
	_bind_store()
	# The starting guest plot is the first room world (#87).
	var start: Array = Grid.definition().start.guest
	_state.open_room = Grid.key(int(start[0]), int(start[1]))
	_create_room(open_room())
	_bind_open()
	_remainder = 0.0
	_rebuild_access()

func _transition_seconds(key: String) -> float:
	# A configuration without a duration (small test fixtures) uses an
	# instant transition.
	return float(_configuration.service.get(key, 0.0))

func _clock_advance(value: float, delta: float) -> float:
	# Canonical nanosecond precision removes float-addition residue before JSON
	# persistence, so a reopened action clock selects the same animation frame.
	return roundf((value + delta) * 1000000000.0) / 1000000000.0

func _set_visual(actor: Dictionary, phase: String) -> void:
	if actor.get("visual_phase") != phase:
		actor.visual_phase = phase
		actor.visual_elapsed = 0.0

## The room's belt runs the #100 kitchen's rules (room belts, 2026-12-24): each
## tick of `belt_seconds_per_cell` every plate moves one tile, junctions take
## turns, loose ends stack, and an outlet sends plates back to the kitchen.
func _step_belts(delta: float, events: Array) -> void:
	if not _state.get("room") is Dictionary: return
	var duration := float(_configuration.service.belt_seconds_per_cell)
	var data: Dictionary = _state.room
	data.belt_elapsed = _clock_advance(float(data.belt_elapsed), delta)
	while float(data.belt_elapsed) + 0.000000001 >= duration:
		data.belt_elapsed = maxf(0.0, _clock_advance(float(data.belt_elapsed), -duration))
		data.belt_tick = int(data.belt_tick) + 1
		var line := room_line(true)
		var by_tile := {}
		for object in _objects():
			if object.kind == "belt": by_tile[_room_tile_key(object)] = object
		for e in Kitchen.tick(line):
			# Through a piped outlet a plate rides on to the next room (#93).
			var outlet := Kitchen.outlet_index(line, int(e.connector))
			if _state.grid.plots[_bound].outs[outlet].to != "":
				_send_plate(_bound, outlet, str(e.on[0]), _pipe_clock)
				continue
			data.returned = int(data.returned) + 1
			var tile: Dictionary = by_tile.get(str(e.tile), {})
			events.append({"type": "plate_returned", "hatch_id": "hatch-%s%d" % [line.connectors[int(e.connector)].wall, line.connectors[int(e.connector)].at], "belt_id": str(tile.get("id", "")), "dish_id": "dish-%d" % int(e.plate)})
		for k in by_tile:
			var object: Dictionary = by_tile[k]
			var plate: Variant = line.plates.get(k)
			var b: Dictionary = line.belts[k]
			object.turn = int(b.turn)
			object.take = int(b.take)
			if plate == null:
				object.dish = null
				object.from = ""
				continue
			var moved: bool = str(plate.from) != k
			object.dish = plate.dish
			object.from = str(plate.from)
			if moved: events.append({"type": "belt_moved", "dish_id": object.dish.id, "from_id": str(by_tile.get(str(plate.from), {}).get("id", "")), "to_id": object.id})

## A belt tile as the view draws it: its links, a junction's links as `joint`,
## and where its plate is coming from (`from_x`, `from_y`, floor cells) with the
## tick's progress (`travel_progress`).
func _belt_view(original: Dictionary) -> Dictionary:
	var object: Dictionary = original.duplicate(true)
	var duration := float(_configuration.service.belt_seconds_per_cell)
	object.travel_progress = clampf(float(_state.room.get("belt_elapsed", 0.0)) / duration, 0.0, 1.0) if _state.get("room") is Dictionary else 0.0
	var links: Array = object.get("ins", []) + object.get("outs", [])
	if links.size() >= 3: object.joint = {"ins": object.ins.duplicate(), "outs": object.outs.duplicate()}
	var from := str(object.get("from", ""))
	var at := Vector2(float(object.x), float(object.y))
	if from.begins_with("wall:"): at += Vector2(Kitchen.VEC[from.trim_prefix("wall:")]) * 0.62
	elif from != "":
		var tile := Kitchen.xy(from)
		at = Vector2(float(tile.x), float(tile.y + int(_configuration.floor.get("backdrop_rows", 0))))
	object.from_x = at.x
	object.from_y = at.y
	return object

## A belt tile's room tile as a kitchen key ("x,y", y from the room's top row).
func _room_tile_key(object: Dictionary) -> String:
	return Kitchen.key(int(object.x), int(object.y) - int(_configuration.floor.get("backdrop_rows", 0)))

## The bound room's belt as a kitchen record (scripts/features/kitchen.gd): its
## hatches as connectors and every belt tile's links; with `plates`, each dish
## as a plate (`id` the dish number, `dish` the dish).
func room_line(plates := false) -> Dictionary:
	var line := {"tick": int(_state.room.get("belt_tick", 0)) if _state.get("room") is Dictionary else 0, "connectors": GuestRoom.connectors(_room_shape(_bound).room),
		"belts": {}, "plates": {}, "machines": {}, "next_plate": 1, "served": 0, "cleared": 0}
	for object in _objects():
		if object.kind != "belt": continue
		var k := _room_tile_key(object)
		line.belts[k] = {"ins": object.get("ins", []).duplicate(), "outs": object.get("outs", []).duplicate(), "turn": int(object.get("turn", 0)), "take": int(object.get("take", 0))}
		if plates and object.dish != null:
			line.plates[k] = {"id": _id_index(object.dish.id, "dish-"), "on": [str(object.dish.recipe_id)], "dish": object.dish, "from": k}
	return line

## Market plates and piped plates arriving at the room's inlets (#89).
func _step_room(delta: float, events: Array) -> void:
	if not _state.get("room") is Dictionary: return
	var room: Dictionary = _configuration.room
	var data: Dictionary = _state.room
	# Market nigiri wait for a free tile: the clock holds at its interval. They
	# are the fallback for a room no pipe feeds.
	var market := _market_inlet()
	if not _room_piped():
		var interval := 60.0 / float(room.market.per_minute)
		data.market_elapsed = minf(interval, _clock_advance(float(data.market_elapsed), delta))
		if float(data.market_elapsed) + 0.000000001 >= interval and _place_plate(market, str(room.market.recipe_id), "market", events):
			data.market_elapsed = 0.0
	# A piped plate arrives on time (#93); with no belt from its inlet, or a plate
	# still on that tile, it is dropped.
	while not _due.is_empty() and float(_due[0].due) <= _pipe_clock + Pipes.EPSILON:
		var plate: Dictionary = _due.pop_front()
		var inlet: Dictionary = _room_shape(_bound).inlets[int(plate.inlet)]
		if _place_plate(inlet, str(plate.dish), "piped", events):
			data.came[str(plate.inlet)] = {"dish": str(plate.dish), "at": float(_state.elapsed)}
			continue
		data.drops = int(data.drops) + 1
		data.lost[str(plate.inlet)] = float(_state.elapsed)
		events.append({"type": "plate_dropped", "hatch_id": inlet.id, "drops": data.drops})
		pipe_events.append({"from": plate.from, "outlet": int(plate.outlet), "to": plate.to})
		if pipe_events.size() > ROOM_EVENT_LIMIT: pipe_events.pop_front()

## What the room view, grid tile and cheats read about the room (#89); {} outside a room.
func _room_view() -> Dictionary:
	if not _state.get("room") is Dictionary: return {}
	var room: Dictionary = _room_shape(_bound).room
	var notes := Tips.total(_state.tips.cash)
	return {"key": _bound, "door": GuestRoom.parse_slot(room.door), "hatches": GuestRoom.hatches(room), "inlets": _room_shape(_bound).inlets,
		"market_inlet": str(_market_inlet().id),
		"drops": int(_state.room.drops), "losing": GuestRoom.losing(_state.room, float(_state.elapsed), room), "piped": _room_piped(),
		"notes": notes, "piles": _state.tips.cash.size(), "piles_max": int(room.get("tip_piles_max", 6)),
		"per_minute": room_rate(_bound), "total": int(_rooms.get(_bound, {}).get("total", 0)),
		# The belt as the #100 rules see it, for the Belt tab's ghosts and taps.
		"line": room_line()}

# ---------------------------------------------------------------- rooms as worlds (#87)

## Plot keys of the rooms a store holds, in plot-key order.
static func _room_world_keys(store: Store) -> Array:
	var keys: Array = []
	for world in store.worlds:
		if str(world).begins_with(ROOM_WORLD_PREFIX): keys.append(str(world).trim_prefix(ROOM_WORLD_PREFIX))
	keys.sort()
	return keys

## Whether this game runs rooms as worlds (a guest room game).
func has_rooms() -> bool:
	return not _rooms.is_empty()

## Plot keys of every room, in the order each step runs them.
func room_keys() -> Array:
	return _room_keys.duplicate()

func open_room() -> String:
	return str(_state.get("open_room", ""))

## A room's generator and tip salt come from the grid salt and its plot key, so
## building, demolishing or opening another room never changes its draws.
func _room_seed(key: String, purpose: String) -> int:
	return hash([int(_state.grid.salt) if _state.get("grid") is Dictionary else _seed, key, purpose])

func _new_room_context(random: RandomNumberGenerator) -> Dictionary:
	return {"random": random, "access_paths": {}, "walkable_cells": {}, "walkable_key": [], "access_dirty": true, "events": [], "total": 0, "sales": [], "seen": 0.0}

## A new guest room on plot `key`: the starting layout (loop, chutes and stools,
## no extra seats), fresh clocks and counters. Does not bind it.
func _create_room(key: String) -> void:
	var world := ROOM_WORLD_PREFIX + key
	_store.create_world(world)
	var objects := _room_objects(key)
	for object in objects:
		if object.kind == "belt":
			object.from = ""
			object.dish = null
	for object in objects: _store.set_row(world, "layout", str(object.id), object)
	var random := RandomNumberGenerator.new()
	random.seed = _room_seed(key, "service")
	_store.set_row(world, ROOM_STATE, "room", {
		"step_index": 0, "elapsed": 0.0, "arrival_remaining": float(_configuration.service.first_arrival_seconds),
		"next_customer_id": 1, "next_dish_id": 1, "next_object_id": 1, "discarded_dishes": 0,
		"stats": {"sales": 0, "served": 0, "arrivals": 0}, "entrance_open": true, "camera": {"x": 0.0, "y": 0.0},
		"room": GuestRoom.initial(), "tips": Tips.initial(_room_seed(key, "tips")), "random_state": str(random.state)})
	_rooms[key] = _new_room_context(random)
	_room_keys = _rooms.keys()
	_room_keys.sort()

## Makes room `key` the bound room. Call outside transactions.
func _bind_room(key: String) -> void:
	if key == _bound or not _rooms.has(key): return
	_park_room()
	var world := ROOM_WORLD_PREFIX + key
	var row: Dictionary = _store.table(world, ROOM_STATE).get("room")
	for field in ROOM_FIELDS: _state[field] = row[field]
	_state.room = row.room
	_state.tips = row.tips
	_store.slices["room"] = row.room
	_store.slices["tips"] = row.tips
	var context: Dictionary = _rooms[key]
	_random = context.random
	_access_paths = context.access_paths
	_walkable_cells = context.walkable_cells
	_walkable_key = context.walkable_key
	_world = world
	_bound = key
	# A room built or loaded since it was last bound has no seat routes yet.
	if context.access_dirty:
		context.access_dirty = false
		_rebuild_access()

## Writes the bound room's values back to its row; nothing is bound after.
func _park_room() -> void:
	if _bound.is_empty(): return
	var row: Variant = _store.table(_world, ROOM_STATE).get("room")
	if row is Dictionary:
		for field in ROOM_FIELDS: row[field] = _state[field]
		row.room = _state.room
		row.tips = _state.tips
	var context: Variant = _rooms.get(_bound)
	if context is Dictionary:
		context.access_paths = _access_paths
		context.walkable_cells = _walkable_cells
		context.walkable_key = _walkable_key
	_bound = ""

## The plot a room keeps the content's own hatches on: the starting one.
static func _start_plot() -> String:
	var start: Array = Grid.definition().start.guest
	return Grid.key(int(start[0]), int(start[1]))

## Room `key`'s definition with its plot shape's hatches (#93), and its inlets in the
## order pipes take them.
func _room_shape(key: String) -> Dictionary:
	if not _shapes.has(key):
		var room: Dictionary = _configuration.room
		if key != "" and key != _start_plot():
			var at := Grid.cell(key)
			var shape := Grid.shape(at.x, at.y)
			room = GuestRoom.shaped(room, int(shape["in"]), int(shape.out))
		_shapes[key] = {"room": room, "inlets": GuestRoom.inlets(room)}
	return _shapes[key]

## A new room's pieces: its own starter belt and stools, and the content's extra pieces.
func _room_objects(key: String) -> Array:
	var backdrop := int(_configuration.floor.backdrop_rows)
	var starters := GuestRoom.objects(_configuration.room, backdrop).map(func(o): return str(o.id))
	var objects := GuestRoom.objects(_room_shape(key).room, backdrop)
	objects.append_array(_configuration.objects.filter(func(o): return not starters.has(str(o.id))).duplicate(true))
	return objects

## Market plates come out of the first inlet the belt starts from (the first inlet when
## no belt does), so a player's belt decides (room belts, 2026-12-24).
func _market_inlet() -> Dictionary:
	var all: Array = _room_shape(_bound).inlets
	for inlet in all:
		if _inlet_fed(inlet): return inlet
	return all[0]

## Whether belt starts from an inlet (its mouth tile takes plates from the wall).
func _inlet_fed(inlet: Dictionary) -> bool:
	return _object_by_id(GuestRoom.belt_id(Vector2i(int(inlet.mouth_x), int(inlet.mouth_y)))).get("ins", []).has(str(inlet.side))

## Floor paint in a guest room (#90): every pattern is in the palette, and a
## stroke pays each pattern's price for every tile it changes. A room keeps its
## own painted tiles (`room.painted`). Belt tiles are skipped. A stroke that
## runs out of cash stops there: the tiles before it stay painted.
func _room_floor(request: Dictionary) -> Dictionary:
	match request.get("type"):
		"floor_select":
			var id: Variant = request.get("style_id", "")
			if not id is String or (id != "" and BuildPalette.floor_style(id).is_empty()): return {"ok": false, "reason": "unknown_style"}
			if _state.editor.layer != "floor": return {"ok": false, "reason": "floor_required"}
			if id == "": _state.editor.erase("floor_brush")
			else: _state.editor.floor_brush = id
			_state.editor.selected_id = ""
			return {"ok": true}
		"floor_paint":
			var brush := str(_state.editor.get("floor_brush", ""))
			var style := BuildPalette.floor_style(brush)
			if _state.editor.layer != "floor" or style.is_empty(): return {"ok": false, "reason": "brush_required"}
			var cells: Variant = request.get("cells")
			if not cells is Array or cells.size() > 4096: return {"ok": false, "reason": "invalid_cells"}
			for at in cells:
				if not at is Dictionary or not _valid_point(at, _configuration.floor) or int(at.y) < int(_configuration.floor.get("backdrop_rows", 0)): return {"ok": false, "reason": "invalid_cells"}
			var painted: Dictionary = _state.room.get("painted", {})
			var price := int(style.tile_price)
			var spent := 0
			var short := 0
			for at in cells:
				var cell := Vector2i(int(at.x), int(at.y))
				var key := "%s,%s" % [cell.x, cell.y]
				if painted.get(key, "cream") == brush: continue
				if int(_state.coins) < price:
					short = price - int(_state.coins)
					break
				_state.coins = int(_state.coins) - price
				spent += price
				if brush == "cream": painted.erase(key)
				else: painted[key] = brush
			_state.room.painted = painted
			return {"ok": true, "changed": spent > 0 or brush == "cream", "spent": spent, "short": short}
	return {"ok": false, "reason": "unknown_command"}

## Belt is part of the room, not goods: it is drawn on the Belt tab, free (room belts, 2026-12-24).
static func _room_fixture(object: Dictionary) -> bool:
	return object.get("kind") == "belt"

## Binds the open room again (after stepping or a command on another room).
func _bind_open() -> void:
	if not _rooms.is_empty(): _bind_room(open_room())

## Every room's generator state into its row, for saving and copying.
func _store_random_states() -> void:
	_park_room()
	for key in _rooms:
		_store.table(ROOM_WORLD_PREFIX + key, ROOM_STATE).room.random_state = str(_rooms[key].random.state)
	_bind_open()

## Brings the rooms in line with the grid after a grid command: every guest
## room plot has a world, and a plot that is no longer a guest room drops its
## world. Kitchens keep their own records (`_sync_kitchens`, #100). Every piece
## in a dropped room (its stools, decor) sells for its full price (#90), and a
## sold jar pays out what it held.
func _sync_rooms() -> void:
	if _rooms.is_empty(): return
	var wanted := {}
	for key in _state.grid.plots:
		if Grid.is_room(_state.grid, key, "guest"): wanted[key] = true
	for key in _rooms.keys():
		if wanted.has(key): continue
		var world: String = ROOM_WORLD_PREFIX + key
		for object in Layout.rows(_store, world):
			if not _room_fixture(object): _state.coins = int(_state.coins) + int(BuildPalette.good_for(object).get("price", 0))
		var row: Dictionary = _store.table(world, ROOM_STATE).room
		_state.coins = int(_state.coins) + int(row.tips.jar.balance)
		_store.drop_world(world)
		_rooms.erase(key)
	for key in wanted:
		if not _rooms.has(key): _create_room(key)
	_room_keys = _rooms.keys()
	_room_keys.sort()

## Enters another guest room: it becomes the open room, drawn and heard. Edit
## and any selection end, since they belong to the room that was open.
func _enter_room(key: String) -> Dictionary:
	if _rooms.is_empty(): return {"ok": false, "reason": "no_rooms"}
	if not _rooms.has(key): return {"ok": false, "reason": "not_guest_room"}
	if key == open_room(): return {"ok": true, "changed": false}
	_state.open_room = key
	_state.mode = "live"
	_state.editor.selected_id = ""
	_state.editor.erase("floor_brush")
	return {"ok": true, "changed": true, "room": key}

## Cash a minute a room earned over the last simulated minute (over its whole
## run if shorter), measured from its sales since the app opened.
func room_rate(key: String) -> int:
	var context: Dictionary = _rooms.get(key, {})
	if context.is_empty(): return 0
	var window := minf(60.0, float(context.seen))
	if window <= 0.0: return 0
	var cash := 0
	for sale in context.sales:
		if float(context.seen) - float(sale[0]) < 60.0: cash += int(sale[1])
	return roundi(float(cash) * 60.0 / window)

## What the grid shows for each guest room: name, cash a minute, total since
## the app opened, notes waiting, the drop signal.
func _rooms_view() -> Dictionary:
	var view := {}
	for key in _room_keys:
		var bound: bool = key == _bound
		var row: Dictionary = _store.table(ROOM_WORLD_PREFIX + key, ROOM_STATE).get("room", {})
		var tips: Dictionary = _state.tips if bound else row.tips
		var room: Dictionary = _state.room if bound else row.room
		view[key] = {"key": key, "name": str(_state.grid.plots.get(key, {}).get("name", "")), "open": key == open_room(),
			"per_minute": room_rate(key), "total": int(_rooms[key].total), "notes": Tips.total(tips.cash), "piles": tips.cash.size(),
			"piles_max": int(_configuration.room.get("tip_piles_max", 6)), "drops": int(room.drops),
			"losing": GuestRoom.losing(room, float(_state.elapsed if bound else row.elapsed), _configuration.room),
			"seats": Layout.rows(_store, ROOM_WORLD_PREFIX + key).filter(func(object): return object.kind == "seat").size(),
			"events": _rooms[key].events.size()}
	return view

## The grid with each kitchen's plates sent in the last minute (#93) and its rush bar (#96).
func _grid_view() -> Dictionary:
	var view := Grid.snapshot(_state)
	for p in view.plots:
		if p.get("kind") != "kitchen": continue
		p.sent_per_minute = _kitchen_rate(p.key)
		p.rush = Rush.view(Rush.of(_state.kitchens[p.key]))
	return view

## Plates a kitchen sent down its pipes a minute, over the last minute (or since it began).
func _kitchen_rate(key: String) -> int:
	if not _sends.has(key): return 0
	var now := float(_state.pipes.clock)
	var window := minf(60.0, now - float(_sends[key].since))
	if window <= 0.0: return 0
	return roundi(_sends[key].at.filter(func(t): return now - t < 60.0).size() * 60.0 / window)

## What rides the pipes this instant, for the grid's drawing (read only).
func pipe_traffic() -> Dictionary:
	return {"clock": float(_state.pipes.clock) + _remainder, "riding": _state.pipes.riding}

func _room_command(request: Dictionary) -> Dictionary:
	if not _state.get("room") is Dictionary: return {"ok": false, "reason": "no_room"}
	match request.type:
		# Takes every note pile at full value (the grid tile's Collect button).
		"room_collect":
			var piles: Array = _state.tips.cash.duplicate(true)
			if piles.is_empty(): return {"ok": false, "reason": "no_cash"}
			var value := Tips.total(piles)
			_state.tips.cash = []
			_state.coins = mini(MAX_EXACT_INTEGER, int(_state.coins) + value)
			return {"ok": true, "changed": true, "amount": value, "piles": piles}
		# Fills open tiles beside the stools with $5 notes up to the pile cap.
		"room_cheat_fill_notes":
			var added := 0
			for seat in _objects():
				if seat.kind != "seat": continue
				for cell in Tips.around(_point(seat)):
					if _state.tips.cash.size() >= int(_configuration.room.get("tip_piles_max", 6)): break
					if _cash_cell_open(cell):
						_state.tips.cash.append({"x": cell.x, "y": cell.y, "amount": 5})
						added += 1
			return {"ok": true, "changed": added > 0, "added": added}
		# A working fixture layout: a free stool on every free tile beside the
		# loop's long sides, facing it.
		"room_cheat_fill":
			var backdrop := int(_configuration.floor.backdrop_rows)
			var added := 0
			var cells := _occupancy()
			var entrance := _point(_configuration.floor.entrance)
			for row in [1, 5]:
				for x in range(1, 6):
					var cell := Vector2i(x, row + backdrop)
					if cells.has(cell) or cell == entrance or Tips.pile_at(_state, cell) >= 0: continue
					while not _object_by_id("editor-object-%s" % _state.next_object_id).is_empty(): _state.next_object_id += 1
					var seat := {"id": "editor-object-%s" % _state.next_object_id, "kind": "seat", "x": cell.x, "y": cell.y,
						"facing": "south" if row == 1 else "north", "inventory_id": "stool-plain"}
					# Only stools that touch the belt (#108).
					if not _reaches_belt(seat): continue
					_state.next_object_id += 1
					_store.set_row(_world, "layout", str(seat.id), seat)
					added += 1
			if added > 0: _rebuild_access()
			return {"ok": true, "changed": added > 0, "added": added}
	return {"ok": false, "reason": "unknown_command"}

## Whether a pipe feeds the room: then no market plates come (#93).
func _room_piped() -> bool:
	return _inbound.has(_bound) if _inbound != null else not Grid.inbound(_state.grid, _bound).is_empty()

## After the grid changes: outlets with a pipe serve, a pipe that is gone loses its plates,
## and a room forgets the inlets nothing runs into.
func _sync_pipes() -> void:
	for key in _state.kitchens:
		Kitchen.set_piped(_state.kitchens[key], _state.grid.plots[key].outs.map(func(out): return out.to != ""))
	Pipes.prune(_state.pipes, _state.grid)
	for key in _room_keys:
		var data: Dictionary = _state.room if key == _bound else _store.table(ROOM_WORLD_PREFIX + key, ROOM_STATE).room.room
		var used := Grid.inbound(_state.grid, key).map(func(pipe): return str(pipe[2]))
		for record in [data.lost, data.came]:
			for inlet in record.keys():
				if not used.has(inlet): record.erase(inlet)

## A plate onto an inlet's mouth tile, if belt there starts from the inlet and is free.
func _place_plate(inlet: Dictionary, recipe_id: String, source: String, events: Array) -> bool:
	var tile := _object_by_id(GuestRoom.belt_id(Vector2i(int(inlet.mouth_x), int(inlet.mouth_y))))
	if tile.is_empty() or tile.dish != null or not tile.get("ins", []).has(str(inlet.side)): return false
	tile.dish = {"id": "dish-%s" % _state.next_dish_id, "recipe_id": recipe_id}
	tile.from = "wall:" + str(inlet.side)
	_state.next_dish_id += 1
	events.append({"type": "plate_in", "source": source, "hatch_id": inlet.id, "belt_id": tile.id, "dish_id": tile.dish.id})
	return true

func _customer_number(key: String) -> float:
	return float(_configuration.get("customers", {}).get(key, 0.0))

## Floor reachable on foot from the door, with the routes to it.
func _door_flood() -> Dictionary:
	var door := _point(_configuration.floor.entrance)
	return Navigation.flood([door], Vector2(door), _walkable(), _occupancy())

## The way into chair `index` from floor in `reachable` (a flood): a guest walks
## to the nearest of the chair's own entrance tiles, then steps into it (#109).
## {path, tile} or {} when there is none.
func _way_in(seat: Dictionary, index: int, reachable: Dictionary) -> Dictionary:
	var best := {}
	var best_length := INF
	var cell: Vector2i = Seats.chairs(seat)[index].cell
	for way in Seats.ways(seat, index):
		if not reachable.has(way.tile) or float(reachable[way.tile].length) >= best_length: continue
		best_length = float(reachable[way.tile].length)
		var path := Navigation.route_to(reachable, way.tile)
		path.append({"x": cell.x, "y": cell.y})
		best = {"path": path, "tile": {"x": way.tile.x, "y": way.tile.y}}
	return best

## Every seat's way in from the door, per chair ({} for a chair nobody can reach).
func _rebuild_access() -> void:
	_access_paths.clear()
	var reachable := _door_flood()
	for object in _objects():
		if object.kind != "seat": continue
		var ways: Array = []
		for chair in Seats.chairs(object): ways.append(_way_in(object, int(chair.index), reachable))
		_access_paths[object.id] = ways

func _service_index() -> Dictionary:
	# One pass serves a batch of read-only service queries: cell occupancy and
	# reverse belt links, replacing a linear lookup per cell and route step.
	var upstream := {}
	var cells := _occupancy()
	for object in _objects():
		if object.kind != "belt": continue
		for side in object.get("outs", []):
			var target: Variant = cells.get(Vector2i(int(object.x), int(object.y)) + Kitchen.VEC[side])
			if target is Dictionary and target.kind == "belt" and target.get("ins", []).has(Kitchen.OPP[side]):
				upstream.get_or_add(str(target.id), []).append(object)
	return {"cells": cells, "upstream": upstream}

## The belt tiles a chair takes plates from: its reach sides that touch belt (#109).
func _reached_belts(seat: Dictionary, chair: int, cells := {}) -> Array:
	if cells.is_empty(): cells = _occupancy()
	var result: Array = []
	var chairs := Seats.chairs(seat)
	if chair < 0 or chair >= chairs.size(): return result
	var at: Vector2i = chairs[chair].cell
	for side in chairs[chair].reach:
		var tile: Variant = cells.get(at + Seats.SIDES[side])
		if tile != null and tile.kind == "belt": result.append(tile)
	return result

## Belt tiles any chair of a seat reaches.
func _seat_belts(seat: Dictionary, cells := {}) -> Array:
	var result: Array = []
	for chair in Seats.chairs(seat):
		for tile in _reached_belts(seat, int(chair.index), cells):
			if not result.has(tile): result.append(tile)
	return result

## Whether a seat's chair `chair` has a way in from the door; with no chair,
## whether any of its chairs has (#109).
func _seat_reachable(seat: Dictionary, chair := -1) -> bool:
	var ways: Array = _access_paths.get(seat.id, [])
	if chair >= 0: return chair < ways.size() and not ways[chair].is_empty()
	return ways.any(func(way): return not way.is_empty())

func _upstream_belts(target_id: String, index: Dictionary) -> Dictionary:
	# Belts whose route reaches target_id, including the target itself.
	var reached := {target_id: true}
	var queue: Array = [target_id]
	var cursor := 0
	while cursor < queue.size():
		for tile in index.upstream.get(queue[cursor], []):
			if not reached.has(tile.id):
				reached[tile.id] = true
				queue.append(tile.id)
		cursor += 1
	return reached

## What reaches a seat's chair `chair` (every chair when -1): {active, reason,
## ready, menu, front}. Dishes are named without their plate: guests ask for the food (#94).
func _seat_service(seat: Dictionary, index := {}, chair := -1) -> Dictionary:
	var result := {"active": false, "reason": "no_belt", "ready": [], "menu": [], "front": ""}
	if index.is_empty(): index = _service_index()
	var belts := _seat_belts(seat, index.cells) if chair < 0 else _reached_belts(seat, chair, index.cells)
	if belts.is_empty():
		return result
	for belt in belts:
		if belt.dish != null and result.front == "": result.front = Kitchen.dish_on_any(belt.dish.recipe_id)
	if not _seat_reachable(seat, chair):
		result.reason = "no_access"
		return result
	var reaching := {}
	for belt in belts: reaching.merge(_upstream_belts(belt.id, index))
	for object in _objects():
		if object.kind == "belt" and object.dish != null and reaching.has(object.id):
			var dish := Kitchen.dish_on_any(object.dish.recipe_id)
			if not result.ready.has(dish): result.ready.append(dish)
	# What comes in is the room's menu: market nigiri always, or with a pipe what each
	# inlet's pipe last brought (#93).
	var coming: Array = []
	if not _room_piped(): coming.append([_market_inlet(), str(_configuration.room.market.recipe_id)])
	else:
		for key in _state.room.came:
			var last: Dictionary = _state.room.came[key]
			if float(_state.elapsed) - float(last.at) < float(_configuration.room.piped_menu_seconds): coming.append([_room_shape(_bound).inlets[int(key)], Kitchen.dish_on_any(str(last.dish))])
	for entry in coming:
		var inlet: Dictionary = entry[0]
		if _inlet_fed(inlet) and reaching.has(GuestRoom.belt_id(Vector2i(int(inlet.mouth_x), int(inlet.mouth_y)))) and not result.menu.has(entry[1]): result.menu.append(entry[1])
	result.active = not result.ready.is_empty() or not result.menu.is_empty()
	result.reason = "" if result.active else "no_supply"
	return result

func _preference_for(choices: Array) -> String:
	var recipes: Array = []
	for choice in choices:
		for recipe in choice.service.ready + choice.service.menu:
			if not recipes.has(recipe):
				recipes.append(recipe)
	recipes.sort()
	return str(recipes[_random.randi_range(0, recipes.size() - 1)])

func _choose_useful_seat(choices: Array, preferred: String) -> Dictionary:
	# Prefer an immediate match, then matching food en route, then the menu. Distance breaks service-quality ties; RNG breaks equal ties.
	var best: Array = []
	var rank := 99
	var length := 2147483647
	for choice in choices:
		var service: Dictionary = choice.service
		var candidate_rank := 0 if service.front == preferred else 1 if service.ready.has(preferred) else 2 if service.menu.has(preferred) else 3 if not service.ready.is_empty() else 4
		var candidate_length: int = choice.path.size()
		if candidate_rank < rank or (candidate_rank == rank and candidate_length < length):
			best.clear()
			rank = candidate_rank
			length = candidate_length
		if candidate_rank == rank and candidate_length == length:
			best.append(choice)
	return best[_random.randi_range(0, best.size() - 1)]

func _new_visit_fields(customer: Dictionary) -> void:
	_initialize_customer_layout(customer)
	customer.first_dish_received = false
	customer.preferred_recipe_id = ""
	customer.preference_phase = "pending"
	customer.preference_elapsed = 0.0
	customer.preference_phase_elapsed = 0.0
	customer.happy_elapsed = 0.0
	customer.waiting_elapsed = 0.0
	customer.restless = false
	customer.yielding = false
	customer.render_offset_x = 0.0
	customer.render_offset_y = 0.0
	customer.fullness = 0.0
	customer.appetite_target = _random.randf_range(_customer_number("fullness_min"), _customer_number("fullness_max"))
	customer.meal_fullness = 0.0
	customer.meal_duration = float(_configuration.service.eating_seconds)
	customer.departure_reason = ""
	customer.entrance_wait_elapsed = 0.0
	customer.merge(Tips.VISIT_FIELDS.duplicate(true), true)
	customer.merge(Customers.SEAT_FIELDS.duplicate(true), true)

## Free chairs a guest can take (#109): every chair is a seat for one, whatever
## seat it belongs to. Free, with a way in and food coming.
## [{seat, chair, path, service}].
func _arrival_seat_choices() -> Array:
	var choices: Array = []
	var index := _service_index()
	var held := _held_chairs()
	for seat in _objects():
		if seat.kind != "seat": continue
		var ways: Array = _access_paths.get(seat.id, [])
		for chair in ways.size():
			if ways[chair].is_empty() or held.has("%s#%s" % [seat.id, chair]): continue
			var service := _seat_service(seat, index, chair)
			if service.active: choices.append({"seat": seat, "chair": chair, "path": ways[chair].path, "service": service})
	return choices

## Chairs any guest holds (seated or on the way), keyed `seat id#chair`.
func _held_chairs() -> Dictionary:
	var held := {}
	for customer in _customers():
		if not str(customer.seat_id).is_empty() and _holds_seat(customer): held["%s#%s" % [customer.seat_id, customer.chair]] = true
	return held

## The guest holding a seat's chair, or {}.
func _chair_holder(seat_id: String, chair: int, excluding_customer := "") -> Dictionary:
	for customer in _customers():
		if customer.id != excluding_customer and customer.seat_id == seat_id and int(customer.chair) == chair and _holds_seat(customer): return customer
	return {}

func _assign_arrival_seat(customer: Dictionary, choice: Dictionary, preferred: String) -> void:
	customer.seat_id = choice.seat.id
	customer.chair = int(choice.chair)
	customer.phase = "walking"
	customer.path = choice.path.duplicate(true)
	customer.path_index = 0
	customer.preferred_recipe_id = preferred
	customer.entrance_wait_elapsed = 0.0
	customer.facing = _direction_toward(Vector2(float(customer.x), float(customer.y)), Vector2(float(customer.path[0].x), float(customer.path[0].y)))
	_set_visual(customer, "walk")

func _step_arrivals(delta: float, events: Array) -> void:
	if not _state.entrance_open:
		return
	_state.arrival_remaining = maxf(0.0, float(_state.arrival_remaining) - delta)
	if float(_state.arrival_remaining) > 0.000000001:
		return
	var entrance := _point(_configuration.floor.entrance)
	# A new arrival never materializes inside an existing visitor at the door.
	for customer in _customers():
		if customer.has("street_walk") or customer.phase == "entrance_wait" or _render_position(customer).distance_to(Vector2(entrance)) < _customer_number("personal_space"):
			return
	var choices := _arrival_seat_choices()
	var preferred := ""
	var choice: Dictionary = {}
	if not choices.is_empty():
		# Keep the established random draw order for immediate admissions.
		preferred = _preference_for(choices)
		choice = _choose_useful_seat(choices, preferred)
	var customer := {
		"id": "customer-%s" % _state.next_customer_id,
		"x": float(entrance.x), "y": float(entrance.y),
		"seat_id": "", "phase": "entrance_wait",
		"path": [], "path_index": 0,
		"meal_dish": null, "meal_elapsed": 0.0,
		"appearance": _random.randi_range(0, 3),
		"facing": "south", "visual_phase": "stand", "visual_elapsed": 0.0,
	}
	_new_visit_fields(customer)
	_initialize_navigation(customer, Vector2(entrance))
	if not choice.is_empty(): _assign_arrival_seat(customer, choice, preferred)
	if GuestRoom.street_walks(_configuration.room):
		GuestRoom.begin_walk(customer, "enter")
		_set_visual(customer, "walk")
	_state.next_customer_id += 1
	_store.set_row(_world, "customer", str(customer.id), customer)
	_state.stats.arrivals += 1
	events.append({"type": "arrived", "customer_id": customer.id, "seat_id": customer.seat_id, "preferred_recipe_id": preferred})
	var jitter := float(_configuration.service.arrival_jitter_seconds)
	_state.arrival_remaining = float(_configuration.service.arrival_seconds) + _random.randf_range(-jitter, jitter)

func _set_preference(customer: Dictionary, phase: String) -> void:
	if customer.preference_phase != phase:
		customer.preference_phase = phase
		customer.preference_phase_elapsed = 0.0

func _customer_event(kind: String, customer: Dictionary) -> Dictionary:
	return {"type": kind, "customer_id": customer.id, "seat_id": customer.seat_id, "recipe_id": customer.preferred_recipe_id, "x": customer.x, "y": customer.y}

func _exit_route(customer: Dictionary) -> Dictionary:
	# From their chair a guest steps out through one of its entrances (#109).
	if _in_own_seat(customer): return _seat_route(customer, false)
	return _route_from_position(customer, _point(_configuration.floor.entrance))

## A guest's chair: {index, cell, faces, reach, enter}, or {} without a seat.
func _chair_of(customer: Dictionary) -> Dictionary:
	var chairs := Seats.chairs(_object_by_id(str(customer.get("seat_id", ""))))
	var index := int(customer.get("chair", 0))
	return chairs[index] if index >= 0 and index < chairs.size() else {}

## The cell a guest's foot is on, when it is inside their own seat's footprint.
func _in_own_seat(customer: Dictionary) -> bool:
	var seat := _object_by_id(str(customer.get("seat_id", "")))
	if seat.is_empty(): return false
	var position := Vector2(float(customer.x), float(customer.y))
	var cell := Vector2i(position.round())
	return cell in Seats.tiles(seat) and Vector2(cell).distance_to(position) < 0.5 - 0.000001

## A route into (or, `inward` false, out of) a guest's chair through one of its
## entrances (#109). Entering: walk to an entrance tile, then step into the
## chair. Leaving: step out onto an entrance tile, then on to the door.
## {path, origin} or {}.
func _seat_route(customer: Dictionary, inward: bool) -> Dictionary:
	var seat := _object_by_id(str(customer.seat_id))
	var chairs := Seats.chairs(seat)
	var index := int(customer.get("chair", 0))
	if chairs.is_empty() or index >= chairs.size(): return {}
	var position := Vector2(float(customer.x), float(customer.y))
	var inside := _in_own_seat(customer)
	var here := Vector2i(position.round())
	var door := _point(_configuration.floor.entrance)
	var best := {}
	var best_length := INF
	var reachable := {}
	if inward and not inside:
		for anchor in _navigation_anchors(customer):
			var flood := Navigation.flood([anchor], position, _walkable(), _occupancy())
			for cell in flood:
				if not reachable.has(cell) or float(flood[cell].length) < float(reachable[cell].length): reachable[cell] = flood[cell]
	for way in Seats.ways(seat, index):
		# The way's cells in walking order: entrance tile, then the chair.
		var cells: Array[Vector2i] = [way.tile, chairs[index].cell]
		var path: Array = []
		var length := 0.0
		if inward:
			if inside:
				var at := cells.find(here)
				if at < 1: continue
				for cell in cells.slice(at): path.append({"x": cell.x, "y": cell.y})
				if position.distance_to(Vector2(here)) <= 0.000001: path.pop_front()
				length = float(cells.size() - at)
			else:
				if not reachable.has(way.tile): continue
				path = Navigation.route_to(reachable, way.tile)
				var record: Dictionary = reachable[way.tile]
				if position.distance_to(Vector2(record.anchor)) > 0.000001: path.push_front({"x": record.anchor.x, "y": record.anchor.y})
				for cell in cells.slice(1): path.append({"x": cell.x, "y": cell.y})
				length = float(record.length) + cells.size() - 1
		else:
			cells.reverse()
			var at := cells.find(here)
			if at < 0 or at == cells.size() - 1: continue
			var outside: Vector2i = cells[cells.size() - 1]
			if _occupancy().has(outside) or not _walkable().has(outside): continue
			var onward := [] if outside == door else _walk_path(outside, door)
			if onward.is_empty() and outside != door: continue
			if position.distance_to(Vector2(here)) > 0.000001: path.append({"x": here.x, "y": here.y})
			for cell in cells.slice(at + 1): path.append({"x": cell.x, "y": cell.y})
			path.append_array(onward)
			length = float(path.size())
		if length >= best_length: continue
		best_length = length
		best = {"path": path, "origin": {"x": position.x, "y": position.y}}
	return best

func _begin_street_exit(customer: Dictionary) -> void:
	# The exit route ends on the door tile's centre; this only clears rounding.
	customer.x = float(_configuration.floor.entrance.x)
	customer.y = float(_configuration.floor.entrance.y)
	GuestRoom.begin_walk(customer, "exit")
	customer.yielding = false
	_clear_seated_route(customer)
	_set_visual(customer, "walk")

func _step_customers(delta: float, events: Array) -> void:
	var departed: Array = []
	for customer in _customers():
		customer.layout_pending = false
		if customer.has("street_walk"):
			if GuestRoom.step_walk(customer, delta, float(_configuration.service.walking_cells_per_second), _configuration.room, GuestRoom.door_busy(customer, _customers().filter(func(other): return other.id != customer.id), _configuration.room)):
				var leaving: bool = customer.street_walk.direction == "exit"
				customer.erase("street_walk")
				if leaving:
					departed.append(customer)
					events.append({"type": "departed", "customer_id": customer.id, "reason": customer.departure_reason})
				elif customer.phase == "entrance_wait":
					_set_visual(customer, "stand")
			continue
		if customer.phase == "standing":
			customer.standing_elapsed = _clock_advance(float(customer.standing_elapsed), delta)
			if not _try_reseat(customer):
				_step_standing(customer, delta)
				continue
		if customer.phase == "entrance_wait":
			# An unadmitted visitor has not started a meal preference or a route.
			# They stay at the door rather than borrowing trapped-guest wandering.
			if customer.has("street_walk"): continue
			var choices := _arrival_seat_choices()
			if not choices.is_empty():
				var preferred := _preference_for(choices)
				_assign_arrival_seat(customer, _choose_useful_seat(choices, preferred), preferred)
				events.append(_customer_event("seat_assigned", customer))
			else:
				customer.entrance_wait_elapsed = _clock_advance(float(customer.entrance_wait_elapsed), delta)
				if float(customer.entrance_wait_elapsed) + 0.000000001 >= _customer_number("entrance_wait_seconds"):
					if GuestRoom.street_walks(_configuration.room):
						customer.phase = "leaving"
						customer.departure_reason = "no_seat"
						customer.entrance_wait_elapsed = 0.0
						_begin_street_exit(customer)
					else:
						departed.append(customer)
						events.append({"type": "departed", "customer_id": customer.id, "reason": "no_seat"})
			continue
		customer.visual_elapsed = _clock_advance(float(customer.visual_elapsed), delta)
		if customer.navigation_mode == "wander":
			customer.wander_elapsed = _clock_advance(float(customer.wander_elapsed), delta)
		customer.preference_phase_elapsed = _clock_advance(float(customer.preference_phase_elapsed), delta)
		if customer.preference_phase == "satisfied":
			customer.happy_elapsed = customer.preference_phase_elapsed
			if float(customer.happy_elapsed) + 0.000000001 >= _customer_number("happy_seconds"):
				_set_preference(customer, "complete")
		elif customer.preference_phase == "expired" and customer.first_dish_received and float(customer.preference_phase_elapsed) + 0.000000001 >= _customer_number("happy_seconds"):
			_set_preference(customer, "complete")
		match customer.phase:
			"walking", "leaving":
				if customer.visual_phase == "stand-up":
					if float(customer.visual_elapsed) + 0.000000001 >= _transition_seconds("standing_seconds"):
						_set_visual(customer, "walk")
					continue
				var finished := _step_navigation(customer, delta)
				if finished:
					if customer.phase == "leaving":
						if GuestRoom.street_walks(_configuration.room):
							_begin_street_exit(customer)
						else:
							departed.append(customer)
							events.append({"type": "departed", "customer_id": customer.id, "reason": customer.departure_reason})
					else:
						customer.phase = "eating" if customer.meal_dish != null else "waiting"
						_clear_seated_route(customer)
						customer.facing = _chair_facing(customer)
						customer.render_offset_x = 0.0
						customer.render_offset_y = 0.0
						_set_visual(customer, "eat" if customer.meal_dish != null else "sit-down" if _transition_seconds("sitting_seconds") > 0.0 else "seated-wait")
			"waiting":
				if customer.visual_phase == "sit-down":
					if float(customer.visual_elapsed) + 0.000000001 < _transition_seconds("sitting_seconds"):
						continue
					_set_visual(customer, "seated-wait")
				if customer.preference_phase == "pending":
					# A manually admitted door guest chooses their preference only in Live.
					if customer.preferred_recipe_id.is_empty():
						var service := _seat_service(_object_by_id(customer.seat_id), {}, int(customer.chair))
						var recipes: Array = service.ready + service.menu
						if recipes.is_empty(): recipes = _state.recipe_book.discovered.duplicate()
						if recipes.is_empty(): continue
						recipes.sort()
						customer.preferred_recipe_id = str(recipes[_random.randi_range(0, recipes.size() - 1)])
					_set_preference(customer, "active")
				if customer.preference_phase == "active":
					customer.preference_elapsed = minf(_customer_number("preference_seconds"), _clock_advance(float(customer.preference_elapsed), delta))
					if float(customer.preference_elapsed) + 0.000000001 >= _customer_number("preference_seconds"):
						_set_preference(customer, "expired")
						events.append(_customer_event("preference_expired", customer))
				_step_tea(customer, delta, events)
				# Waiting for tea: passing dishes stay on the belt and impatience pauses.
				if customer.tea_phase in ["requested", "pouring"]: continue
				var seat := _object_by_id(customer.seat_id)
				# A plate comes only from a belt tile the guest's chair reaches (#109).
				var taken := false
				for tile in _reached_belts(seat, int(customer.chair)):
					if tile.dish != null and (customer.preference_phase != "active" or Kitchen.dish_on_any(tile.dish.recipe_id) == customer.preferred_recipe_id):
						_take_dish(customer, seat, tile, events)
						taken = true
						break
				if taken: continue
				customer.waiting_elapsed = _clock_advance(float(customer.waiting_elapsed), delta)
				if not customer.restless and float(customer.waiting_elapsed) + 0.000000001 >= _customer_number("restless_seconds"):
					customer.restless = true
					events.append(_customer_event("customer_restless", customer))
				if float(customer.waiting_elapsed) + 0.000000001 >= _customer_number("leave_seconds"):
					_begin_leaving(customer, "unfed")
					events.append(_customer_event("visit_abandoned", customer))
			"eating":
				customer.meal_elapsed = _clock_advance(float(customer.meal_elapsed), delta)
				if float(customer.meal_elapsed) + 0.000000001 >= float(customer.meal_duration):
					_finish_meal(customer, events)
	for customer in departed:
		_store.remove_row(_world, "customer", str(customer.id))

func _take_dish(customer: Dictionary, seat: Dictionary, tile: Dictionary, events: Array) -> void:
	var matched: bool = not customer.first_dish_received and customer.preference_phase == "active" and Kitchen.dish_on_any(tile.dish.recipe_id) == customer.preferred_recipe_id
	customer.meal_dish = tile.dish
	customer.meal_elapsed = 0.0
	customer.meal_duration = float(_configuration.service.eating_seconds)
	customer.meal_fullness = 1.0
	var jitter := _customer_number("eating_jitter_seconds")
	customer.meal_duration += _random.randf_range(-jitter, jitter)
	customer.meal_fullness = _random.randf_range(_customer_number("dish_fullness_min"), _customer_number("dish_fullness_max"))
	customer.first_dish_received = true
	customer.waiting_elapsed = 0.0
	customer.restless = false
	customer.phase = "eating"
	_set_visual(customer, "eat")
	if matched:
		customer.requested_dish_id = str(customer.meal_dish.id)
		_set_preference(customer, "satisfied")
		customer.happy_elapsed = 0.0
		events.append(_customer_event("preference_matched", customer))
	elif not customer.preference_phase in ["satisfied", "expired"]:
		_set_preference(customer, "complete")
	var source_belt := _belt_view(tile)
	tile.dish = null
	tile.from = ""
	events.append({"type": "eating_started", "customer_id": customer.id, "dish_id": customer.meal_dish.id, "recipe_id": customer.meal_dish.recipe_id, "seat_id": seat.id, "source_belt":source_belt, "taken_at":float(_state.elapsed)})

## The way a guest looks once in their chair.
func _chair_facing(customer: Dictionary) -> String:
	var chair := _chair_of(customer)
	return Seats.FACING_OF[chair.faces] if not chair.is_empty() else str(_object_by_id(customer.seat_id).get("facing", customer.facing))

func _begin_leaving(customer: Dictionary, reason: String) -> void:
	customer.phase = "leaving"
	customer.departure_reason = reason
	_decide_tip(customer)
	customer.yielding = false
	_set_visual(customer, "stand-up" if _transition_seconds("standing_seconds") > 0.0 else "walk")
	_replan_navigation(customer)

func _finish_meal(customer: Dictionary, events: Array) -> void:
	var dish: Dictionary = customer.meal_dish
	var price := int(_configuration.recipes.get(dish.recipe_id, Kitchen.dish(str(dish.recipe_id))).price)
	_state.coins += price
	_state.stats.sales += 1
	_state.stats.served += 1
	customer.bill = int(customer.bill) + price
	# Eating the dish they asked for raises the tip chance; serving it is not enough.
	if str(dish.id) == str(customer.requested_dish_id): customer.request_eaten = true
	customer.fullness += customer.meal_fullness
	# Consume and credit together: no reward is left pending in a save.
	customer.meal_dish = null
	customer.meal_elapsed = 0.0
	customer.meal_fullness = 0.0
	if float(customer.fullness) + 0.000000001 >= float(customer.appetite_target):
		_begin_leaving(customer, "satisfied")
	else:
		customer.phase = "waiting"
		customer.waiting_elapsed = 0.0
		customer.restless = false
		_set_visual(customer, "seated-wait")
	events.append({
		"type": "sale", "customer_id": customer.id, "seat_id": customer.seat_id,
		"dish_id": dish.id, "recipe_id": dish.recipe_id, "price": price,
		"x": customer.x, "y": customer.y,
	})

func _render_position(customer: Dictionary) -> Vector2:
	return Vector2(float(customer.x) + float(customer.render_offset_x), float(customer.y) + float(customer.render_offset_y))

func _foot_on_floor(position: Vector2, seat_id: String, objects: Array, floor_data: Dictionary, saved_state: Dictionary = {}) -> bool:
	var cell := Vector2i(floori(position.x + 0.5), floori(position.y + 0.5))
	if not _inside(cell, floor_data, saved_state):
		return false
	var object: Dictionary = _cells_of(objects).get(cell, {})
	if object.is_empty(): return true
	# A guest's own seat: they step onto their chair's tile (#109).
	return object.kind == "seat" and object.id == seat_id

func _walking_position_clear(position: Vector2, customer: Dictionary) -> bool:
	# Guests can pass through each other. Only furniture and floor boundaries
	# constrain walking, so another visitor can never deadlock a valid route.
	return _foot_on_floor(position, customer.seat_id, _objects(), _configuration.floor)

func _initialize_navigation(customer: Dictionary, origin: Vector2) -> void:
	customer.navigation_mode = "goal"
	customer.wander_elapsed = 0.0
	customer.path_origin = {"x": origin.x, "y": origin.y}
	customer.navigation_retry_elapsed = 0.0
	customer.wander_cursor = 0

func _clear_seated_route(customer: Dictionary) -> void:
	customer.navigation_mode = "goal"
	customer.wander_elapsed = 0.0
	customer.path_origin = {"x": customer.x, "y": customer.y}
	customer.path = []
	customer.path_index = 0
	customer.navigation_retry_elapsed = 0.0

func _navigation_speed(customer: Dictionary) -> float:
	var speed := float(_configuration.service.walking_cells_per_second)
	return speed * _customer_number("wander_speed_multiplier") if customer.navigation_mode == "wander" else speed

func _navigation_goal(customer: Dictionary) -> Vector2i:
	if customer.phase == "standing": return Vector2i(roundi(customer.x), roundi(customer.y))
	if customer.phase == "leaving": return _point(_configuration.floor.entrance)
	var chair := _chair_of(customer)
	return chair.cell if not chair.is_empty() else _point(_object_by_id(customer.seat_id))

func _navigation_anchors(customer: Dictionary) -> Array[Vector2i]:
	# The centerline lies on a cardinal segment. Replanning may reverse to its
	# previous cell, but must never round/teleport a fractional foot position.
	var position := Vector2(float(customer.x), float(customer.y))
	var candidates: Array[Vector2i] = []
	for x in [floori(position.x), ceili(position.x)]:
		for y in [floori(position.y), ceili(position.y)]:
			var cell := Vector2i(x, y)
			if candidates.has(cell) or not _inside(cell, _configuration.floor):
				continue
			if absf(position.x - x) > 0.000001 and absf(position.y - y) > 0.000001:
				continue
			var occupant := _object_at(cell)
			if not occupant.is_empty() and not (occupant.kind == "seat" and occupant.id == customer.seat_id and Vector2(cell).distance_to(position) < 0.5):
				continue
			var clear := true
			for fraction in [0.0, 0.25, 0.5, 0.75, 1.0]:
				if not _foot_on_floor(position.lerp(Vector2(cell), fraction), customer.seat_id, _objects(), _configuration.floor):
					clear = false
					break
			if clear:
				candidates.append(cell)
	return candidates

func _route_from_position(customer: Dictionary, goal: Vector2i, goal_id: String = "") -> Dictionary:
	var position := Vector2(float(customer.x), float(customer.y))
	var best := {}
	var best_length := INF
	for anchor in _navigation_anchors(customer):
		var route := _walk_path(anchor, goal, goal_id)
		if route.is_empty() and anchor != goal:
			continue
		var length := position.distance_to(Vector2(anchor)) + route.size()
		if length + 0.000001 >= best_length:
			continue
		if position.distance_to(Vector2(anchor)) > 0.000001:
			route.push_front({"x": anchor.x, "y": anchor.y})
		best = {"path": route, "origin": {"x": position.x, "y": position.y}}
		best_length = length
	return best

func _apply_navigation_route(customer: Dictionary, route: Dictionary) -> void:
	customer.path = route.path
	customer.path_origin = route.origin
	customer.path_index = 0

func _try_goal_route(customer: Dictionary) -> bool:
	if customer.phase != "leaving" and not _chair_holder(str(customer.seat_id), int(customer.chair), customer.id).is_empty():
		# Another guest took the stool while this one was cut off from it.
		return _try_reseat(customer)
	var route := _exit_route(customer) if customer.phase == "leaving" else _seat_route(customer, true)
	if route.is_empty():
		return false
	_apply_navigation_route(customer, route)
	customer.navigation_mode = "goal"
	customer.wander_elapsed = 0.0
	customer.navigation_retry_elapsed = 0.0
	return true

func _try_reachable_exit(customer: Dictionary) -> bool:
	# A blocked seat does not trap a visitor who can still reach the door.
	if customer.phase != "walking":
		return false
	if customer.meal_dish != null: return false
	var route := _exit_route(customer)
	if route.is_empty():
		return false
	# A newly reopened seat still takes priority over abandoning the visit.
	if _try_goal_route(customer):
		return true
	customer.phase = "leaving"
	customer.departure_reason = "seat_unreachable"
	customer.yielding = false
	_decide_tip(customer)
	# The visitor is already on their feet, possibly between tile centers.
	# Playing stand-up here would invent a seated pose and invalidate the save.
	_apply_navigation_route(customer, route)
	customer.navigation_mode = "goal"
	customer.wander_elapsed = 0.0
	customer.navigation_retry_elapsed = 0.0
	return true

func _choose_wander_route(customer: Dictionary) -> void:
	var position := Vector2(float(customer.x), float(customer.y))
	var reachable := {}
	var blocked := {}
	for cell in _occupancy(): blocked[cell] = true
	# Each of the at most two adjacent anchors needs one flood fill; only the
	# selected target's route is rebuilt from its predecessor map.
	reachable = Navigation.flood(_navigation_anchors(customer), position, _walkable(), blocked)
	var choices: Array[Vector2i] = []
	# Preserve stable row order independently of flood-fill and Dictionary order.
	for y in range(int(_configuration.floor.rows)):
		for x in range(int(_configuration.floor.columns)):
			var target := Vector2i(x, y)
			if reachable.has(target) and not blocked.has(target) and position.distance_to(Vector2(target)) >= 0.75:
				choices.append(target)
	customer.wander_cursor += 1
	if choices.is_empty():
		# One reachable tile is a legitimate trap. Stay on it and retry forever;
		# an empty wander route never counts as reaching the seat or entrance.
		_apply_navigation_route(customer, {"path": [], "origin": {"x": customer.x, "y": customer.y}})
		return
	var index := posmod((int(customer.wander_cursor) - 1) * 17 + _id_index(customer.id, "customer-") * 11, choices.size())
	var target := choices[index]
	var record: Dictionary = reachable[target]
	var route := Navigation.route_to(reachable, target)
	if position.distance_to(Vector2(record.anchor)) > 0.000001:
		route.push_front({"x": record.anchor.x, "y": record.anchor.y})
	_apply_navigation_route(customer, {"path": route, "origin": {"x": position.x, "y": position.y}})

func _replan_navigation(customer: Dictionary) -> void:
	if customer.get("street_walk", {}).get("direction") == "exit": return
	if customer.phase == "standing":
		_clear_seated_route(customer)
		return
	var was_wandering: bool = customer.navigation_mode == "wander"
	if _try_goal_route(customer):
		return
	if _try_reachable_exit(customer):
		return
	customer.navigation_mode = "wander"
	if not was_wandering:
		customer.wander_elapsed = 0.0
	customer.navigation_retry_elapsed = 0.0
	_choose_wander_route(customer)

func _step_navigation(customer: Dictionary, delta: float) -> bool:
	# Check an escape before taking even one more wandering step. This also
	# repairs a saved older visit on its first Live step without mutating it
	# during restore or waiting for the normal seat-retry interval.
	if customer.navigation_mode == "wander":
		_try_reachable_exit(customer)
	if customer.navigation_mode == "wander":
		customer.navigation_retry_elapsed = _clock_advance(float(customer.navigation_retry_elapsed), delta)
		if float(customer.navigation_retry_elapsed) + 0.000000001 >= _customer_number("wander_retry_seconds"):
			customer.navigation_retry_elapsed = 0.0
			_try_goal_route(customer)
		if customer.navigation_mode == "wander" and int(customer.path_index) >= customer.path.size():
			_choose_wander_route(customer)
	var finished := _walk_with_traffic(customer, delta)
	return finished and customer.navigation_mode == "goal"

func _walk_with_traffic(customer: Dictionary, delta: float) -> bool:
	var candidate: Dictionary = customer.duplicate(true)
	var finished := _walk_customer(candidate, delta)
	var direction: Vector2i = DIRECTIONS[candidate.facing]
	var right := Vector2(-direction.y, direction.x)
	var desired := right * _customer_number("passing_offset")
	var goal := _navigation_goal(customer)
	# A north door's guests leave at the tile's edge; others reach the door
	# tile's centre before the street walk.
	if not GuestRoom.street_walks(_configuration.room) and customer.phase == "leaving" and customer.navigation_mode == "goal" and Vector2(float(candidate.x), float(candidate.y)).distance_to(Vector2(goal)) <= 0.5:
		return true
	# Return to the anchor when arriving at a seat or exiting through the door.
	desired *= minf(1.0, Vector2(float(candidate.x), float(candidate.y)).distance_to(Vector2(goal)))
	var offset := Vector2(float(customer.render_offset_x), float(customer.render_offset_y)).move_toward(desired, delta * _navigation_speed(customer))
	candidate.render_offset_x = offset.x
	candidate.render_offset_y = offset.y
	if _walking_position_clear(_render_position(candidate), customer):
		for field in ["x", "y", "path_index", "facing", "render_offset_x", "render_offset_y"]:
			customer[field] = candidate[field]
		customer.yielding = false
		return finished
	# Keep a passing offset off furniture when turning around a corner.
	# Centerline path progress is retained, so a save can resume either state.
	customer.yielding = true
	for sign_value in [1.0, -1.0]:
		var side: Vector2 = right * _customer_number("passing_offset") * 2.0 * sign_value
		var retreat := Vector2(float(customer.render_offset_x), float(customer.render_offset_y)).move_toward(side, delta * _navigation_speed(customer))
		var position := Vector2(float(customer.x), float(customer.y)) + retreat
		if _walking_position_clear(position, customer):
			customer.render_offset_x = retreat.x
			customer.render_offset_y = retreat.y
			break
	return false

func _direction_toward(position: Vector2, target: Vector2) -> String:
	var movement := target - position
	if absf(movement.x) > absf(movement.y):
		return "east" if movement.x > 0.0 else "west"
	return "south" if movement.y > 0.0 else "north"

func _walk_customer(customer: Dictionary, delta: float) -> bool:
	var distance := delta * _navigation_speed(customer)
	while distance > 0.0 and int(customer.path_index) < customer.path.size():
		var point: Dictionary = customer.path[int(customer.path_index)]
		var target := Vector2(float(point.x), float(point.y))
		var position := Vector2(float(customer.x), float(customer.y))
		var remaining := position.distance_to(target)
		if remaining > 0.000000001:
			customer.facing = _direction_toward(position, target)
		if remaining <= distance + 0.000000001:
			customer.x = target.x
			customer.y = target.y
			customer.path_index += 1
			distance = maxf(0.0, distance - remaining)
		else:
			position = position.move_toward(target, distance)
			customer.x = position.x
			customer.y = position.y
			distance = 0.0
	return int(customer.path_index) >= customer.path.size()

func _walk_path(start: Vector2i, goal: Vector2i, goal_object_id: String = "", cells := {}) -> Array:
	if cells.is_empty(): cells = _occupancy()
	# The goal may be the stool itself; any other occupied cell blocks.
	var occupant: Dictionary = cells.get(goal, {})
	var goals := {} if not occupant.is_empty() and occupant.id != goal_object_id else {goal: true}
	return Navigation.find_path(start, goals, _walkable(), cells)

func _walkable() -> Dictionary:
	var key := [_store.get_instance_id(), _configuration.floor.hash()]
	if key != _walkable_key:
		_walkable_cells = {}
		for y in range(int(_configuration.floor.rows)):
			for x in range(int(_configuration.floor.columns)):
				if _inside(Vector2i(x, y), _configuration.floor): _walkable_cells[Vector2i(x, y)] = true
		_walkable_key = key
	return _walkable_cells

func _seat_reserved(seat_id: String, excluding_customer: String = "") -> bool:
	if seat_id.is_empty():
		return false
	for customer in _customers():
		if customer.id == excluding_customer: continue
		if customer.seat_id == seat_id and _holds_seat(customer):
			return true
	return false

static func _holds_seat(customer: Dictionary) -> bool:
	return Customers.holds_seat(customer)

func _object_by_id(object_id: String) -> Dictionary:
	var found: Variant = _store.table(_world, "layout").get(object_id)
	return {} if found == null else found

## Layout rows in placement order.
func _objects() -> Array:
	if _objects_cache != null: return _objects_cache
	return Layout.rows(_store, _world)

## Guests in arrival order.
func _customers() -> Array:
	return Customers.rows(_store, _world)

func _occupancy() -> Dictionary:
	if _occupancy_cache != null: return _occupancy_cache
	return _cells_of(_objects())

## The first object on each cell, every tile of a seat's footprint included.
func _cells_of(objects: Array) -> Dictionary:
	if is_same(objects, _cells_memo[0]): return _cells_memo[1]
	var cells := {}
	for object in objects:
		if object.kind != "seat":
			var at := Vector2i(int(object.x), int(object.y))
			if not cells.has(at): cells[at] = object
			continue
		for cell in Seats.tiles(object):
			if not cells.has(cell): cells[cell] = object
	_cells_memo = [objects, cells]
	return cells

func _object_at(cell: Vector2i) -> Dictionary:
	if _occupancy_cache != null: return _occupancy_cache.get(cell, {})
	for object in _objects():
		if cell in Seats.tiles(object): return object
	return {}

func _facing_object(object: Dictionary) -> Dictionary:
	if object.is_empty():
		return {}
	return _object_at(Vector2i(int(object.x), int(object.y)) + DIRECTIONS[object.facing])

func _point(value: Dictionary) -> Vector2i:
	return Vector2i(int(value.x), int(value.y))

func _inside(cell: Vector2i, floor_data: Dictionary, _saved_state: Dictionary = {}) -> bool:
	return cell.x >= 0 and cell.x < int(floor_data.columns) and cell.y >= int(floor_data.get("backdrop_rows", 0)) and cell.y < int(floor_data.rows)

func _merge_configuration(base: Dictionary, override_values: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	for key in override_values:
		if override_values[key] is Dictionary and result.get(key) is Dictionary:
			result[key] = _merge_configuration(result[key], override_values[key])
		else:
			result[key] = override_values[key].duplicate(true) if override_values[key] is Array or override_values[key] is Dictionary else override_values[key]
	return result

func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

func _nonnegative_integer(value: Variant) -> bool:
	return _finite_number(value) and float(value) >= 0.0 and float(value) <= MAX_EXACT_INTEGER and float(value) == floor(float(value))

func _valid_configuration(config: Dictionary) -> bool:
	for field in ["floor", "recipes", "service"]:
		if not config.get(field) is Dictionary:
			return false
	if config.floor.has("viewport_columns") and (not _nonnegative_integer(config.floor.viewport_columns) or float(config.floor.viewport_columns) < 1.0):
		return false
	if not config.get("objects") is Array or not _nonnegative_integer(config.get("starting_coins")):
		return false
	for field in ["columns", "rows", "world_columns"]:
		if not _nonnegative_integer(config.floor.get(field)) or float(config.floor[field]) < 1.0:
			return false
	if config.floor.has("backdrop_rows") and (not _nonnegative_integer(config.floor.backdrop_rows) or int(config.floor.backdrop_rows) >= int(config.floor.rows)):
		return false
	if not _valid_point(config.floor.get("entrance"), config.floor):
		return false
	for field in ["step_seconds", "belt_seconds_per_cell", "arrival_seconds", "walking_cells_per_second", "eating_seconds"]:
		if not _finite_number(config.service.get(field)) or float(config.service[field]) <= 0.0:
			return false
	for field in ["first_arrival_seconds", "arrival_jitter_seconds"]:
		if not _finite_number(config.service.get(field)) or float(config.service[field]) < 0.0:
			return false
	for field in ["loading_seconds", "sitting_seconds", "standing_seconds"]:
		if config.service.has(field) and (not _finite_number(config.service[field]) or float(config.service[field]) < 0.0):
			return false
	if float(config.service.arrival_jitter_seconds) >= float(config.service.arrival_seconds):
		return false
	if config.recipes.is_empty():
		return false
	for recipe in config.recipes.values():
		if not recipe is Dictionary or not recipe.get("name") is String:
			return false
		if not _nonnegative_integer(recipe.get("price")) or not _finite_number(recipe.get("preparation_seconds")):
			return false
		if float(recipe.preparation_seconds) <= 0.0:
			return false
	if config.has("customers") and not _valid_customer_rules(config.customers, config.service):
		return false
	if (not config.get("room") is Dictionary or not GuestRoom.errors(config.room).is_empty() or not config.recipes.has(config.room.get("market", {}).get("recipe_id")) or not GuestRoom.layouts_valid(config.room)):
		return false
	return _valid_objects(config.objects, config)

func _valid_objects(objects: Array, config: Dictionary) -> bool:
	var ids: Dictionary = {}
	var cells: Dictionary = {}
	for object in objects:
		if not object is Dictionary or not object.get("id") is String or object.id.is_empty() or ids.has(object.id):
			return false
		if not object.get("kind") in ["belt", "seat", "decor"] or not DIRECTIONS.has(object.get("facing")):
			return false
		if not _valid_point(object, config.floor):
			return false
		if object.kind == "seat" and Seats.spec(object).is_empty(): return false
		for cell in Seats.tiles(object):
			if not _inside(cell, config.floor) or cells.has(cell) or cell == _point(config.floor.entrance):
				return false
			cells[cell] = true
		if object.kind == "decor" and not object.get("art_id") in DECOR_ART_IDS:
			return false
		ids[object.id] = true
	return true

## Room belt links (#100 rules): sides are N/E/S/W, a tile never runs both ways
## on one side, and a link to a neighbour is matched on that neighbour.
func _valid_belt_links(objects: Array, config: Dictionary) -> bool:
	var belts := {}
	for object in objects:
		if object.get("kind") == "belt": belts[Vector2i(int(object.x), int(object.y))] = object
	for at in belts:
		var b: Dictionary = belts[at]
		if not b.get("ins") is Array or not b.get("outs") is Array or not _nonnegative_integer(b.get("turn")) or not _nonnegative_integer(b.get("take")): return false
		var seen := {}
		for side in b.ins + b.outs:
			if not side in Kitchen.SIDES or seen.has(side): return false
			seen[side] = true
			var n: Vector2i = at + Kitchen.VEC[side]
			if belts.has(n):
				var other: Dictionary = belts[n]
				var back: String = Kitchen.OPP[side]
				if b.ins.has(side) and not other.get("outs", []).has(back): return false
				if b.outs.has(side) and not other.get("ins", []).has(back): return false
			elif _inside(n, config.floor) and int(n.y) >= int(config.floor.get("backdrop_rows", 0)): return false
	return true

func _valid_point(value: Variant, floor_data: Dictionary) -> bool:
	if not value is Dictionary or not _nonnegative_integer(value.get("x")) or not _nonnegative_integer(value.get("y")):
		return false
	return int(value.x) < int(floor_data.columns) and int(value.y) >= int(floor_data.get("backdrop_rows",0)) and int(value.y) < int(floor_data.rows)

func _id_index(value: Variant, prefix: String) -> int:
	if not value is String or not value.begins_with(prefix):
		return 0
	var suffix: String = value.trim_prefix(prefix)
	if not suffix.is_valid_int():
		return 0
	var index := int(suffix)
	return index if index > 0 and index <= MAX_EXACT_INTEGER and str(index) == suffix else 0

## A dish of the content's, or a plate a kitchen can send (#93).
func _known_dish(id: Variant, recipes: Dictionary) -> bool:
	return recipes.has(id) or Kitchen.is_dish(id)

func _valid_dish(value: Variant, recipes: Dictionary, dish_ids: Dictionary) -> bool:
	if value == null:
		return true
	if not value is Dictionary or _id_index(value.get("id"), "dish-") == 0 or not _known_dish(value.get("recipe_id"), recipes):
		return false
	if dish_ids.has(value.id):
		return false
	dish_ids[value.id] = true
	return true

## Checks the live state after an edit. Cash an edit covered is collected
## first (furniture never sits on cash), and reported by command().
func _valid_runtime_state() -> bool:
	_swept_cash.append_array(_sweep_cash())
	return _valid_store(_store, _configuration)

## Layout, guests and the session's own values.
func _valid_saved_state(state: Dictionary, config: Dictionary, store: Store) -> bool:
	if not _valid_editor_state(state, config, store):
		return false
	for field in ["coins", "step_index", "next_customer_id", "next_dish_id"]:
		if not _nonnegative_integer(state.get(field)):
			return false
	if not _finite_number(state.get("elapsed")) or not _finite_number(state.get("arrival_remaining")):
		return false
	if float(state.elapsed) < 0.0 or float(state.arrival_remaining) < 0.0:
		return false
	if not state.get("camera") is Dictionary or not state.get("stats") is Dictionary or not state.get("entrance_open") is bool:
		return false
	if not _finite_number(state.camera.get("x")) or not _finite_number(state.camera.get("y")):
		return false
	for field in ["sales", "served", "arrivals"]:
		if not _nonnegative_integer(state.stats.get(field)):
			return false
	if not state.get("objects") is Array or not state.get("customers") is Array or not _valid_objects(state.objects, config):
		return false
	if int(state.stats.arrivals) < state.customers.size():
		return false
	var dish_ids: Dictionary = {}
	var seats: Dictionary = {}
	var occupants: Dictionary = {}
	for object in state.objects:
		for cell in Seats.tiles(object): occupants[cell] = object
		if object.kind == "belt":
			if not object.has("dish") or not _valid_dish(object.dish, config.recipes, dish_ids):
				return false
			if not object.get("from") is String or (object.dish == null and object.from != ""):
				return false
		elif object.kind == "seat":
			seats[object.id] = object
	var customer_ids: Dictionary = {}
	var reservations: Dictionary = {}
	var door_waiting := false
	for customer in state.customers:
		if not customer is Dictionary or not GuestRoom.valid_walk(customer, config.room) or _id_index(customer.get("id"), "customer-") == 0 or customer_ids.has(customer.id):
			return false
		if _id_index(customer.id, "customer-") >= int(state.next_customer_id):
			return false
		customer_ids[customer.id] = true
		var entrance_wait: bool = customer.get("phase") == "entrance_wait"
		if not _valid_seat_fields(customer, seats): return false
		if entrance_wait:
			if door_waiting or not _valid_entrance_wait(customer, config):
				return false
			door_waiting = true
		elif customer.get("phase") == "standing":
			if customer.get("seat_id") != "": return false
		elif customer.get("phase") == "leaving" and customer.get("seat_id") == "":
			if customer.get("visual_phase") != "walk": return false
		elif not seats.has(customer.get("seat_id")) or not Customers.is_phase(customer.get("phase")) or customer.phase in ["standing", "entrance_wait"]:
			return false
		if not customer.get("layout_pending") is bool or not _finite_number(customer.get("standing_elapsed")) or float(customer.standing_elapsed) < 0.0: return false
		if (not _finite_number(customer.get("entrance_wait_elapsed")) or (not entrance_wait and float(customer.entrance_wait_elapsed) != 0.0)):
			return false
		if (not _finite_number(customer.get("wander_elapsed")) or float(customer.wander_elapsed) < 0.0 or (customer.get("navigation_mode") != "wander" and float(customer.wander_elapsed) != 0.0)):
			return false
		if not _valid_visit(customer, config):
			return false
		if not DIRECTIONS.has(customer.get("facing")) or not _finite_number(customer.get("visual_elapsed")) or float(customer.visual_elapsed) < 0.0:
			return false
		# An arrival still on the street walks while it waits at the door (#89).
		if not customer.get("visual_phase") in Customers.visuals(customer.phase) and not (customer.has("street_walk") and customer.get("visual_phase") == "walk"):
			return false
		if customer.visual_phase in ["sit-down", "stand-up"]:
			var seconds := float(config.service.get("sitting_seconds" if customer.visual_phase == "sit-down" else "standing_seconds", 0.0))
			if seconds <= 0.0 or float(customer.visual_elapsed) >= seconds:
				return false
		if not entrance_wait and not customer.seat_id.is_empty() and _holds_seat(customer):
			# One guest per chair (#109).
			var claim := "%s#%s" % [customer.seat_id, customer.chair]
			if reservations.has(claim):
				return false
			reservations[claim] = true
		if not _finite_number(customer.get("x")) or not _finite_number(customer.get("y")):
			return false
		if not _inside(Vector2i(floori(customer.x), floori(customer.y)), config.floor, state):
			return false
		if not _nonnegative_integer(customer.get("appearance")) or int(customer.appearance) > 3 or not _nonnegative_integer(customer.get("path_index")):
			return false
		if not customer.get("path") is Array or int(customer.path_index) > customer.path.size():
			return false
		for point in customer.path:
			if not _valid_point(point, config.floor):
				return false
		if entrance_wait:
			if not _valid_customer_navigation(customer, {}, occupants, config):
				return false
		elif not _valid_customer_navigation(customer, seats.get(customer.seat_id, {}), occupants, config):
			return false
		if not _foot_on_floor(Vector2(float(customer.x), float(customer.y)), customer.seat_id, state.objects, config.floor, state) or not _foot_on_floor(_render_position(customer), customer.seat_id, state.objects, config.floor, state):
			return false
		if not _finite_number(customer.get("meal_elapsed")) or float(customer.meal_elapsed) < 0.0:
			return false
		if not customer.has("meal_dish") or not _valid_dish(customer.meal_dish, config.recipes, dish_ids):
			return false
		if customer.phase == "eating" and customer.meal_dish == null: return false
		if customer.meal_dish != null:
			if not customer.phase in ["eating", "standing", "walking"]: return false
			if float(customer.meal_elapsed) >= float(customer.meal_duration):
				return false
		elif float(customer.meal_elapsed) != 0.0:
			return false
	# The counter must advance past every surviving ID before new food spawns.
	for dish_id in dish_ids:
		if _id_index(dish_id, "dish-") >= int(state.next_dish_id):
			return false
	return true

func _valid_customer_rules(value: Variant, service: Dictionary) -> bool:
	if not value is Dictionary:
		return false
	for key in ["preference_seconds", "happy_seconds", "restless_seconds", "eating_jitter_seconds"]:
		if not _finite_number(value.get(key)) or float(value[key]) < 0.0:
			return false
	if value.has("wander_retry_seconds") and (not _finite_number(value.wander_retry_seconds) or float(value.wander_retry_seconds) <= 0.0):
		return false
	if value.has("wander_speed_multiplier") and (not _finite_number(value.wander_speed_multiplier) or float(value.wander_speed_multiplier) <= 0.0 or float(value.wander_speed_multiplier) > 1.0):
		return false
	if value.has("entrance_wait_seconds") and (not _finite_number(value.entrance_wait_seconds) or float(value.entrance_wait_seconds) <= 0.0):
		return false
	for key in ["leave_seconds", "fullness_min", "fullness_max", "dish_fullness_min", "dish_fullness_max", "passing_offset", "personal_space"]:
		if not _finite_number(value.get(key)) or float(value[key]) <= 0.0:
			return false
	return float(value.restless_seconds) < float(value.leave_seconds) and float(value.fullness_min) <= float(value.fullness_max) and float(value.dish_fullness_min) <= float(value.dish_fullness_max) and float(value.eating_jitter_seconds) < float(service.eating_seconds) and float(value.passing_offset) < 0.5 and float(value.personal_space) <= 2.0 * float(value.passing_offset)

func _valid_visit(customer: Dictionary, config: Dictionary) -> bool:
	if not Tips.valid_visit(customer): return false
	for key in ["first_dish_received", "restless", "yielding"]:
		if not customer.get(key) is bool:
			return false
	for key in ["preference_elapsed", "preference_phase_elapsed", "happy_elapsed", "waiting_elapsed", "fullness", "meal_fullness"]:
		if not _finite_number(customer.get(key)) or float(customer[key]) < 0.0:
			return false
	for key in ["appetite_target", "meal_duration"]:
		if not _finite_number(customer.get(key)) or float(customer[key]) <= 0.0:
			return false
	for key in ["render_offset_x", "render_offset_y"]:
		if not _finite_number(customer.get(key)) or absf(float(customer[key])) > float(config.customers.passing_offset) * 2.0 + 0.000001:
			return false
	var pending_admission: bool = customer.get("preferred_recipe_id") == "" and not customer.first_dish_received and customer.get("preference_phase") == "pending" and customer.phase in ["standing", "walking", "waiting", "leaving"]
	if not customer.get("preferred_recipe_id") is String or (customer.phase != "entrance_wait" and not pending_admission and not _known_dish(customer.preferred_recipe_id, config.recipes)):
		return false
	if not customer.get("preference_phase") in ["pending", "active", "satisfied", "expired", "complete"]:
		return false
	if not customer.get("departure_reason") in ["", "satisfied", "unfed", "seat_unreachable", "no_seat"]:
		return false
	if customer.departure_reason == "no_seat" and (customer.seat_id != "" or customer.preferred_recipe_id != "" or customer.first_dish_received): return false
	if (customer.phase == "leaving") != (customer.departure_reason != ""):
		return false
	if customer.first_dish_received and customer.preference_phase in ["pending", "active"]:
		return false
	if customer.preference_phase == "satisfied" and not customer.first_dish_received:
		return false
	var preference_seconds := float(config.customers.preference_seconds)
	if customer.preference_phase == "pending" and float(customer.preference_elapsed) != 0.0:
		return false
	if customer.preference_phase == "active" and float(customer.preference_elapsed) >= preference_seconds:
		return false
	if customer.preference_phase == "expired" and absf(float(customer.preference_elapsed) - preference_seconds) > 0.000001:
		return false
	if customer.get("meal_dish") != null:
		if not customer.first_dish_received or float(customer.meal_fullness) <= 0.0:
			return false
	elif float(customer.meal_fullness) != 0.0:
		return false
	if float(customer.appetite_target) < float(config.customers.fullness_min) or float(customer.appetite_target) > float(config.customers.fullness_max):
		return false
	if customer.phase != "leaving" and float(customer.fullness) + 0.000000001 >= float(customer.appetite_target):
		return false
	if customer.get("meal_dish") != null and (float(customer.meal_fullness) < float(config.customers.dish_fullness_min) or float(customer.meal_fullness) > float(config.customers.dish_fullness_max)):
		return false
	return absf(float(customer.meal_duration) - float(config.service.eating_seconds)) <= float(config.customers.eating_jitter_seconds) + 0.000001

## A guest's chair (#109).
func _valid_seat_fields(customer: Dictionary, seats: Dictionary) -> bool:
	if not _nonnegative_integer(customer.get("chair")): return false
	var seat: Dictionary = seats.get(customer.get("seat_id"), {})
	var chairs := Seats.chair_count(seat) if not seat.is_empty() else 1
	return int(customer.chair) < chairs

func _valid_entrance_wait(customer: Dictionary, config: Dictionary) -> bool:
	if customer.get("seat_id") != "" or customer.get("first_dish_received") != false or customer.get("preferred_recipe_id") != "" or customer.get("preference_phase") != "pending":
		return false
	for key in ["x", "y"]:
		if not _finite_number(customer.get(key)) or absf(float(customer[key]) - float(config.floor.entrance.x if key == "x" else config.floor.entrance.y)) > 0.000001:
			return false
	# A guest still walking in off the street (#89) animates its walk while it waits.
	for key in ["preference_elapsed", "preference_phase_elapsed", "happy_elapsed", "waiting_elapsed", "fullness", "meal_fullness", "meal_elapsed", "render_offset_x", "render_offset_y", "visual_elapsed"]:
		if key == "visual_elapsed" and customer.has("street_walk"):
			if not _finite_number(customer.get(key)) or float(customer[key]) < 0.0: return false
			continue
		if not _finite_number(customer.get(key)) or float(customer[key]) != 0.0:
			return false
	if customer.get("meal_dish") != null or customer.get("restless") != false or customer.get("yielding") != false or customer.get("departure_reason") != "":
		return false
	return _finite_number(customer.get("entrance_wait_elapsed")) and float(customer.entrance_wait_elapsed) >= 0.0 and float(customer.entrance_wait_elapsed) < float(config.customers.entrance_wait_seconds)

func _valid_customer_navigation(customer: Dictionary, seat: Dictionary, occupants: Dictionary, config: Dictionary) -> bool:
	if not customer.get("navigation_mode") in ["goal", "wander"]:
		return false
	if not _nonnegative_integer(customer.get("wander_cursor")):
		return false
	if not _finite_number(customer.get("navigation_retry_elapsed")) or float(customer.navigation_retry_elapsed) < 0.0 or float(customer.navigation_retry_elapsed) >= float(config.customers.wander_retry_seconds):
		return false
	if customer.navigation_mode == "goal" and float(customer.navigation_retry_elapsed) != 0.0:
		return false
	var origin: Variant = customer.get("path_origin")
	if not origin is Dictionary or not _finite_number(origin.get("x")) or not _finite_number(origin.get("y")):
		return false
	var previous := Vector2(float(origin.x), float(origin.y))
	if previous.x < 0.0 or previous.y < 0.0 or previous.x > int(config.floor.columns) - 1 or previous.y > int(config.floor.rows) - 1:
		return false
	if absf(previous.x - roundf(previous.x)) > 0.000001 and absf(previous.y - roundf(previous.y)) > 0.000001:
		return false
	var position := Vector2(float(customer.x), float(customer.y))
	var chair_cell := Vector2i.ZERO
	if not seat.is_empty():
		var chairs := Seats.chairs(seat)
		chair_cell = chairs[mini(int(customer.chair), chairs.size() - 1)].cell
	var goal := _point(config.floor.entrance) if customer.phase in ["leaving", "entrance_wait"] else Vector2i(roundi(customer.x), roundi(customer.y)) if customer.phase == "standing" else chair_cell
	var index := int(customer.path_index)
	if customer.phase == "standing" and customer.navigation_mode == "goal":
		return customer.path.is_empty() and index == 0 and previous.distance_to(position) <= 0.000001
	if customer.phase in ["waiting", "eating", "entrance_wait"]:
		return customer.navigation_mode == "goal" and customer.path.is_empty() and index == 0 and previous.distance_to(Vector2(goal)) <= 0.000001 and position.distance_to(Vector2(goal)) <= 0.000001
	var segment_start := previous
	var segment_end := previous
	for point_index in range(customer.path.size()):
		var cell := _point(customer.path[point_index])
		var target := Vector2(cell)
		var distance := absf(target.x - previous.x) + absf(target.y - previous.y)
		# Only the first segment may begin between tile centers. All later
		# segments remain exact cardinal neighbors, including traversed history.
		if (absf(target.x - previous.x) > 0.000001 and absf(target.y - previous.y) > 0.000001) or distance <= 0.000001 or distance > 1.000001 or (point_index > 0 and absf(distance - 1.0) > 0.000001):
			return false
		if point_index >= index and occupants.has(cell):
			# Only a guest's own seat may be walked on: they step onto their chair (#109).
			var own_seat: bool = not seat.is_empty() and occupants[cell].id == seat.id and customer.navigation_mode == "goal" and customer.phase in ["walking", "leaving"]
			var starting_seat: bool = point_index == 0 and not seat.is_empty() and occupants[cell].id == seat.id and previous.distance_to(target) < 0.5
			if not own_seat and not starting_seat:
				return false
		if point_index == index:
			segment_start = previous
			segment_end = target
		previous = target
	if index == customer.path.size():
		segment_start = previous
		segment_end = previous
	if customer.navigation_mode == "goal" and previous.distance_to(Vector2(goal)) > 0.000001:
		return false
	if customer.navigation_mode == "wander" and customer.phase not in ["walking", "leaving", "standing"]:
		return false
	if customer.phase == "walking" and customer.navigation_mode == "goal" and index >= customer.path.size():
		return false
	if customer.visual_phase == "stand-up" and position.distance_to(Vector2(chair_cell)) > 0.000001:
		return false
	return position.x >= minf(segment_start.x, segment_end.x) - 0.000001 and position.x <= maxf(segment_start.x, segment_end.x) + 0.000001 and position.y >= minf(segment_start.y, segment_end.y) - 0.000001 and position.y <= maxf(segment_start.y, segment_end.y) + 0.000001

func _initialize_editor_state(state: Dictionary) -> void:
	# `mode` only says whether the build palette is out (#90).
	state.mode = "live"
	state.editor = {"layer": "layout", "tray_open": true, "selected_id": ""}
	state.next_object_id = 1
	state.discarded_dishes = 0

func _editor_layer_for(object: Dictionary) -> String:
	return "floor" if object.kind == "floor" else "layout"

func _valid_editor_state(state: Dictionary, config: Dictionary, store: Store = null) -> bool:
	if not state.get("mode") in ["live", "edit"] or not state.get("editor") is Dictionary:
		return false
	if not _nonnegative_integer(state.get("next_object_id")) or int(state.next_object_id) < 1 or not _nonnegative_integer(state.get("discarded_dishes")):
		return false
	var editor: Dictionary = state.editor
	if not editor.get("layer") in EDITOR_LAYERS or not editor.get("tray_open") is bool or not editor.get("selected_id") is String:
		return false
	if editor.has("scrolls"):
		if not editor.scrolls is Dictionary: return false
		for layer in editor.scrolls:
			var offset: Variant = editor.scrolls[layer]
			if not layer in EDITOR_LAYERS or not (offset is float or offset is int) or not is_finite(float(offset)) or offset<0 or offset>100000: return false
	var objects: Variant = state.get("objects")
	if not objects is Array or not _valid_objects(objects, config) or not _valid_belt_links(objects, config): return false
	var placed: Dictionary = {}
	for object in objects:
		placed[object.id] = object
		if _id_index(object.id, "editor-object-") >= int(state.next_object_id):
			return false
		# Every piece but the loop and chutes was bought from the palette (#90).
		if not _room_fixture(object) and BuildPalette.good_for(object).is_empty(): return false
	if not editor.selected_id.is_empty() and not placed.has(editor.selected_id):
		if not state.get("customers") is Array or not state.customers.any(func(guest): return guest is Dictionary and guest.get("id") == editor.selected_id and _customer_rescuable(guest)):
			return false
	return true

func _editor_fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}

## Building never needs a mode (#90): `mode` only says whether the palette is
## out, and every editor command works while the room runs.
func _editor_command(request: Dictionary) -> Dictionary:
	var type: String = str(request.get("type", ""))
	match type:
		"editor_layer":
			if not request.get("layer") in EDITOR_LAYERS: return _editor_fail("invalid_layer")
			_state.editor.erase("floor_brush")
			_state.editor.layer = request.layer
			_state.editor.tray_open = true
			if not _customer_by_id(_state.editor.selected_id).is_empty(): _state.editor.selected_id = ""
			var selected := _object_by_id(_state.editor.selected_id)
			if not selected.is_empty() and _editor_layer_for(selected) != request.layer: _state.editor.selected_id = ""
			return {"ok": true}
		"editor_toggle_tray":
			_state.editor.tray_open = not _state.editor.tray_open
			return {"ok": true}
		"editor_scroll":
			var offset: Variant = request.get("offset")
			if not (offset is float or offset is int) or not is_finite(float(offset)) or offset<0 or offset>100000:
				return _editor_fail("invalid_scroll")
			if not _state.editor.has("scrolls"): _state.editor.scrolls = {}
			_state.editor.scrolls[_state.editor.layer] = float(offset)
			return {"ok":true}
		"editor_pickup", "editor_select":
			var identity: Variant = request.get("id")
			if identity == null or identity == "":
				_state.editor.selected_id = ""
				return {"ok": true}
			if not identity is String: return _editor_fail("unknown_object")
			var guest := _customer_by_id(identity)
			if not guest.is_empty():
				# A tap selects any guest, who can then be carried (#90).
				if not _customer_rescuable(guest): return _editor_fail("seated_customer")
				_state.editor.selected_id = identity
				return {"ok": true}
			if _object_by_id(identity).is_empty():
				return _editor_fail("unknown_object")
			# Belt is edited on the Belt tab, never selected as a piece.
			if _object_by_id(identity).kind == "belt": return _editor_fail("belt_tab")
			_state.editor.selected_id = identity
			_state.editor.layer = _editor_layer_for(_object_by_id(identity))
			return {"ok": true}
		"editor_move", "editor_rotate", "editor_remove", "editor_place":
			if not _customer_by_id(str(request.get("id", ""))).is_empty(): return _editor_customer_change(request)
			return _editor_change(request)
		"editor_belt_draw", "editor_belt_erase":
			return _editor_belt(request)
	return _editor_fail("unknown_command")

# ---------------------------------------------------------------- room belt (room belts, 2026-12-24)
## The Belt tab's commands, the #100 kitchen's rules on the room's belt tiles.
## Heads and targets are room tiles ("x,y", 0..6 from the room's top row) or a
## hatch's connector index (GuestRoom.connectors). Belt is free. New belt never
## goes on a piece, the doorstep or where a guest stands; guests never walk on belt.
##   editor_belt_draw {from, to}: one step, as Kitchen.draw; {ok, laid}
##   editor_belt_erase {tile}: takes the tile up (its plate goes with it)
func _editor_belt(request: Dictionary) -> Dictionary:
	if not _state.get("room") is Dictionary: return _editor_fail("no_room")
	var line := room_line(true)
	var result := {"ok": true}
	var before: Dictionary = _state.duplicate(true)
	match request.type:
		"editor_belt_draw":
			var from: Variant = _belt_head(request.get("from"), line)
			var to: Variant = _belt_head(request.get("to"), line)
			if from == null or to == null: return _editor_fail("invalid_belt")
			if to is String and not line.belts.has(to):
				var blocked := belt_blocked(to)
				if blocked != "": return {"ok": false, "reason": "belt_blocked", "why": blocked}
			var drawn := Kitchen.draw(line, from, to)
			if not drawn.ok: return {"ok": false, "reason": "belt_refused", "why": drawn.why}
			result.laid = drawn.get("laid", false)
		"editor_belt_erase":
			var tile: Variant = _belt_head(request.get("tile"), line)
			if not tile is String or not line.belts.has(tile): return _editor_fail("no_belt")
			if line.plates.has(tile): _state.discarded_dishes = int(_state.discarded_dishes) + 1
			Kitchen.erase(line, tile)
	_apply_line(line)
	_rebuild_access()
	_reroute_guests()
	if not _valid_runtime_state():
		_state = before
		_rebuild_access()
		return _editor_fail("invalid_state")
	return result

## A head or target: a room tile key, or a connector index (JSON numbers arrive as floats).
func _belt_head(value: Variant, line: Dictionary) -> Variant:
	if value is String:
		var parts: PackedStringArray = value.split(",")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int(): return null
		var tile := Vector2i(int(parts[0]), int(parts[1]))
		return Kitchen.key(tile.x, tile.y) if Kitchen.inside(tile) else null
	if (value is int or value is float) and float(value) == floorf(float(value)) and int(value) >= 0 and int(value) < line.connectors.size(): return int(value)
	return null

## Why new belt cannot go on room tile `k` ("" when it can), as the Belt tab says it.
func belt_blocked(k: String) -> String:
	var tile := Kitchen.xy(k)
	var cell := Vector2i(tile.x, tile.y + int(_configuration.floor.get("backdrop_rows", 0)))
	if cell == _point(_configuration.floor.entrance): return "Keep the doorway clear"
	var object: Variant = _occupancy().get(cell)
	if object is Dictionary and not object.is_empty() and object.kind != "belt": return "Belt can't go under pieces"
	for customer in _customers():
		if Vector2i(roundi(float(customer.x)), roundi(float(customer.y))) == cell: return "A guest is standing here"
	return ""

## Writes a kitchen record's belts back onto the room's belt tiles: new tiles
## become rows, taken-up tiles go, and every tile keeps its dish.
func _apply_line(line: Dictionary) -> void:
	var backdrop := int(_configuration.floor.get("backdrop_rows", 0))
	var existing := {}
	for object in _objects():
		if object.kind == "belt": existing[_room_tile_key(object)] = object
	for k in existing:
		if not line.belts.has(k): _store.delete(_world, str(existing[k].id))
	for k in line.belts:
		var links: Dictionary = line.belts[k]
		var row: Dictionary = existing.get(k, {})
		var fresh := GuestRoom.belt_row(Kitchen.xy(k), links, backdrop)
		if row.is_empty():
			row = fresh
			row.dish = null
			row.from = ""
			_store.set_row(_world, "layout", str(row.id), row)
		else:
			for field in ["ins", "outs", "turn", "take", "facing"]: row[field] = fresh[field]
		var plate: Variant = line.plates.get(k)
		if plate is Dictionary and row.dish != null:
			row.from = "" if str(plate.from) == k else str(plate.from)
	_objects_cache = null
	_occupancy_cache = null

## Why `piece` (an object as it would stand: kind, inventory_id, x, y, facing)
## cannot go there, or "". Every tile of a seat's footprint must be free floor,
## and a seat must have a chair that reaches the belt (#108). A seat nobody can
## walk into is still placed (#107): the overlay shows it.
func _editor_cell_rejection(piece: Dictionary, excluding_id: String = "") -> String:
	if not _valid_point(piece, _configuration.floor):
		return "invalid_position"
	for cell in Seats.tiles(piece):
		if not _inside(cell, _configuration.floor): return "invalid_position"
		if cell == _point(_configuration.floor.entrance):
			return "entrance"
		var other := _object_at(cell)
		if not other.is_empty() and other.id != excluding_id:
			return "occupied"
		for customer in _customers():
			if customer.seat_id == excluding_id and customer.phase in ["waiting", "eating"]: continue
			var center := Vector2(float(customer.x), float(customer.y))
			var rendered := _render_position(customer)
			if cell == Vector2i(floori(center.x + 0.5), floori(center.y + 0.5)) or cell == Vector2i(floori(rendered.x + 0.5), floori(rendered.y + 0.5)) or Vector2(cell).distance_to(rendered) < 0.65:
				if not _customer_displaceable(customer): return "customer_busy"
	return ""

## Whether any chair of a seat (placed or not) has a belt tile on a reach side.
func _reaches_belt(piece: Dictionary) -> bool:
	var cells := _occupancy()
	for chair in Seats.chairs(piece):
		for cell in Seats.reach_cells(chair):
			if cells.get(cell, {}).get("kind") == "belt": return true
	return false

## Where a good dropped by a finger on `cell` goes (#109): {x, y, facing}, its
## footprint centred on the cell (the top-left for an even side). A seat takes
## the facing with most chairs reaching the belt, then most chairs with a way
## in, tried south, north, east, west; its default facing when none fits.
func best_placement(inventory_id: String, cell: Vector2i) -> Dictionary:
	var good := BuildPalette.good(inventory_id)
	var fallback := {"x": cell.x, "y": cell.y, "facing": str(good.get("facing", "south"))}
	if good.get("kind") != "seat": return fallback
	var reachable := _door_flood()
	var best := {}
	var best_score := -1
	for facing in ["south", "north", "east", "west"]:
		var origin := cell - (Seats.size(good, facing) - Vector2i.ONE) / 2
		var piece := {"kind": "seat", "inventory_id": inventory_id, "x": origin.x, "y": origin.y, "facing": facing}
		if best.is_empty(): fallback = piece
		if not _editor_cell_rejection(piece).is_empty(): continue
		var score := 0
		var cells := _occupancy()
		for chair in Seats.chairs(piece):
			# Looking at the belt first, then reaching it, then a way in.
			if cells.get(chair.cell + Seats.SIDES[chair.faces], {}).get("kind") == "belt": score += 100
			if not _reached_belts(piece, int(chair.index)).is_empty(): score += 10
			if Seats.ways(piece, int(chair.index)).any(func(way): return reachable.has(way.tile)): score += 1
		if score > best_score:
			best = piece
			best_score = score
	if best.is_empty(): best = fallback
	return {"x": best.x, "y": best.y, "facing": best.facing}

## The overlay of a seat that is not placed yet (a ghost): its chairs' reach and
## entrances against the room as it stands (#109).
func seat_preview(piece: Dictionary) -> Dictionary:
	if Seats.spec(piece).is_empty(): return {}
	return _seat_view(piece, _occupancy(), _door_flood())

## Where a seat's top-left goes when it turns to `facing`, keeping its centre.
static func _turned_origin(object: Dictionary, facing: String) -> Vector2i:
	var good := Seats.spec(object)
	if good.is_empty(): return Vector2i(int(object.x), int(object.y))
	var centre := Seats.centre(object)
	var turned := Seats.size(good, facing)
	return Vector2i((centre - Vector2(turned - Vector2i.ONE) * 0.5).floor())

## Places (buys), moves, turns or removes (sells) a piece. The loop and the
## chutes are part of the room (#89) and never change.
func _editor_change(request: Dictionary) -> Dictionary:
	var type: String = str(request.type)
	var object: Dictionary = {}
	var stock: Dictionary = {}
	var price := 0
	if type == "editor_place":
		# A piece is bought as it is placed, from the build palette (#90).
		stock = BuildPalette.good(str(request.get("inventory_id", ""))).duplicate(true)
		var refused := BuildPalette.refusal(stock, int(_state.coins), _objects())
		if not refused.is_empty(): return _editor_fail(refused)
		price = int(stock.price)
	else:
		if not request.get("id") is String:
			return _editor_fail("unknown_object")
		object = _object_by_id(request.id)
		if object.is_empty():
			return _editor_fail("unknown_object")
	if _room_fixture(object) or stock.get("kind") == "belt":
		return _editor_fail("fixed_loop")
	if type == "editor_place" and request.has("facing") and not DIRECTIONS.has(request.facing):
		return _editor_fail("invalid_facing")
	if type == "editor_rotate" and request.has("clockwise") and not request.clockwise is bool:
		return _editor_fail("invalid_rotation")
	if type in ["editor_move", "editor_place"]:
		var piece := object.duplicate() if type == "editor_move" else {"kind": stock.kind, "inventory_id": stock.id, "facing": request.get("facing", stock.facing)}
		piece.x = request.get("x")
		piece.y = request.get("y")
		var reason := _editor_cell_rejection(piece, str(object.get("id", "")))
		if not reason.is_empty():
			return _editor_fail(reason)
	var turn := {}
	if type == "editor_rotate":
		# A turn goes on to the next facing whose tiles are free. A seat may face
		# away from the belt (user, 2026-12-16); its guests then have no plates.
		var facings := ["north", "east", "south", "west"]
		var step := 1 if request.get("clockwise", true) else -1
		for count in range(1, 4):
			var facing: String = facings[posmod(facings.find(object.facing) + step * count, facings.size())]
			var origin := _turned_origin(object, facing)
			var piece := object.duplicate()
			piece.merge({"facing": facing, "x": origin.x, "y": origin.y}, true)
			if _editor_cell_rejection(piece, str(object.id)).is_empty():
				turn = {"facing": facing, "x": origin.x, "y": origin.y}
				break
		if turn.is_empty(): return _editor_fail("no_turn")
	var before: Dictionary = _state.duplicate(true)
	if type == "editor_place":
		while not _object_by_id("editor-object-%s" % _state.next_object_id).is_empty():
			_state.next_object_id += 1
		object = {"id": "editor-object-%s" % _state.next_object_id, "kind": stock.kind, "facing": stock.facing, "inventory_id": stock.id}
		_state.next_object_id += 1
		if stock.kind == "decor": object.art_id = stock.art_id
		_state.coins = int(_state.coins) - price
		# The tip jar's level and tips follow the jar that was bought (#61).
		if stock.id == Tips.definition().jar.inventory_id: _state.tips.jar.bought = true
		object.x = int(request.x)
		object.y = int(request.y)
		if request.has("facing"):
			object.facing = request.facing
		_store.set_row(_world, "layout", str(object.id), object)
	elif type == "editor_move":
		object.x = int(request.x)
		object.y = int(request.y)
	elif type == "editor_rotate":
		object.merge(turn, true)
	else:
		# Selling refunds everything spent (#90).
		var bought := BuildPalette.good_for(object)
		if bought.is_empty():
			_state = before
			return _editor_fail("unknown_good")
		price = int(bought.price)
		_state.coins = int(_state.coins) + price
		# A sold jar pays out what it held.
		if bought.id == Tips.definition().jar.inventory_id:
			price += int(_state.tips.jar.balance)
			_state.coins = int(_state.coins) + int(_state.tips.jar.balance)
			_state.tips.jar.balance = 0
		# References to the piece follow their declared policies (a guest on a
		# sold stool stands up).
		_store.delete(_world, str(object.id))
	_state.editor.selected_id = "" if type == "editor_remove" else object.id
	if type != "editor_remove": _state.editor.layer = _editor_layer_for(object)
	# Routes belong to a visitor's current position, not the tiles they already
	# crossed. A valid furniture edit may strand a visitor; keep the visit and
	# its original goal, and let Live find room to wander until access returns.
	_rebuild_access()
	_carry_or_release_seat(object, type)
	if type != "editor_remove" and not _resolve_customer_overlaps(object):
		_state = before
		_rebuild_access()
		return _editor_fail("no_customer_space")
	_reroute_guests()
	if not _valid_runtime_state():
		_state = before
		_rebuild_access()
		return _editor_fail("invalid_state")
	var done := {"ok": true, "id": object.id}
	if price > 0: done.cash = price if type == "editor_remove" else -price
	return done

## After any change to the floor, pieces or belt: walking guests find a new way
## from where they stand; everyone else drops any old route.
func _reroute_guests() -> void:
	for customer in _customers():
		if customer.phase in ["walking", "leaving"]:
			_replan_navigation(customer)
		else:
			_clear_seated_route(customer)

func _initialize_customer_layout(customer: Dictionary) -> void:
	customer.layout_pending = false
	customer.standing_elapsed = 0.0

func _customer_by_id(identity: String) -> Dictionary:
	var found: Variant = _store.table(_world, "customer").get(identity)
	return {} if found == null else found

func _customer_rescuable(customer: Dictionary) -> bool:
	return customer.get("phase") in ["entrance_wait", "standing", "walking", "waiting", "eating", "leaving"]

func _customer_displaceable(customer: Dictionary) -> bool:
	# Furniture still cannot silently displace a seated customer. Explicit
	# guest pickup is a separate operation that leaves their stool in place.
	return customer.get("phase") in ["standing", "walking", "leaving"] and customer.get("visual_phase") != "stand-up"

func _customer_touches(customer: Dictionary, cell: Vector2i) -> bool:
	var center := Vector2(float(customer.x), float(customer.y))
	var rendered := _render_position(customer)
	return cell == Vector2i(floori(center.x + 0.5), floori(center.y + 0.5)) or cell == Vector2i(floori(rendered.x + 0.5), floori(rendered.y + 0.5)) or Vector2(cell).distance_to(rendered) < 0.65

func _empty_customer_cell(cell: Vector2i, excluding: String = "") -> bool:
	if not _inside(cell, _configuration.floor) or cell == _point(_configuration.floor.entrance) or not _object_at(cell).is_empty(): return false
	return not _customers().any(func(guest): return guest.id != excluding and _customer_touches(guest, cell))

func _nearest_customer_cell(customer: Dictionary) -> Dictionary:
	var best := {}
	var distance := INF
	var origin := Vector2(float(customer.x), float(customer.y))
	for y in range(int(_configuration.floor.rows)):
		for x in range(int(_configuration.floor.columns)):
			var cell := Vector2i(x, y)
			var candidate := origin.distance_squared_to(Vector2(cell))
			if candidate + 0.000001 < distance and _empty_customer_cell(cell, customer.id):
				best = {"x": x, "y": y}
				distance = candidate
	return best

func _stand_customer(customer: Dictionary) -> void:
	customer.erase("street_walk")
	customer.seat_id = ""
	if customer.phase != "leaving": customer.phase = "standing"
	customer.render_offset_x = 0.0
	customer.render_offset_y = 0.0
	customer.layout_pending = true
	customer.standing_elapsed = 0.0
	customer.entrance_wait_elapsed = 0.0
	customer.yielding = false
	_clear_seated_route(customer)
	_set_visual(customer, "walk" if customer.phase == "leaving" else "stand")

func _seat_customer(customer: Dictionary, seat: Dictionary, chair := 0) -> void:
	customer.seat_id = seat.id
	customer.chair = chair
	var cell: Vector2i = Seats.chairs(seat)[chair].cell
	customer.x = float(cell.x)
	customer.y = float(cell.y)
	customer.facing = _chair_facing(customer)
	customer.render_offset_x = 0.0
	customer.render_offset_y = 0.0
	customer.standing_elapsed = 0.0
	customer.yielding = false
	_clear_seated_route(customer)
	if customer.phase == "leaving":
		_set_visual(customer, "stand-up" if _transition_seconds("standing_seconds") > 0.0 else "walk")
		_replan_navigation(customer)
	else:
		customer.phase = "eating" if customer.meal_dish != null else "waiting"
		_set_visual(customer, "eat" if customer.meal_dish != null else "seated-wait")

## A guest on a removed stool stands up (the `customer.seat_id` reference policy).
func _on_seat_removed(_seat_world: String, referrer: String, _component: String, _field: String, _seat: String) -> void:
	_stand_customer(_customer_by_id(referrer))

func _bind_store() -> void:
	_store.on_ref_removed("customer", _on_seat_removed)

## Occupied stools carry their seated guest when moved.
func _carry_or_release_seat(object: Dictionary, type: String) -> void:
	if object.get("kind") != "seat" or type in ["editor_place", "editor_remove"]: return
	for customer in _customers():
		if customer.seat_id != object.id: continue
		if customer.phase in ["waiting", "eating"] or customer.visual_phase == "stand-up":
			# The action and all visit/meal clocks remain on their current frame.
			var cell: Vector2i = Seats.chairs(object)[int(customer.chair)].cell
			customer.x = float(cell.x)
			customer.y = float(cell.y)
			customer.facing = _chair_facing(customer)
			customer.render_offset_x = 0.0
			customer.render_offset_y = 0.0

func _resolve_customer_overlaps(object: Dictionary) -> bool:
	for customer in _customers():
		var touched: Array = Seats.tiles(object).filter(func(cell): return _customer_touches(customer, cell))
		if touched.is_empty(): continue
		if customer.seat_id == object.id and (customer.phase in ["waiting", "eating"] or customer.visual_phase == "stand-up"): continue
		if not _customer_displaceable(customer): return false
		var chair := _free_chair(object, customer, touched[0])
		if chair >= 0:
			_seat_customer(customer, object, chair)
			customer.layout_pending = true
			continue
		var cell := _nearest_customer_cell(customer)
		if cell.is_empty(): return false
		customer.x = float(cell.x)
		customer.y = float(cell.y)
		_stand_customer(customer)
	return true

func _editor_customer_change(request: Dictionary) -> Dictionary:
	var customer := _customer_by_id(str(request.get("id", "")))
	if request.type != "editor_move" or not _customer_rescuable(customer): return _editor_fail("seated_customer")
	if not _valid_point(request, _configuration.floor): return _editor_fail("invalid_position")
	var cell := _point(request)
	if cell == _point(_configuration.floor.entrance): return _editor_fail("entrance")
	var object := _object_at(cell)
	var chair := _free_chair(object, customer, cell)
	if not object.is_empty() and chair < 0: return _editor_fail("occupied")
	if _customers().any(func(guest): return guest.id != customer.id and _customer_touches(guest, cell)): return _editor_fail("customer_busy")
	var before := _state.duplicate(true)
	customer.erase("street_walk")
	customer.x = float(cell.x)
	customer.y = float(cell.y)
	customer.render_offset_x = 0.0
	customer.render_offset_y = 0.0
	customer.layout_pending = true
	customer.standing_elapsed = 0.0
	customer.entrance_wait_elapsed = 0.0
	if not object.is_empty():
		_seat_customer(customer, object, chair)
	elif customer.phase in ["standing", "waiting", "eating", "entrance_wait"] or customer.visual_phase == "stand-up":
		_stand_customer(customer)
		if customer.phase == "leaving": _replan_navigation(customer)
	else:
		_replan_navigation(customer)
	_state.editor.selected_id = customer.id if _customer_rescuable(customer) else ""
	if not _valid_runtime_state():
		_state = before
		return _editor_fail("invalid_state")
	return {"ok": true, "id": customer.id}

## A chair of `seat` a guest put down near `cell` can take: free and reaching
## a belt; the chair on `cell` first. -1 if none.
func _free_chair(seat: Dictionary, customer: Dictionary, cell: Vector2i) -> int:
	if seat.get("kind") != "seat": return -1
	var order: Array = Seats.chairs(seat).duplicate()
	order.sort_custom(func(a, b): return a.cell == cell and b.cell != cell)
	for chair in order:
		if _chair_holder(seat.id, int(chair.index), customer.id).is_empty() and not _reached_belts(seat, int(chair.index)).is_empty():
			return int(chair.index)
	return -1

func _try_reseat(customer: Dictionary) -> bool:
	var best := {}
	var best_route := {}
	var best_chair := 0
	var length := INF
	var keep := {"seat_id": customer.seat_id, "chair": customer.chair}
	for seat in _objects():
		var chair := _free_chair(seat, customer, Vector2i(-99, -99))
		if chair < 0: continue
		customer.seat_id = seat.id
		customer.chair = chair
		var route := _seat_route(customer, true)
		customer.seat_id = keep.seat_id
		customer.chair = keep.chair
		if route.is_empty(): continue
		var distance := 0.0
		var previous := Vector2(float(customer.x), float(customer.y))
		for point in route.path:
			var target := Vector2(float(point.x), float(point.y))
			distance += previous.distance_to(target)
			previous = target
		if distance < length:
			best = seat
			best_route = route
			best_chair = chair
			length = distance
	if best.is_empty(): return false
	if best_route.path.is_empty():
		_seat_customer(customer, best, best_chair)
	else:
		customer.seat_id = best.id
		customer.chair = best_chair
		customer.phase = "walking"
		customer.navigation_mode = "goal"
		customer.navigation_retry_elapsed = 0.0
		customer.wander_elapsed = 0.0
		_apply_navigation_route(customer, best_route)
		_set_visual(customer, "walk")
	return true

func _step_standing(customer: Dictionary, delta: float) -> void:
	customer.visual_elapsed = _clock_advance(float(customer.visual_elapsed), delta)
	var trapped := _exit_route(customer).is_empty()
	if not trapped:
		_clear_seated_route(customer)
		if customer.visual_phase != "stand": _set_visual(customer, "stand")
		return
	if customer.navigation_mode != "wander":
		customer.navigation_mode = "wander"
		customer.wander_elapsed = 0.0
		_choose_wander_route(customer)
	customer.wander_elapsed = _clock_advance(float(customer.wander_elapsed), delta)
	if int(customer.path_index) >= customer.path.size(): _choose_wander_route(customer)
	if customer.visual_phase != "walk": _set_visual(customer, "walk")
	_walk_with_traffic(customer, delta)

# ---------------------------------------------------------------- tips (#61)

## Seated guests who have had a dish may ask for tea once, between dishes (a
## dish already being eaten finishes first) and only once their other bubbles
## are done. Ignoring it lets the request lapse; an open pour stops its clock.
func _step_tea(customer: Dictionary, delta: float, events: Array) -> void:
	if not customer.first_dish_received or customer.tea_phase in ["served", "skipped", "missed", "pouring"]: return
	var tea: Dictionary = Tips.definition().tea
	if customer.tea_phase == "none":
		# One bubble at a time: a happy or preference bubble finishes first.
		if customer.preference_phase != "complete": return
		customer.tea_elapsed = _clock_advance(float(customer.tea_elapsed), delta)
		var delay := lerpf(float(tea.delay_min_seconds), float(tea.delay_max_seconds), Tips.roll(_state, str(customer.id), "tea-delay"))
		if float(customer.tea_elapsed) + 0.000000001 < delay: return
		customer.tea_elapsed = 0.0
		if Tips.roll(_state, str(customer.id), "tea") < float(tea.request_chance):
			var cups := Tea.cup_ids()
			customer.tea_cup = str(cups[mini(cups.size() - 1, int(Tips.roll(_state, str(customer.id), "tea-cup") * cups.size()))])
			customer.tea_phase = "requested"
			events.append(_customer_event("tea_requested", customer))
		else:
			customer.tea_phase = "skipped"
		return
	customer.tea_elapsed = _clock_advance(float(customer.tea_elapsed), delta)
	if float(customer.tea_elapsed) + 0.000000001 >= float(tea.request_seconds): _miss_tea(customer, events)

## An unanswered request lapses: the bubble goes and the guest eats again.
func _miss_tea(customer: Dictionary, events: Array) -> void:
	customer.tea_phase = "missed"
	customer.tea_elapsed = 0.0
	events.append(_customer_event("tea_missed", customer))

## Decided once, as a guest who bought food gets up to leave.
func _decide_tip(customer: Dictionary) -> void:
	if customer.tea_phase in ["requested", "pouring"]:
		customer.tea_phase = "missed"
		customer.tea_elapsed = 0.0
	if customer.tip_evaluated or int(customer.bill) <= 0: return
	customer.tip_evaluated = true
	# A room holds a limited number of note piles; once full, guests leave no tip (#89).
	if _state.tips.cash.size() >= int(_configuration.room.get("tip_piles_max", 6)): return
	if Tips.roll(_state, str(customer.id), "tip") >= Tips.chance(customer): return
	var value := Tips.amount(int(customer.bill))
	var seat := _object_by_id(str(customer.seat_id))
	var center := _point(seat) if not seat.is_empty() else Vector2i(roundi(float(customer.x)), roundi(float(customer.y)))
	var event := {"type": "tip", "customer_id": customer.id, "amount": value, "from_x": float(customer.x), "from_y": float(customer.y)}
	var open: Array[Vector2i] = []
	for cell in Tips.around(center):
		if _cash_cell_open(cell): open.append(cell)
	if not open.is_empty():
		var cell: Vector2i = open[mini(open.size() - 1, int(Tips.roll(_state, str(customer.id), "drop") * open.size()))]
		_state.tips.cash.append({"x": cell.x, "y": cell.y, "amount": value})
		event.merge({"destination": "floor", "accepted": value, "x": cell.x, "y": cell.y})
	else:
		var jar := Tips.jar_object(_objects())
		var accepted := mini(value, Tips.jar_room(_state)) if not jar.is_empty() else 0
		if accepted > 0:
			_state.tips.jar.balance = int(_state.tips.jar.balance) + accepted
			event.merge({"destination": "jar", "accepted": accepted, "x": int(jar.x), "y": int(jar.y), "full": Tips.jar_room(_state) == 0})
		else:
			event.merge({"destination": "lost", "accepted": 0})
	_pending_events.append(event)

## A floor tile that can hold a new pile: inside the open restaurant, not a
## doorway, free of furniture, belts and other cash.
func _cash_cell_open(cell: Vector2i) -> bool:
	if not _inside(cell, _configuration.floor) or cell == _point(_configuration.floor.entrance): return false
	return _object_at(cell).is_empty() and Tips.pile_at(_state, cell) < 0

## Collects piles a layout change has covered; returns them for presentation.
func _sweep_cash() -> Array:
	var covered: Array = []
	var kept: Array = []
	for pile in _state.tips.cash:
		var cell := Vector2i(int(pile.x), int(pile.y))
		if _object_at(cell).is_empty() and _inside(cell, _configuration.floor): kept.append(pile)
		else: covered.append(pile)
	if covered.is_empty(): return []
	_state.tips.cash = kept
	_state.coins = int(_state.coins) + Tips.total(covered)
	return covered

func _valid_cash(state: Dictionary, config: Dictionary) -> bool:
	var occupied := {}
	for object in state.objects:
		for cell in Seats.tiles(object): occupied[cell] = true
	for pile in state.tips.cash:
		var cell := Vector2i(int(pile.x), int(pile.y))
		if occupied.has(cell) or not _inside(cell, config.floor): return false
	return true

func _tip_command(request: Dictionary) -> Dictionary:
	match request.type:
		"tip_jar_upgrade":
			if not Tips.jar_owned(_state): return {"ok": false, "reason": "no_tip_jar"}
			var level := int(_state.tips.jar.level)
			if request.get("expected_level") != level: return {"ok": false, "reason": "stale_upgrade"}
			var cost := Tips.upgrade_cost(level)
			if cost < 0: return {"ok": false, "reason": "max_level"}
			if int(_state.coins) < cost: return {"ok": false, "reason": "not_enough_coins"}
			_state.coins = int(_state.coins) - cost
			_state.tips.jar.level = level + 1
			return {"ok": true, "level": level + 1, "cost": cost, "capacity": Tips.capacity(level + 1)}
	match request.type:
		"tea_pour_open":
			# Tapping the bubble dismisses it and stops its patience while the sheet is open.
			var customer := _customer_by_id(str(request.get("customer_id", "")))
			if customer.is_empty() or customer.tea_phase != "requested": return {"ok": false, "reason": "no_tea_request"}
			if not _customers().filter(func(c): return c.tea_phase == "pouring").is_empty(): return {"ok": false, "reason": "pour_open"}
			customer.tea_phase = "pouring"
			return {"ok": true, "customer_id": customer.id, "cup": customer.tea_cup}
		"tea_pour_cancel":
			# Closed before any tea flowed: the bubble returns with the patience it had.
			var customer := _customer_by_id(str(request.get("customer_id", "")))
			if customer.is_empty() or customer.tea_phase != "pouring": return {"ok": false, "reason": "no_pour"}
			customer.tea_phase = "requested"
			return {"ok": true, "customer_id": customer.id}
		"tea_pour_finish":
			var customer := _customer_by_id(str(request.get("customer_id", "")))
			if customer.is_empty() or customer.tea_phase != "pouring": return {"ok": false, "reason": "no_pour"}
			var grade := str(request.get("grade", ""))
			if not grade in Tea.GRADES or not _finite_number(request.get("fill")) or float(request.fill) < 0.0: return {"ok": false, "reason": "invalid_grade"}
			customer.tea_phase = "served"
			customer.tea_elapsed = 0.0
			customer.tea_grade = grade
			customer.tea_qualifies = Tea.qualifies(grade, float(request.fill))
			return {"ok": true, "customer_id": customer.id, "grade": grade, "qualifies": customer.tea_qualifies, "x": customer.x, "y": customer.y}
		"collect_cash":
			if not _finite_number(request.get("x")) or not _finite_number(request.get("y")): return {"ok": false, "reason": "invalid_cell"}
			var taken := Tips.take_around(_state, Vector2i(int(request.x), int(request.y)))
			if taken.is_empty(): return {"ok": false, "reason": "no_cash"}
			var value := Tips.total(taken)
			_state.coins = int(_state.coins) + value
			return {"ok": true, "amount": value, "piles": taken}
		"collect_jar":
			var jar := Tips.jar_object(_objects())
			if jar.is_empty(): return {"ok": false, "reason": "no_tip_jar"}
			var value := int(_state.tips.jar.balance)
			if value <= 0: return {"ok": false, "reason": "empty_jar"}
			_state.tips.jar.balance = 0
			_state.coins = int(_state.coins) + value
			return {"ok": true, "amount": value, "x": int(jar.x), "y": int(jar.y)}
	return {"ok": false, "reason": "unknown_command"}

# ---------------------------------------------------------------- time away (#29, #87)

## away_begin {now}: the app closes or backgrounds. away_resume {now, rate?}:
## the restaurant is back; the interval is credited once at the settling run's
## rate (`rate`, cash a minute, if the caller already ran it across frames).
## Resuming waits while an expedition or its results are still on screen.
## away_credit {seconds, rate?}: credits that much time away at once (a long
## frame gap, the DEV Away cheats), through the same settling run.
func _away_command(request: Dictionary) -> Dictionary:
	if request.type == "away_credit":
		if not _finite_number(request.get("seconds")) or float(request.seconds) <= 0.0: return {"ok": false, "reason": "invalid_time"}
		if Away.is_open(_state): return {"ok": false, "reason": "away_open"}
		var settled := _settled_rate(request)
		var gained := Away.credit_for(float(settled.rate), float(request.seconds))
		_state.coins = mini(MAX_EXACT_INTEGER, int(_state.coins) + gained)
		var recorded: Dictionary = Away.credit(_state, gained, float(request.seconds))
		_report_away(gained, float(request.seconds), settled)
		return {"ok": true, "changed": gained > 0, "amount": gained, "seconds": float(request.seconds), "sequence": recorded.sequence, "rate": settled.rate}
	if not _finite_number(request.get("now")) or float(request.now) < 0.0: return {"ok": false, "reason": "invalid_time"}
	var now := float(request.now)
	match request.type:
		"away_begin": return {"ok": true, "changed": Away.begin(_state, now)}
	if _state.expedition.run != null or _state.expedition.result != null: return {"ok": false, "reason": "expedition_pending"}
	var seconds := Away.pending_seconds(_state, now)
	if not Away.is_open(_state): return {"ok": true, "changed": false, "amount": 0}
	var settled := _settled_rate(request)
	var amount := Away.credit_for(float(settled.rate), seconds)
	_state.coins = mini(MAX_EXACT_INTEGER, int(_state.coins) + amount)
	var credit: Dictionary = Away.close(_state, now, amount)
	_report_away(amount, seconds, settled)
	return {"ok": true, "changed": true, "amount": amount, "seconds": seconds, "sequence": credit.sequence, "rate": settled.rate}

## The request's measured rate, or a settling run now (the frozen rooms as they are).
func _settled_rate(request: Dictionary) -> Dictionary:
	if _finite_number(request.get("rate")) and float(request.rate) >= 0.0:
		return {"rate": float(request.rate), "ms": float(request.get("ms", 0.0)), "wall_ms": float(request.get("wall_ms", 0.0)), "base": request.get("base", {})}
	var job := settle_begin()
	settle_work(job)
	return job

func _report_away(amount: int, seconds: float, settled: Dictionary) -> void:
	away_report = {"amount": amount, "seconds": seconds, "minutes": seconds / 60.0, "rate": float(settled.rate),
		"ms": float(settled.get("ms", 0.0)), "wall_ms": float(settled.get("wall_ms", 0.0)), "check": null}
	# The rooms as they were credited, for the DEV Away report's Check.
	if settled.get("base", {}) is Dictionary and not settled.get("base", {}).is_empty(): away_report.base = settled.base

# ---------------------------------------------------------------- the settling run (#87)

## A settling run: a throwaway copy of the restaurant, unfrozen, runs
## `settle_minutes` at the coarse `settle_step_seconds`; the sale cash a minute
## over its last `measure_minutes` is the time-away rate. Tips are not counted
## (notes need tapping). The rooms themselves are untouched, so they look
## exactly as they were left. Work it with settle_work, all at once or a
## budget a frame; `done` and `rate` tell when it is ready.
## `options` may override minutes, step, measure (tools and the Check).
func settle_begin(options := {}) -> Dictionary:
	var balance := Away.definition()
	var minutes := float(options.get("minutes", balance.settle_minutes))
	var step := float(options.get("step", balance.settle_step_seconds))
	if step <= 0.0: step = float(_configuration.service.step_seconds)
	var measure := minf(minutes, float(options.get("measure", balance.measure_minutes)))
	var started := Time.get_ticks_usec()
	# `from`: a save to run instead of the rooms as they are now (the Away Check).
	var base: Dictionary = options.get("from", {})
	if base.is_empty(): base = save_data().duplicate(true)
	var copy := copy_for_simulation(step, base)
	var job := {"copy": copy, "base": base, "step": step, "minutes": minutes, "measure": measure,
		"warm_steps": roundi((minutes - measure) * 60.0 / step), "measure_steps": roundi(measure * 60.0 / step),
		"done_steps": 0, "before": 0, "cash": 0, "rate": 0.0, "done": copy == null,
		"ms": float(Time.get_ticks_usec() - started) / 1000.0, "started": started, "wall_ms": 0.0}
	return job

## Advances a settling run by whole steps until `budget_ms` of work is spent
## (0: to the end). Returns whether it is done.
func settle_work(job: Dictionary, budget_ms := 0.0) -> bool:
	if job.done: return true
	var copy: GameSession = job.copy
	var began := Time.get_ticks_usec()
	var total := int(job.warm_steps) + int(job.measure_steps)
	var chunk := 20
	while int(job.done_steps) < total:
		if int(job.done_steps) == int(job.warm_steps): job.before = copy._sales_cash
		var steps := mini(chunk, total - int(job.done_steps))
		if int(job.done_steps) < int(job.warm_steps): steps = mini(steps, int(job.warm_steps) - int(job.done_steps))
		copy.run_steps(steps)
		job.done_steps = int(job.done_steps) + steps
		if budget_ms > 0.0 and float(Time.get_ticks_usec() - began) / 1000.0 >= budget_ms: break
	job.ms = float(job.ms) + float(Time.get_ticks_usec() - began) / 1000.0
	if int(job.done_steps) < total: return false
	if int(job.measure_steps) == 0: job.before = copy._sales_cash
	job.cash = copy._sales_cash - int(job.before)
	job.rate = float(job.cash) / maxf(0.000001, float(job.measure)) if float(job.measure) > 0.0 else 0.0
	job.done = true
	job.wall_ms = float(Time.get_ticks_usec() - int(job.started)) / 1000.0
	job.copy = null
	return true

## A throwaway copy of this restaurant that simulates: the same save, unfrozen,
## at `step` seconds a step (0: the normal step). Nothing it does reaches this
## session. Null if the copy could not be made.
func copy_for_simulation(step := 0.0, from := {}) -> GameSession:
	var copy := GameSession.new()
	# A deep copy: the save shares rows with the live store.
	if not copy.restore((save_data() if from.is_empty() else from).duplicate(true)): return null
	if step > 0.0: copy._configuration.service.step_seconds = step
	copy._remainder = 0.0
	copy._state.away.started = null
	return copy

## Exactly `count` service steps, however long they take (tools, settling runs).
func run_steps(count: int) -> Array:
	if count <= 0: return []
	var step := float(_configuration.service.step_seconds)
	_remainder = 0.0
	var events := advance(step * count + step * 0.5)
	_remainder = 0.0
	return events

## Sale cash from every room since this session was built.
func sales_cash() -> int:
	return _sales_cash

# ---------------------------------------------------------------- kitchens (#100)

## Every kitchen plot has a kitchen record; a plot that is no longer a kitchen
## drops its record, its machines sold for their full price. A new kitchen's connectors follow the plot's counts.
func _sync_kitchens() -> void:
	if not _state.get("kitchens") is Dictionary: _state.kitchens = {}
	var kitchens: Dictionary = _state.kitchens
	for key in kitchens.keys():
		if Grid.is_room(_state.grid, key, "kitchen"): continue
		for machine in kitchens[key].machines.values(): _state.coins = int(_state.coins) + Kitchen.worth_of(machine)
		kitchens.erase(key)
		_sends.erase(key)
	for key in _state.grid.plots:
		if not Grid.is_room(_state.grid, key, "kitchen") or kitchens.has(key): continue
		var cell := Grid.cell(key)
		var shape := Grid.shape(cell.x, cell.y)
		kitchens[key] = Kitchen.create(Kitchen.layout_for(int(shape["in"]), int(shape.out)))
		Rush.of(kitchens[key])

## Kitchens tick on their own clock (Kitchen tick_seconds), every kitchen every
## step, open or not; a rush (#96) does several steps of work in one. A dish that leaves through a piped outlet raises mastery and rides
## on (#93); a kitchen itself earns nothing. `began`: the pipes' clock before the steps.
func _step_kitchens(count: int, began: float) -> void:
	var kitchens: Variant = _state.get("kitchens")
	if not kitchens is Dictionary or kitchens.is_empty(): return
	var step := float(_configuration.service.step_seconds)
	var per_tick := maxi(1, roundi(float(Kitchen.balance().tick_seconds) / step))
	for key in kitchens:
		var kitchen: Dictionary = kitchens[key]
		var rush := Rush.of(kitchen)
		for index in count:
			kitchen.steps = int(kitchen.steps) + Rush.work(rush, step)
			while int(kitchen.steps) >= per_tick:
				kitchen.steps = int(kitchen.steps) - per_tick
				_tick_kitchen(key, kitchen, rush, began, _clock_advance(began, step * (index + 1)))
			Rush.wear(rush, step)

## One tick of a kitchen at `now` on the pipes' clock.
func _tick_kitchen(key: String, kitchen: Dictionary, rush: Dictionary, began: float, now: float) -> void:
	var events := Kitchen.tick(kitchen)
	for event in events:
		if event.has("dish"): event.first = RecipeBook.plate(_state, event.dish, event.level)
		if event.kind != "served": continue
		# A loose ingredient is no dish: it earns no mastery (#94) and charges no rush (#96).
		if Kitchen.recipe_of(event.on) != "":
			_state.pipes.mastery = int(_state.pipes.mastery) + 1
			event.charged = Rush.deliver(rush)
		if not _sends.has(key): _sends[key] = {"since": began, "at": []}
		var at: Array = _sends[key].at
		at.append(now)
		while at[-1] - at[0] >= 60.0: at.pop_front()
		_send_plate(key, Kitchen.outlet_index(kitchen, int(event.connector)), Kitchen.dish_id(event.on, event.level), now)
	var list: Array = kitchen_events.get_or_add(key, [])
	list.append({"kind": "tick", "tick": int(kitchen.tick)})
	list.append_array(events)
	if list.size() > ROOM_EVENT_LIMIT: kitchen_events[key] = list.slice(list.size() - ROOM_EVENT_LIMIT)

## A head or target in a request: a tile key "x,y", or a connector id.
static func _kitchen_point(value: Variant) -> Variant:
	if value is String: return value
	if value is int or value is float: return int(value)
	return null

func _kitchen_command(request: Dictionary) -> Dictionary:
	var kitchen: Variant = _state.get("kitchens", {}).get(str(request.get("kitchen", "")))
	if not kitchen is Dictionary: return {"ok": false, "reason": "not_kitchen"}
	var price := int(Kitchen.balance().belt_price)
	match request.type:
		"kitchen_draw":
			var from: Variant = _kitchen_point(request.get("from"))
			var to: Variant = _kitchen_point(request.get("to"))
			if from == null or to == null or (to is String and not Kitchen.inside(Kitchen.xy(to))): return {"ok": false, "reason": "invalid_tile"}
			if to is String and Kitchen.belt(kitchen, to) == null and int(_state.coins) < price: return {"ok": false, "reason": "no_cash"}
			var drawn := Kitchen.draw(kitchen, from, to)
			if not drawn.ok: return {"ok": false, "reason": "refused", "why": drawn.why}
			if drawn.laid: _state.coins = int(_state.coins) - price
			return {"ok": true, "changed": true, "laid": drawn.laid}
		"kitchen_erase":
			var erased := Kitchen.erase(kitchen, str(request.get("tile", "")))
			if not erased.ok: return {"ok": false, "reason": "refused", "why": erased.why}
			_state.coins = int(_state.coins) + price
			return {"ok": true, "changed": true}
		"kitchen_set_inlet":
			var item: Variant = request.get("item")
			var set := Kitchen.set_inlet(kitchen, int(request.get("id", -1)), item if item is String else null, caught_creatures())
			return {"ok": true, "changed": true} if set.ok else {"ok": false, "reason": "refused", "why": set.why}
		"kitchen_machine_place":
			var id := str(request.get("machine", ""))
			var axis := str(request.get("axis", ""))
			if not Kitchen.balance().machines.has(id) or not _kitchen_spot(request.get("tile"), axis): return {"ok": false, "reason": "invalid_machine"}
			if int(_state.coins) < Kitchen.machine_price(id): return {"ok": false, "reason": "no_cash", "why": "Not enough cash"}
			var placed := Kitchen.place_machine(kitchen, id, request.tile, axis)
			if not placed.ok: return {"ok": false, "reason": "refused", "why": placed.why}
			_state.coins = int(_state.coins) - Kitchen.machine_price(id)
			return {"ok": true, "changed": true, "mid": placed.mid, "axis": placed.axis}
		"kitchen_machine_move":
			var axis := str(request.get("axis", ""))
			if not _kitchen_spot(request.get("to"), axis): return {"ok": false, "reason": "invalid_tile"}
			var moved := Kitchen.move_machine(kitchen, str(request.get("tile", "")), request.to, axis)
			return {"ok": true, "changed": true, "mid": moved.mid, "axis": moved.axis} if moved.ok else {"ok": false, "reason": "refused", "why": moved.why}
		"kitchen_machine_turn":
			var turned := Kitchen.turn_machine(kitchen, str(request.get("tile", "")))
			return {"ok": true, "changed": true, "mid": turned.mid, "axis": turned.axis} if turned.ok else {"ok": false, "reason": "refused", "why": turned.why}
		"kitchen_machine_sell":
			var sold := Kitchen.sell_machine(kitchen, str(request.get("tile", "")))
			if not sold.ok: return {"ok": false, "reason": "refused", "why": sold.why}
			_state.coins = int(_state.coins) + int(sold.worth)
			return {"ok": true, "changed": true, "refund": int(sold.worth)}
		"kitchen_plater_upgrade":
			# `level` is the one being bought, so a repeated request pays once.
			var tile := str(request.get("tile", ""))
			var can := Kitchen.can_upgrade(kitchen, tile, Pipes.mastery_level(_state.pipes), int(_state.coins))
			if not can.ok: return {"ok": false, "reason": "refused", "why": can.why}
			if int(request.get("level", -1)) != int(kitchen.machines[tile].level) + 1: return {"ok": false, "reason": "stale"}
			_state.coins = int(_state.coins) - int(can.next.price)
			kitchen.machines[tile].level = int(kitchen.machines[tile].level) + 1
			return {"ok": true, "changed": true, "price": int(can.next.price)}
		# Only the kitchen's own screen sends this: the grid never starts a rush (#96).
		"kitchen_rush":
			var started := Rush.start(Rush.of(kitchen))
			return {"ok": true, "changed": true} if started.ok else started
		"kitchen_cheat_rush":
			var rush := Rush.of(kitchen)
			if Rush.running(rush): return {"ok": false, "reason": "running"}
			rush.energy = int(Rush.balance().dishes)
			return {"ok": true, "changed": true}
	return {"ok": false, "reason": "unknown_command"}

## The creatures caught at least once: their recipe is discovered. Their ingredients are
## unlocked at every inlet (#94).
func caught_creatures() -> Array:
	return ExpeditionBook.creatures().filter(func(id): return str(ExpeditionBook.species(id).recipe) in _state.recipe_book.discovered)

## Whether a request names a floor tile and a way round ("" lets the rules pick).
static func _kitchen_spot(tile: Variant, axis: String) -> bool:
	return tile is String and tile.count(",") == 1 and Kitchen.inside(Kitchen.xy(tile)) and (axis in ["", "h", "v", "o"] or Kitchen.BODY.has(axis))

## The side of tile `a` that neighbouring tile `b` is on: "N", "E", "S" or "W".
static func _side_to(a: Dictionary, b: Dictionary) -> String:
	var delta := Vector2i(int(b.x) - int(a.x), int(b.y) - int(a.y))
	for side in Kitchen.SIDES:
		if Kitchen.VEC[side] == delta: return side
	return ""
