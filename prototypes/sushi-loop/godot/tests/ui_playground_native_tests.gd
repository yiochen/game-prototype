extends SceneTree
## The UI playground with real touches: the DEV menu opens it; every card is titled with its
## widget's class in game code; every demo's state buttons change the widget and the change
## animates (UiMotion), presses sink and ease back; the round X and system Back close it.
const Cheats = preload("res://scripts/cheats.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const GameButton = preload("res://scripts/game_button.gd")
## Every class a card may name: the shared widgets, nothing made for one screen.
const SHARED := ["UiHud", "GameButton", "UiCount", "UiDot", "UiBox", "UiClose", "UiChip", "UiBar", "UiTip", "UiBubble", "UiKit.glyph(name)", "UiKit.art(path)"]
var app
var pg
var count := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	count += 1
	if not value: failures.append(message); printerr("FAIL: " + message)

func frames(n := 3) -> void:
	for i in n: await process_frame

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = app.get_viewport_transform() * at; e.pressed = down
	Input.parse_input_event(e); await frames()

func drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = app.get_viewport_transform() * at
	Input.parse_input_event(e); await frames(1)

func into_view(control: Control) -> void:
	pg._scroll.ensure_control_visible(control); await frames(3)

func tap(control: Control) -> void:
	await into_view(control)
	var at := control.get_global_rect().get_center()
	await touch(at, true); await touch(at, false)

## Tap the card's state button captioned `caption`.
func press(id: String, caption: String) -> void:
	for button in pg.controls.get(id, []):
		if button.text == caption: await tap(button); return
	check(false, "%s has a %s button" % [id, caption])

func moving(node: Control) -> bool: return UiMotion.is_moving(node)

func find(node: Node, test: Callable) -> Control:
	for child in node.get_children():
		if test.call(child): return child
		var found := find(child, test)
		if found: return found
	return null

## A press sinks from pointer down (eased) and eases back after release.
func check_press(widget: Control, label: String) -> void:
	await into_view(widget)
	var at := widget.get_global_rect().get_center()
	await touch(at, true); await wait(0.1)
	check(widget.sink > 0.9, "%s sinks from pointer down" % label)
	await touch(at, false)
	check(moving(widget) or widget.sink < 0.9, "%s eases back up on release" % label)
	await wait(0.25)
	check(absf(widget.sink) < 0.02, "%s comes to rest" % label)

func run() -> void:
	root.size = Vector2i(390, 844)
	Cheats._enabled = true
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await frames(5)
	pg = app.ui_playground
	check(pg != null and not pg.visible, "the playground exists behind the DEV menu, closed")
	app.cheat_menu.open(); await frames()
	var entry := find(app.cheat_menu, func(n): return n is Button and n.text == "DEV · UI playground")
	check(entry != null, "the DEV menu lists DEV · UI playground")
	if entry: await tap_plain(entry)
	await frames(5)
	check(pg.visible, "a touch on DEV · UI playground opens it")

	# Labels: every card names a shared class from game code; one demo per variant.
	for id in pg.titles:
		check(pg.titles[id] in SHARED, "card %s is titled with a shared class (%s)" % [id, pg.titles[id]])
	check(pg.demos.size() == 23, "23 demos, one per variant (got %d)" % pg.demos.size())
	var edits := 0
	for id in pg.demos:
		if pg.demos[id] is Button and pg.demos[id].text == "Edit": edits += 1
	check(edits == 1, "one Edit demo; its pressed look is a live press, not a second card")

	# UiHud status pill: the amount ticks and the capsule swells.
	var cash = pg.demos["hud-cash"]
	await press("hud-cash", "+1,250"); await frames(2)
	check(moving(cash) and cash.label != "13,650", "UiHud amount ticks up rather than jumping")
	await wait(0.6)
	check(cash.label == "13,650" and not moving(cash), "UiHud amount lands on 13,650")
	await press("hud-cash", "−400"); await wait(0.6)
	check(cash.label == "13,250", "UiHud amount ticks down to 13,250")

	# UiHud button: press and the shared dot.
	var edit = pg.demos["hud-edit"]
	await check_press(edit, "UiHud Edit")
	await press("hud-edit", "Toggle dot"); await frames(2)
	check(edit._dot.visible and moving(edit._dot), "UiHud's UiDot pops in")
	await wait(0.4); check(edit._dot.scale.is_equal_approx(Vector2.ONE), "the dot settles at full size")

	# UiHud icon-only with a count badge.
	var trophy = pg.demos["hud-trophy"]
	await press("hud-trophy", "+1"); await frames(2)
	check(trophy.count() == 3 and moving(trophy._count) and trophy._count.scale.x > 1.0, "the count badge swells on a new number")
	await press("hud-trophy", "Clear"); await wait(0.35)
	check(not trophy._count.visible, "Clear shrinks the badge away")
	await press("hud-trophy", "+1"); await frames(2)
	check(trophy._count.visible and moving(trophy._count) and trophy._count.scale.x < 1.0, "a badge from 0 pops in")
	await check_press(trophy, "UiHud icon-only")

	# GameButton: press, disabled, tab select + dot, price short.
	var primary: GameButton = pg.demos["btn-primary"]
	var presses := [0]
	primary.pressed.connect(func(): presses[0] += 1)
	await check_press(primary, "GameButton PRIMARY")
	check(presses[0] == 1, "releasing on it presses it once")
	await press("btn-primary", "Toggle disabled")
	check(primary.disabled, "Toggle disabled disables it")
	await tap(primary)
	check(presses[0] == 1 and absf(primary.sink) < 0.01, "a disabled GameButton neither presses nor sinks")
	await press("btn-primary", "Toggle disabled")
	var tab: GameButton = pg.demos["btn-maple-dot"]
	check(tab.dot_panel.visible, "the tab starts with its new dot")
	await tap(tab); await frames(2)
	check(tab.selected and moving(tab.dot_panel), "a tap selects the tab and its dot shrinks away")
	check(moving(tab.visual) or tab.visual.scale.x != 1.0, "the newly selected tab swells")
	await wait(0.35)
	check(not tab.dot_panel.visible, "the dot is gone")
	await press("btn-maple-dot", "Toggle dot"); await frames(2)
	check(tab.dot_panel.visible and moving(tab.dot_panel), "Toggle dot pops the same UiDot back")
	var price: GameButton = pg.demos["btn-maple-price"]
	await press("btn-maple-price", "Toggle short")
	check(price.short == "400" and price.have_label.visible, "Toggle short shows have / cost")
	await check_press(pg.demos["btn-walnut"], "GameButton WALNUT")

	# UiCount and UiDot on their own.
	var badge = pg.demos["count-2"]
	await press("count-2", "+10"); await frames(2)
	check(badge.value == 12 and moving(badge), "UiCount swells to 12")
	await press("count-2", "−1"); await wait(0.3)
	check(badge.value == 11 and badge.visible, "UiCount steps down to 11")
	var dot = pg.demos["dot"]
	await press("dot", "Toggle"); await frames(2)
	check(moving(dot), "UiDot shrinks away")
	await wait(0.3); check(not dot.visible, "UiDot hidden")
	await press("dot", "Toggle"); await frames(2)
	check(dot.visible and moving(dot), "UiDot pops back in")

	# Surfaces.
	var panel = pg.demos["panel"]
	await press("panel", "Open"); await frames(2)
	check(moving(panel) and panel.scale.x < 1.0, "Open pops the panel in")
	var sheet = pg.demos["sheet"]
	var rest: Vector2 = sheet.position
	await press("sheet", "Open"); await frames(2)
	check(moving(sheet) and sheet.position.y > rest.y, "Open slides the sheet up from below")
	await wait(0.4); check(sheet.position.is_equal_approx(rest), "the sheet settles where it rests")

	# UiClose press.
	await check_press(pg.demos["close"], "UiClose")

	# UiChip changes.
	var chip = pg.demos["chip-cash"]
	await press("chip-cash", "+1/min"); await frames(2)
	check(chip.props.text == "10/min" and moving(chip), "UiChip text changes with a swell")
	var tone = pg.demos["chip-short"]
	await press("chip-short", "Next tone")
	check(str(tone.props.tone) == "ok", "UiChip tone short -> ok")
	var port = pg.demos["chip-in"]
	await press("chip-in", "In / out")
	check(port.props.port == "out", "UiChip port in -> out")

	# UiBar fill eases.
	var bar = pg.demos["bar-rep"]
	var before: float = bar._fill.size.x
	await press("bar-rep", "+15%"); await frames(3)
	var target: float = bar.size.x * 0.67
	check(bar._fill.size.x > before and bar._fill.size.x < target - 0.5, "UiBar fill eases toward 67%")
	await wait(0.6); check(absf(bar._fill.size.x - target) < 0.5, "UiBar lands on 67%")
	await press("bar-rep", "Kind")
	check(bar.kind == "mas", "UiBar kind swaps to mastery")

	# UiTip appears and dismisses.
	var tip = pg.demos["tip"]
	await press("tip", "Show / hide"); await frames(2)
	check(moving(tip), "UiTip shrinks back into its caret")
	await wait(0.3); check(not tip.visible, "UiTip hidden")
	await press("tip", "Show / hide"); await frames(2)
	check(tip.visible and moving(tip) and tip.scale.x < 1.0, "UiTip pops out of its caret")

	# UiBubble: press, then a tap collects it and the demo brings it back.
	var bubble = pg.demos["bubble-cash"]
	await into_view(bubble)
	var at: Vector2 = bubble.get_global_rect().get_center()
	await touch(at, true); await wait(0.1)
	check(bubble.sink > 0.9, "UiBubble sinks onto its shadow from pointer down")
	await touch(at, false); await frames(2)
	check(bubble.disabled and moving(bubble), "a tap collects the bubble: it shrinks into its tail")
	await wait(1.2)
	check(bubble.visible and not bubble.disabled and bubble.scale.is_equal_approx(Vector2.ONE), "the demo pops it back")
	await press("bubble-cash", "Toggle alert"); await frames(2)
	check(moving(bubble), "Toggle alert swaps the rim with a swell")

	# Touch drag scrolls the page (no mouse emulation on Android); a drag that starts on a
	# button scrolls instead of pressing it, and the button springs back.
	pg._scroll.scroll_vertical = 0; await frames(3)
	var start_btn: GameButton = pg.demos["btn-primary"]
	var start: Vector2 = start_btn.get_global_rect().get_center()
	var before_presses: int = presses[0]
	await touch(start, true)
	for i in range(1, 11): await drag(start - Vector2(0, 30.0 * i))
	check(pg._scroll.scroll_vertical > 200, "a touch drag scrolls the playground (%d)" % pg._scroll.scroll_vertical)
	await touch(start - Vector2(0, 300), false); await wait(0.25)
	check(presses[0] == before_presses, "a drag that starts on a button doesn't press it")
	check(absf(start_btn.sink) < 0.02 and not start_btn.button_pressed, "the button lets go when the drag starts")
	var bottom: float = pg._scroll.get_v_scroll_bar().max_value - pg._scroll.size.y
	var at_y: Vector2 = Vector2(195, 600)
	for n in 12:
		await touch(at_y, true)
		for i in range(1, 9): await drag(at_y - Vector2(0, 60.0 * i))
		await touch(at_y - Vector2(0, 480), false)
	check(pg._scroll.scroll_vertical >= bottom - 2, "repeated drags reach the bottom (%d of %d)" % [pg._scroll.scroll_vertical, bottom])
	await tap(pg.demos["bubble-cash"]); await frames(2)
	check(pg.demos["bubble-cash"].disabled, "a plain tap still presses after scrolling")

	# The round X closes it; system Back closes it again after reopening.
	await tap_plain(pg._close)
	check(not pg.visible, "a touch on the round X closes the playground")
	pg.open(); await frames()
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST); await frames()
	check(not pg.visible, "system Back closes the playground")
	cash = null; edit = null; trophy = null; primary = null; tab = null; price = null; badge = null; dot = null
	panel = null; sheet = null; chip = null; tone = null; port = null; bar = null; tip = null; bubble = null; entry = null; pg = null
	await frames(30)
	app.queue_free(); app = null; await frames(10)
	print("ui playground native: %d checks, %d failures" % [count, failures.size()])
	quit(1 if not failures.is_empty() else 0)

func tap_plain(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	await touch(at, true); await touch(at, false)
