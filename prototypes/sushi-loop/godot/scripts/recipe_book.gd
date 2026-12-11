extends RefCounted
## Pure recipe rules: the catalog and the recipes the restaurant has discovered
## (the dive awards them). Content/balance lives in recipe_catalog.json, never in UI.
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
		state.recipe_book = {"discovered": previously_known, "new": []}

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
	return true

static func command(config: Dictionary, state: Dictionary, request: Dictionary) -> Dictionary:
	var id := str(request.get("recipe_id", ""))
	if not config.recipes.has(id): return {"ok":false, "reason":"unknown_recipe"}
	if request.type == "discover_recipe":
		if not id in state.recipe_book.discovered:
			state.recipe_book.discovered.append(id)
			state.recipe_book.new.append(id)
		return {"ok":true}
	return {"ok":false, "reason":"unknown_command"}
