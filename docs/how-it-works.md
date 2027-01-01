# How the addon works

| File | Job |
| --- | --- |
| `Core.lua` | Start, saved data, commands |
| `Flight.lua`, `FlightData.lua` | Take-off, route, landing, flight times |
| `Game/World.lua` | Game logic without the WoW API: physics, obstacles, coins, hits |
| `Game/Render.lua` | Textures, animation, scenery |
| `UI/` | Window, input, pause, rankings, characters |
| `Worlds.lua` | Look of each world, mapping from zone to world |
| `Scores.lua`, `Figures.lua` | Own records, coins and characters |
| `Channel.lua`, `Sync.lua` | Sharing scores with guild, friends and realm |

## Flight times

The game does not tell addons how long a flight takes. `tools/flightdata.py` calculates it from the length of the flight paths in the game data. Every complete flight is then measured, and the measured time replaces the calculated one.

## A fair game

- The jump is equally high and long at any frame rate.
- An autopilot plays 200 random runs of two minutes at 30, 60 and 144 fps. If it cannot survive one of them, the check fails. So there is always a way through.
- All worlds and characters share the same hitboxes and speed.
- Scores carry a rules version. If the rules change, old and new scores do not mix.

## Rankings without a server

Players send each other their name and best scores through hidden addon messages. The name comes from the game, not from the message, and impossible scores are dropped.

Within a guild, scores are also passed on, so you see members you were never online with. Each player reports themselves first. Then one client after the other adds whatever is still missing from the best 20 of all time and of the week. Every score carries the time of the player's own last report, and the newest one wins. Names that are not in the guild list are dropped, and former members disappear. A passed-on score could be faked, which is why friends and realm only accept direct reports.

On a busy realm the ten best always answer a newcomer, plus about ten of the others. Anyone who sends more than 20 messages a minute is ignored for ten minutes.

The realm ranking uses a chat channel. A full channel looks normal but delivers nothing, so the addon sends a message after every join and waits for it to come back. If it does not, it moves on to the next channel name. It keeps at least four of the 20 channel slots free. Sharing can be turned off in the options.

## Combat

Keyboard functions are locked in combat. The window therefore disappears as soon as a fight starts, returns afterwards and continues with a countdown.

## Tests

`tests/mock.lua` simulates enough of the game to load the whole addon, press buttons, take flights and let several players share a channel. `tests/draw.lua` uses the same simulation to draw the preview images and the animation in the README.
