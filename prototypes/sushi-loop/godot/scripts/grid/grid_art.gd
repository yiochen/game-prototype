extends Control
## The #88 grid home's world layer: the open sea, the pier with its streets, lamps, rail and
## piles, the plots back to front, the pipes as glass strips with plates riding them, and the
## selection ring on the ground. Drawn from the approved Blender kit (assets/grid/, copied
## by tools/sync_grid_kit.py from design/room-grid-88-preview/), placed as the preview's
## app.js places it. The screen (grid_screen.gd) owns the layout numbers and the taps; this
## only draws. Everything moves with `time` and stops under reduced motion.
const DIR := "res://assets/grid/"
const COLS := 5
const ROWS := 4
const PLOT := 3.0
const STREET := 1.0
const UNITS_W := COLS * PLOT + (COLS + 1) * STREET   # 21
const UNITS_H := ROWS * PLOT + (ROWS + 1) * STREET   # 17
## Roof line above the plot centre, in grid units (the preview's ROOF).
const ROOF := {"guest": 2.3, "kitchen": 1.9, "dock": 2.1}
## Building heights in grid units, for the tap target above the plot (the preview's HEIGHT).
const HEIGHT := {"guest": 2.3, "kitchen": 2.9, "dock": 2.2, "locked": 1.1, "empty": 0.6, "trash": 0.8}
const SEA := [[0.0, "45b8dc"], [0.14, "2f93cf"], [0.32, "2275bb"], [0.52, "1a5ca3"], [0.72, "134583"], [0.88, "0d3266"], [1.0, "0a2653"]]

static var _kit := {}
static var _textures := {}

## Layout, set by the screen: physical px per kit px, px per grid unit, the pier's corner.
var unit := 1.0
var k := 16.0
var pier := Vector2.ZERO
var reduced_motion := false
var time := 0.0
## The grid snapshot's plots by key, and the pipes as [from, to] plot keys.
var plots := {}
var pipes: Array = []
var selected := ""
## Guest rooms a pipe may go into while choosing one (lit on the ground).
var targets: Array = []
## Plot key -> the time its piece last changed (a build pops in).
var _changed := {}
var _pieces := {}
var _glow: GradientTexture2D
var _shoal: GradientTexture2D

static func kit() -> Dictionary:
	if _kit.is_empty(): _kit = JSON.parse_string(FileAccess.get_file_as_string(DIR + "kit.json"))
	return _kit

static func texture(name: String) -> Texture2D:
	if not _textures.has(name): _textures[name] = load(DIR + name + ".png")
	return _textures[name]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_glow = _radial(Color("ffe08a88"), Color("ffe08a00"), 0.7)
	_shoal = _radial(Color(0.37, 0.82, 0.88, 0.45), Color(0.37, 0.82, 0.88, 0.0), 1.0)

static func _radial(inner: Color, outer: Color, reach: float) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, inner); gradient.set_color(1, outer)
	gradient.set_offset(1, reach)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient; texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5); texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64; texture.height = 64
	return texture

## The plots changed: note which pieces changed, so they pop in.
func set_plots(by_key: Dictionary, links: Array) -> void:
	for key in by_key:
		var piece := piece_for(by_key[key])
		if _pieces.has(key) and _pieces[key] != piece: _changed[key] = time
		_pieces[key] = piece
	plots = by_key; pipes = links
	queue_redraw()

func _process(delta: float) -> void:
	if not visible: return
	if not reduced_motion: time += delta
	queue_redraw()

# ---------------------------------------------------------------- geometry

func plot_left(c: int) -> float: return pier.x + (STREET + c * (PLOT + STREET)) * k
func plot_top(r: int) -> float: return pier.y + (STREET + r * (PLOT + STREET)) * k
func centre(key: String) -> Vector2:
	var c := key.split(",")
	return Vector2(plot_left(int(c[0])) + 1.5 * k, plot_top(int(c[1])) + 1.5 * k)
func pier_size() -> Vector2: return Vector2(UNITS_W, UNITS_H) * k
func sea_top() -> float: return pier.y + UNITS_H * k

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

## A pipe's route along the street centrelines (the preview's pipeRoute).
func route(from: String, to: String) -> PackedVector2Array:
	var a := from.split(","); var b := to.split(",")
	var sc := int(a[0]); var sr := int(a[1]); var tc := int(b[0]); var tr := int(b[1])
	var px := func(c: int) -> float: return pier.x + (STREET + c * (PLOT + STREET) + PLOT / 2.0) * k
	var street_y := func(j: int) -> float: return pier.y + (j * (PLOT + STREET) + STREET / 2.0) * k
	var street_x := func(i: int) -> float: return pier.x + (i * (PLOT + STREET) + STREET / 2.0) * k
	var sx: float = px.call(sc); var tx: float = px.call(tc)
	if sr == tr:
		var y := plot_top(sr) + PLOT * 0.62 * k
		var dir := 1.0 if tc > sc else -1.0
		return PackedVector2Array([Vector2(sx + dir * 1.2 * k, y), Vector2(tx - dir * 1.2 * k, y)])
	var down := tr > sr
	var sy := plot_top(sr) + ((PLOT - 0.3) if down else 0.3) * k
	var ty := plot_top(tr) + (0.3 if down else (PLOT - 0.3)) * k
	var s1: float = street_y.call(sr + 1 if down else sr)
	var t1: float = street_y.call(tr if down else tr + 1)
	if is_equal_approx(s1, t1): return PackedVector2Array([Vector2(sx, sy), Vector2(sx, s1), Vector2(tx, s1), Vector2(tx, ty)])
	var col: float = street_x.call(tc if tc > sc else tc + 1)
	return PackedVector2Array([Vector2(sx, sy), Vector2(sx, s1), Vector2(col, s1), Vector2(col, t1), Vector2(tx, t1), Vector2(tx, ty)])

# ---------------------------------------------------------------- drawing

## A kit piece with its root at `at`, `scale` times the plot scale.
func sprite(name: String, at: Vector2, scale := 1.0, tint := Color.WHITE, flip := Vector2.ONE) -> void:
	var piece: Dictionary = kit().pieces[name]
	var s := k / float(kit().pxPerUnit) * scale
	var frame := Vector2(piece.frameSize[0], piece.frameSize[1]) * s
	var root := Vector2(piece.root[0], piece.root[1]) * s
	if flip != Vector2.ONE:
		draw_set_transform(at, 0.0, flip)
		draw_texture_rect(texture(name), Rect2(-root, frame), false, tint)
		draw_set_transform(Vector2.ZERO)
		return
	draw_texture_rect(texture(name), Rect2(at - root, frame), false, tint)

func _draw() -> void:
	_draw_sky()
	_draw_sea()
	_draw_pier()
	_draw_pipes()
	_draw_plots()

func _draw_sky() -> void:
	var colors := PackedColorArray([Color("24476b"), Color("24476b"), Color("2f8fd0"), Color("2f8fd0")])
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, pier.y), Vector2(0, pier.y)]), colors)
	# Water beside the pier, from the far shore's blue down into the sea's shallows, so no
	# backdrop shows through the margins on either side of the deck.
	_band(pier.y, sea_top(), Color("2f8fd0"), Color("45b8dc"))

func _band(top: float, bottom: float, a: Color, b: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top), Vector2(size.x, bottom), Vector2(0, bottom)]), PackedColorArray([a, a, b, b]))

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

func _draw_sea() -> void:
	var top := sea_top() - 4.0 * unit
	var h := size.y - top
	if h <= 0.0: return
	for i in range(SEA.size() - 1):
		_band(top + h * SEA[i][0], top + h * SEA[i + 1][0], Color(SEA[i][1]), Color(SEA[i + 1][1]))
	var w := size.x
	var at := func(fx: float, fy: float) -> Vector2: return Vector2(w * fx, top + h * fy)
	# Shoals near the pier and the islet.
	draw_texture_rect(_shoal, Rect2(w * 0.3 - w * 0.5, top + h * 0.16 - h * 0.14, w, h * 0.28), false)
	draw_texture_rect(_shoal, Rect2(w * 0.2 - w * 0.2, top + h * 0.72 - h * 0.09, w * 0.4, h * 0.18), false)
	# Caustics in the shallows, drifting right and fading with depth.
	var drift := _cycle(9.0) * 64.0 * unit
	for row in range(int(h * 0.5 / (40.0 * unit)) + 1):
		var y := top + row * 40.0 * unit
		var fade := 0.22 * (1.0 - clampf((y - top) / (h * 0.5), 0.0, 1.0))
		if fade <= 0.01: continue
		var x := -64.0 * unit + drift
		while x < w:
			_squiggle(Vector2(x, y), unit, Color(0.85, 0.98, 1.0, fade))
			x += 64.0 * unit
	# The pier's shadow on the water.
	var shadow := Color(0.024, 0.165, 0.29, 0.55)
	draw_polygon(PackedVector2Array([Vector2(pier.x, top), Vector2(pier.x + pier_size().x, top), Vector2(pier.x + pier_size().x, top + k * 1.3), Vector2(pier.x, top + k * 1.3)]),
		PackedColorArray([shadow, shadow, Color(shadow, 0.0), Color(shadow, 0.0)]))
	# Fish: a school, two loners, another school and one big slow shape.
	_school(top + h * 0.3, 7, 18.0, -4.0, 1)
	_school(top + h * 0.58, 1, 13.0, -9.0, 1)
	_school(top + h * 0.86, 1, 16.0, -2.0, -1)
	_school(top + h * 0.48, 5, 22.0, -14.0, -1)
	var big_x := -60.0 * unit + _cycle(34.0, -20.0) * (w + 120.0 * unit)
	var fish := Color(0.04, 0.25, 0.45, 0.18)
	_fish(Vector2(big_x, top + h * 0.7), 2.2, fish, 1)
	# Wave crests and glints.
	for i in 26:
		var x := rnd(i, 1) * (w - 50.0 * unit) + 10.0 * unit
		var y := top + 22.0 * unit + rnd(i, 2) * (h - 40.0 * unit)
		var ww := (10.0 + rnd(i, 3) * 10.0) * unit
		var shift := (_swing(4.0, -i * 0.37) * 12.0 - 6.0) * unit
		_wave(Vector2(x + shift, y), ww, Color(0.75, 0.9, 1.0, 0.55), 2.0 * unit)
		if i % 3 == 0: _wave(Vector2(x + 6.0 * unit + shift, y + 6.0 * unit), ww * 0.66, Color(0.75, 0.9, 1.0, 0.35), 1.2 * unit, 1)
	for i in 16:
		var glint := 0.1 + 0.8 * (0.5 - 0.5 * cos(_cycle(2.6, -rnd(i, 4) * 2.6) * TAU))
		draw_circle(Vector2(rnd(i, 5) * w, top + 10.0 * unit + rnd(i, 6) * h * 0.9), (1.2 + rnd(i, 7) * 1.4) * unit, Color(1.0, 0.96, 0.78, glint))
	# Foam along the pier front and rings round every pile.
	var foam := PackedVector2Array()
	var step := pier_size().x / 22.0
	var lift := (_swing(2.4) * 2.5 - 1.0) * unit
	for i in 22:
		for j in 5:
			var t := j / 4.0
			foam.append(Vector2(pier.x + (i + t) * step, top + k * 0.62 + lift + sin(t * PI) * (3.0 if i % 2 else -3.0) * unit))
	draw_polyline(foam, Color(0.91, 0.98, 1.0, 0.55 + 0.3 * _swing(2.4)), 2.2 * unit, true)
	for i in range(0, int(UNITS_W) + 1, 3):
		var x := pier.x + minf(i, UNITS_W - 0.3) * k + (0.3 * k if i == 0 else 0.0)
		var pulse := 0.5 - 0.5 * cos(_cycle(2.8, -i * 0.2) * TAU)
		_ellipse(Vector2(x, top + k * 0.55), Vector2(k * 0.42, k * 0.16) * (0.92 + 0.14 * pulse), Color(0.91, 0.98, 1.0, 0.35 + 0.4 * pulse), 1.6 * unit)
	# Floating things, with ripples under them.
	var boat: Vector2 = at.call(0.16, 0.2)
	var islet: Vector2 = at.call(0.17, 0.7)
	var buoy: Vector2 = at.call(0.8, 0.52)
	var crate: Vector2 = at.call(0.58, 0.82)
	crate.x += (_swing(40.0) * 60.0 - 30.0) * unit
	for pair in [[boat, k * 1.4], [buoy, k * 0.6], [crate, k * 0.55]]:
		for n in 2:
			var t := _cycle(2.4, -n * 1.2)
			_ellipse(pair[0], Vector2(pair[1], pair[1] * 0.38) * lerpf(0.45, 1.25, t), Color(0.85, 0.96, 1.0, 0.8 * (1.0 - t)), 1.4 * unit)
	for n in 2:
		var pulse := 0.5 - 0.5 * cos(_cycle(2.8, -n * 1.3) * TAU)
		_ellipse(islet, Vector2(k * (1.6 + n * 0.25), k * (0.7 + n * 0.12)) * (0.92 + 0.14 * pulse), Color(0.91, 0.98, 1.0, 0.35 + 0.4 * pulse), 1.6 * unit)
	# The rowboat's mooring line to the nearest pile.
	var line := PackedVector2Array()
	var a := boat + Vector2(k * 0.5, -k * 0.1)
	var c := Vector2(pier.x + 6.0 * k, top + k * 0.45)
	var mid := Vector2(boat.x + k * 0.9, top + k * 0.9)
	for i in 13:
		var t := i / 12.0
		line.append(a.lerp(mid, t).lerp(mid.lerp(c, t), t))
	draw_polyline(line, Color("e3cfa0e6"), 1.5 * unit, true)
	# Kelp under the surface, tinted by the water.
	for kelp in [[0.06, 0.44, 1.0], [0.9, 0.3, 0.8], [0.42, 0.95, 1.1], [0.95, 0.9, 0.9]]:
		sprite("kelp", at.call(kelp[0], kelp[1]), kelp[2], Color(0.62, 0.78, 0.85, 0.45))
	sprite("islet", islet + Vector2(0, k * 0.1), 1.5)
	sprite("rowboat", boat + _bob(3.2, 0.0), 1.25)
	sprite("buoy", buoy + _bob(4.4, -0.6))
	sprite("crate-float", crate + _bob(3.6, -1.1))
	# The gull flies over the sea, its shadow on the water below it.
	var gull_x := -60.0 * unit + _cycle(19.0) * (w + 120.0 * unit)
	_ellipse(Vector2(gull_x, top + h * 0.42), Vector2(k * 0.55, k * 0.14), Color(0.024, 0.165, 0.29, 0.22), 0.0)
	var flap := 1.0 - 0.45 * _swing(0.5)
	sprite("gull", Vector2(gull_x, top + h * 0.2), 0.9, Color.WHITE, Vector2(1.0, flap))

func _bob(period: float, delay: float) -> Vector2:
	return Vector2(0, (_swing(period, delay) * 3.5 - 1.5) * unit)

func _squiggle(at: Vector2, u: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		points.append(at + Vector2(2.0 + t * 60.0, 20.0 + sin(t * TAU * 1.5) * 7.0) * u)
	draw_polyline(points, color, 1.4 * u, true)

func _wave(at: Vector2, w: float, color: Color, width: float, humps := 2) -> void:
	var points := PackedVector2Array()
	for i in humps * 6 + 1:
		var t := i / 6.0
		points.append(at + Vector2(t * w, -sin(fposmod(t, 1.0) * PI) * w * 0.35 * (1.0 if fmod(t, 2.0) < 1.0 else -1.0)))
	draw_polyline(points, color, width, true)

func _ellipse(at: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 33: points.append(at + Vector2(cos(i / 32.0 * TAU) * radii.x, sin(i / 32.0 * TAU) * radii.y))
	if width <= 0.0: draw_colored_polygon(points, color)
	else: draw_polyline(points, color, width, true)

func _fish(at: Vector2, scale: float, color: Color, dir: int) -> void:
	var body := PackedVector2Array()
	for i in 16: body.append(at + Vector2(cos(i / 16.0 * TAU) * 6.0, sin(i / 16.0 * TAU) * 2.4) * unit * scale)
	draw_colored_polygon(body, color)
	draw_colored_polygon(PackedVector2Array([at + Vector2(5.0 * dir, 0) * unit * scale, at + Vector2(10.0 * dir, -3.0) * unit * scale, at + Vector2(10.0 * dir, 3.0) * unit * scale]), color)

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
	draw_rect(Rect2(pier, size_px), Color("6f4423"))
	var s := k / 128.0
	draw_set_transform(pier, 0.0, Vector2.ONE * s)
	draw_texture_rect(texture("deck"), Rect2(Vector2.ZERO, size_px / s), true)
	draw_set_transform(Vector2.ZERO)
	# The fascia along the front.
	var front := sea_top()
	draw_polygon(PackedVector2Array([Vector2(pier.x, front), Vector2(pier.x + size_px.x, front), Vector2(pier.x + size_px.x, front + k * 0.32), Vector2(pier.x, front + k * 0.32)]),
		PackedColorArray([Color("8a5529"), Color("8a5529"), Color("5d3518"), Color("5d3518")]))
	for i in range(0, int(UNITS_W) + 1, 3):
		sprite("pile", Vector2(pier.x + minf(i, UNITS_W - 0.3) * k + (0.3 * k if i == 0 else 0.0), front + 0.15 * k))
	# The rope rail along the back, between its posts.
	var rail := pier.y + 0.25 * k
	draw_line(Vector2(pier.x + 0.3 * k, rail - 0.5 * k + 1.0 * unit), Vector2(pier.x + size_px.x - 0.3 * k, rail - 0.5 * k + 1.0 * unit), Color(0, 0, 0, 0.2), 2.0 * unit)
	draw_line(Vector2(pier.x + 0.3 * k, rail - 0.5 * k), Vector2(pier.x + size_px.x - 0.3 * k, rail - 0.5 * k), Color("e3cfa0"), 2.0 * unit)
	for i in range(0, int(UNITS_W) + 1, 3):
		sprite("rail-post", Vector2(pier.x + clampf(i, 0.3, UNITS_W - 0.3) * k, rail))

func _draw_pipes() -> void:
	var w := k * 0.62
	for i in pipes.size():
		var path := route(pipes[i][0], pipes[i][1])
		draw_polyline(path, Color(0.17, 0.44, 0.56, 0.6), w + 3.0 * unit, true)
		draw_polyline(path, Color(0.56, 0.9, 1.0, 0.25), w + 4.0 * unit, true)
		draw_polyline(path, Color(0.72, 0.94, 1.0, 0.85), w, true)
		var shine := PackedVector2Array()
		for point in path: shine.append(point - Vector2.ONE * w * 0.22)
		draw_polyline(shine, Color(1, 1, 1, 0.75), 1.4 * unit, true)
		if reduced_motion: continue
		var length := 0.0
		for j in range(1, path.size()): length += path[j].distance_to(path[j - 1])
		for n in 3:
			var at := _along(path, length * _cycle(2.6, -n * 0.87 - i * 0.3))
			_ellipse(at, Vector2(w * 0.42, w * 0.3), Color.WHITE, 0.0)
			_ellipse(at, Vector2(w * 0.42, w * 0.3), Color("c7a27a"), 1.0 * unit)
			_ellipse(at + Vector2(0, -w * 0.08), Vector2(w * 0.26, w * 0.14), Color("f08a5d"), 0.0)

static func _along(path: PackedVector2Array, distance: float) -> Vector2:
	for j in range(1, path.size()):
		var leg := path[j].distance_to(path[j - 1])
		if distance <= leg: return path[j - 1].lerp(path[j], distance / maxf(leg, 0.001))
		distance -= leg
	return path[path.size() - 1]

func _draw_plots() -> void:
	for r in ROWS:
		for c in COLS:
			var key := "%d,%d" % [c, r]
			var box := Rect2(plot_left(c), plot_top(r), PLOT * k, PLOT * k)
			if key in targets: _ring(box, Color("6fe08c"), 0.6 + 0.4 * _swing(0.65))
			if key == selected: _ring(box, Color("fff1d3"), 0.5 + 0.5 * _swing(1.3))
			var piece := str(_pieces.get(key, "lot-locked"))
			var scale := 1.0
			var alpha := 1.0
			if _changed.has(key):
				var t := (time - float(_changed[key])) / 0.45
				if t >= 1.0 or reduced_motion: _changed.erase(key)
				else:
					scale = lerpf(0.6, 1.0, _back_out(t)); alpha = lerpf(0.2, 1.0, minf(t * 2.0, 1.0))
			sprite(piece, centre(key) + Vector2(0, (1.0 - scale) * 0.6 * k), scale, Color(1, 1, 1, alpha))
		for i in [0, 2, 3, 5]:
			if (i + r) % 2 == 0 or i == 0 or i == 5: _lamp(i, r + 1)
	sprite("life-ring", Vector2(pier.x + 7.5 * k, sea_top() - 0.1 * k))
	sprite("life-ring", Vector2(pier.x + 19.5 * k, sea_top() - 0.1 * k))

static func _back_out(t: float) -> float:
	var c1 := 1.70158
	return 1.0 + (c1 + 1.0) * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)

func _lamp(i: int, j: int) -> void:
	var at := pier + Vector2((i * (PLOT + STREET) + 0.5) * k, (j * (PLOT + STREET) + 0.5) * k)
	draw_texture_rect(_glow, Rect2(at.x - k, at.y - 2.1 * k, 2.0 * k, 2.0 * k), false)
	sprite("lamp", at)

## The selection ring on the ground: a cream outline with a soft glow (the preview's .select-ring).
func _ring(box: Rect2, color: Color, glow: float) -> void:
	var grown := box.grow(3.0 * unit)
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.set_corner_radius_all(int(9.0 * unit))
	style.set_border_width_all(int(maxf(1.0, 3.0 * unit)))
	style.border_color = color
	style.shadow_color = Color(color, 0.45 + 0.35 * glow)
	style.shadow_size = int((8.0 + 10.0 * glow) * unit)
	style.anti_aliasing = true
	draw_style_box(style, grown)
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color.TRANSPARENT
	inner.set_corner_radius_all(int(11.0 * unit))
	inner.set_border_width_all(int(maxf(1.0, 2.0 * unit)))
	inner.border_color = Color("32636baa")
	inner.anti_aliasing = true
	draw_style_box(inner, grown.grow(2.0 * unit))
