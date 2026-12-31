extends RefCounted
## Kitchen rush (#96), from the approved preview design/rush-96-preview/ (rush.js). A
## kitchen record's `rush`:
##   energy  finished dishes sent down a pipe since the last rush, counted as for mastery
##   left    seconds the rush has to run, or 0
## The bar holds at full until the player starts a rush from inside the kitchen (nothing on
## the grid offers it). A rush empties the bar and runs the whole kitchen's clock faster;
## nothing sent out meanwhile charges the bar, and leaving the kitchen doesn't stop it.
## A guest room's belt line has no `rush`. Balance: content/kitchen.json `rush`.
const Kitchen = preload("res://scripts/features/kitchen.gd")
const EPSILON := 0.0000001

static func balance() -> Dictionary: return Kitchen.balance().rush

## The kitchen's rush record; a kitchen saved before #96 starts with an empty bar.
static func of(kitchen: Dictionary) -> Dictionary:
	return kitchen.get_or_add("rush", {"energy": 0, "left": 0.0})

static func running(rush: Dictionary) -> bool: return float(rush.left) > 0.0

static func ready(rush: Dictionary) -> bool:
	return not running(rush) and int(rush.energy) >= int(balance().dishes)

## What the bar shows: "on" (draining), "ready" (full) or "fill" (charging).
static func phase(rush: Dictionary) -> String:
	return "on" if running(rush) else ("ready" if ready(rush) else "fill")

## How full the bar is, 0..1.
static func level(rush: Dictionary) -> float:
	if running(rush): return clampf(float(rush.left) / float(balance().seconds), 0.0, 1.0)
	return clampf(float(rush.energy) / float(balance().dishes), 0.0, 1.0)

static func view(rush: Dictionary) -> Dictionary: return {"phase": phase(rush), "level": level(rush)}

## One finished dish sent down a pipe; whether it charged the bar.
static func deliver(rush: Dictionary) -> bool:
	if running(rush) or int(rush.energy) >= int(balance().dishes): return false
	rush.energy = int(rush.energy) + 1
	return true

static func start(rush: Dictionary) -> Dictionary:
	if running(rush): return {"ok": false, "reason": "running"}
	if not ready(rush): return {"ok": false, "reason": "charging"}
	rush.energy = 0
	rush.left = float(balance().seconds)
	return {"ok": true}

## Steps of kitchen work the next service step of `step` seconds does. Whole steps, spread
## evenly when `speed` is not a whole number.
static func work(rush: Dictionary, step: float) -> int:
	if not running(rush): return 1
	var speed := float(balance().speed)
	var n := maxi(0, roundi((float(balance().seconds) - float(rush.left)) / step))
	return floori((n + 1) * speed + EPSILON) - floori(n * speed + EPSILON)

## That step has passed.
static func wear(rush: Dictionary, step: float) -> void:
	if not running(rush): return
	var left := float(rush.left) - step
	rush.left = 0.0 if left < EPSILON else roundf(left * 1e9) / 1e9

static func valid(kitchen: Dictionary) -> bool:
	if not kitchen.has("rush"): return true
	var rush: Variant = kitchen.rush
	if not rush is Dictionary: return false
	for field in ["energy", "left"]:
		var v: Variant = rush.get(field)
		if not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0: return false
	return float(rush.energy) == floorf(float(rush.energy))

static func normalize(kitchen: Dictionary) -> void:
	var rush := of(kitchen)
	rush.energy = mini(int(rush.energy), int(balance().dishes))
	rush.left = minf(float(rush.left), float(balance().seconds))
