"""Logo and gallery for the addon page. Run tests/draw.lua and tools/draw.py first, then:
python -I tools/pages.py <folder with cf-*.png>"""
import glob, os, sys
from PIL import Image

for f in sorted(glob.glob(sys.argv[1] + "/cf-*.png")):
    im = Image.open(f).convert("RGB")
    im.resize((im.width * 2, im.height * 2), Image.NEAREST).save("curseforge/" + os.path.basename(f)[3:], optimize=True)

# Logo 400 x 400: goblin jumping in front of the savanna, one coin
S = 80
far, mid, ground = (Image.open(f"art/s_{n}.png").convert("RGBA") for n in ("far", "mid", "ground"))
logo = Image.new("RGBA", (S, S))
logo.paste(far.crop((330, 88, 330 + S, 88 + S)), (0, 0))
logo.alpha_composite(ground.crop((0, 0, S, 16)), (0, 64))
hero, coin = Image.open("art/jump.png").convert("RGBA"), Image.open("art/coin.png").convert("RGBA")
hero = hero.crop(hero.getbbox())
logo = logo.resize((400, 400), Image.NEAREST)
hero = hero.resize((hero.width * 7, hero.height * 7), Image.NEAREST)
coin = coin.resize((coin.width * 5, coin.height * 5), Image.NEAREST)
logo.alpha_composite(hero, (40, 60))
logo.alpha_composite(coin, (285, 50))
logo.convert("RGB").save("curseforge/logo.png", optimize=True)
