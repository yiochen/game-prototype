extends RefCounted
## Same independent ImageGen plate/food layers in catalog, details and world.
const UISkin = preload("res://scripts/ui_skin.gd")
static var plates: Texture2D
static var food: Texture2D
static var calibration: Dictionary = {}
const TIERS := ["White", "Yellow", "Red", "Blue", "Black"]

static func _calibration() -> Dictionary:
	if calibration.is_empty(): calibration = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/recipes/manifest.json")).calibration
	return calibration

static func _rect(value: Array) -> Rect2:
	return Rect2(float(value[0]), float(value[1]), float(value[2]), float(value[3]))

static func plate_center(recipe: Dictionary) -> Vector2:
	var values: Array = _calibration().world_plate_anchors[str(recipe.get("tier","White"))].center
	return Vector2(float(values[0]),float(values[1]))

static func draw_dish(canvas: CanvasItem, recipe: Dictionary, target: Rect2, unknown := false, tint := Color.WHITE) -> void:
	for layer in dish_layers(recipe, target, unknown):
		canvas.draw_texture_rect_region(layer.texture, layer.rect, layer.region, tint)

## Plate then food, as drawn. World picking records these exact rectangles.
static func dish_layers(recipe: Dictionary, target: Rect2, unknown := false) -> Array[Dictionary]:
	if plates == null: plates = load("res://assets/ui/recipes/plates.png")
	if food == null: food = load("res://assets/ui/recipes/food.png")
	var square := UISkin.fit_rect(Vector2.ONE, target)
	var plate_cell := maxi(0, TIERS.find(str(recipe.get("tier", "White"))))
	var food_target := Rect2(square.position + Vector2(square.size.x * 0.12, square.size.y * 0.01), square.size * 0.76)
	return [_cell_layer(plates, plate_cell, square), _cell_layer(food, 4 if unknown else int(recipe.get("food_cell", 2)), food_target)]

static func _draw_cell(canvas: CanvasItem, image: Texture2D, index: int, target: Rect2, tint: Color) -> void:
	var layer := _cell_layer(image, index, target)
	canvas.draw_texture_rect_region(image, target, layer.region, tint)

static func _cell_layer(image: Texture2D, index: int, target: Rect2) -> Dictionary:
	var cell := Vector2.ONE * image.get_width() / 3.0  # square cells, three per row
	return {"texture": image, "source_path": image.resource_path, "region": Rect2(Vector2(index % 3, index / 3) * cell, cell), "rect": target}

static func plate_visible_width(recipe: Dictionary) -> float:
	if plates == null: plates = load("res://assets/ui/recipes/plates.png")
	var bounds: Array = _calibration().world_plate_anchors[str(recipe.get("tier","White"))].bounds
	return (float(bounds[2])-float(bounds[0]))/(plates.get_width()/3.0)
