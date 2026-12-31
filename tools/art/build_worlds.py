"""Turn the raw images of the worlds into game art and build one contact sheet per world.
python -I tools/art/build_worlds.py <raw folder with comfy/out> <letter...>   Result: art/<letter>_*.png, contact sheet <raw folder>/draw/w_<letter>.png"""
import os, subprocess, sys
from PIL import Image

ROOT = sys.argv[1]; OUT = ROOT + "/comfy/out/"
# n = night elf forest, w = snow, p = plague lands, d = desert, j = jungle, f = fire lands
# Haze: far (colour, share), mid (colour, share, saturation), ground (colour, share, saturation).
# The background is lighter and paler than the characters, so obstacles stand out.
TONE = {
    "n": (((132, 128, 190), .22), ((136, 150, 200), .42, .75), ((52, 70, 92), .3, .7)),
    "w": (((206, 224, 240), .25), ((214, 228, 242), .42, .75), ((150, 176, 204), .25, .7)),
    "p": (((196, 160, 110), .22), ((206, 176, 130), .42, .75), ((90, 72, 52), .3, .7)),
    "d": (((250, 226, 170), .22), ((250, 224, 164), .42, .75), ((190, 130, 70), .3, .7)),
    "j": (((190, 226, 190), .25), ((186, 222, 186), .44, .75), ((74, 82, 46), .3, .7)),
    "f": (((150, 70, 50), .2), ((186, 112, 92), .5, .75), ((58, 38, 40), .3, .75)),
}
# height and number of colours of the sprites
SIZE = {"s1": (30, 16), "s2": (41, 18), "run": (38, 18), "fly": (48, 18), "mark": (94, 18)}
OVER = {}
# Brighten or tint sprites that get lost in the background (factors for red, green, blue); dark outlines stay
TINT = {"n_run": (2.1, 1.9, 1.7), "w_run": (.8, .9, 1), "w_fly": (.86, .93, 1), "p_run": (1.2, 1.25, 1.15)}
GT = {}


def raw(k, part): return OUT + f"{k}_{part}_00001_.png"


def quant(im, n): return im.convert("RGB").quantize(n, method=Image.Quantize.MAXCOVERAGE, dither=Image.Dither.NONE).convert("RGB")


def layer(src, h, col, mix, sat, colors, keep=0):
    im = Image.open(src).convert("RGB").resize((640, h), Image.NEAREST); a = im.load()
    o = Image.new("RGBA", im.size); c = o.load()
    c0 = a[320, 2]      # the background varies between pink and magenta
    def near(v): return max(abs(p - q) for p, q in zip(v, c0)) < 60
    def key(x, y): r, g, b = a[x, y]; return near(a[x, y]) or min(r, b) - g > 50 and b > 70 and abs(r - b) < 90 and r > 150
    mask = [[key(x, y) for x in range(640)] for y in range(h)]
    # only magenta connected to the top counts: purple plants stay
    out = [[False] * 640 for _ in range(h)]; todo = [(x, 0) for x in range(640) if mask[0][x]]
    for x, y in todo: out[y][x] = True
    while todo:
        x, y = todo.pop()
        for u, v in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= u < 640 and 0 <= v < h and mask[v][u] and not out[v][u]: out[v][u] = True; todo.append((u, v))
    for y in range(h):
        for x in range(640):
            r, g, b = a[x, y]
            if out[y][x] or near((r, g, b)) or (keep < 1 and mask[y][x]): continue
            edge = any(0 <= x + i < 640 and 0 <= y + j < h and out[y + j][x + i] for i in (-1, 0, 1) for j in (-1, 0, 1))
            if edge and min(r, b) - g > 25: continue
            l = .3 * r + .59 * g + .11 * b
            c[x, y] = tuple(max(0, min(255, round((l + (q - l) * sat) * (1 - mix) + t * mix))) for q, t in zip((r, g, b), col)) + (255,)
    al = o.getchannel("A"); z = Image.new("RGBA", o.size); z.paste(quant(o, colors), (0, 0), al)
    return z.crop(z.getbbox())


def build(k):
    here = os.path.dirname(os.path.abspath(__file__)); far, mid, ground = TONE[k]
    f = Image.open(raw(k, "far")).convert("RGB").resize((640, 280), Image.NEAREST)
    quant(Image.blend(f, Image.new("RGB", f.size, far[0]), far[1]), 40).save(f"art/{k}_far.png", optimize=True)
    layer(raw(k, "mid"), 240, *mid, 40, k == "n").save(f"art/{k}_mid.png", optimize=True)
    g = layer(raw(k, "ground"), 160, *ground, 32, k == "n"); al = g.getchannel("A").load()
    # find the solid upper edge; in the game it sits on row 235, grass and mushrooms rise above it
    top = next(y for y in range(g.height) if sum(1 for x in range(640) if al[x, y]) > 620)
    g.crop((0, 0, 640, min(g.height, top + 45))).save(f"art/{k}_ground.png", optimize=True); GT[k] = 235 - top
    jobs = []
    for part, (h, n) in {**SIZE, **OVER.get(k, {})}.items():
        src = [raw(k, part)]
        if part == "run": src += [p for p in (OUT + f"{k}_run_m{i}.png" for i in (2, 3)) if os.path.exists(p)]
        if part == "fly": src += [p for p in (OUT + f"{k}_fly_m{i}.png" for i in (2, 3, 4)) if os.path.exists(p)]
        jobs.append(subprocess.Popen([sys.executable, "-W", "ignore", "-I", here + "/sprite.py", f"art/{k}_{part}.png", str(h), str(n), *src]))
    for j in jobs: assert j.wait() == 0
    for n, f in TINT.items():
        if n[0] != k: continue
        t = Image.open(f"art/{n}.png"); p = t.load()
        for y in range(t.height):
            for x in range(t.width):
                c = p[x, y]
                if c[3] and max(c[:3]) > 40: p[x, y] = tuple(min(255, round(u * v)) for u, v in zip(c, f)) + (255,)
        t.save(f"art/{n}.png")
    if k == "f":     # black sprites on a dark background: lift the areas, keep the outline
        for n in ("s1", "s2", "run", "fly"):
            t = Image.open(f"art/f_{n}.png"); p = t.load()
            for y in range(t.height):
                for x in range(t.width):
                    c = p[x, y]
                    if c[3] and 18 < max(c[:3]) < 90 and max(c[:3]) - min(c[:3]) < 30: p[x, y] = (c[0] + 44, c[1] + 40, c[2] + 56, 255)
            t.save(f"art/f_{n}.png")
    # the landmark is far away: move it into the haze
    t = Image.open(f"art/{k}_mark.png"); p = t.load()
    for y in range(t.height):
        for x in range(t.width):
            r, g, b, a = p[x, y]
            if a: p[x, y] = tuple(round(u * .65 + v * .35) for u, v in zip((r, g, b), mid[0])) + (255,)
    t.save(f"art/{k}_mark.png")


def preview(k):
    def img(n): return Image.open(f"art/{n}.png").convert("RGBA")
    z = Image.new("RGBA", (640, 280)); z.paste(img(k + "_far").crop((0, 30, 640, 280)), (0, 0))
    t, m, g = img(k + "_mark"), img(k + "_mid"), img(k + "_ground")
    z.alpha_composite(t, (470, 152 - t.height)); z.alpha_composite(m, (0, 236 - m.height)); z.alpha_composite(g, (0, GT[k]))
    def sp(n, cells, i, cx, by):
        s = img(n); w = s.width // cells; z.alpha_composite(s.crop((i * w, 0, i * w + w, s.height)), (round(cx - w / 2), by - s.height))
    sp("run", 3, 0, 80, 242); sp(k + "_s1", 1, 0, 170, 243); sp(k + "_s2", 1, 0, 240, 243)
    n = 3 if os.path.exists(OUT + f"{k}_run_m3.png") else 1
    for i in range(n): sp(k + "_run", n, i, 320 + i * 62, 242)
    n = 4 if os.path.exists(OUT + f"{k}_fly_m4.png") else 1
    for i in range(n): sp(k + "_fly", n, i, 455 + i * 52, 200)
    os.makedirs(ROOT + "/draw", exist_ok=True); z.resize((1280, 560), Image.NEAREST).save(ROOT + f"/draw/w_{k}.png")
    print(k, "midTop", 236 - m.height, "groundTop", GT[k], "ground", g.size, "mark", t.size)


if __name__ == "__main__":
    for k in sys.argv[2:]: build(k); preview(k)
