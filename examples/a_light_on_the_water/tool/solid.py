"""Solids: building them, baking light into them and writing them for the talk.

A model is baked once. Its triangles are cut into a binary space partition, so
the talk can draw them back to front from any side without a depth buffer.
"""

import struct

import numpy as np
from trimesh import Trimesh
from trimesh.ray.ray_pyembree import RayMeshIntersector

PAINT, METAL, RUBBER, GLASS, PROP, CLOTH, SKIN, PAPER, BRASS, DIAL = range(10)
TWO_SIDED = (GLASS, PROP)


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


class Model:
    def __init__(self, stacked=False):
        """With [stacked] every part is drawn over the parts added before it."""
        self.parts = []
        self.stacked = stacked
        self.layer = 0
        self.layers = []

    def add(self, points, faces, uv=(0.0, 0.0), material=PAINT, normals=None, bake=True):
        points = np.asarray(points, float)
        faces = np.asarray(faces, int)
        a, b, c = (points[faces[:, i]] for i in range(3))
        keep = np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-10
        faces = faces[keep]
        if normals is None:
            normals = smooth(points, faces)
        uv = np.broadcast_to(np.asarray(uv, float), (len(points), 2)).copy()
        self.parts.append((points, unit(normals), uv, np.full(len(points), material), faces, bake))
        self.layers.append(np.full(len(faces), self.layer))
        self.layer += self.stacked

    def mirrored(self, points, faces, uv=(0.0, 0.0), material=PAINT, normals=None):
        self.add(points, faces, uv, material, normals)
        flip = (-1.0, 1.0, 1.0)
        other = None if normals is None else np.asarray(normals) * flip
        self.add(np.asarray(points) * flip, np.asarray(faces)[:, ::-1], uv, material, other)

    def joined(self):
        points, normals, uv, material, faces, solid, at = [], [], [], [], [], [], 0
        for p, n, t, m, f, bake in self.parts:
            points.append(p), normals.append(n), uv.append(t), material.append(m)
            faces.append(f + at)
            solid.append(np.full(len(f), bake and m[0] not in TWO_SIDED))
            at += len(p)
        return tuple(map(np.concatenate, (points, normals, uv, material, faces, solid)))


def smooth(points, faces):
    a, b, c = (points[faces[:, i]] for i in range(3))
    flat = np.cross(b - a, c - a)
    normals = np.zeros_like(points)
    for i in range(3):
        np.add.at(normals, faces[:, i], flat)
    _, same = np.unique(np.round(points, 6), axis=0, return_inverse=True)
    same = same.ravel()
    shared = np.zeros((same.max() + 1, 3))
    np.add.at(shared, same, normals)
    return unit(shared[same])


def flat(points, faces):
    """The same faces with corners of their own, so every edge is sharp."""
    points, faces = np.asarray(points, float), np.asarray(faces, int)
    return points[faces].reshape(-1, 3), np.arange(len(faces) * 3).reshape(-1, 3)


def grid(rows, columns, wrap=False):
    """Triangles over rows of points; [wrap] joins the last column to the first."""
    faces = []
    for r in range(rows - 1):
        for c in range(columns if wrap else columns - 1):
            a, b = r * columns + c, r * columns + (c + 1) % columns
            faces += [(a, b, b + columns), (a, b + columns, a + columns)]
    return np.array(faces)


def outward(points, faces):
    a, b, c = (np.asarray(points)[faces[:, i]] for i in range(3))
    return faces if np.einsum("ij,ij->i", a, np.cross(b, c)).sum() > 0 else faces[:, ::-1]


def loft(sections, caps=True):
    """A closed skin over rings of equally many points."""
    sections = np.asarray(sections, float)
    rows, columns = sections.shape[:2]
    points, faces = sections.reshape(-1, 3), grid(rows, columns, wrap=True)
    if caps:
        middle = sections[[0, -1]].mean(axis=1)
        first, last = len(points), len(points) + 1
        points = np.vstack([points, middle])
        for c in range(columns):
            d = (c + 1) % columns
            faces = np.vstack([faces, [(first, d, c), (last, (rows - 1) * columns + c, (rows - 1) * columns + d)]])
    centred = points - points.mean(axis=0)
    return points, outward(centred, faces)


def frames(path):
    """A direction and two sides at every point of a path."""
    path = np.asarray(path, float)
    along = unit(np.gradient(path, axis=0))
    up = np.array([0.0, 0, 1]) if abs(along[0][2]) < 0.9 else np.array([1.0, 0, 0])
    side = unit(np.cross(along[0], up))
    sides = []
    for d in along:
        side = unit(side - d * np.dot(side, d))
        sides.append(side)
    sides = np.array(sides)
    return along, sides, np.cross(sides, along)


def tube(path, radius, around=10, squash=1.0):
    path = np.asarray(path, float)
    _, side, up = frames(path)
    radius = np.broadcast_to(np.asarray(radius, float), len(path))
    turn = np.linspace(0, 2 * np.pi, around, endpoint=False)
    rings = [p + r * (np.outer(np.cos(turn), s) + squash * np.outer(np.sin(turn), u))
             for p, r, s, u in zip(path, radius, side, up)]
    return loft(rings)


def bar(path, wide, thick, side, bevel=0.25):
    """A strip of rounded rectangular section whose width lies along [side]."""
    path = np.asarray(path, float)
    along, _, _ = frames(path)
    b = bevel
    shape = np.array([(-1, -1 + b), (-1 + b, -1), (1 - b, -1), (1, -1 + b), (1, 1 - b), (1 - b, 1), (-1 + b, 1), (-1, 1 - b)])
    rings = []
    for p, d in zip(path, along):
        s = unit(np.asarray(side) - d * np.dot(side, d))
        u = np.cross(s, d)
        rings.append(p + shape[:, :1] * wide / 2 * s + shape[:, 1:] * thick / 2 * u)
    points, faces = loft(rings)
    return flat(points, faces)


def turned(profile, centre, axis, around=32, start=0.0):
    """A profile of (along, radius) pairs turned around an axis."""
    axis = unit(axis)
    side = unit(np.cross(axis, [0.0, 0.31, 0.95]))
    up = np.cross(axis, side)
    turn = start + np.linspace(0, 2 * np.pi, around, endpoint=False)
    ring = np.outer(np.cos(turn), side) + np.outer(np.sin(turn), up)
    return loft([np.asarray(centre) + axis * a + ring * max(r, 1e-5) for a, r in profile])


def box(low, high):
    x, y, z = zip(low, high)
    points = np.array([(a, b, c) for a in x for b in y for c in z], float)
    faces = np.array([(0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1),
                      (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)])
    return flat(points, faces)


def directions(count, seed=7):
    spin = np.random.default_rng(seed).random() * 2 * np.pi
    i = np.arange(count) + 0.5
    z = np.sqrt(1 - i / count)
    a = np.pi * (1 + 5**0.5) * i + spin
    return np.stack([np.cos(a) * np.sqrt(1 - z * z), np.sin(a) * np.sqrt(1 - z * z), z], 1)


def bake(model, sun, reach=2.5, rays=160, spread=0.035):
    """How much of the sky and of the sun reaches every corner."""
    points, normals, uv, material, faces, solid = model.joined()
    world = RayMeshIntersector(Trimesh(points, faces[solid], process=False))
    local = directions(rays)
    helper = np.where(np.abs(normals[:, 2:]) < 0.9, [[0.0, 0, 1]], [[1.0, 0, 0]])
    side = unit(np.cross(normals, helper))
    up = np.cross(normals, side)
    start = points + normals * 0.004

    def free(ways, limit):
        origins = np.repeat(start, ways.shape[1], axis=0)
        flat_ways = ways.reshape(-1, 3)
        hit, ray = world.intersects_id(origins, flat_ways, multiple_hits=False, return_locations=False)
        open_ = np.ones(len(origins))
        if limit is None:
            open_[ray] = 0
        else:
            triangles = points[faces[solid][hit]]
            n = np.cross(triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0])
            t = np.einsum("ij,ij->i", triangles[:, 0] - origins[ray], n) / np.einsum("ij,ij->i", flat_ways[ray], n)
            open_[ray] = np.clip(t / limit, 0, 1) ** 0.7
        return open_.reshape(ways.shape[:2])

    around = (local[None, :, :1] * side[:, None] + local[None, :, 1:2] * up[:, None] + local[None, :, 2:] * normals[:, None])
    sky = free(around, reach).mean(axis=1)
    sun = unit(sun)
    jitter = np.random.default_rng(3).normal(size=(24, 3)) * spread
    lit = free(np.broadcast_to(unit(sun + jitter), (len(points), 24, 3)), None).mean(axis=1)
    return points, normals, uv, material, faces, sky, lit, np.concatenate(model.layers)


def neighbours(points, faces, two_sided):
    """The face across every edge: -1 for none that matters, -2 for an open edge."""
    _, same = np.unique(np.round(points, 5), axis=0, return_inverse=True)
    welded = same.ravel()[faces]
    across = np.full(faces.shape, -2)
    seen = {}
    for f, corners in enumerate(welded):
        for i in range(3):
            a, b = corners[i], corners[(i + 1) % 3]
            other = seen.pop((b, a), None)
            if other is None:
                seen[(a, b)] = (f, i)
                continue
            across[f, i] = other[0]
            across[other] = f
    across[two_sided] = np.where(across[two_sided] == -2, -2, -1)
    return across


def partition(points, normals, uv, material, faces, sky, lit, layers, **how):
    corners = np.hstack([points, normals, uv, sky[:, None], lit[:, None], material[:, None]])[faces]
    across = neighbours(points, faces, np.isin(material[faces[:, 0]], TWO_SIDED))
    return cut_up(corners, across, layers, **how)


# A sliver within the slack of a plane can still stand upright on it, and then
# that plane does not tell from which side it can be seen.
UPRIGHT = .9


def cut_up(corners, across, layers, slack=2e-4, tries=24, mend=6, seed=1):
    """Cuts the triangles into a tree that can be walked back to front. Every
    layer is a tree of its own, drawn over the layers before it. A corner is a
    place, whatever goes with it, and its material."""
    rng = np.random.default_rng(seed)
    nodes, triangles, edges = [], [], []

    def planes_of(t):
        n = np.cross(t[..., 1, :3] - t[..., 0, :3], t[..., 2, :3] - t[..., 0, :3])
        n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12)
        return np.concatenate([n, -(n * t[..., 0, :3]).sum(-1, keepdims=True)], -1)

    whole = planes_of(corners)

    def sides(items, plane):
        d = items[..., :3] @ plane[:3] + plane[3]
        return np.where(np.abs(d) < slack, 0.0, d)

    def cut(items, labels, d):
        halves = []
        for sign in (1, -1):
            kept, names = [], []
            for t, l, e in zip(items, labels, d):
                ring = []
                for i in range(3):
                    j = (i + 1) % 3
                    a, b = e[i] * sign, e[j] * sign
                    if a >= 0:
                        ring.append((t[i], l[i] if b >= 0 or a > 0 else -1))
                    if a * b < 0:
                        ring.append((t[i] + (t[j] - t[i]) * (a / (a - b)), -1 if a > 0 else l[i]))
                last = len(ring) - 2
                for k in range(1, len(ring) - 1):
                    kept.append([ring[0][0], ring[k][0], ring[k + 1][0]])
                    names.append([ring[0][1] if k == 1 else -1, ring[k][1], ring[-1][1] if k == last else -1])
            halves += [np.array(kept).reshape(-1, *corners.shape[1:]), np.array(names, int).reshape(-1, 3)]
        return halves

    def gaps(items):
        """Planes between the parts, which cut fewer triangles than their own."""
        low, high = items[..., :3].min(axis=1), items[..., :3].max(axis=1)
        for axis in range(3):
            for share in (.2, .35, .5, .65, .8):
                plane = np.zeros(4)
                plane[axis], plane[3] = 1, -np.quantile((low[:, axis] + high[:, axis]) / 2, share) - 3.1e-4
                yield plane

    stack = []
    above = None
    names = np.unique(layers)
    for i, name in enumerate(names):
        mine = layers == name
        if i == len(names) - 1:
            stack.append((corners[mine], across[mine], above, 1))
            break
        nodes.append([np.array([0, 0, 0, 1.0]), -1, -1, 0, 0, 0, 0])
        if above is not None:
            nodes[above][1] = len(nodes) - 1
        above = len(nodes) - 1
        stack.append((corners[mine], across[mine], above, 2))
    while stack:
        items, labels, parent, side = stack.pop()
        if not len(items):
            continue
        best = None
        own = [planes_of(items[i]) for i in rng.choice(len(items), min(len(items), tries), replace=False)]
        for plane in own + (list(gaps(items)) if len(items) > 40 else []):
            d = sides(items, plane)
            low, high = d.min(axis=1), d.max(axis=1)
            torn = int(((low < 0) & (high > 0)).sum())
            if (low >= 0).all() and (high > 0).all() or (high <= 0).all() and (low < 0).all():
                continue
            lean = abs(int((low >= 0).sum()) - int((high <= 0).sum()))
            if best is None or torn * mend + lean < best[0]:
                best = (torn * mend + lean, plane, d, low, high)
        _, plane, d, low, high = best
        on = (low == 0) & (high == 0)
        front, back = (high > 0) & (low >= 0), (low < 0) & (high <= 0)
        torn = (low < 0) & (high > 0)
        more_front, names_front, more_back, names_back = cut(items[torn], labels[torn], d[torn])
        index = len(nodes)
        mine = items[on]
        lies = planes_of(mine)[:, :3] @ plane[:3]
        facing = lies > 0
        both = np.isin(mine[:, 0, -1], TWO_SIDED) | (np.abs(lies) < UPRIGHT)
        order = np.argsort(np.where(both, 2, np.where(facing, 0, 1)), kind="stable")
        nodes.append([plane, -1, -1, len(triangles), int((facing & ~both).sum()), int((~facing & ~both).sum()), int(both.sum())])
        triangles.extend(mine[order])
        edges.extend(labels[on][order])
        if parent is not None:
            nodes[parent][side] = index
        stack.append((np.concatenate([items[front], more_front]), np.concatenate([labels[front], names_front]), index, 1))
        stack.append((np.concatenate([items[back], more_back]), np.concatenate([labels[back], names_back]), index, 2))
    return nodes, np.array(triangles), np.array(edges), whole


def write(path, nodes, triangles, edges, whole):
    corners = triangles.reshape(-1, triangles.shape[-1])
    _, first, index = np.unique(np.round(corners, 5), axis=0, return_index=True, return_inverse=True)
    vertices = corners[first]
    with open(path, "wb") as file:
        file.write(struct.pack("<4I", len(vertices), len(triangles), len(nodes), len(whole)))
        file.write(vertices.astype("<f4").tobytes())
        file.write(np.array([n[0] for n in nodes], "<f4").tobytes())
        file.write(np.array([n[1:] for n in nodes], "<i4").tobytes())
        file.write(index.ravel().astype("<i4").tobytes())
        file.write(edges.astype("<i4").tobytes())
        file.write(whole.astype("<f4").tobytes())
    print(path, len(vertices), "corners", len(triangles), "triangles", len(nodes), "cuts")
