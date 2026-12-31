extends RefCounted
## Pure recipe rules: the catalog and the recipes the restaurant has discovered
## (the dive awards them), and the dish log (#94): `plated` holds the best plate each
## kitchen recipe (content/kitchen.json) has been on, `plated_new` those not yet looked at.
## Content/balance lives in recipe_catalog.json, never in UI.
const Kitchen = preload("res://scripts/features/kitchen.gd")
const PATH := "res://content/recipe_catalog.json"

static var _catalog: Dictionary = {}

static func catalog() -> Dictionary:
	if _catalog.is_empty(): _catalog = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _catalog

static func tier(value: String) -> String:
	return value.capitalize()

## Adds every catalog recipe to the configuration; the configuration's own
## recipes start discovered.
static func initialize(config: Dictionary, state: Dictionary) -> void:
	var definition := catalog()
	var previously_known: Array = config.recipes.keys()
	for id in definition.recipes:
		if not config.recipes.has(id): config.recipes[id] = definition.recipes[id].duplicate(true)
	for id in config.recipes:
		var recipe: Dictionary = config.recipes[id]
		var source: Dictionary = definition.recipes.get(id, {})
		recipe.tier = tier(str(recipe.get("tier", source.get("tier", "White"))))
		recipe.food_cell = int(recipe.get("food_cell", source.get("food_cell", 2)))
	if not state.has("recipe_book"):
		state.recipe_book = {"discovered": previously_known, "new": [], "plated": {}, "plated_new": []}

static func valid(config: Dictionary, state: Dictionary) -> bool:
	var definition := catalog()
	for recipe in config.recipes.values():
		if not recipe.get("tier") in definition.tiers: return false
		if not recipe.get("food_cell") is float and not recipe.get("food_cell") is int: return false
		if float(recipe.food_cell) != floor(float(recipe.food_cell)) or int(recipe.food_cell) < 0 or int(recipe.food_cell) > 8: return false
	if not state.get("recipe_book") is Dictionary: return false
	var book: Dictionary = state.recipe_book
	for field in ["discovered", "new"]:
		if not book.get(field) is Array: return false
		var unique := {}
		for id in book[field]:
			if not id is String or not config.recipes.has(id) or unique.has(id): return false
			unique[id] = true
	for id in book.new:
		if not id in book.discovered: return false
	if not book.get("plated") is Dictionary or not book.get("plated_new") is Array: return false
	for id in book.plated:
		if not Kitchen.balance().recipes.has(id) or not Kitchen.is_level(book.plated[id]): return false
	return book.plated_new.all(func(id): return book.plated.has(id))

static func normalize(state: Dictionary) -> void:
	for id in state.recipe_book.plated: state.recipe_book.plated[id] = int(state.recipe_book.plated[id])

## A Plater finished a dish. True the first time it is made.
static func plate(state: Dictionary, dish: String, level: int) -> bool:
	var book: Dictionary = state.recipe_book
	var first: bool = not book.plated.has(dish)
	if first: book.plated_new.append(dish)
	book.plated[dish] = maxi(level, int(book.plated.get(dish, level)))
	return first

static func command(config: Dictionary, state: Dictionary, request: Dictionary) -> Dictionary:
	# The new marks go once the player has looked (#94): the dish log, an inlet's picker.
	match request.type:
		"dish_log_seen": state.recipe_book.plated_new = []; return {"ok": true, "changed": true}
		"ingredients_seen": state.recipe_book.new = []; return {"ok": true, "changed": true}
	var id := str(request.get("recipe_id", ""))
	if not config.recipes.has(id): return {"ok":false, "reason":"unknown_recipe"}
	if request.type == "discover_recipe":
		if not id in state.recipe_book.discovered:
			state.recipe_book.discovered.append(id)
			state.recipe_book.new.append(id)
		return {"ok":true}
	return {"ok":false, "reason":"unknown_command"}
