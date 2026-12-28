"""The left wing close up, as the lens passes over it into the morning.

The seams lie where the picture of the whole plane has them, so the one goes
over into the other.
"""

import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import plane
from seat import Parts
from solid import unit
from trace import Shade, metal, plain, srgb

SUN = unit([-.665, .088, .741])
WEST, EAST, NORTH, SOUTH = -4.6, -.4, .9, -1.3
DOTS = 1400


def place(x, chord):
    """Where a spot on the wing, [chord] behind its front, is in the pictures."""
    return (-x - WEST) * DOTS, (NORTH - .7 + chord) * DOTS


def drawings():
    """The height of the metal, how dirty it is and where the grip strip lies."""
    size = (round((EAST - WEST) * DOTS), round((NORTH - SOUTH) * DOTS))
    height, dirt, grip = (Image.new("L", size, value) for value in (128, 0, 0))
    h, d, g = ImageDraw.Draw(height), ImageDraw.Draw(dirt), ImageDraw.Draw(grip)
    rng = np.random.default_rng(4)

    def line(draw, points, wide, value):
        draw.line([place(*p) for p in points], fill=value, width=round(wide * DOTS), joint="curve")

    def rivets(a, b, gap=.032):
        a, b = np.array(a, float), np.array(b, float)
        for k in range(int(np.linalg.norm(b - a) / gap) + 1):
            x, y = place(*(a + (b - a) * k * gap / np.linalg.norm(b - a)))
            for r, value in ((3.6, 168), (2.7, 200), (1.6, 222)):
                h.ellipse([x - r, y - r, x + r, y + r], fill=value)
            d.ellipse([x - 5, y - 5, x + 5, y + 5], fill=int(rng.integers(50, 120)))
            reach = rng.exponential(26)
            d.line([(x, y + 3), (x + rng.normal() * 2, y + 3 + reach)], fill=int(rng.integers(20, 70)), width=3)

    for x in (.66, 1.33, 2.0, 2.66, 3.33, 4.0, 4.65):
        back = max(x - 3.33, 0) / 2.6
        ends = (x, .05 + .12 * back), (x, 1.32 - .24 * back)
        line(h, ends, .026, 138)
        line(h, [(x + .013, p[1]) for p in ends], .0022, 70)
        line(d, [(x + .013, p[1]) for p in ends], .0050, 150)
        for shift in (-.006, .006):
            rivets((x + shift, ends[0][1]), (x + shift, ends[1][1]))
    for a, b in (((.4, .22), (3.33, .22)), ((3.33, .22), (5.0, .29)), ((.4, .75), (3.33, .75)), ((3.33, .75), (5.0, .735))):
        rivets(a, b)
    for a, b in (((.4, .235), (3.33, .235)), ((3.33, .235), (5.0, .305))):
        line(h, (a, b), .0022, 74)
        line(d, (a, b), .0050, 150)
    for a, b in (((.4, 1.34), (3.33, 1.34)), ((3.33, 1.34), (5.0, 1.15))):
        line(h, (a, b), .013, 10)
        line(d, (a, b), .022, 170)
        line(d, (a, b), .010, 255)
    line(h, ((3.33, 1.34), (3.33, 1.7)), .008, 10)
    line(d, ((3.33, 1.34), (3.33, 1.7)), .008, 255)
    ridges = np.arange(.50, 5.0, .083)
    for x in ridges:
        top = 1.375 if x < 3.33 else 1.375 - .285 * (x - 3.33) / 2.57
        line(h, ((x, top), (x, 1.66 - max(x - 3.33, 0) * .135)), .013, 176)
        line(d, ((x + .011, top), (x + .011, 1.66 - max(x - 3.33, 0) * .135)), .008, 46)
    g.rounded_rectangle([*place(1.24, .16), *place(.6, 1.30)], 30, fill=255)
    corner = place(1.62, .47)
    h.ellipse([corner[0] - 62, corner[1] - 62, corner[0] + 62, corner[1] + 62], outline=60, width=4)
    d.ellipse([corner[0] - 62, corner[1] - 62, corner[0] + 62, corner[1] + 62], outline=190, width=6)
    height = height.filter(ImageFilter.GaussianBlur(1.1))
    dirt = Image.blend(dirt.filter(ImageFilter.GaussianBlur(1.6)), dirt.filter(ImageFilter.GaussianBlur(16)), .45)
    return [loaded(name, image) for name, image in (("height", height), ("dirt", dirt), ("grip", grip.filter(ImageFilter.GaussianBlur(1.2))))]


def loaded(name, image):
    pixels = np.repeat(np.asarray(image, "f4")[::-1, :, None] / 255, 4, 2)
    pixels[..., 3] = 1
    out = bpy.data.images.new(name, image.width, image.height, float_buffer=True, is_data=True)
    out.pixels.foreach_set(pixels.ravel())
    out.pack()
    return out


def skin():
    """Old paint on thin sheet metal, a little hollow between the ribs."""
    s = Shade("wing")
    height, dirt, grip = (s.picture(image, linear=True) for image in drawings())
    streaks = s.noise(7, 6, .6, (5, .35, 1))
    broad = s.noise(1.7, 4, .55)
    fine = s.noise(260, 3, .6)
    faded = s.mixed(s.ramp(broad, .3, .72), srgb(192, 181, 155)[:3], srgb(222, 212, 188)[:3])
    grime = s.maths("ADD", s.maths("MULTIPLY", dirt, 1.0), s.maths("MULTIPLY", s.ramp(streaks, .48, .80), .24))
    paint = s.mixed(grime, faded, srgb(92, 82, 66)[:3])
    sand = s.mixed(s.ramp(fine, .3, .7), srgb(30, 30, 31)[:3], srgb(62, 62, 60)[:3])
    dents = s.bumps(s.noise(3.1, 2, .4), .8, .012)
    pressed = s.bumps(height, 1.0, .0034, dents)
    rough = s.bumps(s.maths("MULTIPLY", s.noise(900, 2), grip), .8, .0012, pressed)
    s.surface(
        s.bumps(fine, .05, .0003, rough),
        Base_Color=s.mixed(grip, paint, sand),
        Roughness=s.maths("ADD", s.maths("MULTIPLY", s.ramp(broad, .3, .7), .10), s.maths("ADD", .30, s.maths("MULTIPLY", grip, .5))),
        Coat_Weight=.25, Coat_Roughness=.12,
    )
    return s.material


def build(look):
    parts = {name: Parts(name) for name in ("boom", "wing", "jury", "strut", "nobody")}
    top = skin()
    cream, accent = plain("cream", (208, 198, 176), .34, coat=.4), plain("accent", (203, 74, 38), .30, coat=.6)
    looks = {plane.CREAM: ("strut", cream), plane.ACCENT: ("strut", accent), plane.BARE: ("boom", metal("boom", (150, 152, 152), .34)), plane.DARK: ("boom", look["knob"])}
    swatches = {tuple(np.round(plane.swatch(i), 5)): i for i in range(8)}

    class Model:
        def add(self, points, faces, uv=(0, 0), material=0, normals=None, bake=True):
            points = np.asarray(points, float)
            if points[:, 0].mean() > 0 and np.abs(points[:, 0]).max() > .7:
                return
            if np.ndim(uv) == 1:
                layer, coat = looks[swatches[tuple(np.round(uv, 5))]]
                if layer == "strut" and np.ptp(points[:, 0]) < .1:
                    layer = "jury"
                part = parts[layer].put((points, faces), coat)
                part["foot"] = coat is accent
                return
            flat = np.stack([(points[:, 0] - WEST) / (EAST - WEST), (NORTH - points[:, 1]) / (NORTH - SOUTH)], 1)
            parts["wing"].put((points, faces), top, uv=flat)

        def mirrored(self, points, faces, uv=(0, 0), material=0, normals=None):
            self.add(np.asarray(points) * (-1, 1, 1), np.asarray(faces)[:, ::-1], uv, material)

    plane.wing(Model(), 61)
    hull = parts["nobody"].model(lambda uv, material: cream)
    plane.fuselage(hull)
    plane.canopy(hull)
