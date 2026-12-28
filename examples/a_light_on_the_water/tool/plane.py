"""The crop duster: a low wing with struts, one seat, one propeller, a tail wheel.

Proportions follow the published dimensions of the Cessna 188 (7.7 m long,
12.3 m across). The paint is invented and carries no marks of any maker.
x points right, y forward, z up, in metres from a point above the wing.
"""

import sys
from multiprocessing import Pool

import numpy as np
from scipy.interpolate import PchipInterpolator
from PIL import Image, ImageDraw, ImageFilter

from solid import (CLOTH, GLASS, METAL, PAINT, PROP, RUBBER, Model, bake, bar, box, grid, loft, outward,
                   partition, tube, turned, unit, write)

AHEAD = 2.2
SIZE = 2048
SIDE, WING, BELOW, TAIL, FLAT = (0, 0), (0, 700), (0, 1110), (0, 1520), (900, 1520)
SCALE = 240.0
CREAM, ACCENT, NAVY, DARK, BARE, TREAD, SEAT, STONE = range(8)

SUN = (-0.56, -0.36, 0.75)


def at(s, table):
    return np.interp(s, *zip(*table))


TOP = [(0.05, .20), (.2, .31), (.97, .43), (1.77, .59), (2.54, .72), (3.0, .74), (3.8, .72), (4.74, .654), (5.1, .633), (7.0, .55), (7.62, .50)]
BOTTOM = [(0.05, -.24), (.17, -.37), (.36, -.49), (.96, -.576), (1.48, -.576), (2.6, -.51), (3.68, -.33), (6.1, .05), (7.16, .225), (7.62, .44)]
HALF = [(0.05, .33), (.2, .44), (.6, .52), (1.5, .555), (3.0, .57), (3.8, .53), (4.7, .43), (6.1, .235), (7.16, .10), (7.62, .03)]
ROUND_TOP = [(0, 2.3), (1.0, 2.6), (2.5, 3.0), (3.8, 2.8), (4.8, 2.2), (7.6, 2.0)]
ROUND_BOTTOM = [(0, 2.4), (1.0, 3.2), (3.0, 3.4), (5.0, 2.6), (7.6, 2.0)]


def ring(half, top, bottom, n_top, n_bottom, count):
    turn = np.linspace(0, 2 * np.pi, count, endpoint=False)
    c, s = np.cos(turn), np.sin(turn)
    middle = bottom + (top - bottom) * 0.46
    n = np.where(s > 0, n_top, n_bottom)
    x = half * np.sign(c) * np.abs(c) ** (2 / n)
    z = middle + np.where(s > 0, top - middle, middle - bottom) * np.sign(s) * np.abs(s) ** (2 / n)
    return x, z


def side_uv(points):
    return np.stack([SIDE[0] + (AHEAD - points[:, 1] + .45) * SCALE, SIDE[1] + (2.15 - points[:, 2]) * SCALE], 1) / SIZE


def swatch(index):
    return ((FLAT[0] + 40 + index * 80) / SIZE, (FLAT[1] + 40) / SIZE)


def curve(s, table):
    """Through the places of [table] without a kink at any of them."""
    return float(PchipInterpolator(*zip(*table))(s))


def fuselage(model, end=7.62, around=40, parts=34):
    """[around] corners to a ring and [parts] along; for a close look more."""
    stations = np.concatenate([[.05, .09, .15, .24, .36, .5], np.linspace(.7, 7.4, parts), [7.55, 7.62]])
    stations = np.append(stations[stations < end], end)
    rings = []
    for s in stations:
        x, z = ring(*(curve(s, table) for table in (HALF, TOP, BOTTOM, ROUND_TOP, ROUND_BOTTOM)), around)
        rings.append(np.stack([x, np.full_like(x, AHEAD - s), z], 1))
    points, faces = loft(rings)
    model.add(points, faces, side_uv(points))


def scoop(model):
    points, faces = tube([(-.1, .55, .60), (-.1, .42, .66), (-.1, .2, .69), (-.1, .0, .69)], [.03, .07, .08, .05], 10)
    model.add(points, faces, swatch(CREAM), PAINT)


def cowling(model):
    y = AHEAD - 0.045
    for x in (-.2, .2):
        points, faces = turned([(-.05, .0), (-.05, .115), (0.0, .125), (.022, .135), (.022, .15), (0, .155), (-.05, .155)], (x, y, .08), (0, 1, 0), 20)
        dark = np.linalg.norm(points[:, [0, 2]] - [x, .08], axis=1) < .13
        model.add(points, faces, np.where(dark[:, None], swatch(DARK), swatch(ACCENT)), PAINT)
    points, faces = box((-.17, y - .1, -.27), (.17, y + .012, -.15))
    model.add(points, faces, swatch(DARK), RUBBER)
    points, faces = turned([(-.12, .155), (.0, .165), (.1, .15), (.2, .115), (.28, .07), (.33, .03), (.345, 0)], (0, AHEAD, 0), (0, 1, 0), 28)
    model.add(points, faces, swatch(ACCENT), PAINT)
    for side in (-1,):
        points, faces = tube([(side * .44, 1.35, -.42), (side * .52, 1.28, -.5), (side * .56, 1.1, -.55), (side * .56, .92, -.57)], .045, 12)
        model.add(points, faces, swatch(BARE), METAL)


def airfoil(count, thick, camber=.02):
    x = (1 - np.cos(np.linspace(0, np.pi, count))) / 2
    t = 5 * thick * (.2969 * np.sqrt(x) - .126 * x - .3516 * x**2 + .2843 * x**3 - .1036 * x**4)
    c = np.where(x < .4, camber / .16 * (.8 * x - x * x), camber / .36 * (.2 + .8 * x - x * x))
    upper, lower = np.stack([x, c + t], 1), np.stack([x, c - t], 1)
    return np.vstack([upper[::-1], lower[1:-1]]), count


def wing(model, count=13, hinges=True):
    shape, count = airfoil(count, .125)
    stations = [(.35, 1.55, 3.18, -.40, 1), (.7, 1.55, 3.18, -.40, 1), (1.05, 1.55, 3.18, -.40, 1), (1.35, 1.55, 3.18, -.395, 1), (1.7, 1.55, 3.18, -.355, 1),
                (2.1, 1.55, 3.18, -.305, 1), (2.55, 1.55, 3.18, -.25, 1), (3.0, 1.55, 3.18, -.195, 1), (3.33, 1.55, 3.18, -.155, 1),
                (3.75, 1.57, 3.12, -.105, 1), (4.2, 1.59, 3.06, -.05, 1), (4.7, 1.615, 2.985, .012, .98), (5.2, 1.64, 2.91, .072, .96),
                (5.65, 1.66, 2.845, .127, .94), (5.92, 1.68, 2.80, .155, .86), (6.06, 1.73, 2.75, .165, .62), (6.14, 1.84, 2.66, .165, .3)]
    rings = []
    for x, lead, trail, z, fat in stations:
        chord = trail - lead
        rings.append(np.stack([np.full(len(shape), x), AHEAD - lead - shape[:, 0] * chord, z + shape[:, 1] * chord * fat], 1))
    points, faces = loft(rings)
    normal = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    u = points[:, 0] * SCALE
    v = (AHEAD - points[:, 1] - 1.5) * SCALE
    for upper in (True, False):
        some = faces[(normal[:, 2] > 0) == upper]
        used, some = np.unique(some, return_inverse=True)
        corner = WING if upper else BELOW
        model.mirrored(points[used], some.reshape(-1, 3), np.stack([corner[0] + u[used], corner[1] + 4 + v[used]], 1) / SIZE)
    root = []
    for y, fat in ((.75, .05), (.68, .12), (.45, .17), (.1, .19), (-.4, .16), (-.9, .1), (-1.35, .03)):
        turn = np.linspace(0, 2 * np.pi, 14, endpoint=False)
        root.append(np.stack([.50 + (.05 + fat * .75) * np.cos(turn), np.full(14, y), -.385 + fat * .72 * np.sin(turn)], 1))
    points, faces = loft(root)
    model.mirrored(points, faces, side_uv(points))
    a, b = np.array([.50, .56, .37]), np.array([3.12, .28, -.06])
    path = a + (b - a) * np.linspace(0, 1, 9)[:, None]
    points, faces = tube(path, .062, 20, squash=.45)
    model.mirrored(points, faces, swatch(CREAM))
    for centre, reach in ((a, .13), (b + [0.03, 0, -.02], .17)):
        points, faces = turned([(reach * np.sin(k), .105 * np.cos(k)) for k in np.radians(np.linspace(-90, 90, 13))], centre, b - a, 28)
        points = centre + (points - centre) * [1, 1.25, .62]
        model.mirrored(points, faces, swatch(ACCENT))
    jury = a + (b - a) * .5
    points, faces = tube([jury, [jury[0] + .02, jury[1] - .05, -.29]], .018, 8)
    model.mirrored(points, faces, swatch(CREAM))
    points, faces = tube([(.95, -1.02, -.5), (3.3, -1.06, -.28), (5.3, -.86, -.03)], .019, 8)
    model.mirrored(points, faces, swatch(BARE), METAL)
    for x in np.linspace(1.15, 5.1, 12) if hinges else ():
        z = np.interp(x, [.95, 3.3, 5.3], [-.5, -.28, -.03])
        y = np.interp(x, [.95, 3.3, 5.3], [-1.02, -1.06, -.86])
        points, faces = tube([(x, y - .005, z), (x, y - .05, z - .045)], .012, 6)
        model.mirrored(points, faces, swatch(DARK), RUBBER)
        if int(x * 10) % 3 == 0:
            points, faces = tube([(x, y + .02, z), (x, y + .075, z + .042)], .01, 6)
            model.mirrored(points, faces, swatch(BARE), METAL)


def tail(model):
    shape, _ = airfoil(9, .09, 0.0)
    rings = []
    for z, lead, trail, fat in ((.52, 5.25, 7.55, .5), (.66, 5.72, 7.53, .72), (.80, 6.15, 7.52, .9), (.97, 6.37, 7.50, 1), (1.3, 6.45, 7.465, 1),
                                (1.65, 6.535, 7.42, 1), (1.93, 6.60, 7.385, .95), (2.03, 6.64, 7.35, .7), (2.085, 6.72, 7.24, .3)):
        chord = trail - lead
        rings.append(np.stack([shape[:, 1] * min(chord, 1.1) * fat, AHEAD - lead - shape[:, 0] * chord, np.full(len(shape), z)], 1))
    points, faces = loft(rings)
    model.add(points, faces, side_uv(points))
    points, faces = turned([(-.05, .0), (-.05, .05), (0, .055), (.05, .045), (.075, .02), (.08, 0)], (0, AHEAD - 6.75, 2.12), (0, 0, 1), 14)
    model.add(points, faces, swatch(ACCENT))
    rings = []
    for x, lead, trail, fat in ((.03, 6.24, 7.55, 1), (.4, 6.29, 7.52, 1), (.8, 6.35, 7.47, 1), (1.2, 6.42, 7.41, 1), (1.5, 6.49, 7.36, .95), (1.64, 6.58, 7.31, .7), (1.70, 6.72, 7.22, .3)):
        chord = trail - lead
        rings.append(np.stack([np.full(len(shape), x), AHEAD - lead - shape[:, 0] * chord, .42 + shape[:, 1] * chord * fat * .9], 1))
    points, faces = loft(rings)
    uv = np.stack([TAIL[0] + 8 + points[:, 0] * SCALE, TAIL[1] + 8 + (AHEAD - points[:, 1] - 6.2) * SCALE], 1) / SIZE
    model.mirrored(points, faces, uv)


def gear(model):
    path = [(.40, .69, -.50), (.62, .69, -.72), (.88, .69, -.98), (1.10, .69, -1.18)]
    rings = []
    for (x, y, z), wide in zip(path, (.30, .24, .19, .15)):
        rings.append([(x + a, y + b, z + a) for a, b in ((-.018, -wide / 2), (.018, -wide / 2), (.024, 0), (.018, wide / 2), (-.018, wide / 2), (-.024, 0))])
    points, faces = loft(rings)
    model.mirrored(points, faces, swatch(CREAM))
    tyre = [(-.085, .12), (-.09, .16), (-.088, .2), (-.065, .238), (0, .25), (.065, .238), (.088, .2), (.09, .16), (.085, .12)]
    points, faces = turned(tyre, (1.17, .70, -1.22), (1, 0, 0), 26)
    model.mirrored(points, faces, swatch(TREAD), RUBBER)
    points, faces = turned([(-.09, 0), (-.09, .10), (-.075, .13), (.075, .13), (.09, .10), (.075, .055), (.105, .045), (.105, 0)], (1.17, .70, -1.22), (1, 0, 0), 18)
    model.mirrored(points, faces, swatch(CREAM), METAL)
    points, faces = tube([(0, -4.9, .19), (0, -5.25, .17), (0, -5.45, .10)], [.03, .024, .02], 8)
    model.add(points, faces, swatch(BARE), METAL)
    points, faces = turned([(-.03, .03), (-.035, .07), (0, .095), (.035, .07), (.03, .03)], (0, -5.55, .02), (1, 0, 0), 16)
    model.add(points, faces, swatch(TREAD), RUBBER)
    for side in (-.045, .045):
        points, faces = tube([(side, -5.45, .10), (side, -5.55, .02)], .012, 6)
        model.add(points, faces, swatch(BARE), METAL)


def canopy_ring(s):
    top = curve(s, [(2.54, .73), (2.8, .96), (3.05, 1.165), (3.2, 1.235), (3.34, 1.262), (3.65, 1.243), (3.86, 1.185), (4.28, .945), (4.74, .665)])
    base = curve(s, [(2.54, .70), (3.0, .72), (3.8, .62), (4.74, .63)])
    low = curve(s, [(2.54, .36), (2.8, .47), (3.05, .53), (3.4, .54), (3.8, .51), (4.3, .36), (4.74, .06)])
    high = curve(s, [(2.54, .27), (2.8, .32), (3.05, .345), (3.4, .35), (3.8, .33), (4.3, .20), (4.74, .03)])
    return top, base, low, high


def canopy_point(s, t):
    """The skin of the canopy: t runs from the left sill over the roof to the right sill."""
    top, base, low, high = canopy_ring(s)
    a = np.pi * (1 - t)
    c, r = np.cos(a), np.sin(a)
    n = 2 / 3.4
    x = np.sign(c) * np.abs(c) ** n
    z = np.abs(r) ** n
    return np.array([x * (low + (high - low) * z), AHEAD - s, base + (top - base) * z])


def canopy(model, fine=1):
    def strip(path, wide, thick=.03, colour=CREAM):
        points = np.array([canopy_point(s, t) for s, t in path])
        middle = np.array([0, points[:, 1].mean() - .1, .8])
        out = unit(points.mean(axis=0) - middle)
        along = unit(points[-1] - points[0])
        points, faces = bar(points, wide, thick, np.cross(along, out))
        model.add(points, faces, swatch(colour), bake=False)

    across = np.linspace(0, 1, 12 * fine + 1)
    for t in (.255, .745):
        strip([(s, t if s > 2.95 else t) for s in np.linspace(2.62, 3.12, 6 * fine + 1)], .05, .045)
    strip([(3.10, t) for t in across], .055, .04)
    strip([(3.80, t) for t in across], .075, .035)
    for side in (0.0, 1.0):
        strip([(s, side) for s in np.linspace(2.56, 4.70, 11 * fine + 1)], .05, .035)
    strip([(s, .5) for s in np.linspace(3.10, 3.80, 5)], .30, .03)
    for t in (.33, .67):
        strip([(s, t) for s in np.linspace(3.80, 4.66, 6 * fine + 1)], .035, .03)
    for low, high in ((2.56, 3.10), (3.10, 3.80), (3.80, 4.70)):
        stations, around = np.linspace(low, high, 6), np.linspace(0, 1, 17)
        points = np.array([canopy_point(s, t) * [.985, 1, 1] - [0, 0, .008] for s in stations for t in around])
        model.add(points, outward(points - points.mean(axis=0), grid(6, 17)), swatch(CREAM), GLASS)
    points, faces = box((-.40, -1.52, .30), (.40, -.42, .60))
    model.add(points, faces, swatch(DARK), RUBBER)
    points, faces = bar([(0, -1.02, .55), (0, -1.1, .8), (0, -1.16, 1.02)], .42, .09, (1, 0, 0), .5)
    model.add(points, faces, swatch(SEAT), CLOTH)


def pilot(model):
    chest = [((0, -.9, .50), .19, .13), ((0, -.92, .62), .215, .14), ((0, -.94, .74), .20, .12), ((0, -.94, .82), .11, .08), ((0, -.93, .87), .055, .055)]
    rings = []
    for (x, y, z), a, b in chest:
        turn = np.linspace(0, 2 * np.pi, 16, endpoint=False)
        rings.append(np.stack([x + a * np.cos(turn), y + b * np.sin(turn), np.full(16, z)], 1))
    points, faces = loft(rings)
    model.add(points, faces, swatch(STONE), CLOTH)
    points, faces = turned([(-.125, 0), (-.115, .05), (-.07, .083), (0, .098), (.06, .09), (.1, .06), (.118, 0)], (0, -.91, .985), (0, .1, 1), 16)
    model.add(points, faces, swatch(SEAT), CLOTH)
    points, faces = tube([(-.105, -.91, .97), (-.1, -.91, 1.05), (-.06, -.91, 1.10), (0, -.91, 1.115), (.06, -.91, 1.10), (.1, -.91, 1.05), (.105, -.91, .97)], .016, 8)
    model.add(points, faces, swatch(DARK), RUBBER)
    for side in (-1, 1):
        points, faces = turned([(-.03, .0), (-.03, .04), (.02, .045), (.035, .03), (.035, 0)], (side * .1, -.91, .97), (side, 0, 0), 12)
        model.add(points, faces, swatch(DARK), RUBBER)
        points, faces = tube([(side * .19, -.93, .75), (side * .25, -.8, .62), (side * .16, -.58, .6)], [.06, .05, .04], 8)
        model.add(points, faces, swatch(STONE), CLOTH)


def propeller(model):
    turn = np.linspace(0, 2 * np.pi, 72, endpoint=False)
    radii = [.16, .35, .6, .85, 1.0, 1.06, 1.1]
    points = np.array([(r * np.cos(a), AHEAD + .09, r * np.sin(a)) for r in radii for a in turn])
    r = np.repeat(radii, 72) / 1.1
    uv = np.stack([np.tile(turn, len(radii)) / (2 * np.pi), r], 1)
    model.add(points, grid(len(radii), 72, wrap=True), uv, PROP, np.tile([0.0, 1, 0], (len(points), 1)), bake=False)


def paint(path, accent, dark):
    """The colours of every surface, laid out flat."""
    zoom = 2
    image = Image.new("RGB", (SIZE * zoom, SIZE * zoom), (232, 224, 205))
    d = ImageDraw.Draw(image)
    k = SCALE * zoom

    def place(corner, points):
        return [((corner[0] + x * SCALE) * zoom, (corner[1] + y * SCALE) * zoom) for x, y in points]

    def side(points):
        return place(SIDE, [(s + .45, 2.15 - z) for s, z in points])

    def bow(*points):
        along = np.linspace(points[0][0], points[-1][0], 160)
        return list(zip(along, PchipInterpolator(*zip(*points))(along)))

    waist = [(-.45, .10), (.6, .14), (2.2, .33), (3.0, .40), (3.8, .33)]
    d.polygon(side([(-.45, 2.2), *bow(*waist, (4.6, .37), (5.2, .47)), (5.2, .8), (4.7, .7), (2.5, 2.2)]), fill=accent)
    d.polygon(side(bow(*waist, (5.6, .36), (8, .40)) + bow((-.45, -.07), (.6, -.03), (2.2, .16), (3.0, .23), (3.8, .19), (5.6, .24), (8, .30))[::-1]), fill=dark)
    d.polygon(side(bow((-.45, -.11), (.6, -.07), (2.2, .12), (3.0, .19), (3.8, .15), (5.6, .205), (8, .27)) + bow((-.45, -.14), (.6, -.10), (2.2, .09), (3.0, .16), (3.8, .12), (5.6, .18), (8, .25))[::-1]), fill=accent)
    d.polygon(side([(.0, .55), (.2, .29), (1.0, .405), (2.56, .68), (2.56, .9)]), fill=(42, 46, 52))
    d.polygon(side([(6.52, 1.62), (7.6, 1.62), (7.6, 2.2), (6.4, 2.2)]), fill=accent)
    d.polygon(side([(6.49, 1.55), (7.6, 1.55), (7.6, 1.59), (6.49, 1.59)]), fill=dark)
    for corner in (WING, BELOW):
        d.rectangle(place(corner, [(0, 0), (6.3, 1.72)]), fill=(232, 224, 205) if corner == WING else (214, 210, 198))
        d.polygon(place(corner, [(4.45, -.1), (6.3, -.1), (6.3, 1.8), (4.75, 1.8)]), fill=accent)
        d.polygon(place(corner, [(4.28, -.1), (4.37, -.1), (4.67, 1.8), (4.58, 1.8)]), fill=dark)
    d.rectangle(place(WING, [(.6, .16), (1.24, 1.30)]), fill=(66, 68, 70))
    d.rectangle(place(TAIL, [(0, 0), (1.8, 1.5)]), fill=(232, 224, 205))
    d.polygon(place(TAIL, [(1.22, 0), (1.8, 0), (1.8, 1.5), (1.32, 1.5)]), fill=accent)
    for i, colour in enumerate(((232, 224, 205), accent, dark, (24, 25, 28), (150, 152, 155), (38, 38, 40), (92, 66, 46), (120, 124, 112), (0, 0, 0), (255, 255, 255))):
        d.rectangle([(FLAT[0] + i * 80) * zoom, FLAT[1] * zoom, (FLAT[0] + i * 80 + 80) * zoom, (FLAT[1] + 80) * zoom], fill=colour)

    seams = Image.new("L", image.size, 0)
    s = ImageDraw.Draw(seams)

    def seam(points, strength=120, wide=2.4):
        s.line(points, fill=strength, width=round(wide * zoom / 2))

    def rivets(a, b, gap=.045, strength=80):
        (x0, y0), (x1, y1) = a, b
        n = max(int(np.hypot(x1 - x0, y1 - y0) / (gap * k)), 1)
        for i in range(n + 1):
            x, y = x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n
            s.ellipse([x - 1.6, y - 1.6, x + 1.6, y + 1.6], fill=strength)

    for x in (.97, 1.8, 2.55, 3.82, 4.7, 5.5, 6.25):
        line = side([(x, at(x, TOP)), (x, at(x, BOTTOM))])
        seam(line)
        for shift in (-.03, .03):
            rivets(*side([(x + shift, at(x, TOP)), (x + shift, at(x, BOTTOM))]))
    for a, b in (((.3, .02), (.97, .06)), ((1.0, -.2), (3.8, -.05)), ((3.82, .12), (7.2, .36)), ((1.0, .28), (2.5, .42))):
        seam(side([a, b]), 90)
        rivets(*side([(a[0], a[1] - .03), (b[0], b[1] - .03)]))
    seam(side([(2.93, .70), (2.88, .44), (3.05, .40), (3.76, .46), (3.76, .6)]), 150, 3)
    seam(side([(.72, .18), (.93, .2), (.93, .38), (.72, .36), (.72, .18)]), 110)
    seam(side([(.55, -.31), (.93, -.31), (.93, -.05), (.57, -.06), (.55, -.31)]), 110)
    seam(side([(3.96, -.2), (4.24, -.16), (4.24, .02), (3.97, .02), (3.96, -.2)]), 110)
    seam(side([(7.05, .55), (7.05, 2.1)]), 190, 4)
    for z in np.arange(.66, 1.95, .083):
        seam(side([(7.08, z), (7.52 - .06 * z, z)]), 55, 3)
    for corner in (WING, BELOW):
        for x in (1.33, 2.0, 2.66, 3.33, 4.0, 4.65, 5.3, 5.9):
            taper = max(x - 3.33, 0) / 2.6
            line = place(corner, [(x, .05 + .12 * taper), (x, 1.32 - .24 * taper)])
            seam(line, 80)
            rivets(*line)
        seam(place(corner, [(.4, .22), (3.33, .22), (5.95, .34)]), 80)
        for a, b in (((.4, .22), (3.33, .22)), ((3.33, .22), (5.95, .34)), ((.4, .75), (3.33, .75)), ((3.33, .75), (5.95, .72))):
            rivets(*place(corner, [a, b]))
        seam(place(corner, [(1.33, 1.34), (3.33, 1.34), (5.9, 1.05)]), 190, 4)
        seam(place(corner, [(3.33, 1.34), (3.33, 1.7)]), 170, 3)
        for x in np.arange(1.42, 5.9, .083):
            top = 1.36 if x < 3.33 else 1.36 - .285 * (x - 3.33) / 2.57
            seam(place(corner, [(x, top), (x, 1.70 - max(x - 3.33, 0) * .135)]), 42, 3)
    seam(place(TAIL, [(.03, .85), (1.7, .72)]), 190, 4)
    for x in np.arange(.12, 1.6, .083):
        seam(place(TAIL, [(x, .86 - x * .08), (x, 1.35 - x * .09)]), 42, 3)
    for x in (.45, .9, 1.35):
        rivets(*place(TAIL, [(x, .12), (x, .8)]))

    rng = np.random.default_rng(5)
    small = SIZE // 2
    def cloud(size, soft):
        n = Image.fromarray((rng.random((size, size)) * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BICUBIC)
        return np.asarray(n.filter(ImageFilter.GaussianBlur(soft)), float) / 255 - .5
    dirt = cloud(small // 8, 3) * .5 + cloud(64, 8) * .5
    streaks = np.asarray(Image.fromarray((rng.random((SIZE // 3, SIZE // 24)) * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BICUBIC), float) / 255 - .5
    pixels = np.asarray(image.resize((SIZE, SIZE), Image.LANCZOS), float) / 255
    lines = np.asarray(seams.filter(ImageFilter.GaussianBlur(.6)).resize((SIZE, SIZE), Image.LANCZOS), float) / 255
    halo = np.asarray(seams.filter(ImageFilter.GaussianBlur(9)).resize((SIZE, SIZE), Image.LANCZOS), float) / 255
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    s, z = x / SCALE - .45, 2.15 - y / SCALE
    side_part = y < WING[1] - 4
    soot = np.where(side_part, np.exp(-((z + .42 - (s - 1.3) * .10) / (.035 + .045 * np.maximum(s - 1.3, 0))) ** 2) * np.clip((s - 1.25) * 4, 0, 1) * np.exp(-np.maximum(s - 1.3, 0) / 1.7), 0)
    shade = 1 + dirt * .10 + streaks * .035 - halo * .18
    shade *= 1 - lines * .72
    shade *= 1 - soot * .5
    flat_part = (y >= FLAT[1]) & (x >= FLAT[0])
    shade = np.where(flat_part, 1 + dirt * .05, shade)
    Image.fromarray((np.clip(pixels * shade[..., None], 0, 1) * 255).astype(np.uint8)).save(path, optimize=True)


def build(fine=False):
    model = Model()
    fuselage(model, 7.62, *((64, 72) if fine else (40, 34)))
    canopy(model, 3 if fine else 1)
    for part in (cowling, scoop, wing, tail, gear, pilot, propeller):
        part(model)
    return model


def close():
    return build(fine=True)


def far():
    """For when it is small in the picture."""
    model = Model()
    fuselage(model, 7.62, 24, 20)
    canopy(model)
    wing(model, 7, hinges=False)
    for part in (cowling, tail, gear, pilot, propeller):
        part(model)
    return model


def short_strut():
    """The left one alone, for over the close picture of the wing: it ends where
    the metal begins."""
    head = np.array([.50, .56, .37]) * .5 + np.array([3.12, .28, -.06]) * .5
    x, y = head[0] + .02, head[1] - .05
    shape, count = airfoil(61, .125)
    lead, chord = 1.55, 3.18 - 1.55
    top = shape[:count][::-1]
    skin = np.interp(x, [1.7, 2.1], [-.355, -.305]) + chord * np.interp((AHEAD - lead - y) / chord, top[:, 0], top[:, 1])
    points, faces = tube([head, [x, y, skin - .004]], .018, 16)
    model = Model()
    model.add(points * (-1, 1, 1), faces[:, ::-1], swatch(CREAM))
    return model


def nose():
    """What the pilot sees of the outside: no canopy, no cabin, no tail."""
    model = Model()
    fuselage(model, 2.56)
    for part in (cowling, wing, propeller):
        part(model)
    return model


def finish(path, make, slack):
    write(path, *partition(*bake(make(), SUN), slack=slack))


if __name__ == "__main__":
    out = sys.argv[1]
    paint(f"{out}/plane.png", (203, 74, 38), (28, 44, 66))
    paint(f"{out}/plane_two.png", (226, 164, 44), (38, 62, 58))
    with Pool(5) as pool:
        pool.starmap(finish, [(f"{out}/plane.mesh", close, 1e-3), (f"{out}/plane_light.mesh", build, 1.2e-2), (f"{out}/plane_far.mesh", far, 2.5e-2), (f"{out}/short_strut.mesh", short_strut, 1e-4), (f"{out}/nose.mesh", nose, 4e-3)])
