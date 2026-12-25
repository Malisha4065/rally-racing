# Rally Racing

A desktop rally game made with Godot 4.8, with models made in Blender.
All cars and brands are fictional.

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
| Reset car | R | Back |
| Quit | Esc | - |

## Transmission

Press G to switch between:

- **Automatic:** shifts by itself. Hold the brake at a standstill to reverse.
- **Manual sequential:** you shift with E and Q, the clutch is automatic.
- **Manual with clutch:** hold the clutch to shift. Let it out too fast and the engine stalls.

## Tests

```
godot --headless --fixed-fps 120 --path . res://tests/physics_test.tscn
godot --headless --fixed-fps 120 --path . res://tests/gearbox_test.tscn
```
