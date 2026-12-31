extends RefCounted
## A kitchen's food as sprites, bottom first (#94, #101): shared by the kitchen, its sheets
## and the guest rooms its pipes run to (#93). On paper, one raw or seared ingredient lies
## on its own paper with any add-on on top; more stack in draw order, each lifted by what is
## under it. On a plate a dish is bigger, and glints: the better the plate, the more.
const Kitchen = preload("res://scripts/features/kitchen.gd")
## How high an add-on sits on one ingredient's paper, in cells.
const LOOSE := {"salmon": 0.075, "salmon.sear": 0.075, "tuna": 0.075, "rice": 0.1, "egg": 0.12, "eel": 0.09, "eel.sear": 0.09, "squid": 0.09, "budai": 0.09}
## Heights on screen: the projection draws a unit of height as 0.7 of a cell.
const HEIGHT := 0.7
## How much bigger food is on a plate than on paper.
const PLATED := 1.25
## Where a plate's glints are, in cells from its middle.
const SPOTS := [Vector2(0.24, -0.15), Vector2(-0.25, 0.09), Vector2(0.1, 0.19), Vector2(-0.17, -0.17), Vector2(0.28, 0.05)]
const GOLD := Color("ffe08a")
## The star's reach in its picture (tools/bake_sparkle.py RADIUS).
const STAR_RADIUS := 0.8
const STAR := preload("res://assets/kitchen/star.png")
static var _kit := {}

static func kit() -> Dictionary:
	if _kit.is_empty(): _kit = JSON.parse_string(FileAccess.get_file_as_string("res://assets/kitchen/join.json"))
	return _kit

## [sprite id, how far up it draws in cells, its scale] of each layer; `on` is not ruined.
static func layers(art, on: Array, level := Kitchen.PAPER) -> Array:
	var result: Array = []
	var up := 0.0
	if level >= 0:
		result.append(["kitchen-plate-" + str(Kitchen.balance().plates[level].id), 0.0, 1.0])
		for token in on:
			result.append(["kitchen-stack-%s" % token, up * HEIGHT, PLATED])
			up += float(kit().heights[token]) * PLATED
		return result
	var alone: bool = art.objects.has("kitchen-paper-" + str(on[0])) and on.slice(1).all(func(token): return Kitchen.is_add_on(Kitchen.item_of(token)))
	result.append(["kitchen-paper-%s" % on[0] if alone else "kitchen-stack-paper", 0.0, 1.0])
	if alone: up = float(LOOSE[on[0]])
	for token in on.slice(1) if alone else on:
		result.append(["kitchen-stack-%s" % token, up * HEIGHT, 1.0])
		up += float(kit().heights[token])
	return result

## A four-point star of radius `r`. It sets no transform, so it draws inside one.
static func star(canvas: CanvasItem, at: Vector2, r: float, tint: Color, turn := 0.0) -> void:
	var x := Vector2.from_angle(turn) * r / STAR_RADIUS
	var y := x.orthogonal()
	canvas.draw_polygon(PackedVector2Array([at - x - y, at + x - y, at + x + y, at - x + y]), PackedColorArray([tint]),
		PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]), STAR)

## The glints of a plate with its middle at `at`. `phase` keeps two plates out of step;
## `still` shows them all, unmoving (reduced motion).
static func glints(canvas: CanvasItem, at: Vector2, cell: float, level: int, seconds: float, phase := 0.0, alpha := 1.0, still := false) -> void:
	for i in mini(SPOTS.size(), level + 2):
		var f := 0.5 if still else fposmod(seconds * 0.6 + i * 0.37 + phase, 1.0)
		var s := 0.7 if still else sin(f * TAU) if f < 0.5 else 0.0
		if s > 0.05: star(canvas, at + SPOTS[i] * cell, (0.09 + 0.008 * level) * cell * s, Color(GOLD if level == 4 else Color.WHITE, alpha), f * 0.6)
