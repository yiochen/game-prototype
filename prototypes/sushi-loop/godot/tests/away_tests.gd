extends SceneTree
## Time away (#29, #87): a frozen restaurant and one settling-run credit per
## interval, credited once on resume. Every scenario goes through the public
## command/time/save boundary. Rates themselves: tests/room_sim_tests.gd.
const Session = preload("res://scripts/session.gd")
const Away = preload("res://scripts/features/away.gd")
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

func reopen(game: GameSession) -> GameSession:
	var copy := Session.new()
	return copy if copy.restore(JSON.parse_string(JSON.stringify(game.save_data()))) else null

func away(game: GameSession) -> Dictionary:
	return GameSession.flat_view(game.save_data()).state.away

func restaurant(game: GameSession) -> Dictionary:
	var view: Dictionary = game.snapshot()
	# Compared as saved JSON: a reopened save carries the same values at JSON precision.
	return JSON.parse_string(JSON.stringify({"customers": view.customers, "objects": view.objects, "mode": view.mode, "camera": view.camera}))

## Equal at JSON precision: a float that went through a save once more may
## differ in its last digit.
func same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float): return absf(float(a) - float(b)) < 0.000000001
	if a is Dictionary and b is Dictionary:
		return a.size() == b.size() and a.keys().all(func(k): return b.has(k) and same(a[k], b[k]))
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not same(a[i], b[i]): return false
		return true
	return a == b

func run() -> void:
	expedition_return()
	plain_reopen()
	mid_expedition()
	print("Time away: %s checks, %s failures" % [count, failures.size()])
	quit(0 if failures.is_empty() else 1)

func expedition_return() -> void:
	var game := Session.new_session(4, {"workshop": "open"})
	for i in range(60): game.advance(0.5)
	var frozen := restaurant(game)
	var coins: int = game.snapshot().coins
	var expected: int = estimate(game, 900.0)
	check(game.command({"type": "expedition_start", "now": 1000.0, "seed": 7}).ok, "expedition starts")
	check(away(game).started == 1000.0, "Start opens the time-away interval")
	check(game.advance(30.0).is_empty() and same(restaurant(game), frozen), "the restaurant does not simulate during the dive")
	game.command({"type": "expedition_pause"})
	check(not game.command({"type": "away_resume", "now": 1500.0}).ok, "no credit while the run is still on screen")
	var ended: Dictionary = game.command({"type": "expedition_give_up", "now": 1500.0})
	check(ended.ok and game.advance(10.0).is_empty(), "results and award keep the restaurant frozen")
	check(not game.command({"type": "away_resume", "now": 1600.0}).ok, "no credit before the results are acknowledged")
	game.command({"type": "expedition_acknowledge", "id": ended.result.id})
	var credit: Dictionary = game.command({"type": "away_resume", "now": 1900.0})
	check(credit.ok and credit.amount == expected and credit.amount > 0, "return credits the whole interval once (%s, expected %d)" % [credit.get("amount"), expected])
	check(game.snapshot().coins == coins + expected, "credit lands in the balance")
	check(same(restaurant(game), frozen), "guests, dishes and belts are exactly as they were at Start")
	var again: Dictionary = game.command({"type": "away_resume", "now": 1900.0})
	check(again.ok and not again.changed and game.snapshot().coins == coins + expected, "a repeated return never credits again")
	var events: Array = []
	for i in range(20): events.append_array(game.advance(0.5))
	check(not events.is_empty(), "service resumes after the credit")

func plain_reopen() -> void:
	var game := Session.new_session(5, {"workshop": "open"})
	for i in range(60): game.advance(0.5)
	check(game.command({"type": "away_begin", "now": 110.0}).changed, "closing opens an interval")
	var expected: int = estimate(game, 290.0)
	var reopened := reopen(game)
	var frozen := restaurant(reopened)
	check(reopened != null and reopened.advance(5.0).is_empty(), "a reopened, unresumed restaurant stays frozen")
	var coins: int = reopened.snapshot().coins
	var credit: Dictionary = reopened.command({"type": "away_resume", "now": 400.0})
	check(credit.ok and credit.amount == expected and credit.seconds == 290.0, "reopen credits closed time once")
	check(same(restaurant(reopened), frozen), "reopen restores the saved restaurant without fast-forwarding")
	var twice := reopen(reopened)
	var repeat: Dictionary = twice.command({"type": "away_resume", "now": 400.0})
	check(repeat.amount == 0 and twice.snapshot().coins == coins + expected, "reopening the credited save again pays nothing")
	var restored := reopen(reopened)
	var running: Dictionary = restored.save_data()
	check(restored.command({"type": "away_resume", "now": 520.0}).amount == 0 and restored.save_data() == running, "returning from dive prep never credits the running restaurant")
	restored.command({"type": "away_begin", "now": 520.0})
	check(restored.command({"type": "away_resume", "now": 520.0}).amount == 0 and restored.save_data() == running, "a zero-length absence leaves the save exactly as it was")
	restored.command({"type": "away_begin", "now": 460.0})
	restored.command({"type": "away_resume", "now": 520.0})
	# A clock moved backwards never re-credits an earlier stretch.
	restored.command({"type": "away_begin", "now": 300.0})
	check(away(restored).started == 520.0, "an interval never starts before the last credit")
	var backwards: Dictionary = restored.command({"type": "away_resume", "now": 200.0})
	check(backwards.amount == 0, "an earlier clock credits nothing")
	# There is no Edit pause (#90): an open palette still earns while away.
	var edit := Session.new_session(6, {"workshop": "open"})
	for i in range(60): edit.advance(0.5)
	edit.command({"type": "set_mode", "mode": "edit"})
	edit.command({"type": "away_begin", "now": 0.0})
	check(edit.command({"type": "away_resume", "now": 3600.0}).amount > 0 and edit.snapshot().mode == "edit", "an open palette resumes open, with income")
	var corrupt: Dictionary = GameSession.flat_view(reopened.save_data())
	corrupt.state.away.started = float(corrupt.state.away.credited_through) - 10.0
	check(not Session.new().restore(corrupt), "an interval overlapping a credited one is rejected")

func mid_expedition() -> void:
	var game := Session.new_session(8, {"workshop": "open"})
	for i in range(60): game.advance(0.5)
	var frozen := restaurant(game)
	var expected: int = estimate(game, 700.0)
	game.command({"type": "expedition_start", "now": 1000.0, "seed": 7})
	check(not game.command({"type": "away_begin", "now": 1100.0}).changed, "closing mid-dive keeps the dive's interval")
	var reopened := reopen(game)
	check(reopened.snapshot().expedition.run != null and not reopened.command({"type": "away_resume", "now": 1200.0}).ok, "reopening mid-dive returns to the dive without a credit")
	reopened.command({"type": "expedition_pause"})
	var ended: Dictionary = reopened.command({"type": "expedition_give_up", "now": 1600.0})
	reopened.command({"type": "expedition_acknowledge", "id": ended.result.id})
	var credit: Dictionary = reopened.command({"type": "away_resume", "now": 1700.0})
	check(credit.amount == expected and credit.seconds == 700.0, "dive plus closed time is one interval")
	check(same(restaurant(reopened), frozen), "the restaurant from Start is restored after a mid-dive reopen")
