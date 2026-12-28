"""The depth of the sea on the way: figures in fathoms and lines of equal depth.

depths.py <latitude, longitude, metres as .npy> <out.dart>
Measured depths from ETOPO1 (NOAA), public domain. Only the sea around the
island and along the first part of the course is taken.
"""

import sys

import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from skimage.measure import approximate_polygon, find_contours

from coast import flat

COURSE = np.radians(180 + np.degrees(np.arctan2(1903.8, 1414.6)))
FATHOM = 1.8288


NAMES = ((-4, -25.5, 80, 20, 5), (-31, -6.5, 80, 17, 4.5))


def under_name(x, y):
    """Figures make room for the names, as on any chart."""
    for east, north, bearing, long, tall in NAMES:
        way = np.radians(bearing)
        along = (x - east) * np.sin(way) + (y - north) * np.cos(way)
        across = (x - east) * np.cos(way) - (y - north) * np.sin(way)
        if abs(along) < long and abs(across) < tall:
            return True
    return False


def near_route(x, y, reach, wide):
    ahead = x * np.sin(COURSE) + y * np.cos(COURSE)
    beside = x * np.cos(COURSE) - y * np.sin(COURSE)
    return (np.hypot(x, y) < reach) | ((ahead > 0) & (ahead < 520) & (np.abs(beside) < wide))


if __name__ == "__main__":
    table, out = sys.argv[1:]
    data = np.load(table)
    lats, lons = np.unique(data[:, 0]), np.unique(data[:, 1])
    height = data[:, 2].reshape(len(lats), len(lons))
    x = np.array([flat(lon, 0)[0] for lon in lons])
    y = np.array([flat(-170, lat)[1] for lat in lats])
    gx, gy = np.meshgrid(x, y)

    rng = np.random.default_rng(12)
    places, depths = np.stack([gx, gy], -1).reshape(-1, 2), -height.ravel() / FATHOM
    shore = cKDTree(places[depths < 30]) if (depths < 30).any() else None
    kept = []
    for i in rng.permutation(len(places)):
        px, py = places[i]
        if depths[i] < 40 or under_name(px, py) or not near_route(px, py, 190, 90):
            continue
        if shore is not None and shore.query(places[i])[0] < 5:
            continue
        apart = 11.5 + 5 * (np.hypot(px, py) > 60)
        if any((px - a) ** 2 + (py - b) ** 2 < apart**2 for a, b, _ in kept):
            continue
        kept.append((px, py, depths[i]))

    lines = []
    smooth = gaussian_filter(-height / FATHOM, 1.1)
    for fathoms in (100, 500, 1000, 1500, 2000, 2500, 3000):
        for line in find_contours(smooth, fathoms):
            path = np.stack([np.interp(line[:, 1], range(len(x)), x), np.interp(line[:, 0], range(len(y)), y)], 1)
            path = path[near_route(path[:, 0], path[:, 1], 230, 120)]
            jumps = np.where(np.linalg.norm(np.diff(path, axis=0), axis=1) > 9)[0] + 1
            for part in np.split(path, jumps):
                if len(part) > 9:
                    lines.append(approximate_polygon(part, .5))

    text = "// Written by tool/depths.py; x is east and y is north of Pago Pago.\n\n"
    text += "/// Measured depths: east, north and fathoms, one after the other.\nconst soundings = <double>[\n"
    text += "\n".join(f"  {a:.1f}, {b:.1f}, {c:.0f}," for a, b, c in kept) + "\n];\n\n"
    text += "/// Lines of equal depth.\nconst depthLines = <List<double>>[\n"
    text += "\n".join("  [\n    " + "\n    ".join(f"{a:.1f}, {b:.1f}," for a, b in line) + "\n  ]," for line in lines) + "\n];\n"
    open(out, "w").write(text)
    print(len(kept), "figures", len(lines), "lines", sum(map(len, lines)), "corners")
