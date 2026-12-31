"""Colour variants of the goblin: recolour skin (green) and clothes (red, brown) separately, keep the outline.
python -I tools/art/skins.py [preview.png]"""
import colorsys, sys
from PIL import Image

POSES = ("run", "jump", "duck", "hit")
# Skin and clothes: hue (0 to 360), saturation factor, brightness factor. None = unchanged
SKINS = {
    "frost": ((205, .75, 1.15), (225, .7, 1.1)),
    "ember": ((8, 1.1, 1.05), (32, .55, .6)),
    "shadow": ((275, .6, .8), (300, .45, .55)),
    "ghost": ((165, .28, 1.35), (190, .3, 1.25)),
    "gold": ((46, 1.15, 1.3), (38, .9, 1.0)),
}


def recolor(im, skin, cloth):
    out = im.copy(); px = out.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if not a: continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255); h *= 360
            if v < .12 or s < .25: continue
            rule = skin if 48 <= h <= 170 else cloth if h < 40 or h > 340 else None
            if not rule: continue
            n = colorsys.hsv_to_rgb(rule[0] / 360, min(1, s * rule[1]), min(1, v * rule[2]))
            px[x, y] = tuple(round(c * 255) for c in n) + (a,)
    return out


if __name__ == "__main__":
    src = {p: Image.open(f"art/{p}.png").convert("RGBA") for p in POSES}
    for name, rules in SKINS.items():
        for p in POSES: recolor(src[p], *rules).save(f"art/{name}_{p}.png")
    if len(sys.argv) > 1:
        v = Image.new("RGBA", (6 * 150, 200), (214, 178, 110, 255))
        for i, rules in enumerate([None, *SKINS.values()]):
            im = src["run"].crop((36, 0, 72, 48)); im = recolor(im, *rules) if rules else im
            v.alpha_composite(im.resize((144, 192), Image.NEAREST), (i * 150 + 3, 4))
        v.convert("RGB").save(sys.argv[1])
