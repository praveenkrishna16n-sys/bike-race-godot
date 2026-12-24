"""Take the rider model's own helmet out of its Head node, which stays as an empty pivot: the game hangs the helmet
made by tools/make_rider.gd there. Their roughness and shading maps go too (shaders/suit.gdshader has its own finish; they
took 8 MB of memory). Then delete the textures no model uses any more. Run last, after dedupe_textures.py.

usage: python3 tools/drop_helmet.py assets/bikes
"""
import os, sys
from dedupe_textures import read_glb, write_glb


def texture_refs(part):
    """Every {"index": n} that points at a texture, anywhere inside a material."""
    for key, value in part.items():
        if isinstance(value, dict):
            if key.endswith("Texture"):
                yield value
            yield from texture_refs(value)


def keep(items, used):
    """The used entries in order, and where each one went."""
    order = sorted(used)
    return [items[i] for i in order], {old: new for new, old in enumerate(order)}


def drop_helmet(path):
    doc, blob = read_glb(path)
    for node in doc["nodes"]:
        if node.get("name") == "Head":
            node.pop("mesh", None)
    doc["meshes"], at = keep(doc["meshes"], {n["mesh"] for n in doc["nodes"] if "mesh" in n})
    for node in doc["nodes"]:
        if "mesh" in node:
            node["mesh"] = at[node["mesh"]]
    parts = [p for m in doc["meshes"] for p in m["primitives"]]
    doc["materials"], at = keep(doc["materials"], {p["material"] for p in parts})
    for p in parts:
        p["material"] = at[p["material"]]
    for m in doc["materials"]:
        m.pop("occlusionTexture", None)
        finish = m["pbrMetallicRoughness"]
        if finish.pop("metallicRoughnessTexture", None):
            finish.update(metallicFactor=0.0, roughnessFactor=0.7)
    refs = [r for m in doc["materials"] for r in texture_refs(m)]
    doc["textures"], at = keep(doc["textures"], {r["index"] for r in refs})
    for r in refs:
        r["index"] = at[r["index"]]
    doc["images"], at = keep(doc["images"], {t["source"] for t in doc["textures"]})
    for t in doc["textures"]:
        t["source"] = at[t["source"]]
    doc["accessors"], at = keep(doc["accessors"], {a for p in parts for a in [p["indices"], *p["attributes"].values()]})
    for p in parts:
        p["indices"] = at[p["indices"]]
        p["attributes"] = {k: at[a] for k, a in p["attributes"].items()}
    doc["bufferViews"], at = keep(doc["bufferViews"], {a["bufferView"] for a in doc["accessors"]})
    for a in doc["accessors"]:
        a["bufferView"] = at[a["bufferView"]]
    packed = b""
    for v in doc["bufferViews"]:
        packed += b"\0" * (-len(packed) % 4)
        start = v.get("byteOffset", 0)
        v["byteOffset"] = len(packed)
        packed += blob[start:start + v["byteLength"]]
    doc["buffers"] = [{"byteLength": len(packed)}]
    write_glb(path, doc, packed)


if __name__ == "__main__":
    folder = sys.argv[1]
    models = [os.path.join(folder, n) for n in sorted(os.listdir(folder)) if n.endswith(".glb")]
    for path in models:
        if os.path.basename(path).startswith("SM_Rider_"):
            drop_helmet(path)
    used = {os.path.basename(i["uri"]) for path in models for i in read_glb(path)[0].get("images", [])}
    textures = os.path.join(folder, "textures")
    for name in sorted(os.listdir(textures)):
        if name.removesuffix(".import") not in used:
            os.remove(os.path.join(textures, name))
    left = {n for n in os.listdir(textures) if not n.endswith(".import")}
    assert left == used, left ^ used
    print(len(left), "textures in use")
