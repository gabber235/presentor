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
- **The aircraft, the cabin and the hands** are real meshes. The scripts in
  `tool/` build them, bake the light of the sky and the sun into them and cut
  them so `lib/solid.dart` can draw them back to front with `drawVertices`.
  They need Python with numpy, scipy, scikit-image, trimesh, embreex,
  fast-simplification and Pillow. Each takes the folder to write to:
  `python tool/plane.py assets`.
- **The chart on the knee** is `lib/sheet.dart`: a flat piece of the chart that
  the lens leaves the sea on, and that then hangs over a leg.
- **The moves** are named in `lib/night.dart`, `lib/day.dart` and
  `lib/knee.dart`. The picture reads their values and never the seconds, so a
  move retimed in Studio takes its picture along.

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

The lines around the coast show the distance to it and are not soundings.

## The type

The names on the chart are set in Libre Caslon Text Italic, under the SIL Open
Font License in `fonts/ChartSerif/OFL.txt`.
