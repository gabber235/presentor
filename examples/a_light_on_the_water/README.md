# A Light on the Water

One night in December 1978 a pilot in a small crop duster is nearly out of
fuel over the South Pacific and sees a light. This is the opening of a talk
that tells the true story as one moving film: about a minute and a half, seven
stretches, no cuts.

```sh
presentor run a_light_on_the_water
```

The first picture waits without moving. Every click plays the next stretch;
the words to say are in the presenter notes.

## How it is made

- **The sea and the sky** are one fragment shader, `shaders/ocean.frag`. The
  same water turns into the paper of a chart and back.
- **The aircraft** is a real mesh, cut so it can be drawn back to front with
  `drawVertices`. By day it wears a coat: `tool/airframe.py` unfolds the plane
  and lets Blender trace the light of the morning, with its shadows, into the
  paint. `shaders/coat.frag` adds what depends on where the eye is: the sun on
  the paint and the sky and the sea it mirrors. At night the pilot sees the
  lighter models of `tool/plane.py` and `tool/cockpit.py`, drawn by
  `lib/solid.dart`.
- **The cabin, the hands and the wing close up** are path traced. Blender
  photographs every layer from the place of the lens: its colours, how far away
  it is, and the shade over it for several leans of the plane.
  `lib/plate.dart` lays each picture over its own shape, so the layers move
  past each other and the patches of sun wander as the plane tips.
- **The chart on the knee** is `lib/sheet.dart`: a flat piece of the same chart
  that the lens leaves the sea on, and that then hangs over a leg.
- **The moves** are named in `lib/night.dart`, `lib/day.dart` and
  `lib/knee.dart`. The picture reads their values and never the seconds, so a
  move retimed in Studio takes its picture along.

Everything in `assets/` is written by the scripts in `tool/`, which take the
folder to write to:

```sh
python tool/plane.py assets
python tool/cockpit.py assets
python tool/surface.py assets
python tool/airframe.py assets shape
python tool/airframe.py assets light first 4096 384
python tool/airframe.py assets light second 2048 384
python tool/airframe.py assets light lone 2048 384
python tool/airframe.py assets light night 2048 384
python tool/plates.py assets all 96
python tool/plates.py assets take wing boom,wing,strut 1.25 160
```

The first three need numpy, scipy, scikit-image, trimesh, embreex,
fast-simplification and Pillow. `airframe.py` and `plates.py` also need Blender
as a module (`bpy`), `plates.py` OpenEXR as well, and both run much faster with
a graphics card.

The aircraft is an original model of a low wing, single seat agricultural plane
of the seventies. Its paint is made up, its dials carry no numbers, and nobody
is recognisable in it.

## The map

American Samoa and Norfolk Island lie at their real places, 1.6 metres of the
film to a nautical mile, and the line between them has the real direction. The
islands are drawn from public domain sources:

- **Tutuila**: US Census Bureau, cartographic boundary file
  `cb_2022_us_county_500k`.
- **Norfolk Island**: Natural Earth, 1:10m land.

The depths, in fathoms, and the thin lines of equal depth come from **ETOPO1**
(NOAA National Centers for Environmental Information, public domain), read on a
grid of one arc minute by `tool/depths.py`. The three tinted bands around the
coast only show the distance to it. This is a picture of a chart, not one to
sail by.

## The type

The names on the chart are set in Libre Caslon Text Italic, under the SIL Open
Font License in `fonts/ChartSerif/OFL.txt`.
