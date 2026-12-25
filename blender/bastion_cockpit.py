"""The cabin of the Kordell Bastion: an upright truck dashboard, a tall cage and a load bay.

Everything is built in the same space as the Skarn's cabin, so that the crew
fit both, and lifted by LIFT at the end.
"""
import math

from mathutils import Matrix, Vector

from carkit import TAU, Part, bend
from make_car_textures import LABELS
from skarn_cockpit import DRIVER, FACE_Z, display, floor, levers, seat, steering_wheel, switch_panel, turned

LIFT = 0.42  # The floor is this much higher than in the Skarn.
INSIDE = 0.835  # X of the door skins.


def cockpit():
    part = Part("Cockpit")
    dashboard(part)
    switch_panel(part)
    first = len(part.verts)
    floor(part)
    # The same floor, but wide enough for this body and with a lower firewall.
    part.verts[first:] = [(x * 1.05 if abs(x) > .5 else x, y, min(z, .70) if y > .8 else z) for x, y, z in part.verts[first:]]
    for side in (1, -1):
        door(part, side)
        seat(part, .36 * side)
    cage(part)
    roof(part)
    load_bay(part)
    part.verts = [(x, y, z + LIFT) for x, y, z in part.verts]
    return part.build()


def controls():
    made = steering_wheel() + [display()] + levers()
    for obj in made:
        obj.matrix_world = Matrix.Translation((0, 0, LIFT)) @ obj.matrix_world
    return made


def dashboard(part):
    """A flat metal face with bolted panels, under a padded shelf."""
    wide = [-.815 + 1.63 * k / 32 for k in range(33)]
    shelf = [(.716, .858), (.66, .872), (.58, .880), (.51, .878), (.480, .866), (.466, .846), (.468, .826), (.482, .816)]
    part.grid([[(x, y, z) for x in wide] for y, z in shelf], "flock")
    face = [(.482, .818), (.486, .70), (.490, .640), (.505, .618), (.54, .605), (.78, .580)]
    part.grid([[(x, y, z) for x in wide] for y, z in face], "plastic")
    part.tube([(x, .470, .820) for x in wide], .0040, "trim", 6)
    for k in range(110):
        x = -.79 + 1.58 * k / 109
        if abs(x - DRIVER) > .17:
            part.box((x, .4735, .8565), (.0080, .0022, .0014), "stitch", turn=(55, 0, 0))
    # Bolted plates: gauges in the middle, a glove box and grab bar for the codriver.
    for x, w in ((-.665, .24), (.500, .56)):
        part.box((x, .4835, .722), (w, .006, .150), "anodised", .004, turn=(2, 0, 0))
        for dx in (-1, 1):
            for dz in (-1, 1):
                part.bolt((x + dx * (w / 2 - .014), .480, .722 + dz * .060), (0, -1, 0), .0048)
    part.box((.500, .4785, .700), (.38, .006, .086), "plastic", .005, turn=(2, 0, 0), steps=3)
    part.box((.500, .4735, .728), (.070, .008, .014), "metal", .003)
    bar = bend([(.300, .478, .792), (.300, .405, .800), (.700, .405, .800), (.700, .478, .792)], .035, 6)
    part.tube(bar, .0135, "suede", 16)
    for x in (.300, .700):
        part.lathe([(-.004, .026), (.004, .026), (.007, .018)], "anodised", 20, at=Matrix.Translation((x, .479, .792)) @ turned(-90, "Z"))
    at = Matrix.Translation((.500, .4775, .770)) @ turned(92, "X")
    part.decal(at, .150, .030, LABELS["badge"])
    # Three round gauges in a pod on top.
    for k, name in enumerate(("gauge_a", "gauge_b", "gauge_c")):
        at = Matrix.Translation((-.105 + k * .100, .505, .915)) @ turned((9, 4, -1)[k], "Z") @ turned(78, "X")
        part.lathe([(-.060, .030), (-.045, .0455), (.004, .0465), (.010, .0450), (.010, .0410), (.002, .0395)], "trim", 32, at=at @ FACE_Z)
        part.decal(at @ Matrix.Translation((0, 0, .0022)), .080, .080, LABELS[name])
    # Demister slots along the screen, and round vents at the ends.
    for x0 in (-.50, .0, .50):
        part.box((x0, .665, .874), (.34, .030, .006), "trim", .002)
        for k in range(12):
            part.box((x0 - .150 + k * .0272, .665, .877), (.004, .024, .005), "dark")
    for x in (-.735, .755):
        at = Matrix.Translation((x, .480, .722)) @ turned(92, "X")
        part.lathe([(-.03, .040), (.008, .040), (.011, .036), (.008, .032), (-.02, .031)], "trim", 28, at=at @ FACE_Z)
        for k in range(-2, 3):
            part.box((0, k * .012, -.004), (.060 - abs(k) * .008, .003, .018), "plastic", turn=(24, 0, 0), at=at)
    # Square hood over the driver's display.
    for mat, grow in (("flock", 1.0), ("trim", .945)):
        rows = []
        for y in (.60, .52, .44, .392, .372, .366):
            tuck = grow * (.98 if y == .366 else 1.0)
            row = []
            for a in range(-20, 201, 8):
                c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
                r = (abs(c) ** 3.6 + abs(s) ** 3.6) ** (-1 / 3.6)
                row.append((DRIVER + c * r * .174 * tuck, y, .925 + max(s * r, -.32) * .108 * tuck))
            rows.append(row)
        part.grid(rows, mat)
        if grow == 1.0:
            part.tube(rows[-1], .0058, "trim", 8)
    at = Matrix.Translation((DRIVER, .442, .933)) @ turned(90 - 14, "X")
    part.box((0, 0, -.004), (.286, .168, .030), "plastic", .010, at=at, steps=3)
    for x in (-.134, .134):
        for y in (-.075, .075):
            part.bolt(at @ Vector((x, y, .011)), at.to_3x3() @ Vector((0, 0, 1)), .0036)
    # Steering column.
    part.tube([(DRIVER, .30, .738), (DRIVER, .70, .54)], .022, "metal", 18)
    part.box((DRIVER, .425, .682), (.110, .13, .070), "plastic", .018, turn=(-28, 0, 0), steps=3)
    # Navigation screen on a ball arm, with the rolled road book beside it.
    nav = Matrix.Translation((-DRIVER - .06, .440, .950)) @ turned(6, "Z") @ turned(72, "X")
    part.box((0, 0, 0), (.262, .146, .030), "plastic", .012, at=nav, steps=4)
    part.box((0, .012, .0150), (.240, .112, .002), "gloss", at=nav)
    part.decal(nav @ Matrix.Translation((0, .012, .0165)), .230, .102, (0, 0, 1, 1), "trip")
    for k in range(6):
        part.box((-.090 + k * .036, -.0585, .016), (.024, .011, .005), "rubber", .002, at=nav)
    part.tube(bend([nav @ Vector((0, 0, -.01)), nav @ Vector((0, -.01, -.05)), (-DRIVER - .06, .520, .880)], .03), .012, "trim", 12)
    book = Matrix.Translation((.625, .440, .925)) @ turned(-8, "Z") @ turned(70, "X")
    part.box((0, 0, 0), (.150, .120, .046), "trim", .010, at=book, steps=3)
    part.decal(book @ Matrix.Translation((0, 0, .0236)), .118, .090, (.0, .60, .4, .85))
    for y in (-.052, .052):
        part.lathe([(-.060, .010), (.060, .010)], "anodised", 16, at=book @ Matrix.Translation((0, y, .018)))
        part.lathe([(.075, .012), (.088, .011), (.090, .0005)], "trim", 16, at=book @ Matrix.Translation((0, y, .010)))
    # Two-way radio with a curly lead, on the tunnel side of the panel.
    part.box((.215, .465, .660), (.130, .050, .046), "plastic", .006, steps=3)
    part.box((.215, .4385, .667), (.060, .003, .018), "gloss", .001)
    for x in (.168, .262):
        part.lathe([(0, .010), (.014, .009), (.015, .0005)], "trim", 16, at=Matrix.Translation((x, .440, .660)) @ turned(-90, "Z"))
    part.box((.215, .420, .565), (.052, .028, .078), "trim", .010, steps=3)
    curl = [Vector((.255 + .007 * math.cos(k * 1.1), .440 + .007 * math.sin(k * 1.1), .640 - .16 * math.sin(math.pi * k / 90) * (1 - .45 * k / 90))) for k in range(91)]
    part.tube(curl, .0022, "rubber", 6)


def door(part, side):
    """Folded alloy panel with a pressed cross, a pull strap and a pocket."""
    x = INSIDE * side
    columns, heights = [.60 - 1.02 * k / 28 for k in range(29)], [.215 + .575 * k / 18 for k in range(19)]
    rows = []
    for z in heights:
        row = []
        for y in columns:
            u, v = (y - .09) / .51, (z - .50) / .285
            cross = max(0, 1 - min(abs(u - v), abs(u + v)) / .16) * min(1, (1 - max(abs(u), abs(v))) / .12)
            edge = min(1, (1 - max(abs(u), abs(v))) / .05)
            row.append((x - side * (.030 - .012 * max(0, edge) + .009 * cross), y, z))
        rows.append(row)
    part.grid(rows, "interior")
    part.grid([[(x - side * d, y, z) for y in columns] for d, z in ((.030, .790), (.042, .800), (.044, .818), (.026, .832), (0, .834))], "padding")
    for y in (.575, .34, .09, -.16, -.395):
        for z in (.232, .772):
            part.bolt((x - side * .031, y, z), (-side, 0, 0), .0050)
    part.box((x - side * .056, -.16, .545), (.070, .42, .070), "padding", .024, steps=4)
    part.box((x - side * .038, .30, .345), (.036, .42, .19), "plastic", .012, steps=3)
    part.box((x - side * .058, .30, .425), (.006, .40, .020), "trim", .003)
    strap = [(0, .46, .690), (.032, .44, .694), (.046, .39, .700), (.046, .31, .700), (.032, .26, .694), (0, .24, .690)]
    part.grid([[(x - side * (.020 + d), y, z - .015), (x - side * (.022 + d), y, z), (x - side * (.020 + d), y, z + .015)] for d, y, z in strap], "strap")
    part.tube(bend([(x - side * .024, .545, .700), (x - side * .056, .530, .700), (x - side * .058, .485, .694)], .012), .0065, "red", 10)
    part.decal(Matrix.Translation((x - side * .0165, .055, .705)) @ turned(-90 * side, "Z") @ turned(90, "X"), .070, .070, LABELS["warning"])


def cage(part):
    hoop = -.62

    def bar(points, r=.0215, bends=.08):
        part.tube(bend(points, bends), r, "cage", 16)

    def weld(p, along, r=.0215):
        turn = Vector((1, 0, 0)).rotation_difference(Vector(along).normalized()).to_matrix().to_4x4()
        part.lathe([(-.006, r), (-.003, r + .0028), (.001, r + .0022), (.004, r + .003), (.007, r)], "weld", 18, at=Matrix.Translation(p) @ turn)
    for s in (1, -1):
        # Pillar beside the screen, along the roof, down behind the seats.
        bar([(.775 * s, .690, .20), (.785 * s, .660, .60), (.775 * s, .610, .860), (.700 * s, .335, 1.350), (.665 * s, .235, 1.405), (.665 * s, hoop, 1.405)])
        bar([(.765 * s, hoop, .20), (.775 * s, hoop, .80), (.715 * s, hoop, 1.300), (.640 * s, hoop, 1.418), (0, hoop, 1.422)])
        bar([(.665 * s, hoop, 1.405), (.660 * s, -1.62, 1.400), (.735 * s, -1.68, .82), (.740 * s, -1.68, .30)], bends=.12)
        bar([(.775 * s, .640, .34), (.770 * s, hoop, .64)], .0190)
        bar([(.775 * s, .640, .62), (.770 * s, hoop, .34)], .0190)
        bar([(.700 * s, hoop, .32), (-.600 * s, hoop, 1.32)], .0190)
        bar([(.650 * s, .160, 1.408), (-.600 * s, hoop + .03, 1.416)], .0180)
        bar([(.705 * s, hoop, 1.20), (.735 * s, -1.66, .52)], .0190)
        weld((.777 * s, .625, .800), (0, -.12, 1))
        weld((.665 * s, -.30, 1.405), (0, 1, 0))
        weld((.690 * s, .570, .815), (1, 0, 0), .019)
        # Drilled gusset at the corner of the roof.
        part.add([(.655 * s, y, z) for y, z in ((hoop + .02, 1.385), (hoop + .16, 1.385), (hoop + .02, 1.245))] + [(.663 * s, y, z) for y, z in ((hoop + .02, 1.385), (hoop + .16, 1.385), (hoop + .02, 1.245))],
                 [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)], "cage")
        for pad in ([(.752 * s, .530, 1.005), (.700 * s, .335, 1.350), (.672 * s, .255, 1.396)], [(.665 * s, .10, 1.405), (.665 * s, -.56, 1.405)]):
            path = bend(pad, .08, 4)
            part.tube(path, .0360, "padding", 18)
            for t in (.10, .5, .90):
                i = min(int(t * (len(path) - 1)), len(path) - 2)
                q, d = path[i].lerp(path[i + 1], .5), path[i + 1] - path[i]
                turn = Vector((1, 0, 0)).rotation_difference(d.normalized()).to_matrix().to_4x4()
                part.lathe([(-.004, .0350), (-.0035, .0378), (.0035, .0378), (.004, .0350)], "strap", 18, at=Matrix.Translation(q) @ turn)
        # Grab handle for climbing in.
        part.tube(bend([(.742 * s, .545, .965), (.690 * s, .500, .985), (.662 * s, .400, 1.165), (.712 * s, .420, 1.200)], .035), .0105, "rubber", 12)
    bar([(-.690, .300, 1.372), (-.40, .325, 1.398), (0, .332, 1.404), (.40, .325, 1.398), (.690, .300, 1.372)], .0200, .15)
    bar([(-.775, .570, .800), (.775, .570, .800)], .0190)
    bar([(-.765, hoop, .74), (.765, hoop, .74)], .0190)
    bar([(-.660, -1.60, 1.392), (.660, -1.60, 1.392)], .0190)


def roof(part):
    rows = []
    for k in range(9):
        y = .33 - 2.05 * k / 8
        rows.append([(x, y, 1.452 - .030 * abs(x / .70) ** 3 - .030 * max(0, (y - .18) / .15) - .02 * max(0, (-1.5 - y) / .2)) for x in [-.70 + 1.40 * i / 16 for i in range(17)]])
    part.grid(rows, "interior")
    for y in (-.18, -.95, -1.35):  # Pressed ribs
        part.tube([(x, y, 1.448 - .030 * abs(x / .70) ** 3) for x in [-.66 + 1.32 * i / 12 for i in range(13)]], .010, "interior", 8)
    # Overhead console with switches for the lamps on the roof.
    console = Matrix.Translation((0, .060, 1.424)) @ turned(6, "X")
    part.box((0, 0, 0), (.330, .140, .034), "plastic", .010, at=console, steps=3)
    for k in range(6):
        here = console @ Matrix.Translation((-.125 + k * .050, -.010, -.017)) @ turned(180, "X")
        part.box((0, 0, .002), (.030, .046, .006), "trim", .002, at=here)
        part.box((0, 0, .007), (.022, .038, .006), "gloss", .002, turn=(9 if k % 3 else -9, 0, 0), at=here)
        part.box((0, .013, .0108), (.010, .003, .0008), ("green", "red", "green", "blue", "green", "red")[k], turn=(9 if k % 3 else -9, 0, 0), at=here)
    part.tube(bend([(0, .345, 1.392), (0, .310, 1.375), (0, .275, 1.352)], .02), .0070, "trim", 10)
    part.box((0, .268, 1.326), (.270, .028, .072), "plastic", .014, steps=4)
    part.box((0, .2525, 1.326), (.250, .003, .055), "mirror", .0014)
    part.tube(bend([(.30, .285, 1.385), (.31, .27, 1.33), (.33, .20, 1.26), (.36, .12, 1.23)], .05), .0045, "trim", 8)
    part.lathe([(-.020, .010), (-.004, .013), (.018, .015), (.020, .012), (.012, .010)], "trim", 14, at=Matrix.Translation((.366, .110, 1.224)) @ turned(40, "Y"))
    part.box((-.02, -.45, 1.415), (.14, .10, .045), "plastic", .008, steps=3)


def load_bay(part):
    """What the crew carry: fuel cell, tools, water and a jack, strapped to a plate."""
    part.box((0, -1.24, .315), (1.02, 1.12, .016), "metal", .003)
    for k in range(9):
        part.box((-.44 + k * .11, -1.24, .326), (.030, 1.06, .008), "rubber", .002)
    part.box((-.22, -1.38, .480), (.48, .62, .30), "plastic", .030, steps=4)
    part.lathe([(0, .070), (.014, .068), (.018, .040), (.030, .038), (.032, .0005)], "anodised", 28, at=Matrix.Translation((-.22, -1.38, .630)) @ FACE_Z)
    for y in (-1.56, -1.20):
        part.grid([[(x, y + d, z) for d in (-.02, .02)] for x, z in ((-.480, .325), (-.470, .632), (-.450, .640), (.010, .640), (.030, .632), (.040, .325))], "belt")
    part.box((.28, -1.48, .420), (.36, .40, .19), "anodised", .012, steps=3)
    for x in (.18, .38):
        part.box((x, -1.277, .450), (.050, .010, .036), "metal", .003)
    part.box((.28, -1.05, .400), (.34, .24, .15), "red", .014, steps=3)
    part.lathe([(-.20, .001), (-.20, .05), (-.18, .062), (.14, .062), (.17, .04), (.18, .001)], "red", 28, at=Matrix.Translation((-.16, -.80, .400)))
    for x in (-.28, -.06):
        part.lathe([(-.012, .0625), (-.012, .0645), (.012, .0645), (.012, .0625)], "metal", 28, at=Matrix.Translation((x, -.80, .400)))
    # Cargo net across the rear side windows.
    for s in (1, -1):
        for k in range(7):
            part.tube([(.752 * s, -.74 - k * .13, .84), (.700 * s, -.74 - k * .13, 1.33)], .0026, "trim", 5)
        for k in range(4):
            t = .1 + k * .26
            part.tube([((.752 - .052 * t) * s, -.70, .84 + .49 * t), ((.752 - .052 * t) * s, -1.56, .84 + .49 * t)], .0026, "trim", 5)
