/// 3D as an equal part of a slide: solids that enter, move, leave and carry
/// on between slides like every other actor, seen through a camera that a
/// script moves, with ordinary widgets standing among them.
///
/// A [Space] is a box of the slide with depth. Its page is the slide itself:
/// x runs right and y runs down in the slide's own pixels, and z rises out of
/// it towards the viewer. So what lies flat on the slide has the place it has
/// in 2D, and a [Shot] that faces the page shows exactly the slide.
library;

export "src/light.dart";
export "src/point_place.dart" show SolidPointPlaces;
export "src/shape.dart"
    hide LampForm, LinearColor, ModelForm, Piece, RoughForm, TintedColor;
export "src/shot.dart"
    hide LegEdit, PathMoment, Sight, SightEdits, unreadNumbers;
export "src/solid.dart";
export "src/space.dart";
export "src/spaces.dart";
export "src/spot.dart";
export "src/studio/space_knobs.dart";
export "src/viewpoint.dart" show Viewpoint;
