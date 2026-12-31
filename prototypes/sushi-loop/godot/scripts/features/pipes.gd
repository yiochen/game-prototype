extends RefCounted
## Plates riding the pipes between rooms (#93). Which outlet runs where belongs to the
## grid (scripts/grid/grid.gd: `outs` {to, inlet}); this owns the `pipes` slice:
##   clock    seconds the pipes have run (every plate's times are on it)
##   riding   plates in a pipe: {from, outlet, to, inlet, dish, left, due}, by `left`
##   mastery  dishes that have left a kitchen through a pipe, dropped later or not
## Nothing backs up: a plate its room has no space for when it arrives is dropped there.
## A pipe that is changed or taken out loses the plates in it.
## Ride times and the mastery bar's length: content/grid.json `ride`, `mastery_step`.
const Grid = preload("res://scripts/grid/grid.gd")
const Kitchen = preload("res://scripts/features/kitchen.gd")
const EPSILON := 0.0000001

static func initial() -> Dictionary:
	return {"clock": 0.0, "riding": [], "mastery": 0}

static func ride_seconds(from: String, to: String) -> float:
	var ride: Dictionary = Grid.definition().ride
	return float(ride.start) + float(ride.per_plot) * Grid.distance(from, to)

## Service steps that can run together: no plate sent in them arrives in them, so rooms may
## run them one room after another.
static func steps_together(step: float) -> int:
	var ride: Dictionary = Grid.definition().ride
	return maxi(1, floori((float(ride.start) + float(ride.per_plot) + EPSILON) / step))

static func plate(from: String, outlet: int, out: Dictionary, dish: String, left: float) -> Dictionary:
	return {"from": from, "outlet": outlet, "to": str(out.to), "inlet": int(out.inlet), "dish": dish,
		"left": left, "due": roundf((left + ride_seconds(from, str(out.to))) * 1e9) / 1e9}

## One fixed order, whatever order the rooms ran in.
static func sorted(plates: Array) -> Array:
	plates.sort_custom(func(a, b): return [float(a.left), a.from, int(a.outlet)] < [float(b.left), b.from, int(b.outlet)])
	return plates

## The plates reaching room `to` by `until`, first due first.
static func due(pipes: Dictionary, to: String, until: float) -> Array:
	var result: Array = pipes.riding.filter(func(p): return p.to == to and float(p.due) <= until + EPSILON)
	result.sort_custom(func(a, b): return [float(a.due), a.from, int(a.outlet)] < [float(b.due), b.from, int(b.outlet)])
	return result

## Drops the plates whose pipe is no longer there.
static func prune(pipes: Dictionary, grid: Dictionary) -> void:
	pipes.riding = pipes.riding.filter(func(p): return _in_pipe(p, grid))

static func _in_pipe(p: Dictionary, grid: Dictionary) -> bool:
	var outs: Array = grid.plots.get(p.from, {}).get("outs", [])
	return int(p.outlet) < outs.size() and outs[int(p.outlet)].to == p.to and int(outs[int(p.outlet)].inlet) == int(p.inlet)

## Whole mastery bars filled: what the Plater's levels need (#94).
static func mastery_level(pipes: Dictionary) -> int:
	return int(pipes.mastery) / int(Grid.definition().mastery_step)

static func snapshot(pipes: Dictionary) -> Dictionary:
	var step := int(Grid.definition().mastery_step)
	return {"clock": float(pipes.clock), "riding": pipes.riding.duplicate(true), "mastery": int(pipes.mastery),
		"mastery_level": mastery_level(pipes), "mastery_part": float(int(pipes.mastery) % step) / step}

static func valid(state: Dictionary, recipes: Dictionary) -> bool:
	var pipes: Variant = state.get("pipes")
	if not pipes is Dictionary or not _number(pipes.get("clock")) or not pipes.get("riding") is Array: return false
	if not _number(pipes.get("mastery")) or float(pipes.mastery) != floorf(float(pipes.mastery)): return false
	for p in pipes.riding:
		if not p is Dictionary or not p.get("from") is String or not p.get("to") is String or not p.get("dish") is String: return false
		for field in ["outlet", "inlet", "left", "due"]:
			if not _number(p.get(field)): return false
		if not _in_pipe(p, state.grid) or not (recipes.has(p.dish) or Kitchen.is_dish(p.dish)): return false
	return true

static func normalize(state: Dictionary) -> void:
	state.pipes.mastery = int(state.pipes.mastery)
	for p in state.pipes.riding:
		p.outlet = int(p.outlet); p.inlet = int(p.inlet)

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0
