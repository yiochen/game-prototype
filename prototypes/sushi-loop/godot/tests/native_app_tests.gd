extends SceneTree
## Use tools/test_native.py to run this suite in an isolated user-data directory.
## The real main scene: its frame clock, a reopen, and save recovery through the
## native Retry button.

const APP = preload("res://main.tscn")
const Session = preload("res://scripts/session.gd")
const Store = preload("res://scripts/save_store.gd")
const SAVE_FILES := ["session.json", "session.backup.json", "session.pending.json", "session.backup.pending.json"]
var checks := 0
var failures: Array[String] = []


func _init() -> void:
	# A frozen wall clock: background/resume here adds no time away (#29).
	preload("res://scripts/game.gd").frozen_clock = 1000.0
	call_deferred("_run")

func _run() -> void:
	# This suite deliberately damages saves to verify recovery. Never allow its
	# fault injection to run against an ordinary user's restaurant directory.
	if not str(ProjectSettings.get_setting("application/config/custom_user_dir_name", "")).begins_with("SushiLoopTicketsTest-"):
		printerr("Run native_app_tests.gd through tools/test_native.py for isolated save storage.")
		quit(1)
		return
	var requested_size := OS.get_environment("SUSHI_LOOP_TEST_SIZE").split("x")
	if requested_size.size() == 2 and requested_size[0].is_valid_int() and requested_size[1].is_valid_int():
		root.size = Vector2i(int(requested_size[0]), int(requested_size[1]))
	var app = APP.instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await _frames()
	# Fix the service generator so revenue probes do not depend on wall-clock seed.
	app.session = Session.new_session(41)
	app._refresh();app.save_now()
	_expect(not app.session.snapshot().is_empty(), "The actual main scene opens an operating public session")
	_expect(app.grid_screen.visible, "A new game opens on the room grid")
	var stopped: Dictionary = app.session.snapshot()
	await _frames(4)
	_expect(_same(stopped, app.session.snapshot()), "The opt-in controlled clock prevents frame-driven simulation in tests")
	_test_active_clock_and_resume(app)
	app = await _test_reopen(app)
	app.queue_free()
	await _frames()
	await _test_save_recovery()
	if failures.is_empty():
		print("PASS: %s native app checks" % checks)
		quit(0)
	else:
		for failure in failures:
			printerr("FAIL: " + failure)
		printerr("%s of %s native app checks failed" % [failures.size(), checks])
		quit(1)

func _expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)

func _frames(count: int = 3) -> void:
	for index in range(count):
		await process_frame

func _test_active_clock_and_resume(app) -> void:
	var expected = Session.new()
	_expect(expected.restore(app.session.save_data()), "Active-clock fixture restores the public session")
	# #87: one frame runs at most max_steps_per_frame steps and drops the rest.
	expected.advance(0.8, 6)
	app.simulation_enabled = true
	app._process(0.8)
	_expect(_same(expected.snapshot(), app.session.snapshot()), "A slow foreground frame runs at most six steps and drops the rest")
	var before_suspend: Dictionary = app.session.snapshot()
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app._process(120.0)
	_expect(_same(before_suspend, app.session.snapshot()), "Android suspension does not run restaurant service")
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app._process(120.0)
	_expect(_same(before_suspend, app.session.snapshot()), "The first resumed frame does not credit suspended time as offline income")
	expected.advance(0.1)
	app._process(0.1)
	app.simulation_enabled = false
	_expect(_same(expected.snapshot(), app.session.snapshot()), "Normal active service continues after the resumed frame")

func _test_reopen(app):
	app.session.advance(30.023456789)
	await _frames()
	var saved: Dictionary = app.session.snapshot()
	_expect(saved.stats.sales > 0 and not saved.customers.is_empty(), "Native reopen scenario includes credited sales and active customer progress")
	_expect(app.save_now() and app.save_error.is_empty(), "The actual app commits its live session through save_now")
	var uninterrupted: RefCounted = app.session
	app.queue_free()
	await _frames()
	var reopened = APP.instantiate()
	reopened.simulation_enabled = false
	root.add_child(reopened)
	await _frames()
	_expect(_same(saved, reopened.session.snapshot()), "A fresh main scene reopens cash, guests and belt plates unchanged")
	_expect(_same(saved, reopened.world.state) and reopened.cash_pill.amount == saved.coins, "Restored transient state reaches the real renderer and cash pill")
	# Closing the first app opened its time away (#29); with the frozen clock
	# it resumes with nothing credited, like the reopened app did.
	uninterrupted.command({"type": "away_resume", "now": 1000.0})
	var expected_events: Array = uninterrupted.advance(31.027777777)
	var actual_events: Array = reopened.session.advance(31.027777777)
	await _frames()
	_expect(_same(expected_events, actual_events) and _same(uninterrupted.snapshot(), reopened.session.snapshot()), "Reopened app continuation produces identical future sales, dish identities and visitor progress")
	return reopened

func _test_save_recovery() -> void:
	# Keep one authentic, operating save for the later repair. The second
	# fixture has a valid storage checksum but is not a restorable game session.
	var fixture = Store.new("user://native-recovery-fixture")
	var expected = Session.new_session(480)
	expected.advance(24.023456789)
	_expect(fixture.save_session(expected.save_data()), "Recovery fixture serializes a real operating restaurant")
	var repair_bytes := FileAccess.get_file_as_bytes("user://native-recovery-fixture/session.json")
	fixture.save_session({"version": 1, "coins": 999999})
	var invalid_domain_bytes := FileAccess.get_file_as_bytes("user://native-recovery-fixture/session.json")
	_write_bytes("user://session.json", "{truncated restaurant".to_utf8_buffer())
	_write_bytes("user://session.backup.json", invalid_domain_bytes)
	var damaged := _save_bytes()
	var blocked = APP.instantiate()
	# Leave the normal frame clock enabled: save recovery must stop it itself.
	root.add_child(blocked)
	await _frames()
	_expect(blocked.save_blocked and blocked.recovery != null and blocked.recovery.is_visible_in_tree(), "Unreadable primary and domain-invalid backup open the native recovery overlay")
	_expect(_same(damaged, _save_bytes()), "Recovery startup preserves every existing save byte instead of writing a starter restaurant")
	var frozen: Dictionary = blocked.session.snapshot()
	_expect(blocked.advance_time(120.0).is_empty() and not blocked.save_now(), "Blocked recovery refuses controlled advancement and explicit saving")
	await _frames(8)
	_expect(_same(frozen, blocked.session.snapshot()) and _same(damaged, _save_bytes()), "Normal app frames leave the blocked restaurant frozen and save files untouched")
	var retry_center: Vector2 = blocked.recovery_retry.get_global_rect().get_center()
	await _touch(blocked, retry_center, true, 9)
	await _touch(blocked, retry_center, false, 9)
	_expect(blocked.save_blocked and _same(damaged, _save_bytes()), "Retrying still-invalid data retains the recovery overlay and original files")
	# Exercise the same native close notification and teardown used by window
	# closing; activating the Close button would terminate this entire test tree.
	blocked.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	blocked.queue_free()
	await _frames()
	_expect(_same(damaged, _save_bytes()), "Closing a blocked app preserves the invalid files through notification and teardown")
	var retry_app = APP.instantiate()
	retry_app.simulation_enabled = false
	root.add_child(retry_app)
	await _frames()
	_expect(retry_app.save_blocked, "Reopening damaged data continues to require recovery")
	_write_bytes("user://session.json", repair_bytes)
	var before_repair: Dictionary = expected.snapshot()
	retry_center = retry_app.recovery_retry.get_global_rect().get_center()
	await _touch(retry_app, retry_center, true, 10)
	await _touch(retry_app, retry_center, false, 10)
	_expect(not retry_app.save_blocked and retry_app.recovery == null and retry_app.save_error.is_empty(), "The actual native Retry button opens a repaired save and removes recovery")
	_expect(_same(before_repair, retry_app.session.snapshot()) and _same(before_repair, retry_app.world.state), "Repair restores exact cash and meal progress without duplicating earlier sales")
	_expect(retry_app.save_now(), "Successful recovery re-enables ordinary persistence")
	var expected_events: Array = expected.advance(20.017)
	var actual_events: Array = retry_app.advance_time(20.017)
	_expect(_same(expected_events, actual_events) and _same(expected.snapshot(), retry_app.session.snapshot()), "Recovered play continues with the same future sales and transient state as the valid source")
	retry_app.queue_free()
	await _frames()
	# AudioServer releases stopped voices on its mixing thread. Headless frames
	# can run faster than one mixer buffer, so let teardown reach that thread.
	await create_timer(0.1).timeout

func _save_bytes() -> Dictionary:
	var result := {}
	for filename in SAVE_FILES:
		var path: String = "user://".path_join(filename)
		result[filename] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	return result

func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not create recovery fault fixture: " + path)
		return
	file.store_buffer(bytes)
	file.close()

func _touch(app, local_position: Vector2, down: bool, index: int = 0, cancelled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = app.get_viewport_transform() * local_position
	event.pressed = down
	event.canceled = cancelled
	Input.parse_input_event(event)
	await _frames(2)

func _same(a: Variant, b: Variant) -> bool:
	a = GameSession.flat_view(a) if a is Dictionary and a.has("engine") else a
	b = GameSession.flat_view(b) if b is Dictionary and b.has("engine") else b
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) < 0.000000001
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key in a:
			# A room's earning rate and session total are an unsaved display
			# window (#87): a reopened room starts counting again.
			if a.has("per_minute") and key in ["per_minute", "total"]: continue
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for index in range(a.size()):
			if not _same(a[index], b[index]):
				return false
		return true
	return a == b
