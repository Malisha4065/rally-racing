# Rally Racing

A desktop rally game made with Godot 4.8, with models made in Blender.
All cars, brands and sponsors are fictional.

**Status:** early development (milestone 1: one complete forest stage).

## Run it

Open the folder in Godot 4.8, or run `godot --path .`

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Throttle / brake | W / S or Up / Down | RT / LT |
| Steer | A / D or Left / Right | Left stick |
| Handbrake | Space | A |
| Shift up / down | E / Q | RB / LB |
| Clutch | Shift | X |
| Start engine | F | - |
| Change gearbox mode | G | - |
| Change camera | C | Y |
| Wipers | T | - |
| Change graphics quality | V | - |
| Reset car | R | Back |
| Quit | Esc | - |

## Transmission

Press G to switch between:

- **Automatic:** shifts by itself. Hold the brake at a standstill to reverse.
- **Manual sequential:** you shift with E and Q, the clutch is automatic.
- **Manual with clutch:** hold the clutch to shift. Let it out too fast and the engine stalls.

## Graphics quality

V cycles through Low, Medium (default), High and Ultra, and the choice is saved.
Medium is meant for laptops with integrated graphics. High and Ultra need a
dedicated graphics card.

## Rebuilding the models

```
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_forest.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_skarn.py"
```

## Tests

```
tests/run.sh          # everything, in parallel
tests/run.sh stage    # only tests whose name matches
tests/show.sh benchmark          # graphics timings, on screen
tests/show.sh screenshot /tmp 1500   # autopilot drive with pictures
```

## Credits

See [CREDITS.md](CREDITS.md).
