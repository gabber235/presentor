import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

// The tour is one stage: every scene moves the same cast, the brand mark
// taken apart. The places and the signals they share live here; the cast
// is in cast.dart. See docs/drive/presentor-tour/story.md.

/// The canvas every scene is drawn on.
const canvas = Size(1920, 1080);

/// The room under the running heading, where the content of every scene
/// is centred.
const room = Rect.fromLTRB(112, 226, 1808, 992);

/// The point the content of a scene with a heading is centred on.
final roomCenter = room.center;

/// The point the opening mark is centred on, with no heading above it.
const stageCenter = Offset(960, 540);

/// Seconds of sky time: the stars, the sun's glow and the caret's blink.
final skyTime = ClockSignal(debugLabel: "sky time");

/// Seconds of the planet's time in the small talk inside the window. Its
/// speed is the `spin` the code card sets.
final planetTime = ClockSignal(debugLabel: "planet time");

/// The parts of the brand mark (`assets/brand/favicon.svg`), in its 100
/// unit view box.
const mark = MarkParts._();

/// See [mark].
final class MarkParts {
  const MarkParts._();

  /// The grape card behind.
  Rect get back => const Rect.fromLTWH(4, 13, 70, 54);

  /// The white card in front, with its blue edge.
  Rect get front => const Rect.fromLTWH(14, 27, 74, 58);

  /// The mint tile, turned [tileTurn].
  Rect get tile => const Rect.fromLTWH(28, 48, 22, 22);

  /// How far the tile is turned, in radians: 9 degrees back.
  double get tileTurn => -9 * math.pi / 180;

  /// The sun on the front card's corner, with room for its glow.
  Rect get sun =>
      Rect.fromCircle(center: const Offset(80, 29), radius: 16.5 * sunGlow);

  /// What the whole mark covers.
  Rect get bounds => const Rect.fromLTRB(4, 12.5, 96.5, 85);

  /// [part] of the mark drawn [scale] times its view box, with the mark's
  /// middle at [center].
  Rect place(Rect part, Offset center, double scale) {
    final origin = center - bounds.center * scale;
    return Rect.fromLTWH(
      origin.dx + part.left * scale,
      origin.dy + part.top * scale,
      part.width * scale,
      part.height * scale,
    );
  }
}

/// How far the sun's glow reaches past its disc, as a factor of its
/// radius. Every place the sun stands is this much larger than the disc.
const sunGlow = 1.22;

/// How large the opening mark is drawn: pixels per unit of its view box.
const markScale = 4.2;

/// The mark at the size and place the deck opens with, a little left of
/// the middle so the word fits beside it.
const markCenter = Offset(700, 540);

/// The back card, sun and tile around a front card at [front]: the mark's
/// layout grown to a card of any size, the back card behind its top left
/// and the sun on its top right corner, both as large as [unit] says.
({Rect back, Rect sun}) aroundCard(Rect front, double unit) => (
  back: front.shift(Offset(-10 * unit, -14 * unit)),
  sun: Rect.fromCircle(
    center: front.topRight + Offset(-8 * unit, 2 * unit),
    radius: 16.5 * sunGlow * unit,
  ),
);

/// The prompt card in scene 2: the request typed into the agent.
final promptCard = Rect.fromCenter(
  center: roomCenter,
  width: 1340,
  height: 290,
);

/// The prompt card once the code streams in under it.
final promptCardUp = Rect.fromCenter(
  center: Offset(roomCenter.dx, room.top + 92),
  width: 1340 * 0.62,
  height: 290 * 0.62,
);

/// The prompt card in scene 8: the setup line, two lines long.
final setupCard = Rect.fromCenter(
  center: roomCenter.translate(20, 10),
  width: 1500,
  height: 330,
);

/// The size the prompt card's content is laid out at, by its text.
Size promptDesign(String text) =>
    text == setupLine ? setupCard.size : promptCard.size;

/// What the viewer asks for in scene 2.
const request = "Make a short talk on why we have day and night.";

/// What the viewer pastes into their agent in scene 8.
const setupLine =
    "Set up Presentor for me:\n"
    "https://github.com/gabber235/presentor/blob/main/SETUP.md";

/// The prompt the window shows: [request] or [setupLine].
final promptText = Signal.constant(request, debugLabel: "prompt text");

/// How many letters of [promptText] are typed, as a fraction so the caret
/// can glide.
final promptTyped = Signal.constant(0.0, debugLabel: "prompt typed");

/// How far the caret after the typed text shows, from 0 to 1.
final caretShown = Signal.constant(0.0, debugLabel: "caret shown");

/// How far the window shows each of its faces, from 0 to 1: the inside of
/// the mark, the prompt, and the small talk.
final markFace = Signal.constant(0.0, debugLabel: "window mark face");
final promptFace = Signal.constant(0.0, debugLabel: "window prompt face");
final slideFace = Signal.constant(0.0, debugLabel: "window slide face");

/// How far the window wears a browser's frame, from 0 to 1.
final browserFrame = Signal.constant(0.0, debugLabel: "window browser");

/// The code card in scene 2, under the prompt.
final codeCardDown = Rect.fromLTWH(
  roomCenter.dx - 390,
  room.top + 214,
  780,
  546,
);

/// The code card in scene 3, the left half.
final codeCardLeft = Rect.fromLTWH(room.left, roomCenter.dy - 273, 780, 546);

/// The window as a live slide in scene 3, the right half.
final windowRight = Rect.fromLTWH(
  room.right - 856,
  roomCenter.dy - 241,
  856,
  482,
);

/// The window grown to the whole room in scene 4.
const windowRoom = room;

/// The window in the middle of the room, at the size of a grid cell's
/// neighbourhood, between scenes 4, 5 and 6.
final windowMiddle = Rect.fromCenter(
  center: roomCenter,
  width: 1040,
  height: 585,
);

/// A grid of equal cells centred on a point: the looks in scene 5 and
/// the frames of the film strip in scene 6.
final class Cells {
  const Cells({
    required this.columns,
    required this.rows,
    required this.gap,
    required this.cell,
    required this.center,
  });

  final int columns;
  final int rows;
  final double gap;
  final Size cell;
  final Offset center;

  /// What all the cells cover.
  Rect get bounds => Rect.fromCenter(
    center: center,
    width: columns * cell.width + (columns - 1) * gap,
    height: rows * cell.height + (rows - 1) * gap,
  );

  /// Where the cell in [column] and [row] stands.
  Rect at(int column, [int row = 0]) => Rect.fromLTWH(
    bounds.left + column * (cell.width + gap),
    bounds.top + row * (cell.height + gap),
    cell.width,
    cell.height,
  );
}

/// The grid of looks in scene 5: four colour presets across, the deck's
/// brightness on top and the other below. The window shrinks into the
/// top left cell, the deck's own look.
final looks = Cells(
  columns: 4,
  rows: 2,
  gap: 32,
  cell: const Size(384, 216),
  center: roomCenter,
);

/// The cell that is picked in scene 5: ocean, in the other brightness.
const pickedColumn = 1;
const pickedRow = 1;

/// How far the grid's cells are there, from 0 to 1, from the middle out.
final gridShown = Signal.constant(0.0, debugLabel: "grid shown");

/// How far the picked cell has grown to the middle while the others went,
/// from 0 to 1.
final gridPicked = Signal.constant(0.0, debugLabel: "grid picked");

/// The film strip in scene 6: five frames in a row; the window becomes
/// the middle one.
final frames = Cells(
  columns: 5,
  rows: 1,
  gap: 36,
  cell: const Size(300, 169),
  center: roomCenter.translate(0, 70),
);

/// Which frame of the strip the window is.
const middleFrame = 2;

/// How far the strip's frames are there, from 0 to 1, from the middle out.
final stripShown = Signal.constant(0.0, debugLabel: "strip shown");

/// How far the strip has dimmed while one frame is looked at closely.
final stripDimmed = Signal.constant(0.0, debugLabel: "strip dimmed");

/// The window zoomed in on its frame in scene 6.
final windowZoomed = Rect.fromCenter(
  center: roomCenter.translate(0, 56),
  width: 1060,
  height: 596,
);

/// The agents' logos stepped up out of the way of the zoomed window.
final logosOverZoom = Rect.fromCenter(
  center: Offset(roomCenter.dx, windowZoomed.top - 66),
  width: 3 * 64 + 2 * 27,
  height: 64,
);

/// The row of agent logos over the strip in scene 6.
final logosOverStrip = Rect.fromCenter(
  center: Offset(roomCenter.dx, frames.bounds.top - 150),
  width: 3 * 96 + 2 * 40,
  height: 96,
);

/// The audience screen and the presenter window in scene 7.
final audienceScreen = Rect.fromLTWH(
  room.right - 980,
  roomCenter.dy - 276,
  980,
  552,
);
final presenterWindow = Rect.fromLTWH(room.left, roomCenter.dy - 276, 660, 552);

/// How far the back card shows the presenter window, from 0 to 1.
final presenterFace = Signal.constant(0.0, debugLabel: "presenter face");

/// How far the presenter window wears a desktop app's title bar.
final appFrame = Signal.constant(0.0, debugLabel: "presenter app frame");

/// The handout in scene 7: pages fanned out in the middle of the room.
final handoutBounds = Rect.fromCenter(
  center: roomCenter,
  width: 1500,
  height: 640,
);

/// How far the handout's pages have fanned out, from 0 (one stack) to 1.
final handoutFan = Signal.constant(0.0, debugLabel: "handout fan");

/// How far the small talk has turned to its night page, from 0 to 1.
final miniNight = Signal.constant(0.0, debugLabel: "mini night");

/// How far the city lights have come on, from 0 to 1.
final miniLights = Signal.constant(0.0, debugLabel: "mini lights");

/// How far the planet has stepped back for the lights, from 0 to 1.
final miniFocus = Signal.constant(0.0, debugLabel: "mini focus");

/// How far the badly placed label shows in scene 6, from 0 to 1.
final lintLabel = Signal.constant(0.0, debugLabel: "lint label");

/// How far the label has been moved clear of the planet, from 0 to 1.
final lintFixed = Signal.constant(0.0, debugLabel: "lint fixed");
