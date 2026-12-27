extends RefCounted
## The shared widgets' motion: one vocabulary, so every screen's feedback feels the same.
## Each call replaces the node's previous UiMotion tween, so rapid changes never stack.
##   pop(node)          appear: scale up from nothing, settling with a small overshoot
##   vanish(node)       disappear: shrink away, then hide
##   bump(node)         a value changed: a quick swell and settle
##   rise(node, from)   a surface slides in from an offset (sheets from below) and fades in
##   settle(node)       cut the motion short; the caller sets where it stands
##   count(node, a, b, apply)   tick a number from a to b, calling apply(value) each frame
## Press feedback lives in each pressable widget (an instant sink, an eased release).
const POP := 0.24
const VANISH := 0.14
const BUMP := 0.26
const RISE := 0.28
const COUNT := 0.45
const PRESS_DOWN := 0.05
const PRESS_UP := 0.14

static func _tween(node: Control, key := "ui_motion") -> Tween:
	var previous = node.get_meta(key) if node.has_meta(key) else null
	if previous is Tween and previous.is_valid(): previous.kill()
	var tween := node.create_tween()
	node.set_meta(key, tween)
	return tween

static func _centre(node: Control) -> void:
	node.pivot_offset = node.size * 0.5

static func pop(node: Control) -> void:
	if not node.is_inside_tree(): node.show(); return
	_centre(node); node.show(); node.scale = Vector2.ONE * 0.2; node.modulate.a = 0.0
	var tween := _tween(node)
	tween.tween_property(node, "scale", Vector2.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(node, "modulate:a", 1.0, POP * 0.4)

static func vanish(node: Control) -> void:
	if not node.is_inside_tree(): node.hide(); return
	_centre(node)
	var tween := _tween(node)
	tween.tween_property(node, "scale", Vector2.ONE * 0.2, VANISH).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(node, "modulate:a", 0.0, VANISH)
	tween.tween_callback(func(): node.hide(); node.scale = Vector2.ONE; node.modulate.a = 1.0)

static func bump(node: Control, amount := 1.18) -> void:
	if not node.is_inside_tree(): return
	_centre(node)
	var tween := _tween(node)
	tween.tween_property(node, "scale", Vector2.ONE * amount, BUMP * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "scale", Vector2.ONE, BUMP * 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func rise(node: Control, from: Vector2) -> void:
	if not node.is_inside_tree(): node.show(); return
	var rest := node.position
	node.show(); node.position = rest + from; node.modulate.a = 0.0
	var tween := _tween(node)
	tween.tween_property(node, "position", rest, RISE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(node, "modulate:a", 1.0, RISE * 0.5)

## Stop the node's motion where it is, fully shown.
static func settle(node: Control) -> void:
	var running = node.get_meta("ui_motion") if node.has_meta("ui_motion") else null
	if running is Tween and running.is_valid(): running.kill()
	node.modulate.a = 1.0; node.scale = Vector2.ONE

static func count(node: Control, from: float, to: float, apply: Callable) -> void:
	if not node.is_inside_tree(): apply.call(to); return
	var tween := _tween(node, "ui_motion_count")
	tween.tween_method(apply, from, to, COUNT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Ease a 0..1 press amount (`property` on `node`) toward pressed or released.
static func press(node: Object, property: String, down: bool) -> void:
	var control: Control = node
	if not control.is_inside_tree(): node.set(property, 1.0 if down else 0.0); return
	var tween := _tween(control, "ui_motion_press")
	tween.tween_property(node, property, 1.0 if down else 0.0, PRESS_DOWN if down else PRESS_UP) \
		.set_trans(Tween.TRANS_QUAD if down else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func is_moving(node: Control) -> bool:
	for key in ["ui_motion", "ui_motion_count", "ui_motion_press"]:
		if node.has_meta(key):
			var tween = node.get_meta(key)
			if tween is Tween and tween.is_valid() and tween.is_running(): return true
	return false

## 12400 -> "12,400".
static func grouped(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out
