# Goblin Dash

[![Check](https://github.com/S1ckn3z/GoblinDash/actions/workflows/check.yml/badge.svg)](https://github.com/S1ckn3z/GoblinDash/actions/workflows/check.yml)

Long flight ahead? **Goblin Dash is an endless runner minigame for your flight paths in World of Warcraft Forever.** Talk to a flight master, take off, and a small arcade game opens with your route and the time left. One press of Space sends your goblin running, so every taxi ride becomes a chance for a new high score.

![All eight worlds, played by the autopilot from the test suite](docs/images/goblin-dash.gif)

This project is also an experiment: **how far do you get with image AI that runs entirely on your own PC?** Every world, enemy and character started as an image from a small open model on a home graphics card, with no cloud service and no cost per image. Scripts then turned those images into clean, animated pixel art. All prompts, seeds and scripts are in this repository, and [docs/artwork.md](docs/artwork.md) shows every step, including what did not work.

![One parrot image becomes a four-frame flying animation](docs/images/sprite-steps.png)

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
