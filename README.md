# Slime Soccer

[Slime Soccer](https://www.calculatorti.com/ti-games/ti-83-plus-ti-84-plus/mirageos/slime-soccer/), written for the TI-83 Plus and TI-84 Plus in 2009, ported to Lua. Runs on a Playdate and in [TIC-80](https://tic80.com).

Barrett Smith wrote the original in Z80 assembly, and his source ships inside the game's [download zip](https://www.calculatorti.com/media/zip-files/ti-games/ti-83-plus-ti-84-plus/mirageos/slime-soccer.zip) as `slime.asm`. This is a transliteration of that file. The variables keep their RAM addresses, 8-bit arithmetic wraps the way the Z80 wraps it, and collisions are still pixel tests against the screen buffer, because the port carries a real 96x64 buffer at `plotSScreen`.

`core/` is the game, with no platform code in it. `playdate/` and `tic80/` are front-ends over the same core.

![A match on Playdate](media/playdate.png)

## Running it

```sh
lua test.lua
cd playdate && ./build.sh     # needs PLAYDATE_SDK_PATH
cd tic80 && ./build.sh        # build/cart.lua, plus a .tic if tic80 is on PATH
```

Each front-end ships a stub of its platform's API, so the screen, input and scaling can be checked without hardware.

`test.lua` also replays a 760-frame trace recorded from the original binary on a Z80 emulator, and the port matches it frame for frame: same ball, same players, same score, through the goal animation and the serve redraw.

## Two players

TIC-80 keeps both: player one on the arrow keys, player two on a second gamepad, or on keys you remap in TIC-80's menu. On Playdate there is only one d-pad, so that build is you against the computer.

![Two players in TIC-80](media/tic80.png)

Credit to Barrett Smith for the game, and to Sean McLaughlin for the sprite routine it borrows.
