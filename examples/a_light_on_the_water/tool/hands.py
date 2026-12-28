"""The two hands, the knee and the stick: soft shapes grown around bones."""

import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image
from fast_simplification import simplify
from scipy.ndimage import map_coordinates
from skimage.measure import marching_cubes

from plane import SUN
from solid import CLOTH, METAL, PAINT, RUBBER, SKIN, Model, bake, flat, grid, loft, partition, smooth, tube, turned, unit, write

TONES = 8
FLESH, NAIL, SLEEVE, JEANS, GRIP, WOOD, LEAD, YELLOW = range(TONES)


def tone(index, u, v):
    """A place in the colours: along the row of [index], u and v from 0 to 1."""
    u, v = np.broadcast_arrays(np.clip(u, 0, 1), np.clip(v, 0, 1))
    return np.stack([.02 + .96 * u, (index + .06 + .88 * v) / TONES], -1)


class Soft:
    """A distance field that joins its parts smoothly."""

    def __init__(self, low, high, step, count=9500):
        self.count = count
        axes = [np.arange(a, b, step) for a, b in zip(low, high)]
        self.low, self.step = np.asarray(low, float), step
        self.at = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
        self.field = np.full(self.at.shape[:3], 1e3)

    def join(self, other, soft):
        h = np.clip(.5 + .5 * (self.field - other) / soft, 0, 1)
        self.field = self.field * (1 - h) + other * h - soft * h * (1 - h)

    def carve(self, other, soft):
        h = np.clip(.5 - .5 * (self.field + other) / soft, 0, 1)
        self.field = self.field * (1 - h) - other * h + soft * h * (1 - h)

    def bone(self, a, b, ra, rb):
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = b - a
        t = np.clip(((self.at - a) @ d) / (d @ d), 0, 1)
        return np.linalg.norm(self.at - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)

    def egg(self, centre, axes, frame=np.eye(3)):
        local = (self.at - np.asarray(centre)) @ np.asarray(frame).T / np.asarray(axes)
        k = np.linalg.norm(local, axis=-1)
        return (k - 1) * min(axes) * np.clip(k, .4, 1.4) ** .5

    def mesh(self):
        points, faces, _, _ = marching_cubes(self.field, 0, spacing=(self.step,) * 3)
        points, faces = simplify(points.astype("f4"), faces.astype("u4"), target_count=self.count)
        inside = (points / self.step).T
        slope = [map_coordinates(g, inside, order=1) for g in np.gradient(self.field, self.step)]
        points, faces, normals = points.astype(float), faces.astype(int), unit(np.stack(slope, 1))
        a, b, c = (points[faces[:, i]] for i in range(3))
        if (np.cross(b - a, c - a) * normals[faces].mean(1)).sum() < 0:
            faces = faces[:, ::-1]
        return points + self.low, faces, normals


def finger(soft, joints, radii, creases, back, join=.004):
    """Three bones with fuller joints and a fold on the back of every joint."""
    joints = [np.asarray(j, float) for j in joints]
    for i, (a, b) in enumerate(zip(joints, joints[1:])):
        soft.join(soft.bone(a, b, radii[i], radii[i + 1]), join if i else join * 1.6)
    for i in range(1, len(joints) - 1):
        way = unit(joints[i + 1] - joints[i - 1])
        soft.join(soft.egg(joints[i] + unit(back) * radii[i] * .12, (radii[i] * 1.07,) * 3), .003)
        for shift in (-.0024, 0, .0024):
            place = joints[i] + way * shift + unit(back) * radii[i] * 1.13
            side = unit(np.cross(way, back))
            creases.append((place - side * radii[i] * .6, place + side * radii[i] * .6))


def nail(model, tip, before, back, wide, uv=None):
    way = unit(np.asarray(tip, float) - before)
    side = unit(np.cross(way, back))
    out = unit(np.cross(side, way))
    points, coordinates = [], []
    for v in np.linspace(-1, 1, 15):
        for u in np.linspace(-1, 1, 13):
            round_end = 1 - .30 * abs(u) ** 2.6
            along = v * wide * 1.20 * (round_end if v > 0 else 1 - .12 * abs(u) ** 3)
            bend = u * 1.02
            points.append(np.asarray(tip) - way * wide * .32 + way * along + side * np.sin(bend) * wide * .92
                          + out * (np.cos(bend) * wide * 1.02 - wide * .02 - .10 * wide * max(v, 0) ** 2))
            coordinates.append(tone(NAIL, .5 + .5 * v, .5 + .4 * abs(u)))
    points = np.array(points)
    faces = []
    for r in range(14):
        for c in range(12):
            a = r * 13 + c
            faces += [(a, a + 1, a + 14), (a, a + 14, a + 13)]
    faces = np.array(faces)
    if smooth(points, faces)[90] @ out < 0:
        faces = faces[:, ::-1]
    model.add(points, faces, np.array(coordinates), SKIN)


def flesh(points, normals, warm, back):
    """Redder at joints and tips, paler on the back of the hand."""
    heat = np.zeros(len(points))
    for place, reach, strength in warm:
        heat += strength * np.exp(-np.sum((points - place) ** 2, 1) / (2 * reach**2))
    up = normals @ unit(back)
    rng = np.random.default_rng(2)
    waves = sum(np.sin(points @ rng.normal(size=3) * k + rng.random() * 6) for k in (90, 140, 230, 330)) / 4
    return tone(FLESH, .30 + .42 * np.clip(heat, 0, 1.3) + .05 * waves, .5 - .32 * up + .05 * waves)


def sleeve(model, wrist, elbow, wide, seed):
    """A rolled cotton cuff around the wrist and the arm that leaves the picture."""
    wrist, elbow = np.asarray(wrist, float), np.asarray(elbow, float)
    way = unit(elbow - wrist)
    side = unit(np.cross(way, [0.1, .2, 1]))
    up = np.cross(side, way)
    rng = np.random.default_rng(seed)
    wave = rng.random((6, 2)) * 2 * np.pi
    rings, uv = [], []
    length = np.linalg.norm(elbow - wrist)
    stations = [(.006, .86), (.0, .97), (.0, 1.04), (.006, 1.10), (.03, 1.12), (.036, 1.10), (.039, 1.03)] + [(d, 1.03 + .5 * d) for d in np.linspace(.045, length, 34)]
    for d, k in stations:
        ring = []
        for a in np.linspace(0, 2 * np.pi, 56, endpoint=False):
            fold = 0
            if d > .042:
                fold = .045 * np.sin(d * 95 + 2.2 * np.sin(a + wave[0, 0]) + wave[1, 0]) * (1 + np.sin(a * 2 + wave[2, 0])) * np.exp(-d * 2)
                fold += .03 * np.sin(d * 48 + 3 * np.sin(a * 2 + wave[3, 0]))
            r = wide * (k + fold)
            ring.append(wrist + way * d + side * np.cos(a) * r + up * np.sin(a) * r * .86)
            uv.append(tone(SLEEVE, a / (2 * np.pi), .3 + 1.6 * d % .6))
        rings.append(ring)
    points = np.array(rings).reshape(-1, 3)
    faces = grid(len(stations), 56, wrap=True)
    if (smooth(points, faces)[56 * 20:56 * 21] * (points[56 * 20:56 * 21] - points[56 * 20:56 * 21].mean(0))).sum() < 0:
        faces = faces[:, ::-1]
    model.add(points, faces, np.array(uv).reshape(-1, 2), CLOTH)


def pencil(model, tip, way, long=.165):
    way = unit(way)
    side = unit(np.cross(way, [.2, 1, .1]))
    up = np.cross(way, side)
    tip = np.asarray(tip, float)
    for profile, around, colour, finish in (
        ([(0, .00025), (.0012, .0005), (.006, .00135)], 14, LEAD, METAL),
        ([(.006, .00135), (.0135, .0026), (.0185, .0036)], 14, WOOD, CLOTH),
        ([(long, .0037), (long + .001, .004), (long + .011, .004), (long + .012, .0037)], 18, LEAD, METAL),
        ([(long + .012, .0036), (long + .021, .0036), (long + .023, .0028), (long + .0235, 0)], 18, NAIL, RUBBER),
    ):
        points, faces = turned(profile, tip, way, around)
        model.add(points, faces, tone(colour, .5, .5), finish)
    rings = []
    for d, reach in ((.0165, .0034), (.0190, .0037), (.05, .0037), (.10, .0037), (long, .0037)):
        rings.append([tip + way * (d - (.0014 if k % 2 and d < .017 else 0)) + (side * np.cos(a) + up * np.sin(a)) * reach * (1 if k % 2 == 0 else .93)
                      for k, a in enumerate(np.linspace(0, 2 * np.pi, 12, endpoint=False))])
    points, faces = loft(rings)
    points, faces = flat(points, faces)
    model.add(points, faces, tone(YELLOW, .5, .5), PAINT)


def writing_hand():
    """A right hand with a pencil. The point of the pencil is the origin; the
    paper lies flat, the line runs along y and the wrist comes from the right."""
    model = Model()
    back = np.array([-.10, .25, 1.0])
    soft = Soft((-.02, -.165, -.012), (.198, .055, .098), .0013)
    creases = []
    wrist, arm = np.array([.112, -.082, .030]), np.array([.172, -.140, .034])
    knuckles = np.array([[.052, .010, .064], [.071, .001, .062], [.086, -.013, .054], [.096, -.030, .042]])
    soft.join(soft.bone(wrist + (arm - wrist) * .92, wrist, .027, .0255), .01)
    for k, r in zip(knuckles, (.0128, .0128, .0122, .0112)):
        soft.join(soft.bone(wrist + (k - knuckles.mean(0)) * .35, k, .0185, r), .014)
    soft.join(soft.egg(wrist + [-.022, .018, .010], (.034, .032, .020)), .016)
    soft.join(soft.bone(wrist + [-.006, .004, -.006], [.082, -.040, .012], .019, .014), .012)
    index = [knuckles[0], [.034, .0275, .0510], [.0185, .0200, .0300], [.0108, .0085, .0165]]
    middle = [knuckles[1], [.052, .0230, .0400], [.0325, .0115, .0210], [.0185, .0010, .0125]]
    ring = [knuckles[2], [.071, .0080, .0300], [.0500, -.0020, .0130], [.0350, -.0120, .0095]]
    little = [knuckles[3], [.083, -.0130, .0200], [.0630, -.0200, .0090], [.0480, -.0270, .0075]]
    thumb = [[.090, -.050, .034], [.056, -.0330, .0430], [.0290, -.0150, .0320], [.0125, -.0040, .0205]]
    finger(soft, index, (.0118, .0096, .0082, .0070), creases, back)
    finger(soft, middle, (.0118, .0098, .0084, .0072), creases, back)
    finger(soft, ring, (.0110, .0092, .0080, .0068), creases, back)
    finger(soft, little, (.0100, .0082, .0070, .0060), creases, back)
    finger(soft, thumb, (.0165, .0125, .0104, .0084), creases, back + [-.6, -.6, 0])
    soft.join(soft.egg([.078, -.030, .040], (.022, .018, .015)), .012)
    for k in knuckles:
        soft.join(soft.egg(k + unit(back) * .003, (.0108, .0108, .0100)), .006)
    for a, b in creases:
        soft.carve(soft.bone(a, b, .00065, .00065), .0016)
    for k in knuckles[:3]:
        d = unit(k - wrist)
        soft.join(soft.bone(k - d * .008 + unit(back) * .0085, wrist + d * .020 + unit(back) * .0175, .0026, .0020), .009)
    points, faces, normals = soft.mesh()
    warm = [(np.asarray(j), .009, .55) for f in (index, middle, ring, little, thumb) for j in f[1:3]]
    warm += [(np.asarray(f[-1]), .008, .75) for f in (index, middle, ring, little, thumb)] + [(k, .011, .45) for k in knuckles]
    model.add(points, faces, flesh(points, normals, warm, back), SKIN, normals)
    nail(model, index[-1], np.asarray(index[-2]), back + [-.35, .55, 0], .0062)
    nail(model, thumb[-1], np.asarray(thumb[-2]), np.array([-.72, -.42, .75]), .0076)
    nail(model, middle[-1], np.asarray(middle[-2]), back + [-.2, .75, -.1], .0060)
    pencil(model, (0, 0, 0), (.44, .06, .80))
    sleeve(model, wrist + (arm - wrist) * .42, arm + (arm - wrist) * 3.6, .037, 5)
    return model


def stick_hand():
    """A left hand around the grip of the stick. The top of the grip is near
    the origin, the forearm comes from below left."""
    model = Model()
    profile = [(-.125, .0), (-.125, .0135), (-.11, .0145), (-.095, .0165), (-.075, .0158), (-.055, .0172), (-.035, .0165), (-.015, .0178), (.004, .0185), (.016, .0165), (.022, .010), (.0235, 0)]
    points, faces = turned(profile, (0, 0, 0), (0, .12, 1), 32)
    model.add(points, faces, tone(GRIP, .5, .4), RUBBER)
    points, faces = turned([(0, 0), (0, .0052), (.004, .0050), (.0055, .0038), (.006, 0)], (-.003, -.010, .0165), (0, -.75, .66), 16)
    model.add(points, faces, tone(NAIL, 1, 1), RUBBER)
    points, faces = tube([(0, -.010, -.12), (0, -.03, -.22), (0, -.025, -.40)], .0105, 16)
    model.add(points, faces, tone(LEAD, .6, .5), METAL)
    back = np.array([-1.0, -.10, .25])
    soft = Soft((-.125, -.180, -.140), (.050, .052, .045), .0013)
    creases = []
    wrist, arm = np.array([-.040, -.080, -.062]), np.array([-.082, -.150, -.098])
    knuckles = np.array([[-.040, .002, -.002], [-.0425, .004, -.0225], [-.0410, .001, -.0430], [-.0370, -.005, -.0610]])
    soft.join(soft.bone(wrist + (arm - wrist) * .92, wrist, .027, .0255), .01)
    for k, r in zip(knuckles, (.0125, .0125, .0118, .0108)):
        soft.join(soft.bone(wrist + (k - knuckles.mean(0)) * .4, k, .0185, r), .014)
    soft.join(soft.egg([-.034, -.036, -.034], (.018, .034, .031)), .012)
    curls = []
    for k, z, r in zip(knuckles, (-.006, -.0275, -.0475, -.0655), (.0100, .0102, .0096, .0084)):
        curls.append([k, [-.0170, .0305, z], [.0170, .0270, z - .002], [.0265, .0040, z - .003]])
        finger(soft, curls[-1], (.0116, r, r * .93, r * .84), creases, back + [.35, 1.4, 0])
    thumb = [[-.034, -.046, -.020], [-.024, -.030, .006], [-.004, -.0225, .0165], [.0165, -.0135, .0185]]
    finger(soft, thumb, (.0160, .0125, .0106, .0088), creases, np.array([-.1, -.7, .9]))
    for k in knuckles:
        soft.join(soft.egg(k + unit(back) * .0035, (.0105, .0105, .0098)), .006)
    for a, b in creases:
        soft.carve(soft.bone(a, b, .00065, .00065), .0016)
    for k in knuckles[:3]:
        d = unit(k - wrist)
        soft.join(soft.bone(k - d * .008 + unit(back) * .0085, wrist + d * .018 + unit(back) * .0185, .0026, .0020), .009)
    points, faces, normals = soft.mesh()
    warm = [(np.asarray(j), .009, .55) for f in curls + [thumb] for j in f[1:3]]
    warm += [(np.asarray(f[-1]), .008, .75) for f in curls + [thumb]] + [(k, .011, .5) for k in knuckles]
    model.add(points, faces, flesh(points, normals, warm, back), SKIN, normals)
    nail(model, thumb[-1], np.asarray(thumb[-2]), np.array([-.15, -.55, .95]), .0078)
    sleeve(model, wrist + (arm - wrist) * .42, arm + (arm - wrist) * 3.4, .037, 9)
    return model


def paint(path):
    size = 1024
    rng = np.random.default_rng(12)
    row = size // TONES
    pixels = np.zeros((size, size, 3))
    u = np.linspace(0, 1, size)[None, :, None]
    v = np.linspace(0, 1, row)[:, None, None]
    grain = np.asarray(Image.fromarray((rng.random((row, size)) * 255).astype(np.uint8)), float)[..., None] / 255 - .5

    def mix(a, b, t):
        return np.array(a, float) * (1 - t) + np.array(b, float) * t

    fill = {
        FLESH: mix((204, 156, 126), (188, 108, 86), u) * (1.08 - .26 * v),
        NAIL: mix(mix((222, 158, 138), (226, 172, 152), np.clip(u * 1.2, 0, 1)), (232, 196, 176), np.clip((u - .86) * 9, 0, 1)) * (1 - .12 * v),
        SLEEVE: mix((196, 190, 170), (180, 174, 154), v) * (1 + .10 * grain),
        JEANS: mix((104, 100, 82), (86, 84, 70), v) * (1 + .10 * grain),
        GRIP: np.ones((row, size, 3)) * (34, 34, 36) * (1 + .15 * grain),
        WOOD: mix((214, 170, 118), (196, 148, 96), v) * (1 + .06 * grain),
        LEAD: mix((58, 60, 66), (150, 152, 156), u),
        YELLOW: np.ones((row, size, 3)) * (214, 158, 44) * (1 + .03 * grain),
    }
    for index, colour in fill.items():
        pixels[index * row:index * row + row] = np.broadcast_to(colour, (row, size, 3))
    pixels[-6:, -6:] = 255
    Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8)).save(path, optimize=True)


def finish(path, make):
    write(path, *partition(*bake(make(), SUN, reach=.05, rays=128, spread=.05), slack=4e-4))


if __name__ == "__main__":
    out = sys.argv[1]
    paint(f"{out}/hands.png")
    with Pool(2) as pool:
        pool.starmap(finish, [(f"{out}/writing.mesh", writing_hand), (f"{out}/stick.mesh", stick_hand)])
