"""Animated banners (800 x 240) for the text of the addon page, built from the game artwork.
python -I tools/banners.py [name...]   Result: curseforge/text-*.gif, every one a seamless loop"""
import math, sys
from functools import lru_cache
from PIL import Image, ImageDraw, ImageFont, ImageOps

W, H, TOP, LINE = 400, 120, 128, 107  # drawn at half size; part of the 640 x 280 scene; ground line in the banner
DELAY, FADE = 80, 6  # milliseconds per frame, frames that blend the end of a loop into its start
FONT = "GoblinDash/Fonts/FiraSansCondensed-Medium.ttf"
GOLD, CREAM, DARK = (255, 200, 60), (255, 240, 208), (22, 18, 28)
# prefix: upper edge of middle layer and ground, as in Worlds.lua
WORLDS = {"s_": (112, 226), "": (111, 226), "n_": (90, 220), "w_": (86, 235), "p_": (40, 215), "d_": (59, 214), "j_": (45, 199), "f_": (55, 233)}
FIGURES = ("", "frost_", "ember_", "shadow_", "ghost_", "chick_", "gnome_", "human_", "orc_", "gold_", "murl_")


@lru_cache(None)
def art(name, cell=0, cells=1):
    im = Image.open(f"art/{name}.png").convert("RGBA")
    w = im.width // cells
    return im.crop((cell * w, 0, cell * w + w, im.height))


@lru_cache(None)
def layer(name):
    """Two tiles, the second one mirrored, as in the game."""
    im = art(name)
    o = Image.new("RGBA", (1280, im.height))
    o.paste(im, (0, 0))
    o.paste(ImageOps.mirror(im), (640, 0))
    return o


def scene(prefix, x):
    """x: how far the ground has moved. The layers behind it move slower."""
    im = Image.new("RGBA", (W, H), DARK + (255,))
    for name, y, speed in zip(("far", "mid", "ground"), (0,) + WORLDS[prefix], (0.12, 0.4, 1)):
        tile = layer(prefix + name)
        at = int(x * speed) % 1280
        for left in (-at, 1280 - at):
            if left < W:
                im.paste(tile, (left, y - TOP), tile)
    return im


def scroll(prefix, start, speed, n):
    out = [scene(prefix, start + speed * i) for i in range(n)]
    for k in range(FADE):
        i = n - FADE + k
        out[i] = Image.blend(out[i], scene(prefix, start + speed * (i - n)), (k + 1) / (FADE + 1))
    return out


USED = {}


def put(im, sprite, x, y):
    USED[id(sprite)] = sprite
    im.paste(sprite, (round(x), round(y)), sprite)


def stand(im, sprite, x, up=0):
    put(im, sprite, x, LINE - sprite.height - up)


def run(figure, i):
    return art(figure + "run", i % 3, 3)


def hop(i, start, length, height):
    t = (i - start) / length
    return 4 * height * t * (1 - t) if 0 < t < 1 else 0


SHADE = Image.new("L", (W, H))
for x in range(0, W, 8):
    ImageDraw.Draw(SHADE).rectangle((x, 0, x + 7, H), fill=int(255 * max(0, min(1, (250 - x) / 90))))
BIG, SMALL = ImageFont.truetype(FONT, 54), ImageFont.truetype(FONT, 26)


def save(name, frames, lines, sub):
    out = []
    for im in frames:
        im = Image.composite(Image.new("RGBA", (W, H), DARK + (255,)), im, SHADE)
        im = im.resize((W * 2, H * 2), Image.NEAREST).convert("RGB")
        d = ImageDraw.Draw(im)
        for i, line in enumerate(lines):
            d.text((36, 28 + i * 60), line, GOLD, BIG, stroke_width=1, stroke_fill=GOLD)
        d.text((37, 168), sub, CREAM, SMALL)
        out.append(im)
    # one palette for all frames, or colours flicker; the figures get a large share so that they stay vivid
    pick = out[:: max(1, len(out) // 16)]
    sheet = Image.new("RGB", (W * 2, H * len(pick) + H * 6), DARK)
    for i, im in enumerate(pick):
        sheet.paste(im.resize((W * 2, H), Image.NEAREST), (0, i * H))
    x, y = 0, H * len(pick)
    for sprite in list(USED.values()) * 40:
        if x + sprite.width > W * 2:
            x, y = 0, y + 48
        if y + 48 > sheet.height:
            break
        sheet.paste(sprite, (x, y), sprite)
        x += sprite.width
    USED.clear()
    pal = sheet.quantize(200, Image.Quantize.MEDIANCUT)
    out = [im.quantize(palette=pal, dither=Image.Dither.NONE) for im in out]
    out[0].save(f"curseforge/text-{name}.gif", save_all=True, append_images=out[1:], duration=DELAY, loop=0, optimize=False)


def hello():
    frames = scroll("s_", 60, 7, 48)
    for i, im in enumerate(frames):
        up = hop(i, 11, 12, 52)
        for k in range(3):  # coins on the way up, on top and on the way down
            x, y = 262 + (14 + 3 * k - i) * 7 + 10, (40, 52, 40)[k]
            if x > 272 or i < 14 + 3 * k:
                put(im, art("coin"), x, LINE - y - 24)
        stand(im, art("boar", i % 3, 3), 400 - 9 * i)
        stand(im, art("jump") if up else run("", i), 258, up)
    save("1-hello", frames, ("Long flight?", "Start running."), "Opens when you take off.")


def play():
    frames = scroll("j_", 120, 7, 60)
    for i, im in enumerate(frames):
        up = hop(i, 31, 12, 58)
        for k in range(3):  # coins behind the raptor
            x = 262 + (46 + 3 * k - i) * 7
            if x > 272:
                put(im, art("coin"), x, LINE - 30)
        put(im, art("j_fly", i // 2 % 4, 4), 400 - 10 * i, 26)
        stand(im, art("j_run", i % 3, 3), 400 - 10 * (i - 22))
        stand(im, art("duck") if 9 <= i <= 18 else art("jump") if up else run("", i), 258, up)
    save("2-play", frames, ("Jump. Duck.", "Grab coins."), "Space and S, or just your mouse.")


def worlds():
    n = 12
    frames = []
    for i in range(n * 8):
        im = scene(list(WORLDS)[i // n], 150 + 7 * (i % n))
        stand(im, run("", i), 290)
        frames.append(im)
    save("3-worlds", frames, ("Eight worlds", "to run through"), "It matches where you are flying.")


def powers():
    frames = scroll("d_", 0, 7, 48)
    for i, im in enumerate(frames):
        for k in range(4):
            put(im, art("power", k, 4), 212 + k * 46, 8 + 2 * math.sin(math.tau * (i / 24 + k / 4)))
        up = 24 + 4 * math.sin(math.tau * i / 24)
        hero = art("jump")
        put(im, art("flame", i % 3, 3), 282, LINE - up - 4)
        stand(im, hero, 278, up)
        stand(im, art("d_run", i % 3, 3), 400 - 11 * i)
    save("4-powers", frames, ("Rocket boots", "included"), "Magnet, shield, double coins, too.")


def characters():
    n, gap = 99, 45
    frames = []
    for i in range(n):  # everyone runs through the picture, the snow stays still
        im = scene("w_", 40)
        for k, figure in enumerate(FIGURES):
            stand(im, run(figure, i + k), (k * gap + i * gap * len(FIGURES) / n) % (gap * len(FIGURES)) - 60)
        frames.append(im)
    save("5-characters", frames, ("Eleven", "characters"), "Unlock them with your coins.")


def ranking():
    digits = (("111", "001", "111", "100", "111"), ("010", "110", "010", "010", "111"), ("111", "001", "111", "001", "111"))
    frames = []
    for i in range(24):
        im = scene("f_", 100)
        d = ImageDraw.Draw(im)
        for k, h in enumerate((26, 38, 16)):
            x = 236 + k * 50
            d.rectangle((x, LINE - h, x + 47, LINE), fill=DARK + (255,))
            d.rectangle((x, LINE - h, x + 47, LINE - h + 3), fill=((196, 204, 216), GOLD, (205, 127, 70))[k] + (255,))
            for r, row in enumerate(digits[k]):
                for c, on in enumerate(row):
                    if on == "1":
                        d.rectangle((x + 21 + c * 2, LINE - h + 6 + r * 2, x + 22 + c * 2, LINE - h + 7 + r * 2), fill=CREAM + (255,))
            figure = ("orc_", "", "human_")[k]
            up = hop(i % 12, 0, 8, 18) if k == 1 else hop(i, (4, 0, 14)[k], 8, 10)
            sprite = art(figure + "jump") if up else run(figure, 1)
            stand(im, sprite, x + 24 - sprite.width // 2, h + up)
        frames.append(im)
    save("6-ranking", frames, ("Beat your", "whole guild"), "Guild, friends and realm.")


ALL = {"hello": hello, "play": play, "worlds": worlds, "powers": powers, "characters": characters, "ranking": ranking}
for name in sys.argv[1:] or ALL:
    ALL[name]()
