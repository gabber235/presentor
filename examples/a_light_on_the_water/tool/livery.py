"""What is painted on the plane, laid out flat: colour, height of the metal,
dirt and grip. Four sheets: the side with the fin, the top and the underside of
a wing, and the tailplane.

The seams lie where the close picture of the wing has them.
"""

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from scipy.interpolate import PchipInterpolator

from plane import BOTTOM, TOP, at

CREAM = (222, 212, 188)
SHEETS = {
    "side": ((-.45, 7.75), (-.70, 2.25), 1000),
    "wing": ((.30, 6.20), (1.45, 3.30), 1000),
    "below": ((.30, 6.20), (1.45, 3.30), 400),
    "tail": ((0, 1.75), (6.15, 7.65), 800),
}
COATS = {"first": ((203, 74, 38), (28, 44, 66)), "second": ((226, 164, 44), (38, 62, 58))}


def spot(sheet, across, down):
    """Where a place is on its sheet, from 0 to 1. On the side [down] is a height."""
    (a, b), (c, d), _ = SHEETS[sheet]
    y = (np.asarray(down) - c) / (d - c)
    return np.stack([(np.asarray(across) - a) / (b - a), 1 - y if sheet == "side" else y], -1)


class Sheet:
    def __init__(self, name):
        self.name = name
        (a, b), (c, d), self.dots = SHEETS[name]
        self.size = round((b - a) * self.dots), round((d - c) * self.dots)
        self.colour = Image.new("RGB", self.size, (255, 255, 255))
        self.height, self.dirt, self.grip = (Image.new("L", self.size, value) for value in (128, 0, 0))
        self.rng = np.random.default_rng(4)

    def place(self, points):
        points = np.asarray(points, float)
        return [tuple(p) for p in spot(self.name, points[:, 0], points[:, 1]) * self.size]

    def fill(self, points, colour, on=None):
        ImageDraw.Draw(on or self.colour).polygon(self.place(points), fill=colour)

    def line(self, on, points, wide, value):
        ImageDraw.Draw(on).line(self.place(points), fill=value, width=max(round(wide * self.dots), 1), joint="curve")

    def rivets(self, points, gap=.032):
        d, h = ImageDraw.Draw(self.dirt), ImageDraw.Draw(self.height)
        points = np.asarray(points, float)
        way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
        k = self.dots / 1400
        for t in np.arange(0, way[-1], gap):
            (x, y), = self.place([[np.interp(t, way, points[:, i]) for i in (0, 1)]])
            for r, value in ((3.9 * k, 168), (2.9 * k, 200), (1.7 * k, 222)):
                h.ellipse([x - r, y - r, x + r, y + r], fill=value)
            d.ellipse([x - 4 * k, y - 4 * k, x + 4 * k, y + 4 * k], fill=int(self.rng.integers(40, 110)))
            reach = self.rng.exponential(22) * k
            back = (reach, 0) if self.name == "side" else (0, reach)
            d.line([(x, y), (x + back[0], y + back[1])], fill=int(self.rng.integers(15, 55)), width=max(round(2 * k), 1))

    def seam(self, points, wide=.0024, deep=70, dirt=130):
        self.line(self.height, points, wide, deep)
        self.line(self.dirt, points, wide * 1.8, dirt)

    def finished(self):
        k = self.dots / 1000
        dirt = Image.blend(self.dirt.filter(ImageFilter.GaussianBlur(1.3 * k)), self.dirt.filter(ImageFilter.GaussianBlur(12 * k)), .45)
        return {
            "colour": self.colour.filter(ImageFilter.GaussianBlur(.8 * k)),
            "height": self.height.filter(ImageFilter.GaussianBlur(.9 * k)),
            "dirt": dirt,
            "grip": self.grip.filter(ImageFilter.GaussianBlur(1.1 * k)),
        }


def bow(*points):
    along = np.linspace(points[0][0], points[-1][0], 300)
    return list(zip(along, PchipInterpolator(*zip(*points))(along)))


def side(accent, dark):
    s = Sheet("side")
    waist = [(-.45, .10), (.6, .14), (2.2, .33), (3.0, .40), (3.8, .33)]
    s.fill([(-.45, 2.2), *bow(*waist, (4.6, .37), (5.2, .47)), (5.2, .8), (4.7, .9), (2.5, 2.2)], accent)
    s.fill(bow(*waist, (5.6, .36), (8, .40)) + bow((-.45, -.07), (.6, -.03), (2.2, .16), (3.0, .23), (3.8, .19), (5.6, .24), (8, .30))[::-1], dark)
    s.fill(bow((-.45, -.11), (.6, -.07), (2.2, .12), (3.0, .19), (3.8, .15), (5.6, .205), (8, .27)) + bow((-.45, -.14), (.6, -.10), (2.2, .09), (3.0, .16), (3.8, .12), (5.6, .18), (8, .25))[::-1], accent)
    s.fill([(.0, .55), (.2, .29), (1.0, .405), (2.60, .68), (2.60, .9), (0, .9)], (44, 47, 52))
    s.fill([(6.52, 1.62), (7.7, 1.62), (7.7, 2.24), (6.4, 2.24)], accent)
    s.fill([(6.49, 1.55), (7.7, 1.55), (7.7, 1.59), (6.49, 1.59)], dark)
    for x in (.97, 1.8, 2.52, 3.92, 4.8, 5.5, 6.25):
        ends = [(x, at(x, TOP)), (x, at(x, BOTTOM))]
        s.seam(ends)
        for shift in (-.016, .016):
            s.rivets([(x + shift, z) for _, z in ends])
    for a, b in (((.3, .02), (.97, .06)), ((1.0, -.2), (3.8, -.05)), ((3.82, .12), (7.2, .36)), ((1.0, .28), (2.5, .42))):
        s.seam([a, b])
        s.rivets([(a[0], a[1] - .02), (b[0], b[1] - .02)])
    door = [(2.93, .72), (2.88, .44), (3.05, .36), (3.76, .40), (3.80, .72)]
    s.seam(door, .005, 20, 220)
    for hatch in ([(.72, .18), (.93, .2), (.93, .38), (.72, .36), (.72, .18)], [(.55, -.31), (.93, -.31), (.93, -.05), (.57, -.06), (.55, -.31)], [(3.96, -.2), (4.24, -.16), (4.24, .02), (3.97, .02), (3.96, -.2)]):
        s.seam(hatch, .003)
        s.rivets([(p[0] * .93 + q * .07, p[1] * .9 + r * .1) for q, r in [np.mean(hatch[:4], axis=0)] for p in hatch], .06)
    s.seam([(7.05, .55), (7.05, 2.1)], .010, 10, 220)
    for z in np.arange(.66, 1.95, .083):
        s.line(s.height, [(7.09, z), (7.52 - .06 * z, z)], .012, 172)
    for x, z in ((6.75, .75), (6.75, 1.1), (6.72, 1.45)):
        s.rivets([(6.3, z), (7.0, z)])
    soot = Image.new("L", s.size, 0)
    d = ImageDraw.Draw(soot)
    for k in range(220):
        start = 1.28 + s.rng.exponential(.12)
        fan = s.rng.normal() * .035
        reach = s.rng.exponential(1.1)
        d.line(s.place([(start, -.42 + fan), (start + reach, -.42 + fan * (1 + reach * 1.6) + .10 * reach)]), fill=int(s.rng.integers(12, 60)), width=int(s.rng.integers(5, 22)))
    s.dirt = ImageChops.add(s.dirt, soot.filter(ImageFilter.GaussianBlur(9)))
    return s.finished()


def wing(name, accent, dark):
    """The numbers count from the front of the wing, which is 1.5 behind the nose."""
    s = Sheet(name)

    def own(points):
        return [(x, chord + 1.5) for x, chord in points]

    s.fill(own([(4.45, -.1), (6.3, -.1), (6.3, 1.85), (4.75, 1.85)]), accent)
    s.fill(own([(4.28, -.1), (4.37, -.1), (4.67, 1.85), (4.58, 1.85)]), dark)
    for x in (.66, 1.33, 2.0, 2.66, 3.33, 4.0, 4.65, 5.3, 5.9):
        back = max(x - 3.33, 0) / 2.6
        ends = own([(x, .05 + .12 * back), (x, 1.32 - .24 * back)])
        s.line(s.height, ends, .026, 138)
        s.seam([(p + .013, q) for p, q in ends], .0022, 70, 150)
        for shift in (-.006, .006):
            s.rivets([(p + shift, q) for p, q in ends])
    for a, b in (((.4, .22), (3.33, .22)), ((3.33, .22), (5.95, .33)), ((.4, .75), (3.33, .75)), ((3.33, .75), (5.95, .72))):
        s.rivets(own([a, b]))
    for a, b in (((.4, .235), (3.33, .235)), ((3.33, .235), (5.95, .345))):
        s.seam(own([a, b]), .0022, 74, 150)
    for a, b in (((.4, 1.34), (3.33, 1.34)), ((3.33, 1.34), (5.9, 1.05))):
        s.line(s.height, own([a, b]), .013, 10)
        s.line(s.dirt, own([a, b]), .022, 170)
        s.line(s.dirt, own([a, b]), .010, 255)
    s.seam(own([(3.33, 1.34), (3.33, 1.7)]), .008, 10, 255)
    for x in np.arange(.50, 5.9, .083):
        top = 1.375 if x < 3.33 else 1.375 - .285 * (x - 3.33) / 2.57
        end = 1.66 - max(x - 3.33, 0) * .135
        s.line(s.height, own([(x, top), (x, end)]), .013, 176)
        s.line(s.dirt, own([(x + .011, top), (x + .011, end)]), .008, 46)
    if name == "wing":
        corner, far = s.place(own([(.6, .16), (1.24, 1.30)]))
        ImageDraw.Draw(s.grip).rounded_rectangle([*corner, *far], 22, fill=255)
        (x, y), = s.place(own([(1.62, .47)]))
        ImageDraw.Draw(s.height).ellipse([x - 44, y - 44, x + 44, y + 44], outline=60, width=3)
        ImageDraw.Draw(s.dirt).ellipse([x - 44, y - 44, x + 44, y + 44], outline=190, width=4)
    return s.finished()


def tail(accent, dark):
    s = Sheet("tail")
    s.fill([(1.22, 6.1), (1.8, 6.1), (1.8, 7.7), (1.32, 7.7)], accent)
    s.fill([(1.14, 6.1), (1.18, 6.1), (1.28, 7.7), (1.24, 7.7)], dark)
    s.seam([(.03, 7.04), (1.7, 6.91)], .010, 10, 220)
    for x in np.arange(.12, 1.6, .083):
        s.line(s.height, [(x, 7.06 - x * .08), (x, 7.52 - x * .08)], .012, 172)
    for x in (.45, .9, 1.35):
        s.seam([(x, 6.35), (x, 6.98)])
        s.rivets([(x - .012, 6.35), (x - .012, 6.98)])
    s.rivets([(.05, 6.62), (1.6, 6.72)])
    return s.finished()


def sheets(coat):
    accent, dark = COATS[coat]
    return {"side": side(accent, dark), "wing": wing("wing", accent, dark), "below": wing("below", accent, dark), "tail": tail(accent, dark)}


if __name__ == "__main__":
    import sys
    for name, layers in sheets("first").items():
        layers["colour"].save(f"{sys.argv[1]}/livery_{name}.png")
        layers["dirt"].save(f"{sys.argv[1]}/livery_{name}_dirt.png")
