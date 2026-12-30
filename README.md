# Rally Racing

A desktop rally game made with Godot 4.8, with models made in Blender.
All cars, brands and sponsors are fictional.

**Status:** early development. Three stages are playable: a forest, a desert and a snowy mountain pass.

## Run it

Open the folder in Godot 4.8, or run `godot --path .`

After downloading or updating, run `godot --headless --path . --import` once
first. Without it, Godot does not know the new scripts and reports parse errors.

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
| Look around, zoom | Mouse, wheel | - |
| Centre the camera | X or middle click | - |
| Wipers | T | - |
| Codriver: voice, icons or off | N | - |
| Codriver calls earlier or later | B | - |
| Change graphics quality | V | - |
| Back on the road (+10 s) | R | Back |
| Pause | Esc or P | Start |

The view stays where you turn it, and each camera keeps its own angle until you
close the game. In Options, **Mouse look** can make it swing back by itself or
turn it off, and **Mouse speed** sets how fast it turns.

## Stages

Pick one under **Change stage** in the main menu. The game remembers it, and
keeps a best time for each.

| Stage | Country | Length | What it is like |
|---|---|---|---|
| Hollow Pines | Pine forest | 10 km | Narrow gravel, tight bends, trees close by |
| Sunfall Basin | Canyon desert | 12 km | Flat-out plains, a canyon, a sea of sand, dry riverbeds, a narrow pass |
| Varnholt Pass | Winter mountain | 12 km | Snowbanks beside a frozen lake, a 300 m climb over ten hairpins, a windy summit above a long drop, a snow gallery, an icy descent into a village |

Sand grips less than gravel and slows the car, most of all beside the track.

Both cars wear studded tyres on the pass. Wet tarmac grips best there, packed
snow less, and dark, shiny ice very little. The steering follows a slide by
itself, so easing off early ends it. The banks beside the road are soft:
brushing one slows the car, and leaning on it can help it round. The codriver
has no words for ice or the gallery yet, so the voice says "caution" and the
card on screen shows which it is. How much snow falls depends on the graphics
quality.

Wheels throw up dust, stones, snow or water, and leave tracks: ruts in sand and
snow, skid marks on tarmac, scratches from the studs on ice.

## Cars

Pick one under **Change car** in the main menu. Best times are kept for each car, and
start afresh when an update changes the roads.

| Car | Type | What it is like |
|---|---|---|
| Norrvik Skarn | Turbo rally car | Light and quick, best on gravel |
| Kordell Bastion | Modified V8 off-roader | Tall, heavy and soft, its big tyres carry it over sand |

## Driving a stage

The codriver reads the first notes and counts you down from five. You can rev
the engine on the line, but the car is held until "go".

- **Splits:** boards at a quarter, half and three quarters of the way show your
  time, compared with your best run.
- **Penalties:** 10 seconds for putting the car back on the road with R, and 10
  seconds for a shortcut that skips more than 25 m of road.
- **Damage:** hits bend the body and hurt the engine, gearbox, steering or
  suspension. The car can always limp to the finish, and a restart repairs it.
  Options can turn damage off or make it affect looks only.

Your best times and options are kept on your own computer, in Godot's user folder.

## Transmission

Press G to switch between:

- **Automatic:** shifts by itself. Hold the brake at a standstill to reverse.
- **Manual sequential:** you shift with E and Q, the clutch is automatic.
- **Manual with clutch:** hold the clutch to shift. Let it out too fast and the engine stalls.

## Pacenotes

The codriver reads each corner before you reach it: a direction and a number.
**1** is very slow, **6** is almost flat out, and a **hairpin** turns right back.

- **long / short:** the corner goes on for longer, or is over sooner, than usual.
- **tightens / opens:** the corner changes to the next number part-way round.
- **crest / jump:** you can't see over it, or the car may leave the ground.
- **into / and:** the next note follows at once, or very shortly.
- **a number like "eighty":** metres to the next note.
- **caution:** a slow corner that is easy to miss, a riverbed (the card says DIP)
  or the start of a sandy stretch (SAND).

## Graphics quality

V cycles through Low, Medium (default), High and Ultra, and the choice is
saved. Medium is meant for laptops with integrated graphics: about 55 frames
per second in full screen on Intel Iris Xe. Low holds 60 on the same laptop.
High shows far more forest at about 37. The desert is lighter: about 47 on
High, and the mountain pass runs at 55 to 60. Ultra needs a strong graphics
card.

Options > Graphics has more. **Preset** sets everything at once; these can then be
changed one by one, and choosing a preset or pressing V puts them back:

- **Resolution:** height of the 3D picture before it is stretched to the window.
  Lower this first when the game is slow.
- **Shadows:** how sharp they are and how far they reach. Ultra is very heavy.
- **Edge smoothing:** FXAA is nearly free. MSAA looks better and costs more.
- **Steady frame rate:** a hot laptop slows its graphics chip down. When the
  game falls behind for a few seconds, the 3D picture gets fewer pixels, in up
  to three steps. It gets one step sharper again at the start of the next run.
- **Contact shading:** soft shade in corners and under things. Costs a lot.
- **Dust and spray:** what the wheels throw up: dust and stones, powder snow, or
  water on wet tarmac. Less of it, or Off, helps most in long slides.
- **Road blur:** smears the road close to the car at speed, only when the camera
  is behind the car. On in High and Ultra.

How far trees and grass can be seen always follows the preset.

**Frame rate limit** on the same page holds the game at 60, 45 or 30 frames per second.
A steady lower rate keeps a laptop cooler, so it slows down less on a long stage.

## Rebuilding the models and sounds

```
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_forest.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_desert_textures.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_desert.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_winter_textures.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_winter.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_village_textures.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_village.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_car_textures.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_skarn.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/blender/make_bastion.py"
flatpak run org.blender.Blender -b --factory-startup -P "$PWD/tools/make_sounds.py"
```

The voice clips come from [Piper](https://github.com/rhasspy/piper), an offline
speech tool, and the Cori voice (see CREDITS.md):

```
tools/make_codriver_voice.py <piper program> <en_GB-cori-high.onnx>
```

## Tests

```
tests/run.sh          # everything, in parallel
tests/run.sh stage    # only tests whose name matches
tests/run.sh bastion  # only the tests that drive the Kordell Bastion
tests/show.sh benchmark          # graphics timings, on screen
tests/show.sh screenshot /tmp 1500   # autopilot drive with pictures
tests/show.sh record /tmp 700        # autopilot drive with sound recordings
```

## Credits

See [CREDITS.md](CREDITS.md).
