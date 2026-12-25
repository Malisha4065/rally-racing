"""The cabin of the Norrvik Skarn: dashboard, switches, cage, seats and controls."""
import math

from mathutils import Matrix, Vector

from carkit import TAU, Part, bend
from make_car_textures import LABELS

DRIVER = -0.36  # X of the driver; the codriver sits opposite.
FACE_Z = Matrix.Rotation(-TAU / 4, 4, "Y")  # Turns a lathe's axis to local +Z.


def turned(angle, axis):
    return Matrix.Rotation(math.radians(angle), 4, axis)


def cockpit(surface):
    part = Part("Cockpit")
    dashboard(part)
    switch_panel(part)
    floor(part)
    for side in (1, -1):
        door(part, side)
        seat(part, .36 * side)
    cage(part)
    roof(part)
    return part.build()


# --- Dashboard ------------------------------------------------------------------

def dash_point(x, y, z):
    """The dash dips towards the doors and swells over the instruments."""
    return Vector((x, y - .05 * max(0, 1 - abs(x) * 1.2) * (y < .7), z - .028 * abs(x / .79) ** 3))


def dashboard(part):
    wide = [-.79 + 1.58 * k / 40 for k in range(41)]
    profile = [(.87, .952), (.78, .962), (.66, .958), (.58, .950), (.52, .938), (.492, .926), (.480, .912), (.478, .898),
               (.484, .885), (.50, .85), (.52, .80), (.545, .74), (.60, .66), (.64, .60), (.80, .56)]
    rows = [[dash_point(x, y, z) for x in wide] for y, z in profile]
    part.grid(rows, ["flock"] * (40 * 8) + ["carbon"] * (40 * 6))
    # Piping and a row of stitches where the suede meets the carbon.
    part.tube([dash_point(x, .481, .884) for x in wide], .0035, "trim", 6)
    for k in range(120):
        x = -.77 + 1.54 * k / 119
        if abs(x - DRIVER) > .16:
            part.box(dash_point(x, .490, .9215), (.0075, .0022, .0014), "stitch", turn=(32, 0, 0))
    for x in (-.74, -.60, .08, .20, .56, .72):
        p = dash_point(x, .5115, .82)
        part.bolt(p, (0, -.95, .30), .0055)
    # Demister slots under the windscreen, and round air vents.
    for x0 in (-.42, .0, .42):
        part.box((x0, .775, .963), (.30, .040, .008), "trim", .003)
        for k in range(11):
            part.box((x0 - .13 + k * .026, .775, .968), (.004, .032, .006), "dark")
    for x in (-.66, .64):
        at = Matrix.Translation(dash_point(x, .487, .860)) @ turned(8 if x < 0 else -8, "Z") @ turned(72, "X")
        part.lathe([(-.03, .044), (.008, .044), (.011, .040), (.008, .036), (-.02, .035)], "trim", 28, at=at @ FACE_Z)
        for k in range(-2, 3):
            part.box((0, k * .013, -.004), (.066 - abs(k) * .009, .003, .018), "plastic", turn=(24, 0, 0), at=at)
    # Hood over the driver's display, with a bezel bolted on.
    for mat, r, lift in (("flock", 1.0, 0), ("trim", .945, 0)):
        rows = []
        for y in (.62, .55, .47, .41, .378, .372):
            tuck = .985 if y == .372 else 1.0
            rows.append([(DRIVER + math.cos(math.radians(a)) * .176 * r * tuck, y,
                          .925 + max(math.sin(math.radians(a)), -.2) * .120 * r * tuck) for a in range(-14, 195, 8)])
        part.grid(rows, mat)
    lip = [(DRIVER + math.cos(math.radians(a)) * .171, .371, .925 + max(math.sin(math.radians(a)), -.2) * .1165) for a in range(-14, 195, 8)]
    part.tube(lip, .0058, "trim", 8)
    at = Matrix.Translation((DRIVER, .442, .933)) @ turned(90 - 14, "X")
    part.box((0, 0, -.004), (.286, .168, .030), "plastic", .010, at=at, steps=3)
    for x in (-.134, .134):
        for y in (-.075, .075):
            part.bolt(at @ Vector((x, y, .011)), at.to_3x3() @ Vector((0, 0, 1)), .0036)
    # Steering column with its shroud, universal joint and a loom of wires.
    part.tube([(DRIVER, .30, .738), (DRIVER, .70, .54)], .021, "metal", 18)
    for t, r in ((.18, .030), (.30, .034), (.42, .030)):
        p = Vector((DRIVER, .30, .738)).lerp(Vector((DRIVER, .70, .54)), t)
        part.lathe([(-.012, r * .8), (-.010, r), (.010, r), (.012, r * .8)], "dark", 20, at=Matrix.Translation(p) @ turned(90, "Z") @ turned(26, "Y"))
    part.box((DRIVER, .420, .683), (.115, .10, .055), "carbon", .012, turn=(-28, 0, 0), steps=3)
    for k, (dx, r) in enumerate(((-.030, .0045), (-.020, .0035), (.024, .0045), (.033, .003))):
        part.tube(bend([(DRIVER + dx, .36, .735), (DRIVER + dx * 1.6, .40, .665 - k * .006), (DRIVER + dx * 2.6, .52, .64), (DRIVER + dx * 3, .62, .70)],
                       .05), r, ("rubber", "red", "rubber", "blue")[k], 7)
    # Name plate and trip computer on the codriver's side.
    at = Matrix.Translation(dash_point(.30, .5065, .838)) @ turned(73, "X")
    part.box((0, 0, 0), (.176, .040, .004), "trim", .001, at=at)
    part.decal(at @ Matrix.Translation((0, 0, .0025)), .170, .034, LABELS["badge"])
    codriver = Matrix.Translation((-DRIVER + .02, .462, .955)) @ turned(66, "X")
    part.box((0, 0, 0), (.215, .118, .034), "plastic", .010, at=codriver, steps=3)
    part.decal(codriver @ Matrix.Translation((0, .010, .0175)), .180, .080, (0, 0, 1, 1), "trip")
    for k in range(5):
        part.box((-.072 + k * .036, -.045, .018), (.022, .010, .005), "rubber", .002, at=codriver)
    part.tube(bend([(-DRIVER + .02, .49, .925), (-DRIVER + .02, .52, .90)], .02), .014, "dark", 10)


def switch_panel(part):
    """Switch positions match the label sheet."""
    at = Matrix.Translation((-.02, .43, .74)) @ turned(-10, "Z") @ turned(72, "X")
    part.box((0, 0, -.020), (.300, .260, .040), "plastic", .012, at=at, steps=3)
    part.decal(at @ Matrix.Translation((0, 0, .0008)), .278, .238, (.0207, .0179, .4793, .4131))
    normal = at.to_3x3() @ Vector((0, 0, 1))
    for x in (-.141, .141):
        for y in (-.121, .121):
            part.bolt(at @ Vector((x, y, 0)), normal, .0042)
    for row in range(3):
        for k in range(5):
            x, y = -.105 + k * .052, .082 - row * .060
            here = at @ Matrix.Translation((x, y, .0008))
            if row == 0 and k == 2:  # Start button
                part.lathe([(0, .0165), (.006, .0160), (.0075, .0140)], "metal", 24, at=here @ FACE_Z)
                part.lathe([(.005, .0140), (.011, .0132), (.012, .0100), (.0115, .0001)], "red", 24, at=here @ FACE_Z)
                continue
            part.lathe([(0, .0078), (.0035, .0078), (.0040, .0062)], "metal", 6, at=here @ FACE_Z)
            part.lathe([(.0035, .0055), (.0085, .0050), (.0088, .0030)], "metal", 14, at=here @ FACE_Z)
            up = .0095 * (1 if (k + row) % 3 else -1)
            part.tube([(0, 0, .007), (0, up * .55, .0165), (0, up, .0255)], [.0019, .0027, .0036], "metal", 9, at=here)
            if row == 0 and k < 2:  # Red guards over the master switches
                for s in (1, -1):
                    part.box((s * .0095, 0, .010), (.0018, .026, .020), "red", .0006, at=here)
                part.box((0, .0125, .0125), (.0208, .0018, .017), "red", .0006, at=here)
            elif row == 2:
                part.lathe([(0, .0022), (.0015, .0020), (.002, .0001)], ("green", "red", "green", "green", "red")[k], 10,
                           at=here @ Matrix.Translation((.0165, 0, 0)) @ FACE_Z)
    for k in range(3):
        here = at @ Matrix.Translation((-.075 + k * .075, -.096, .0008))
        profile = [(0, .0185), (.004, .0185), (.005, .0155), (.017, .0140), (.0185, .0120), (.0185, .0001)]
        part.lathe(profile, "trim", 24, at=here @ FACE_Z)
        part.box((0, .007, .0188), (.0022, .013, .0012), "paint_white", at=here @ turned((-50, 20, 65)[k], "Z"))


# --- Floor, tunnel and doors ------------------------------------------------------

def floor(part):
    rows = []
    section = [(-.175, .20), (-.160, .30), (-.140, .355), (-.105, .383), (-.05, .392), (0, .394), (.05, .392), (.105, .383), (.140, .355),
               (.160, .30), (.175, .20)]
    for k in range(17):
        rows.append([(x, .86 - 2.0 * k / 16, z) for x, z in section])
    part.grid(rows, "interior")
    wide = [-.79 + 1.58 * k / 26 for k in range(27)]
    part.grid([[(x, .845, z) for x in wide] for z in [.18 + .8 * k / 8 for k in range(9)]], "interior")
    # Carbon tray on the tunnel with the fuse box, looms and brake lines.
    part.box((-.01, .13, .397), (.21, .36, .012), "carbon", .004)
    for x in (-.10, .08):
        for y in (-.03, .13, .29):
            part.bolt((x, y, .403), (0, 0, 1), .0045)
    part.box((.0, -.22, .425), (.16, .20, .060), "plastic", .012, steps=3)
    part.decal(Matrix.Translation((0, -.20, .4555)), .055, .055, LABELS["power"])
    for k, (x, mat, r) in enumerate(((-.135, "rubber", .008), (-.121, "red", .004), (.118, "rubber", .007), (.131, "metal", .0045), (.141, "metal", .0045))):
        z = .372 - (abs(x) - .11) * .9
        part.tube(bend([(x, -.90, z), (x, -.10, z + .006), (x * .97, .30, z), (x * 1.05, .60, z - .02), (x * 1.2, .80, z + .06)], .10),
                  r, mat, 8)
    for y in (-.7, -.42, -.05, .25, .48):
        for s in (1, -1):
            part.box((.128 * s, y, .366), (.046, .010, .024), "trim", .003, turn=(0, 38 * s, 0))
    for side in (1, -1):
        rows = [[(x * side, y, .212) for x in (.17, .33, .47, .61, .76)] for y in [.62 - 1.1 * k / 10 for k in range(11)]]
        part.grid(rows, "carbon")
        # Foot plate with drilled holes and grip strips.
        at = Matrix.Translation((.36 * side, .69, .335)) @ turned(-58, "X")
        part.box((0, 0, 0), (.42, .30, .008), "metal", .003, at=at)
        for row in range(4):
            for k in range(7):
                part.lathe([(.0, .011), (.0015, .0095), (.0016, .0001)], "dark", 12,
                           at=at @ Matrix.Translation((-.165 + k * .055, -.105 + row * .07, .0035)) @ FACE_Z)
    for k, x in enumerate((-.47, -.37, -.25)):  # Pedals
        part.tube([(x, .76, .50), (x, .70, .38), (x, .645, .31)], .009, "metal", 10)
        size = (.058, .012, .090) if k < 2 else (.050, .012, .150)
        part.box((x, .632, .30), size, "metal", .004, turn=(-24, 0, 0))
        for i in range(3 if k < 2 else 5):
            part.box((x, .624 + i * .0085 - .010, .272 + i * .026), (size[0] * .8, .004, .006), "rubber", turn=(-24, 0, 0))


def door(part, side):
    x = .790 * side
    # Carbon card: flat field, a raised frame, and a top roll in suede.
    columns = [.60 - 1.02 * k / 24 for k in range(25)]
    rows = []
    for z in (.27, .285, .30, .40, .52, .64, .74, .76, .775):
        row = []
        for y in columns:
            edge = min(1, (y + .42) / .05, (.60 - y) / .05, (z - .27) / .03, (.775 - z) / .03)
            row.append((x - side * (.030 - .016 * max(0, edge)), y, z))
        rows.append(row)
    part.grid(rows, "carbon")
    part.grid([[(x - side * d, y, z) for y in columns] for d, z in ((.030, .775), (.040, .792), (.044, .815), (.038, .838), (.022, .852), (0, .856))], "flock")
    for y in (.55, .30, .05, -.20, -.37):
        for z in (.292, .752):
            part.bolt((x - side * .030, y, z), (-side, 0, 0), .0042)
    # Side-impact foam, a map pocket, a strap to pull, and the release lever.
    part.box((x - side * .045, -.18, .56), (.055, .34, .26), "foam", .022, steps=3)
    part.box((x - side * .036, .33, .43), (.030, .32, .20), "plastic", .010, steps=3)
    part.tube([(x - side * .050, .19 + .28 * k / 8, .530 - .010 * math.sin(math.pi * k / 8)) for k in range(9)], .005, "trim", 8)
    strap = [(0, .40, .690), (.028, .385, .695), (.040, .34, .700), (.040, .27, .700), (.028, .225, .695), (0, .21, .690)]
    part.grid([[(x - side * (.016 + d), y, z - .013), (x - side * (.018 + d), y, z), (x - side * (.016 + d), y, z + .013)] for d, y, z in strap], "belt")
    for y in (.405, .205):
        part.box((x - side * .018, y, .690), (.006, .022, .034), "metal", .002)
    part.box((x - side * .024, .505, .690), (.014, .060, .044), "trim", .006)
    part.tube(bend([(x - side * .030, .520, .690), (x - side * .046, .505, .690), (x - side * .050, .445, .686)], .012), .006, "red", 10)
    part.decal(Matrix.Translation((x - side * .0145, .10, .665)) @ turned(-90 * side, "Z") @ turned(90, "X"), .075, .075, LABELS["warning"])


# --- Cage -------------------------------------------------------------------------

def cage(part):
    hoop = -.66

    def bar(points, r=.020, bends=.07):
        part.tube(bend(points, bends), r, "cage", 16)

    def weld(p, along, r=.020):
        turn = Vector((1, 0, 0)).rotation_difference(Vector(along).normalized()).to_matrix().to_4x4()
        part.lathe([(-.006, r), (-.003, r + .0028), (.001, r + .0022), (.004, r + .003), (.007, r)], "weld", 18, at=Matrix.Translation(p) @ turn)
    for s in (1, -1):
        bar([(.745 * s, .66, .20), (.750 * s, .64, .60), (.735 * s, .60, .88), (.690 * s, .44, 1.025), (.605 * s, .12, 1.230),
             (.560 * s, -.03, 1.292), (.555 * s, -.30, 1.318), (.555 * s, hoop, 1.318)])
        bar([(.735 * s, hoop, .20), (.75 * s, hoop, .70), (.735 * s, hoop, .93), (.60 * s, hoop, 1.25), (.52 * s, hoop, 1.335), (.40 * s, hoop, 1.350), (0, hoop, 1.352)])
        bar([(.745 * s, .62, .36), (.745 * s, hoop, .66)], .018)
        bar([(.742 * s, .62, .66), (.742 * s, hoop, .34)], .018)
        bar([(.55 * s, hoop, 1.30), (.56 * s, -1.42, .82)], .018)
        bar([(.535 * s, -.05, 1.300), (-.50 * s, hoop + .03, 1.330)], .016)
        bar([(.70 * s, hoop, .28), (-.55 * s, hoop, 1.28)], .018)
        weld((.735 * s, .60, .845), (0, -.2, 1))
        weld((.556 * s, -.36, 1.318), (0, 1, 0))
        weld((.505 * s, -.018, 1.306), (1, 0, 0))
        weld((.715 * s, .60, .82), (1, 0, 0), .018)
        # Folded gusset with lightening holes between pillar and dash bar.
        part.add([(.728 * s, .590, .835), (.728 * s, .590, .925), (.640 * s, .590, .835), (.728 * s, .597, .835), (.728 * s, .597, .925), (.640 * s, .597, .835)],
                 [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)], "cage")
        part.lathe([(-.0045, .012), (.0045, .012), (.0046, .0001)], "dark", 14, at=Matrix.Translation((.705 * s, .5935, .860)) @ turned(90, "Z"))
        part.lathe([(.0045, .012), (-.0045, .012), (-.0046, .0001)], "dark", 14, at=Matrix.Translation((.705 * s, .5935, .860)) @ turned(90, "Z"))
        # Foam round the bars beside the crew's heads, held by ties.
        pads = [[(.668 * s, .345, 1.086), (.605 * s, .120, 1.230), (.568 * s, -.005, 1.285)], [(.556 * s, -.12, 1.302), (.555 * s, -.30, 1.318), (.555 * s, -.60, 1.318)]]
        for pad in pads:
            path = bend(pad, .08, 4)
            part.tube(path, .0335, "padding", 18)
            for t in (.12, .5, .88):
                i = min(int(t * (len(path) - 1)), len(path) - 2)
                q, d = path[i].lerp(path[i + 1], .5), path[i + 1] - path[i]
                turn = Vector((1, 0, 0)).rotation_difference(d.normalized()).to_matrix().to_4x4()
                part.lathe([(-.003, .0325), (-.0025, .0352), (.0025, .0352), (.003, .0325)], "trim", 18, at=Matrix.Translation(q) @ turn)
        # Intercom and lamp wires clipped along the pillar.
        for k in range(3):
            o = Vector((-.014 * s, -.020 - k * .005, -.012 + k * .006))
            part.tube(bend([Vector((.738 * s, .60, .88)) + o, Vector((.692 * s, .44, 1.028)) + o, Vector((.655 * s, .30, 1.12)) + o], .05),
                      .0026, ("trim", "red", "trim")[k], 6)
        for q in ((.722, .555, .925), (.700, .47, 1.0), (.676, .385, 1.062)):
            part.lathe([(-.0035, .0215), (-.003, .0245), (.003, .0245), (.0035, .0215)], "trim", 16,
                       at=Matrix.Translation((q[0] * s, q[1], q[2])) @ Matrix.Rotation(math.radians(90), 4, "Z") @ turned(40, "Y"))
    bar([(-.565, -.02, 1.296), (-.30, .02, 1.330), (0, .03, 1.338), (.30, .02, 1.330), (.565, -.02, 1.296)], .019, .15)
    bar([(-.745, .60, .82), (.745, .60, .82)], .018)
    bar([(-.74, hoop, .74), (.74, hoop, .74)], .018)


def roof(part):
    # Suede headlining with stiffening ribs, and a vent with a slide.
    rows = []
    for k in range(9):
        y = .02 - .98 * k / 8
        rows.append([(x, y, 1.352 + .022 * (1 - (x / .52) ** 2) - .012 * ((y + .45) / .5) ** 2) for x in [-.50 + 1.0 * i / 16 for i in range(17)]])
    part.grid(rows, "flock")
    part.box((0, -.16, 1.352), (.27, .20, .030), "plastic", .012, steps=3)
    for k in range(5):
        part.box((0, -.10 - k * .030, 1.335), (.21, .010, .010), "trim", .002, turn=(30, 0, 0))
    part.box((.10, -.255, 1.334), (.03, .018, .014), "red", .004)
    # Mirror on a ball joint, map light on a stalk, and the intercom box.
    part.tube(bend([(0, .075, 1.342), (0, .085, 1.300), (0, .078, 1.268)], .02), .0065, "trim", 10)
    part.lathe([(-.010, .003), (-.006, .010), (.004, .011), (.010, .004)], "trim", 14, at=Matrix.Translation((0, .080, 1.272)) @ turned(90, "Y"))
    part.box((0, .072, 1.238), (.250, .026, .066), "plastic", .013, steps=4)
    part.box((0, .0575, 1.238), (.232, .003, .050), "mirror", .0014)
    part.tube(bend([(.20, .015, 1.318), (.22, .03, 1.27), (.28, .02, 1.22), (.33, -.04, 1.17)], .05), .0045, "trim", 8)
    part.lathe([(-.020, .010), (-.004, .013), (.018, .015), (.020, .012), (.012, .010)], "trim", 14, at=Matrix.Translation((.337, -.047, 1.164)) @ turned(40, "Y"))
    part.box((-.02, -.45, 1.330), (.13, .09, .040), "plastic", .008, steps=3)
    for x in (-.055, .015):
        part.lathe([(0, .011), (.010, .010), (.011, .0001)], "trim", 16, at=Matrix.Translation((x, -.402, 1.330)) @ turned(90, "Z"))
    # Fire extinguisher behind the crew.
    part.lathe([(-.18, .001), (-.18, .05), (-.16, .062), (.14, .062), (.17, .04), (.18, .001)], "red", 28, at=Matrix.Translation((0, -.86, .30)))
    for x in (-.10, .08):
        part.lathe([(-.012, .0625), (-.012, .0645), (.012, .0645), (.012, .0625)], "metal", 28, at=Matrix.Translation((x, -.86, .30)))


def seat(part, x0):
    """Bucket seat: a curved sheet with raised sides, given some thickness."""
    line = [(.12, .36, .02), (.06, .385, .07), (-.02, .368, .11), (-.10, .35, .13), (-.18, .336, .15), (-.26, .335, .155), (-.32, .345, .155), (-.36, .37, .15),
            (-.395, .43, .155), (-.42, .50, .16), (-.44, .58, .168), (-.46, .66, .17), (-.48, .74, .168), (-.50, .82, .16), (-.515, .89, .13), (-.53, .95, .10),
            (-.55, 1.04, .12), (-.56, 1.09, .15), (-.57, 1.13, .16), (-.578, 1.17, .15), (-.585, 1.20, .12), (-.59, 1.235, .02)]
    half = [.235, .25, .25, .25, .247, .245, .245, .245, .247, .25, .255, .26, .264, .265, .255, .235, .17, .167, .165, .16, .155, .13]
    front, back = [], []
    for i, ((y, z, wing), w) in enumerate(zip(line, half)):
        p, q = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
        a = Vector((0, q[0] - p[0], q[1] - p[1])).normalized()
        out = Vector((0, a.z, -a.y))  # Towards the sitter.
        if out.z < 0 and i < 7:
            out = -out
        row, rear = [], []
        for k in range(-10, 11):
            u = k / 10
            rise = wing * max(0, (abs(u) - .45) / .55) ** 1.7
            v = Vector((x0 + w * math.sin(u * 1.35) / math.sin(1.35), y, z)) + out * rise
            row.append(v)
            rear.append(v - out * .022 + Vector((.022 * (u if abs(u) > .8 else 0), 0, 0)))
        front.append(row)
        back.append(rear)
    part.grid(front, "seat")
    part.grid(back, "carbon")

    def rim(g):
        return g[0] + [r[-1] for r in g[1:]] + g[-1][-2::-1] + [r[0] for r in g[-2::-1]]
    part.grid([rim(front), rim(back)], "trim")
    part.tube(rim(front)[:-1], .006, "seat_edge", 8, closed=True)
    for s in (1, -1):
        part.box((x0 + s * .20, -.22, .30), (.006, .36, .10), "metal", .002)
        for y in (-.36, -.08):
            part.bolt((x0 + s * .204, y, .315), (s, 0, 0), .007)


# --- Controls -----------------------------------------------------------------------

def steering_wheel():
    """The wheel and its two shift paddles."""
    part = Part("SteeringWheel")
    count = 72

    def rim(a, r=.165):
        return Vector((math.cos(a) * r, max(math.sin(a) * r, -r * .90), 0))
    ring, thick = [], []
    for k in range(count):
        a = TAU * k / count
        ring.append(rim(a))
        grip = max(math.exp(-((math.degrees(a) - 14 + 180) % 360 - 180) ** 2 / 900), math.exp(-((math.degrees(a) - 166 + 180) % 360 - 180) ** 2 / 900))
        thick.append(.0148 + .0018 * grip)
    part.tube(ring, thick, "suede", 18, closed=True)
    for k in range(count * 2):  # Baseball stitches on the inside of the rim
        a = TAU * (k + .5) / (count * 2)
        p = rim(a, .1505)
        lean = 32 if k % 2 else -32
        at = Matrix.Translation(p) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.radians(lean), 4, "X")
        part.box((0, 0, .001), (.0020, .0016, .0062), "stitch", at=at)
    part.tube([rim(math.radians(a)) for a in (85, 87.5, 90, 92.5, 95)], .0160, "belt", 18)
    # Three forked spokes milled from plate, with bolts at the rim.
    for a in (0, 180, 270):
        at = Matrix.Rotation(math.radians(a), 4, "Z")
        end = .150 if a != 270 else .137
        for s in (1, -1):
            part.box((.098, s * .0145, -.012), (end - .046, .0085, .0055), "anodised", .0016, turn=(0, 0, -s * 3), at=at)
        part.box((end - .008, 0, -.010), (.020, .044, .0055), "anodised", .002, at=at)
        part.box((.066, 0, -.012), (.018, .036, .0055), "anodised", .002, at=at)
        for s in (1, -1):
            part.bolt(at @ Vector((end - .008, s * .014, -.0072)), (0, 0, 1), .0032)
    # Carbon button plate.
    part.box((0, 0, -.0125), (.146, .106, .020), "carbon", .010, steps=4)
    part.decal(Matrix.Translation((0, 0, -.0021)), .124, .086, (.5092, .0092, .8908, .2738))
    for x in (-.064, .064):
        for y in (-.044, .044):
            part.bolt((x, y, -.0025), (0, 0, 1), .0028)
    for x, y, mat in ((-.045, .024, "red"), (.045, .024, "green"), (-.045, -.022, "blue"), (.045, -.022, "paint_white"), (-.016, -.026, "yellow"), (.016, -.026, "trim")):
        at = Matrix.Translation((x, y, -.0022)) @ FACE_Z
        part.lathe([(0, .0098), (.0030, .0096), (.0036, .0080)], "anodised", 20, at=at)
        part.lathe([(.0025, .0078), (.0062, .0072), (.0068, .0050), (.0064, .0001)], mat, 20, at=at)
    # Quick-release boss.
    part.lathe([(-.075, .024), (-.055, .024), (-.053, .030), (-.040, .030), (-.038, .025), (-.020, .025)], "anodised", 28, at=FACE_Z)
    part.lathe([(-.050, .0305), (-.049, .0325), (-.044, .0325), (-.043, .0305)], "red", 28, at=FACE_Z)
    tilt = math.radians(27)
    place = (DRIVER, .245, .768)
    axes = ((1, 0, 0), (0, math.sin(tilt), math.cos(tilt)), (0, -math.cos(tilt), math.sin(tilt)))
    made = [part.build(place, axes)]
    for name, s in (("PaddleLeft", -1), ("PaddleRight", 1)):
        paddle = Part(name)
        paddle.box((s * .062, .0, -.040), (.050, .030, .004), "anodised", .0015)
        paddle.box((s * .110, .012, -.036), (.058, .074, .0035), "carbon", .0015, turn=(0, s * 8, s * 6))
        made.append(paddle.build(place, axes))
    return made


def display():
    part = Part("Display")
    part.grid([[(-.125, -.0665, 0), (.125, -.0665, 0)], [(-.125, .0665, 0), (.125, .0665, 0)]], "screen", uv=True)
    tilt = math.radians(14)
    return part.build((DRIVER, .4235, .937), ((1, 0, 0), (0, math.sin(tilt), math.cos(tilt)), (0, -math.cos(tilt), math.sin(tilt))),
                      fix_normals=False)


def levers():
    shifter = Part("Shifter")
    # Rubber boot, bent lever, turned knob.
    shifter.lathe([(.0, .046), (.012, .044), (.018, .034), (.026, .037), (.034, .027), (.042, .030), (.050, .020), (.058, .021), (.066, .012)], "rubber", 24, at=FACE_Z)
    shifter.tube(bend([(0, 0, .02), (-.006, .008, .16), (-.030, .010, .36)], .08), .0085, "metal", 14)
    shifter.lathe([(-.034, .010), (-.030, .0145), (-.018, .0165), (.000, .0205), (.018, .0225), (.028, .0190), (.033, .0110), (.034, .0001)], "trim", 24,
                  at=Matrix.Translation((-.0325, .010, .385)) @ FACE_Z)
    shifter.lathe([(.0315, .0130), (.0350, .0110), (.0352, .0001)], "red", 20, at=Matrix.Translation((-.0325, .010, .385)) @ FACE_Z)
    lever = Part("Handbrake")
    for s in (1, -1):
        lever.box((s * .016, .03, .010), (.005, .17, .070), "anodised", .002)
        lever.bolt((s * .0188, 0, .010), (s, 0, 0), .0060)
        lever.bolt((s * .0188, .080, .010), (s, 0, 0), .0045)
    lever.lathe([(-.045, .012), (-.040, .016), (.035, .016), (.040, .010)], "anodised", 20, at=Matrix.Translation((0, .085, .018)) @ turned(90, "Z"))
    lever.tube(bend([(0, 0, .0), (0, .018, .18), (0, .0, .25)], .06), .0100, "metal", 14)
    lever.tube([(0, .002, .215), (0, .001, .222), (0, -.014, .368), (0, -.015, .376)], [.012, .0165, .0165, .012], "suede", 18)
    lever.lathe([(0, .0150), (.006, .0135), (.008, .0001)], "anodised", 18, at=Matrix.Translation((0, -.015, .374)) @ FACE_Z)
    return [shifter.build((-.075, .20, .40)), lever.build((.055, .17, .40))]
