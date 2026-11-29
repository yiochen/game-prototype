# Grid view concept

`grid-view.png` is the approved look of the room grid (user, 2026-11-28). The rooms are separate buildings on a pier, with streets between every plot.

- **Simplified buildings.** Each open plot is a closed building with its roof on, and you can't see inside. A guest shop has a blue roof, a red noren and lanterns. A kitchen has a slate roof, a chimney and a roll-up door. The dock is a boathouse with the submarine.
  - Plots that aren't open: locked plots are fenced lots under tarps, a plot being cleared shows trash, and an empty cleared lot has a stake.
  - A room's belts and layout appear only in its active view. Shrinking the real room onto the plot was rejected, because it made the belts too short.
- **Layout is fixed.** The 5×4 grid and its plot positions are authored. The art never changes them.
- **Pipes.** They run under the streets and show as glass strips with plates in them.
- **Room state.** Floating bubbles show it: 🔥 rush ready, 💵 tips, ⚠ dropped plates and ⚓ the dock.

## Provenance

- Generated with sprite-gen `gen`, using `--provider codex --model gpt-5.6-sol` (session `01a223e9-d5ed-79b3-9294-4022b57fc705`).
- The prompt is in `grid-view.prompt.txt`.
- References:
  - Image 1 is the style reference: `../../art-directions/restaurant-concept.png` (sha256 `c3e178a3…1713`).
  - Image 2 is the layout reference: `layout-ref.png` (sha256 `5a0126f2…2ff6`), made by `layout-ref.py`. It uses the IA's mid-game layout: L locked, T trash, G guest, K kitchen, E empty, D dock.
- Rejected alternatives:
  - `rejected-a-one-building.png`: one building with its roof cut away. It lost the 5×4 layout.
  - `rejected-b-cutaway-shops.png`: separate shops with their roofs cut away. The belts were too short and random shops were added.
