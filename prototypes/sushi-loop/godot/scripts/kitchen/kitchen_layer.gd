extends Control
## A picture the kitchen screen paints with its own art (#101): a machine on its
## card, the machine lifted off the card, the ghost of where a drag would land.
## It repaints only when told to, so it holds the textures it drew: ArtBook may
## drop an atlas no frame uses.
var paint: Callable
var held: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw() -> void:
	held.clear()
	if paint.is_valid(): paint.call(self)
