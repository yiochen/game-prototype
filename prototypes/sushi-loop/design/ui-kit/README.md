# Shared UI kit

One HTML reference for every widget the game reuses (user, 2026-12-05: keep the UI consistent across the restaurant, the inventory and new screens). Open `index.html` for the gallery (`gallery.png` is a capture). New previews link `ui-kit.css`, put `class="ui"` on their root and use these classes instead of restyling a widget per screen. The kit sets only the look; each screen positions the widgets. Native screens use the matching Godot owner.

| Widget | Kit class | Native owner (`godot/scripts/`) | Notes |
|---|---|---|---|
| HUD capsule (money pills, Edit, icon-only HUD buttons) | `.ui-hud`, `.ui-hud.icon` | `ui/ui_hud.gd` (draws `assets/ui/wood-editor/hud-cream-*.png` through `wood_skin.gd`) | The approved art, nine-sliced through its plain middle (`nine_patch_margins` 104). Icon-only buttons are the same capsule at its narrowest, not a separate round button. |
| Button | `.ui-btn` + `primary` / `secondary` / `maple` / `walnut` / `link`, `.selected`, `[aria-disabled]`, `.dot` | `game_button.gd` | The native button is the truth; the CSS mirrors it at caption 17 px (weight 850, glyph 1.05×, price icon 1.2×, grain from the face's top-left, dot inside the face). |
| Count badge | `.ui-count` | `ui/ui_count.gd` | `#ff5f48` with a cream ring; `set_value()` pops, swells and shrinks it. |
| New dot | `.ui-dot`, `.dot` on `.ui-hud` / `.ui-btn` | `ui/ui_dot.gd` (`GameButton.dot`, `UiHud.set_dot`, Edit, Shop) | The one dot: 14 px `#ff5f48` in a 2 px cream ring; `shown()` pops it in and out. |
| Motion | | `ui/ui_motion.gd` | Shared timings: `pop`, `vanish`, `bump`, `rise`, `count`, `press`. Every live change and press on a kit widget animates through it. |
| Panel, catalog, close | `.ui-panel`, `.ui-catalog`, `.ui-close` | `ui/ui_box.gd` with `UiKit.panel()` / `catalog()`; `ui/ui_close.gd` | Existing popups still draw through `maple_popup_skin.gd`. |
| Bottom sheet | `.ui-sheet` + `.ui-grab` | `ui/ui_box.gd` with `UiKit.sheet()` | The maple panel with top corners only, a cream catalog inside. |
| Chip | `.ui-chip` (`.short`, `.ok`) | `ui/ui_chip.gd` | A fact on a catalog. |
| Port | `.ui-port.in` / `.out` | `ui/ui_box.gd` with `UiKit.port()` | Blue in, green out (#89). |
| Bar | `.ui-bar.rep` / `.mas` / `.heat` | `ui/ui_bar.gd` | |
| Tip | `.ui-tip` (`.warn`, `.below`) | `ui/ui_tip.gd` | Walnut note with a caret; red for a warning. |
| World bubble | `.ui-bubble` (`.alert`) | `ui/ui_bubble.gd` | The #62 tea bubble's family: cream with a walnut outline, tail centred; contents are colour art. |
| Glyphs | `.ui-glyph.g-*` | `UiKit.glyph(name)` (`assets/ui/kit/glyphs/`) | Flat single-colour masks; they take the text colour. |

**Art.** Glyphs are ImageGen (`source/glyphs-v1.png`, against the wood-editor glyphs in `ref-glyphs.png`); the existing wood-editor glyphs are copied into `glyphs/`, centred on square canvases like the new ones. The pause glyph is plain geometry, drawn by `source/pause_glyph.py`. The colour icons are ONE ImageGen family, generated together so they share one walnut outline width (user, 2026-12-05): `source/icons-v2.png` holds the empty and alert bubbles, the HUD currency (cash notes redrawn from #61's `ref-hud-cash.png`, and the golden salvage bolt, posed from a Blender render of real bolt geometry, `ref-bolt-blender.png` from `assets/expedition/salvage-bolt/bolt.py`) and the bubble contents. `source/slice_icons.py` cuts it with one scale for every item onto 192 px canvases. Superseded: `bubbles-v1`, `bolt-v1`/`v2`, `salvage-v1`. Prompts and reports sit beside them.

**Native.** Every widget has a native owner (table above), sized in kit px times the screen's `unit`. `godot/tools/sync_ui_kit.py` copies the kit art into `godot/assets/ui/kit/` (glyphs as white masks, mipmapped). The UI playground (DEV · UI playground, or `--ui-playground`) shows one live card per variant from `godot/content/ui_playground.json`, titled with the widget's class in code, with buttons that drive its states; every change animates through `ui/ui_motion.gd`. A cell's `compare` list adds static states (pressed, disabled, other content) for the pixel check only. Salvage is a bolt in Godot too: `../../assets/expedition/salvage-bolt/bolt.py` renders the bolt tumbling in Blender and `make_frames.py` reduces it into the 12 dive pickup frames `godot/assets/expedition/kit/gold-00..11.png` (gold-00 is also the dive HUD, Workshop and iris loader icon).

**Pixel check.** `compare/` lays out every cell of `godot/content/ui_playground.json`, then its `compare` states, in one column; `tests/capture_ui_kit.gd` renders the same cells natively at 2 px per kit px. From the repository root, with the built site served:

```
node prototypes/sushi-loop/design/ui-kit/compare/capture.cjs http://localhost:4176/prototypes/sushi-loop/design/ui-kit/compare/ prototypes/sushi-loop/godot/review/ui-kit/html.png
cd prototypes/sushi-loop/godot && python3 tools/test_native.py --script tests/capture_ui_kit.gd --visible --output review/ui-kit && python3 tools/compare_ui_kit.py
```

`review/ui-kit/compare.png` shows HTML | native | difference per cell; `report.md` lists each cell's mean difference and share of pixels off by more than 32. Sizes, positions and colours match; what remains is edge anti-aliasing (text outlines, curved edges), which two renderers never share. Text matches because both sides use the browser's line box (`UiKit.line_box`), unhinted Nunito and grayscale smoothing (`-webkit-font-smoothing: antialiased`).

**Open for Godot.** `currency/cash.png` redraws the #61 HUD cash (`godot/assets/ui/cash.png`) in the family's outline; adopting it natively replaces that approved asset.
