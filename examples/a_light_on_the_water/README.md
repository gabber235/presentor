# A Light on the Water

One night in December 1978 a pilot in a small crop duster is nearly out of fuel over the South Pacific and sees a light. This is the opening of a talk that tells the true story as one take: about a minute and a half without a cut, drawn live in 3D by `presentor_3d`.

```sh
presentor run a_light_on_the_water
```

The first picture waits without moving. Every click plays the next stretch, and the words to say are in the presenter notes.

The aircraft is an original model of a low wing, single seat agricultural plane of the seventies. Its paint is made up, its dials carry no numbers, and nobody is recognisable in it.

## Where the data came from

The figures below were worked out once from public data and are kept as Dart lists, so nothing has to be fetched or run to build the talk.

### The map

`lib/src/coast.dart` and `lib/src/depths.dart` hold places in units of 1/1.6 nautical mile, `x` to the east and `y` to the north of 14.30° S, 170.70° W, close to Pago Pago. From degrees, with a longitude east of Greenwich taken as `longitude - 360`:

```
x = (longitude + 170.70) * 0.9291 * 60 * 1.6
y = (latitude + 14.30) * 60 * 1.6
```

The factor 0.9291 squeezes the degrees of longitude between the two islands, so that both lie at their real places and the line between them has its real direction.

| What | Source | Terms | What was done |
| --- | --- | --- | --- |
| `samoaCoast`, Tutuila | US Census Bureau, cartographic boundary file `cb_2022_us_county_500k` | public domain | the land between 170.87° and 170.5° W and 14.4° and 14.2° S, corners closer than 0.03 units to a straight line left out |
| `norfolkCoast`, Norfolk Island | Natural Earth, land at 1:10 million | public domain | the island, corners closer than 0.02 units left out |
| `soundings`, in fathoms | ETOPO1 global relief model, NOAA National Centers for Environmental Information | public domain | read on a grid of one arc minute, divided by 1.8288 metres to a fathom, and thinned out so that no two figures touch or cover a name |
| `depthLines`, at 100 fathoms and every 500 up to 3000 | the same grid | public domain | smoothed a little, corners closer than half a unit left out |
| `samoaDepth1` to `samoaDepth3` | `samoaCoast` | | drawn at 1.3, 3.2 and 6.4 units around the coast; they show the distance to it and no depth |

This is a picture of a chart, not one to sail by.

### The stars

`lib/src/stars.dart` comes from the Yale Bright Star Catalogue, 5th edition (public): the stars brighter than magnitude 4.3 where they stood at 10:15 UTC on 22 December 1978, seen from 31° S, 170.35° E. Their bearing is counted from the nose of the plane, which points to 319°.

### The rest

The textures in `assets/` are computed patterns of waves, paper and graphite, made for this talk. The names on the chart are set in Libre Caslon Text Italic, under the SIL Open Font License in `fonts/ChartSerif/OFL.txt`.
