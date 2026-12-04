# Slime Soccer

Barrett Smith's Slime Soccer for the TI-83+/84+, ported to Lua for Playdate and TIC-80. The original archive includes the Z80 source and the shipped `Slime.8xp`. [Original release](https://www.ticalc.org/archives/files/fileinfo/424/42441.html) · [Download archive](https://www.ticalc.org/pub/83plus/asm/games/mirageos/slime.zip)

Both ports share the core and its 96×64 buffer. The core uses the original RAM layout, 8-bit arithmetic and pixel collisions, including the stale horizontal hit, the pace table overrun and the pending input at the movement boundary.

![A match on Playdate](media/playdate.png)

## Running it

```sh
lua test.lua                    # Lua 5.3 or newer
./playdate/build.sh             # needs PLAYDATE_SDK_PATH
./tic80/build.sh                # build/cart.lua, plus slime_soccer.tic with TIC-80 on PATH
```

The builds also run their front-end checks when Lua is on PATH. The checks exercise input, tick cadence, serving and pixel scaling.

## Controls

| Platform | Move and jump | Match controls |
| --- | --- | --- |
| Playdate | Left, Right, Up | A starts, serves or restarts after a win. B returns to the menu. Up, Down or the crank selects AI speed in the menu. |
| TIC-80 | Arrow keys for P1. A second gamepad or remapped keys for P2. | Virtual A serves, B restarts, X toggles the AI, and Y cycles the five AI speeds in AI mode. |

Playdate uses its single d-pad for a match against the AI. TIC-80 starts in two-player mode.

## Timing

Each simulation step follows one of the original calculator's LCD copies. The rally averaged about 64,700 cycles per copy in a Z80 simulation that ran the MirageOS LCD-copy routine, or about 93 copies per second at 6 MHz. Both ports target 90 simulation ticks per second. Playdate takes three ticks per 30 Hz update. TIC-80 alternates one and two ticks per 60 Hz update.

After a goal the ball slides through seven copies with a delay between copies, then the match waits for A to serve. The serve clears the screen, draws the nets and bars, then paints the players and ball. Display refresh and calculator model affect how these intermediate copies look in real time.

`test.lua` replays the checked-in 4,000-copy Z80 trace. An extended comparison of the original binary and shared core matched 30 state bytes and all 768 screen-buffer bytes across 59,613 LCD copies, covering two-player play, all five AI speeds, jumping, 118 goals and both winner states.

![Two players in TIC-80](media/tic80.png)

Credit to Barrett Smith for the game and to Sean McLaughlin for the sprite routine it borrows.
