"""Export The Sweatshop 3D models for Roblox Studio's 3D Importer.

Runs one of the ORIGINAL build scripts from the sweatshop-3d repo (dev/blender/build_*.py) without
touching it: the source is read, its hard-coded Linux paths and its lightmap bake / glTF export lines
are patched in memory only, and the resulting scene is post-processed here:

  * one .glb per Roblox asset (decor: "car_3", "piano_0", ... ; desk: "Desk")
  * every asset is split by material, and each piece is named after its material ("gold", "chrome",
    "spin_gold" for parts that move), so the game can colour it from Config.MeshMaterials
  * any piece over 19,000 triangles is cut in half (repeatedly) so nothing hits Roblox's 20k limit
  * plain glTF: no meshopt / Draco compression (the GLBs in the repo's assets/ folder are meshopt
    compressed, which Roblox cannot read)
  * game units are metres; in Studio the game scales each asset to fit its slot, so scale is not critical

Usage (Windows, from a terminal):
  "C:\\Program Files\\Blender Foundation\\Blender 4.2\\blender.exe" -b -P tools\\blender\\export_roblox.py -- ^
      --repo C:\\path\\to\\sweatshop-3d --kind decor --out C:\\path\\to\\roblox_export

  --kind decor  -> 41 penthouse items  (from dev/blender/build_decor.py)
  --kind desk   -> office desk + chair (from dev/blender/build_desk.py)

Then in Studio: Import 3D (File menu or Home / Avatar tab), select all the .glb files from the output folder, and move
the imported Models into ReplicatedStorage > Assets (create the folder). Model names must stay as exported.
"""
import argparse
import os
import re
import sys

sys.dont_write_bytecode = True  # never leave __pycache__ folders in your repo

import bpy  # noqa: E402  (import bpy first: bmesh needs it when run as a module)
import bmesh

MAX_TRIS = 19000
MOTION = ("spin", "bob", "swim")


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True, help="path to your sweatshop-3d checkout (read only)")
    ap.add_argument("--kind", choices=["decor", "desk"], default="decor")
    ap.add_argument("--out", required=True, help="folder for the exported .glb files")
    return ap.parse_args(argv)


def run_original(repo, kind, out):
    """exec() the original build script with its paths, bakes and exports neutralised (in memory only)."""
    blender_dir = os.path.join(repo, "dev", "blender")
    script = os.path.join(blender_dir, f"build_{kind}.py")
    src = open(script, encoding="utf-8").read()
    src = src.replace("'/home/claude/blend/out'", repr(os.path.join(out, "_scratch")))
    src = src.replace("'/home/claude/blend'", repr(blender_dir))
    # skip the lightmap bake (Roblox lights everything itself) and the original compressed export
    src = re.sub(r"\bbake_into\(", "_noop(", src)
    src = re.sub(r"\bsave_float\(", "_noop(", src)
    src = src.replace("bpy.ops.export_scene.gltf(", "_noop(")
    os.makedirs(os.path.join(out, "_scratch"), exist_ok=True)
    os.environ.setdefault("SAMPLES", "1")
    os.environ.setdefault("RES", "64")
    g = {"__name__": "__main__", "__file__": script, "_noop": lambda *a, **k: None}
    try:
        exec(compile(src, script, "exec"), g)
    except SystemExit:
        pass


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def split_half(obj):
    """Split a mesh object into two along its longest axis (by face centre). Returns both halves."""
    me = obj.data
    xs = [p.center for p in me.polygons]
    lo = [min(c[i] for c in xs) for i in range(3)]
    hi = [max(c[i] for c in xs) for i in range(3)]
    axis = max(range(3), key=lambda i: hi[i] - lo[i])
    vals = sorted(c[axis] for c in xs)
    cut = vals[len(vals) // 2]
    other = obj.copy()
    other.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(other)
    for o, keep_low in ((obj, True), (other, False)):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        kill = [f for f in bm.faces if (f.calc_center_median()[axis] < cut) != keep_low]
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(o.data)
        bm.free()
    return [obj, other]


def enforce_limit(objs):
    out, todo = [], list(objs)
    while todo:
        o = todo.pop()
        if tri_count(o) > MAX_TRIS and len(o.data.polygons) > 1:
            print(f"  splitting {o.name} ({tri_count(o)} tris)")
            todo.extend(split_half(o))
        else:
            out.append(o)
    return out


def separate_by_material(obj, prefix):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if len(obj.data.materials) > 1:
        bpy.ops.mesh.separate(type="MATERIAL")
    pieces = [o for o in bpy.context.selected_objects]
    for p in pieces:
        mat = p.data.materials[p.data.polygons[0].material_index].name if p.data.polygons and p.data.materials else "part"
        p.name = f"{prefix}{mat}"
        p.data.name = p.name  # some importer versions name MeshParts after the mesh, not the node
    return pieces


def group_assets(kind):
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    groups = {}
    if kind == "decor":
        for o in meshes:
            m = re.match(r"^([a-z]+_\d)(?:__(\w+))?", o.name)
            if not m:
                continue
            groups.setdefault(m.group(1), []).append((o, m.group(2) or ""))
    else:
        for o in meshes:
            if o.name.split(".")[0] in ("desk", "chair"):
                groups.setdefault("Desk", []).append((o, ""))
    return groups


def export_asset(name, members, out):
    pieces = []
    for obj, motion in members:
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        prefix = f"{motion}_" if motion in MOTION else ""
        pieces += separate_by_material(obj, prefix)
    pieces = enforce_limit(pieces)
    bpy.ops.object.select_all(action="DESELECT")
    for p in pieces:
        p.select_set(True)
    path = os.path.join(out, f"{name}.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_normals=True,
                              export_texcoords=True, export_materials="EXPORT", export_yup=True, export_apply=True)
    tris = sum(tri_count(p) for p in pieces)
    print(f"exported {name}: {len(pieces)} parts, {tris} tris -> {path}", flush=True)


def main():
    a = parse_args()
    out = os.path.abspath(a.out)
    os.makedirs(out, exist_ok=True)
    os.environ["PREVIEW"] = "1"  # build_decor.py stops before its own export when PREVIEW is set
    run_original(os.path.abspath(a.repo), a.kind, out)
    groups = group_assets(a.kind)
    if not groups:
        print("No assets found: did the build script run? Check the messages above.")
        return
    for name in sorted(groups):
        export_asset(name, groups[name], out)
    print(f"done: {len(groups)} assets in {out}")


main()
