"""The posts and the coaming the pilot looks past at night, and the faces of the
dials for the cabin by day."""

import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from plane import SUN, canopy_point
from solid import METAL, RUBBER, Model, bake, box, grid, loft, partition, smooth, turned, unit, write

CELL = 256
FRAME, BLACK, GASKET, SCREW = range(4)


def spot(index, u=.5, v=.5):
    """A place in the swatch of [index]."""
    return ((index + .08 + .84 * np.clip(u, 0, 1)) / 4, .08 + .84 * np.clip(v, 0, 1))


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
    hoop = np.array([canopy_point(3.80, t) for t in np.linspace(0, 1, 24)])
    rail(model, hoop, .075, .035, FRAME, METAL)
    for side in (0.0, 1.0):
        sill = np.array([canopy_point(s, side) for s in np.linspace(2.5, 4.4, 22)])
        rail(model, sill, .05, .03, FRAME, METAL)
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


POD = np.array([.150, -.480, .776])
POD_OUT = unit([0, -.80, .60])
POD_UP = unit(np.cross(POD_OUT, [1, 0, 0]))
POD_UP = POD_UP if POD_UP[2] > 0 else -POD_UP
POD_REACH = .050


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
    cell = CELL
    pixels = np.zeros((cell, cell * 4, 3))
    base = {FRAME: (118, 126, 126), BLACK: (30, 31, 33), GASKET: (20, 20, 21), SCREW: (150, 150, 146)}
    for index, colour in base.items():
        noise = np.asarray(Image.fromarray((rng.random((cell // 2, cell // 2)) * 255).astype(np.uint8)).resize((cell, cell), Image.BICUBIC), float) / 255 - .5
        cloud = np.asarray(Image.fromarray((rng.random((9, 9)) * 255).astype(np.uint8)).resize((cell, cell), Image.BICUBIC), float) / 255 - .5
        patch = np.array(colour, float) * (1 + noise * .16 + cloud * .16)[..., None]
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
        pixels[:, index * cell:(index + 1) * cell] = patch
    Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8)).save(path, optimize=True)


def frame():
    model = Model(stacked=True)
    windscreen(model)
    coaming(model)
    return model


if __name__ == "__main__":
    out = sys.argv[1]
    paint(f"{out}/cockpit.png")
    write(f"{out}/cockpit.mesh", *partition(*bake(frame(), SUN, reach=.8), slack=4e-4))
