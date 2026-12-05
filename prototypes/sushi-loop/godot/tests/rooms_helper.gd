extends RefCounted
## Builds guest room games with several filled rooms (#87 tests).
const Session = preload("res://scripts/session.gd")
const Grid = preload("res://scripts/grid/grid.gd")

## Opens, clears and builds guest rooms until there are `count`, filling each if asked.
static func build(session: Session, count: int, fill := true) -> Array:
	session.command({"type": "cheat_cash", "amount": 10000000})
	for dish in Grid.CHEAT_DISHES: session.command({"type": "grid_cheat_make", "dish": dish})
	var order := ["1,3", "0,3", "1,2", "2,2", "0,2", "3,2", "4,3", "1,1", "2,1", "0,1"]
	for key in order:
		if session.room_keys().size() >= count: break
		var cell := Grid.cell(key)
		session.command({"type": "grid_open", "c": cell.x, "r": cell.y})
		while session.snapshot().grid.plots.filter(func(p): return p.key == key)[0].state == "trash":
			if not session.command({"type": "grid_clear", "c": cell.x, "r": cell.y}).ok: break
		session.command({"type": "grid_build", "c": cell.x, "r": cell.y, "kind": "guest"})
	if fill:
		for key in session.room_keys(): session.command({"type": "room_cheat_fill", "room": key})
	return session.room_keys()
