"""Paints the whole plane and lets the path tracer bake the light of the morning
into that paint, for the talk to wrap around the shape.

airframe.py <out> look <view> <scale> <samples>   traces one moment of the film
airframe.py <out> shape                           writes airframe.mesh and its folds
airframe.py <out> light <coat> <size> <samples>   first, second, lone or night
"""

import sys
import time

import bpy
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import binary_dilation, distance_transform_edt, label

import hull
import livery
import seat
import solid as solids
import wing
from trace import Frame, Shade, aim, display, photograph, plain, sky, srgb, stage, sunlight

SUNS = {"first": wing.SUN, "second": wing.SUN, "lone": seat.sun_inside(0), "night": np.array([.015, .60, .796])}
DAY = ((.060, .16, .36), (.50, .62, .70), (.010, .040, .062)), ((1, .86, .66), 5.2, .8)
NIGHT = ((.044, .064, .128), (.050, .058, .100), (.028, .020, .014)), ((.26, .44, 1), .145, 8)
LOW, HIGH = np.array([-6.4, -5.8, -1.6]), np.array([6.4, 2.8, 2.4])
MARGIN = 14


def sheet_picture(name, image, plain_numbers=True):
    pixels = np.asarray(image.convert("RGBA"), "f4")[::-1] / 255
    out = bpy.data.images.new(name, image.width, image.height, is_data=plain_numbers)
    if not plain_numbers:
        out.colorspace_settings.name = "sRGB"
    out.pixels.foreach_set(pixels.ravel())
    out.pack()
    return out


def paint(name, layers, faded=((192, 181, 155), (222, 212, 188))):
    """The paint of the traced wing: old, on thin sheet, a little hollow between
    the ribs, with the colours of a sheet on it."""
    s = Shade(name)
    colour = s.picture(sheet_picture(f"{name}_colour", layers["colour"], False))
    height, dirt, grip = (s.picture(sheet_picture(f"{name}_{k}", layers[k])) for k in ("height", "dirt", "grip"))
    streaks = s.noise(7, 6, .6, (5, .35, 1) if name != "skin_side" else (1, .35, 5))
    broad, fine = s.noise(1.7, 4, .55), s.noise(260, 3, .6)
    cream = s.mixed(s.ramp(broad, .3, .72), srgb(*faded[0])[:3], srgb(*faded[1])[:3])
    split = s.feed(s.node("ShaderNodeSeparateColor"), Color=colour)
    white = s.ramp(split.outputs[1], .55, .92)
    age = s.ramp(broad, .3, .72, .80, 1.12)
    tone = s.feed(s.node("ShaderNodeVectorMath", operation="SCALE"), i0=colour, Scale=age).outputs[0]
    chalk = s.maths("MULTIPLY", s.ramp(s.noise(5, 6, .65), .50, .85), .10)
    coat = s.mixed(white, s.mixed(chalk, tone, srgb(206, 186, 168)[:3]), cream)
    chips = s.maths("MULTIPLY", s.ramp(dirt, .12, .40), s.maths("MULTIPLY", s.ramp(s.noise(75, 6, .7), .62, .68), s.ramp(s.noise(3.2, 3), .54, .66)))
    coat = s.mixed(s.maths("MULTIPLY", chips, .75), coat, srgb(158, 156, 146)[:3])
    grime = s.maths("ADD", dirt, s.maths("MULTIPLY", s.ramp(streaks, .48, .80), .24))
    coat = s.mixed(grime, coat, srgb(92, 82, 66)[:3])
    sand = s.mixed(s.ramp(fine, .3, .7), srgb(30, 30, 31)[:3], srgb(62, 62, 60)[:3])
    dents = s.bumps(s.noise(3.1, 2, .4), .8, .012)
    s.surface(
        s.bumps(height, 1.0, .0034, dents),
        Base_Color=s.mixed(grip, coat, sand),
        Roughness=s.maths("ADD", s.ramp(broad, .3, .7, .30, .40), s.maths("MULTIPLY", grip, .5)),
    )
    return s.material


def cloth(name, colour, rough=.95, scale=26, creased=False):
    """Cloth and leather from some metres away: only their colour and creases."""
    s = Shade(name)
    height = s.bumps(s.noise(scale, 5, .6), .55, .010)
    if creased:
        ridge = s.maths("ABSOLUTE", s.maths("SUBTRACT", s.noise(7, 2.6, .5, (1.4, .8, 1)), .5))
        height = s.bumps(s.ramp(ridge, 0, .085), .52, .0075, s.bumps(s.noise(scale * 5, 3), .25, .002))
    colour = np.array(srgb(*colour)[:3])
    s.surface(
        height,
        Base_Color=s.mixed(s.ramp(s.noise(14, 5), .3, .7), tuple(colour * .74), tuple(colour * 1.16)), Roughness=rough,
    )
    return s.material


def coats(coat):
    accent, dark = livery.COATS[coat]
    made = {f"skin_{name}": paint(f"skin_{name}", layers) for name, layers in livery.sheets(coat).items()}
    clear = Shade("glass")
    clear.tree.links.new(clear.node("ShaderNodeBsdfTransparent").outputs[0], clear.out.inputs[0])
    return made | {
        "glass": clear.material,
        "cream": plain("cream", (208, 198, 176), .34),
        "accent": plain("accent", accent, .30),
        "dark": plain("dark", (24, 25, 28), .55),
        "steel": plain("steel", (128, 130, 132), .34),
        "frame": plain("frame", (92, 102, 100), .45),
        "lining": cloth("lining", (92, 108, 78), .5, 9),
        "tubes": plain("tubes", (104, 118, 86), .42),
        "floor": cloth("floor", (46, 48, 48), .7),
        "panel": plain("panel", (46, 50, 52), .45),
        "face": plain("face", (88, 92, 92), .30),
        "red": plain("red", (150, 26, 20), .45),
        "leather": cloth("leather", (40, 39, 39), .55, 60),
        "belt": cloth("belt", (58, 60, 52), .85, 240),
        "seam": plain("seam", (150, 146, 126), .8),
        "shirt": cloth("shirt", (196, 190, 170), creased=True),
        "trousers": cloth("trousers", (104, 98, 76), creased=True),
        "chart": cloth("chart", (176, 205, 208), .9),
        "hand": cloth("hand", (196, 142, 112), .65, 90),
        "face_skin": cloth("face_skin", (192, 138, 108), .65, 90),
        "hair": cloth("hair", (52, 38, 28), .6, 160),
        "cup": plain("cup", (46, 48, 50), .42),
    }


def build(coat, samples, atlas=None):
    """The plane as one mesh, with a second set of places if there is an [atlas]."""
    scene = stage(samples)
    around, lamp = NIGHT if coat == "night" else DAY
    sky(*around)
    aim(sunlight(*lamp), SUNS[coat])
    parts = hull.whole()
    thing, owner = placed("plane", parts, coats("second" if coat == "second" else "first"), atlas)
    return scene, thing, parts, owner


def placed(name, parts, looks, atlas=None):
    """The parts as one mesh in the scene, and the part every triangle is of."""
    names = list(looks)
    points = np.concatenate([p[0] for p in parts])
    starts = np.cumsum([0] + [len(p[0]) for p in parts])
    faces = np.concatenate([p[1] + a for p, a in zip(parts, starts)])
    flat = np.concatenate([p[2] for p in parts])
    owner = np.repeat(np.arange(len(parts)), [len(p[1]) for p in parts])
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", points.astype("f4").ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.astype("i4").ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(len(faces), dtype="i4") * 3)
    mesh.polygons.foreach_set("material_index", np.array([names.index(p[3]) for p in parts], "i4")[owner])
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    mesh.update(calc_edges=True)
    turn = np.zeros(len(mesh.edges), bool)
    sharp(mesh, faces, owner, [p[5] for p in parts], turn)
    mesh.attributes.new("sharp_edge", "BOOLEAN", "EDGE").data.foreach_set("value", turn)
    sheet = mesh.uv_layers.new(name="flat")
    sheet.data.foreach_set("uv", (flat[faces.ravel()] * (1, -1) + (0, 1)).astype("f4").ravel())
    sheet.active_render = True
    for name in names:
        mesh.materials.append(looks[name])
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    bpy.context.view_layer.objects.active = thing
    thing.select_set(True)
    if atlas is not None:
        folded = mesh.uv_layers.new(name="atlas")
        folded.data.foreach_set("uv", atlas.astype("f4").ravel())
        mesh.uv_layers.active = folded
    print(name, "of", len(faces), "triangles in", len(parts), "parts")
    return thing, owner


def sharp(mesh, faces, owner, creases, turn):
    """Marks the edges where the paint turns a corner."""
    points = np.empty(len(mesh.vertices) * 3, "f4")
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    out = solids.unit(hull.outs(points, faces))
    limit = np.cos(np.radians(np.array(creases)))[owner]
    edges = np.empty(len(mesh.edges) * 2, "i4")
    mesh.edges.foreach_get("vertices", edges)
    index = {tuple(sorted(e)): i for i, e in enumerate(edges.reshape(-1, 2).tolist())}
    first = {}
    for f, corners in enumerate(faces.tolist()):
        for i in range(3):
            key = tuple(sorted((corners[i], corners[(i + 1) % 3])))
            if key in first:
                other = first[key]
                turn[index[key]] = out[f] @ out[other] < limit[f]
            else:
                first[key] = f


def unfold(thing, parts, owner):
    """Lays the plane out flat, with more room for what the film sees closer."""
    mesh = thing.data
    mesh.uv_layers.active = mesh.uv_layers.new(name="atlas")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=np.radians(50), island_margin=0.0, correct_aspect=False, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = mesh.uv_layers["atlas"].data
    places = np.empty(len(layer) * 2, "f4")
    layer.foreach_get("uv", places)
    places = places.reshape(-1, 2) * np.repeat(np.array([p[4] for p in parts])[owner], 3)[:, None]
    places[:, 0] += np.repeat(np.concatenate([lengths(p) for p in parts]), 3) * 50
    layer.foreach_set("uv", places.ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=.0028, shape_method="CONVEX")
    bpy.ops.object.mode_set(mode="OBJECT")
    layer = mesh.uv_layers["atlas"].data
    layer.foreach_get("uv", places := np.empty(len(layer) * 2, "f4"))
    return places.reshape(-1, 2)


def lengths(part):
    """The short length every triangle of a window frame belongs to: a whole
    bow would keep a lot of the sheet empty inside its curve."""
    points, faces, _, coat, *_ = part
    middle = points[faces].mean(1)
    if part[4] != 1.8 and coat != "frame":
        return np.zeros(len(faces))
    if np.ptp(points[:, 0]) > .7:
        return np.floor(np.degrees(np.arctan2(middle[:, 2] - .3, middle[:, 0])) / 18)
    return np.floor(middle[:, 1] / .35)


def baked(thing, kind, side, samples, margin, **how):
    """What the tracer finds on every dot of the unfolded plane, top row first."""
    scene = bpy.context.scene
    scene.cycles.samples = samples
    image = bpy.data.images.new("bake", side, side, alpha=True, float_buffer=True, is_data=True)
    for material in thing.data.materials:
        tree = material.node_tree
        target = tree.nodes.new("ShaderNodeTexImage")
        target.image = image
        tree.nodes.active = target
    scene.render.bake.margin, scene.render.bake.margin_type = margin, "EXTEND"
    began = time.time()
    bpy.ops.object.bake(type=kind, use_clear=True, margin_type="EXTEND", **how)
    pixels = np.empty(side * side * 4, "f4")
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    print("baked", kind, side, round(time.time() - began), "seconds", flush=True)
    return pixels.reshape(side, side, 4)[::-1, :, :3]


def stencil(atlas, chosen, side, grow=2):
    """Which dots belong to the triangles that are [chosen]."""
    image = Image.new("L", (side, side), 0)
    draw = ImageDraw.Draw(image)
    for triangle in atlas.reshape(-1, 3, 2)[chosen] * (side, -side) + (0, side):
        draw.polygon([tuple(p) for p in triangle], fill=255)
    return distance_transform_edt(np.asarray(image) == 0) <= grow


def film_view(share):
    """The lens of the talk on its way around the plane."""
    def way(bearing, tilt):
        b, t = np.radians((bearing, tilt))
        return np.array([np.sin(b) * np.cos(t), np.cos(b) * np.cos(t), np.sin(t)])
    start = np.array([-2.75, -.50, .86]) + way(4, -74) * .8
    target = start + (np.array([3.4, -3.2, .1]) - start) * share
    bearing, tilt, field = 4 + 148 * share, -74 + 55 * share, 42 - 5 * share
    return Frame(target - way(bearing, tilt) * .8 * (25 / .8) ** share, bearing, tilt, field, 960, 540, 960, 540, 5, 0)


VIEWS = {
    "wing": lambda: film_view(.24), "side": lambda: film_view(.50), "past": lambda: film_view(.65), "front": lambda: film_view(.85),
    "pilot": lambda: Frame((-2.0, -.55, 1.75), 122, -29, 26, 960, 540, 960, 540, 3, 0),
    "cabin": lambda: Frame((-1.6, -.2, 1.9), 130, -42, 40, 960, 540, 960, 540, 5, 0),
    "behind": lambda: Frame((-2.2, -5.5, 2.6), 27, -20, 30, 960, 540, 960, 540, 5, 0),
}


def look(out, view, scale, samples, coat="first"):
    build(coat, samples)
    image = photograph(scale, VIEWS[view]())
    cover = np.clip(image["A"], 0, 1)[..., None]
    colour = np.stack([image[k] for k in "RGB"], -1) + np.array((.02, .09, .17)) * (1 - cover)
    Image.fromarray((display(colour) * 255).round().astype("u1")).save(f"{out}/look_{view}.png")


def shape(out):
    """The triangles with their place on the unfolded plane, the way every dot
    of it faces, how much it mirrors and where it is."""
    scene, thing, parts, owner = build("first", 1)
    atlas = unfold(thing, parts, owner)
    np.save(f"{out}/airframe_atlas.npy", atlas)
    glass = np.array([p[3] == "glass" for p in parts])[owner]
    points = np.concatenate([p[0] for p in parts])
    starts = np.cumsum([0] + [len(p[0]) for p in parts])
    faces = np.concatenate([p[1] + a for p, a in zip(parts, starts)])
    corners = np.concatenate([points[faces], (atlas * (1, -1) + (0, 1)).reshape(-1, 3, 2), np.repeat(np.where(glass, solids.GLASS, solids.PAINT), 3).reshape(-1, 3, 1)], -1)
    across = solids.neighbours(points, faces, glass)
    for name, slack in (("airframe", 3e-3), ("airframe_far", 2e-2)):
        solids.write(f"{out}/{name}.mesh", *solids.cut_up(corners, across, np.zeros(len(faces)), slack=slack, tries=60, mend=14))
    area = np.abs(np.cross(*np.moveaxis(np.diff(atlas.reshape(-1, 3, 2), axis=1), 1, 0))).sum() / 2
    print("the plane covers", round(area, 3), "of its sheet")
    fold = folds(atlas, 2048)
    ways = baked(thing, "NORMAL", 2048, 32, 8, normal_space="OBJECT") * 2 - 1
    open_ = baked(thing, "AO", 2048, 128, 8)[..., 0]
    rough = baked(thing, "ROUGHNESS", 2048, 8, 8)[..., 0]
    clear = stencil(atlas, glass, 2048, 6)
    gloss = np.where(clear, 1, np.interp(rough, [.30, .45, .7, .95], [1, .55, .10, .02]) * np.clip(open_ * 1.15, 0, 1) ** 1.5)
    ways = (solids.unit(ways) * np.maximum(gloss, .02)[..., None])[fold]
    Image.fromarray(((ways * .5 + .5) * 255).round().astype("u1")).save(f"{out}/airframe_ways.webp", lossless=True, method=6)
    places = baked(thing, "POSITION", 1024, 1, 4)[folds(atlas, 1024)]
    Image.fromarray((np.clip((places - LOW) / (HIGH - LOW), 0, 1) * 255).round().astype("u1")).save(f"{out}/airframe_places.webp", lossless=True, method=6)


def folds(atlas, side):
    """For every dot the one to take its colour from: the tracer often misses
    on the outermost row of a patch, so that row takes after the next."""
    patches = stencil(atlas, slice(None), side, 0)
    owner, _ = label(patches)
    inside = distance_transform_edt(patches) > 1.6
    first = distance_transform_edt(~patches, return_distances=False, return_indices=True)
    clean = distance_transform_edt(~inside, return_distances=False, return_indices=True)
    same = owner[first[0], first[1]] == owner[clean[0], clean[1]]
    return tuple(np.where(same, clean, first))


def uncovered(colour, hidden, reach):
    """[colour] with every dot that lies inside another part taking after the
    nearest one that can be seen."""
    away, nearest = distance_transform_edt(hidden, return_indices=True)
    taken = colour[nearest[0], nearest[1]]
    return np.where((hidden & (away < reach))[..., None], taken, colour)


def light(out, coat, side, samples):
    atlas = np.load(f"{out}/airframe_atlas.npy")
    _, thing, parts, owner = build(coat, samples, atlas)
    margin = MARGIN * side // 4096 + 4
    colour = baked(thing, "COMBINED", side, samples, margin, pass_filter={"DIRECT", "INDIRECT", "COLOR", "DIFFUSE", "EMIT"})
    hidden = binary_dilation(baked(thing, "AO", side, 64, margin)[..., 0] < .025, iterations=side // 2048)
    colour = uncovered(colour, hidden, 20 * side / 4096)[folds(atlas, side)]
    clear = stencil(atlas, np.array([p[3] == "glass" for p in parts])[owner], side, 5)
    shown = np.where(clear[..., None], (.52, .66, .66), display(colour))
    picture = np.dstack([shown, np.where(clear, .07, 1.0)])
    Image.fromarray((np.clip(picture, 0, 1) * 255).round().astype("u1")).save(f"{out}/airframe_{coat}.webp", quality=91, method=6, alpha_quality=100, exact=True)


if __name__ == "__main__":
    began = time.time()
    out, job, *rest = sys.argv[1:]
    if job == "look":
        look(out, rest[0], float(rest[1]), int(rest[2]))
    if job == "shape":
        shape(out)
    if job == "light":
        light(out, rest[0], int(rest[1]), int(rest[2]))
    print("done", round(time.time() - began))
