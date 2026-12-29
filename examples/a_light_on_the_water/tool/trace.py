"""Path tracing helpers: materials, meshes, light and pictures for the plates.

Everything is in metres in the plane: x right, y forward, z up.
"""

import os

import bpy
import numpy as np

EXPOSURE = 1.75


def display(linear):
    """The same film the sea is exposed on, so both stand in one light."""
    return np.power(1 - np.exp(-np.maximum(linear, 0) * EXPOSURE), 1 / 2.2)


class Shade:
    """A small builder for the nodes of one material."""

    def __init__(self, name):
        self.material = bpy.data.materials.new(name)
        self.material.use_nodes = True
        self.tree = self.material.node_tree
        self.tree.nodes.clear()
        self.out = self.node("ShaderNodeOutputMaterial")
        self.place = self.node("ShaderNodeTexCoord").outputs["Object"]

    def node(self, kind, **settings):
        node = self.tree.nodes.new(kind)
        for key, value in settings.items():
            setattr(node, key, value)
        return node

    def feed(self, node, **values):
        for key, value in values.items():
            socket = node.inputs[int(key[1:])] if key[1:].isdigit() else node.inputs[key.replace("_", " ")]
            if isinstance(value, bpy.types.NodeSocket):
                self.tree.links.new(value, socket)
            else:
                socket.default_value = value
        return node

    def noise(self, scale, detail=4.0, rough=.55, stretch=None):
        place = self.place
        if stretch is not None:
            place = self.feed(self.node("ShaderNodeMapping"), Vector=self.place, Scale=stretch).outputs[0]
        return self.feed(self.node("ShaderNodeTexNoise"), Vector=place, Scale=scale, Detail=detail, Roughness=rough).outputs[0]

    def cells(self, scale):
        return self.feed(self.node("ShaderNodeTexVoronoi", feature="SMOOTH_F1"), Vector=self.place, Scale=scale).outputs[0]

    def ramp(self, value, low, high, a=0.0, b=1.0):
        node = self.node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        return self.feed(node, Value=value, From_Min=low, From_Max=high, To_Min=a, To_Max=b).outputs[0]

    def maths(self, operation, a, b=0.0):
        return self.feed(self.node("ShaderNodeMath", operation=operation), i0=a, i1=b).outputs[0]

    def mixed(self, share, a, b):
        node = self.node("ShaderNodeMix", data_type="RGBA")
        for socket, value in ((node.inputs[0], share), (node.inputs[6], a), (node.inputs[7], b)):
            if isinstance(value, bpy.types.NodeSocket):
                self.tree.links.new(value, socket)
            else:
                socket.default_value = value if np.isscalar(value) else (*value, 1.0)[:4]
        return node.outputs[2]

    def bumps(self, height, strength, distance=.001, onto=None):
        node = self.feed(self.node("ShaderNodeBump"), Height=height, Strength=strength, Distance=distance)
        if onto is not None:
            self.tree.links.new(onto, node.inputs["Normal"])
        return node.outputs[0]

    def edges(self, reach):
        """1 where a surface turns a corner: there the paint wears off."""
        bent = self.feed(self.node("ShaderNodeBevel", samples=6), Radius=reach).outputs[0]
        flat = self.node("ShaderNodeNewGeometry").outputs["Normal"]
        along = self.feed(self.node("ShaderNodeVectorMath", operation="DOT_PRODUCT"), i0=bent, i1=flat)
        return self.maths("SUBTRACT", 1.0, along.outputs["Value"])

    def painted(self, attribute="tone"):
        return self.node("ShaderNodeVertexColor", layer_name=attribute).outputs[0]

    def picture(self, image, linear=False):
        node = self.node("ShaderNodeTexImage", image=image, extension="EXTEND")
        if linear:
            image.colorspace_settings.name = "Non-Color"
        self.feed(node, Vector=self.node("ShaderNodeUVMap").outputs[0])
        return node.outputs[0]

    def surface(self, normal=None, **values):
        main = self.feed(self.node("ShaderNodeBsdfPrincipled"), **values)
        if normal is not None:
            self.tree.links.new(normal, main.inputs["Normal"])
        self.tree.links.new(main.outputs[0], self.out.inputs[0])
        return main


def srgb(*colour):
    return tuple((c / 255) ** 2.2 for c in colour) + (1.0,)


def worn_paint(name, colour, bare=(150, 150, 146), rough=.45, wear=.5, grain=.25, reach=.004):
    """Paint with scuffs, chipped to the metal where hands and boots touch it."""
    s = Shade(name)
    broad, fine = s.noise(9, 5), s.noise(130, 3)
    scratch = s.noise(60, 2, .7, (1, .05, 1))
    colour = np.array(srgb(*colour)[:3])
    paint = s.mixed(s.ramp(broad, .3, .7), tuple(colour * .72), tuple(colour * 1.18))
    chips = s.maths("MULTIPLY", s.ramp(s.edges(reach), .02, .20), s.ramp(s.noise(42, 6, .7), .62 - .3 * wear, .70 - .3 * wear))
    lines = s.maths("MULTIPLY", s.ramp(scratch, .66, .74), .35 * wear)
    bared = s.maths("MAXIMUM", chips, lines)
    s.surface(
        s.bumps(fine, grain, .0006),
        Base_Color=s.mixed(bared, paint, srgb(*bare)),
        Metallic=s.maths("MULTIPLY", bared, .85),
        Roughness=s.maths("ADD", s.ramp(broad, .25, .75, rough - .10, rough + .14), s.maths("MULTIPLY", bared, -.08)),
    )
    return s.material


def leather(name, colour, rough=.52, scale=520):
    s = Shade(name)
    grain = s.cells(scale)
    broad = s.noise(14, 4)
    colour = np.array(srgb(*colour)[:3])
    worn = s.maths("MULTIPLY", s.ramp(s.edges(.012), .01, .14), s.ramp(s.noise(24, 5, .65), .42, .62))
    s.surface(
        s.bumps(s.noise(30, 3), .35, .003, s.bumps(grain, .55, .0007)),
        Base_Color=s.mixed(worn, s.mixed(broad, tuple(colour * .7), tuple(colour * 1.4)), tuple(colour * 3.2 + .012)),
        Roughness=s.maths("SUBTRACT", s.ramp(broad, .3, .7, rough - .06, rough + .12), s.maths("MULTIPLY", worn, .16)),
    )
    return s.material


def metal(name, colour, rough=.32, brushed=None, dirt=.55):
    s = Shade(name)
    spots = s.noise(70, 5, .65)
    grain = s.noise(300, 2, .5, brushed or (1, 1, 1))
    colour = np.array(srgb(*colour)[:3])
    s.surface(
        s.bumps(grain, .12, .0003),
        Base_Color=s.mixed(s.ramp(spots, .35, .75), tuple(colour), tuple(colour * (1 - dirt))),
        Metallic=1.0,
        Roughness=s.ramp(spots, .3, .8, rough - .08, rough + .4 * dirt),
    )
    return s.material


def cloth(name, colour, weave=1500, tone=None):
    s = Shade(name)
    threads = s.maths("ADD", s.noise(weave, 2, .5, (1, .12, .12)), s.noise(weave, 2, .5, (.12, 1, 1)))
    colour = np.array(srgb(*colour)[:3])
    broad = s.noise(18, 6, .6)
    s.surface(
        s.bumps(threads, .35, .0008, s.bumps(s.noise(38, 5), .38, .006)),
        Base_Color=s.mixed(s.ramp(broad, .3, .7), tuple(colour * .78), tuple(colour * 1.15)),
        Roughness=.92, Sheen_Weight=.35, Sheen_Roughness=.5,
    )
    return s.material


def skin(name):
    """Colour from the mesh, light that goes in a little, pores and fine lines."""
    s = Shade(name)
    pores = s.cells(1500)
    lines = s.noise(420, 4, .6)
    main = s.surface(
        s.bumps(lines, .55, .0007, s.bumps(pores, .45, .0005, s.bumps(s.noise(120, 5, .6), .30, .0016))),
        Base_Color=s.painted(), Roughness=s.ramp(s.noise(190, 3), .3, .7, .50, .70),
        Subsurface_Weight=.55, Subsurface_Scale=.0040, Specular_IOR_Level=.36,
    )
    main.inputs["Subsurface Radius"].default_value = (1.0, .32, .14)
    return s.material


def nails(name):
    s = Shade(name)
    s.surface(Base_Color=s.painted(), Roughness=.30, Coat_Weight=.4, Coat_Roughness=.12, Subsurface_Weight=.3, Subsurface_Scale=.002)
    return s.material


def folded(name):
    """White paper that lets a little of the sun through."""
    s = Shade(name)
    creased = s.bumps(s.noise(26, 5, .62), .16, .004, s.bumps(s.noise(600, 2), .12, .0003))
    front = s.feed(s.node("ShaderNodeBsdfDiffuse"), Color=(.8, .8, .8, 1), Normal=creased)
    through = s.feed(s.node("ShaderNodeBsdfTranslucent"), Color=(.8, .78, .72, 1), Normal=creased)
    both = s.feed(s.node("ShaderNodeMixShader"), i0=.22, i1=front.outputs[0], i2=through.outputs[0])
    s.tree.links.new(both.outputs[0], s.out.inputs[0])
    return s.material


def plain(name, colour, rough=.5, metallic=0.0, coat=0.0, **more):
    s = Shade(name)
    s.surface(Base_Color=srgb(*colour), Roughness=rough, Metallic=metallic, Coat_Weight=coat, Coat_Roughness=.08, **more)
    return s.material


def printed(name, image, rough=.55):
    s = Shade(name)
    s.surface(Base_Color=s.picture(image), Roughness=rough)
    return s.material


def solid(name, points, faces, material, layer, uv=None, tone=None, sharp=False, bevel=None):
    """A mesh in the scene; it is seen only in the plate of its [layer]."""
    points, faces = np.asarray(points, "f4"), np.asarray(faces, "i4")
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", points.ravel())
    corners = faces.shape[1]
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(len(faces), dtype="i4") * corners)
    mesh.polygons.foreach_set("use_smooth", np.full(len(faces), not sharp))
    mesh.update(calc_edges=True)
    mesh.validate()
    if uv is not None:
        spots = np.broadcast_to(np.asarray(uv, "f4"), (len(points), 2))[faces.ravel()] * (1, -1) + (0, 1)
        mesh.uv_layers.new(name="uv").data.foreach_set("uv", spots.astype("f4").ravel())
    if tone is not None:
        layer_ = mesh.color_attributes.new("tone", "FLOAT_COLOR", "POINT")
        layer_.data.foreach_set("color", np.hstack([tone, np.ones((len(points), 1))]).astype("f4").ravel())
    mesh.materials.append(material)
    thing = bpy.data.objects.new(name, mesh)
    thing["layer"] = layer
    bpy.context.scene.collection.objects.link(thing)
    if bevel:
        weld = thing.modifiers.new("weld", "WELD")
        weld.merge_threshold = 1e-5
        round_ = thing.modifiers.new("bevel", "BEVEL")
        round_.width, round_.segments, round_.limit_method = bevel, 3, "ANGLE"
        round_.angle_limit = np.radians(40)
        mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    return thing


def graphics_card():
    """Turns on the card if there is one this can trace on and `TRACE_ON=card`
    asks for it: a card that also draws a desktop can hang on a large picture."""
    if os.environ.get("TRACE_ON") != "card":
        return False
    settings = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "METAL", "ONEAPI"):
        try:
            settings.compute_device_type = kind
        except TypeError:
            continue
        settings.get_devices()
        cards = [device for device in settings.devices if device.type == kind]
        for device in settings.devices:
            device.use = device.type == kind
        if cards:
            print("tracing on", cards[0].name)
            return True
    return False


def stage(samples, threads=8):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles = scene.cycles
    cycles.device, cycles.samples = "GPU" if graphics_card() else "CPU", samples
    cycles.use_denoising, cycles.denoiser = True, "OPENIMAGEDENOISE"
    cycles.use_adaptive_sampling, cycles.adaptive_threshold = True, .02
    cycles.max_bounces, cycles.transparent_max_bounces = 6, 8
    cycles.caustics_reflective = cycles.caustics_refractive = False
    cycles.sample_clamp_indirect = 4
    scene.render.threads_mode, scene.render.threads = "FIXED", threads
    scene.render.film_transparent = True
    scene.render.use_persistent_data = True
    scene.view_settings.view_transform = "Raw"
    scene.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"
    return scene


def sky(zenith, horizon, sea, strength=1.0):
    """What stands around the plane: air above, water below."""
    world = bpy.data.worlds.new("air")
    bpy.context.scene.world = world
    world.use_nodes = True
    tree = world.node_tree
    tree.nodes.clear()
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    stops = [(0, sea), (.47, tuple(np.array(sea) * 2.2)), (.499, horizon), (.56, tuple(np.array(horizon) * .8 + np.array(zenith) * .2)), (1, zenith)]
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0, 1
    while len(ramp.color_ramp.elements) < len(stops):
        ramp.color_ramp.elements.new(.5)
    for element, (at, colour) in zip(ramp.color_ramp.elements, stops):
        element.position, element.color = at, (*colour, 1)
    split = tree.nodes.new("ShaderNodeSeparateXYZ")
    half = tree.nodes.new("ShaderNodeMath")
    half.operation, half.inputs[1].default_value, half.inputs[2].default_value = "MULTIPLY_ADD", .5, .5
    back, out = tree.nodes.new("ShaderNodeBackground"), tree.nodes.new("ShaderNodeOutputWorld")
    back.inputs[1].default_value = strength
    tree.links.new(tree.nodes.new("ShaderNodeTexCoord").outputs["Generated"], split.inputs[0])
    tree.links.new(split.outputs[2], half.inputs[0])
    tree.links.new(half.outputs[0], ramp.inputs[0])
    tree.links.new(ramp.outputs[0], back.inputs[0])
    tree.links.new(back.outputs[0], out.inputs[0])


def sunlight(colour, power, wide):
    lamp = bpy.data.lights.new("sun", "SUN")
    lamp.color, lamp.energy, lamp.angle = colour, power, np.radians(wide)
    thing = bpy.data.objects.new("sun", lamp)
    bpy.context.scene.collection.objects.link(thing)
    return thing


def glow(place, towards, colour, power, wide=.45, tall=.16):
    """The light the dials give at night."""
    from mathutils import Vector
    lamp = bpy.data.lights.new("glow", "AREA")
    lamp.shape, lamp.size, lamp.size_y = "RECTANGLE", wide, tall
    lamp.color, lamp.energy = colour, power
    thing = bpy.data.objects.new("glow", lamp)
    thing.location = place
    thing.rotation_euler = Vector(np.subtract(place, towards)).to_track_quat("Z", "Y").to_euler()
    thing.visible_camera = False
    bpy.context.scene.collection.objects.link(thing)


def aim(sun, way):
    from mathutils import Vector
    sun.rotation_mode = "QUATERNION"
    sun.rotation_quaternion = Vector(way).to_track_quat("Z", "Y")


class Frame:
    """The picture a plate is taken in: a lens of the talk with room around it."""

    def __init__(self, eye, bearing, tilt, field, left, top, right, bottom, focus, pupil):
        self.eye, self.bearing, self.tilt = np.array(eye, float), bearing, tilt
        self.focal = 540 / np.tan(np.radians(field / 2))
        self.left, self.top, self.right, self.bottom = left, top, right, bottom
        self.focus, self.pupil = focus, pupil

    def camera(self, scale):
        scene = bpy.context.scene
        wide, tall = self.left + self.right, self.top + self.bottom
        data = bpy.data.cameras.new("lens")
        data.sensor_fit, data.sensor_width = "HORIZONTAL", 36
        data.lens = self.focal / wide * 36
        data.shift_x = (wide / 2 - self.left) / wide
        data.shift_y = (self.top - tall / 2) / wide
        data.clip_start, data.clip_end = .01, 100
        data.dof.use_dof = self.pupil > 0
        data.dof.focus_distance = self.focus
        data.dof.aperture_fstop = data.lens / max(self.pupil * 1000, 1e-3)
        thing = bpy.data.objects.new("lens", data)
        thing.location = self.eye
        thing.rotation_euler = (np.radians(90 + self.tilt), 0, -np.radians(self.bearing))
        scene.collection.objects.link(thing)
        scene.camera = thing
        scene.render.resolution_x, scene.render.resolution_y = round(wide * scale), round(tall * scale)
        scene.render.resolution_percentage = 100
        return thing


def only(layer):
    """Shows [layer] to the lens; everything else still throws its shadow."""
    for thing in bpy.context.scene.objects:
        if thing.type == "MESH":
            thing.visible_camera = thing.get("layer") == layer


def photograph(scale, frame, samples=None, depth=False):
    """Renders and gives back colour, cover and, if asked for, depth."""
    import tempfile
    scene = bpy.context.scene
    camera = frame.camera(scale)
    if samples:
        scene.cycles.samples = samples
    view = scene.view_layers[0]
    view.use_pass_z = depth
    if depth:
        camera.data.dof.use_dof = False
        scene.cycles.use_denoising = False
    path = os.path.join(tempfile.mkdtemp(), "shot.exr")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = load(path)
    if depth:
        scene.cycles.use_denoising = True
    bpy.data.objects.remove(camera)
    return image


def load(path):
    import OpenEXR
    with OpenEXR.File(path, separate_channels=True) as file:
        found = {name.split(".")[-1]: np.array(channel.pixels, "f4") for name, channel in file.channels().items() if "Noisy" not in name and "Denoising" not in name}
    return found
