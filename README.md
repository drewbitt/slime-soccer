# Slime Soccer

[Slime Soccer](https://www.calculatorti.com/ti-games/ti-83-plus-ti-84-plus/mirageos/slime-soccer/), written for the TI-83 Plus and TI-84 Plus in 2009, ported to Lua and running on a Playdate.

Barrett Smith wrote the original in Z80 assembly, and his source ships inside the game's [download zip](https://www.calculatorti.com/media/zip-files/ti-games/ti-83-plus-ti-84-plus/mirageos/slime-soccer.zip) as `slime.asm`. This is a transliteration of that file. The variables keep their RAM addresses, 8-bit arithmetic wraps the way the Z80 wraps it, and collisions are still pixel tests against the screen buffer, because the port carries a real 96x64 buffer at `plotSScreen`.

`core/` is the game. `playdate/` reads the d-pad, ticks the core, and scales the screen up three times.

![A match on Playdate](media/playdate.png)

## Running it

```sh
lua test.lua
cd playdate && ./build.sh     # needs PLAYDATE_SDK_PATH
```

`playdate/mock/` stands in for the Playdate API, so the front-end runs and checks itself without hardware.

`test.lua` also replays 760 frames recorded from the original binary on a Z80 emulator and compares the game state field by field.

## Two players

There is no two-player mode here. The original gave player two keys 4, 6 and 8 on the calculator keypad, and a Playdate has one d-pad, so this build is you against the computer.

Credit to Barrett Smith for the game, and to Sean McLaughlin for the sprite routine it borrows.
