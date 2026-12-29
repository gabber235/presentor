"""The cabin at night, for every place the head of the pilot goes: a light shape
with a picture on it. That picture is traced from along the way of the head, on
the full cabin of the day with every screw and switch, lit by the dials.

cabin.py <out> look <x> <y> <z> <bearing> <tilt> <field> <samples>
cabin.py <out> shape                writes cabin.mesh and its folds
cabin.py <out> take <samples> <frame,frame,...>    traces what is seen there
cabin.py <out> lay <size>           writes cabin.webp from all that was taken

The way the head goes is read from <out>/pose.csv, one line for every frame:
the place of the eye, the way ahead, the way to the right and the focal length.
"""

import glob
import pickle
import sys
import time

import bpy
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree
from trimesh import Trimesh
from trimesh.ray.ray_pyembree import RayMeshIntersector

import airframe
import cockpit
import hull
import seat
import solid as solids
from plane import canopy_point
from seat import FACES, POD, POD_OUT, POD_REACH, POD_UP, strip
from solid import box, grid, outward, tube, turned, unit
from trace import Frame, Shade, aim, display, glow, photograph, sky, stage, sunlight

AIR = (.020, .031, .066), (.030, .042, .082), (.0030, .0044, .0085)
MOONLESS = (.26, .44, 1), .060, 12
LAMPS = (1, .64, .36)
BENT = "finder", POD - POD_OUT * .0022, POD_OUT, POD_UP, POD_REACH
IDLE = np.radians(128)
TAKEN = "taken"
FINEST = 2000
DIALS, READ, POSTS, OUTSIDE = 3.4, 6.0, 1.9, .2
DIMMER = .5


def dash_at(x):
    return -.405 + .05 * (x / .5) ** 2


def lit(kind, name):
    """The face of a dial with a small lamp behind its marks."""
    s = Shade(name)
    marks = s.picture(seat.gauge_picture({4: 6, 5: 7}.get(kind, kind), name))
    warm = s.feed(s.node("ShaderNodeVectorMath", operation="MULTIPLY"), i0=marks, i1=(1, .70, .42)).outputs[0]
    dim = {"finder": .07, 0: .24}.get(kind, .62)
    s.surface(Base_Color=marks, Roughness=.6, Emission_Color=warm, Emission_Strength=dim)
    return s.material


def light_up():
    sky(*AIR)
    aim(sunlight(*MOONLESS), airframe.SUNS["night"])
    glow((0, -.500, .650), (0, -.395, .48), LAMPS, .050, .72, .02)
    out = np.array([0, -1.0, .06])
    for i, (x, z, _) in enumerate(FACES):
        reach = .043 if x < .2 else .029
        at = np.array([x, dash_at(x) - .004, z]) + out * .016 + np.array([0, 0, reach * 1.30])
        lamp = bpy.data.lights.new(f"lamp{i}", "POINT")
        lamp.color, lamp.energy, lamp.shadow_soft_size = LAMPS, .026 * (reach / .043), .003
        thing = bpy.data.objects.new(f"lamp{i}", lamp)
        thing.location = at
        thing.visible_camera = False
        bpy.context.scene.collection.objects.link(thing)


def coats(look):
    """The coats of the plane, with bare dark metal behind the paint of the skin."""
    made = airframe.coats("first") | {"brass": airframe.plain("needle", (206, 176, 118), .35)}
    for name, material in made.items():
        if not name.startswith("skin_"):
            continue
        tree = material.node_tree
        out = next(node for node in tree.nodes if node.type == "OUTPUT_MATERIAL")
        front = out.inputs[0].links[0].from_socket
        back, mix = tree.nodes.new("ShaderNodeBsdfDiffuse"), tree.nodes.new("ShaderNodeMixShader")
        back.inputs[0].default_value = (.012, .013, .013, 1)
        tree.links.new(tree.nodes.new("ShaderNodeNewGeometry").outputs["Backfacing"], mix.inputs[0])
        tree.links.new(front, mix.inputs[1])
        tree.links.new(back.outputs[0], mix.inputs[2])
        tree.links.new(mix.outputs[0], out.inputs[0])
    return made


def full(look):
    """The cabin of the day with everything in it."""
    seat.dial_look = lit
    seat.room(look)
    seat.posts(look)
    seat.coaming(look)
    seat.pod(look)


def outside():
    kit = hull.Kit()
    hull.body(kit), hull.wings(kit)
    kit.put(strip([canopy_point(2.56, t) + (0, 0, -.004) for t in np.linspace(.03, .97, 25)], .045, .016, (0, 0, 1), .004, 2), "dark")
    frame = np.stack([np.cross(POD_UP, POD_OUT), POD_UP, POD_OUT])
    c, s = np.cos(IDLE), np.sin(IDLE)
    edge = np.array([(0, .0445), (.0052, .0315), (.0021, .0320), (.0062, .004), (.0062, -.004), (.0021, -.026), (.0042, -.0385), (0, -.0360), (-.0042, -.0385), (-.0021, -.026), (-.0062, -.004), (-.0062, .004), (-.0021, .0320), (-.0052, .0315)]) @ np.array([(c, -s), (s, c)])
    points = np.array([np.column_stack([edge, np.full(len(edge), z)]) for z in (.001, .0035)]).reshape(-1, 3)
    points = np.vstack([points, (0, 0, .0042)])
    n = len(edge)
    faces = np.concatenate([grid(2, n, wrap=True), [(n + i, n + (i + 1) % n, 2 * n) for i in range(n)]])
    kit.put((points @ frame + POD + POD_OUT * .0022, outward(points, faces)), "brass", DIALS)
    return kit.parts


def inside():
    """What takes its paint from the full cabin."""
    kit = hull.Kit()
    centre = np.array([0, -1.0, .9])
    hoop = np.array([canopy_point(3.80, t) for t in np.linspace(0, 1, 29)])
    kit.put(strip(hoop, .075, .035, unit(hoop - (0, hoop[:, 1].mean(), .8)), .008, 2), TAKEN)
    for t in (.255, .745):
        path = np.array([canopy_point(s, t) for s in np.linspace(2.50, 3.14, 22)])
        inward = unit(centre - path)
        kit.put(strip(path, .046, .022, -inward, .005, 2), TAKEN, POSTS)
        kit.put(strip(path + inward * .012, .058, .006, inward, .0026, 2), TAKEN, POSTS)
        kit.put(strip(path + inward * .0185, .036, .0050, inward, .0018, 2), TAKEN, POSTS)
    arch = np.array([canopy_point(3.10, t) for t in np.linspace(0, 1, 41)])
    inward = unit(centre - arch)
    kit.put(strip(arch, .052, .024, -inward, .005, 2), TAKEN)
    kit.put(strip(arch + inward * .014, .038, .006, inward, .002, 2), TAKEN)
    for side in (0, 1):
        rail = np.array([canopy_point(s, side) for s in np.linspace(2.5, 4.4, 26)])
        kit.put(strip(rail, .046, .026, (side - .5, 0, .87), .009, 3), TAKEN)
    ys, zs = np.linspace(-.36, -1.70, 15), np.concatenate([np.linspace(.03, .56, 6), np.linspace(.60, .724, 6)])
    for side in (-1, 1):
        rows = np.array([(hull.wall_at(side, y, z), y, z) for z in zs for y in ys])
        kit.facing((rows, grid(len(zs), 15)), (-side, 0, 0), TAKEN)
        kit.put(tube([(side * .478, y, .600 + .03 * (y + 1)) for y in np.linspace(-.36, -1.6, 9)], .0125, 10), TAKEN)
        kit.put(tube([(side * .474, y, .598 - .52 * (-.40 - y) / .62) for y in np.linspace(-.40, -1.02, 6)], .0100, 10), TAKEN)
        for y in np.arange(-.44, -1.6, -.245):
            path = [(hull.wall_at(side, y, z) - side * .006, y, z) for z in np.linspace(.03, .66, 12)]
            kit.put(strip(path, .030, .012, (-side, 0, 0), .003, 2), TAKEN)
        for i in range(3):
            sag = [(side * (.462 - .003 * i), y, .574 - .009 * i + .03 * (y + 1) - .004 * np.sin((y + .36) * 2 * np.pi / .245) ** 2) for y in np.linspace(-.36, -1.6, 41)]
            kit.put(tube(sag, .0026, 6), TAKEN)
    kit.put(box((-.5, -1.70, .0), (.5, -.35, .03)), "floor", .3)
    ahead = -.338
    top = float(hull.curve(hull.AHEAD - ahead, hull.TOP)) - .004
    rows = [(x, ahead, z) for z in np.concatenate([np.linspace(.03, .58, 5), np.linspace(.61, top, 14)]) for x in np.linspace(-1, 1, 9) * (float(hull.wide_at(hull.AHEAD - ahead, z)) - .003)]
    kit.facing((np.array(rows), grid(19, 9)), (0, -1.0, 0), "dark", fine=.3)
    dash(kit)
    throttle(kit)
    return kit.parts


def dash(kit):
    zs, xs = np.linspace(.26, .68, 9), np.linspace(-.5, .5, 25)
    front = np.array([(x * (1 - .06 * max((.40 - z) / .14, 0)), dash_at(x) - .0004, z) for z in zs for x in xs])
    kit.facing((front, grid(9, 25)), (0, -1.0, 0), TAKEN)
    out = np.array([0, -1.0, .06])
    for x, z, _ in FACES:
        reach, around = (.043, 32) if x < .2 else (.029, 36)
        centre = np.array([x, dash_at(x) - .004, z])
        profile = [(-.004, 1.20), (.004, 1.20), (.0070, 1.12), (.0060, 1.04), (.0004, .985), (.0003, 0)]
        kit.put(turned([(a, reach * r) for a, r in profile], centre, out, around), TAKEN, DIALS if x < .2 else READ, crease=60)
    y = -.405
    for z in (.575, .515, .455):
        kit.put(box((.07, y - .0128, z - .0275), (.235, y + .01, z + .0275)), TAKEN, 1.4)
        for x in (.092, .213):
            kit.put(turned([(.0, .0128), (.0125, .0104), (.0148, .0085), (.0149, 0)], (x, y - .012, z), (0, -1, 0), 14), TAKEN, 1.6)
    kit.put(strip([(x, dash_at(x) - .0015, .365) for x in np.linspace(-.335, .335, 13)], .034, .003, (0, -1, 0), .001, 2), TAKEN)

    profile = np.array([(-.335, .7215), (-.40, .7205), (-.45, .714), (-.50, .708), (-.522, .702), (-.534, .690), (-.536, .676), (-.528, .664), (-.514, .658), (-.50, .660), (-.46, .664)])
    across = np.linspace(-1, 1, 33)
    cover = next(p for name, p in SEEN if name == "coaming").reshape(60, 181, 3)
    way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(profile, axis=0), axis=1))])
    rows = np.round(way / way[-1] * 59).astype(int)
    columns = np.round((across + 1) * 90).astype(int)
    kit.facing((cover[rows][:, columns].reshape(-1, 3), grid(len(rows), 33)), (0, -.35, .94), TAKEN, crease=80)
    kit.put(turned([(-.055, 0), (-.050, .040), (-.020, .0565), (.002, .0600), (.0104, .0584), (.0094, .0532), (.001, .0508), (-.0021, .050), (-.0022, 0)], POD, POD_OUT, 44), TAKEN, DIALS, crease=50)
    foot = POD - POD_OUT * .03
    kit.put(tube([foot, foot + [0, .012, -.03], [POD[0], -.445, .706]], [.016, .0135, .017], 12), TAKEN)


def throttle(kit):
    kit.put(box((-.475, -.76, .44), (-.428, -.50, .50)), TAKEN)
    for y, reach in ((-.60, .017), (-.66, .012)):
        kit.put(tube([(-.452, y, .49), (-.450, y + .010, .555), (-.442, y + .016, .592)], [.0054, .0046, .0044], 8), TAKEN)
        ball = [(-reach * np.cos(a), reach * np.sin(a)) for a in np.linspace(0, np.pi, 9)]
        kit.put(turned(ball, (-.440, y + .018, .604), (0, 0, 1), 16), TAKEN)


SEEN = []


def remembered():
    """Lets the parts of the full cabin be read back by their layer."""
    put = seat.Parts.put

    def also(self, shape, look, **more):
        SEEN.append((self.layer, np.asarray(shape[0], float)))
        return put(self, shape, look, **more)

    seat.Parts.put = also


def poses(out):
    rows = np.loadtxt(f"{out}/pose.csv", delimiter=",")
    eye = rows[:, :3]
    away = np.linalg.norm(eye - (-.085, -1.0, 1.05), axis=1)
    return rows[away < 1.7][::9]


def seen_from(parts, rows):
    """The parts without what the pilot never sees, with how fine the picture of
    each has to be: the dots on a metre where the film comes closest."""
    points = np.concatenate([p[0] for p in parts])
    starts = np.cumsum([0] + [len(p[0]) for p in parts])
    faces = np.concatenate([p[1] + a for p, a in zip(parts, starts)])
    owner = np.repeat(np.arange(len(parts)), [len(p[1]) for p in parts])
    world = RayMeshIntersector(Trimesh(points, faces, process=False))
    out = unit(hull.outs(points, faces))
    corners = points[faces]
    middle = corners.mean(axis=1, keepdims=True)
    spots = np.concatenate([middle, corners * .9 + middle * .1, (corners + corners[:, [1, 2, 0]]) / 2], axis=1) + out[:, None] * .0008
    fine = np.zeros(len(faces))
    for row in rows:
        eye, ahead, right, focal = row[:3], row[3:6], row[6:9], row[9]
        way = spots - eye
        far = np.linalg.norm(way, axis=2)
        deep = way @ ahead
        aside, high = np.abs(way @ right), np.abs(way @ np.cross(right, ahead))
        near = (deep > .03) & (aside * focal < 1200 * deep) & (high * focal < 750 * deep)
        wide = np.ptp(corners, axis=1).max(axis=1)
        near |= (far.min(axis=1) < wide)[:, None] & (deep > 0)
        ask = np.where(near.any(axis=1) & (np.einsum("ij,ij->i", eye - middle[:, 0], out) > 0))[0]
        if not len(ask):
            continue
        ways = way[ask] / far[ask][..., None]
        hit = np.full(ways.shape[:2], np.inf)
        places, rays, _ = world.intersects_location(np.broadcast_to(eye, (ways.shape[0] * 7, 3)), ways.reshape(-1, 3), multiple_hits=False)
        hit.reshape(-1)[rays] = np.linalg.norm(places - eye, axis=1)
        clear = (hit > far[ask] - .003) & near[ask]
        dense = np.where(clear, focal / far[ask], 0).max(axis=1)
        fine[ask] = np.maximum(fine[ask], dense)
    kept = []
    for i, part in enumerate(parts):
        mine = fine[owner == i]
        if not (mine > 0).any():
            continue
        if part[3] == "dark":
            mine[:] = np.maximum(mine, mine[mine > 0].min())
        used, own = np.unique(part[1][mine > 0], return_inverse=True)
        kept.append((part[0][used], own.reshape(-1, 3), part[2][used], part[3], min(float(np.quantile(mine[mine > 0], .8)), FINEST * (part[4] if part[3] == TAKEN or part[3] == "brass" else OUTSIDE)) / 1000 * {READ: 1.9, DIALS: 1.35}.get(part[4], 1), part[5]))
    return kept


def build(out, samples):
    stage(samples, 12)
    light_up()
    remembered()
    look = seat.looks()
    full(look)
    parts = seen_from(outside() + inside(), poses(out))
    looks = coats(look)
    looks[TAKEN] = looks["dark"].copy()
    thing, owner = airframe.placed("cabin", parts, looks)
    return thing, parts, owner


def look(out, *place, samples):
    scene = stage(int(samples), 12)
    light_up()
    look_ = seat.looks()
    full(look_)
    airframe.placed("outside", outside(), coats(look_))
    x, y, z, bearing, tilt, field = map(float, place)
    image = photograph(.5, Frame((x, y, z), bearing, tilt, field, 960, 540, 960, 540, 5, 0))
    cover = np.clip(image["A"], 0, 1)[..., None]
    colour = np.stack([image[k] for k in "RGB"], -1) + np.array((.002, .004, .012)) * (1 - cover)
    Image.fromarray((display(colour) * 255).round().astype("u1")).save(f"{out}/look_cabin_{'_'.join(place)}.png")


def shape(out):
    thing, parts, owner = build(out, 1)
    atlas = airframe.unfold(thing, parts, owner)
    np.save(f"{out}/cabin_atlas.npy", atlas)
    with open(f"{out}/cabin_parts.pickle", "wb") as file:
        pickle.dump(parts, file)
    points = np.concatenate([p[0] for p in parts])
    starts = np.cumsum([0] + [len(p[0]) for p in parts])
    faces = np.concatenate([p[1] + a for p, a in zip(parts, starts)])
    corners = np.concatenate([points[faces], (atlas * (1, -1) + (0, 1)).reshape(-1, 3, 2), np.full((len(faces), 3, 1), solids.PAINT)], -1)
    solids.write(f"{out}/cabin.mesh", *solids.cut_up(corners, solids.neighbours(points, faces, np.zeros(len(faces), bool)), np.zeros(len(faces)), slack=3e-4, tries=50, mend=14))
    area = np.abs(np.cross(*np.moveaxis(np.diff(atlas.reshape(-1, 3, 2), axis=1), 1, 0))).sum() / 2
    print("the cabin covers", round(area, 3), "of its sheet")
    flat = np.abs(np.cross(*np.moveaxis(np.diff(atlas.reshape(-1, 3, 2), axis=1), 1, 0)))
    real = np.linalg.norm(np.cross(corners[:, 1, :3] - corners[:, 0, :3], corners[:, 2, :3] - corners[:, 0, :3]), axis=1)
    for i, part in enumerate(parts):
        mine = owner == i
        print(part[3], len(part[1]), "triangles, wants", round(part[4], 2), "gets", round(4.096 * np.sqrt(flat[mine].sum() / real[mine].sum()), 2), "dots a millimetre;", round(flat[mine].sum() / flat.sum() * 100, 1), "percent")


def take(out, views, samples):
    """Traces the full cabin from every place in [views], frames of pose.csv."""
    scene = stage(samples, 8)
    light_up()
    look_ = seat.looks()
    full(look_)
    airframe.placed("outside", outside(), coats(look_))
    rows = np.loadtxt(f"{out}/pose.csv", delimiter=",")
    for i in views:
        began = time.time()
        row = rows[i]
        ahead, focal = row[3:6], row[9]
        field = np.degrees(2 * np.arctan(540 / focal))
        frame = Frame(row[:3], np.degrees(np.arctan2(ahead[0], ahead[1])), np.degrees(np.arcsin(ahead[2])), field, 1250, 760, 1250, 760, 5, 0)
        scale = 1 if focal > 2000 else .72
        colour = photograph(scale, frame, samples)
        depth = photograph(scale, frame, 1, depth=True)
        scene.cycles.samples = samples
        picture = np.stack([colour[k] for k in "RGB"] + [np.clip(colour["A"], 0, 1)], -1).astype("f2")
        np.savez(f"{out}/cabin_view_{i:04d}.npz", picture=picture, depth=depth["Z"].astype("f4"), row=np.append(row[:9], focal * scale))
        print("view", i, "took", round(time.time() - began), "seconds", flush=True)


def spread(atlas, corners, side):
    """The place in the plane of every dot of the sheet and the triangle it is on."""
    places, owner = np.zeros((side, side, 3), "f4"), np.full((side, side), -1, "i4")
    flat = atlas.reshape(-1, 3, 2) * (side, -side) + (0, side)
    for i, (a, b, c) in enumerate(flat):
        low = np.maximum(np.floor(np.min((a, b, c), axis=0)).astype(int) - 1, 0)
        high = np.minimum(np.ceil(np.max((a, b, c), axis=0)).astype(int) + 1, side)
        whole = np.cross(b - a, c - a)
        if abs(whole) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(low[0], high[0]) + .5, np.arange(low[1], high[1]) + .5)
        u = ((c[0] - b[0]) * (y - b[1]) - (c[1] - b[1]) * (x - b[0])) / whole
        v = ((a[0] - c[0]) * (y - c[1]) - (a[1] - c[1]) * (x - c[0])) / whole
        share = np.stack([u, v, 1 - u - v], -1)
        on = share.min(-1) > -.02
        rows, columns = np.where(on)
        places[rows + low[1], columns + low[0]] = share[on] @ corners[i]
        owner[rows + low[1], columns + low[0]] = i
    return places, owner


def lay(out, side):
    """Lays what was traced from every place on the light shape: each dot of the
    sheet is taken mostly from the view that sees it largest."""
    atlas = np.load(f"{out}/cabin_atlas.npy")
    with open(f"{out}/cabin_parts.pickle", "rb") as file:
        parts = pickle.load(file)
    corners = np.concatenate([p[0][p[1]] for p in parts])
    taken = np.concatenate([np.full(len(p[1]), p[3] == TAKEN) for p in parts])
    out_ = unit(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]))
    places, owner = spread(atlas, corners, side)
    flat = atlas.reshape(-1, 3, 2) * (side, -side)
    apart = np.swapaxes(flat[:, 1:] - flat[:, :1], 1, 2)
    apart[np.abs(np.linalg.det(apart)) < 1e-6] = np.eye(2) * 1e6
    steps = (np.swapaxes(corners[:, 1:] - corners[:, :1], 1, 2) @ np.linalg.inv(apart)).astype("f4")
    rows, columns = np.where(owner >= 0)
    spots, face = places[rows, columns], owner[rows, columns]
    total, weights = np.zeros((len(spots), 3), "f4"), np.zeros(len(spots), "f4")
    for path in sorted(glob.glob(f"{out}/cabin_view_*.npz")):
        view = np.load(path)
        eye, ahead, focal = view["row"][:3], view["row"][3:6], view["row"][9]
        right = unit(np.cross(ahead, (0, 0, 1)))
        up = np.cross(right, ahead)
        picture, depth = view["picture"].astype("f4"), view["depth"]
        tall, wide = depth.shape
        way = spots - eye
        deep = way @ ahead
        deep_ = np.maximum(deep, 1e-3)
        x, y = wide / 2 + way @ right / deep_ * focal, tall / 2 - way @ up / deep_ * focal
        far = np.linalg.norm(way, axis=1)
        facing = -(way * out_[face]).sum(1) / far
        inside_ = (deep > .02) & (x > 3) & (y > 3) & (x < wide - 4) & (y < tall - 4) & (facing > .04)
        ask = np.where(inside_)[0]
        px, py = x[ask] - .5, y[ask] - .5
        ix, iy = px.astype(int), py.astype(int)
        slack = np.where(taken[face[ask]], .017, .006) + deep[ask] / focal * 2.5 / facing[ask]
        clear = np.ones(len(ask), bool)
        for dx in (-1, 0, 1, 2):
            for dy in (-1, 0, 1, 2):
                clear &= np.abs(depth[iy + dy, ix + dx] - deep[ask]) < slack
        ask, px, py = ask[clear], px[clear], py[clear]
        colour = 0
        for a, b in ((-.25, -.25), (-.25, .25), (.25, -.25), (.25, .25)):
            near_ = way[ask] + steps[face[ask]] @ np.array((a, b), "f4")
            off = np.maximum(near_ @ ahead, 1e-3)
            sx = np.clip(wide / 2 + near_ @ right / off * focal - .5, 0, wide - 2)
            sy = np.clip(tall / 2 - near_ @ up / off * focal - .5, 0, tall - 2)
            ix, iy = sx.astype(int), sy.astype(int)
            fx, fy = (sx - ix)[:, None], (sy - iy)[:, None]
            colour = colour + sum(picture[iy + dy, ix + dx, :3] * (fx if dx else 1 - fx) * (fy if dy else 1 - fy) for dx in (0, 1) for dy in (0, 1)) / 4
        rim = np.clip(np.minimum(np.minimum(px, wide - px), np.minimum(py, tall - py)) / 120, .02, 1)
        share = ((focal / deep[ask] * facing[ask] / 1000) ** 5 * rim).astype("f4")
        total[ask] += colour * share[:, None]
        weights[ask] += share
        print(path[-8:-4], "gives", round(len(ask) / len(spots) * 100), "percent; seen", round(float((weights > 0).mean()) * 100, 1), flush=True)
    sheet, known = np.zeros((side, side, 3), "f4"), np.zeros((side, side), bool)
    seen = weights > 0
    total[~taken[face]] *= DIMMER
    sheet[rows[seen], columns[seen]] = total[seen] / weights[seen, None]
    known[rows[seen], columns[seen]] = True
    around = np.random.default_rng(1).choice(np.where(seen)[0], min(300000, int(seen.sum())), replace=False)
    far, who = cKDTree(spots[around]).query(spots[~seen], k=10, workers=6)
    share = 1 / (far + .002) ** 2
    colour = sheet[rows[around], columns[around]]
    sheet[rows[~seen], columns[~seen]] = (colour[who] * share[..., None]).sum(1) / share.sum(1, keepdims=True)
    known[rows, columns] = True
    near = distance_transform_edt(~known, return_distances=False, return_indices=True)
    sheet = sheet[near[0], near[1]]
    Image.fromarray((np.clip(display(sheet), 0, 1) * 255).round().astype("u1")).save(f"{out}/cabin.webp", quality=93, method=6)


if __name__ == "__main__":
    began = time.time()
    out, job, *rest = sys.argv[1:]
    if job == "look":
        look(out, *rest[:-1], samples=rest[-1])
    if job == "shape":
        shape(out)
    if job == "take":
        take(out, [int(i) for i in rest[1].split(",")], int(rest[0]))
    if job == "lay":
        lay(out, int(rest[0]))
    print("done", round(time.time() - began))
