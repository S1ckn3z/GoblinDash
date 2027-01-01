"""Animated images for the README from the raw images and the finished art. python -I tools/readme.py <raw folder>"""
import contextlib, io, json, os, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
RAW = os.path.abspath(sys.argv[1])
OUT = os.path.join(ROOT, 'docs', 'images')
ART = lambda n: Image.open(os.path.join(ROOT, 'art', n + '.png')).convert('RGBA')
FONT = lambda s: ImageFont.truetype(os.path.join(ROOT, 'GoblinDash', 'Fonts', 'FiraSansCondensed-Medium.ttf'), s)
BG, PANEL, GOLD, INK, DIM = '#17141b', '#8593ad', '#ffd15c', '#f4f1ea', '#a09cab'
NEAR = Image.Resampling.NEAREST
SPRITE = open(os.path.join(ROOT, 'tools', 'art', 'sprite.py'), encoding='utf8').read()
PROMPTS = {p['name']: p for p in json.load(open(os.path.join(ROOT, 'tools', 'art', 'prompts.json'), encoding='utf8'))}


def gif(frames, times, name):
    # One palette for all frames, so only the pixels that change are stored
    sheet = Image.new('RGB', (frames[0].width // 2 * 4, frames[0].height // 2 * 4))
    for i in range(16):
        f = frames[i * (len(frames) - 1) // 15].convert('RGB').resize((sheet.width // 4, sheet.height // 4), NEAR)
        sheet.paste(f, (i % 4 * f.width, i // 4 * f.height))
    pal = sheet.quantize(255, dither=Image.Dither.NONE)
    small = [f.convert('RGB').quantize(palette=pal, dither=Image.Dither.NONE) for f in frames]
    path = os.path.join(OUT, name)
    small[0].save(path, save_all=True, append_images=small[1:], duration=times, loop=0, optimize=False, disposal=1)
    print(name, os.path.getsize(path) // 1024, 'KB', len(frames), 'frames', sum(times) / 1000, 's')


def colours(im):
    return len({c[:3] for _, c in im.convert('RGBA').getcolors(1 << 24) if c[3]})


def steps(name, height, strip, count, file):
    """Raw image, cut out, real grid, few colours, and the animation if there is one."""
    src = os.path.join(RAW, 'comfy', 'out', name + '_00001_.png')
    sys.argv = ['sprite', os.path.join(tempfile.gettempdir(), 'readme_sprite.png'), str(height), '18', src]
    ns = {}
    with contextlib.redirect_stdout(io.StringIO()):
        exec(compile(SPRITE, 'sprite', 'exec'), ns)
    raw, box, size, w, h = Image.open(src).convert('RGB'), ns['b'], ns['s'], ns['W'], ns['H']
    n, S = max(w, h) + 6, 360
    ox, oy, side = (n - w) // 2, (n - h) // 2, round(n * size)
    at = (round(ox * size - box[0]), round(oy * size - box[1]))
    plain = lambda: Image.new('RGB', (S, S), PANEL)

    def big(im, mode):
        im = im.resize((S, S), mode)
        out = plain()
        out.paste(im, (0, 0), im)
        return out

    def grid(im):
        g = Image.new('RGBA', (n, n))
        g.paste(im, (ox, oy))
        return big(g, NEAR)

    full = Image.new('RGB', (side, side), raw.getpixel((3, 3)))
    full.paste(raw, at)
    cut = Image.new('RGBA', (side, side))
    cut.paste(ns['ims'][0], at)
    views = [full.resize((S, S), Image.Resampling.LANCZOS), big(cut, Image.Resampling.LANCZOS), grid(ns['cells'][0]), grid(ns['z'])]
    found = [colours(x) for x in (raw, ns['ims'][0], ns['cells'][0], ns['z'])]
    text = [('From the model', f'{found[0]:,} colours'), ('Cut out', f'{found[1]:,} colours'),
            ('Real pixel grid', f'{w} × {h} pixels'), ('Small palette', f'{found[3]} colours')]
    if strip:
        text.append(('Animated by script', f'{count} frames'))
    swatch = sorted({c[:3] for _, c in ns['z'].getcolors(1 << 24) if c[3]}, key=sum)

    def card(view, step):
        im = Image.new('RGB', (800, 400), BG)
        im.paste(view, (20, 20))
        d = ImageDraw.Draw(im)
        for i, (a, b) in enumerate(text):
            y = 28 + i * 60
            on = i == step
            if on:
                d.rectangle((404, y, 409, y + 47), fill=GOLD)
            d.text((426, y - 3), f'{i + 1}  {a}', font=FONT(27), fill=GOLD if on else DIM)
            d.text((450, y + 27), b, font=FONT(19), fill=INK if on else DIM)
        if step >= 3:
            for i, c in enumerate(swatch):
                d.rectangle((426 + i * 19, 352, 426 + i * 19 + 18, 379), fill=c)
        return im

    frames, times = [], []
    for i, v in enumerate(views):
        if i:
            for k in range(1, 9):
                mix = views[i - 1].copy()
                x = S * k // 9
                mix.paste(v.crop((0, 0, x, S)), (0, 0))
                ImageDraw.Draw(mix).rectangle((x, 0, x + 3, S), fill=GOLD)
                frames.append(card(mix, i))
                times.append(50)
        frames.append(card(v, i))
        times.append(1700)
    if strip:
        s = ART(strip)
        fw = s.width // count
        k = min(S // n, S // (fw + 2))
        cells = []
        for i in range(count):
            c = s.crop((i * fw, 0, (i + 1) * fw, s.height)).resize((fw * k, s.height * k), NEAR)
            v = plain()
            v.paste(c, ((S - c.width) // 2, (S - c.height) // 2), c)
            cells.append(card(v, 4))
        for _ in range(7):
            frames += cells
            times += [130] * count
    gif(frames, times, file)


def banner():
    """Banner that links to the interactive page. The background stands still, which keeps the file small."""
    W, H, Z = 1280, 320, 2
    back = Image.new('RGBA', (W // Z, H // Z), '#10202c')
    for layer, y in (('n_far', None), ('n_mid', None), ('n_ground', 0)):
        im = ART(layer)
        top = H // Z - im.height + (18 if layer == 'n_ground' else -14)
        for x in range(0, W // Z, im.width):
            back.alpha_composite(im.crop((0, max(0, -top), im.width, im.height)), (x, max(0, top)))
    back = back.resize((W, H), NEAR)
    back.alpha_composite(Image.new('RGBA', (W, H), (10, 18, 28, 120)))
    d = ImageDraw.Draw(back)
    d.text((48, 30), 'How the artwork was made', font=FONT(68), fill=INK)
    d.text((50, 112), 'Drag the wings, colour your own goblin and play all eight worlds in your browser', font=FONT(28), fill=INK)
    b = (958, 38, 1232, 96)
    for dx, dy in ((0, 4), (4, 0)):
        d.rectangle((b[0] + dx, b[1] + dy, b[2] - dx, b[3] - dy), fill=GOLD)
    d.text(((b[0] + b[2]) / 2 - 14, (b[1] + b[3]) / 2), 'Try it yourself', font=FONT(30), fill=BG, anchor='mm')
    for i in range(7):
        d.rectangle((b[2] - 42 + i * 3, b[1] + 19 + i * 3 // 2, b[2] - 40 + i * 3, b[3] - 19 - i * 3 // 2), fill=BG)
    run = [ART(n + 'run') for n in ('', 'frost_', 'murl_', 'gold_', 'chick_')]
    frames = []
    for t in range(84):
        im = back.copy()
        for i, s in enumerate(run):
            fw = s.width // COUNT
            c = s.crop(((t + i) % COUNT * fw, 0, ((t + i) % COUNT + 1) * fw, s.height)).resize((fw * Z, s.height * Z), NEAR)
            x = -120 + t * 24 - i * 120
            if -c.width < x < W:
                layer = Image.new('RGBA', im.size)
                layer.paste(c, (x, FLOOR - c.height))
                im.alpha_composite(layer)
        frames.append(im)
    gif(frames, [90] * len(frames), 'artwork-banner.gif')


COUNT, FLOOR = 3, 296
if __name__ == '__main__':
    steps('j_fly', 48, 'j_fly', 4, 'steps-parrot.gif')
    steps('f_fly', 48, 'f_fly', 4, 'steps-dragon.gif')
    steps('p_run', 38, 'p_run', 3, 'steps-ghoul.gif')
    steps('w_s2', 41, None, 0, 'steps-snowman.gif')
    steps('p_s2', 41, None, 0, 'steps-cauldron.gif')
    steps('n_s2', 41, None, 0, 'steps-stump.gif')
    banner()
