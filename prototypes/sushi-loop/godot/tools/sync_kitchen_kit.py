#!/usr/bin/env python3
"""Copy the approved #100 kitchen, #101 Join, #103 Bin, #104-#106 station and #94 Plater kits into the game's art.

Source: design/kitchen-100-preview/kit/ (blender/kitchen_kit.py renders the room
pieces, blender/render_junctions.py the junction bodies, both at 2x with the
catalog camera), design/kitchen-103-preview/kit/ (blender/bin_kit.py),
design/kitchen-104-preview/kit/ (blender/stations_kit.py), design/plater-94-preview/kit/
(blender/plater_kit.py: the domes, coloured plates and paper) and design/kitchen-101-preview/kit/ (blender/join_kit.py: the
Join's pieces, plate layers and the ruined plate). Writes assets/kitchen/sprites/kitchen-<piece>/static-<D>.png and
assets/kitchen/manifest.json, loaded by scripts/art_book.gd, plus
assets/kitchen/junctions.json (the junction deck geometry the view clips to) and
assets/kitchen/join.json (plate layer heights, the ring's corner and cover lift).
Rerun after re-rendering the kit; the PNG bytes are copied unchanged, except that
the side hatches' floor lip becomes its own sprite, kitchen-hatch-lip
(tools/hatch_lip.py).
"""
from __future__ import annotations
import hashlib, json, shutil, struct
from pathlib import Path

import hatch_lip

GODOT = Path(__file__).resolve().parents[1]
KIT = GODOT.parent / "design/kitchen-100-preview/kit"
JOIN_KIT = GODOT.parent / "design/kitchen-101-preview/kit"
BIN_KIT = GODOT.parent / "design/kitchen-103-preview/kit"
STATION_KIT = GODOT.parent / "design/kitchen-104-preview/kit"
PLATER_KIT = GODOT.parent / "design/plater-94-preview/kit"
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
        if identity == "kitchen-hatch-lip":
            hatch_lip.split(source, direction, None, target)
        elif identity.startswith("kitchen-hatch-") and direction in "EW":
            hatch_lip.split(source, direction, target, None)
        else:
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
    join = json.loads((JOIN_KIT / "kit.json").read_text())
    bin_kit = json.loads((BIN_KIT / "kit.json").read_text())
    stations = json.loads((STATION_KIT / "kit.json").read_text())
    plater = json.loads((PLATER_KIT / "kit.json").read_text())
    if not plater["cellSize"] == join["cellSize"] == bin_kit["cellSize"] == stations["cellSize"] == info["cellSize"]:
        raise SystemExit("The kits must share one cell size.")
    # Food rides on #94's paper now, not on the #101 and #104 white plates.
    replaced = {"stack-plate"} | {piece.replace("paper-", "plate-") for piece in plater["pieces"] if piece.startswith("paper-")}
    for kit, source, script in ((KIT, info, "design/kitchen-100-preview/blender/kitchen_kit.py"),
                                (JOIN_KIT, join, "design/kitchen-101-preview/blender/join_kit.py"),
                                (BIN_KIT, bin_kit, "design/kitchen-103-preview/blender/bin_kit.py"),
                                (STATION_KIT, stations, "design/kitchen-104-preview/blender/stations_kit.py"),
                                (PLATER_KIT, plater, "design/plater-94-preview/blender/plater_kit.py")):
        for piece, entry in sorted(source["pieces"].items()):
            if source is not plater and piece in replaced:
                continue
            identity = f"kitchen-{piece}"
            images = {d: kit / f"{piece}-{d}.png" for d in entry["directions"]}
            objects[identity] = record(identity, piece.replace("-", " ").capitalize(), entry["frameSize"], entry["root"], source["scale"],
                                       script, images, sprites)
    hatch = info["pieces"]["hatch-in"]
    objects["kitchen-hatch-lip"] = record("kitchen-hatch-lip", "Hatch lip", hatch["frameSize"], hatch["root"], info["scale"],
                                          "design/kitchen-100-preview/blender/kitchen_kit.py", {d: KIT / f"hatch-in-{d}.png" for d in "EW"}, sprites)
    junctions = json.loads((KIT / "junctions.json").read_text())
    scale = info["scale"]
    frame = [v / scale for v in junctions["frameSize"]]
    root = [v / scale for v in junctions["root"]]
    for shape, entry in sorted(junctions["shapes"].items()):
        identity = f"kitchen-{shape}"
        objects[identity] = record(identity, shape.replace("-", " ").capitalize(), frame, root, scale,
                                   "design/kitchen-100-preview/blender/render_junctions.py", {"S": KIT / "belt" / entry["image"]}, sprites)
    manifest = {"version": 1, "cellSize": info["cellSize"], "approval": [
        {"issue": 100, "approvedOn": "2026-12-19", "preview": "design/kitchen-100-preview/"},
        {"issue": 101, "approvedOn": "2026-12-25", "preview": "design/kitchen-101-preview/"},
        {"issue": 103, "approvedOn": "2026-12-25", "preview": "design/kitchen-103-preview/"},
        *({"issue": issue, "approvedOn": "2026-12-26", "preview": "design/kitchen-104-preview/"} for issue in (104, 105, 106)),
        {"issue": 94, "approvedOn": "2026-12-27", "preview": "design/plater-94-preview/"}],
                "policy": "Exact approved kit bytes, side hatches split from their floor lip; catalog frame/root contract.", "objects": objects}
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
    (OUT / "junctions.json").write_text(json.dumps({"disc": junctions["disc"], "links": {k: v["links"] for k, v in junctions["shapes"].items()}}, indent=1) + "\n")
    join["heights"].update(stations["heights"])
    join["heights"].update(plater["heights"])
    (OUT / "join.json").write_text(json.dumps({key: join[key] for key in ("heights", "frameCorner", "coverLift")}, indent=1) + "\n")
    print(f"{len(objects)} kitchen pieces -> {OUT.relative_to(GODOT)}")


if __name__ == "__main__":
    main()
