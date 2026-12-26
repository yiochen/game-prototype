#!/usr/bin/env python3
"""Copy the approved #89 Blender room kit into the game's art.

Source: design/guest-room-89-preview/kit/ (blender/room_kit.py renders it with
the catalog camera at 2x, 256 px per cell, catalog frame/root contract).
Writes assets/room/sprites/room-<piece>/static-<D>.png and
assets/room/manifest.json, loaded by scripts/art_book.gd. Rerun after
re-rendering the kit; the PNG bytes are copied unchanged, except that the side
hatches' floor lip becomes its own sprite, room-hatch-lip (tools/hatch_lip.py).
"""
from __future__ import annotations
import hashlib, json, shutil, struct
from pathlib import Path

import hatch_lip

GODOT = Path(__file__).resolve().parents[1]
KIT = GODOT.parent / "design/guest-room-89-preview/kit"
OUT = GODOT / "assets/room"
# Kit pieces the game leaves out: the doormat read as a red carpet (user, #89).
SKIP = {"doormat"}


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as handle:
        handle.seek(16)
        return struct.unpack(">II", handle.read(8))


def main() -> None:
    info = json.loads((KIT / "kit.json").read_text())
    objects = {}
    sprites = OUT / "sprites"
    if sprites.exists():
        shutil.rmtree(sprites)
    sprites.mkdir(parents=True)
    pieces = dict(info["pieces"])
    pieces["hatch-lip"] = pieces["hatch-in"] | {"directions": ["E", "W"]}
    for piece, record in sorted(pieces.items()):
        if piece in SKIP:
            continue
        identity = f"room-{piece}"
        folder = sprites / identity
        folder.mkdir()
        directions = {}
        for direction in record["directions"]:
            source = KIT / f"{piece}-{direction}.png"
            target = folder / f"static-{direction}.png"
            if piece == "hatch-lip":
                hatch_lip.split(KIT / f"hatch-in-{direction}.png", direction, None, target)
            elif piece.startswith("hatch-") and direction in "EW":
                hatch_lip.split(source, direction, target, None)
            else:
                shutil.copyfile(source, target)
            width, height = png_size(target)
            directions[direction] = {
                "image": f"sprites/{identity}/static-{direction}.png", "columns": 1, "rows": 1,
                "atlasSize": [width, height], "rects": [[0, 0, width, height]],
                "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
            }
        objects[identity] = {
            "id": identity, "name": piece.replace("-", " ").capitalize(), "kind": "prop", "footprint": [1, 1],
            "frameSize": record["frameSize"], "root": record["root"], "sourceScale": info["scale"],
            "projection": "top-down-oblique-square-grid", "rootCell": [0.5, 0.5],
            "source": {"script": "design/guest-room-89-preview/blender/room_kit.py", "blend": "design/guest-room-89-preview/blender/room-kit.blend"},
            "clips": {"static": {"id": "static", "frames": 1, "fps": 12, "static": True, "loop": False, "frameOrder": [0], "directions": directions}},
        }
    manifest = {"version": 1, "cellSize": info["cellSize"], "approval": {"issue": 89, "approvedOn": "2026-11-29", "preview": "design/guest-room-89-preview/"},
                "policy": "Exact approved kit bytes, side hatches split from their floor lip; catalog frame/root contract.", "objects": objects}
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
    print(f"{len(objects)} room pieces -> {OUT.relative_to(GODOT)}")


if __name__ == "__main__":
    main()
