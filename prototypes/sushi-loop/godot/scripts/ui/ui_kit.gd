extends RefCounted
## The shared UI kit's tokens and helpers (design/ui-kit/: ui-kit.css, README.md).
## Every shared widget in scripts/ui/ is sized in kit pixels (CSS px of the kit) times
## `unit`, the physical pixels per kit pixel of the screen that places it. The widgets
## set only the look; each screen positions them.
const DIR := "res://assets/ui/kit/"
const INK := Color("592c10")
const WALNUT := Color("633b21")
const CREAM := Color("fff1d3")
const RED := Color("ff5f48")
const SHORT := Color("b84432")
const FOCUS := Color("32636b")
const IN := Color("6fb8ff")
const OUT := Color("6fe08c")
const GRAIN := "res://assets/ui/wood-editor/wood-grain.png"

static var _fonts := {}
static var _textures := {}

## Nunito at a CSS weight, unhinted with subpixel positions like a browser.
static func font(weight := 900) -> Font:
	if not _fonts.has(weight):
		var base: FontFile = load("res://assets/fonts/Nunito.ttf").duplicate()
		base.hinting = TextServer.HINTING_NONE
		base.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER
		var variation := FontVariation.new()
		variation.base_font = base
		variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = variation
	return _fonts[weight]

static func texture(path: String) -> Texture2D:
	if not _textures.has(path): _textures[path] = load(path if path.begins_with("res://") else DIR + path + ".png")
	return _textures[path]

## A flat single-colour icon (tint it with modulate or draw_texture_rect's colour).
static func glyph(name: String) -> Texture2D: return texture("glyphs/" + name)
## Colour art: "currency/cash", "currency/salvage", "bubbles/anchor" ...
static func art(path: String) -> Texture2D: return texture(path)

## Colour art with most of its colour gone, for something not lit yet.
static func faded_art(path: String) -> Texture2D:
	var id := "faded:" + path
	if not _textures.has(id):
		var image := art(path).get_image()
		if image.is_compressed(): image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		image.adjust_bcs(1.0, 1.0, 0.35)
		image.generate_mipmaps()
		_textures[id] = ImageTexture.create_from_image(image)
	return _textures[id]

static func text_width(text: String, px: float, weight := 900) -> float:
	return font(weight).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(px))).x

## Nunito's ascender and descender per em. A browser's line box (line-height: normal) is the
## ascent and descent each rounded to whole CSS px; Godot's own metrics round up, so the kit
## uses these to place text where the HTML kit does.
const ASCENT := 1.0112305
const DESCENT := 0.3530273

## The CSS line box of one line at `kit_px`: [ascent, descent] in kit px.
static func line_box(kit_px: float) -> Vector2:
	return Vector2(round(ASCENT * kit_px), round(DESCENT * kit_px))

## Draw one line of `kit_px` text whose CSS line box is centred on `center_y` (canvas px).
static func draw_text(canvas: CanvasItem, text: String, x: float, center_y: float, kit_px: float, unit: float, color: Color, weight := 900) -> void:
	var line := line_box(kit_px)
	var top := center_y - (line.x + line.y) * unit * 0.5
	canvas.draw_string(font(weight), Vector2(x, top + line.x * unit), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(kit_px * unit)), color)

# ---------------------------------------------------------------- box presets (ui-kit.css)
# Specs for UiBox, in kit px. radius: float or [tl, tr, br, bl]; border: float or [l, t, r, b];
# insets/shadows: [offset_x, offset_y, blur, spread, Color] like CSS box-shadow.

## .ui-panel: the maple card.
static func panel() -> Dictionary:
	return {"radius": 25.0, "fill": Color("ffdda3"), "texture": GRAIN, "texture_width": 440.0, "border": 1.0, "border_color": Color("e3b172"),
		"insets": [[0, 2, 0, 0, Color("fff4d6")]],
		"shadows": [[0, 12, 25, 0, Color("57311635")], [0, 6, 0, 0, Color("af7137")]]}

## .ui-sheet: the maple panel with top corners only, rising from the bottom edge.
static func sheet() -> Dictionary:
	return {"radius": [26.0, 26.0, 0.0, 0.0], "fill": Color("ffdda3"), "texture": GRAIN, "texture_width": 440.0, "border": [1.0, 1.0, 1.0, 0.0], "border_color": Color("e3b172"),
		"insets": [[0, 2, 0, 0, Color("fff4d6")]],
		"shadows": [[0, -6, 18, 0, Color("57311640")]]}

## .ui-catalog: the cream well inside a panel.
static func catalog() -> Dictionary:
	return {"radius": 19.0, "fill": CREAM, "insets": [[0, 2, 4, 0, Color("80542e24")]]}

## .ui-port: blue in, green out (#89).
static func port(inlet: bool) -> Dictionary:
	return {"radius": 4.0, "fill": IN if inlet else OUT, "insets": [[0, -3, 0, 0, Color("3d84cf") if inlet else Color("3aa95a")]]}
