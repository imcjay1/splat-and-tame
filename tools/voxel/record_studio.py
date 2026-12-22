"""Record kit pieces imported by hand in Studio. usage: record_studio.py <dump.json> <sidecar.json>...
dump.json = {packName: [[MeshPart name, MeshId, TextureID], ...]} read from the imported Models."""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import kit

# read and write the kit files once, not once a piece
ents, up, save = kit.all_entries(include_examples=True), kit.load_uploaded(), kit.save_uploaded
real = kit.all_entries, kit.load_uploaded
kit.all_entries, kit.load_uploaded, kit.save_uploaded = (lambda include_examples=False: ents), (lambda: up), (lambda d: None)

dump = json.load(open(sys.argv[1]))
num = lambda s: (re.search(r"(\d+)$", s or "") or [None, None])[1]
bad = []
for sc in sys.argv[2:]:
    side = json.load(open(sc))
    rows = dump.get(side["pack"])
    if rows is None:
        bad.append(f"{side['pack']}: not imported")
        continue
    known = {**side["parts"], **side["textures"]}
    by, tex, seen = {}, {}, set()
    for name, mesh, texture in rows:
        if name not in known and name[-1:].isdigit() and name[:-1] in known and name[:-1] not in seen:
            name = name[:-1]
        seen.add(name)
        if name in side["textures"]:
            tex[name] = num(texture)
        elif name in side["parts"]:
            by.setdefault(side["parts"][name], []).append({"name": name, "meshId": num(mesh), "textureId": num(texture)})
    lost = set(known) - seen
    for kid in side["kits"]:
        want = {n for n, k in side["parts"].items() if k == kid}
        if want & lost or any(not p["meshId"] for p in by.get(kid, [])):
            bad.append(f"{side['pack']}: {kid} incomplete")
            continue
        kit.record_upload(kid, "model", f"studio:{side['pack']}", operation=f"studio-import:{side['pack']}")
        kit.record_upload(kid, "parts", parts=by[kid])
    for n, c in side["textures"].items():
        if not tex.get(n):
            bad.append(f"{side['pack']}: texture {n} missing")
        elif c["kitId"]:
            kit.record_upload(c["kitId"], "image", tex[n], palette=c["palette"], operation="studio-import")
        else:
            kit.record_atlas(c["palette"], tex[n], operation="studio-import")
    print(side["pack"], len(by), "pieces")
save(up)
kit.all_entries, kit.load_uploaded = real
kit.manifest()
print("\n".join(bad) or "all recorded")
