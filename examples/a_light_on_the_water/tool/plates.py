"""Takes the plates of the pilot's seat: every layer on its own, with its depth
and with the sun coming in at several leans of the plane.

plates.py <out> all <samples>
plates.py <out> look <view> <scale> <samples>       one picture of everything
plates.py <out> take <view> <layer> <scale> <samples>
plates.py <out> relief <view> <layer>               only its shape again
plates.py <out> paper <samples>
"""

import sys
import time

import bpy
import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation, distance_transform_edt, gaussian_filter

import seat
import wing
from trace import Frame, aim, display, glow, photograph, sky, stage, sunlight

VIEWS = {
    "seat": Frame((.085, -1.13, 1.00), .5, -25.5, 57, 1240, 560, 1300, 1480, .60, .0045),
    "lap": Frame((.1515, -.926, .823), .15, -57.8, 45.1, 1250, 1150, 1250, 950, .40, .0045),
    "night": Frame((-.05, -.985, 1.052), -13, 2.7, 41, 1850, 760, 1350, 760, 60, .0022),
    "wing": Frame((-2.5, -.2, 5.0), 0, -90, 2 * np.degrees(np.arctan(540 / 5250)), 1950, 1050, 2000, 1050, 5.2, 0),
    "dial": Frame((.150, -.955, .905), 0, -8.5, 33, 1240, 620, 1240, 1260, .49, .0030),
}
LAYERS = {
    "seat": ("shins", "legs", "writing", "stick", "room", "posts", "coaming", "pod", "nose"),
    "lap": ("room", "coaming", "shins", "legs", "stick"),
    "night": ("nose", "posts"),
    "dial": ("pod", "needle", "pane", "posts", "coaming", "room", "nose"),
}
LEANS = {"seat": np.linspace(-.4, 1.2, 8), "lap": np.linspace(-.4, .4, 4), "dial": np.linspace(-.3, .3, 3), "night": [0.0], "wing": [0.0]}
SHADE = .25
CELL = 6


def build(out, samples, night=False):
    scene = stage(samples)
    if night:
        sky((.010, .017, .046), (.022, .036, .088), (.0016, .0036, .011), 1.0)
        glow((0, -.62, .62), (0, -.9, .9), (1, .52, .22), .075)
    else:
        sky((.060, .16, .36), (.50, .62, .70), (.010, .040, .062), 1.0)
    sun = sunlight((1, .86, .66), 0 if night else 5.2, 1.6)
    aim(sun, seat.sun_inside(0))
    look = seat.looks()
    colours = bpy.data.images.load(f"{out}/plane.png")
    seat.nose(look, colours)
    seat.room(look)
    seat.posts(look)
    seat.coaming(look)
    seat.pod(look)
    seat.needle(look)
    seat.pane(look)
    seat.legs(look)
    seat.both_hands(look)
    seat.body()
    return scene, sun, seat.chart(look)


def built(view, out, samples):
    return build_wing(out, samples) if view == "wing" else build(out, samples, view == "night")


def build_wing(out, samples):
    scene = stage(samples)
    sky((.060, .16, .36), (.50, .62, .70), (.010, .040, .062), 1.0)
    sun = sunlight((1, .86, .66), 5.2, .8)
    aim(sun, wing.SUN)
    wing.build(seat.looks())
    return scene, sun, None


def hide(*layers):
    for thing in bpy.context.scene.objects:
        if thing.get("layer") in layers:
            thing.hide_render = True


def seen(image):
    colour = np.stack([image[k] for k in "RGB"], -1)
    cover = np.clip(image["A"], 0, 1)[..., None]
    return display(np.where(cover > 1e-3, colour / np.maximum(cover, 1e-3), 0)), cover


def look(out, view, scale, samples, crop=None):
    built(view, out, samples)
    print("built", round(time.time() - began))
    hide("pane")
    for thing in bpy.context.scene.objects:
        if thing.type == "MESH":
            thing.visible_camera = thing.get("layer") != "nobody"
    if crop:
        bpy.context.scene.render.use_border = bpy.context.scene.render.use_crop_to_border = True
        border = bpy.context.scene.render
        border.border_min_x, border.border_max_x, border.border_min_y, border.border_max_y = crop
    colour, cover = seen(photograph(scale, VIEWS[view]))
    back = np.array((.42, .58, .68))
    Image.fromarray(((colour * cover + back * (1 - cover)) * 255).round().astype("u1")).save(f"{out}/look_{view}.png")


def filled(values, cover):
    """Carries the values at the edge of a layer out over what it leaves empty."""
    nearest = distance_transform_edt(cover < .5, return_distances=False, return_indices=True)
    return values[tuple(nearest)]


def even(depth, cover):
    """How far away the layer is, without the last slivers of its edges: those
    fall away so fast that a coarse mesh would make a saw of them."""
    there = (cover > .5) & (depth < 50)
    weight = np.minimum(distance_transform_edt(there), 5) ** 3 + 1e-6 * there
    near = gaussian_filter(np.where(there, weight, 0), 3.2, truncate=2.5)
    far = gaussian_filter(np.where(there, weight / np.maximum(depth, 1e-3), 0), 3.2, truncate=2.5)
    return filled(near / np.maximum(far, 1e-12), np.where(there, 1.0, 0.0))


def closed(light, wide, grow=8):
    """Where no light can come at all, inside something that stands on it or
    that it goes into. The lens moves and would see a black rim there."""
    return binary_dilation((light.max(-1) < .06) & (wide[..., 0] > .5), iterations=grow)[..., None]


def opened(shade, cover):
    """The shade with what lies inside something else as light as what is next
    to it, going over softly."""
    dark = closed(shade, cover[..., None], 6)[..., 0]
    light = filled(shade, cover * ~dark)
    soft = gaussian_filter(light, (6, 6, 0))
    share = np.clip(gaussian_filter(dark.astype(float), 3) * 2, 0, 1)[..., None]
    return light * (1 - share) + soft * share


def hide_for(layer):
    """Leaves out what would stand in the way. The wing covers the foot of the
    strut that goes through it, and has light under that foot."""
    for thing in bpy.context.scene.objects:
        mine = thing.get("layer")
        thing.hide_render = mine in ({"writing", "pane"} - {layer}) or (mine == "nobody" and layer == "nose")
        if thing.type == "MESH":
            thing.is_holdout = layer == "strut" and mine == "wing"
            thing.visible_shadow = thing.visible_diffuse = not (thing.get("foot") and layer == "wing")
            thing.visible_camera = mine == layer or thing.is_holdout


def lit(sun, lamp_shadow, lean, shot):
    aim(sun, seat.sun_inside(lean))
    sun.data.use_shadow = lamp_shadow
    return shot()


def take(out, view, layers, scale, samples):
    """One layer: its colours in full sun, the shade over them for every lean of
    the plane, and how far away it is."""
    scene, sun, _ = built(view, out, samples)
    frame, leans = VIEWS[view], LEANS[view]
    for layer in layers:
        began = time.time()
        hide_for(layer)
        depth = lit(sun, True, 0, lambda: photograph(SHADE, frame, 1, depth=True))
        cover = np.clip(depth["A"], 0, 1)
        rows = even(depth["Z"], cover)[::CELL, ::CELL]
        if layer == "pane":
            shine, _ = seen(lit(sun, True, 0, lambda: photograph(scale, frame, samples)))
            shine = np.where(cover_at(cover, shine.shape)[..., None] > 0, shine, 0)
            save(out, view, layer, scale, frame, np.dstack([shine, np.ones(shine.shape[:2])]), None, rows, leans)
            continue
        if len(leans) == 1:
            sun.data.use_shadow = True
            colour, wide = seen(photograph(scale, frame, samples))
            bare = wide * ~closed(colour, wide) if view == "wing" else wide
            colour = np.where(bare > .5, colour, filled(colour, bare[..., 0]))
            if view == "wing":
                x = np.arange(colour.shape[1]) / colour.shape[1]
                wide = wide * np.clip(np.minimum(x, 1 - x) / .05, 0, 1)[None, :, None]
            save(out, view, layer, scale, frame, np.dstack([colour, wide]), None, rows, leans)
            continue
        colour, wide = seen(lit(sun, False, 0, lambda: photograph(scale, frame, samples)))
        full, _ = seen(lit(sun, False, 0, lambda: photograph(SHADE, frame, samples * 2)))
        shades = []
        for lean in leans:
            some, _ = seen(lit(sun, True, lean, lambda: photograph(SHADE, frame, samples * 2)))
            shade = np.clip(some / np.maximum(full, .01), 0, 1)
            shades.append(opened(shade, cover) if layer in ("writing", "stick", "shins") else filled(shade, cover))
        colour = np.where(wide > .5, colour, filled(colour, wide[..., 0]))
        save(out, view, layer, scale, frame, np.dstack([colour, wide]), shades, rows, leans)
        print(view, layer, round(time.time() - began), "seconds", flush=True)


def relief(out, view, layers, scale, samples):
    """Only the shapes of [layers] again, under the pictures that are there."""
    built(view, out, samples)
    frame = VIEWS[view]
    for layer in layers:
        hide_for(layer)
        depth = photograph(SHADE, frame, 1, depth=True)
        rows = even(depth["Z"], np.clip(depth["A"], 0, 1))[::CELL, ::CELL]
        path = f"{out}/{view}_{layer}.plate"
        was = np.fromfile(path, "<f4")
        step = CELL / SHADE
        c0, r0 = round((was[6] + frame.left) / step), round((was[7] + frame.top) / step)
        wide, tall = int(was[9]), int(was[10])
        was[14:14 + wide * tall] = rows[r0:r0 + tall, c0:c0 + wide].ravel()
        was.astype("<f4").tofile(path)
        print("relief", view, layer, flush=True)


def cover_at(cover, shape):
    grown = distance_transform_edt(cover < .5) < 2
    rows = np.minimum(np.arange(shape[0]) * cover.shape[0] // shape[0], cover.shape[0] - 1)
    columns = np.minimum(np.arange(shape[1]) * cover.shape[1] // shape[1], cover.shape[1] - 1)
    return grown[np.ix_(rows, columns)]


def save(out, view, layer, scale, frame, picture, shades, rows, leans):
    """Cuts the layer down to what is in it, on whole cells, and writes it."""
    there = picture[..., 3] > .004 if layer != "pane" else picture[..., :3].max(-1) > .004
    down, across = np.where(there.any(1))[0], np.where(there.any(0))[0]
    step = CELL / SHADE
    c0, c1 = int(across[0] / scale // step), int(np.ceil((across[-1] + 1) / scale / step))
    r0, r1 = int(down[0] / scale // step), int(np.ceil((down[-1] + 1) / scale / step))
    c1, r1 = min(c1, rows.shape[1] - 1), min(r1, rows.shape[0] - 1)

    def cut(image, k):
        return image[round(r0 * step * k):round(r1 * step * k), round(c0 * step * k):round(c1 * step * k)]

    def picture_of(values):
        return Image.fromarray((np.clip(values, 0, 1) * 255).round().astype("u1"))

    name = f"{out}/{view}_{layer}"
    picture_of(cut(picture, scale)).save(f"{name}.webp", quality=93, method=6, alpha_quality=100, exact=True)
    if shades is not None:
        picture_of(np.vstack([cut(shade, SHADE) for shade in shades])).save(f"{name}_shade.webp", quality=95, method=6)
    ahead = [np.radians(frame.bearing), np.radians(frame.tilt)]
    head = [*frame.eye, *ahead, frame.focal, c0 * step - frame.left, r0 * step - frame.top, step, c1 - c0 + 1, r1 - r0 + 1, len(shades or [0]), leans[0], leans[-1]]
    cells = there_cells(there, scale, step, c0, r0, c1, r1)
    with open(f"{name}.plate", "wb") as file:
        file.write(np.array(head, "<f4").tobytes())
        file.write(rows[r0:r1 + 1, c0:c1 + 1].astype("<f4").tobytes())
        file.write(cells.astype("<f4").tobytes())


def there_cells(there, scale, step, c0, r0, c1, r1):
    """Which cells have anything in them; the others are not drawn."""
    out = np.zeros((r1 - r0, c1 - c0))
    for r in range(r1 - r0):
        for c in range(c1 - c0):
            a, b = round((r0 + r) * step * scale), round((c0 + c) * step * scale)
            out[r, c] = there[max(a - 2, 0):a + round(step * scale) + 2, max(b - 2, 0):b + round(step * scale) + 2].any()
    return out


def paper(out, samples):
    """The light on the chart, laid out flat, for every lean of the plane."""
    scene, sun, sheet = build(out, samples)
    hide("writing", "pane")
    wide, tall = 450, 660
    image = bpy.data.images.new("bake", wide, tall, float_buffer=True, is_data=True)
    tree = sheet.active_material.node_tree
    target = tree.nodes.new("ShaderNodeTexImage")
    target.image = image
    tree.nodes.active = target
    bpy.context.view_layer.objects.active = sheet
    sheet.select_set(True)
    scene.render.bake.margin = 4
    found = []
    for lean in LEANS["seat"]:
        aim(sun, seat.sun_inside(lean))
        bpy.ops.object.bake(type="COMBINED")
        pixels = np.empty(wide * tall * 4, "f4")
        image.pixels.foreach_get(pixels)
        found.append(gaussian_filter(pixels.reshape(tall, wide, 4)[::-1, :, :3], (.8, .8, 0)))
    best = np.percentile(np.stack(found), 99, axis=(0, 1, 2))
    rows = [np.clip(display(f) / display(best), 0, 1) for f in found]
    print("brightest", best)
    Image.fromarray((np.vstack(rows) * 255).round().astype("u1")).save(f"{out}/sheet_shade.webp", quality=95, method=6)


if __name__ == "__main__":
    began = time.time()
    out, job, *rest = sys.argv[1:]
    if job == "all":
        paper(out, 128)
        for view, layers in LAYERS.items():
            take(out, view, layers, 1.0 if view == "lap" else 1.25, int(rest[0]))
    if job == "take":
        take(out, rest[0], rest[1].split(","), float(rest[2]), int(rest[3]))
    if job == "relief":
        relief(out, rest[0], rest[1].split(","), 1, 1)
    if job == "paper":
        paper(out, int(rest[0]))
    if job == "look":
        look(out, rest[0], float(rest[1]), int(rest[2]), [float(k) for k in rest[3:]])
    print("done", round(time.time() - began))
