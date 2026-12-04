"""Rebuild the demo's CC0 scans and basin. Run from any directory with Pillow, NumPy, SciPy."""
from concurrent.futures import ThreadPoolExecutor
from hashlib import md5
from io import BytesIO
import json
from pathlib import Path
from urllib.request import Request, urlopen

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

PROJECT = Path(__file__).resolve().parents[1]
MATERIAL = PROJECT / "addons" / "mire" / "art"
ART = PROJECT / "demo" / "art"
CACHE = PROJECT / ".godot" / "scan-sources"


def request(url):
    with urlopen(Request(url, headers={"User-Agent": "Blackwater-Godot/1.0"}), timeout=90) as response:
        return response.read()


def payload(file):
    url = file["url"]
    assert url.startswith("https://dl.polyhaven.org/file/ph-assets/")
    path = CACHE / (file["md5"] + Path(url).suffix)
    if not path.exists():
        path.write_bytes(request(url))
    data = path.read_bytes()
    if md5(data).hexdigest() != file["md5"]:
        raise ValueError(f"File checksum mismatch: {url}")
    return data


def manifest(name):
    return json.loads(request("https://api.polyhaven.com/files/" + name))


def ground_scan(name, label, size):
    files = {key.lower(): value for key, value in manifest(name).items()}
    def channel(key):
        return Image.open(BytesIO(payload(files[key][size]["jpg"]))).convert("RGB")
    with ThreadPoolExecutor(4) as pool:
        color, normal, rough, height = pool.map(channel, ("diffuse", "nor_gl", "rough", "displacement"))
    color.save(MATERIAL / (label + ".jpg"), quality=94, subsampling=0)
    packed = Image.merge("RGBA", (normal.getchannel("R"), normal.getchannel("G"),
                                   rough.getchannel("R"), height.getchannel("R")))
    packed.save(MATERIAL / (label + "_surface.png"))
    print("Packed", name, flush=True)


def pack_economy_scans():
    """Bake patch-space micro normals, perceptual luminance and wet roughness."""
    for name, cosine, sine in (("silt", 0.922, 0.387), ("litter", 0.81, -0.586)):
        color = np.asarray(Image.open(MATERIAL / (name + ".jpg")).convert("RGB"), dtype=np.float32) / 255
        surface = np.asarray(Image.open(MATERIAL / (name + "_surface.png")), dtype=np.float32) / 255
        linear = np.where(color <= 0.04045, color / 12.92, ((color + 0.055) / 1.055) ** 2.4)
        luminance = np.sqrt(linear @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32))
        nx, nz = surface[...,0] * 2 - 1, surface[...,1] * 2 - 1
        dry = np.clip(surface[...,2] * 0.72 + 0.19, 0.34, 0.98)
        wet = np.clip(dry * 0.32 + (surface[...,3] - 0.5) * 0.29, 0.095, 0.44)
        channels = np.stack([(cosine*nx+sine*nz)*0.5+0.5, (cosine*nz-sine*nx)*0.5+0.5,
                             luminance, (wet-0.095)/0.345], axis=-1)
        Image.fromarray(np.rint(np.clip(channels,0,1)*255).astype(np.uint8)).save(MATERIAL/(name+"_economy.png"))

        print("Packed economy scan", name, flush=True)


def panorama():
    file = manifest("autumn_forest_03")["hdri"]["4k"]["hdr"]
    (ART / "canopy.hdr").write_bytes(payload(file))
    print("Packed autumn_forest_03", flush=True)


def bark():
    files = {k.lower(): v for k,v in manifest("bark_willow_02").items()}
    for key,label in (("diffuse","willow"),("nor_gl","willow_normal")):
        (ART/(label+".jpg")).write_bytes(payload(files[key]["1k"]["jpg"]))


def leaf_detail():
    rng=np.random.default_rng(714)
    w,h=128,256
    u,v=np.meshgrid(np.linspace(-1,1,w),np.linspace(0,1,h))
    medium=gaussian_filter(rng.normal(size=(h,w)),5)
    grain=rng.normal(size=(h,w))
    vein=np.exp(-np.abs(u-.09*np.sin(v*4))/.026)
    ribs=np.exp(-np.abs(np.sin(np.pi*(v*9.5-abs(u)*.84+u*u*.24)))/.14)*(1-abs(u))
    speck=np.maximum(0,-medium/medium.std()-1.07)
    albedo=.73+.21*vein+.12*ribs+.047*grain+.09*medium/medium.std()-.29*speck
    rgb=np.stack((albedo,albedo*(1-.13*speck),albedo*(1-.28*speck)),axis=-1)
    Image.fromarray(np.uint8(np.clip(rgb,0,1)*255)).save(ART/"leaf_detail.jpg",quality=94)


def timber(name):
    files = {key.lower(): value for key,value in manifest(name).items()}
    file = files["gltf"]["1k"]["gltf"]
    directory = CACHE / name
    directory.mkdir(exist_ok=True)
    for rel, part in file["include"].items():
        dest = (directory / rel).resolve()
        if not dest.is_relative_to(directory):
            raise ValueError(rel)
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(payload(part))
    (directory / "model.gltf").write_bytes(payload(file))
    if name == "fern_02":
        # The upstream glTF requests MASK, but embeds an RGB-only diffuse atlas.
        gltf = json.loads((directory / "model.gltf").read_bytes())
        base_index = gltf["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        uri = gltf["images"][gltf["textures"][base_index]["source"]]["uri"]
        leaf = Image.open(directory / uri).convert("RGBA")
        alpha = Image.open(BytesIO(payload(files["alpha"]["1k"]["png"]))).convert("L")
        leaf.putalpha(alpha)
        leaf.save(directory / uri, format="PNG")
    print("Prepared", name, flush=True)


def basin():
    # RG stores a linearly filterable, unsigned 16-bit elevation over 48 metres.
    rng = np.random.default_rng(2261)
    n = 1024
    axis = ((np.arange(n) + .5) / n - .5) * 48
    x, z = np.meshgrid(axis, axis)
    def noise(sigma):
        field = gaussian_filter(rng.normal(size=(n, n)), sigma=sigma, mode="wrap")
        return field / field.std()
    large, medium, small, grit = [noise(s) for s in (33, 10, 3.8, 1.2)]
    center = .62 + 1.25*np.sin(.36*z + .22) + .54*np.sin(.69*z) + .14*z
    d = np.abs(x - center + .22*large + .08*medium)
    width = 1.05 + .26*np.sin(.60*z + .8) + .16*large
    shore = np.clip((d-width+.72) / 2.16, 0, 1)
    shore = shore*shore*(3-2*shore)
    h = -.175 + .39*shore + .055*large + .026*medium + .014*small + .004*grit
    # A low, widening shoal beside the central runnel holds the boot trail.
    shoal = np.exp(-((x+.75)/1.5)**2 - ((z-.75)/2.4)**2)
    h = h*(1-.84*shoal) + (.037 + .022*medium + .014*small)*.84*shoal
    h -= .096*np.exp(-((x+.96)/.96)**2-((z-1.28)/1.65)**2)
    feeder = z - (1.38 + .43*x + .15*np.sin(4.1*x))
    h -= .095*np.exp(-(feeder/.20)**2-((x+.44)/1.30)**4)
    h += np.maximum(d-4., 0)*.028
    code = np.round(np.clip((h + .5)/1.6, 0, 1)*65535).astype(np.uint16)
    litter = np.clip(.47 + .16*large + .14*medium + .07*small, 0, 1)
    cover = np.clip(.52 + .16*noise(18) + .13*noise(5) + .08*noise(1.4), 0, 1)
    data = np.stack((code >> 8, code & 255, np.rint(litter*255), np.rint(cover*255)), axis=-1)
    Image.fromarray(data.astype("uint8")).save(ART / "basin.png")


def duckweed():
    # One repeated square is 22 cm across. Each frond has a pale vein and a younger daughter.
    from PIL import ImageDraw
    from math import cos, sin
    rng = np.random.default_rng(592)
    side = 1024
    mask = Image.new("RGBA", (side, side))
    draw = ImageDraw.Draw(mask)
    for i in range(530):
        x, y = rng.uniform(0, side, 2)
        a, size = rng.uniform(0, 6.28), rng.uniform(5, 12)
        tone = int(rng.uniform(62, 200))
        for ox in (-side, 0, side):
            for oy in (-side, 0, side):
                if not (-28 < x+ox < side+28 and -28 < y+oy < side+28):
                    continue
                for j, (cx, cy, angle, r) in enumerate(((x+ox, y+oy, a, size),
                        (x+ox+cos(a)*size*.83, y+oy+sin(a)*size*.83, a+.84, size*.72))):
                    pts = []
                    for t in np.linspace(0, np.pi*2, 16, endpoint=False):
                        u, v = r*cos(t), r*.60*sin(t)*(1-.16*cos(t))
                        pts.append((cx+u*cos(angle)-v*sin(angle), cy+u*sin(angle)+v*cos(angle)))
                    draw.polygon(pts, fill=(tone, min(255, tone+22+j*17), 49+j*9, 254))
                    draw.line([(cx,cy),(cx+.65*r*cos(angle),cy+.65*r*sin(angle))],
                              fill=(min(tone+34,255),min(tone+49,255),89,255), width=1)
    mask.resize((512,512),Image.Resampling.LANCZOS).save(MATERIAL / "duckweed.png")


def wind():
    rng = np.random.default_rng(1285)
    white = rng.normal(size=(512,512))
    fine = gaussian_filter(white,(1.8,6.2), mode="wrap")
    broad = gaussian_filter(white,(6,17), mode="wrap")
    height = fine/fine.std()*.35 + broad/broad.std()
    dx = (np.roll(height,-1,1)-np.roll(height,1,1))*.5
    dz = (np.roll(height,-1,0)-np.roll(height,1,0))*.5
    cloud = gaussian_filter(rng.normal(size=(512,512)),11,mode="wrap")
    rgb = np.stack((.5 + .14*dx/dx.std(),.5 + .14*dz/dz.std(),.5+.16*cloud/cloud.std()),axis=-1)
    Image.fromarray(np.uint8(np.clip(rgb,0,1)*255)).save(MATERIAL/"breeze.png")


if __name__ == "__main__":
    for folder in (CACHE, MATERIAL, ART):
        folder.mkdir(parents=True, exist_ok=True)
    basin()
    duckweed()
    wind()
    leaf_detail()
    jobs = [(ground_scan, ("brown_mud_02", "silt", "2k")),
            (ground_scan, ("mud_forest", "litter", "2k")),
            (panorama, ()), (bark, ()), (timber, ("tree_stump_01",)), (timber, ("dead_tree_trunk_02",)),
            (timber, ("fern_02",))]
    with ThreadPoolExecutor(5) as pool:
        for future in [pool.submit(fn, *args) for fn, args in jobs]:
            future.result()
    pack_economy_scans()
