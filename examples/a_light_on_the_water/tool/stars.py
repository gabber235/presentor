"""Writes the stars that stood over the sea on the evening of the search.

Reads the Yale Bright Star Catalogue (bsc5.dat.gz, public) and works out where
its stars stood at 10:15 UTC on 22 December 1978, seen from 31 south, 170.35
east. Bearings are counted from the nose of the plane in the film."""

import gzip
import sys

import numpy as np

LATITUDE, LONGITUDE = np.radians(-31.0), 170.35
JULIAN = 2443864.5 + 10.25 / 24
NOSE = 319.0
FAINTEST = 5.6

rows = []
for line in gzip.open(sys.argv[1], "rt", encoding="latin-1"):
    if not line[75:83].strip():
        continue
    ra = (int(line[75:77]) + int(line[77:79]) / 60 + float(line[79:83]) / 3600) * 15
    dec = (int(line[84:86]) + int(line[86:88]) / 60 + int(line[88:90]) / 3600) * (-1 if line[83] == "-" else 1)
    tint = line[109:114].strip()
    rows.append((ra, dec, float(line[102:107]), float(tint) if tint else .5))
ra, dec, bright, tint = np.array(rows).T
sidereal = 280.46061837 + 360.98564736629 * (JULIAN - 2451545.0) + LONGITUDE
hour, dec = np.radians(sidereal - ra), np.radians(dec)
north = np.sin(dec) * np.cos(LATITUDE) - np.cos(dec) * np.sin(LATITUDE) * np.cos(hour)
east = -np.cos(dec) * np.sin(hour)
high = np.degrees(np.arcsin(np.sin(dec) * np.sin(LATITUDE) + np.cos(dec) * np.cos(LATITUDE) * np.cos(hour)))
bearing = (np.degrees(np.arctan2(east, north)) - NOSE + 180) % 360 - 180
keep = (bright < FAINTEST) & (high > -.5) & (high < 48) & (np.abs(bearing) < 62)
order = np.argsort(bright[keep])
stars = np.stack([bearing, high, bright, tint], 1)[keep][order]
with open(sys.argv[2], "w") as out:
    out.write("/// The stars over the sea on the evening of the search, from the Yale Bright\n/// Star Catalogue: bearing from the nose and height in hundredths of a degree,\n/// brightness in hundredths of a magnitude and colour in hundredths of B-V.\n/// Written by `tool/stars.py`.\nconst brightStars = <int>[\n")
    for star in stars:
        out.write("  " + ", ".join(str(int(round(v * 100))) for v in star) + ", //\n")
    out.write("];\n")
print(len(stars), "stars; sidereal hour", (sidereal % 360) / 15)
print(np.round(stars[:12], 1))
