"""The two hands with their sleeves, the pencil and the stick: soft shapes grown
around bones. Every part comes as corners, faces, the name of its look and,
for skin, a colour for every corner."""

import numpy as np
from scipy.ndimage import map_coordinates
from skimage.measure import marching_cubes

from solid import flat, grid, loft, smooth, tube, turned, unit


def mix(a, b, t):
    """Two colours as seen on a screen, mixed and given back as light."""
    t = np.clip(np.asarray(t, float), 0, 1)[..., None]
    return ((np.array(a, float) * (1 - t) + np.array(b, float) * t) / 255) ** 2.2


class Soft:
    """A distance field that joins its parts smoothly. A part only touches the
    field close to it; further off there is nothing to see."""

    margin = .02

    def __init__(self, low, high, step):
        self.axes = [np.arange(a, b, step, dtype="f4") for a, b in zip(low, high)]
        self.low, self.step = np.asarray(low, float), step
        self.field = np.full([len(axis) for axis in self.axes], 1e3, "f4")

    def near(self, low, high):
        """The part of the field in a box, and the places in it."""
        box = tuple(slice(*np.searchsorted(axis, (a - self.margin, b + self.margin))) for axis, a, b in zip(self.axes, low, high))
        return box, np.stack(np.meshgrid(*(axis[part] for axis, part in zip(self.axes, box)), indexing="ij"), -1)

    def join(self, part, soft):
        box, other = part
        field = self.field[box]
        h = np.clip(.5 + .5 * (field - other) / soft, 0, 1)
        self.field[box] = field * (1 - h) + other * h - soft * h * (1 - h)

    def carve(self, part, soft):
        box, other = part
        field = self.field[box]
        h = np.clip(.5 - .5 * (field + other) / soft, 0, 1)
        self.field[box] = field * (1 - h) - other * h + soft * h * (1 - h)

    def bone(self, a, b, ra, rb):
        a, b = np.asarray(a, "f4"), np.asarray(b, "f4")
        thick = max(ra, rb)
        box, at = self.near(np.minimum(a, b) - thick, np.maximum(a, b) + thick)
        d = b - a
        t = np.clip(((at - a) @ d) / (d @ d), 0, 1)
        return box, np.sqrt(np.square(at - a - t[..., None] * d).sum(-1)) - (ra + (rb - ra) * t)

    def egg(self, centre, axes):
        centre = np.asarray(centre, "f4")
        box, at = self.near(centre - axes, centre + axes)
        k = np.sqrt(np.square((at - centre) / np.asarray(axes, "f4")).sum(-1))
        return box, (k - 1) * min(axes) * np.clip(k, .4, 1.4) ** .5

    def mesh(self):
        points, faces, _, _ = marching_cubes(self.field, 0, spacing=(self.step,) * 3)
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
        for shift in (-.0030, .0004, .0034):
            place = joints[i] + way * shift + unit(back) * radii[i] * 1.265
            side = unit(np.cross(way, back))
            creases.append((place - side * radii[i] * .6, place + side * radii[i] * .6))


def mix_seen(v, u):
    """The bed of a nail, darker towards its sides."""
    return np.array((222, 160, 140)) * (1 - .10 * abs(u) ** 3) + np.array((0, 6, 6)) * v


def nail(parts, tip, before, back, wide):
    way = unit(np.asarray(tip, float) - before)
    side = unit(np.cross(way, back))
    out = unit(np.cross(side, way))
    points, tones = [], []
    for v in np.linspace(-1, 1, 41):
        for u in np.linspace(-1, 1, 33):
            round_end = 1 - .30 * abs(u) ** 2.6
            along = v * wide * 1.20 * (round_end if v > 0 else 1 - .12 * abs(u) ** 3)
            bend = u * 1.02
            points.append(np.asarray(tip) - way * wide * .32 + way * along + side * np.sin(bend) * wide * .92
                          + out * (np.cos(bend) * wide * 1.02 - wide * .02 - .10 * wide * max(v, 0) ** 2))
            pale = np.clip((v - .80) * 9, 0, 1) + .55 * np.clip((-.62 - v - .25 * u * u) * 6, 0, 1)
            tones.append(mix(mix_seen(v, u), (238, 214, 196), pale))
    points = np.array(points)
    faces = grid(41, 33)
    if smooth(points, faces)[20 * 33 + 16] @ out < 0:
        faces = faces[:, ::-1]
    parts.append((points, faces, "nail", np.array(tones)))


def flesh(points, normals, warm, back):
    """Redder at joints and tips, paler on the back, and never quite even."""
    heat = np.zeros(len(points))
    for place, reach, strength in warm:
        heat += strength * np.exp(-np.sum((points - place) ** 2, 1) / (2 * reach**2))
    up = normals @ unit(back)
    rng = np.random.default_rng(2)

    def waves(*sizes):
        return sum(np.sin(points @ rng.normal(size=3) * k + rng.random() * 6) for k in sizes for _ in range(3)) / (2 * len(sizes))

    spots = waves(260, 420, 700)
    tone = mix((206, 158, 128), (186, 104, 84), .12 + .62 * np.clip(heat, 0, 1.3) + .14 * waves(90, 150) + .12 * spots)
    return tone * (1 + .10 * up + .05 * spots)[:, None]


def sleeve(parts, wrist, elbow, wide, seed):
    """A rolled cotton cuff around the wrist and the arm that leaves the picture."""
    wrist, elbow = np.asarray(wrist, float), np.asarray(elbow, float)
    way = unit(elbow - wrist)
    side = unit(np.cross(way, [0.1, .2, 1]))
    up = np.cross(side, way)
    rng = np.random.default_rng(seed)
    creases = [(rng.uniform(.05, .36), rng.uniform(0, 2 * np.pi), rng.normal() * .012, rng.uniform(.005, .012), rng.uniform(.08, .24)) for _ in range(46)]
    rings = []
    length = np.linalg.norm(elbow - wrist)
    stations = [(.006, .86), (.0, .97), (.0, 1.04), (.006, 1.10), (.03, 1.12), (.036, 1.10), (.039, 1.03)] + [(d, 1.05 + 1.15 * d) for d in np.linspace(.045, length, 150)]
    for d, k in stations:
        ring = []
        for a in np.linspace(0, 2 * np.pi, 120, endpoint=False):
            fold = 0
            if d > .042:
                for centre, spot, lean, broad, high in creases:
                    off = (a - spot + np.pi) % (2 * np.pi) - np.pi
                    line = (d - centre - lean * off) / broad
                    fold += high * np.exp(-abs(line) ** 1.3 - (off / .9) ** 2)
            r = wide * (k + fold)
            ring.append(wrist + way * d + side * np.cos(a) * r + up * np.sin(a) * r * .86)
        rings.append(ring)
    points = np.array(rings).reshape(-1, 3)
    faces = grid(len(stations), 120, wrap=True)
    if (smooth(points, faces)[120 * 20:120 * 21] * (points[120 * 20:120 * 21] - points[120 * 20:120 * 21].mean(0))).sum() < 0:
        faces = faces[:, ::-1]
    parts.append((points, faces, "shirt", None))


def pencil(parts, tip, way, long=.165):
    way = unit(way)
    side = unit(np.cross(way, [.2, 1, .1]))
    up = np.cross(way, side)
    tip = np.asarray(tip, float)
    for profile, around, look in (
        ([(0, .00025), (.0012, .0005), (.006, .00135)], 40, "lead"),
        ([(.006, .00135), (.0135, .0026), (.0185, .0036)], 40, "wood"),
        ([(long, .0037), (long + .001, .004), (long + .011, .004), (long + .012, .0037)], 48, "ferrule"),
        ([(long + .012, .0036), (long + .021, .0036), (long + .023, .0028), (long + .0235, 0)], 48, "eraser"),
    ):
        points, faces = turned(profile, tip, way, around)
        parts.append((points, faces, look, None))
    rings = []
    for d, reach in ((.0165, .0034), (.0190, .0037), (.05, .0037), (.10, .0037), (long, .0037)):
        rings.append([tip + way * (d - (.0014 if k % 2 and d < .017 else 0)) + (side * np.cos(a) + up * np.sin(a)) * reach * (1 if k % 2 == 0 else .93)
                      for k, a in enumerate(np.linspace(0, 2 * np.pi, 12, endpoint=False))])
    points, faces = loft(rings)
    parts.append((*flat(points, faces), "yellow", None))


def writing_hand():
    """A right hand with a pencil. The point of the pencil is the origin; the
    paper lies flat, the line runs along y and the wrist comes from the right."""
    parts = []
    back = np.array([-.10, .25, 1.0])
    soft = Soft((-.02, -.165, -.012), (.198, .055, .098), .0009)
    creases = []
    wrist, arm = np.array([.112, -.082, .030]), np.array([.172, -.140, .034])
    knuckles = np.array([[.052, .010, .064], [.071, .001, .062], [.086, -.013, .054], [.096, -.030, .042]])
    soft.join(soft.bone(wrist + (arm - wrist) * .92, wrist, .027, .0255), .01)
    for k, r in zip(knuckles, (.0128, .0128, .0122, .0112)):
        soft.join(soft.bone(wrist + (k - knuckles.mean(0)) * .35, k, .0185, r), .014)
    soft.join(soft.egg(wrist + [-.022, .018, .010], (.034, .032, .020)), .016)
    soft.join(soft.bone(wrist + [-.006, .004, -.006], [.082, -.040, .012], .0165, .0135), .014)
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
        soft.carve(soft.bone(a, b, .0010, .0010), .0034)
    for k in knuckles[:3]:
        d = unit(k - wrist)
        soft.join(soft.bone(k - d * .008 + unit(back) * .0085, wrist + d * .020 + unit(back) * .0185, .0030, .0024), .007)
    points, faces, normals = soft.mesh()
    warm = [(np.asarray(j), .009, .55) for f in (index, middle, ring, little, thumb) for j in f[1:3]]
    warm += [(np.asarray(f[-1]), .008, .75) for f in (index, middle, ring, little, thumb)] + [(k, .011, .45) for k in knuckles]
    parts.append((points, faces, "skin", flesh(points, normals, warm, back)))
    nail(parts, index[-1], np.asarray(index[-2]), back + [-.35, .55, 0], .0062)
    nail(parts, thumb[-1], np.asarray(thumb[-2]), np.array([-.72, -.42, .75]), .0076)
    nail(parts, middle[-1], np.asarray(middle[-2]), back + [-.2, .75, -.1], .0060)
    pencil(parts, (0, 0, 0), (.44, .06, .80))
    sleeve(parts, wrist + (arm - wrist) * .50, arm + (arm - wrist) * 3.6, .0315, 5)
    return parts


def stick_hand():
    """A left hand around the grip of the stick. The top of the grip is near
    the origin, the forearm comes from below left."""
    parts = []
    profile = [(-.125, .0), (-.125, .0135), (-.11, .0145), (-.095, .0165), (-.075, .0158), (-.055, .0172), (-.035, .0165), (-.015, .0178), (.004, .0185), (.016, .0165), (.022, .010), (.0235, 0)]
    points, faces = turned(profile, (0, 0, 0), (0, .12, 1), 90)
    parts.append((points, faces, "gasket", None))
    points, faces = turned([(0, 0), (0, .0052), (.004, .0050), (.0055, .0038), (.006, 0)], (-.003, -.010, .0165), (0, -.75, .66), 40)
    parts.append((points, faces, "red", None))
    points, faces = tube([(0, -.010, -.12), (0, -.03, -.22), (0, -.025, -.40)], .0105, 40)
    parts.append((points, faces, "bare", None))
    back = np.array([-1.0, -.10, .25])
    soft = Soft((-.125, -.180, -.140), (.050, .052, .045), .0009)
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
        soft.carve(soft.bone(a, b, .0010, .0010), .0034)
    for k in knuckles[:3]:
        d = unit(k - wrist)
        soft.join(soft.bone(k - d * .008 + unit(back) * .0085, wrist + d * .018 + unit(back) * .0185, .0026, .0020), .009)
    points, faces, normals = soft.mesh()
    warm = [(np.asarray(j), .009, .55) for f in curls + [thumb] for j in f[1:3]]
    warm += [(np.asarray(f[-1]), .008, .75) for f in curls + [thumb]] + [(k, .011, .5) for k in knuckles]
    parts.append((points, faces, "skin", flesh(points, normals, warm, back)))
    nail(parts, thumb[-1], np.asarray(thumb[-2]), np.array([-.15, -.55, .95]), .0078)
    sleeve(parts, wrist + (arm - wrist) * .50, arm + (arm - wrist) * 3.4, .0315, 9)
    return parts
