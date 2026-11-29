"""Move the images embedded in each GLB into one shared folder, one file per unique image, capped at
MAX px. The six riders and the wheel pairs carry the same textures, so Godot then imports (and the
export ships) each texture once. Rewrites the GLBs in place; run once after copying fresh models in.

usage: python3 tools/dedupe_textures.py assets/bikes
"""
import hashlib, json, os, struct, subprocess, sys

MAX = 512


def read_glb(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF", path
    n = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + n])
    rest = data[20 + n:]
    blob = rest[8:8 + struct.unpack("<I", rest[:4])[0]] if rest else b""
    return doc, blob


def write_glb(path, doc, blob):
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    blob += b"\0" * (-len(blob) % 4)
    total = 12 + 8 + len(js) + 8 + len(blob)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<I4s", len(js), b"JSON") + js)
        f.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def dedupe(path, tex_dir):
    doc, blob = read_glb(path)
    views = doc.get("bufferViews", [])
    image_views = set()
    for img in doc.get("images", []):
        if "bufferView" not in img:
            continue
        vi = img.pop("bufferView")
        v = views[vi]
        image_views.add(vi)
        raw = blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        ext = ".jpg" if img.pop("mimeType", "image/png") == "image/jpeg" else ".png"
        name = hashlib.md5(raw).hexdigest()[:16] + ext
        out = os.path.join(tex_dir, name)
        if not os.path.exists(out):
            open(out, "wb").write(raw)
            subprocess.run(["sips", "-Z", str(MAX), out], check=True, capture_output=True)  # only ever shrinks
        img["uri"] = os.path.relpath(out, os.path.dirname(path))
    # Drop the image bytes from the binary chunk and renumber the views that remain.
    new_index, new_views, new_blob = {}, [], b""
    for i, v in enumerate(views):
        if i in image_views:
            continue
        start = v.get("byteOffset", 0)
        new_blob += b"\0" * (-len(new_blob) % 4)
        nv = dict(v, byteOffset=len(new_blob))
        new_blob += blob[start:start + v["byteLength"]]
        new_index[i] = len(new_views)
        new_views.append(nv)
    for acc in doc.get("accessors", []):
        assert "sparse" not in acc, "sparse accessors not handled"
        if "bufferView" in acc:
            acc["bufferView"] = new_index[acc["bufferView"]]
    doc["bufferViews"] = new_views
    doc["buffers"] = [{"byteLength": len(new_blob)}]
    write_glb(path, doc, new_blob)


if __name__ == "__main__":
    folder = sys.argv[1]
    tex_dir = os.path.join(folder, "textures")
    os.makedirs(tex_dir, exist_ok=True)
    for name in sorted(os.listdir(folder)):
        if name.endswith(".glb"):
            dedupe(os.path.join(folder, name), tex_dir)
    # Self-check: every rewritten GLB still parses and every image it names exists.
    for name in sorted(os.listdir(folder)):
        if name.endswith(".glb"):
            doc, _ = read_glb(os.path.join(folder, name))
            for img in doc.get("images", []):
                assert os.path.exists(os.path.join(folder, img["uri"])), (name, img)
    print(len(os.listdir(tex_dir)), "unique textures")
