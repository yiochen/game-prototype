extends Control
## The UI playground (DEV · UI playground, or --ui-playground; system Back closes it through Game):
## every shared widget in scripts/ui/ and GameButton, one live demo per variant, built from
## content/ui_playground.json. Each card is titled with the widget's class in game code
## (derived from its script, so a screen-specific one-off cannot hide here) and the variant's
## setup; the buttons under it drive its states, so every change shows its motion (UiMotion).
## Each demo's extra static states (`compare`) appear only in `board()`, which
## tests/capture_ui_kit.gd renders so tools/compare_ui_kit.py can diff the native widgets against
## design/ui-kit/compare/ (the same JSON).
signal close_requested
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const UiMotion = preload("res://scripts/ui/ui_motion.gd")
const UiBox = preload("res://scripts/ui/ui_box.gd")
const UiHud = preload("res://scripts/ui/ui_hud.gd")
const UiCount = preload("res://scripts/ui/ui_count.gd")
const UiDot = preload("res://scripts/ui/ui_dot.gd")
const UiChip = preload("res://scripts/ui/ui_chip.gd")
const UiBar = preload("res://scripts/ui/ui_bar.gd")
const UiTip = preload("res://scripts/ui/ui_tip.gd")
const UiBubble = preload("res://scripts/ui/ui_bubble.gd")
const UiClose = preload("res://scripts/ui/ui_close.gd")
const GameButton = preload("res://scripts/game_button.gd")
const SPEC := "res://content/ui_playground.json"
const TONES := {"primary": GameButton.Tone.PRIMARY, "secondary": GameButton.Tone.SECONDARY, "maple": GameButton.Tone.MAPLE, "walnut": GameButton.Tone.WALNUT, "link": GameButton.Tone.LINK}
const CHIP_TONES := ["short", "ok", ""]

var _scroll: ScrollContainer
var _content: Control
var _close: UiClose
var _built_for := Vector2.ZERO
var _log: Label
## Each card's live widget by cell id (tests drive them).
var demos := {}
## Each card's state buttons by cell id: [GameButton, ...].
var controls := {}
## Each card's title (the class in game code) by cell id.
var titles := {}
## Touch scrolling (the project doesn't emulate the mouse from touch, so ScrollContainer never
## sees a drag): a drag past the slop scrolls the page and cancels the press it started on.
const DRAG_SLOP := 10.0
var _touch := -1
var _touch_from := Vector2.ZERO
var _touch_scroll := 0
var _dragging := false
var _cancelling := false
## Room left at the top for the status bar and camera cutout (Game sets it).
var top_inset := 0.0: set = _set_top_inset

static func spec() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SPEC))

## Each demo cell, then its extra static states (`compare`): props merged, null deletes a key.
static func expanded(cells: Array) -> Array:
	var out := []
	for cell in cells:
		out.append(cell)
		for extra in cell.get("compare", []):
			var state: Dictionary = cell.duplicate(true)
			for key in extra:
				if key != "props": state[key] = extra[key]
			var props: Dictionary = cell.props.duplicate(true)
			props.merge(extra.props, true)
			for key in props.keys():
				if props[key] == null: props.erase(key)
			state.props = props; state.erase("compare")
			out.append(state)
	return out

## The widget's class as game code names it: its script file in PascalCase (ui_hud.gd -> UiHud).
static func code_name(node: Node) -> String:
	var script: Script = node.get_script()
	if script == null: return ""
	return script.resource_path.get_file().get_basename().to_pascal_case()

## One widget for `cell`, placed at the cell's (x, y) inside a parent at `unit`.
static func make_widget(cell: Dictionary, unit: float) -> Control:
	var props: Dictionary = cell.props
	var node: Control
	match String(cell.widget):
		"hud": node = UiHud.new(); node.setup(props, unit)
		"count": node = UiCount.new(); node.setup(int(props.value), unit)
		"dot":
			node = UiDot.new(); node.setup(unit); node.visible = true
			# The cell's (x, y) is the red disc (as .ui-dot); the ring box is 2 px outside it.
			node.position = Vector2(float(cell.x) - 2.0, float(cell.y) - 2.0) * unit
			return node
		"chip": node = UiChip.new(); node.setup(props, unit)
		"bar": node = UiBar.new(); node.setup({"kind": props.kind, "value": props.value, "w": props.bw}, unit)
		"tip": node = UiTip.new(); node.setup(props, unit)
		"bubble": node = UiBubble.new(); node.setup(props, unit)
		"close": node = UiClose.new(); node.setup(props, unit)
		"panel", "sheet", "catalog":
			var preset: Dictionary = UiKit.panel() if cell.widget == "panel" else (UiKit.sheet() if cell.widget == "sheet" else UiKit.catalog())
			node = UiBox.new(preset, unit)
			node.size = Vector2(float(props.bw), float(props.bh)) * unit
		"button": node = _button(props, unit)
		"glyphs":
			node = Control.new()
			var names: Array = props.names
			for i in range(names.size()):
				var glyph := TextureRect.new(); glyph.texture = UiKit.glyph(names[i]); glyph.modulate = UiKit.WALNUT
				glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				glyph.position = Vector2((i % 8) * 40 + 6, (i / 8) * 40 + 6) * unit; glyph.size = Vector2.ONE * 28 * unit
				node.add_child(glyph)
		"art":
			node = Control.new()
			var paths: Array = props.paths
			for i in range(paths.size()):
				var image := TextureRect.new(); image.texture = UiKit.art(paths[i])
				image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				image.position = Vector2(i * 48 + 4, 4) * unit; image.size = Vector2.ONE * 40 * unit
				node.add_child(image)
	node.position = Vector2(float(cell.x), float(cell.y)) * unit
	return node

static func _button(props: Dictionary, unit: float) -> Control:
	var button: GameButton = GameButton.new()
	button.text = str(props.get("text", ""))
	button.tone = TONES[str(props.get("tone", "secondary"))]
	button.caption_px = 17.0
	button.radius = 999.0
	button.grain_width = 390.0
	if props.has("glyph"): button.glyph = UiKit.glyph(props.glyph)
	if props.has("cost"): button.cost = str(props.cost); button.cost_icon = UiKit.art(props.cost_icon); button.text = "Upgrade " + str(props.cost)
	if props.has("cost"): button.captioned = false
	if props.has("short"): button.short = str(props.short)
	button.selected = bool(props.get("selected", false))
	button.disabled = bool(props.get("disabled", false))
	button.dot = bool(props.get("dot", false))
	button.size = Vector2(float(props.bw), 52.0) * unit
	button.fit(unit)
	if props.get("pressed", false): button.hold(true)
	return button

## One cell: its background and its widget, `w` x `h` kit px.
static func make_cell(cell: Dictionary, backgrounds: Dictionary, unit: float) -> Control:
	var holder := Control.new()
	holder.size = Vector2(float(cell.w), float(cell.h)) * unit
	holder.clip_contents = true
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var bg := ColorRect.new(); bg.color = Color(String(backgrounds[cell.bg])); bg.size = holder.size; bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bg)
	holder.add_child(make_widget(cell, unit))
	return holder

## Every cell and compare state stacked in one column at `unit`, as design/ui-kit/compare/ lays them out.
static func board(unit: float) -> Control:
	var data := spec()
	var root := Control.new()
	var y := 0.0
	var width := 0.0
	for cell in expanded(data.cells):
		var holder := make_cell(cell, data.backgrounds, unit)
		holder.position = Vector2(0, y); y += holder.size.y
		width = maxf(width, holder.size.x)
		root.add_child(holder)
	root.size = Vector2(width, y)
	return root

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	var backdrop := ColorRect.new(); backdrop.color = Color("1f4466"); backdrop.set_anchors_preset(Control.PRESET_FULL_RECT); backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_scroll = ScrollContainer.new(); _scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_close = UiClose.new(); _close.pressed.connect(func(): close_requested.emit())
	add_child(_close)
	resized.connect(_build)

func open() -> void:
	show(); _build(); _close.grab_focus()

func _input(event: InputEvent) -> void:
	if not visible or _cancelling: return
	if event is InputEventScreenTouch and event.pressed:
		var local: Vector2 = make_input_local(event).position
		if _touch == -1 and Rect2(_scroll.position, _scroll.size).has_point(local):
			_touch = event.index; _touch_from = local; _touch_scroll = _scroll.scroll_vertical; _dragging = false
	elif event is InputEventScreenDrag and event.index == _touch:
		var delta: Vector2 = make_input_local(event).position - _touch_from
		if not _dragging and delta.length() > DRAG_SLOP * size.x / 380.0:
			_dragging = true; _cancel_press(event.index)
		if _dragging:
			_scroll.scroll_vertical = _touch_scroll - int(delta.y)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and event.index == _touch:
		_touch = -1
		if _dragging: _dragging = false; get_viewport().set_input_as_handled()

## Release the touch off-screen so the button it started on lets go (button_up, no press).
func _cancel_press(index: int) -> void:
	var release := InputEventScreenTouch.new(); release.index = index; release.pressed = false; release.canceled = true
	release.position = Vector2(-100000, -100000)
	_cancelling = true; get_viewport().push_input(release); _cancelling = false

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled(); close_requested.emit()

## Sections flow their cards left to right at the screen's unit (380 kit px across).
func _build() -> void:
	if not visible or size.x <= 0.0 or _built_for == size: return
	_built_for = size
	var unit := size.x / 380.0
	_scroll.position = Vector2(0, top_inset); _scroll.size = size - Vector2(0, top_inset)
	_close.setup({}, unit); _close.position = Vector2(size.x - 56.0 * unit, top_inset + 12.0 * unit)
	if _content: _content.queue_free()
	demos.clear(); controls.clear(); titles.clear()
	_content = Control.new(); _scroll.add_child(_content)
	var data := spec()
	var pad := 10.0 * unit
	var y := 16.0 * unit
	var title := _heading("UI playground", 26.0 * unit); title.position = Vector2(pad, y); _content.add_child(title)
	var note := _heading("Each card: the class in game code, its setup, a live demo, and buttons for its states.", 12.0 * unit, 700)
	note.position = Vector2(pad, y + 34.0 * unit); note.size.x = size.x - 2.0 * pad - 50.0 * unit; note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(note)
	_log = _heading("Tap anything.", 12.0 * unit, 800); _log.modulate = Color("ffd98a")
	_log.position = Vector2(pad, y + 70.0 * unit); _content.add_child(_log)
	y += 96.0 * unit
	var section := ""
	var x := pad
	var row_h := 0.0
	for cell in data.cells:
		if cell.section != section:
			section = cell.section
			y += row_h + (18.0 * unit if row_h > 0.0 else 0.0); x = pad; row_h = 0.0
			var heading := _heading(section, 18.0 * unit); heading.position = Vector2(pad, y); _content.add_child(heading)
			y += 28.0 * unit
		var card := _card(cell, data.backgrounds, unit, size.x - 2.0 * pad)
		if x + card.size.x > size.x - pad and x > pad:
			x = pad; y += row_h + 14.0 * unit; row_h = 0.0
		card.position = Vector2(x, y)
		_content.add_child(card)
		x += card.size.x + 12.0 * unit; row_h = maxf(row_h, card.size.y)
	_content.custom_minimum_size = Vector2(size.x, y + row_h + 40.0 * unit)

## A card: the code name, the variant, the live cell, then the buttons that change its state.
func _card(cell: Dictionary, backgrounds: Dictionary, unit: float, room: float) -> Control:
	var card := Control.new()
	var holder := make_cell(cell, backgrounds, unit)
	var widget: Control = holder.get_child(1)
	var name := code_name(widget)
	if name == "": name = String(cell.get("code", cell.section))
	var title := _heading(name, 13.0 * unit, 900)
	var subtitle := _heading(String(cell.get("label", "")), 11.0 * unit, 700); subtitle.modulate = Color(1, 1, 1, .72)
	var buttons := []
	for action in _actions(String(cell.get("demo", "")), widget, unit):
		var button: GameButton = GameButton.new()
		button.text = action[0]; button.tone = GameButton.Tone.SECONDARY
		button.caption_px = 13.0; button.radius = 999.0
		button.size = Vector2(UiKit.text_width(action[0], 13.0 * unit, 850) / unit + 26.0, 44.0) * unit
		button.fit(unit)
		var run: Callable = action[1]
		var caption: String = action[0]
		button.pressed.connect(func(): run.call(); _note("%s · %s" % [name, caption]))
		buttons.append(button)
	var controls_w := 0.0
	for button in buttons: controls_w += button.size.x + 6.0 * unit
	var w := minf(room, maxf(maxf(holder.size.x, controls_w - 6.0 * unit), maxf(_text_w(title), _text_w(subtitle))))
	title.position = Vector2.ZERO; card.add_child(title)
	subtitle.position = Vector2(0, 17.0 * unit); subtitle.size.x = w; subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; card.add_child(subtitle)
	var top := 17.0 * unit + subtitle.get_minimum_size().y + 4.0 * unit
	holder.position = Vector2(0, top); card.add_child(holder)
	var y := top + holder.size.y + 6.0 * unit
	var x := 0.0
	for button in buttons:
		if x + button.size.x > w and x > 0.0: x = 0.0; y += 50.0 * unit
		button.position = Vector2(x, y); card.add_child(button)
		x += button.size.x + 6.0 * unit
	if not buttons.is_empty(): y += 48.0 * unit
	card.size = Vector2(w, y)
	if widget is BaseButton: widget.pressed.connect(func(): _note("%s pressed (%s)" % [name, widget.text]))
	demos[cell.id] = widget; controls[cell.id] = buttons; titles[cell.id] = name
	return card

func _text_w(label: Label) -> float:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x

func _note(message: String) -> void:
	if _log: _log.text = "Last: " + message

## The state changes each demo offers: [[caption, callable], ...].
func _actions(demo: String, w: Control, unit: float) -> Array:
	match demo:
		"amount":
			return [["−400", func(): w.set_amount(maxi(0, w.amount - 400))], ["+1,250", func(): w.set_amount(w.amount + 1250)]]
		"hud-button":
			return [["Toggle dot", func(): w.set_dot(not w.dot)]]
		"hud-count":
			return [["+1", func(): w.set_count(w.count() + 1)], ["Clear", func(): w.set_count(0)], ["Toggle dot", func(): w.set_dot(not w.dot)]]
		"disable":
			return [["Toggle disabled", func(): w.disabled = not w.disabled]]
		"tab":
			# A tab: a tap selects it and clears its new dot.
			w.pressed.connect(func(): w.selected = not w.selected; w.dot = false)
			return [["Toggle dot", func(): w.dot = not w.dot]]
		"short":
			return [["Toggle short", func(): w.short = "" if w.short != "" else "400"]]
		"count":
			return [["−1", func(): w.set_value(maxi(0, w.value - 1))], ["+1", func(): w.set_value(w.value + 1)], ["+10", func(): w.set_value(w.value + 10)]]
		"dot":
			return [["Toggle", func(): w.shown(not w.is_shown())]]
		"pop":
			return [["Open", func(): UiMotion.pop(w)]]
		"rise":
			var rest := w.position
			return [["Open", func(): w.position = rest; UiMotion.rise(w, Vector2(0, w.size.y))]]
		"chip-rate":
			var rate := [9]
			return [["+1/min", func(): rate[0] += 1; w.update({"text": "%d/min" % rate[0]})]]
		"chip-tone":
			return [["Next tone", func(): w.update({"tone": CHIP_TONES[(CHIP_TONES.find(str(w.props.get("tone", ""))) + 1) % CHIP_TONES.size()]})]]
		"chip-port":
			return [["In / out", func(): w.update({"port": "out", "text": "1 out"} if w.props.port == "in" else {"port": "in", "text": "2 in"})]]
		"bar":
			return [["+15%", func(): w.set_value(w.value + 0.15)], ["Empty", func(): w.set_value(0.0)],
				["Kind", func(): w.set_kind({"rep": "mas", "mas": "heat", "heat": "rep"}[w.kind]); UiMotion.bump(w, 1.04)]]
		"tip":
			var warn := [false]
			var toggle := func():
				if w.visible and w.scale.x >= 0.99: w.dismiss()
				else: w.appear()
			return [["Show / hide", toggle],
				["Toggle warn", func(): warn[0] = not warn[0]; w.setup({"text": "Open a plot next to the pier first" if warn[0] else "Not in this preview", "warn": warn[0]}, unit); w.appear()]]
		"bubble":
			var alert := [false]
			# In the world a tap takes the bubble; the demo brings it back.
			var back := func():
				if is_instance_valid(w): w.appear()
			w.pressed.connect(func(): w.collect(); get_tree().create_timer(0.8).timeout.connect(back))
			return [["Toggle alert", func(): alert[0] = not alert[0]; w.set_alert(alert[0])]]
	return []

func _set_top_inset(value: float) -> void:
	if value == top_inset: return
	top_inset = value; _built_for = Vector2.ZERO; _build()

func _heading(value: String, px: float, weight := 900) -> Label:
	var label := Label.new(); label.text = value
	label.add_theme_font_override("font", UiKit.font(weight)); label.add_theme_font_size_override("font_size", int(px))
	label.add_theme_color_override("font_color", Color("fff1d3"))
	return label
