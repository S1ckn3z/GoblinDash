"""Animated preview for the README from the frames of tests/draw.lua. python -I tools/film.py <folder with film-*.png> <output.gif>"""
import glob, sys
from PIL import Image

frames = []
for f in sorted(glob.glob(sys.argv[1] + "/film-*.png")):
    im = Image.open(f).convert("RGB").crop((18, 84, 658, 364))
    frames.append(im.quantize(80, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
frames[0].save(sys.argv[2], save_all=True, append_images=frames[1:], duration=83, loop=0, optimize=False, disposal=1)
print(len(frames), "frames")
