extends RefCounted
## A belt junction (#100, approved 2026-12-19): the Blender body (plinth, rails,
## deck bed; assets/kitchen kitchen-junction-<links>) with each linked side's
## ordinary moving belt deck drawn over it, cut to that side's sector of the
## deck. Seams run from the centre to every corner between two links and to the
## middle of every closed side. No arrow. Used by the kitchen and the guest room.
## Ported from design/kitchen-100-preview/app.js junctionDecks().
const SeatArt = preload("res://scripts/seat_art.gd")
const SIDES := ["N", "E", "S", "W"]
const OPP := {"N": "S", "E": "W", "S": "N", "W": "E"}
const RIGHT := {"N": "E", "E": "S", "S": "W", "W": "N"}
const LEFT := {"N": "W", "W": "S", "S": "E", "E": "N"}
## The straight deck's direction for a way of travel (belt kit directions).
const RUN := {"E": "S", "N": "E", "W": "N", "S": "W"}
## Deck half width (to the rails) and the deck's height on screen, in cells.
const JQ := 0.35
const JH := 0.63 * 0.7
## How far a seam runs toward a rounded corner: onto its inner rail.
const CORNER_SEAM := 0.42
const SEAM := Color(12 / 255.0, 14 / 255.0, 18 / 255.0, 0.85)

## "NESW" order of a junction's links; the body sprite is kitchen-junction-<this>.
static func links_name(ins: Array, outs: Array) -> String:
	var name := ""
	for s in SIDES:
		if ins.has(s) or outs.has(s): name += s
	return name

static func body_id(ins: Array, outs: Array) -> String:
	return "kitchen-junction-" + links_name(ins, outs)

## Local deck point (x east, y north, in cells) turned to face side `e`.
static func _turn(e: String, p: Vector2) -> Vector2:
	match e:
		"S": return Vector2(-p.x, -p.y)
		"E": return Vector2(p.y, -p.x)
		"W": return Vector2(-p.y, p.x)
	return p

static func _screen(base: Vector2, cell: float, p: Vector2) -> Vector2:
	return base + Vector2(p.x, -p.y - JH) * cell

## The moving decks, one per linked side, each cut to its sector.
static func draw_decks(canvas: CanvasItem, art, base: Vector2, cell: float, ins: Array, outs: Array, seconds: float, tint := Color.WHITE) -> void:
	var links: Array = ins + outs
	for e in links:
		var travel: String = OPP[e] if ins.has(e) else e
		var direction: String = RUN[travel]
		var deck := str(SeatArt.belt_parts("belt-straight-e", direction).get("deck", ""))
		if deck == "": continue
		var drawn: Array = art.frame_draw(deck, "static", direction, seconds)
		if drawn.is_empty(): continue
		var texture: Texture2D = drawn[0]
		var region: Rect2 = drawn[1]
		var trim: Rect2 = drawn[2]
		var registered: Rect2 = art.registered_rect(deck, base, cell, "static", direction)
		var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
		var local: Array = [Vector2.ZERO]
		if not links.has(RIGHT[e]): local.append(Vector2(JQ, 0))
		local.append_array([Vector2(JQ, JQ), Vector2(JQ, 0.52), Vector2(-JQ, 0.52), Vector2(-JQ, JQ)])
		if not links.has(LEFT[e]): local.append(Vector2(-JQ, 0))
		var sector := PackedVector2Array()
		for p in local: sector.append(_screen(base, cell, _turn(e, p)))
		var frame := PackedVector2Array([target.position, Vector2(target.end.x, target.position.y), target.end, Vector2(target.position.x, target.end.y)])
		var size := Vector2(texture.get_size())
		for piece in Geometry2D.intersect_polygons(sector, frame):
			if piece.size() < 3: continue
			var uvs := PackedVector2Array()
			for p in piece: uvs.append((region.position + (p - target.position) / target.size * region.size) / size)
			canvas.draw_polygon(piece, PackedColorArray([tint]), uvs, texture)

## The room belt's raised rail on each closed side, as [lip id, direction,
## side, notch id]: the same lip a straight belt there would show, so the junction's
## rail lines up with its neighbours' (user, 2026-12-19). Draw after the decks.
static func closed_lips(ins: Array, outs: Array) -> Array:
	var links: Array = ins + outs
	var found: Array = []
	for e in SIDES:
		if links.has(e): continue
		var direction := "S" if e in ["N", "S"] else "E"
		var parts := SeatArt.belt_parts("belt-straight-e", direction)
		var lip := str(parts.get("lips", {}).get(e, ""))
		if lip != "": found.append([lip, direction, e, str(parts.get("notches", {}).get(e, ""))])
	return found

## Where two linked sides meet, the corner rounds off like an ordinary belt
## corner (user, 2026-12-19): the room's corner belt (base, moving deck and its
## small inner rail) drawn in that corner square, flowing from the linked side
## that comes in. Its rail ends meet the neighbours' lips at the tile edges.
## A corner piece by flow: [shape, direction, side in, side out] (as RestaurantView.CORNER_FACING).
const CORNERS := [
	["belt-corner-n-e", "S", "N", "E"], ["belt-corner-n-e", "E", "W", "N"],
	["belt-corner-n-e", "N", "S", "W"], ["belt-corner-n-e", "W", "E", "S"],
	["belt-corner-e-n", "S", "E", "N"], ["belt-corner-e-n", "E", "N", "W"],
	["belt-corner-e-n", "N", "W", "S"], ["belt-corner-e-n", "W", "S", "E"],
]

## `rails` false draws each corner's base and moving deck (under the seams);
## true draws its rounded inner rail (over them).
static func draw_corners(canvas: CanvasItem, art, base: Vector2, cell: float, ins: Array, outs: Array, rails: bool, seconds := 0.0, tint := Color.WHITE) -> void:
	var links: Array = ins + outs
	var far := cell * 4.0
	for pair in [["N", "E"], ["N", "W"], ["S", "E"], ["S", "W"]]:
		if not (links.has(pair[0]) and links.has(pair[1])): continue
		var row: String = pair[0]
		var col: String = pair[1]
		var piece: Array = []
		for c in CORNERS:
			if not ((c[2] == row and c[3] == col) or (c[2] == col and c[3] == row)): continue
			if piece.is_empty() or ins.has(c[2]): piece = c
		if piece.is_empty(): continue
		var sx := 1.0 if col == "E" else -1.0
		var x0 := base.x + sx * JQ * cell
		var y_cut := base.y + (-JQ if row == "N" else JQ) * cell - JH * cell
		var square := Rect2(minf(x0, x0 + sx * far), y_cut - far if row == "N" else y_cut, far, far)
		var parts := SeatArt.belt_parts(str(piece[0]), str(piece[1]))
		var direction := str(piece[1])
		if not rails:
			for id in [str(parts.get("body", "")), str(parts.get("deck", ""))]:
				if id != "": _clipped(canvas, art, base, cell, id, direction, square, tint, seconds)
			continue
		var lips: Dictionary = parts.get("lips", {})
		for key in lips:
			var halves := str(key).split("+")
			if halves.size() == 2 and not lips.has(halves[0]) and not lips.has(halves[1]):
				_clipped(canvas, art, base, cell, str(lips[key]), direction, square, tint)

static func _clipped(canvas: CanvasItem, art, base: Vector2, cell: float, lip: String, direction: String, clip: Rect2, tint: Color, seconds := 0.0) -> void:
	var drawn: Array = art.frame_draw(lip, "static", direction, seconds)
	if drawn.is_empty(): return
	var texture: Texture2D = drawn[0]
	var region: Rect2 = drawn[1]
	var trim: Rect2 = drawn[2]
	var registered: Rect2 = art.registered_rect(lip, base, cell, "static", direction)
	var target := Rect2(registered.position + trim.position * registered.size, trim.size * registered.size)
	var shown := target.intersection(clip)
	if shown.size.x <= 0.0 or shown.size.y <= 0.0: return
	var source := Rect2(region.position + (shown.position - target.position) / target.size * region.size, shown.size / target.size * region.size)
	canvas.draw_texture_rect_region(texture, shown, source, tint)

## Seams from the centre to each corner between two links and each closed side.
static func draw_seams(canvas: CanvasItem, base: Vector2, cell: float, ins: Array, outs: Array, tint := Color.WHITE) -> void:
	var links: Array = ins + outs
	var ends: Array = []
	for pair in [["N", "E"], ["N", "W"], ["S", "E"], ["S", "W"]]:
		if links.has(pair[0]) and links.has(pair[1]): ends.append(Vector2(CORNER_SEAM if pair[1] == "E" else -CORNER_SEAM, CORNER_SEAM if pair[0] == "N" else -CORNER_SEAM))
	for e in SIDES:
		if not links.has(e): ends.append(_turn(e, Vector2(0, JQ)))
	var color := Color(SEAM, SEAM.a * tint.a)
	var width := maxf(1.0, cell * 0.03)
	for p in ends: canvas.draw_line(_screen(base, cell, Vector2.ZERO), _screen(base, cell, p), color, width, true)
