extends RefCounted
## Time away from the restaurant (#29). Owns the `away` slice. The restaurant
## does not simulate during an expedition or while the app is closed; all of
## that wall-clock time is one interval, credited once when the restaurant
## resumes at the rate a settling run of the rooms measures (#87).
##
## Slice fields:
##   started          wall-clock start of the open interval, or null
##   credited_through end of the last credited interval; intervals never
##                    start before it, so nothing is credited twice
##   sequence         credited intervals so far
##   last             the latest credit {sequence, amount, seconds}, or null
## Balance: content/away.json. The settling run is GameSession.settle_begin.
const PATH := "res://content/away.json"
const MAX_INTEGER := 9007199254740991
static var _definition: Dictionary = {}

static func definition() -> Dictionary:
	if _definition.is_empty(): _definition = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _definition

static func initial() -> Dictionary:
	return {"started": null, "credited_through": null, "sequence": 0, "last": null}

static func is_open(state: Dictionary) -> bool:
	return state.get("away") is Dictionary and state.away.started != null

## Opens the interval at `now` unless one is already open.
static func begin(state: Dictionary, now: float) -> bool:
	var data: Dictionary = state.away
	if data.started != null: return false
	data.started = maxf(now, _floor(data))
	return true

## Seconds the open interval covers at `now`.
static func pending_seconds(state: Dictionary, now: float) -> float:
	var data: Dictionary = state.away
	if data.started == null: return 0.0
	return maxf(0.0, now - maxf(float(data.started), _floor(data)))

## Closes the interval at `now` and records `amount` as its one credit. A
## zero credit records nothing: the slice is as it was before the interval.
static func close(state: Dictionary, now: float, amount: int) -> Dictionary:
	var data: Dictionary = state.away
	var seconds := pending_seconds(state, now)
	data.started = null
	if amount <= 0: return {"sequence": int(data.sequence), "amount": 0, "seconds": seconds}
	data.credited_through = maxf(now, _floor(data))
	data.sequence = int(data.sequence) + 1
	data.last = {"sequence": int(data.sequence), "amount": amount, "seconds": seconds}
	return data.last.duplicate()

static func _floor(data: Dictionary) -> float:
	return -INF if data.credited_through == null else float(data.credited_through)

# ------------------------------------------------------------ credit

## Cash `seconds` away earns at `rate` cash a minute (the settling run's
## measure, #87). Whole cash only; never negative.
static func credit_for(rate: float, seconds: float) -> int:
	if not is_finite(rate) or not is_finite(seconds) or rate <= 0.0 or seconds <= 0.0: return 0
	return mini(MAX_INTEGER, int(floor(rate * seconds / 60.0)))

## Records a credit for time away outside an open interval (a long frame gap,
## the DEV Away cheats). A zero credit records nothing.
static func credit(state: Dictionary, amount: int, seconds: float) -> Dictionary:
	var data: Dictionary = state.away
	if amount <= 0: return {"sequence": int(data.sequence), "amount": 0, "seconds": seconds}
	data.sequence = int(data.sequence) + 1
	data.last = {"sequence": int(data.sequence), "amount": amount, "seconds": seconds}
	return data.last.duplicate()

# ------------------------------------------------------------ save

static func valid(state: Dictionary) -> bool:
	var data: Variant = state.get("away")
	if not data is Dictionary: return false
	for field in ["started", "credited_through"]:
		if data.get(field) != null and not _finite(data[field]): return false
	if not _integer(data.get("sequence")): return false
	if data.credited_through != null and data.started != null and float(data.started) < float(data.credited_through): return false
	var last: Variant = data.get("last")
	if last == null: return int(data.sequence) == 0
	return last is Dictionary and _integer(last.get("sequence")) and int(last.sequence) == int(data.sequence) and _integer(last.get("amount")) and _finite(last.get("seconds")) and float(last.seconds) >= 0.0

static func normalize(state: Dictionary) -> void:
	state.away.sequence = int(state.away.sequence)
	if state.away.last is Dictionary:
		state.away.last.sequence = int(state.away.last.sequence)
		state.away.last.amount = int(state.away.last.amount)

static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _integer(value: Variant) -> bool:
	return _finite(value) and float(value) >= 0 and float(value) == floor(float(value)) and float(value) <= MAX_INTEGER
