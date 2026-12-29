"""The shape of the whole plane as seen from outside: an open cabin with its
walls, panel, seat and pilot, under a frame with glass."""

import numpy as np
from scipy.interpolate import PchipInterpolator
from trimesh import Trimesh
from trimesh.ray.ray_pyembree import RayMeshIntersector

import livery
import plane
import seat
from plane import AHEAD, BOTTOM, HALF, ROUND_BOTTOM, ROUND_TOP, TOP, canopy_point, canopy_ring, curve, ring
from seat import strip
from solid import box, directions, grid, loft, tube, turned, unit

OPENS, SHUTS, WINDOW = 2.56, 3.90, 4.65
HEAD = np.array([0, -1.295, 1.015])
LOOKS = np.radians(58), np.radians(-9)


class Kit:
    """Parts with their coat, how fine their picture has to be and, for paint,
    where they lie on the sheet it is drawn on."""

    def __init__(self):
        self.parts = []

    def put(self, shape, coat, fine=1.0, on=None, crease=38):
        points, faces = np.asarray(shape[0], float), np.asarray(shape[1], int)
        flat = np.zeros((len(points), 2))
        if on:
            down = points[:, 2] if on == "side" else AHEAD - points[:, 1]
            flat = livery.spot(on, AHEAD - points[:, 1] if on == "side" else np.abs(points[:, 0]), down)
        self.parts.append((points, faces, flat, f"skin_{on}" if on else coat, fine, crease))

    def both(self, shape, coat, fine=1.0, on=None, crease=38):
        self.put(shape, coat, fine, on, crease)
        self.put((np.asarray(shape[0]) * (-1, 1, 1), np.asarray(shape[1])[:, ::-1]), coat, fine, on, crease)

    def facing(self, shape, way, coat, **more):
        """A single skin, turned so that it faces [way] as a whole."""
        points, faces = np.asarray(shape[0], float), np.asarray(shape[1], int)
        self.put((points, faces if (outs(points, faces) @ np.asarray(way, float)).sum() > 0 else faces[:, ::-1]), coat, **more)

    def around(self, shape, centre, coat, **more):
        """A skin that faces away from [centre]."""
        points, faces = np.asarray(shape[0], float), np.asarray(shape[1], int)
        away = points[faces].mean(axis=1) - centre
        self.put((points, faces if (outs(points, faces) * away).sum() > 0 else faces[:, ::-1]), coat, **more)


def outs(points, faces):
    a, b, c = (points[faces[:, i]] for i in range(3))
    return np.cross(b - a, c - a)


def wide_at(s, z):
    """Half the width of the body at a height."""
    top, bottom, half = curve(s, TOP), curve(s, BOTTOM), curve(s, HALF)
    middle = bottom + (top - bottom) * .46
    n = curve(s, ROUND_TOP)
    up = np.clip((np.asarray(z) - middle) / (top - middle), 0, 1)
    skin = half * (1 - up**n) ** (1 / n)
    if not 2.5 <= s <= 4.74:
        return skin
    _, sill, low, _ = canopy_ring(max(s, 2.54))
    way = np.clip((np.asarray(z) - middle) / (sill - middle), 0, 1)
    return np.maximum(skin, np.where(np.asarray(z) <= sill + 1e-6, low + (half - low) * (1 - way**2.6), 0))


def rim(s):
    """The height up to which the sides go."""
    top, bottom = curve(s, TOP), curve(s, BOTTOM)
    if s <= 4.4:
        return canopy_ring(max(s, 2.54))[1]
    own = bottom + (top - bottom) * .90
    share = np.clip((s - 4.4) / .5, 0, 1)
    return canopy_ring(min(s, 4.74))[1] * (1 - share) + own * share


def deck_at(s, x):
    """The height of the back between the sides."""
    edge, top = rim(s), curve(s, TOP)
    across = np.clip(np.abs(x) / wide_at(s, edge), 0, 1)
    return edge + (max(top, edge + .02) - edge) * np.sqrt(1 - across**2) ** .8


def side_at(s):
    """The skin from one sill down around the belly to the other."""
    half, top, bottom = curve(s, HALF), curve(s, TOP), curve(s, BOTTOM)
    middle, n = bottom + (top - bottom) * .46, curve(s, ROUND_BOTTOM)
    down = np.linspace(0, np.pi, 27)[1:-1]
    under = np.stack([half * np.sign(np.cos(down)) * np.abs(np.cos(down)) ** (2 / n), middle - (middle - bottom) * np.sin(down) ** (2 / n)], 1)
    up = middle + (rim(s) - middle) * np.linspace(0, 1, 10)
    wide = wide_at(s, up)
    section = np.concatenate([np.stack([wide, up], 1)[::-1], under, np.stack([-wide, up], 1)])
    return np.stack([section[:, 0], np.full(len(section), AHEAD - s), section[:, 1]], 1)


def joined(ring, side):
    """[ring] with the very corners of [side] in it, so nothing shows between
    the two, and as many corners and the same start as before."""
    count = len(ring) - len(side)
    top = ring[ring[:, 2] > side[0, 2]]
    top = np.concatenate([side[-1:], top[np.argsort(top[:, 0])], side[:1]])
    far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(top, axis=0), axis=1))])
    over = np.linspace(0, far[-1], count + 2)[1:-1]
    new = np.concatenate([side, np.stack([np.interp(over, far, top[:, i]) for i in range(3)], 1)])
    ways = [np.roll(way, i, axis=0) for way in (new, new[::-1]) for i in range(len(new))]
    return min(ways, key=lambda way: np.linalg.norm(way - ring, axis=1).sum())


def body(kit):
    front = np.concatenate([[.05, .07, .10, .15, .22, .31, .42, .55], np.linspace(.7, OPENS - .012, 12), [OPENS]])
    rings = []
    for s in front:
        x, z = ring(*(curve(s, table) for table in (HALF, TOP, BOTTOM, ROUND_TOP, ROUND_BOTTOM)), 52)
        rings.append(np.stack([x, np.full_like(x, AHEAD - s), z], 1))
    for s, last in zip(front[-2:], rings[-2:]):
        low = (last[:, 2] <= rim(OPENS)) & (last[:, 2] > .1)
        last[low, 0] = np.sign(last[low, 0]) * wide_at(s, last[low, 2])
    rings[-1] = joined(rings[-1], side_at(OPENS))
    points, faces = loft(rings)
    kit.put((points, faces[(faces != len(points) - 1).all(1)]), "", on="side")
    back = np.concatenate([np.linspace(OPENS, SHUTS, 13), np.linspace(4.02, WINDOW, 8), [4.9], np.linspace(5.15, 7.45, 10), [7.55, 7.62]])
    sides, decks = [], []
    for s in back:
        sides.append(side_at(s))
        if s < SHUTS - 1e-6:
            continue
        across = np.cos(np.linspace(0, np.pi, 13))
        wide = wide_at(s, rim(s))
        decks.append(np.stack([across * wide, np.full(13, AHEAD - s), deck_at(s, across * wide)], 1))
    side = grid(len(sides), len(sides[0]))
    kit.facing((np.concatenate(sides), side), (0, 0, -1.0), "", on="side")
    kit.facing((np.concatenate(decks), grid(len(decks), 13)), (0, 0, 1.0), "", on="side")
    shelf = []
    for s in np.linspace(SHUTS, WINDOW, 10):
        x = np.cos(np.linspace(0, np.pi, 25)) * abs(canopy_point(s, 0)[0])
        shelf.append(np.stack([x, np.full(25, AHEAD - s), deck_at(s, x) + .016], 1))
    kit.facing((np.concatenate(shelf), grid(10, 25)), (0, 0, 1.0), "lining", fine=.5)
    end = np.concatenate([sides[-1], decks[-1][1:-1][::-1]])
    fan = np.array([(0, i, i + 1) for i in range(1, len(end) - 1)])
    kit.facing((end, fan), (0, -1.0, 0), "", on="side")
    for x in (-.2, .2):
        y = AHEAD - .045
        kit.put(turned([(0, .125), (.022, .135), (.026, .1425), (.022, .15), (0, .155), (-.05, .155)], (x, y, .08), (0, 1, 0), 26), "accent")
        kit.put(turned([(-.004, .134), (-.002, 0)], (x, y, .08), (0, 1, 0), 24), "dark", .3)
    kit.put(box((-.17, AHEAD - .145, -.27), (.17, AHEAD - .033, -.15)), "dark", .4)
    kit.put(turned([(-.12, .155), (.0, .165), (.05, .160), (.1, .15), (.15, .134), (.2, .115), (.24, .094), (.28, .07), (.31, .048), (.33, .03), (.341, .014), (.345, 0)], (0, AHEAD, 0), (0, 1, 0), 30), "accent")
    kit.put(tube([(-.44, 1.35, -.42), (-.50, 1.30, -.48), (-.54, 1.2, -.525), (-.56, 1.1, -.55), (-.56, .92, -.57)], .045, 16), "steel", .6)


def wings(kit):
    names = {tuple(np.round(plane.swatch(i), 5)): coat for i, coat in ((plane.CREAM, "cream"), (plane.ACCENT, "accent"), (plane.BARE, "steel"), (plane.DARK, "dark"), (plane.TREAD, "dark"))}

    class Model:
        def mirrored(self, points, faces, uv=(0, 0), material=0, normals=None):
            if np.ndim(uv) == 1:
                kit.both((points, faces), names[tuple(np.round(uv, 5))], .45)
                return
            corner = np.asarray(uv)[:, 1].mean() * plane.SIZE
            if corner < plane.WING[1]:
                kit.both((points, faces), "", 1.0, on="side")
            elif corner < plane.BELOW[1]:
                kit.both((points, faces), "", .8, on="wing")
            elif corner < plane.TAIL[1]:
                kit.both((points, faces), "", .32, on="below")
            else:
                kit.both((points, faces), "", .7, on="tail")

        def add(self, points, faces, uv=(0, 0), material=0, normals=None, bake=True):
            if np.ndim(uv) == 1:
                kit.put((points, faces), names[tuple(np.round(uv, 5))], .5)
            else:
                kit.put((points, faces), "", .8, on="side")

    plane.wing(Model(), 21, fairing=16)
    plane.tail(Model(), 15)
    plane.gear(Model())


def frame(kit):
    """The frame of the canopy, light outside and grey towards the pilot."""
    def beam(path, wide, thick, coat="cream", lift=0.0):
        path = np.asarray(path, float)
        out = unit(path - np.stack([np.zeros(len(path)), path[:, 1] * .8 - .2, np.full(len(path), .72)], 1))
        kit.put(strip(path + out * lift, wide, thick, out, min(wide, thick) * .3, 2), coat, 1.8 if coat == "cream" else .8)

    for s, wide in ((3.10, .055), (3.80, .075)):
        hoop = [canopy_point(s, t) for t in np.linspace(0, 1, 29)]
        beam(hoop, wide, .030)
        beam(hoop, wide * .84, .010, "frame", -.0205)
    for t in (.255, .745):
        rail = [canopy_point(s, t) for s in np.linspace(2.56, 3.10, 12)]
        beam(rail, .046, .026, lift=-.003)
        beam(rail, .050, .008, "dark", -.017)
    for t in (0.0, 1.0):
        beam([canopy_point(s, t) + (0, 0, .022 * np.clip((s - 4.0) / .6, 0, 1)) for s in np.linspace(2.54, 4.74, 25)], .050, .035)
    beam([canopy_point(2.56, t) + (0, 0, -.004) for t in np.linspace(.03, .97, 25)], .045, .016, "dark")
    for t in (.33, .67):
        beam([canopy_point(s, t) for s in np.linspace(3.80, 4.73, 17)], .035, .026, lift=-.003)
    kit.put(tube([(0, AHEAD - 4.62, .672), (0, AHEAD - 4.72, .664), (0, AHEAD - 4.84, .640)], [.050, .062, .020], 14), "cream", .8)
    rings = []
    for s in np.linspace(3.10, 3.80, 7):
        arch = np.array([canopy_point(s, t) for t in np.linspace(.36, .64, 11)])
        rings.append(np.concatenate([arch + (0, 0, .012), arch[::-1] - (0, 0, .010)]))
    kit.put(loft(rings), "cream", .8)


def glass(kit):
    for low, high, a, b in ((2.57, 3.10, 0, 1), (3.10, 3.80, 0, .37), (3.10, 3.80, .63, 1), (3.80, 4.64, 0, 1)):
        rows, columns = 7, 21 if b - a == 1 else 9
        points = np.array([canopy_point(s, t) * (.99, 1, 1) - (0, 0, .004) for s in np.linspace(low, high, rows) for t in np.linspace(a, b, columns)])
        kit.facing((points, grid(rows, columns)), (0, 0, 1.0), "glass", fine=.35)


def wall_at(side, y, z):
    """The same inside of the skin as the traced cabin has."""
    rail = seat.sill((side + 1) / 2)
    low = .455 + .07 * np.clip((z - .03) / .5, 0, 1) ** .7
    top = np.interp(y, rail[::-1, 1], np.abs(rail[::-1, 0]))
    share = np.clip((z - .56) / .14, 0, 1)
    own = low + (top - low) * share**2 - .012
    return side * min(own, float(wide_at(AHEAD - y, min(z, rim(AHEAD - y) - .002))) - .016)


def cabin(kit):
    walls(kit), dash(kit), chair(kit)


def walls(kit):
    kit.put(box((-.5, -1.70, .0), (.5, -.35, .03)), "floor", .5)
    rows = [(x, -.352, z) for z in np.linspace(.03, .69, 7) for x in np.linspace(-1, 1, 7) * (wide_at(OPENS, z) - .03)]
    kit.facing((np.array(rows), grid(7, 7)), (0, -1.0, 0), "dark", fine=.3)
    ys, zs = np.linspace(-.42, -1.70, 15), np.concatenate([np.linspace(.03, .56, 6), np.linspace(.60, .70, 4)])
    for side in (-1, 1):
        rows = np.array([(wall_at(side, y, z), y, z) for z in zs for y in ys])
        kit.facing((rows, grid(len(zs), 15)), (-side, 0, 0), "lining", fine=.9)
        for y in np.arange(-.69, -1.6, -.245):
            path = [(wall_at(side, y, z) - side * .006, y, z) for z in np.linspace(.03, .64, 6)]
            kit.put(strip(path, .030, .012, (-side, 0, 0), .003, 2), "lining", .7)
        kit.put(tube([(side * .470, y, .600 + .03 * (y + 1)) for y in np.linspace(-.52, -1.6, 7)], .0125, 10), "tubes", .7)
        kit.put(tube([(side * .465, y, .598 - .52 * (-.40 - y) / .62) for y in np.linspace(-.52, -1.02, 5)], .0100, 8), "tubes", .7)
        for i, colour in enumerate(("dark", "red")):
            sag = [(side * (.452 - .004 * i), y, .570 - .014 * i + .03 * (y + 1)) for y in np.linspace(-.52, -1.6, 7)]
            kit.put(tube(sag, .004, 6), colour, .5)
    back = []
    for z in np.linspace(.03, .70, 8):
        reach = abs(wall_at(1, -1.70, z)) + .012
        back += [(x, -1.70, z) for x in np.linspace(-reach, reach, 9)]
    kit.facing((np.array(back), grid(8, 9)), (0, 1.0, 0), "tubes", fine=.8)
    kit.put(box((-.38, -1.69, .705), (.38, -1.62, .735)), "leather", .7)


def dash(kit):
    y = -.405
    points = [(x, y + .05 * (x / .5) ** 2, z) for z in np.linspace(.26, .68, 9) for x in np.linspace(-1, 1, 13) * (abs(wall_at(1, y + .045, z)) + .002)]
    kit.facing((points, grid(9, 13)), (0, -1.0, 0), "panel", fine=1.0)
    for x, z, kind in seat.FACES:
        reach = .043 if x < .2 else .029
        place = (x, y + .05 * (x / .5) ** 2 - .003, z)
        kit.put(turned([(.0, reach * 1.2), (.006, reach * 1.17), (.0065, reach * 1.02), (.001, reach * .98)], place, (0, -1, .06), 12), "dark", .8)
        kit.put(turned([(.002, reach * .80), (.0025, reach * .72), (.0022, 0)], place, (0, -1, .06), 10), "face", .8)
    for z in (.575, .515, .455):
        kit.put(box((.07, y - .012, z - .0275), (.235, y + .01, z + .0275)), "dark", .8)

    profile = [(-.330, .7235), (-.40, .7205), (-.46, .713), (-.505, .7065), (-.527, .699), (-.536, .684), (-.530, .664), (-.505, .656), (-.45, .660)]
    across = np.linspace(-1, 1, 21)
    rows = []
    for a, b in profile:
        half = np.interp(-a, [.335, .37, .45, .54], [.36, .37, .44, .52])
        half = min(half, float(wide_at(AHEAD - a, b - .06)) - .03)
        rows.append(np.stack([across * half, a + .05 * across**2 * np.clip((-a - .37) / .08, 0, 1), b - .10 * np.abs(across) ** 3.2 * np.clip((-a - .30) / .15, 0, 1)], 1))
    kit.facing((np.concatenate(rows), grid(len(profile), 21)), (0, -.35, .94), "leather", fine=1.0, crease=80)
    kit.put(turned([(-.055, 0), (-.050, .040), (-.020, .0565), (.002, .0600), (.0104, .0584), (.0094, .0532), (.004, .052)], seat.POD, seat.POD_OUT, 28), "dark")
    kit.put(turned([(.003, .052), (.0035, 0)], seat.POD, seat.POD_OUT, 24), "face")
    kit.put(tube([seat.POD - seat.POD_OUT * .03, seat.POD + (0, .012, -.06), (seat.POD[0], -.445, .70)], .015, 10), "dark", .7)


def chair(kit):
    def pad(path, wide, thick, coat="leather"):
        kit.put(strip(smooth_path(path, 9), wide, thick, (0, 1, .15) if path[0][2] != path[-1][2] else (0, 0, 1), thick * .42, 4), coat)

    kit.put(box((-.23, -1.46, .03), (.23, -.98, .27)), "floor", .5)
    pad([(0, -.98, .30), (0, -1.2, .315), (0, -1.45, .30)], .45, .10)
    pad([(0, -1.475, .30), (0, -1.50, .60), (0, -1.545, .93)], .44, .085)
    pad([(0, -1.545, .97), (0, -1.555, 1.04), (0, -1.565, 1.11)], .24, .07)


def smooth_path(path, count):
    path = np.asarray(path, float)
    t = np.linspace(0, len(path) - 1, count)
    return np.stack([PchipInterpolator(range(len(path)), path[:, i])(t) for i in range(3)], 1)


def limb(path, radius, count=12, around=12):
    path, k = np.asarray(path, float), np.arange(len(path))
    t = np.linspace(0, len(path) - 1, count)
    return tube(smooth_path(path, count), PchipInterpolator(k, radius)(t), around)


def sleeve(path, radius, seed, count=30, around=20):
    """An arm of cotton: it bunches up inside the elbow, twists over the forearm
    and hangs a little below the bone."""
    rng = np.random.default_rng(seed)
    path, k = smooth_path(path, count), np.linspace(0, 1, count)
    along = unit(np.gradient(path, axis=0))
    size = PchipInterpolator(np.linspace(0, 1, len(radius)), radius)(k)
    turn = np.linspace(0, 2 * np.pi, around, endpoint=False)
    bend = unit(path[count // 2] - (path[0] + path[-1]) / 2)
    side = unit(np.cross(along, bend))
    own = np.cross(side, along)
    fold = np.zeros((count, around))
    for _ in range(26):
        near = rng.normal(.46, .13) if rng.random() < .62 else rng.uniform(.08, .97)
        spot = np.pi * 1.5 + rng.normal() * .9 if abs(near - .46) < .16 else rng.uniform(0, 2 * np.pi)
        off = (turn - spot + np.pi) % (2 * np.pi) - np.pi
        line = (k[:, None] - near - rng.normal() * .035 * off) / rng.uniform(.026, .048)
        fold += rng.uniform(.06, .15) * np.exp(-np.abs(line) ** 1.3) * np.exp(-(off / rng.uniform(.6, 1.3)) ** 2)
    fold -= fold.mean(axis=1, keepdims=True) * .7
    reach = size[:, None] * (1 + fold)
    rings = path[:, None] + (reach * np.cos(turn))[..., None] * side[:, None] + (reach * np.sin(turn))[..., None] * own[:, None]
    rings[..., 2] -= (.10 * size[:, None] * (rings[..., 2] < path[:, None, 2]))
    return loft(rings)


def cuff(kit, path, at, reach):
    """The end of a sleeve, turned back twice."""
    path = smooth_path(path, 40)
    centre, way = path[int(at * 39)], unit(np.gradient(path, axis=0))[int(at * 39)]
    kit.put(turned([(-.024, reach * .98), (-.022, reach * 1.10), (-.004, reach * 1.13), (.016, reach * 1.10), (.020, reach * 1.02), (.018, reach * .86)], centre, way, 20), "shirt", crease=55)


def webbing(kit, path, out, wide=.046):
    """A strap with a seam along both edges."""
    path, out = np.asarray(path, float), np.broadcast_to(np.asarray(out, float), np.shape(path))
    kit.put(strip(path, wide, .0044, out, .0014, 2), "belt", 1.5)
    along = unit(np.gradient(path, axis=0))
    out = unit(out - along * (out * along).sum(1, keepdims=True))
    side = np.cross(along, out)
    for edge in (-1, 1):
        kit.put(strip(path + side * edge * wide * .37 + out * .0021, .0030, .0014, out, .0005, 2), "seam", 1.2)


def buckle(kit, at, out, up, wide=.058, tall=.036):
    """A steel adjuster: a frame with a bar over the strap."""
    out, up = unit(out), unit(up)
    side = np.cross(up, out)
    for a, b, size in ((-1, 0, tall), (1, 0, tall), (0, -1, wide), (0, 1, wide), (0, .1, wide)):
        middle = np.asarray(at) + side * a * wide / 2 + up * b * tall / 2 + out * .0045
        way = up if a else side
        kit.put(tube([middle - way * size / 2, middle + way * size / 2], .0032, 8), "steel", 1.4)


def pilot(kit):
    """Strapped in, up to the chest in the cabin, looking over at the other plane."""
    rows = [(-1.30, .36, .175, .13), (-1.31, .48, .165, .125), (-1.32, .60, .178, .122), (-1.33, .70, .203, .122), (-1.335, .775, .214, .113), (-1.335, .825, .196, .098), (-1.33, .862, .125, .078), (-1.325, .885, .070, .064)]
    k = np.linspace(0, len(rows) - 1, 30)
    ys, zs, wide, deep = (PchipInterpolator(range(len(rows)), np.array(rows)[:, i])(k) for i in range(4))
    turn = np.linspace(0, 2 * np.pi, 44, endpoint=False)
    rng = np.random.default_rng(12)
    fold = np.zeros((30, 44))
    for _ in range(34):
        spot, high, lean = rng.uniform(0, 2 * np.pi), rng.uniform(.38, .84), rng.normal() * .055
        off = (turn - spot + np.pi) % (2 * np.pi) - np.pi
        line = (zs[:, None] - high - lean * off) / rng.uniform(.013, .024)
        fold += rng.uniform(.018, .05) * np.exp(-np.abs(line) ** 1.3) * np.exp(-(off / rng.uniform(.35, .9)) ** 2)
    fold += .05 * np.exp(-((zs[:, None] - .395) / .035) ** 2)

    def ringed(i, more=0.0):
        folds = 1 + fold[i]
        c, s = np.cos(turn), np.sin(turn)
        return np.stack([(wide[i] * folds + more) * np.sign(c) * np.abs(c) ** .85, ys[i] + (deep[i] * folds + more) * np.sign(s) * np.abs(s) ** .85, np.full(44, zs[i])], 1)

    kit.put(loft([ringed(i) for i in range(30)]), "shirt", 1.3)
    collar = [(.0, .080), (.010, .083), (.030, .074), (.036, .068), (.030, .064)]
    kit.put(turned(collar, (0, -1.330, .866), (0, .22, 1), 26), "shirt", crease=60)
    hips = [(.300, .165, .120), (.330, .188, .138), (.372, .194, .142), (.398, .186, .134)]
    kit.put(loft([np.stack([w * np.cos(turn), -1.295 + d * np.sin(turn), np.full(44, z)], 1) for z, w, d in hips]), "trousers")
    kit.put(loft([np.stack([w * np.cos(turn), -1.297 + d * np.sin(turn), np.full(44, z)], 1) for z, w, d in ((.386, .184, .132), (.388, .190, .138), (.418, .189, .137), (.420, .183, .131))]), "leather", .8, crease=60)
    for side in (-1, 1):
        chest = [(side * .115, ys[i] + deep[i] * np.sqrt(max(1 - (.115 / wide[i]) ** 2.3, 0)) + .016, zs[i]) for i in range(3, 24, 2)]
        over = [(side * .105, -1.33 + dy, z) for dy, z in ((.03, .876), (-.03, .880), (-.105, .846), (-.150, .77))]
        belt = np.array(chest + over)
        out = np.array([(0, 1, .1)] * len(chest) + [(0, .4, 1), (0, -.1, 1), (0, -.6, .8), (0, -1, .4)])
        belt, out = belt + (0, .004, 0), unit(out)
        webbing(kit, smooth_path(belt, 34), smooth_path(out, 34))
        buckle(kit, belt[7], (0, 1, .1), (0, 0, 1))
        lap = [(side * .192, -1.33, .385), (side * .168, -1.215, .405), (side * .10, -1.160, .428), (side * .02, -1.150, .436)]
        webbing(kit, smooth_path(lap, 14), smooth_path([(side, 0, .3), (side * .7, .7, .3), (side * .2, 1, .3), (0, 1, .3)], 14))
    kit.put(turned([(0, .032), (.006, .034), (.011, .030), (.013, 0)], (0, -1.150, .437), (0, 1, .3), 24), "steel", 1.4, crease=50)
    arms = [(-.185, -1.335, .795), (-.262, -1.27, .69), (-.300, -1.12, .555), (-.215, -.93, .520), (-.085, -.765, .498)], [(.185, -1.335, .795), (.268, -1.27, .69), (.312, -1.13, .570), (.290, -.98, .560), (.235, -.855, .590)]
    for seed, arm in enumerate(arms):
        kit.put(sleeve(arm, [.068, .064, .058, .049, .036], 21 + seed), "shirt", 1.6)
        cuff(kit, arm, .955, .040)
    kit.put(limb([(-.085, -.765, .498), (-.045, -.715, .500), (-.012, -.690, .500), (.008, -.675, .492)], [.030, .038, .036, .018], 9, 12), "hand", .8)
    kit.put(limb([(.235, -.855, .590), (.222, -.815, .604), (.205, -.775, .610), (.195, -.740, .606)], [.029, .038, .033, .014], 9, 12), "hand", .8)
    kit.put(tube([(-.005, -.675, .54), (-.005, -.675, .45), (0, -.66, .2), (0, -.65, .03)], [.017, .015, .010, .010], 10), "dark", .6)
    for side in (-1, 1):
        kit.put(limb([(side * .100, -1.285, .392), (side * .118, -1.10, .400), (side * .146, -.86, .446), (side * .165, -.70, .482), (side * .168, -.60, .470), (side * .165, -.53, .39), (side * .155, -.47, .20), (side * .150, -.42, .05)], [.096, .094, .086, .078, .072, .066, .062, .060], 14, 12), "trousers")
    x, y = np.meshgrid(np.linspace(-seat.WIDE / 2, seat.WIDE / 2, 11), np.linspace(-seat.LONG / 2, seat.LONG / 2, 13))
    chart = seat.sheet(x, y).reshape(-1, 3)
    kit.facing((chart, grid(13, 11)), (0, 0, 1.0), "chart", crease=80)
    kit.facing((chart - (0, 0, .003), grid(13, 11)), (0, 0, -1.0), "chart", fine=.2)
    head(kit)


def head(kit):
    yaw, nod = LOOKS
    ahead = np.array([np.sin(yaw) * np.cos(nod), np.cos(yaw) * np.cos(nod), np.sin(nod)])
    right = unit(np.cross(ahead, (0, 0, 1)))
    own = np.stack([right, ahead, np.cross(right, ahead)])
    size = np.array([.075, .096, .112])

    def shell(top, reach, grow, rows=16, around=22):
        """Everything on the skull within [reach] of the direction [top]."""
        top = unit(top)
        side = unit(np.cross(top, (1, 0, 0)))
        other = np.cross(top, side)
        points = [top * size * grow]
        for k in range(1, rows):
            for a in np.linspace(0, 2 * np.pi, around, endpoint=False):
                angle = reach(a) * k / (rows - 1)
                way = top * np.cos(angle) + (side * np.cos(a) + other * np.sin(a)) * np.sin(angle)
                points.append(way * size * grow)
        faces = [(0, 1 + i, 1 + (i + 1) % around) for i in range(around)]
        faces = np.concatenate([faces, grid(rows - 1, around, wrap=True) + 1])
        return np.array(points), faces

    skull, faces = shell((0, 0, 1), lambda a: np.pi * .995, 1.0, 15, 22)
    low = np.clip(-skull[:, 2] / size[2], 0, 1)
    skull[:, 0] *= 1 - .24 * low**2
    front = np.clip(skull[:, 1] / size[1], 0, 1)
    skull[:, 1] += .026 * np.exp(-(skull[:, 0] / .012) ** 2 - ((skull[:, 2] + .012) / .022) ** 2) * front + .012 * np.exp(-(skull[:, 0] / .03) ** 2 - ((skull[:, 2] + .088) / .02) ** 2) * front
    kit.around((skull @ own + HEAD, faces), HEAD, "face_skin", crease=80)
    kit.put(limb([(0, -1.332, .860), (0, -1.318, .92), HEAD + (0, 0, -.05)], [.056, .054, .056], 7, 16), "face_skin")

    hair, faces = shell((0, -.62, .78), lambda a: np.radians(84 + 7 * np.cos(a * 2)), 1.0, 9, 24)
    lift = 1.055 + .012 * np.sin(np.arange(len(hair)) * 1.7)
    edge = np.concatenate([[0], np.repeat(np.arange(1, 9), 24)]) / 8
    hair = hair * (lift - .07 * np.clip(edge - .86, 0, 1) / .14)[:, None]
    kit.around((hair @ own + HEAD, faces), HEAD, "hair", crease=80)

    arc = np.linspace(-1.42, 1.42, 15)
    band = np.stack([np.sin(arc) * .094, np.full(15, -.012), np.cos(arc) * .132], 1)
    kit.put(strip(band @ own + HEAD, .022, .010, unit(band) @ own, .003, 2), "dark")
    for side in (-1, 1):
        cup = turned([(-.012, .030), (-.010, .038), (.004, .040), (.018, .036), (.026, .024), (.028, 0)], (0, 0, 0), (side, 0, 0), 16)
        kit.put(((cup[0] * (1, 1, 1.18) + (side * .080, -.008, -.004)) @ own + HEAD, cup[1]), "cup")
    boom = np.array([(-.094, .005, -.02), (-.086, .055, -.050), (-.060, .098, -.066), (-.028, .118, -.068)])
    kit.put(tube(smooth_path(boom, 8) @ own + HEAD, .0035, 6), "dark", .5)


def whole():
    kit = Kit()
    body(kit), wings(kit), frame(kit), cabin(kit), pilot(kit), glass(kit)
    return shown(kit.parts)


def shown(parts, ways=220):
    """The parts without what nobody can see from any side."""
    points = np.concatenate([p[0] for p in parts])
    starts = np.cumsum([0] + [len(p[0]) for p in parts])
    faces = np.concatenate([p[1] + a for p, a in zip(parts, starts)])
    owner = np.repeat(np.arange(len(parts)), [len(p[1]) for p in parts])
    clear = np.array([p[3] == "glass" for p in parts])[owner]
    world = RayMeshIntersector(Trimesh(points, faces[~clear], process=False))
    out = unit(outs(points, faces))
    corners = points[faces]
    middle = corners.mean(axis=1, keepdims=True)
    spots = np.concatenate([middle, corners * .82 + middle * .18], axis=1) + out[:, None] * .0012
    half = directions(ways // 2)
    seen = clear.copy()
    for way in np.concatenate([half, -half]):
        ask = np.where(~seen & (out @ way > .02))[0]
        blocked = world.intersects_any(spots[ask].reshape(-1, 3), np.broadcast_to(way, (len(ask) * 4, 3))).reshape(-1, 4)
        seen[ask[~blocked.all(axis=1)]] = True
    kept = []
    for i, part in enumerate(parts):
        used, own = np.unique(part[1][seen[owner == i]], return_inverse=True)
        if len(used):
            kept.append((part[0][used], own.reshape(-1, 3), part[2][used], *part[3:]))
    return kept
