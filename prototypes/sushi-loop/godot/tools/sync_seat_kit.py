#!/usr/bin/env python3
"""Copy the approved #109 seat and belt kits into the game's art.

Source: design/seats-109-preview/kit/ (Blender renders with the catalog camera at
2x, 256 px per cell). Writes:
  assets/seats/sprites/*.png, assets/seats/manifest.json, assets/seats/kit.json
  assets/belt/sprites/*.png,  assets/belt/manifest.json,  assets/belt/kit.json
The manifests register every layer and belt part with scripts/art_book.gd in
the catalog's 128-unit frame/root contract (sourceScale 2). kit.json keeps what
the view composes from them: a seat's layers per facing with their depth rows,
and a belt shape's body, deck, lips and notches per direction, each named by
its ArtBook identity. A belt deck is its own animated object: 24 frames in a
6x4 atlas, its frame order shifted/reversed per direction so the treads run
along the loop. Rerun after re-rendering the kit; PNG bytes are copied unchanged.
"""
from __future__ import annotations
import hashlib, json, shutil, struct
from pathlib import Path

GODOT = Path(__file__).resolve().parents[1]
KIT = GODOT.parent / "design/seats-109-preview/kit"
APPROVAL = {"issue": 109, "approvedOn": "2026-12-16", "preview": "design/seats-109-preview/"}
SCALE = 2  # kit px per catalog unit (256 px a cell vs 128)


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as handle:
        handle.seek(16)
        return struct.unpack(">II", handle.read(8))


def half(values) -> list[float]:
    return [round(float(v) / SCALE, 3) for v in values]


def copy(source: Path, sprites: Path, copied: dict) -> dict:
    if source.name not in copied:
        target = sprites / source.name
        shutil.copyfile(source, target)
        width, height = png_size(target)
        copied[source.name] = {"size": [width, height], "sha256": hashlib.sha256(target.read_bytes()).hexdigest()}
    return copied[source.name]


def still(name: str, info: dict) -> dict:
    width, height = info["size"]
    return {"image": f"sprites/{name}", "columns": 1, "rows": 1, "atlasSize": [width, height],
            "rects": [[0, 0, width, height]], "sha256": info["sha256"]}


def record(identity: str, frame, root, directions: dict, clip: dict | None = None) -> dict:
    action = {"id": "static", "frames": 1, "fps": 12, "static": True, "loop": False, "frameOrder": [0]}
    if clip: action.update(clip)
    action["directions"] = directions
    return {"id": identity, "name": identity, "kind": "prop", "footprint": [1, 1], "frameSize": frame, "root": root,
            "sourceScale": SCALE, "projection": "top-down-oblique-square-grid", "rootCell": [0.5, 0.5],
            "source": {"script": "design/seats-109-preview/blender/", "kit": "design/seats-109-preview/kit/"},
            "clips": {"static": action}}


def reset(folder: Path) -> Path:
    sprites = folder / "sprites"
    if sprites.exists(): shutil.rmtree(sprites)
    sprites.mkdir(parents=True)
    return sprites


def write(folder: Path, objects: dict, kit: dict) -> None:
    manifest = {"version": 1, "cellSize": 128, "approval": APPROVAL,
                "policy": "Exact approved kit bytes; catalog frame/root contract at half the kit's pixels.", "objects": objects}
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
    (folder / "kit.json").write_text(json.dumps(kit, indent=1) + "\n")


def seats() -> int:
    info = json.loads((KIT / "seats.json").read_text())
    folder = GODOT / "assets/seats"
    sprites = reset(folder)
    copied: dict = {}
    objects: dict = {}
    pieces: dict = {}
    for piece, spec in info["pieces"].items():
        frame, root = half(spec["frame"]), half(spec["root"])
        layouts = {}
        for direction, pose in spec["directions"].items():
            layers = []
            for layer in pose["layers"]:
                identity = f"seat-{piece}-{layer['layer']}-{layer['row']}"
                entry = copy(KIT / "seats" / layer["image"], sprites, copied)
                objects.setdefault(identity, record(identity, frame, root, {}))
                objects[identity]["clips"]["static"]["directions"][direction] = still(layer["image"], entry)
                layers.append({"identity": identity, "layer": layer["layer"], "south": layer["south"], "north": layer["north"]})
            layouts[direction] = layers
        pieces[piece] = {"size": spec["size"], "chairs": [c["layer"] for c in spec["chairs"]], "directions": layouts}
    write(folder, objects, {"approval": APPROVAL, "pieces": pieces})
    return len(objects)


def belts() -> int:
    info = json.loads((KIT / "belt.json").read_text())
    folder = GODOT / "assets/belt"
    sprites = reset(folder)
    copied: dict = {}
    objects: dict = {}
    shapes: dict = {}
    frame, root = half(info["frameSize"]), half(info["root"])
    frames, columns = int(info["frames"]), int(info["columns"])
    rows = frames // columns

    def part(identity: str, direction: str, image: str) -> str:
        entry = copy(KIT / "belt" / image, sprites, copied)
        objects.setdefault(identity, record(identity, frame, root, {}))
        objects[identity]["clips"]["static"]["directions"][direction] = still(image, entry)
        return identity

    for shape, directions in info["shapes"].items():
        layout = {}
        for direction, spec in directions.items():
            body = part(f"beltkit-{shape}-body", direction, spec["body"])
            deck = spec["deck"]
            entry = copy(KIT / "belt" / deck["image"], sprites, copied)
            width, height = deck["size"]
            assert entry["size"] == [width * columns, height * rows], (deck["image"], entry["size"])
            order = [((deck["shift"] + (-i if deck["reverse"] else i)) % frames) for i in range(frames)]
            identity = f"beltkit-{shape}-deck"
            objects.setdefault(identity, record(identity, frame, root, {}, {"frames": frames, "fps": info["fps"], "static": False, "loop": True, "frameOrder": list(range(frames))}))
            objects[identity]["clips"]["static"]["directions"][direction] = {
                "image": f"sprites/{deck['image']}", "columns": columns, "rows": rows, "atlasSize": entry["size"], "frames": frames,
                "rects": [[(f % columns) * width, (f // columns) * height, width, height] for f in order],
                "frameSize": half(deck["size"]),
                "root": half([info["root"][0] - deck["at"][0], info["root"][1] - deck["at"][1]]),
                "sha256": entry["sha256"]}
            lips = {name: part(f"beltkit-{shape}-lip-{name}", direction, image) for name, image in spec["lips"].items()}
            notches = {name: part(f"beltkit-{shape}-notch-{name}", direction, image) for name, image in spec["notches"].items()}
            layout[direction] = {"body": body, "deck": identity, "lips": lips, "notches": notches}
        shapes[shape] = layout
    write(folder, objects, {"approval": APPROVAL, "sink_seconds": 0.28, "shapes": shapes})
    return len(objects)


def main() -> None:
    print(f"{seats()} seat layers -> assets/seats; {belts()} belt parts -> assets/belt")


if __name__ == "__main__":
    main()
