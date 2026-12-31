"""Playable characters from the raw images: <name>_run (3 frames), _jump, _duck, _hit in art/, contact sheet <raw folder>/draw/figs.png.
python -I tools/art/build_figs.py <raw folder with comfy/out> <name...>"""
import os, subprocess, sys
from PIL import Image

ROOT = sys.argv[1]; OUT = ROOT + "/comfy/out/"; HERE = os.path.dirname(os.path.abspath(__file__))
HEIGHT = {"run": 48, "jump": 44, "duck": 32, "hit": 42}


def gnome(path):
    """Pink hair is hard to tell from the background: everything pink that is not connected to the border turns purple."""
    im = Image.open(path).convert("RGB"); w, h = im.size; p = im.load(); seen = bytearray(w * h)
    pink = lambda c: min(c[0], c[2]) - c[1] > 40 and c[2] > 60 and c[0] >= c[2] - 12
    todo = [(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)]
    while todo:
        x, y = todo.pop()
        if seen[y * w + x] or not pink(p[x, y]): continue
        seen[y * w + x] = 1
        todo += [(u, v) for u, v in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)) if 0 <= u < w and 0 <= v < h and not seen[v * w + u]]
    # the fringe at the border stays pink and is dropped later
    for y in range(3, h - 3):
        for x in range(3, w - 3):
            if not seen[y * w + x] and pink(p[x, y]) and not any(seen[(y + j) * w + x + i] for i, j in ((3, 0), (-3, 0), (0, 3), (0, -3))):
                l = (p[x, y][0] + p[x, y][1] + p[x, y][2]) / 420; p[x, y] = (round(128 * l), round(74 * l), min(255, round(214 * l)))
    im.save(path)


for k in sys.argv[2:]:
    if k == "gnome":
        for q in HEIGHT: gnome(OUT + f"gnome_{q}_00001_.png")
    subprocess.run([sys.executable, "-I", HERE + "/move.py", ROOT, k + "_run"], check=True)
    if k in ("chick", "orc", "murl"):     # hit: tilted backwards
        t = Image.open(OUT + f"{k}_hit_00001_.png").convert("RGB"); t.rotate(28, fillcolor=t.getpixel((3, 3))).save(OUT + f"{k}_hit_t.png")
    jobs = []
    for q, h in HEIGHT.items():
        tilt = OUT + f"{k}_hit_t.png"
        src = [tilt if q == "hit" and os.path.exists(tilt) else OUT + f"{k}_{q}_00001_.png"] + ([OUT + f"{k}_run_m{i}.png" for i in (2, 3)] if q == "run" else [])
        jobs.append(subprocess.Popen([sys.executable, "-W", "ignore", "-I", HERE + "/sprite.py", f"art/{k}_{q}.png", str(h), "18", *src]))
    for j in jobs: assert j.wait() == 0

z = Image.new("RGBA", (330, 60 * (len(sys.argv) - 1)), (150, 190, 140, 255))
for r, k in enumerate(["", *(a + "_" for a in sys.argv[2:])]):
    x = 4
    for q in HEIGHT: im = Image.open(f"art/{k}{q}.png").convert("RGBA"); z.alpha_composite(im, (x, r * 60 + 56 - im.height)); x += im.width + 6
z.resize((z.width * 3, z.height * 3), Image.NEAREST).save(ROOT + "/draw/figs.png")
