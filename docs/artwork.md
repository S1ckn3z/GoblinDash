# How the artwork was made

The worlds, enemies and playable characters started as images from **FLUX.2 klein 4B**, a small open image model (Apache 2.0), running in ComfyUI on a home PC. An image took roughly 15 to 25 seconds, with World of Warcraft open at the same time. No Blizzard images were used as input.

The model is good at a single picture. It is not good at exact pixels, at repeating a character, or at animation. So the rule for this project became: **the model draws once, scripts do the rest.**

All 102 prompts with their seeds are in [`tools/art/prompts.json`](../tools/art/prompts.json).

## 1. One image on magenta

Every sprite is requested on a flat magenta background, because hardly anything in the game has that colour.

> Pixel art game sprite, large crisp square pixels, bold dark outline, limited palette, flat cel shading. A colorful red, yellow and blue macaw parrot with angry eyes flying to the left, strict side view, both wings raised high up above the back. Isolated and centered on a solid flat magenta #FF00FF background, no shadow, no text.

## 2. From "looks like pixel art" to pixel art

The raw image only imitates pixels: the squares have different sizes and thousands of colours. [`sprite.py`](../tools/art/sprite.py) fixes that:

- removes the background and keeps the largest connected shape, which also drops shadows and stray dots
- snaps the image to a real grid, 38 to 48 pixels high
- builds one small palette for all frames, and protects rare but important colours such as the white of an eye
- puts all frames on the same ground line

## 3. Animation

![Animation steps](images/sprite-steps.png)

Asking the model for "the same parrot, wings down" gave a slightly different bird, or the same pose again. [`move.py`](../tools/art/move.py) cuts out the wings instead, squashes them and folds them down. Legs work the same way: the front and back legs slide under the body. The body stays identical in every frame, so nothing jitters.

For the goblin, new poses did come from the model. What helped was a second reference image, a simple mannequin drawn by [`guide.py`](../tools/art/guide.py):

![Pose steps](images/pose-steps.png)

## 4. Worlds

![World steps](images/world-steps.png)

Each world has three layers that scroll at different speeds. [`build_worlds.py`](../tools/art/build_worlds.py) adds haze to the back layers. That looks like distance, and it keeps the obstacles readable. In the game every second tile is mirrored, so the layers have no visible seam.

![All eight worlds](images/worlds.png)

## 5. Characters

![Characters](images/characters.png)

The five colour variants of the goblin come from [`skins.py`](../tools/art/skins.py), which recolours skin and clothes separately. The chicken, gnome, human, orc and murloc have their own images and poses ([`build_figs.py`](../tools/art/build_figs.py)).

## What did not work

- **Animation from the model.** Without a mannequin it copied the same leg position again and again. "Wings down" never worked.
- **Counting.** The first panther had two tails.
- **Purple on magenta.** A violet dragon vanished together with the background. The script now treats colours with more blue than red as part of the sprite.
- **Too close to something known.** A jungle mask looked like a character from another game. It was replaced by a stone snake. This check needs a person.
- **Dark on dark.** Black enemies in the fire lands were invisible until their surfaces, but not their outlines, were lifted.

## Not from the model

Power-up icons, shield bubble and boot flames are drawn pixel by pixel in [`power.py`](../tools/art/power.py). The sounds are square waves and noise from [`sounds.py`](../tools/sounds.py).

## Try it yourself

1. Start ComfyUI on port 8191 with `flux-2-klein-4b-fp8`, the `qwen_3_4b` text encoder and `flux2-vae`. Set its output folder to `raw/comfy/out` and its input folder to `raw/comfy/in`.
2. Generate one world, here the jungle, whose files start with `j_`:

   ```sh
   python -I tools/art/gen.py tools/art/prompts.json j_
   ```

3. Build the frames, the world and the textures:

   ```sh
   python -I tools/art/move.py raw j_run j_fly
   python -I tools/art/build_worlds.py raw j
   python -I tools/art/pack.py
   ```

The contact sheet is then at `raw/draw/w_j.png`. The letters are `n` night elf forest, `w` snow, `p` plague lands, `d` desert, `j` jungle and `f` fire lands. The cut lines in `move.py` belong to these exact images, so a new seed needs new ones. The first two worlds were built with earlier versions of the same steps; `mill.py`, `gryph.py` and `wyv.py` are left from that time.
