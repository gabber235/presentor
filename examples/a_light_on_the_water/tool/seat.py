"""The pilot's seat by day: everything around the chart, built to be path traced.

The place of every part is the one the talk uses; x right, y forward, z up.
"""

import hashlib
import os
import pickle
import tempfile

import numpy as np
from PIL import Image, ImageDraw

import cockpit
import hands
import plane
from cockpit import POD, POD_OUT, POD_REACH, POD_UP
from plane import canopy_point
from solid import box, grid, loft, outward, smooth, tube, turned, unit
from trace import cloth, folded, leather, metal, nails, plain, printed, skin, solid, worn_paint

COURSE = np.radians(180 + np.degrees(np.arctan2(1903.8, 1414.6)))
SUN = unit([.60, -.30, .74])


def turn(v, axis, angle):
    c, s = np.cos(angle), np.sin(angle)
    return v * c + np.cross(axis, v) * s + axis * (axis @ v) * (1 - c)


def sun_inside(lean):
    """The sun as the pilot has it, with the plane leaning by [lean] of its slip."""
    heading, pitch, bank = COURSE - .03 * lean, .030 - .012 * lean, -.105 * lean
    side = np.array([np.cos(heading), -np.sin(heading), 0])
    ahead = turn(np.array([np.sin(heading), np.cos(heading), 0]), side, pitch)
    right = turn(side, ahead, bank)
    return np.array([SUN @ right, SUN @ ahead, SUN @ np.cross(right, ahead)])


class Parts:
    """Takes the parts the model tools make and gives them a look and a layer."""

    def __init__(self, layer):
        self.layer, self.count = layer, 0

    def put(self, shape, look, **more):
        points, faces = shape[:2]
        self.count += 1
        return solid(f"{self.layer}{self.count}", points, faces, look, self.layer, **more)

    def model(self, looks):
        """An adaptor for tools that number their colours by a place in a picture."""
        parts = self

        class Model:
            def add(self, points, faces, uv=(0, 0), material=0, normals=None, bake=True):
                parts.put((points, faces), looks(uv, material), uv=uv)

            def mirrored(self, points, faces, uv=(0, 0), material=0, normals=None):
                self.add(points, faces, uv, material)
                self.add(np.asarray(points) * (-1, 1, 1), np.asarray(faces)[:, ::-1], uv, material)

        return Model()


def many(shape, places, frames=None):
    """Copies of one small thing in one mesh."""
    points, faces = np.asarray(shape[0], float), np.asarray(shape[1], int)
    all_points, all_faces = [], []
    for i, place in enumerate(places):
        own = points if frames is None else points @ frames[i]
        all_points.append(own + place)
        all_faces.append(faces + i * len(points))
    return np.vstack(all_points), np.vstack(all_faces)


def frame_for(out, up=(0, 0, 1)):
    out = unit(out)
    side = unit(np.cross(up, out)) if abs(np.dot(unit(up), out)) < .98 else np.array([1.0, 0, 0])
    return np.stack([side, np.cross(out, side), out])


RIVET = turned([(-.001, .0034), (.0004, .0034), (.0012, .0026), (.0016, .0012), (.0017, 0)], (0, 0, 0), (0, 0, 1), 12)


def rivets(parts, look, places, out):
    places = np.asarray(places, float)
    out = np.broadcast_to(np.asarray(out, float), places.shape)
    parts.put(many(RIVET, places, [frame_for(o) for o in out]), look)


def screws(parts, looks, places, outs, size=.0055, seed=1):
    rng = np.random.default_rng(seed)
    head = turned([(-.002, size), (.0008, size), (.0018, size * .86), (.0022, size * .6), (.0023, 0)], (0, 0, 0), (0, 0, 1), 28)
    slot = box((-size * .86, -size * .13, 0), (size * .86, size * .13, .0004))
    frames = []
    for out in np.broadcast_to(np.asarray(outs, float), np.shape(places)):
        own = frame_for(out)
        a = rng.random() * np.pi
        spin = np.array([[np.cos(a), np.sin(a), 0], [-np.sin(a), np.cos(a), 0], [0, 0, 1]])
        frames.append(spin @ own)
    places = np.asarray(places, float)
    parts.put(many(head, places, frames), looks["screw"])
    parts.put(many(slot, [p + f[2] * .0021 for p, f in zip(places, frames)], frames), looks["dark"])


def strip(path, wide, thick, out, corner=.0016, around=5):
    """A bar along [path] whose flat side faces [out], with truly round corners."""
    path = np.asarray(path, float)
    along = unit(np.gradient(path, axis=0))
    out = np.broadcast_to(np.asarray(out, float), path.shape)
    ring = []
    for cx, cy, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for a in np.radians(np.linspace(start, start + 90, around)):
            ring.append((cx * (wide / 2 - corner) + corner * np.cos(a), cy * (thick / 2 - corner) + corner * np.sin(a)))
    rings = []
    for p, d, o in zip(path, along, out):
        o = unit(o - d * (o @ d))
        s = np.cross(d, o)
        rings.append([p + s * a + o * b for a, b in ring])
    return loft(rings)


def looks():
    return {
        "frame": worn_paint("frame", (104, 114, 112), wear=.55, rough=.40),
        "bare": metal("bare", (168, 168, 164), .30),
        "screw": metal("screw", (150, 150, 146), .28),
        "dark": plain("dark", (14, 14, 15), .7),
        "gasket": leather("gasket", (26, 27, 28), .62, 900),
        "leather": leather("leather", (34, 34, 35), .50, 620),
        "panel": worn_paint("panel", (46, 50, 52), (128, 128, 124), .50, .42, .8, .003),
        "black": worn_paint("black", (24, 25, 27), (120, 118, 112), .36, .55, .15, .0016),
        "knob": plain("knob", (20, 20, 22), .34, coat=.4),
        "red": plain("red", (150, 26, 20), .38, coat=.4),
        "white": plain("white", (226, 224, 214), .5),
        "glass": plain("glass", (10, 12, 14), .06, coat=1.0),
        "lining": worn_paint("lining", (92, 108, 78), (150, 150, 140), .46, .38, .35, .003),
        "tubes": worn_paint("tubes", (104, 118, 86), (150, 150, 140), .38, .50, .15, .004),
        "floor": worn_paint("floor", (46, 48, 48), (130, 130, 126), .55, .7, .4),
        "trousers": cloth("trousers", (104, 98, 76), 1500),
        "shirt": cloth("shirt", (196, 190, 170), 2000),
        "paper": plain("paper", (214, 224, 220), .9),
        "margin": plain("margin", (222, 218, 200), .9),
        "skin": skin("skin"),
        "nail": nails("nail"),
        "chart": folded("chart"),
        "pane": plain("pane", (0, 0, 0), .015),
        "wood": plain("wood", (206, 160, 104), .7),
        "lead": plain("lead", (52, 54, 60), .35, .4),
        "yellow": plain("yellow", (216, 154, 30), .30, coat=.7),
        "ferrule": metal("ferrule", (176, 172, 158), .28),
        "eraser": plain("eraser", (206, 120, 112), .8),
        "brass": metal("brass", (232, 184, 92), .20, dirt=.18),
    }


def nose(look, colours):
    """What the pilot sees of the outside: the cowling, the wing and its strut."""
    parts = Parts("nose")
    skin_ = printed("outside", colours, .38)
    model = parts.model(lambda uv, material: skin_)
    plane.fuselage(model, 2.56, 220, 160)
    plane.cowling(model)
    plane.wing(model, 41)


SILL = np.linspace(2.5, 4.4, 60)


def sill(side):
    return np.array([canopy_point(s, side) for s in SILL])


def room(look):
    parts = Parts("room")
    parts.put(box((-.5, -1.7, -.02), (.5, -.3, .03)), look["floor"], bevel=.002)
    parts.put(box((-.44, -.345, -.02), (.44, -.330, .62)), look["dark"])
    for side in (-1, 1):
        rail = sill((side + 1) / 2)
        out = np.stack([np.full(60, side * .5), np.zeros(60), np.full(60, .87)], 1)
        parts.put(strip(rail, .046, .026, out, .009, 7), look["frame"])
        screws(parts, look, rail[4:44:6] + unit(out[0]) * .0128, out[0], .0042, 3 + side)

        parts.put(box((min(side * .43, side * .53), -.365, -.02), (max(side * .43, side * .53), -.350, .53)), look["dark"])

        def wall(y, z):
            """The inside of the skin at a height: straight, then in to the rail."""
            low = .455 + .07 * np.clip((z - .03) / .5, 0, 1) ** .7
            top = np.interp(y, rail[::-1, 1], np.abs(rail[::-1, 0]))
            share = np.clip((z - .56) / .14, 0, 1)
            return side * (low + (top - low) * share**2)

        ys, zs = np.linspace(-.30, -1.7, 90), np.concatenate([np.linspace(.03, .56, 14), np.linspace(.58, .705, 12)])
        dent = np.random.default_rng(6 + side).normal(size=(6, 3)) * (1, 9, 9)
        rows = np.array([[(wall(y, z) + side * .0016 * sum(np.sin(y * a + z * b + k) for k, a, b in dent) / 2, y, z) for y in ys] for z in zs])
        faces = grid(len(zs), len(ys))
        points = rows.reshape(-1, 3)
        if smooth(points, faces)[90 * 8 + 45][0] * side > 0:
            faces = faces[:, ::-1]
        parts.put((points, faces), look["lining"])
        spots = []
        for y in np.arange(-.44, -1.6, -.245):
            path = np.array([(wall(y, z) - side * .006, y, z) for z in np.linspace(.03, .66, 24)])
            parts.put(strip(path, .030, .012, (-side, 0, 0), .003), look["lining"])
            for z in np.arange(.06, .64, .034):
                spots += [(wall(y + d, z) - side * .0004, y + d, z) for d in (-.021, .021)]
        path = np.array([(wall(y, .33) - side * .005, y, .33) for y in np.linspace(-.36, -1.6, 40)])
        parts.put(strip(path, .026, .010, (-side, 0, 0), .003), look["lining"])
        spots += [(wall(y, .33 + d) - side * .0004, y, .33 + d) for y in np.arange(-.38, -1.6, -.034) for d in (-.019, .019)]
        rivets(parts, look["lining"], spots, (-side, 0, .05))
        parts.put(tube([(side * .478, y, .600 + .03 * (y + 1)) for y in np.linspace(-.36, -1.6, 20)], .0125, 28), look["tubes"])
        parts.put(tube([(side * .474, y, .598 - .52 * (-.40 - y) / .62) for y in np.linspace(-.40, -1.02, 14)], .0100, 24), look["tubes"])
        for i, colour in enumerate(("dark", "white", "red")):
            sag = [(side * (.462 - .003 * i), y, .574 - .009 * i + .03 * (y + 1) - .004 * np.sin((y + .36) * 2 * np.pi / .245) ** 2) for y in np.linspace(-.36, -1.6, 90)]
            parts.put(tube(sag, .0024, 10), look[colour])
        for y in np.arange(-.44, -1.5, -.245):
            z = .590 + .03 * (y + 1)
            ring = [(side * .472 + .021 * np.cos(a), y, z - .006 + .024 * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 25)]
            parts.put(strip(ring, .010, .0014, [(np.cos(a), 0, np.sin(a)) for a in np.linspace(0, 2 * np.pi, 25)], .0005), look["bare"])
    throttle(parts, look)
    panel(parts, look)


def throttle(parts, look):
    parts.put(box((-.475, -.76, .44), (-.428, -.50, .50)), look["panel"], bevel=.005)
    for y, colour, reach in ((-.60, "knob", .017), (-.66, "red", .012)):
        parts.put(tube([(-.452, y, .49), (-.450, y + .010, .555), (-.442, y + .016, .592)], [.0052, .0044, .0042], 16), look["bare"])
        ball = [(-reach * np.cos(a), reach * np.sin(a)) for a in np.linspace(0, np.pi, 17)]
        parts.put(turned(ball, (-.440, y + .018, .604), (0, 0, 1), 32), look[colour])


FACES = [(-.27, .565, 1), (-.165, .565, 2), (-.06, .565, 3), (-.27, .455, 3), (-.165, .455, 0), (-.06, .455, 1), (.30, .575, 2), (.30, .50, 0)]


def gauge_picture(kind, name, side=768):
    import bpy
    image = Image.new("RGB", (side, side), (16, 17, 19))
    cockpit.gauge(ImageDraw.Draw(image), 0, 0, side, kind)
    if kind == "finder":
        image = image.convert("RGB")
    pixels = np.asarray(image.convert("RGBA"), "f4")[::-1] / 255
    out = bpy.data.images.new(name, side, side)
    out.pixels.foreach_set(pixels.ravel())
    out.pack()
    return out


def face(parts, look, centre, out, up, reach, picture, layer_rings=3, around=64):
    holder = []

    class Catch:
        def add(self, points, faces, uv, material):
            holder.append((points, faces, uv))

    cockpit.disc(Catch(), centre, out, up, reach, (0, 0, 1), 0, layer_rings, around)
    points, faces, uv = holder[0]
    parts.put((points, faces), picture, uv=uv, sharp=True)


def dial_look(kind, name):
    from trace import Shade
    s = Shade(name)
    s.surface(Base_Color=s.picture(gauge_picture(kind, name)), Roughness=.6, Coat_Weight=0.0 if kind == "finder" else .8, Coat_Roughness=.03)
    return s.material


def panel(parts, look):
    y = -.405

    def bow(x):
        return y + .05 * (x / .5) ** 2

    edge = []
    for x, z, r, start in ((.47, .285, .025, 270), (.50, .68, .001, 0), (-.50, .68, .001, 90), (-.47, .285, .025, 180)):
        edge += [(x - (r if x > 0 else -r) * 0 + r * np.cos(a), z + r * np.sin(a)) for a in np.radians(np.linspace(start, start + 90, 6))]
    xs, zs = np.linspace(-.5, .5, 60), np.linspace(.26, .68, 30)
    points = [(x * (1 - .06 * max((.40 - z) / .14, 0)), bow(x) + d, z) for d in (0, .004) for z in zs for x in xs]
    faces = grid(30, 60)
    near = faces if smooth(np.array(points[:1800]), faces)[900][1] < 0 else faces[:, ::-1]
    parts.put((np.array(points[:1800]), near), look["panel"])
    parts.put(strip([(x * .94, bow(x), .26) for x in np.linspace(-.5, .5, 50)], .008, .006, (0, -1, 0), .0025), look["panel"])
    dials = [dial_look(k, f"dial{k}") for k in range(4)]
    out = np.array([0, -1.0, .06])
    for x, z, kind in FACES:
        reach = .043 if x < .2 else .029
        centre = np.array([x, bow(x) - .004, z])
        profile = [(-.02, reach * 1.20), (.004, reach * 1.20), (.0062, reach * 1.17), (.0070, reach * 1.12), (.0066, reach * 1.05), (.0040, reach * 1.005), (.0004, reach * .985), (-.001, reach * .985)]
        parts.put(turned(profile, centre, out, 72), look["black"])
        face(parts, look, centre, out, (0, .06, 1), reach, dials[kind])
        if reach > .04:
            around = np.radians([45, 135, 225, 315])
            flange = [centre + np.array([np.cos(a), 0, np.sin(a)]) * reach * 1.36 for a in around]
            screws(parts, look, np.array(flange), out, .0034, int(abs(x) * 1000 + z * 10))
    for i, z in enumerate((.575, .515, .455)):
        parts.put(box((.07, y - .012, z - .0275), (.235, y + .01, z + .0275)), look["black"], bevel=.0022)
        parts.put(box((.112, y - .0138, z - .009), (.192, y - .0118, z + .013)), look["glass"], bevel=.0010)
        parts.put(box((.1095, y - .0128, z - .0115), (.1945, y - .0110, z + .0155)), look["dark"], bevel=.0008)
        for k in range(5):
            parts.put(box((.116 + k * .0155, y - .0165, z - .0205), (.1275 + k * .0155, y - .011, z - .0140)), look["knob"], bevel=.0010)
        for x in (.092, .213):
            ridge = [(0, .0128), (.002, .0128), (.0022, .0112), (.0125, .0104), (.0145, .0092), (.0148, 0)]
            knob = turned(ridge, (0, 0, 0), (0, 0, 1), 48)
            grip = 1 + .035 * np.sign(np.sin(np.arange(len(knob[0])) * 2 * np.pi / 48 * 12)) * (knob[0][:, 2] > .0021) * (knob[0][:, 2] < .0140)
            shaped = knob[0] * np.stack([grip, grip, np.ones_like(grip)], 1)
            parts.put(many((shaped, knob[1]), [(x, y - .012, z)], [frame_for((0, -1, 0))]), look["knob"])
            parts.put(box((x - .0008, y - .0270, z + .002), (x + .0008, y - .0266, z + .0095)), look["white"])
        screws(parts, look, np.array([(.0765, y - .012, z + .021), (.2285, y - .012, z + .021)]), (0, -1, 0), .0022, i)
    parts.put(strip([(x, bow(x) - .0015, .365) for x in np.linspace(-.335, .335, 40)], .034, .003, (0, -1, 0), .001), look["black"])
    for i, x in enumerate(np.linspace(-.30, .30, 13)):
        front = bow(x) - .003
        parts.put(turned([(0, .0066), (.0022, .0066), (.0024, .0052), (.0050, .0050), (.0052, .0030)], (x, front, .365), (0, -1, 0), 6), look["bare"], sharp=True)
        lean = .008 if i % 4 else -.008
        parts.put(tube([(x, front - .002, .365), (x, front - .013, .365 + lean), (x, front - .018, .365 + lean * 1.3), (x, front - .0196, .365 + lean * 1.42)], [.0016, .0026, .0029, .0012], 18), look["red" if i == 11 else "bare"])
    for x, colour in ((-.02, "knob"), (.03, "red"), (.08, "white")):
        front = bow(x)
        parts.put(turned([(0, .012), (.004, .012), (.006, .009), (.010, .0085)], (x, front, .310), (0, -1, 0), 32), look["bare"])
        parts.put(tube([(x, front, .310), (x, front - .05, .310)], .0036, 16), look["bare"])
        parts.put(turned([(.046, .0), (.046, .010), (.050, .0155), (.060, .0160), (.066, .0130), (.068, 0)], (x, front, .310), (0, -1, 0), 36), look[colour])
    for x in (-.42, .42):
        for z in (.30, .48, .63):
            screws(parts, look, np.array([(x, bow(x) - .0002, z)]), (0, -1, 0), .0048, int(z * 100))
    for x in (-.30, -.10):
        parts.put(tube([(x - .045, -.33, .16), (x + .045, -.33, .16)], .010, 20), look["bare"])
        parts.put(tube([(x, -.30, .02), (x, -.33, .16)], .008, 16), look["frame"])


def coaming(look):
    parts = Parts("coaming")
    rng = np.random.default_rng(3)
    across = np.linspace(-1, 1, 181)
    profile = np.array([(-.335, .7215), (-.365, .7225), (-.40, .7205), (-.45, .714), (-.50, .708), (-.522, .702), (-.534, .690), (-.536, .676), (-.528, .664), (-.514, .658), (-.50, .660), (-.46, .664)])
    way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(profile, axis=0), axis=1))])
    fine = np.linspace(0, way[-1], 60)
    from scipy.interpolate import PchipInterpolator
    y, z = PchipInterpolator(way, profile[:, 0])(fine), PchipInterpolator(way, profile[:, 1])(fine)
    rows = []
    waves = rng.normal(size=(9, 4))
    x, up = plane.ring(*(plane.curve(2.56, table) for table in (plane.HALF, plane.TOP, plane.BOTTOM, plane.ROUND_TOP, plane.ROUND_BOTTOM)), 400)
    above = np.argsort(np.where(up > .06, x, np.inf))[: int((up > .06).sum())]
    hull = x[above], up[above]
    for i, (a, b) in enumerate(zip(y, z)):
        half = np.interp(-a, [.335, .37, .45, .54], [.36, .37, .44, .53])
        skin_ = plane.curve(2.56, plane.TOP) - np.interp(across * half, *hull)
        near = np.interp(-a, [.37, .45], [1, 0])
        droop = near * skin_ + (1 - near) * .10 * np.abs(across) ** 3.2
        soft = (1 - near) * sum(np.sin(across * (6 + 5 * w[0]) + fine[i] * 30 * w[1] + w[2] * 3) for w in waves) * .00055
        roll = np.exp(-((fine[i] - .209) / .03) ** 2)
        rows.append(np.stack([across * half, a + .05 * across**2 * (1 - near) - soft * roll * 2, b - droop + soft], 1))
    points = np.array(rows).reshape(-1, 3)
    faces = grid(60, 181)
    if smooth(points, faces)[181 * 10 + 90][2] < 0:
        faces = faces[:, ::-1]
    parts.put((points, faces), look["leather"])
    seam = np.array(rows)[int(np.argmin(np.abs(fine - .172)))]
    parts.put(tube(seam + (0, 0, .0004), .0016, 10), look["leather"])


def posts(look):
    parts = Parts("posts")
    centre = np.array([0, -1.0, .9])
    hoop = np.array([canopy_point(3.80, t) for t in np.linspace(0, 1, 60)])
    parts.put(strip(hoop, .075, .035, unit(hoop - (0, hoop[:, 1].mean(), .8)), .006), look["frame"])
    for t in (.255, .745):
        path = np.array([canopy_point(s, t) for s in np.linspace(2.50, 3.14, 70)])
        inward = unit(centre - path)
        parts.put(strip(path, .046, .022, -inward, .004), look["frame"])
        parts.put(strip(path + inward * .012, .058, .006, inward, .0026), look["gasket"])
        parts.put(strip(path + inward * .0185, .036, .0050, inward, .0018), look["frame"])
        at = np.arange(5, 68, 8)
        screws(parts, look, path[at] + inward[at] * .0212, inward[at], .0050, int(t * 100))
    arch = np.array([canopy_point(3.10, t) for t in np.linspace(0, 1, 120)])
    inward = unit(centre - arch)
    parts.put(strip(arch, .052, .024, -inward, .005), look["frame"])
    parts.put(strip(arch + inward * .014, .038, .006, inward, .002), look["frame"])
    at = np.arange(6, 116, 9)
    screws(parts, look, arch[at] + inward[at] * .0172, inward[at], .0046, 9)
    roof = np.array([[canopy_point(s, t) for t in np.linspace(.40, .60, 10)] for s in np.linspace(3.10, 3.80, 10)]).reshape(-1, 3)
    parts.put((roof, grid(10, 10)), look["frame"])


def pod(look):
    """The direction finder on its own little mount."""
    parts = Parts("pod")
    c = POD
    foot = c - POD_OUT * .03
    bend = np.array([foot, foot + [0, .006, -.014], foot + [0, .012, -.03], [c[0], -.445, .72], [c[0], -.445, .705]])
    parts.put(tube(bend, [.016, .0145, .0135, .0145, .017], 40), look["black"])
    parts.put(turned([(-.004, .027), (.003, .027), (.005, .0255), (.006, .022), (.008, .017)], (c[0], -.445, .706), (0, 0, 1), 56), look["black"])
    screws(parts, look, np.array([(c[0] + .021 * np.cos(a), -.445 + .021 * np.sin(a), .7115) for a in (.6, 2.2, 3.8, 5.4)]), (0, 0, 1), .0026)
    profile = [(-.055, 0), (-.055, .030), (-.0535, .035), (-.050, .040), (-.036, .050), (-.020, .0565), (-.012, .0585), (.002, .0600), (.0068, .0602), (.0092, .0596), (.0104, .0584), (.0107, .0570), (.0104, .0548), (.0094, .0532), (.007, .0520), (.001, .0508), (-.003, .0504), (-.0032, .0500)]
    parts.put(turned(profile, c, POD_OUT, 180), look["black"])
    face(parts, look, c - POD_OUT * .0022, POD_OUT, POD_UP, POD_REACH, dial_look("finder", "finder"), 4, 120)
    right = np.cross(POD_UP, POD_OUT)
    around = np.radians([45, 135, 225, 315])
    screws(parts, look, np.array([c + (right * np.cos(a) + POD_UP * np.sin(a)) * .0562 + POD_OUT * .0103 for a in around]), POD_OUT, .0027, 5)


def needle(look):
    """The brass pointer, straight ahead over the dial."""
    parts = Parts("needle")
    frame = np.stack([np.cross(POD_UP, POD_OUT), POD_UP, POD_OUT])
    right = [(0, .0445), (.0052, .0315), (.0021, .0320), (.0016, .010), (.0062, .004), (.0066, 0), (.0062, -.004), (.0017, -.010), (.0021, -.026), (.0042, -.030), (.0042, -.0385), (0, -.0360)]
    edge = np.array(right + [(-x, y) for x, y in right[::-1][1:-1]])
    n = len(edge)
    rows = [np.column_stack([edge * k, np.full(n, z)]) for k, z in ((1, 0), (1, .0008))] + [np.column_stack([np.zeros(n), edge[:, 1] * .985, np.full(n, .0036)])]
    points, faces = np.vstack(rows), outward(np.vstack(rows) - (0, 0, .001), grid(3, n, wrap=True))
    parts.put((points @ frame + POD + POD_OUT * .0022, faces), look["brass"], bevel=.00035)
    hub = turned([(-.004, .0050), (.0008, .0072), (.0018, .0073), (.0028, .0070), (.0036, .0060), (.0040, .0046), (.0039, .0034), (.0033, .0027), (.0032, 0)], (0, 0, 0), (0, 0, 1), 90)
    parts.put((hub[0] @ frame + POD + POD_OUT * .0022, hub[1]), look["brass"])


def pane(look):
    """The glass over the dial, of which only the shine is used."""
    parts = Parts("pane")
    rows, around = 24, 120
    points = []
    right = np.cross(POD_UP, POD_OUT)
    for r in np.linspace(0, 1, rows):
        for a in np.linspace(0, 2 * np.pi, around, endpoint=False):
            points.append(POD + (right * np.cos(a) + POD_UP * np.sin(a)) * r * .0520 + POD_OUT * (.0068 + .0022 * (1 - r * r)))
    faces = grid(rows, around, wrap=True)
    points = np.array(points)
    if smooth(points, faces)[around] @ POD_OUT < 0:
        faces = faces[:, ::-1]
    parts.put((points, faces), look["pane"])


def leg(parts, shins, look, side, seed):
    rng = np.random.default_rng(seed)
    bones = np.array([(.105, -1.36, .300), (.118, -1.10, .368), (.146, -.86, .438), (.165, -.70, .487), (.170, -.60, .478), (.168, -.535, .415), (.160, -.47, .28), (.150, -.40, .10)])
    rows, around = 260, 170
    t = np.linspace(0, len(bones) - 1, rows)
    path = np.stack([np.interp(t, range(len(bones)), bones[:, i]) for i in range(3)], 1)
    from scipy.ndimage import gaussian_filter, gaussian_filter1d
    path = gaussian_filter1d(path, 11, axis=0, mode="nearest")
    radius = gaussian_filter1d(np.interp(t, range(len(bones)), [.094, .092, .084, .076, .071, .067, .064, .062]), 8, mode="nearest")
    along = unit(np.gradient(path, axis=0))
    angle = np.linspace(0, 2 * np.pi, around, endpoint=False)
    k, a = np.meshgrid(t, angle, indexing="ij")
    fold = np.zeros_like(k)
    for _ in range(30):
        centre, spot = rng.uniform(.2, 6.2), rng.uniform(0, 2 * np.pi)
        near = np.exp(-((centre - 4.8) / .9) ** 2) + np.exp(-((centre - .8) / 1.0) ** 2)
        lean, wide, reach = rng.normal() * .5, rng.uniform(.05, .12), rng.uniform(.6, 1.4)
        off = (a - spot + np.pi) % (2 * np.pi) - np.pi
        line = (k - centre - lean * off - .12 * np.sin(off * 2)) / wide
        fold += (.030 + .085 * near) * np.exp(-np.abs(line) ** 1.35) * np.exp(-(off / reach) ** 2)
    fold += gaussian_filter(rng.normal(size=k.shape), (9, 10), mode=("nearest", "wrap")) * 1.1
    fold += .045 * np.exp(-((k - 4.6) / .8) ** 2) * np.cos(a - np.pi / 2) ** 2
    right = np.array([1.0, 0, 0])
    rings = []
    for i, (p, d, r) in enumerate(zip(path, along, radius)):
        up = unit(np.cross(right, d))
        up = up if up[2] > 0 or up[1] > 0 else -up
        rings.append((p + np.outer(np.cos(angle) * r * (1.02 + fold[i]), right) + np.outer(np.sin(angle) * r * (.96 + fold[i]), up)) * (side, 1, 1))
    points, faces = np.array(rings).reshape(-1, 3), grid(rows, around, wrap=True)
    middle = np.repeat(path * (side, 1, 1), around, axis=0)
    turned_in = (smooth(points, faces) * (points - middle)).sum() < 0
    if turned_in:
        faces = faces[:, ::-1]
    cut = round(5.0 / (len(bones) - 1) * rows)
    thigh = faces[faces.min(axis=1) < cut * around]
    used, thigh = np.unique(thigh, return_inverse=True)
    parts.put((points[used], thigh.reshape(-1, 3)), look["trousers"])
    whole, middle, way = np.array(rings), path[cut] * (side, 1, 1), along[cut] * (side, 1, 1)
    dome = [middle - way * .062 * np.cos(k) + (whole[cut] - middle) * np.sin(k) for k in np.linspace(.02, np.pi / 2, 30)[:-1]]
    shin = np.concatenate([dome, whole[cut:]])
    around_shin = grid(len(shin), around, wrap=True)
    shins.put((shin.reshape(-1, 3), around_shin[:, ::-1] if turned_in else around_shin), look["trousers"])


WIDE, LONG, SLOPE = .30, .44, .2167
MIDDLE = np.array([.180, -.74, .575])
FOLD = LONG / 6


def over(way, start, radius, angle):
    past = np.maximum(way - start, 0)
    arc = radius * angle
    bend = np.minimum(past, arc) / radius
    rest = np.maximum(past - arc, 0)
    return np.minimum(way, start) + radius * np.sin(bend) + rest * np.cos(angle), radius * (1 - np.cos(bend)) + rest * np.sin(angle)


def sheet(x, y, bent=1.0):
    """Where a place on the flat chart lies in the plane. The talk has the same
    formula: thin paper, folded small before, lying loosely over a leg."""
    ridge = -.012
    side = np.sign(x - ridge)
    out, sag = over(np.abs(x - ridge), .018, .150, .66 * bent)
    ahead, fall = over(y, FOLD - .006, .012, .36 * bent)
    back, dip = over(-y, FOLD - .006, .014, .02 * bent)

    def crease(way, wide):
        return np.exp(-np.abs(way) / wide)

    folds = .0052 * crease(x, .028) - .0052 * crease(y - FOLD, .020) + .0054 * crease(y + FOLD, .022)
    panels = .0020 * np.cos(np.pi * x / .15) * np.cos(np.pi * y / FOLD)
    buckle = .0070 * np.exp(-((y - .035 + .55 * (x - ridge)) / .030) ** 2) * np.exp(-((x - ridge) / .11) ** 2)
    curl = .016 * np.clip((x - .06) / .09, 0, 1) ** 2 * np.clip((y - .10) / .12, 0, 1) ** 2
    curl += .007 * np.clip((-x - .08) / .07, 0, 1) ** 2 * np.clip((-y - .10) / .12, 0, 1) ** 2
    own = np.stack([ridge + side * out, np.where(y > 0, ahead, -back), -sag - fall - dip + bent * (folds + panels + buckle + curl)], -1)
    forward, up = np.array([0, np.cos(SLOPE), np.sin(SLOPE)]), np.array([0, -np.sin(SLOPE), np.cos(SLOPE)])
    return MIDDLE + own[..., :1] * (1, 0, 0) + own[..., 1:2] * forward + own[..., 2:] * up


def chart(look):
    columns, rows = 193, 289
    y, x = np.meshgrid(np.linspace(-LONG / 2, LONG / 2, rows), np.linspace(-WIDE / 2, WIDE / 2, columns), indexing="ij")
    uv = np.stack([x / WIDE + .5, .5 - y / LONG], -1).reshape(-1, 2)
    faces = grid(rows, columns)
    paper = Parts("paper")
    top = paper.put((sheet(x, y).reshape(-1, 3), faces), look["chart"], uv=uv)
    under = Parts("legs")
    normal = np.array([0, -np.sin(SLOPE), np.cos(SLOPE)])
    for i, (dx, dy, drop) in enumerate(((.0022, -.0030, .0016), (-.0026, .0024, .0030), (.0010, .0042, .0043))):
        ply = sheet(x * (1 - .004 * i) + dx, y * (1 - .003 * i) + dy)
        under.put(((ply - normal * drop).reshape(-1, 3), faces), look["margin"])
    return top


def legs(look):
    """The knee hides its own shin, so that is a layer of its own."""
    parts, shins = Parts("legs"), Parts("shins")
    leg(parts, shins, look, 1, 4)
    leg(parts, shins, look, -1, 11)


def body():
    """The pilot, only there for the shadow."""
    parts = Parts("nobody")
    dark = plain("body", (90, 80, 66), .9)
    parts.put(turned([(-.125, 0), (-.115, .05), (-.07, .083), (0, .098), (.06, .09), (.1, .06), (.118, 0)], (.03, -1.30, 1.02), (0, .1, 1), 32), dark)
    parts.put(turned([(-.42, .16), (-.2, .19), (-.02, .20), (.05, .12), (.08, 0)], (.02, -1.34, .80), (0, 0, 1), 32), dark)


TIP = .060
STICK = np.array([-.005, -.675, .475])


def hand_frames():
    """Where the two hands rest while their plates are taken."""
    line = -.03
    forward, up = np.array([0, np.cos(SLOPE), np.sin(SLOPE)]), np.array([0, -np.sin(SLOPE), np.cos(SLOPE)])
    tip = sheet(np.array(line), np.array(TIP))
    return (tip, np.stack([(1, 0, 0), forward, up])), (STICK, np.eye(3))


def kept(build):
    """What [build] makes, from disk as long as the tool that makes it is the same."""
    with open(hands.__file__, "rb") as file:
        mark = hashlib.sha1(file.read()).hexdigest()[:12]
    path = os.path.join(tempfile.gettempdir(), f"{build.__name__}-{mark}.pickle")
    if not os.path.exists(path):
        with open(path, "wb") as file:
            pickle.dump(build(), file)
    with open(path, "rb") as file:
        return pickle.load(file)


def both_hands(look):
    writing, stick = hand_frames()
    for layer, build, (place, frame) in (("writing", hands.writing_hand, writing), ("stick", hands.stick_hand, stick)):
        parts = Parts(layer)
        for points, faces, name, tone in kept(build):
            parts.put((np.asarray(points) @ frame + place, faces), look[name], tone=tone, sharp=name == "yellow")
