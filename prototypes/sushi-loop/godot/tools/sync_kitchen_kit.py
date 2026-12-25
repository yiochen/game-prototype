#!/usr/bin/env python3
"""Copy the approved #100 kitchen kit into the game's art.

Source: design/kitchen-100-preview/kit/ (blender/kitchen_kit.py renders the room
pieces, blender/render_junctions.py the junction bodies, both at 2x with the
catalog camera). Writes assets/kitchen/sprites/kitchen-<piece>/static-<D>.png and
assets/kitchen/manifest.json, loaded by scripts/art_book.gd, plus
assets/kitchen/junctions.json (the junction deck geometry the view clips to).
Rerun after re-rendering the kit; the PNG bytes are copied unchanged.
"""
from __future__ import annotations
import hashlib, json, shutil, struct
from pathlib import Path

GODOT = Path(__file__).resolve().parents[1]
KIT = GODOT.parent / "design/kitchen-100-preview/kit"
OUT = GODOT / "assets/kitchen"


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as handle:
        handle.seek(16)
        return struct.unpack(">II", handle.read(8))


def record(identity: str, name: str, frame, root, scale, script: str, images: dict[str, Path], sprites: Path) -> dict:
    folder = sprites / identity
    folder.mkdir()
    directions = {}
    for direction, source in images.items():
        target = folder / f"static-{direction}.png"
        shutil.copyfile(source, target)
        width, height = png_size(target)
        directions[direction] = {
            "image": f"sprites/{identity}/static-{direction}.png", "columns": 1, "rows": 1,
            "atlasSize": [width, height], "rects": [[0, 0, width, height]],
            "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
        }
    return {
        "id": identity, "name": name, "kind": "prop", "footprint": [1, 1],
        "frameSize": frame, "root": root, "sourceScale": scale,
        "projection": "top-down-oblique-square-grid", "rootCell": [0.5, 0.5],
        "source": {"script": script},
        "clips": {"static": {"id": "static", "frames": 1, "fps": 12, "static": True, "loop": False, "frameOrder": [0], "directions": directions}},
    }


def main() -> None:
    info = json.loads((KIT / "kit.json").read_text())
    sprites = OUT / "sprites"
    if sprites.exists():
        shutil.rmtree(sprites)
    sprites.mkdir(parents=True)
    objects = {}
    for piece, entry in sorted(info["pieces"].items()):
        identity = f"kitchen-{piece}"
        images = {d: KIT / f"{piece}-{d}.png" for d in entry["directions"]}
        objects[identity] = record(identity, piece.replace("-", " ").capitalize(), entry["frameSize"], entry["root"], info["scale"],
                                   "design/kitchen-100-preview/blender/kitchen_kit.py", images, sprites)
    junctions = json.loads((KIT / "junctions.json").read_text())
    scale = info["scale"]
    frame = [v / scale for v in junctions["frameSize"]]
    root = [v / scale for v in junctions["root"]]
    for shape, entry in sorted(junctions["shapes"].items()):
        identity = f"kitchen-{shape}"
        objects[identity] = record(identity, shape.replace("-", " ").capitalize(), frame, root, scale,
                                   "design/kitchen-100-preview/blender/render_junctions.py", {"S": KIT / "belt" / entry["image"]}, sprites)
    manifest = {"version": 1, "cellSize": info["cellSize"], "approval": {"issue": 100, "approvedOn": "2026-12-19", "preview": "design/kitchen-100-preview/"},
                "policy": "Exact approved kit bytes; catalog frame/root contract.", "objects": objects}
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
    (OUT / "junctions.json").write_text(json.dumps({"disc": junctions["disc"], "links": {k: v["links"] for k, v in junctions["shapes"].items()}}, indent=1) + "\n")
    print(f"{len(objects)} kitchen pieces -> {OUT.relative_to(GODOT)}")


if __name__ == "__main__":
    main()
