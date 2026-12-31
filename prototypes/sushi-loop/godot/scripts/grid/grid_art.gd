extends Control
## The #88 grid home's world layer: the open sea, the pier with its streets, lamps, rail and
## piles, the plots back to front, the pipes as glass strips with plates riding them, and the
## selection ring on the ground, and the shore (#97): the open-air Workshop under the rightmost
## column and the submarine beside its stairs, both off the plot grid. Drawn from the approved
## Blender kit and ImageGen shore art (assets/grid/, copied by tools/sync_grid_kit.py from
## design/room-grid-88-preview/ and design/dock-97-preview/), placed as the previews place it. The screen (grid_screen.gd) owns the layout numbers and the taps; this
## only draws. Everything moves with `time` and stops under reduced motion.
##
## Phones pay for every draw command rebuilt in GDScript, so the art is in layers that
## redraw only when what they show changes: the sky and sea (layout), the moving sea (every
## frame), the pier and pipe glass (layout, pipes), the rings and riding plates (while lit),
## the plots (plots, and while a new piece pops in), the selected room's pipes and their
## plates over the roofs (#93), and the shore and its added light
## (every frame while anything there moves). The moving sea stamps tinted shapes
## from one baked atlas (sea-fx.png, tools/bake_sea_fx.py), so they batch.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const DIR := "res://assets/grid/"
const COLS := 5
const ROWS := 4
const PLOT := 3.0
const STREET := 1.0
const UNITS_W := COLS * PLOT + (COLS + 1) * STREET   # 21
const UNITS_H := ROWS * PLOT + (ROWS + 1) * STREET   # 17
## Roof line above the plot centre, in grid units (the preview's ROOF).
const ROOF := {"guest": 2.3, "kitchen": 1.9}
## Building heights in grid units, for the tap target above the plot (the preview's HEIGHT).
const HEIGHT := {"guest": 2.3, "kitchen": 2.9, "locked": 1.1, "empty": 0.6, "trash": 0.8}
## The shore pieces' keys (they are not plots).
const SHORE := ["workshop", "sub"]
## The unlock (#97): the lights come on bulb by bulb, then the submarine surfaces.
const LIGHTS_SECONDS := 1.1
const EMERGE_SECONDS := 1.5
const SEA := [[0.0, "45b8dc"], [0.14, "2f93cf"], [0.32, "2275bb"], [0.52, "1a5ca3"], [0.72, "134583"], [0.88, "0d3266"], [1.0, "0a2653"]]

static var _kit := {}
static var _shore := {}
static var _textures := {}

## Layout, set by the screen: physical px per kit px, px per grid unit, the pier's corner.
var unit := 1.0
var k := 16.0
var pier := Vector2.ZERO
var reduced_motion := false:
	set(value):
		if value == reduced_motion: return
		reduced_motion = value; _redraw_all()
var time := 0.0
## The grid snapshot's plots by key, and the pipes as [from, to] plot keys.
var plots := {}
## The pipes (#93): {from, outlet, to, inlet}; _cache_routes adds each one's route
## (`path`, its length `long`, and `round`, the path with rounded corners).
var pipes: Array = []
var selected := "":
	set(value):
		if value == selected: return
		selected = value; _redraw_pipes()
## The outlet whose target is being chosen, {from, outlet}, or {}: everything but the
## rooms it can reach goes dark.
var linking: Dictionary = {}:
	set(value):
		if value == linking: return
		linking = value; _redraw_pipes(); _redraw("plots"); _dim_shore()
## Link mode's word on each room: key -> {text, tone: "can" | "short" | "" | "now", cash}.
var tags: Dictionary = {}:
	set(value):
		if value == tags: return
		tags = value; _redraw("over"); _redraw("plots")
## The plates in the pipes and the pipes' clock now (Pipes' `riding` and `clock`).
var riding: Array = []
var clock := 0.0
## The pipe just laid, {from, outlet, at}: it draws itself in.
var _laying := {}
## Plates a full room lost, hopping out of the pipe's end: {at, from, side}.
var _falls: Array = []
## The Workshop: "locked" (lights off, the submarine submerged), "opening" (the unlock
## playing) or "open" (lit, working, the submarine afloat). Set by the screen.
var workshop := "locked":
	set(value):
		if value == workshop: return
		# Straight to open (a reload, reduced motion): the lights are already on.
		_phase_at = time if value == "opening" else time - 10.0
		workshop = value; _redraw("shore"); _redraw("glow")
var _phase_at := -10.0
## Guest rooms a pipe may go into while choosing one (lit on the ground).
var targets: Array = []:
	set(value):
		if value == targets: return
		targets = value; _redraw("marks")
## Kitchens with a rush on (#96): they glow from behind and embers rise off them.
var hot: Array = []:
	set(value):
		if value == hot: return
		hot = value; _redraw("marks"); _redraw("riders")
## Plot key -> the time its piece last changed (a build pops in).
var _changed := {}
var _pieces := {}
var _glow: GradientTexture2D
var _shoal: GradientTexture2D
static var _fx_texture: Texture2D
static var _fx := {}
var _layers := {}
var _c: CanvasItem   # the layer being drawn
var _laid := []      # the layout the still layers were drawn for
## Per layout: the wave crests [x, y, width, index], the glints [at, radius, phase] and the
## foam line along the pier front.
var _waves := []
var _glints := []
var _foam := PackedVector2Array()
var _light: GradientTexture2D
var _arc: GradientTexture2D
var _heat: GradientTexture2D

static func kit() -> Dictionary:
	if _kit.is_empty(): _kit = JSON.parse_string(FileAccess.get_file_as_string(DIR + "kit.json"))
	return _kit

## Where the shore pieces stand and the work loop's points (assets/grid/shore.json).
static func shore() -> Dictionary:
	if _shore.is_empty(): _shore = JSON.parse_string(FileAccess.get_file_as_string(DIR + "shore.json"))
	return _shore

static func texture(name: String) -> Texture2D:
	if not _textures.has(name): _textures[name] = load(DIR + name + ".png")
	return _textures[name]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_glow = _radial(Color("ffe08a88"), Color("ffe08a00"), 0.7)
	_shoal = _radial(Color(0.37, 0.82, 0.88, 0.45), Color(0.37, 0.82, 0.88, 0.0), 1.0)
	_light = _gradient([[0.0, Color("fff2b8")], [0.28, Color("ffd77a99")], [0.7, Color("ffd77a00")]])
	_arc = _gradient([[0.0, Color.WHITE], [0.4, Color("9fe8ff88")], [0.7, Color("9fe8ff00")]])
	_heat = _gradient([[0.0, Color("ff9a2ee6")], [0.495, Color("ff9a2ee6")], [0.735, Color("ff6a1a88")], [0.99, Color("ff6a1a00")]])
	if _fx.is_empty():
		_fx = JSON.parse_string(FileAccess.get_file_as_string(DIR + "sea-fx.json"))
		_fx_texture = load(DIR + "sea-fx.png")
	for name in ["back", "sea", "ground", "marks", "plots", "shore", "glow", "over", "riders"]:
		var layer := Control.new()
		# The bulbs, lanterns and sparks add light (the preview's mix-blend-mode: screen).
		if name == "glow":
			var additive := CanvasItemMaterial.new(); additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			layer.material = additive
		layer.name = name.capitalize()
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.draw.connect(_paint.bind(layer, name))
		add_child(layer)
		_layers[name] = layer

func _redraw(layer: String) -> void:
	if _layers.has(layer): _layers[layer].queue_redraw()

func _redraw_all() -> void:
	for layer in _layers.values(): layer.queue_redraw()

static func _radial(inner: Color, outer: Color, reach: float) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, inner); gradient.set_color(1, outer)
	gradient.set_offset(1, reach)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient; texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5); texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64; texture.height = 64
	return texture

## A radial gradient through [offset, colour] stops, centre to edge.
static func _gradient(stops: Array) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(stops.map(func(stop): return stop[0]))
	gradient.colors = PackedColorArray(stops.map(func(stop): return stop[1]))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient; texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5); texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64; texture.height = 64
	return texture

func _redraw_pipes() -> void:
	for layer in ["ground", "marks", "over", "riders"]: _redraw(layer)

func _dim_shore() -> void:
	var tint := Color.WHITE if linking.is_empty() else Color(0.45, 0.45, 0.45)
	for layer in ["shore", "glow"]: _layers[layer].modulate = tint

## The plots changed: note which pieces changed, so they pop in.
func set_plots(by_key: Dictionary, links: Array) -> void:
	for key in by_key:
		var piece := piece_for(by_key[key])
		if _pieces.has(key) and _pieces[key] != piece: _changed[key] = time
		_pieces[key] = piece
	plots = by_key
	if links != pipes.map(func(p): return {"from": p.from, "outlet": p.outlet, "to": p.to, "inlet": p.inlet}):
		pipes = links
		_cache_routes()
		_redraw_pipes()
	_redraw("marks"); _redraw("plots")

## The plates in the pipes now; the screen calls this every frame.
func ride(plates: Array, now: float) -> void:
	var moved := now != clock and not (plates.is_empty() and riding.is_empty())
	riding = plates; clock = now
	if moved: _redraw("marks"); _redraw("riders")

## Lay a new pipe in from its outlet.
func lay(from: String, outlet: int) -> void:
	if reduced_motion: return
	_laying = {"from": from, "outlet": outlet, "at": Time.get_ticks_msec()}

## A plate the room at the end of a pipe had no space for.
func fall(from: String, outlet: int) -> void:
	var pipe := pipe_of(from, outlet)
	if pipe.is_empty(): return
	_falls.append({"at": Time.get_ticks_msec(), "from": Vector2(pipe.path[-1].x, centre(pipe.to).y + 1.1 * k), "side": -1.0 if _falls.size() % 2 else 1.0})
	if _falls.size() > 12: _falls.pop_front()

func pipe_of(from: String, outlet: int) -> Dictionary:
	for pipe in pipes:
		if pipe.from == from and int(pipe.outlet) == outlet: return pipe
	return {}

func _process(delta: float) -> void:
	if not visible: return
	if [size, unit, k, pier] != _laid:
		_laid = [size, unit, k, pier]
		_cache_layout()
		_redraw_all()
	if not _falls.is_empty():
		_falls = _falls.filter(func(f): return Time.get_ticks_msec() - int(f.at) < FALL_MS)
		_redraw("riders")
	if not _laying.is_empty():
		if Time.get_ticks_msec() - int(_laying.at) >= LAY_MS: _laying = {}
		_redraw("ground"); _redraw("over")
	if reduced_motion: return
	time += delta
	_redraw("sea")
	if not targets.is_empty() or selected != "" or not hot.is_empty(): _redraw("marks")
	if not hot.is_empty(): _redraw("riders")
	if not _changed.is_empty(): _redraw("plots")
	_redraw("shore")
	if workshop != "locked": _redraw("glow")

# ---------------------------------------------------------------- geometry

func plot_left(c: int) -> float: return pier.x + (STREET + c * (PLOT + STREET)) * k
func plot_top(r: int) -> float: return pier.y + (STREET + r * (PLOT + STREET)) * k
func centre(key: String) -> Vector2:
	var c := key.split(",")
	return Vector2(plot_left(int(c[0])) + 1.5 * k, plot_top(int(c[1])) + 1.5 * k)
func pier_size() -> Vector2: return Vector2(UNITS_W, UNITS_H) * k
func sea_top() -> float: return pier.y + UNITS_H * k

## A shore piece's root (canvas px): from the pier's left edge, below the pier front.
func shore_root(key: String) -> Vector2:
	var place: Dictionary = shore().place[key]
	return Vector2(pier.x + float(place.x) * k, sea_top() + float(place.y) * k)

## A shore piece's tap area (canvas px).
func shore_box(key: String) -> Rect2:
	var box: Array = shore().place[key].box
	return Rect2(shore_root(key) + Vector2(box[0], box[1]) * k, Vector2(box[2], box[3]) * k)

static func piece_for(p: Dictionary) -> String:
	match str(p.get("state", "locked")):
		"trash": return "lot-trash-%d" % clampi(p.get("pieces", []).size(), 1, 5)
		"empty": return "empty"
		"room": return str(p.kind)
	return "lot-locked"

## The building's height (grid units) for its tap target.
static func height_of(p: Dictionary) -> float:
	return float(HEIGHT.get(str(p.kind) if p.get("state") == "room" else str(p.get("state")), 1.0))

## The roof's top above a room's centre (canvas px), where its bubbles' tails land.
func roof(key: String) -> float:
	var p: Dictionary = plots.get(key, {})
	return centre(key).y - float(ROOF.get(str(p.get("kind", "")), 2.0)) * k

## Every inlet and outlet has its own place along a plot's edge: inlets left, outlets right.
func port_x(key: String, inlet: bool, index: int) -> float:
	var shape: Dictionary = plots[key].shape
	var count := int(shape["in"]) + int(shape.out)
	var at := index if inlet else int(shape["in"]) + index
	return centre(key).x + (-1.1 + 2.2 * at / (count - 1) if count > 1 else 0.0) * k

## Pipes that share a street run in lanes, so no two lie on top of each other.
const LANES := [0.0, -0.3, 0.3]

func _cache_routes() -> void:
	var taken := []
	for pipe in pipes:
		pipe.path = _route(pipe, taken)
		pipe.long = 0.0
		for i in range(1, pipe.path.size()): pipe.long += pipe.path[i].distance_to(pipe.path[i - 1])
		pipe.round = _rounded(pipe.path, 0.3 * k)

## A pipe's route along the streets (the preview's routePipe).
func _route(pipe: Dictionary, taken: Array) -> PackedVector2Array:
	var from: PackedStringArray = str(pipe.from).split(","); var to: PackedStringArray = str(pipe.to).split(",")
	var sc := int(from[0]); var sr := int(from[1]); var tc := int(to[0]); var tr := int(to[1])
	var sx := port_x(pipe.from, false, int(pipe.outlet))
	var tx := port_x(pipe.to, true, int(pipe.inlet))
	var street_y := func(j: int) -> float: return pier.y + (j * (PLOT + STREET) + STREET / 2.0) * k
	var top := func(r: int) -> float: return plot_top(r) + 0.5 * k
	var bottom := func(r: int) -> float: return plot_top(r) + (PLOT - 0.3) * k
	# The first lane of a street that no other pipe uses over this stretch.
	var lane := func(street: String, a: float, b: float) -> float:
		var low := minf(a, b) - 0.5 * k
		var high := maxf(a, b) + 0.5 * k
		var pick := 0
		for n in LANES.size():
			if not taken.any(func(t): return t[0] == street and t[1] == n and t[2] < high and t[3] > low): pick = n; break
		taken.append([street, pick, minf(a, b), maxf(a, b)])
		return LANES[pick] * k
	if sr == tr:
		var y: float = street_y.call(sr + 1) + lane.call("h%d" % (sr + 1), sx, tx)
		return PackedVector2Array([Vector2(sx, bottom.call(sr)), Vector2(sx, y), Vector2(tx, y), Vector2(tx, bottom.call(tr))])
	var down := tr > sr
	var j1 := sr + 1 if down else sr
	var j2 := tr if down else tr + 1
	var sy: float = bottom.call(sr) if down else top.call(sr)
	var ty: float = top.call(tr) if down else bottom.call(tr)
	if j1 == j2:
		var y: float = street_y.call(j1) + lane.call("h%d" % j1, sx, tx)
		return PackedVector2Array([Vector2(sx, sy), Vector2(sx, y), Vector2(tx, y), Vector2(tx, ty)])
	var i := tc if tc > sc else tc + 1
	var x: float = pier.x + (i * (PLOT + STREET) + STREET / 2.0) * k + lane.call("v%d" % i, street_y.call(j1), street_y.call(j2))
	var y1: float = street_y.call(j1) + lane.call("h%d" % j1, sx, x)
	var y2: float = street_y.call(j2) + lane.call("h%d" % j2, x, tx)
	return PackedVector2Array([Vector2(sx, sy), Vector2(sx, y1), Vector2(x, y1), Vector2(x, y2), Vector2(tx, y2), Vector2(tx, ty)])

static func _rounded(path: PackedVector2Array, radius: float) -> PackedVector2Array:
	var result := PackedVector2Array([path[0]])
	for i in range(1, path.size() - 1):
		var p := path[i]
		var before := p.move_toward(path[i - 1], minf(radius, p.distance_to(path[i - 1]) * 0.5))
		var after := p.move_toward(path[i + 1], minf(radius, p.distance_to(path[i + 1]) * 0.5))
		if before.is_equal_approx(p) or after.is_equal_approx(p): continue
		for step in 7: result.append(before.lerp(p, step / 6.0).lerp(p.lerp(after, step / 6.0), step / 6.0))
	result.append(path[path.size() - 1])
	return result

# ---------------------------------------------------------------- drawing

## A kit piece with its root at `at`, `scale` times the plot scale.
func sprite(name: String, at: Vector2, scale := 1.0, tint := Color.WHITE, flip := Vector2.ONE) -> void:
	var piece: Dictionary = kit().pieces[name]
	var s := k / float(kit().pxPerUnit) * scale
	var frame := Vector2(piece.frameSize[0], piece.frameSize[1]) * s
	var root := Vector2(piece.root[0], piece.root[1]) * s
	if flip != Vector2.ONE:
		_c.draw_set_transform(at, 0.0, flip)
		_c.draw_texture_rect(texture(name), Rect2(-root, frame), false, tint)
		_c.draw_set_transform(Vector2.ZERO)
		return
	_c.draw_texture_rect(texture(name), Rect2(at - root, frame), false, tint)

## A baked sea shape (sea-fx.png) with its origin at `at`, `sx` x `sy` screen px per kit px.
func stamp(name: String, at: Vector2, sx: float, sy: float, tint: Color) -> void:
	var r: Array = _fx.regions[name]
	var scale := Vector2(sx, sy) / float(_fx.scale)
	_c.draw_texture_rect_region(_fx_texture, Rect2(at - Vector2(r[4], r[5]) * scale, Vector2(r[2], r[3]) * scale), Rect2(r[0], r[1], r[2], r[3]), tint)

## An ellipse outline from the baked rings: the pile rings, the floaters' ripples, the islet's.
const RINGS := {"ring-pile": Vector2(7.5, 2.88), "ring-mid": Vector2(10.0, 3.8), "ring-wide": Vector2(25.0, 9.5)}
func ring(name: String, at: Vector2, radii: Vector2, tint: Color) -> void:
	var base: Vector2 = RINGS[name]
	stamp(name, at, radii.x / base.x, radii.y / base.y, tint)

## A filled ellipse (a shadow on the water).
func blot(at: Vector2, radii: Vector2, tint: Color) -> void:
	stamp("dot", at, radii.x / 8.0, radii.y / 8.0, tint)

func _paint(layer: CanvasItem, name: String) -> void:
	_c = layer
	if [size, unit, k, pier] != _laid:
		_laid = [size, unit, k, pier]
		_cache_layout()
		_redraw_all()
	match name:
		"over": _draw_over()
		"riders": _draw_riders()
		"back": _draw_sky(); _draw_still_sea()
		"sea": _draw_sea()
		"ground": _draw_pier(); _draw_ground_pipes()
		"marks": _draw_marks()
		"plots": _draw_plots()
		"shore": _draw_shore()
		"glow": _draw_work()

func _draw_sky() -> void:
	var colors := PackedColorArray([Color("24476b"), Color("24476b"), Color("2f8fd0"), Color("2f8fd0")])
	_c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, pier.y), Vector2(0, pier.y)]), colors)
	# Water beside the pier, from the far shore's blue down into the sea's shallows, so no
	# backdrop shows through the margins on either side of the deck.
	_band(pier.y, sea_top(), Color("2f8fd0"), Color("45b8dc"))

func _band(top: float, bottom: float, a: Color, b: Color) -> void:
	_c.draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top), Vector2(size.x, bottom), Vector2(0, bottom)]), PackedColorArray([a, a, b, b]))

## A stable pseudo-random number in 0..1 (the preview's rnd).
static func rnd(i: int, n: int) -> float:
	var v := sin(i * 12.9898 + n * 78.233) * 43758.5453
	return v - floorf(v)

func _cycle(period: float, delay := 0.0) -> float:
	return fposmod((time - delay) / period, 1.0)

func _swing(period: float, delay := 0.0) -> float:
	# CSS `alternate` with ease-in-out: 0 -> 1 -> 0 over two periods.
	var t := fposmod((time - delay) / period, 2.0)
	t = t if t < 1.0 else 2.0 - t
	return 0.5 - 0.5 * cos(t * PI)

func _sea_top() -> float: return sea_top() - 4.0 * unit
func _sea_at(fx: float, fy: float) -> Vector2:
	var top := _sea_top()
	return Vector2(size.x * fx, top + (size.y - top) * fy)

## What depends only on the layout: where the crests, glints and foam sit.
func _cache_layout() -> void:
	_cache_routes()
	var top := _sea_top()
	var h := size.y - top
	var w := size.x
	_waves.clear(); _glints.clear(); _foam = PackedVector2Array()
	if h <= 0.0: return
	for i in 26:
		_waves.append([rnd(i, 1) * (w - 50.0 * unit) + 10.0 * unit, top + 22.0 * unit + rnd(i, 2) * (h - 40.0 * unit), (10.0 + rnd(i, 3) * 10.0) * unit, i])
	for i in 16:
		_glints.append([Vector2(rnd(i, 5) * w, top + 10.0 * unit + rnd(i, 6) * h * 0.9), (1.2 + rnd(i, 7) * 1.4) * unit, -rnd(i, 4) * 2.6])
	var step := pier_size().x / 22.0
	for i in 22:
		for j in 5:
			var t := j / 4.0
			_foam.append(Vector2(pier.x + (i + t) * step, top + k * 0.62 + sin(t * PI) * (3.0 if i % 2 else -3.0) * unit))

## The sea's gradient, its shoals and the pier's shadow: they move only with the layout.
func _draw_still_sea() -> void:
	var top := _sea_top()
	var h := size.y - top
	if h <= 0.0: return
	for i in range(SEA.size() - 1):
		_band(top + h * SEA[i][0], top + h * SEA[i + 1][0], Color(SEA[i][1]), Color(SEA[i + 1][1]))
	var w := size.x
	# Shoals near the pier and the islet.
	_c.draw_texture_rect(_shoal, Rect2(w * 0.3 - w * 0.5, top + h * 0.16 - h * 0.14, w, h * 0.28), false)
	_c.draw_texture_rect(_shoal, Rect2(w * 0.2 - w * 0.2, top + h * 0.72 - h * 0.09, w * 0.4, h * 0.18), false)
	# The pier's shadow on the water.
	var shadow := Color(0.024, 0.165, 0.29, 0.55)
	_c.draw_polygon(PackedVector2Array([Vector2(pier.x, top), Vector2(pier.x + pier_size().x, top), Vector2(pier.x + pier_size().x, top + k * 1.3), Vector2(pier.x, top + k * 1.3)]),
		PackedColorArray([shadow, shadow, Color(shadow, 0.0), Color(shadow, 0.0)]))

## Everything on the sea that moves.
func _draw_sea() -> void:
	var top := _sea_top()
	var h := size.y - top
	if h <= 0.0: return
	var w := size.x
	# Caustics in the shallows, drifting right and fading with depth.
	var drift := _cycle(9.0) * 64.0 * unit
	for row in range(int(h * 0.5 / (40.0 * unit)) + 1):
		var y := top + row * 40.0 * unit
		var fade := 0.22 * (1.0 - clampf((y - top) / (h * 0.5), 0.0, 1.0))
		if fade <= 0.01: continue
		var x := -64.0 * unit + drift
		while x < w:
			stamp("squiggle", Vector2(x, y), unit, unit, Color(0.85, 0.98, 1.0, fade))
			x += 64.0 * unit
	# Fish: a school, two loners, another school and one big slow shape.
	_school(top + h * 0.3, 7, 18.0, -4.0, 1)
	_school(top + h * 0.58, 1, 13.0, -9.0, 1)
	_school(top + h * 0.86, 1, 16.0, -2.0, -1)
	_school(top + h * 0.48, 5, 22.0, -14.0, -1)
	var big_x := -60.0 * unit + _cycle(34.0, -20.0) * (w + 120.0 * unit)
	_fish(Vector2(big_x, top + h * 0.7), 2.2, Color(0.04, 0.25, 0.45, 0.18), 1)
	# Wave crests and glints.
	for wave in _waves:
		var ww: float = wave[2]
		var shift := (_swing(4.0, -wave[3] * 0.37) * 12.0 - 6.0) * unit
		var at := Vector2(wave[0] + shift, wave[1])
		stamp("wave2", at, ww / 15.0, ww / 15.0, Color(0.75, 0.9, 1.0, 0.55))
		if wave[3] % 3 == 0: stamp("wave1", at + Vector2(6.0, 6.0) * unit, ww * 0.066, ww * 0.066, Color(0.75, 0.9, 1.0, 0.35))
	for glint in _glints:
		var r: float = glint[1] / 8.0
		stamp("dot", glint[0], r, r, Color(1.0, 0.96, 0.78, 0.1 + 0.8 * (0.5 - 0.5 * cos(_cycle(2.6, glint[2]) * TAU))))
	# Foam along the pier front and rings round every pile.
	_c.draw_set_transform(Vector2(0, (_swing(2.4) * 2.5 - 1.0) * unit))
	_c.draw_polyline(_foam, Color(0.91, 0.98, 1.0, 0.55 + 0.3 * _swing(2.4)), 2.2 * unit, true)
	_c.draw_set_transform(Vector2.ZERO)
	for i in range(0, int(UNITS_W) + 1, 3):
		var x := pier.x + minf(i, UNITS_W - 0.3) * k + (0.3 * k if i == 0 else 0.0)
		var pulse := 0.5 - 0.5 * cos(_cycle(2.8, -i * 0.2) * TAU)
		ring("ring-pile", Vector2(x, top + k * 0.55), Vector2(k * 0.42, k * 0.16) * (0.92 + 0.14 * pulse), Color(0.91, 0.98, 1.0, 0.35 + 0.4 * pulse))
	# Floating things, with ripples under them. No rowboat (#97, user): beside the submarine
	# it read as something to tap.
	var islet := _sea_at(0.17, 0.7)
	var buoy := _sea_at(0.8, 0.52)
	var crate := _sea_at(0.58, 0.82)
	crate.x += (_swing(40.0) * 60.0 - 30.0) * unit
	for pair in [[buoy, k * 0.6, "ring-mid"], [crate, k * 0.55, "ring-mid"]]:
		for n in 2:
			var t := _cycle(2.4, -n * 1.2)
			ring(pair[2], pair[0], Vector2(pair[1], pair[1] * 0.38) * lerpf(0.45, 1.25, t), Color(0.85, 0.96, 1.0, 0.8 * (1.0 - t)))
	for n in 2:
		var pulse := 0.5 - 0.5 * cos(_cycle(2.8, -n * 1.3) * TAU)
		ring("ring-wide", islet, Vector2(k * (1.6 + n * 0.25), k * (0.7 + n * 0.12)) * (0.92 + 0.14 * pulse), Color(0.91, 0.98, 1.0, 0.35 + 0.4 * pulse))
	# Kelp under the surface, tinted by the water.
	for kelp in [[0.06, 0.44, 1.0], [0.9, 0.3, 0.8], [0.42, 0.95, 1.1], [0.95, 0.9, 0.9]]:
		sprite("kelp", _sea_at(kelp[0], kelp[1]), kelp[2], Color(0.62, 0.78, 0.85, 0.45))
	sprite("islet", islet + Vector2(0, k * 0.1), 1.5)
	sprite("buoy", buoy + _bob(4.4, -0.6))
	sprite("crate-float", crate + _bob(3.6, -1.1))
	# The gull flies over the sea, its shadow on the water below it.
	var gull_x := -60.0 * unit + _cycle(19.0) * (w + 120.0 * unit)
	blot(Vector2(gull_x, top + h * 0.42), Vector2(k * 0.55, k * 0.14), Color(0.024, 0.165, 0.29, 0.22))
	var flap := 1.0 - 0.45 * _swing(0.5)
	sprite("gull", Vector2(gull_x, top + h * 0.2), 0.9, Color.WHITE, Vector2(1.0, flap))

func _bob(period: float, delay: float) -> Vector2:
	return Vector2(0, (_swing(period, delay) * 3.5 - 1.5) * unit)

func _ellipse(at: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 33: points.append(at + Vector2(cos(i / 32.0 * TAU) * radii.x, sin(i / 32.0 * TAU) * radii.y))
	if width <= 0.0: _c.draw_colored_polygon(points, color)
	else: _c.draw_polyline(points, color, width, true)

func _fish(at: Vector2, scale: float, color: Color, dir: int) -> void:
	stamp("fish-r" if dir > 0 else "fish-l", at, unit * scale, unit * scale, color)

func _school(y: float, count: int, period: float, delay: float, dir: int) -> void:
	var t := _cycle(period, delay)
	if dir < 0: t = 1.0 - t
	var x0 := -60.0 * unit + t * (size.x + 120.0 * unit)
	for i in count:
		var fx := x0 + ((i % 3) * 13.0 + rnd(i, 0) * 6.0) * unit
		var fy := y + (floorf(i / 3.0) * 8.0 + (i % 2) * 4.0) * unit
		_fish(Vector2(fx, fy), 1.0, Color(0.04, 0.25, 0.45, 0.32), -dir)

func _draw_pier() -> void:
	var size_px := pier_size()
	# The deck tiles at one grid unit.
	_c.draw_rect(Rect2(pier, size_px), Color("6f4423"))
	var s := k / 128.0
	_c.draw_set_transform(pier, 0.0, Vector2.ONE * s)
	_c.draw_texture_rect(texture("deck"), Rect2(Vector2.ZERO, size_px / s), true)
	_c.draw_set_transform(Vector2.ZERO)
	# The fascia along the front.
	var front := sea_top()
	_c.draw_polygon(PackedVector2Array([Vector2(pier.x, front), Vector2(pier.x + size_px.x, front), Vector2(pier.x + size_px.x, front + k * 0.32), Vector2(pier.x, front + k * 0.32)]),
		PackedColorArray([Color("8a5529"), Color("8a5529"), Color("5d3518"), Color("5d3518")]))
	for i in range(0, int(UNITS_W) + 1, 3):
		sprite("pile", Vector2(pier.x + minf(i, UNITS_W - 0.3) * k + (0.3 * k if i == 0 else 0.0), front + 0.15 * k))
	# The rope rail along the back, between its posts.
	var rail := pier.y + 0.25 * k
	_c.draw_line(Vector2(pier.x + 0.3 * k, rail - 0.5 * k + 1.0 * unit), Vector2(pier.x + size_px.x - 0.3 * k, rail - 0.5 * k + 1.0 * unit), Color(0, 0, 0, 0.2), 2.0 * unit)
	_c.draw_line(Vector2(pier.x + 0.3 * k, rail - 0.5 * k), Vector2(pier.x + size_px.x - 0.3 * k, rail - 0.5 * k), Color("e3cfa0"), 2.0 * unit)
	for i in range(0, int(UNITS_W) + 1, 3):
		sprite("rail-post", Vector2(pier.x + clampf(i, 0.3, UNITS_W - 0.3) * k, rail))

const PIPE := 0.4
const DARK := Color("0b1a2699")
const LAY_MS := 700.0
const FALL_MS := 900.0
## A pipe's edge and glass: at rest, leaving the selected room (green) and coming into it
## (blue), the ports' colours.
const GLASS := {"": [Color("2c6f8fbf"), Color("b8f0ff")], "goes": [Color("2f9a50"), Color("a9f5bd")], "comes": [Color("2f74c4"), Color("b3dbff")]}

## "goes" or "comes" for a pipe of the selected room; while choosing, only the chosen
## outlet's pipe counts. Those draw over the roofs.
func _side_of(pipe: Dictionary) -> String:
	if not linking.is_empty(): return "goes" if pipe.from == linking.from and int(pipe.outlet) == int(linking.outlet) else ""
	if selected == "": return ""
	return "goes" if pipe.from == selected else ("comes" if pipe.to == selected else "")

## The pipes on the streets, under a dark veil while choosing: still until they change.
func _draw_ground_pipes() -> void:
	if not linking.is_empty(): _c.draw_rect(Rect2(Vector2.ZERO, size), DARK)
	for pipe in pipes:
		if _side_of(pipe) == "": _draw_pipe(pipe, "", 1.0 if linking.is_empty() else 0.35)

func _draw_pipe(pipe: Dictionary, side: String, alpha: float) -> void:
	var path: PackedVector2Array = pipe.round
	if _laying.get("from") == pipe.from and _laying.get("outlet") == pipe.outlet:
		path = _part(path, pipe.long * _ease_out((Time.get_ticks_msec() - int(_laying.at)) / LAY_MS))
		if path.size() < 2: return
	var w := k * PIPE
	_c.draw_polyline(path, Color(GLASS[side][0], GLASS[side][0].a * alpha), w + 4.0 * unit, true)
	_c.draw_polyline(path, Color(GLASS[side][1], alpha), w, true)
	var shine := PackedVector2Array()
	for point in path: shine.append(point - Vector2.ONE * w * 0.2)
	_c.draw_polyline(shine, Color(1, 1, 1, 0.75 * alpha), 1.2 * unit, true)

## The first `reach` px of a path.
static func _part(path: PackedVector2Array, reach: float) -> PackedVector2Array:
	var result := PackedVector2Array([path[0]])
	for i in range(1, path.size()):
		var leg := path[i].distance_to(path[i - 1])
		if leg >= reach:
			if reach > 0.01: result.append(path[i - 1].move_toward(path[i], reach))
			break
		result.append(path[i]); reach -= leg
	return result

## What is lit on the ground: the plates riding the pipes and the selection and target rings.
func _draw_marks() -> void:
	for key in hot:
		var r := 2.7 * k
		_c.draw_texture_rect(_heat, Rect2(centre(key) - Vector2(r, r + 0.6 * k), Vector2(r, r) * 2.0), false, Color(1, 1, 1, (0.75 + 0.25 * _swing(0.5)) * _hot_shade(key)))
	_draw_plates(false)
	for key in targets: _ring(_box(str(key)), Color("6fe08c"), 0.6 + 0.4 * _swing(0.65), 1.0 / 3.0)
	if selected != "": _ring(shore_box(selected) if selected in SHORE else _box(selected), Color("fff1d3"), 0.5 + 0.5 * _swing(1.3))

## Every dish rides under the same silver cover: a pipe never says which (user, 2026-12-26).
func _draw_plates(over: bool) -> void:
	if riding.is_empty(): return
	var dish := UiKit.art("bubbles/covered-dish")
	var side := 0.86 * k
	var by := {}
	for pipe in pipes:
		if (_side_of(pipe) != "") == over: by["%s:%d" % [pipe.from, pipe.outlet]] = pipe
	var tint := Color(1, 1, 1, 1.0 if over or linking.is_empty() else 0.35)
	for plate in riding:
		var pipe: Dictionary = by.get("%s:%d" % [plate.from, plate.outlet], {})
		if pipe.is_empty(): continue
		var part := (clock - float(plate.left)) / maxf(0.001, float(plate.due) - float(plate.left))
		var at := _along(pipe.path, float(pipe.long) * clampf(part, 0.0, 1.0))
		_c.draw_texture_rect(dish, Rect2(at - Vector2(0.5, 0.62) * side, Vector2.ONE * side), false, tint)

## Over the roofs: the selected room's pipes, and link mode's word on each room.
func _draw_over() -> void:
	for pipe in pipes:
		var side := _side_of(pipe)
		if side != "": _draw_pipe(pipe, side, 0.92)
	for key in tags: _draw_tag(centre(key) + Vector2(0, 0.95 * k), tags[key])

const TAG := {"": [Color("efe0c2"), Color("d8c19a"), Color("6b5a45"), Color("7a5a38")], "can": [Color("e2f9e2"), Color("6fe08c"), Color("1d5c2c"), Color("2f9a50")],
	"short": [Color("fbd9cf"), Color("e08a76"), Color("b84432"), Color("a04a38")], "now": [Color("fff1d3"), Color("fff1d3"), Color("633b21"), Color("7a5a38")]}

func _draw_tag(at: Vector2, tag: Dictionary) -> void:
	var colors: Array = TAG[tag.tone]
	var cash := UiKit.art("currency/cash")
	var icon := 15.0 * cash.get_width() / cash.get_height() + 3.0 if tag.cash else 0.0
	var words := UiKit.text_width(tag.text, 14.0 * unit) / unit
	var box := Rect2(at - Vector2((icon + words + 20.0) * 0.5, 13.0) * unit, Vector2(icon + words + 20.0, 26.0) * unit)
	var style := StyleBoxFlat.new()
	style.bg_color = colors[0]; style.border_color = colors[1]; style.anti_aliasing = true
	style.set_border_width_all(maxi(1, roundi(2.0 * unit))); style.set_corner_radius_all(roundi(13.0 * unit))
	style.shadow_color = colors[3]; style.shadow_size = 1; style.shadow_offset = Vector2(0, 2.0 * unit)
	_c.draw_style_box(style, box)
	var x := box.position.x + 10.0 * unit
	if tag.cash:
		_c.draw_texture_rect(cash, Rect2(x, at.y - 7.5 * unit, (icon - 3.0) * unit, 15.0 * unit), false)
		x += icon * unit
	UiKit.draw_text(_c, tag.text, x, at.y, 14.0, unit, colors[2])

## A rushing kitchen's glow, held back while it is out of reach of link mode.
func _hot_shade(key: String) -> float: return 1.0 if _lit(key) else 0.3

## Embers off a rushing kitchen: [x in units, delay in seconds].
const EMBERS := [[-1.6, 0.0], [-1.0, 0.7], [-0.3, 0.3], [0.4, 0.95], [1.0, 0.5], [1.6, 0.15]]
func _draw_embers() -> void:
	if reduced_motion: return
	for key in hot:
		var at := centre(key) - Vector2(0, 0.6 * k)
		for ember in EMBERS:
			var f := fposmod((time + float(ember[1])) / 1.2, 1.0)
			var shade := (f / 0.2 if f < 0.2 else 1.0 - (f - 0.2) / 0.8) * _hot_shade(key)
			var p := at + Vector2(float(ember[0]) * k + 3.0 * unit * f, -lerpf(1.0, 3.6, f) * k)
			_c.draw_circle(p, 5.0 * unit, Color(1.0, 0.48, 0.12, 0.35 * shade))
			_c.draw_circle(p, 2.5 * unit, Color(1.0, 0.753, 0.29, shade))

## The plates in the pipes over the roofs, and those a full room lost: each hops out of
## the pipe's end, tips over and is gone.
func _draw_riders() -> void:
	_draw_embers()
	_draw_plates(true)
	var dish := UiKit.art("bubbles/covered-dish")
	for f in _falls:
		var q := clampf((Time.get_ticks_msec() - int(f.at)) / FALL_MS, 0.0, 1.0)
		var side := 1.5 * k
		var at: Vector2 = f.from + Vector2(f.side * q * 1.5, q * 1.1 - sin(minf(1.0, q * 1.25) * PI) * 1.7) * k
		_c.draw_set_transform(at, 0.0 if reduced_motion else f.side * q * 2.6)
		_c.draw_texture_rect(dish, Rect2(-Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(1, 1, 1, 1.0 if q < 0.7 else 1.0 - (q - 0.7) / 0.3))
	_c.draw_set_transform(Vector2.ZERO)

func _box(key: String) -> Rect2:
	var c := key.split(",")
	return Rect2(plot_left(int(c[0])), plot_top(int(c[1])), PLOT * k, PLOT * k)

static func _along(path: PackedVector2Array, distance: float) -> Vector2:
	for j in range(1, path.size()):
		var leg := path[j].distance_to(path[j - 1])
		if distance <= leg: return path[j - 1].lerp(path[j], distance / maxf(leg, 0.001))
		distance -= leg
	return path[path.size() - 1]

func _draw_plots() -> void:
	var props := Color.WHITE if linking.is_empty() else Color(0.5, 0.5, 0.5)
	for r in ROWS:
		for c in COLS:
			var key := "%d,%d" % [c, r]
			var piece := str(_pieces.get(key, "lot-locked"))
			var scale := 1.0
			var alpha := 1.0
			if _changed.has(key):
				var t := (time - float(_changed[key])) / 0.45
				if t >= 1.0 or reduced_motion: _changed.erase(key)
				else:
					scale = lerpf(0.6, 1.0, _back_out(t)); alpha = lerpf(0.2, 1.0, minf(t * 2.0, 1.0))
			sprite(piece, centre(key) + Vector2(0, (1.0 - scale) * 0.6 * k), scale, Color(1, 1, 1, alpha) if _lit(key) else Color(0.42, 0.42, 0.42, alpha))
		for i in [0, 2, 3, 5]:
			if (i + r) % 2 == 0 or i == 0 or i == 5: _lamp(i, r + 1, props)
	sprite("life-ring", Vector2(pier.x + 7.5 * k, sea_top() - 0.1 * k), 1.0, props)
	sprite("life-ring", Vector2(pier.x + 19.5 * k, sea_top() - 0.1 * k), 1.0, props)

## While choosing where a pipe goes, only its own room and the rooms it can or does reach stay lit.
func _lit(key: String) -> bool:
	return linking.is_empty() or key == linking.from or tags.get(key, {}).get("tone", "") in ["can", "now"]

static func _back_out(t: float) -> float:
	var c1 := 1.70158
	return 1.0 + (c1 + 1.0) * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)

func _lamp(i: int, j: int, tint := Color.WHITE) -> void:
	var at := pier + Vector2((i * (PLOT + STREET) + 0.5) * k, (j * (PLOT + STREET) + 0.5) * k)
	_c.draw_texture_rect(_glow, Rect2(at.x - k, at.y - 2.1 * k, 2.0 * k, 2.0 * k), false, Color.WHITE if tint == Color.WHITE else Color(1, 1, 1, 0.3))
	sprite("lamp", at, 1.0, tint)

## The selection ring on the ground: a cream outline with a soft glow (the preview's .select-ring).
func _ring(box: Rect2, color: Color, glow: float, fill := 0.0) -> void:
	var grown := box.grow(3.0 * unit)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, fill)
	style.set_corner_radius_all(int(9.0 * unit))
	style.set_border_width_all(int(maxf(1.0, 3.0 * unit)))
	style.border_color = color
	style.shadow_color = Color(color, 0.45 + 0.35 * glow)
	style.shadow_size = int((8.0 + 10.0 * glow) * unit)
	style.anti_aliasing = true
	_c.draw_style_box(style, grown)
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color.TRANSPARENT
	inner.set_corner_radius_all(int(11.0 * unit))
	inner.set_border_width_all(int(maxf(1.0, 2.0 * unit)))
	inner.border_color = Color("32636baa")
	inner.anti_aliasing = true
	_c.draw_style_box(inner, grown.grow(2.0 * unit))

# ---------------------------------------------------------------- the shore (#97)

## A shore image (512 px ImageGen art) with its root at `at`, at its own px per grid unit.
func _shore_art(name: String, at: Vector2, tint := Color.WHITE, angle := 0.0) -> void:
	var art: Dictionary = shore().art[name]
	var s := k / float(art.px)
	var tex := texture(name)
	var root := Vector2(art.root[0], art.root[1]) * s
	_c.draw_set_transform(at, angle)
	_c.draw_texture_rect(tex, Rect2(-root, tex.get_size() * s), false, tint)
	_c.draw_set_transform(Vector2.ZERO)

## A point in the lit Workshop's art px, on the canvas.
func _ws_point(point: Array) -> Vector2:
	var art: Dictionary = shore().art["workshop-on"]
	return shore_root("workshop") + (Vector2(point[0], point[1]) - Vector2(art.root[0], art.root[1])) * k / float(art.px)

## Seconds since the Workshop's phase began (the unlock, or long ago for a reload).
func _since() -> float: return time - _phase_at

## The submarine and its water, then the Workshop lights-off with the lit art over it.
func _draw_shore() -> void:
	var sub := shore_root("sub")
	var t := _since()
	# The submarine: submerged (dim, low, bubbles rising), surfacing after the lights, then afloat.
	var sunk := 1.0 if workshop == "locked" else 0.0
	var lift := 0.3 if workshop == "locked" else 0.0
	if workshop == "opening" and not reduced_motion:
		var e := clampf((t - LIGHTS_SECONDS) / EMERGE_SECONDS, 0.0, 1.0)
		if e < 0.55:
			var q := _ease_out(e / 0.55)
			sunk = 1.0 - q; lift = lerpf(0.3, -0.12, q)
		else: lift = lerpf(-0.12, 0.0, _ease_out((e - 0.55) / 0.45))
	_sub_water(sub, t)
	var tint := Color.WHITE.lerp(Color(0.42, 0.55, 0.62, 0.32), sunk)
	var bob := Vector2.ZERO
	var tilt := 0.0
	if workshop == "open" and not reduced_motion:
		var w := _swing(3.2)
		bob = Vector2(0, lerpf(-1.5, 2.0, w) * unit); tilt = deg_to_rad(lerpf(-2.0, 2.0, w))
	_shore_art("sub", sub + Vector2(0, lift * k) + bob, tint, tilt)
	var ws := shore_root("workshop")
	_shore_art("workshop-off", ws)
	if workshop != "locked": _shore_art("workshop-on", ws, Color(1, 1, 1, _lights(t)))

## The lit art's opacity while the lights come on (the preview's lights-on steps).
func _lights(t: float) -> float:
	if workshop != "opening" or reduced_motion: return 1.0
	var f := t / LIGHTS_SECONDS
	for step in [[0.6, 1.0], [0.48, 0.4], [0.4, 1.0], [0.26, 0.1], [0.18, 0.7]]:
		if f >= step[0]: return step[1]
	return 0.0

func _sub_water(at: Vector2, t: float) -> void:
	var foam := Color("e9fbff")
	if workshop == "locked":
		if reduced_motion: return
		# Bubbles rising from the submerged hull.
		for b in [[-0.2, 0.0], [0.15, -0.9], [0.02, -1.9]]:
			var f: float = _cycle(2.8, b[1])
			var y: float = lerpf(4.0, -14.0, f / 0.8) if f < 0.8 else lerpf(-14.0, -16.0, (f - 0.8) / 0.2)
			var grow: float = lerpf(0.6, 1.0, f / 0.8) if f < 0.8 else lerpf(1.0, 1.4, (f - 0.8) / 0.2)
			var alpha: float = lerpf(0.0, 0.8, f / 0.2) if f < 0.2 else (lerpf(0.8, 0.6, (f - 0.2) / 0.6) if f < 0.8 else lerpf(0.6, 0.0, (f - 0.8) / 0.2))
			_c.draw_arc(at + Vector2(b[0] * k + 2.5 * unit, (y + 2.5) * unit), 2.5 * unit * grow, 0.0, TAU, 12, Color(foam, alpha), 1.2 * unit, true)
		return
	var radii := Vector2(0.8, 0.25) * k
	if workshop == "opening" and not reduced_motion:
		# Splash rings as it breaks the surface.
		for delay in [1.5, 1.7, 1.9]:
			var f: float = (t - delay) / 1.1
			if f < 0.0 or f > 1.0: continue
			ring("ring-wide", at, radii * lerpf(0.3, 1.7, f), Color(foam, 1.0 - f))
		return
	if reduced_motion: return
	for delay in [0.0, -1.3]:
		var f: float = _cycle(2.6, delay)
		ring("ring-wide", at, radii * lerpf(0.45, 1.25, f), Color(foam, 0.8 * (1.0 - f)))

## The work loop over the lit Workshop: bulbs and lanterns glowing, a welding arc and sparks
## under the hanging plate, a hammer sparking on the anvil. Added light (this layer's blend).
func _draw_work() -> void:
	if workshop == "locked": return
	var fx: Dictionary = shore().fx
	var t := _since()
	for i in fx.bulbs.size(): _glow_at(_ws_point(fx.bulbs[i]), k * 0.5, t - i * 0.09, 3.2, 1.2)
	for i in fx.lanterns.size(): _glow_at(_ws_point(fx.lanterns[i]), k * 1.1, t - 0.65 - i * 0.1, 4.4, 1.0)
	if reduced_motion: return
	var weld := _ws_point(fx.weld)
	if t >= 1.4:
		var f := fposmod((t - 1.4) / 1.8, 1.0)
		var flash := 0.0
		if f >= 0.03 and f < 0.05: flash = (f - 0.03) / 0.02
		elif f >= 0.05 and f < 0.07: flash = lerpf(1.0, 0.5, (f - 0.05) / 0.02)
		elif f >= 0.07 and f < 0.09: flash = lerpf(0.5, 1.0, (f - 0.07) / 0.02)
		elif f >= 0.09 and f < 0.14: flash = 1.0 - (f - 0.09) / 0.05
		if flash > 0.0: _c.draw_texture_rect(_arc, Rect2(weld - Vector2(7, 7) * unit, Vector2(14, 14) * unit), false, Color(1, 1, 1, flash))
	_sparks(weld, t, 1.8, 1.4, 7)
	_sparks(_ws_point(fx.anvil), t, 2.4, 2.0, 5)

const SPARKS := [[-12, -10], [10, -13], [-16, 2], [15, 3], [-3, -16], [6, 12], [-8, 11]]

func _sparks(at: Vector2, t: float, period: float, delay: float, count: int) -> void:
	for i in count:
		var local: float = t - delay - (0.08 if i % 2 == 0 else 0.0)
		if local < 0.0: continue
		var f := fposmod(local / period, 1.0)
		if f < 0.04 or f > 0.24: continue
		var alpha: float = (f - 0.04) / 0.02 if f < 0.06 else 1.0 - (f - 0.06) / 0.18
		var p: Vector2 = at + Vector2(SPARKS[i][0], SPARKS[i][1] + 6.0) * unit * _ease_out((f - 0.04) / 0.2)
		_c.draw_circle(p, 2.5 * unit, Color(1.0, 0.81, 0.3, 0.5 * alpha))
		_c.draw_circle(p, 1.5 * unit, Color(1.0, 0.96, 0.76, alpha))

## A bulb's or lantern's glow: it pops on once `local` passes 0, then flickers.
func _glow_at(at: Vector2, diameter: float, local: float, period: float, settle: float) -> void:
	if local < 0.0 and not reduced_motion: return
	var grow := 1.0
	var alpha := 1.0
	if not reduced_motion:
		if local < 0.35:
			var q := local / 0.35
			grow = _back_out(q); alpha = q
		elif local > settle:
			var f := fposmod((local - settle) / period, 1.0)
			if f < 0.45: alpha = lerpf(1.0, 0.82, f / 0.45)
			elif f < 0.5: alpha = lerpf(0.82, 0.95, (f - 0.45) / 0.05)
			elif f < 0.53: alpha = lerpf(0.95, 0.75, (f - 0.5) / 0.03)
			else: alpha = lerpf(0.75, 1.0, (f - 0.53) / 0.47)
	var r := diameter * 0.5 * grow
	_c.draw_texture_rect(_light, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, alpha))

static func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)
