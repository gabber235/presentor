"""The inside of the canopy as the pilot sees it: posts, sill, coaming, panel."""

import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from plane import SUN, canopy_point
from solid import BRASS, CLOTH, DIAL, GLASS, METAL, PAINT, RUBBER, Model, bake, box, flat, grid, loft, partition, smooth, tube, turned, unit, write

SIZE = 2048
FRAME, BLACK, GASKET, SCREW, WHITE, PANEL, KNOB, RED, BRASS_TONE, LINING, TROUSERS = range(11)


def spot(index, u=.5, v=.5):
    """A place in the swatch of [index]: eight of them to a row, two rows."""
    return ((index % 8 + .08 + .84 * np.clip(u, 0, 1)) / 8, (index // 8 + .08 + .84 * np.clip(v, 0, 1)) / 8)


def rail(model, path, wide, thick, colour, material, out=None, corner=.32):
    """A metal strip with rounded edges following the skin of the canopy."""
    path = np.asarray(path, float)
    along = unit(np.gradient(path, axis=0))
    middle = np.array([0, path[:, 1].mean() - .1, .8])
    turn = []
    for cx, cy, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for a in np.radians(np.linspace(start, start + 90, 3)):
            r = corner * thick
            turn.append((cx * (wide / 2 - r) + r * np.cos(a), cy * (thick / 2 - r) + r * np.sin(a)))
    rings, uv = [], []
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    for p, d, l in zip(path, along, length):
        o = unit(p - middle) if out is None else np.asarray(out, float)
        o = unit(o - d * np.dot(o, d))
        s = np.cross(d, o)
        rings.append([p + s * a + o * b for a, b in turn])
        uv += [spot(colour, (l * 3) % 1 * .98, .5 + .45 * a / (wide / 2)) for a, _ in turn]
    points, faces = loft(rings)
    model.add(points, faces, np.vstack([uv, [uv[0], uv[-1]]]), material)
    return along


def screw(model, at, out, size=.0055, around=12):
    points, faces = turned([(-.002, size), (.0008, size), (.002, size * .75), (.0024, 0)], at, out, around)
    model.add(points, faces, spot(SCREW), METAL)
    side = unit(np.cross(out, [.3, .5, .8]))
    points, faces = box((-size * .8, -size * .14, 0), (size * .8, size * .14, .0004))
    frame = np.stack([side, np.cross(out, side), unit(out)])
    model.add(np.asarray(at) + unit(out) * .0022 + points @ frame, faces, spot(BLACK), RUBBER)


def windscreen(model):
    centre = np.array([0, -1.0, .9])
    for t in (.255, .745):
        path = np.array([canopy_point(s, t) for s in np.linspace(2.50, 3.14, 26)])
        rail(model, path, .046, .020, FRAME, METAL)
        inward = unit(centre - path)
        rail(model, path + inward * .012, .056, .006, GASKET, RUBBER)
        rail(model, path + inward * .018, .034, .006, FRAME, METAL)
        for i in range(2, 25, 4):
            screw(model, path[i] + inward[i] * .0212, inward[i])
    arch = np.array([canopy_point(3.10, t) for t in np.linspace(0, 1, 44)])
    rail(model, arch, .05, .024, FRAME, METAL)
    inward = unit(centre - arch)
    rail(model, arch + inward * .014, .036, .006, FRAME, METAL)
    for i in range(3, 42, 4):
        screw(model, arch[i] + inward[i] * .0172, inward[i])
    hoop = np.array([canopy_point(3.80, t) for t in np.linspace(0, 1, 24)])
    rail(model, hoop, .075, .035, FRAME, METAL)
    for side in (0.0, 1.0):
        sill = np.array([canopy_point(s, side) for s in np.linspace(2.5, 4.4, 22)])
        rail(model, sill, .05, .03, FRAME, METAL)


def coaming(model):
    """The dull black shelf over the panel, with a soft rolled edge."""
    rows, uv = [], []
    across = np.linspace(-1, 1, 61)
    profile = [(-.28, .690), (-.36, .706), (-.44, .712), (-.50, .708), (-.522, .702), (-.534, .690), (-.536, .676), (-.528, .664), (-.514, .658), (-.50, .660), (-.46, .664)]
    for y, z in profile:
        half = np.interp(-y, [.28, .36, .54], [.40, .46, .53])
        droop = .10 * np.abs(across) ** 3.2
        rows.append(np.stack([across * half, y + .05 * across**2, z - droop], 1))
        uv += [spot(BLACK, a * .5 + .5, (y + .56) * 3) for a in across]
    points = np.array(rows).reshape(-1, 3)
    faces = grid(len(profile), 61)
    normals = smooth(points, faces)
    if normals[2 * 61 + 30][2] < 0:
        faces = faces[:, ::-1]
    model.add(points, faces, uv, RUBBER)


def disc(model, centre, out, up, reach, uv_box, finish, rings=3, around=48, dome=0.0):
    """A round face that carries a picture."""
    out, up = unit(out), unit(up)
    right = np.cross(up, out)
    points, uv = [], []
    u0, v0, side = uv_box
    for r in np.linspace(0, 1, rings):
        for a in np.linspace(0, 2 * np.pi, around, endpoint=False):
            x, y = r * np.cos(a), r * np.sin(a)
            points.append(np.asarray(centre) + right * x * reach + up * y * reach + out * dome * (1 - r * r))
            uv.append((u0 + side * (.5 + .497 * x), v0 + side * (.5 - .497 * y)))
    points = np.array(points)
    faces = grid(rings, around, wrap=True)
    if smooth(points, faces)[around] @ out < 0:
        faces = faces[:, ::-1]
    model.add(points, faces, np.array(uv), finish)


def bezel(model, centre, out, reach, deep=.012):
    points, faces = turned([(-.03, reach * 1.18), (deep * .6, reach * 1.18), (deep, reach * 1.13), (deep, reach * 1.05), (deep * .5, reach * 1.0), (0, reach * .985), (-.004, reach * .985), (-.004, 0)], centre, out, 26)
    model.add(points, faces, spot(BLACK), RUBBER)


POD = np.array([.150, -.480, .776])
POD_OUT = unit([0, -.80, .60])
POD_UP = unit(np.cross(POD_OUT, [1, 0, 0]))
POD_UP = POD_UP if POD_UP[2] > 0 else -POD_UP
POD_REACH = .050


def pod(model):
    """The direction finder's dial on its own little mount."""
    c = POD
    profile = [(-.055, 0), (-.055, .030), (-.050, .040), (-.036, .050), (-.012, .0585), (.006, .0600), (.0095, .0590), (.0105, .0570), (.0105, .0535), (.007, .0512), (.001, .0503), (-.003, .0500)]
    points, faces = turned(profile + [(-.003, 0)], c, POD_OUT, 72)
    model.add(points, faces, spot(BLACK, .5, .2), PAINT)
    disc(model, c - POD_OUT * .0022, POD_OUT, POD_UP, POD_REACH, (0, .5, .5), DIAL, 4, 72)
    for a in np.radians([45, 135, 225, 315]):
        right = np.cross(POD_UP, POD_OUT)
        place = c + (right * np.cos(a) + POD_UP * np.sin(a)) * .0552 + POD_OUT * .0106
        screw(model, place, POD_OUT, .0024)
    foot = c - POD_OUT * .03
    points, faces = tube([foot, foot + [0, .012, -.03], [c[0], -.445, .705]], [.016, .013, .017], 16)
    model.add(points, faces, spot(PANEL), METAL)
    points, faces = turned([(0, .026), (.004, .026), (.007, .022), (.008, .017)], (c[0], -.445, .706), (0, 0, 1), 24)
    model.add(points, faces, spot(PANEL), METAL)


def needle():
    """The brass pointer, lying along y with its hub at the origin."""
    model = Model()
    outline = [(0, .0445), (.0052, .0315), (.0021, .0320), (.0016, .010), (.0062, .004), (.0066, 0), (.0062, -.004), (.0017, -.010), (.0021, -.026), (.0042, -.030), (.0042, -.0385), (0, -.0360)]
    right = [(x, y) for x, y in outline]
    left = [(-x, y) for x, y in outline[::-1][1:-1]]
    edge = np.array(right + left)
    n = len(edge)
    spine = np.stack([np.zeros(n), edge[:, 1]], 1)
    low = np.column_stack([edge, np.full(n, .0)])
    mid = np.column_stack([edge, np.full(n, .0007)])
    top = np.column_stack([spine * .985, np.full(n, .0017)])
    points = np.vstack([low, mid, top])
    faces = grid(3, n, wrap=True)
    points, faces = flat(points, faces)
    if smooth(points, faces)[np.argmax(points[:, 2])][2] < 0:
        faces = faces[:, ::-1]
    model.add(points, faces, spot(BRASS_TONE), BRASS)
    points, faces = turned([(-.004, .0050), (.0012, .0072), (.0026, .0070), (.0034, .0058), (.0036, .0034), (.0030, .0026), (.0030, 0)], (0, 0, 0), (0, 0, 1), 36)
    model.add(points, faces, spot(BRASS_TONE), BRASS)
    return model


def panel(model):
    y = -.405
    points, uv = [], []
    for z in np.linspace(.655, .26, 18):
        for x in np.linspace(-.50, .50, 36):
            points.append((x, y + .05 * (x / .5) ** 2, z))
            uv.append(spot(PANEL, x + .5, (z - .26) / .4))
    faces = grid(18, 36)
    if smooth(np.array(points), faces)[36 * 8 + 18][1] > 0:
        faces = faces[:, ::-1]
    model.add(points, faces, uv, RUBBER)
    out = np.array([0, -1.0, .06])
    spots = [(-.27, .565, 1), (-.165, .565, 2), (-.06, .565, 3), (-.27, .455, 3), (-.165, .455, 0), (-.06, .455, 1), (.30, .575, 2), (.30, .50, 0)]
    for x, z, face in spots:
        reach = .043 if x < .2 else .029
        centre = np.array([x, y - .004, z])
        bezel(model, centre, out, reach)
        disc(model, centre - [0, .001, 0], out, (0, .06, 1), reach, (.5 + .25 * (face % 2), .5 + .25 * (face // 2), .25), DIAL, 2, 26)
        for a in np.radians([45, 135, 225, 315]):
            if reach > .04:
                screw(model, centre + np.array([np.cos(a), 0, np.sin(a)]) * reach * 1.36 - [0, .001, 0], out, .0036, 7)
    for z in (.575, .515, .455):
        points, faces = box((.07, y - .012, z - .026), (.235, y + .01, z + .026))
        model.add(points, faces, spot(BLACK), RUBBER)
        for x in (.092, .213):
            points, faces = turned([(0, .012), (.012, .0115), (.0145, .010), (.0145, 0)], (x, y - .012, z), (0, -1, 0), 16)
            model.add(points, faces, spot(KNOB), RUBBER)
            points, faces = box((x - .001, y - .0272, z + .002), (x + .001, y - .0262, z + .010))
            model.add(points, faces, spot(WHITE), RUBBER)
        points, faces = box((.112, y - .0128, z - .010), (.192, y - .0118, z + .012))
        model.add(points, faces, spot(GASKET), DIAL)
    for i, x in enumerate(np.linspace(-.30, .30, 13)):
        points, faces = turned([(0, .0055), (.004, .005), (.004, .002)], (x, y, .365), (0, -1, 0), 9)
        model.add(points, faces, spot(SCREW), METAL)
        lean = .008 if i % 4 else -.008
        points, faces = tube([(x, y - .002, .365), (x, y - .013, .365 + lean), (x, y - .017, .365 + lean * 1.25)], [.0018, .0027, .0026], 7)
        model.add(points, faces, spot(RED if i == 11 else SCREW), METAL)


def walls(model):
    for side in (-1, 1):
        points, uv = [], []
        for t in np.linspace(0, 1, 16):
            for y in np.linspace(-.30, -1.7, 50):
                rib = .006 * np.cos((y + .3) * 2 * np.pi / .22) ** 12
                points.append((side * (.525 - .06 * t**2 - rib), y, .70 - .66 * t))
                uv.append(spot(LINING, -y * 1.7 % 1 * .9, t))
        points = np.array(points)
        faces = grid(16, 50)
        if smooth(points, faces)[50 * 8 + 25][0] * side > 0:
            faces = faces[:, ::-1]
        model.add(points, faces, uv, RUBBER)
        points, faces = tube([(side * .485, y, .52 + .05 * (y + 1)) for y in np.linspace(-.32, -1.6, 12)], .013, 14)
        model.add(points, faces, spot(LINING, .5, .2), PAINT)
    points, faces = box((-.5, -1.7, -.02), (.5, -.3, .03))
    model.add(points, faces, spot(BLACK), RUBBER)
    points, faces = box((-.46, -.42, -.0), (.46, -.36, .27))
    model.add(points, faces, spot(BLACK), RUBBER)
    points, faces = tube([(-.43, -.62, .50), (-.43, -.60, .585)], .006, 10)
    model.add(points, faces, spot(SCREW), METAL)
    points, faces = turned([(-.018, 0), (-.015, .012), (0, .018), (.015, .012), (.018, 0)], (-.43, -.598, .60), (0, 0, 1), 24)
    model.add(points, faces, spot(KNOB), RUBBER)


def leg(model, side, seed):
    rng = np.random.default_rng(seed)
    wave = rng.random(8) * 2 * np.pi
    bones = np.array([(.105, -1.36, .335), (.118, -1.10, .395), (.146, -.86, .452), (.165, -.70, .487), (.170, -.60, .478), (.168, -.535, .415), (.160, -.47, .28), (.150, -.40, .10)])
    t = np.linspace(0, len(bones) - 1, 64)
    path = np.stack([np.interp(t, range(len(bones)), bones[:, i]) for i in range(3)], 1)
    kernel = np.hanning(13) / np.hanning(13).sum()
    padded = np.vstack([np.repeat(path[:1], 6, 0), path, np.repeat(path[-1:], 6, 0)])
    path = np.stack([np.convolve(padded[:, i], kernel, "valid") for i in range(3)], 1)
    radius = np.interp(t, range(len(bones)), [.094, .092, .084, .076, .071, .067, .064, .062])
    along = unit(np.gradient(path, axis=0))
    rings, uv = [], []
    for i, (p, d, r) in enumerate(zip(path, along, radius)):
        right = np.array([1.0, 0, 0])
        up = unit(np.cross(right, d))
        up = up if up[2] > 0 or up[1] > 0 else -up
        k = t[i]
        near_knee = np.exp(-((k - 4.6) / .8) ** 2)
        near_hip = np.exp(-((k - .6) / .9) ** 2)
        for a in np.linspace(0, 2 * np.pi, 44, endpoint=False):
            fold = .030 * np.sin(k * 11 + 2.6 * np.sin(a + wave[0]) + wave[1]) * (.25 + near_knee + near_hip)
            fold += .022 * np.sin(k * 4.2 + 3.1 * np.sin(a * 2 + wave[2])) + .012 * np.sin(a * 3 + k * 2 + wave[3])
            fold += .045 * near_knee * np.cos(a - np.pi / 2) ** 2
            rings.append((p + right * np.cos(a) * r * (1.02 + fold) + up * np.sin(a) * r * (.96 + fold)) * (side, 1, 1))
            uv.append(spot(TROUSERS, abs(a / np.pi - 1), k / 7))
    points, faces = np.array(rings), grid(len(path), 44, wrap=True)
    middle = np.repeat(path * (side, 1, 1), 44, axis=0)
    if (smooth(points, faces) * (points - middle)).sum() < 0:
        faces = faces[:, ::-1]
    model.add(points, faces, uv, CLOTH)


def gauge(d, x, y, side, kind):
    """A dial nobody can read a number from: marks, a coloured arc, a hand."""
    m, r = side / 2, side * .485
    d.ellipse([x, y, x + side, y + side], fill=(23, 25, 28))
    mark = (214, 210, 192)

    def ray(turn, a, b, wide, colour=mark):
        s, c = np.sin(turn), -np.cos(turn)
        d.line([x + m + s * r * a, y + m + c * r * a, x + m + s * r * b, y + m + c * r * b], fill=colour, width=wide)

    if kind == "finder":
        for i in range(72):
            big = i % 6 == 0
            ray(i * np.pi / 36, .97, .80 if big else .89, 9 if big else 4)
        s = side / 2
        d.polygon([(x + s - 20, y + side * .115), (x + s + 20, y + side * .115), (x + s, y + side * .165)], fill=(214, 96, 40))
        d.ellipse([x + m - r * .56, y + m - r * .56, x + m + r * .56, y + m + r * .56], outline=(70, 74, 78), width=4)
        return
    if kind == 0:
        d.pieslice([x + 8, y + 8, x + side - 8, y + side - 8], 180, 360, fill=(84, 132, 160))
        d.pieslice([x + 8, y + 8, x + side - 8, y + side - 8], 0, 180, fill=(92, 66, 44))
        d.line([x + 8, y + m, x + side - 8, y + m], fill=mark, width=5)
        d.line([x + m - r * .5, y + m, x + m - r * .15, y + m, x + m, y + m + r * .14, x + m + r * .15, y + m, x + m + r * .5, y + m], fill=(236, 150, 50), width=8)
        return
    if kind == 2:
        d.arc([x + side * .10, y + side * .10, x + side * .90, y + side * .90], 150, 290, fill=(70, 140, 84), width=int(side * .045))
    for i in range(0, 60 if kind != 3 else 36):
        turn = i / (60 if kind != 3 else 36) * 2 * np.pi
        big = i % 5 == 0 if kind != 3 else i % 3 == 0
        ray(turn, .93, .78 if big else .86, 6 if big else 3)
    ray({1: 2.2, 2: 3.9, 3: 1.1}[kind], -.18, .74, 9)
    if kind == 1:
        ray(5.1, -.1, .46, 12)
    d.ellipse([x + m - 12, y + m - 12, x + m + 12, y + m + 12], fill=(60, 62, 64))


def paint(path):
    rng = np.random.default_rng(8)
    pixels = np.zeros((SIZE, SIZE, 3))
    base = {FRAME: (118, 126, 126), BLACK: (30, 31, 33), GASKET: (20, 20, 21), SCREW: (150, 150, 146), WHITE: (255, 255, 255),
            PANEL: (62, 66, 68), KNOB: (24, 24, 26), RED: (170, 40, 30), BRASS_TONE: (222, 172, 84), LINING: (112, 124, 98), TROUSERS: (112, 106, 88)}
    cell = SIZE // 8
    for index, colour in base.items():
        y, x = index // 8 * cell, index % 8 * cell
        noise = np.asarray(Image.fromarray((rng.random((cell // 2, cell // 2)) * 255).astype(np.uint8)).resize((cell, cell), Image.BICUBIC), float) / 255 - .5
        cloud = np.asarray(Image.fromarray((rng.random((9, 9)) * 255).astype(np.uint8)).resize((cell, cell), Image.BICUBIC), float) / 255 - .5
        patch = np.array(colour, float) * (1 + (0 if index == WHITE else 1) * (noise * .16 + cloud * .16))[..., None]
        if index == FRAME:
            picture = Image.new("L", (cell * 2, cell * 2), 0)
            d = ImageDraw.Draw(picture)
            for _ in range(70):
                a, b = rng.random(2) * cell * 2
                reach, lean = rng.exponential(60), rng.normal() * .35
                d.line([(a, b), (a + reach, b + reach * lean)], fill=int(rng.integers(40, 170)), width=int(rng.integers(1, 3)))
            marks = np.asarray(picture.filter(ImageFilter.GaussianBlur(.8)).resize((cell, cell), Image.LANCZOS), float) / 255
            v = np.abs(np.linspace(-1, 1, cell))[:, None]
            worn = np.clip((v - .80) * 9 + noise * 2.4 + cloud * 1.6, 0, 1)
            patch = patch * (1 + marks[..., None] * .5) * (1 - worn[..., None]) + np.array((176, 172, 160)) * worn[..., None]
        pixels[y:y + cell, x:x + cell] = patch
    image = Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(image)
    half = SIZE // 2
    gauge(d, 0, half, half, "finder")
    for kind in range(4):
        gauge(d, half + kind % 2 * half // 2, half + kind // 2 * half // 2, half // 2, kind)
    image.save(path, optimize=True)


def frame():
    model = Model()
    windscreen(model)
    coaming(model)
    return model


def cabin():
    model = Model()
    parts = [walls, windscreen, panel, coaming, pod, lambda m: leg(m, 1, 4), lambda m: leg(m, -1, 11)]
    for model.layer, part in enumerate(parts):
        part(model)
    return model


def pane():
    """The glass over the dial of the direction finder."""
    model = Model()
    disc(model, POD + POD_OUT * .0065, POD_OUT, POD_UP, .0535, (0, .5, .5), GLASS, 10, 64, dome=.0035)
    return model


def finish(path, make, reach, slack):
    write(path, *partition(*bake(make(), SUN, reach=reach), slack=slack))


if __name__ == "__main__":
    out = sys.argv[1]
    paint(f"{out}/cockpit.png")
    jobs = [("cockpit", frame, .8, 6e-4), ("cabin", cabin, .35, 1.2e-3), ("needle", needle, .05, 1e-4), ("pane", pane, .05, 1e-3)]
    with Pool(3) as pool:
        pool.starmap(finish, [(f"{out}/{name}.mesh", make, reach, slack) for name, make, reach, slack in jobs])
