"""The coasts of the two islands, from public domain outlines.

coast.py <census county file> <natural earth land file> <out.dart>
Tutuila: US Census Bureau, cartographic boundaries 2022. Norfolk Island:
Natural Earth, 1:10m land.
"""

import sys

import shapefile
from shapely.geometry import box, shape
from shapely.ops import unary_union

UNIT = 1.6
MIDDLE = (-170.70, -14.30)
SQUEEZE = 0.9291


def flat(lon, lat):
    lon = lon - 360 if lon > 0 else lon
    return (lon - MIDDLE[0]) * SQUEEZE * 60 * UNIT, (lat - MIDDLE[1]) * 60 * UNIT


def island(file, area):
    found = []
    for item in shapefile.Reader(file).iterShapes():
        whole = shape(item.__geo_interface__)
        found += [part for part in getattr(whole, "geoms", [whole]) if box(*area).contains(part)]
    return unary_union(found)


def rings(land, reach=0.0, fine=0.05):
    grown = land.buffer(reach).simplify(fine)
    return [part.exterior.coords[:-1] for part in getattr(grown, "geoms", [grown])]


def dart(name, note, shapes):
    lists = []
    for ring in shapes:
        lists.append("  [\n    " + "\n    ".join(f"{x:.2f}, {y:.2f}," for x, y in ring) + "\n  ],")
    return f"/// {note}\nconst {name} = <List<double>>[\n" + "\n".join(lists) + "\n];\n"


if __name__ == "__main__":
    county, land, out = sys.argv[1:]
    from shapely.ops import transform

    samoa = transform(lambda x, y: tuple(zip(*(flat(a, b) for a, b in zip(x, y)))), island(county, (-170.87, -14.4, -170.5, -14.2)).buffer(1e-5))
    norfolk = transform(lambda x, y: tuple(zip(*(flat(a, b) for a, b in zip(x, y)))), island(land, (167.8, -29.3, 168.1, -28.9)))
    text = "// Written by tool/coast.py; x is east and y is north of Pago Pago.\n\n"
    text += dart("samoaCoast", "The coast of Tutuila, American Samoa.", rings(samoa, 0, .03))
    for i, reach in enumerate((1.3, 3.2, 6.4)):
        text += "\n" + dart(f"samoaDepth{i + 1}", "A line of equal depth around it, drawn, not measured.", rings(samoa, reach, .12))
    text += "\n" + dart("norfolkCoast", "The coast of Norfolk Island.", rings(norfolk, 0, .02))
    open(out, "w").write(text)
    print(samoa.bounds, norfolk.bounds, norfolk.centroid)
