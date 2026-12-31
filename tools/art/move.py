"""Animation frames from a single image: slide the legs under the body, squash the wings and fold them down.
The body stays the same in all frames, so nothing jitters. Coordinates refer to a 768 pixel image.
python -I tools/art/move.py <raw folder with comfy/out> <name...>   Result: <name>_m2, _m3 (runners) or _m2.._m4 (flyers)"""
import sys
from PIL import Image, ImageDraw, ImageFilter

MG = (255, 0, 255)
# hip, sole (y), split between front and back leg (x), front shift, back shift
LEGS = {
    "w_run": (440, 640, 405, 130, -130), "p_run": (400, 660, 430, 170, -150), "n_run": (440, 575, 380, 170, -140),
    "d_run": (470, 620, 390, 150, -140), "j_run": (450, 600, 390, 140, -140),
    "f_run": (440, 575, 385, 170, -140),
    # playable characters run to the right: the left leg in the image is the back one
    "murl_run": (490, 615, 385, 90, -110), "gnome_run": (545, 650, 390, 100, -110), "orc_run": (560, 670, 435, 110, -100),
    "human_run": (560, 690, 385, 110, -90), "chick_run": (585, 670, 400, 100, -110),
}
# shoulder line, lowest point, near wing, far wing, back line to close the gap, fill area and colour
WINGS = {
    "n_fly": (408, 620, [(330, 400), (335, 330), (400, 220), (500, 130), (615, 130), (610, 300), (560, 425), (460, 428), (345, 414)],
              [(205, 150), (235, 130), (300, 220), (345, 320), (338, 385), (322, 370), (318, 320), (285, 255), (262, 245), (240, 266), (212, 262)],
              [(325, 392), (350, 416), (460, 428)], [], (0, 0, 0)),
    "w_fly": (400, 670, [(340, 385), (380, 290), (590, 42), (665, 85), (660, 300), (565, 445), (485, 484), (430, 478), (365, 420)],
              [(145, 90), (190, 72), (250, 165), (384, 312), (350, 352), (320, 330), (270, 304), (195, 302)],
              [(322, 332), (400, 385), (495, 475)], [(322, 336), (400, 390), (492, 478), (430, 500), (330, 440)], (250, 250, 250)),
    "p_fly": (400, 670, [(380, 440), (385, 250), (420, 185), (695, 50), (715, 205), (650, 345), (560, 425), (480, 460)],
              [(15, 75), (60, 85), (250, 175), (375, 330), (376, 384), (330, 392), (310, 310), (285, 350), (232, 382), (210, 330)],
              [(325, 392), (420, 402), (490, 458)], [(325, 396), (420, 406), (488, 460), (430, 490), (350, 460)], (74, 40, 8)),
    "d_fly": (395, 650, [(320, 395), (410, 260), (480, 195), (655, 40), (715, 120), (705, 200), (605, 345), (485, 455), (430, 445), (340, 410)],
              [(150, 70), (230, 80), (340, 215), (400, 308), (375, 352), (330, 385), (300, 374), (255, 350), (238, 330)],
              [(300, 370), (380, 398), (492, 505)], [(300, 376), (380, 402), (488, 506), (430, 520), (320, 460)], (46, 26, 6)),
    "j_fly": (390, 700, [(335, 380), (365, 330), (585, 55), (685, 140), (655, 305), (565, 425), (470, 465), (415, 440)],
              [(92, 100), (100, 55), (165, 55), (240, 145), (374, 325), (352, 342), (300, 314), (230, 308), (185, 322), (118, 262)],
              [(325, 336), (400, 382), (482, 470)], [(325, 342), (400, 388), (480, 472), (420, 480), (330, 440)], (226, 18, 2)),
    "f_fly": (405, 670, [(318, 398), (350, 330), (352, 155), (400, 145), (640, 68), (650, 90), (605, 325), (535, 398), (440, 421), (370, 418)],
              [(0, 0), (1, 0), (1, 1)],
              [(300, 398), (370, 414), (450, 426)], [], (0, 0, 0)),
}


def bg(im):
    c = im.getpixel((3, 3))
    return lambda v: max(abs(p - q) for p, q in zip(v, c)) < 60 or min(v[0], v[2]) - v[1] > 55 and v[2] > 70 and v[0] >= v[2] - 12


def load(root, name):
    im = Image.open(f"{root}/comfy/out/{name}_00001_.png").convert("RGB").resize((768, 768), Image.NEAREST)
    f, p = bg(im), im.load()
    o = im.convert("RGBA"); q = o.load()
    pink = "fly" in name and name[0] in "nd"       # keep pink parts of the character: only the background colour counts there
    for y in range(768):
        for x in range(768):
            if f(p[x, y]) and not (pink and p[x, y][1] > 70): q[x, y] = (0, 0, 0, 0)
    z = Image.new("RGBA", o.size); z.paste(o.crop((6, 6, 762, 762)), (6, 6)); return z     # some images have a thin frame


def cut(im, poly):
    m = Image.new("L", im.size); ImageDraw.Draw(m).polygon(poly, fill=255)
    o = Image.new("RGBA", im.size); o.paste(im, (0, 0), m); rest = im.copy(); rest.paste((0, 0, 0, 0), (0, 0), m)
    return o, rest


def save(im, root, name):
    z = Image.new("RGB", im.size, MG); z.paste(im, (0, 0), im); z.save(f"{root}/comfy/out/{name}.png")


def legs(root, name):
    hip, sole, split, front, back = LEGS[name]; im = load(root, name); src = im.load()
    hero = "_" in name and len(name) > 5; steep = 1.7 if hero else 1     # short legs of the playable characters: close earlier
    for n, k in ((2, 1), (3, .5)):
        o = im.copy(); o.paste((0, 0, 0, 0), (0, hip, 768, 768)); q = o.load()
        for x0, x1, dx in ((split, 768, back), (0, split, front)):
            for y in range(hip, 768):
                s = round(dx * k * min(1, steep * (y - hip) / (sole - hip)))
                for x in range(x0, x1):
                    if src[x, y][3] and 0 <= x + s < 768: q[x + s, y] = src[x, y]
        if hero and n == 2:     # the body rises a little while the legs pass
            up = 20; t = Image.new("RGBA", o.size); t.paste(o, (0, 0)); t.paste(o.crop((0, up, 768, hip + 4)), (0, 0)); t.paste(o.crop((0, hip + 4 - up, 768, hip + 4)), (0, hip + 4 - up)); o = t
        save(o, root, f"{name}_m{n}")


def wings(root, name):
    py, low, near, far, line, area, color = WINGS[name]; im = load(root, name)
    w1, body = cut(im, near); w2, body = cut(body, far)
    # leftovers of the wing edges are thinner than 15 pixels: remove them above the shoulder
    a = body.getchannel("A"); thick = a.filter(ImageFilter.MinFilter(15)).filter(ImageFilter.MaxFilter(19))
    thick.paste(255, (0, py - 70, 768, 768)); body.paste((0, 0, 0, 0), (0, 0), thick.point(lambda v: 255 - v))
    d = ImageDraw.Draw(body)
    if area: d.polygon(area, fill=color + (255,))
    d.line(line, fill=(12, 8, 8, 255), width=9)
    for n, k in ((2, .5), (3, -.35), (4, -.62)):
        o = Image.new("RGBA", (768, 768))
        for part, top in ((w2, False), (w1, True)):
            if top: o.alpha_composite(body)
            b = part.getbbox()
            if not b: continue
            c = part.crop(b); up = py - b[1]
            h = min(round(c.height * abs(k)), low - py if k < 0 else 999); c = c.resize((c.width, h), Image.NEAREST)
            over = round((b[3] - py) * abs(k))
            if k > 0: o.alpha_composite(c, (b[0], py + max(0, over) - h if over > 0 else py - round(up * k)))
            else: o.alpha_composite(c.transpose(Image.FLIP_TOP_BOTTOM), (b[0], py - max(0, over)))
        save(o, root, f"{name}_m{n}")


if __name__ == "__main__":
    for name in sys.argv[2:]: (legs if name in LEGS else wings)(sys.argv[1], name)
