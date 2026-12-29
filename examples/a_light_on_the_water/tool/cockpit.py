"""The faces of the dials, and where the direction finder stands."""

import numpy as np

from solid import grid, smooth, unit


def disc(model, centre, out, up, reach, uv_box, finish, rings=3, around=48, dome=0.0):
    """A round face that carries a picture."""
    out, up = unit(out), unit(up)
    right = np.cross(up, out)
    points, uv = [], []
    u0, v0, side = uv_box
    for r in np.linspace(0, 1, rings):
        for a in np.linspace(0, 2 * np.pi, around, endpoint=False):
            x, y = r * np.cos(a), r * np.sin(a)
            points.append(np.asarray(centre) + right * x * reach + up * y * reach + out * dome * (1 - r * r))
            uv.append((u0 + side * (.5 + .497 * x), v0 + side * (.5 - .497 * y)))
    points = np.array(points)
    faces = grid(rings, around, wrap=True)
    if smooth(points, faces)[around] @ out < 0:
        faces = faces[:, ::-1]
    model.add(points, faces, np.array(uv), finish)


POD = np.array([.150, -.480, .776])
POD_OUT = unit([0, -.80, .60])
POD_UP = unit(np.cross(POD_OUT, [1, 0, 0]))
POD_UP = POD_UP if POD_UP[2] > 0 else -POD_UP
POD_REACH = .050


# How far the hands of the two fuel gauges are from the top, in degrees. The
# scale goes from -120, empty, to 120. By day about a third is left; in the
# night of the search next to nothing.
FUEL = {4: -38, 5: -29, 6: -111, 7: -116}


def gauge(d, x, y, side, kind):
    """A dial nobody can read a number from: marks, a coloured arc, a hand."""
    m, r = side / 2, side * .485
    d.ellipse([x, y, x + side, y + side], fill=(23, 25, 28))
    mark = (214, 210, 192)

    def ray(turn, a, b, wide, colour=mark):
        s, c = np.sin(turn), -np.cos(turn)
        d.line([x + m + s * r * a, y + m + c * r * a, x + m + s * r * b, y + m + c * r * b], fill=colour, width=wide)

    if kind == "finder":
        for i in range(72):
            big = i % 6 == 0
            ray(i * np.pi / 36, .97, .80 if big else .89, 9 if big else 4)
        s = side / 2
        d.polygon([(x + s - 20, y + side * .115), (x + s + 20, y + side * .115), (x + s, y + side * .165)], fill=(214, 96, 40))
        d.ellipse([x + m - r * .56, y + m - r * .56, x + m + r * .56, y + m + r * .56], outline=(70, 74, 78), width=4)
        return
    if kind in FUEL:
        for i in range(9):
            big = i % 4 == 0
            ray(np.radians(-120 + 30 * i), .92, .70 if big else .80, 15 if big else 8)
        d.arc([x + side * .055, y + side * .055, x + side * .945, y + side * .945], 147, 164, fill=(186, 52, 34), width=int(side * .045))
        ray(np.radians(FUEL[kind]), -.20, .80, 15)
        d.ellipse([x + m - 34, y + m - 34, x + m + 34, y + m + 34], fill=(60, 62, 64))
        return
    if kind == 0:
        d.pieslice([x + 8, y + 8, x + side - 8, y + side - 8], 180, 360, fill=(84, 132, 160))
        d.pieslice([x + 8, y + 8, x + side - 8, y + side - 8], 0, 180, fill=(92, 66, 44))
        d.line([x + 8, y + m, x + side - 8, y + m], fill=mark, width=5)
        d.line([x + m - r * .5, y + m, x + m - r * .15, y + m, x + m, y + m + r * .14, x + m + r * .15, y + m, x + m + r * .5, y + m], fill=(236, 150, 50), width=8)
        return
    if kind == 2:
        d.arc([x + side * .10, y + side * .10, x + side * .90, y + side * .90], 150, 290, fill=(70, 140, 84), width=int(side * .045))
    for i in range(0, 60 if kind != 3 else 36):
        turn = i / (60 if kind != 3 else 36) * 2 * np.pi
        big = i % 5 == 0 if kind != 3 else i % 3 == 0
        ray(turn, .93, .78 if big else .86, 6 if big else 3)
    ray({1: 2.2, 2: 3.9, 3: 1.1}[kind], -.18, .74, 9)
    if kind == 1:
        ray(5.1, -.1, .46, 12)
    d.ellipse([x + m - 12, y + m - 12, x + m + 12, y + m + 12], fill=(60, 62, 64))
