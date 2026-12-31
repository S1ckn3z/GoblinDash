"""Power-up icons, shield bubble and boot flame, drawn pixel by pixel in code. python -I tools/art/power.py [preview.png]"""
import math, sys
from PIL import Image, ImageDraw

C = {"o": (30, 20, 28), "R": (214, 58, 48), "r": (150, 32, 38), "W": (244, 240, 226), "w": (176, 178, 190), "Y": (255, 210, 62),
     "y": (206, 138, 30), "B": (74, 142, 220), "b": (42, 88, 160), "N": (150, 92, 48), "n": (104, 60, 34), "O": (255, 140, 36)}
ICONS = {
"magnet": ((34, 52, 92), """
.WWWW......WWWW.
.WWWw......WWWw.
.RRRr......RRRr.
.RRRr......RRRr.
.RRRr......RRRr.
.RRRr......RRRr.
.RRRr......RRRr.
.RRRRr....RRRRr.
..RRRRr..RRRRr..
..RRRRRRRRRRRr..
...RRRRRRRRRr...
.....RRRRRr....."""),
"shield": ((26, 84, 74), """
..WWWWWWWWWWWW..
..WBBBBBYYYYYw..
..WBBBBBYYYYYw..
..WBBBBBYYYYYw..
..WBBBBBYYYYYw..
..WYYYYYbbbbbw..
..WYYYYYbbbbbw..
..WYYYYYbbbbbw..
...WYYYYbbbbw...
....WYYYbbbw....
.....WYYbbw.....
......Wwww......
.......ww......."""),
"double": ((86, 42, 104), """
.........YYYYY..
........YYYYYYY.
........YYy..YYy
.YY..YY..yy..YYy
.YYy.YYy....YYYy
..YYYYy....YYYy.
...YYy....YYYy..
..YYYYy..YYYy...
.YYyyYYy.YYYYYYY
.YYy.YYy.YYYYYYY
..yy..yy..yyyyyy"""),
"boots": ((112, 44, 30), """
...NNNNNN.......
...NNNNNn.......
...YYYYYy.......
...NNNNNn.......
...NNNNNn.......
...NNNNNNNNN....
...NNNNNNNNNNN..
...NNNNNNNNNNn..
...ooooooooooo..
....OYO..OYO....
....OYO..OYO....
.....O....O....."""),
}
S = 28


def token(ground, art):
    t = Image.new("RGBA", (S, S)); d = ImageDraw.Draw(t)
    d.ellipse((0, 0, S - 1, S - 1), fill=C["o"]); d.ellipse((1, 1, S - 2, S - 2), fill=C["W"]); d.ellipse((3, 3, S - 4, S - 4), fill=ground)
    d.arc((2, 2, S - 3, S - 3), 20, 160, fill=C["w"])
    rows = art.strip("\n").split("\n"); x0, y0 = (S - 16) // 2, (S - len(rows)) // 2
    px = [(x0 + x, y0 + y, C[c]) for y, r in enumerate(rows) for x, c in enumerate(r) if c != "."]
    for x, y, _ in px:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)): t.putpixel((x + dx, y + dy), C["o"] + (255,))
    for x, y, c in px: t.putpixel((x, y), c + (255,))
    return t


power = Image.new("RGBA", (S * 4, S))
for i, (g, a) in enumerate(ICONS.values()): power.paste(token(g, a), (i * S, 0))
power.save("art/power.png")

# Bubble: bright rim, two highlights, hardly any colour inside
W, H = 60, 62; b = Image.new("RGBA", (W, H))
for y in range(H):
    for x in range(W):
        u, v = (x + .5 - W / 2) / (W / 2), (y + .5 - H / 2) / (H / 2); r = math.hypot(u, v)
        if r > 1: continue
        a = 40; col = (120, 220, 255)
        if r > .93: a, col = 235, (190, 244, 255)
        elif r > .84: a, col = 120, (110, 205, 250)
        if .66 < r < .77 and -2.6 < math.atan2(v, u) < -1.9: a, col = 230, (255, 255, 255)
        b.putpixel((x, y), col + (a,))
b.save("art/bubble.png")

# Flame under the boots, three frames
FW, FH = 20, 18; f = Image.new("RGBA", (FW * 3, FH))
for i, lens in enumerate(((13, 16), (17, 12), (15, 14))):
    for k, n in enumerate(lens):
        cx = 5 + k * 10
        for y in range(n):
            half = max(0, round(4 * (1 - y / n) ** .8))
            for x in range(-half, half + 1):
                e = abs(x) / (half + .01); col = C["W"] if e < .35 and y < n * .35 else C["Y"] if e < .6 and y < n * .65 else C["O"] if y < n * .85 else C["R"]
                f.putpixel((i * FW + min(FW - 1, max(0, cx + x)), y), col + (255,))
f.save("art/flame.png")

if len(sys.argv) > 1:
    v = Image.new("RGBA", (800, 300), (236, 190, 110, 255)); x = 10
    for im in (power, b, f):
        k = 5 if im is power else 3; g = im.resize((im.width * k, im.height * k), Image.NEAREST)
        if im is power: v.alpha_composite(g, (10, 10))
        else: v.alpha_composite(g, (x, 100 if im is f else 0) if False else (x, 160 if im is f else 110)); x += g.width + 20
    v.save(sys.argv[1])
