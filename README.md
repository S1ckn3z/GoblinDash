# Goblin Dash

[![Check](https://github.com/S1ckn3z/GoblinDash/actions/workflows/check.yml/badge.svg)](https://github.com/S1ckn3z/GoblinDash/actions/workflows/check.yml)

Long flight ahead? **Goblin Dash is an endless runner minigame for your flight paths in World of Warcraft Forever.** Talk to a flight master, take off, and a small arcade game opens with your route and the time left. One press of Space sends your goblin running, so every taxi ride becomes a chance for a new high score.

![All eight worlds, played by the autopilot from the test suite](docs/images/goblin-dash.gif)

This project is also an experiment: **how far do you get with image AI that runs entirely on your own PC?** Every world, enemy and character started as an image from a small open model on a home graphics card, with no cloud service and no cost per image. Scripts then turned those images into clean, animated pixel art. All prompts, seeds and scripts are in this repository, and [docs/artwork.md](docs/artwork.md) shows every step, including what did not work.

[![How the artwork was made: try it yourself in your browser](docs/images/artwork-banner.gif)](https://s1ckn3z.github.io/en/goblin-dash/)

## The game

- **Eight worlds** with their own enemies. You see the world you are flying to, or the zone you are standing in.
- **Four power-ups:** coin magnet, shield, double coins and rocket boots.
- **Eleven characters** to unlock with coins. They only change your look.
- **Records and rankings:** top 3 with route, date and time, best score per route, plus guild, friends and realm.
- **Out of your way:** the window disappears in combat, and Space and S only belong to the game while you are running.

![All eleven characters](docs/images/characters.png)

| Action | Control |
| --- | --- |
| Jump | Space or left click, hold to jump higher |
| Duck | S or right click |
| Play at any time | `/gdash` or the minimap button |
| Rankings, characters, options | `/gdash rank`, `/gdash figures`, `/gdash options` |

English and German.

## How the artwork was made

Every character starts with one sentence. Pick one to see the real prompt and what the scripts make of it:

<details open>
<summary><b>Parrot</b></summary>

> Pixel art game sprite, large crisp square pixels, bold dark outline, limited palette, flat cel shading. A colorful red, yellow and blue macaw parrot with angry eyes flying to the left, strict side view, both wings raised high up above the back. Isolated and centered on a solid flat magenta #FF00FF background, no shadow, no text.

Seed 386. The wings are cut out and folded down by a script, because the model never managed “wings down”.

![Parrot: from the raw image to the finished sprite](docs/images/steps-parrot.gif)

</details>

<details>
<summary><b>Dragon</b></summary>

> Pixel art game sprite, large crisp square pixels, bold dark outline, limited palette, flat cel shading. A small black dragon whelp with orange belly, horns, long tail and big leathery wings with red membranes flying to the left, strict side view, both wings raised high up above the back. Isolated and centered on a solid flat magenta #FF00FF background, no shadow, no text.

Seed 406. Same trick with the wings. Its dark body was lifted afterwards, otherwise you could not see it in the fire lands.

![Dragon: from the raw image to the finished sprite](docs/images/steps-dragon.gif)

</details>

<details>
<summary><b>Ghoul</b></summary>

> Pixel art game sprite, large crisp square pixels, bold dark outline, limited palette, flat cel shading. A hunched skinny ghoul, grey-green rotten skin, long claws, exposed ribs, ragged brown pants, wide open jaw, running to the left with a long stride, full body, strict side view facing left. Isolated and centered on a solid flat magenta #FF00FF background, no shadow, no text.

Seed 345. Here the legs are cut out and moved under the body.

![Ghoul: from the raw image to the finished sprite](docs/images/steps-ghoul.gif)

</details>

<details>
<summary><b>Snowman</b></summary>

> Pixel art game sprite, large crisp square pixels, bold dark outline, limited palette, flat cel shading. A grumpy snowman with a dwarven iron helmet, long red braided beard, coal eyes, stick arms and a small axe, short and stocky, front view. Isolated and centered on a solid flat magenta #FF00FF background, no shadow, no text.

Seed 324. An obstacle, so it just stands there.

![Snowman: from the raw image to the finished sprite](docs/images/steps-snowman.gif)

</details>

<details>
<summary><b>Cauldron</b></summary>

> Pixel art game sprite, large crisp square pixels, bold dark outline, limited palette, flat cel shading. A black iron cauldron on three legs bubbling over with glowing green plague slime, bones sticking out, short and stocky, front view. Isolated and centered on a solid flat magenta #FF00FF background, no shadow, no text.

Seed 344. Another obstacle, from the plague lands.

![Cauldron: from the raw image to the finished sprite](docs/images/steps-cauldron.gif)

</details>

<details>
<summary><b>Tree stump</b></summary>

> Pixel art game sprite, large crisp square pixels, bold dark outline, limited palette, flat cel shading. An evil living tree stump with a carved angry face, glowing green eyes, two short thorny branches as arms, purple leaves on top, short and stocky, front view. Isolated and centered on a solid flat magenta #FF00FF background, no shadow, no text.

Seed 304. Stands in the night forest and is not happy about it.

![Tree stump: from the raw image to the finished sprite](docs/images/steps-stump.gif)

</details>

<details>
<summary><b>How one parrot image learns to fly</b></summary>

![One parrot image becomes a four-frame flying animation](docs/images/sprite-steps.png)

</details>

Want to do this yourself? The [interactive page](https://s1ckn3z.github.io/en/goblin-dash/) has a step-by-step guide with the programs and the model, and [docs/artwork.md](docs/artwork.md) explains the scripts, including what did not work.

## Install

Get it on [CurseForge](https://www.curseforge.com/wow/addons/goblin-dash) or from the [releases](https://github.com/S1ckn3z/GoblinDash/releases), or copy the `GoblinDash` folder into `World of Warcraft\_forever_\Interface\AddOns` and restart the game.

Found a bug? [Open an issue](https://github.com/S1ckn3z/GoblinDash/issues/new/choose). All changes are in the [changelog](CHANGELOG.md).

## Repository

| Folder | Content |
| --- | --- |
| `GoblinDash/` | The addon |
| `art/` | Finished pixel art as PNG |
| `tools/art/` | Prompts and scripts from raw image to texture |
| `tests/` | Game rules with an autopilot, and the whole addon in a simulated game |
| `tools/` | Checks, package, sounds, flight times, preview images |
| `docs/` | [How the artwork was made](docs/artwork.md) and [how the addon works](docs/how-it-works.md) |
| `curseforge/` | Text and images for the addon page |

### Build and check

You need Python with Pillow, `luacheck`, and Lua 5.1 at `.tools/lua5.1.exe` (or set `LUA`).

```sh
sh tools/check.sh            # lint, addon tests, 200 autopilot runs, package check
python -I tools/release.py   # builds dist/GoblinDash-<version>.zip
```

### Release

1. Raise the version in `GoblinDash/Core.lua` and `GoblinDash/GoblinDash.toc`, and add a section to `CHANGELOG.md`.
2. Push a matching tag, for example `v1.0.0`. GitHub checks the addon, builds the package, uploads it to CurseForge and creates the release here.

Versions with `test` or `alpha` in their name are uploaded as alpha, `beta` as beta.

## License

All rights reserved, see [LICENSE](LICENSE). You are welcome to look around and learn from it. The Fira Sans Condensed font is under the SIL Open Font License 1.1.

Goblin Dash is a fan project and is not affiliated with Blizzard Entertainment. World of Warcraft is a trademark of Blizzard Entertainment, Inc.
