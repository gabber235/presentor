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
const room = Rect.fromLTRB(112, 246, 1808, 1000);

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
const markScale = 5.6;

/// The mark at the size and place the deck opens with, left of the middle
/// so the mark and the word beside it are centred together.
const markCenter = Offset(470, 540);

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

/// What the viewer asks for in scene 2.
const request = "Make a short talk on why we have day and night.";

/// What the viewer pastes into their agent in scene 8.
const setupLine =
    "Set up Presentor for me:\n"
    "https://github.com/gabber235/presentor/blob/main/SETUP.md";

/// How a prompt card lays out its content, in its own design units: the
/// padding round it, the row of agent logos, and the text under them, two
/// lines of it at [fontSize].
final class PromptDesign {
  const PromptDesign({required this.width, required this.fontSize});

  /// How wide the card is laid out.
  final double width;

  /// How large its text is.
  final double fontSize;

  static const padding = 64.0;
  static const logos = 76.0;
  static const logosGap = 34.0;
  static const lineHeight = 1.3;
  static const lines = 2;

  /// How tall one line of the text is.
  double get line => fontSize * lineHeight;

  /// Where the text starts, from the card's top.
  double get textTop => padding + logos + logosGap;

  /// The card's size: its text is two lines from the start, so nothing
  /// moves when the typing reaches the second.
  Size get size => Size(width, textTop + lines * line + padding);
}

/// The prompt card's layout for [text].
PromptDesign promptDesign(String text) => text == setupLine
    ? const PromptDesign(width: 1640, fontSize: 48)
    : const PromptDesign(width: 1100, fontSize: 64);

/// The prompt card for [text], [scale] times its design, centred on
/// [center].
Rect promptAt(String text, Offset center, double scale) {
  final size = promptDesign(text).size * scale;
  return Rect.fromCenter(
    center: center,
    width: size.width,
    height: size.height,
  );
}

/// How large the request's card is in scene 2's first step.
const promptScale = 1.2;

/// The prompt card in scene 2: the request typed into the agent.
final promptCard = promptAt(request, roomCenter, promptScale);

/// How large the request's card is beside the code.
const promptSideScale = 0.6;

/// The prompt card beside the code in scene 2's second step.
final promptCardSide = promptAt(
  request,
  Offset(
    room.left + 20 + promptDesign(request).width * promptSideScale / 2,
    roomCenter.dy,
  ),
  promptSideScale,
);

/// The prompt card in scene 8: the setup line, two lines long.
final setupCard = promptAt(setupLine, roomCenter.translate(16, 12), 1);

/// How far the caret after the typed text shows, from 0 to 1.
final caretShown = Signal.constant(0.0, debugLabel: "caret shown");

/// How far the window shows each of its faces, from 0 to 1: the inside of
/// the mark, the prompt, and the small talk.
final markFace = Signal.constant(0.0, debugLabel: "window mark face");
final promptFace = Signal.constant(0.0, debugLabel: "window prompt face");
final slideFace = Signal.constant(0.0, debugLabel: "window slide face");

/// How far the window wears a browser's frame, from 0 to 1.
final browserFrame = Signal.constant(0.0, debugLabel: "window browser");

/// The size the code is laid out at, before its card scales it: twelve
/// lines at 27 pixels, as wide as the longest.
const codeDesign = Size(860, 490);

/// The padding inside the code card, round the code.
const codePadding = 28.0;

/// The code card in scene 2, beside the prompt, as wide as the rest of the
/// room and as tall as the code needs at that width.
final codeCardSide = () {
  final left = promptCardSide.right + 56;
  final width = room.right - left;
  final height =
      (width - 2 * codePadding) * codeDesign.height / codeDesign.width +
      2 * codePadding;
  return Rect.fromLTWH(left, roomCenter.dy - height / 2, width, height);
}();

/// The part of the code, in [codeDesign] units, that the code card closes
/// in on in scene 3: the line that sets the planet's spin.
const spinLineView = Rect.fromLTWH(0, 241.5, 612, 43.5);

/// How far the code card has closed in on [spinLineView], from 0 to 1.
final codeFocus = Signal.constant(0.0, debugLabel: "code focus");

/// The code card in scene 3: the one line, large, across the top of the
/// room.
final spinCard = Rect.fromCenter(
  center: Offset(roomCenter.dx, room.top + 72),
  width: 1256,
  height: 144,
);

/// The window as a large live slide under the line in scene 3.
final windowBig = Rect.fromLTRB(
  roomCenter.dx - 480,
  spinCard.bottom + 26,
  roomCenter.dx + 480,
  room.bottom,
);

/// The window grown to the whole room in scene 4.
const windowRoom = room;

/// The window in the middle of the room, at the size of a grid cell's
/// neighbourhood, between scenes 4, 5 and 6.
final windowMiddle = Rect.fromCenter(
  center: roomCenter,
  width: 1200,
  height: 675,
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
  gap: 28,
  cell: const Size(400, 225),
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

/// The contact sheet in scene 6: six frames, three by two; the window
/// becomes the middle one below.
final frames = Cells(
  columns: sheetColumns,
  rows: 2,
  gap: 28,
  cell: const Size(448, 252),
  center: roomCenter.translate(0, 60),
);

/// How many frames stand in a row of the sheet.
const sheetColumns = 3;

/// Which frame of the sheet the window is, by column and row.
const windowFrame = (column: 1, row: 1);

/// The window's frame, counted row by row.
final windowFrameIndex = windowFrame.column + windowFrame.row * sheetColumns;

/// The order the agent looks at the frames in, by index row by row: the
/// window's frame, where it finds the problem, last.
const scanOrder = [0, 1, 2, 3, 5, 4];

/// How far the strip's frames are there, from 0 to 1, from the middle out.
final stripShown = Signal.constant(0.0, debugLabel: "strip shown");

/// How many frames of [scanOrder] the agent has looked at; the fraction is
/// how far its scan has come down the next one.
final scanned = Signal.constant(0.0, debugLabel: "frames scanned");

/// The window zoomed in on its frame in scene 6.
final windowZoomed = Rect.fromCenter(
  center: roomCenter,
  width: room.height * 16 / 9,
  height: room.height,
);

/// How large each agent logo is over the sheet in scene 6, and the gap
/// between them.
const agentLogoSize = 110.0;
const agentLogoGap = 44.0;

/// The row of agent logos over the sheet in scene 6.
final logosOverStrip = Rect.fromCenter(
  center: Offset(roomCenter.dx, frames.bounds.top - 24 - agentLogoSize / 2),
  width: 3 * agentLogoSize + 2 * agentLogoGap,
  height: agentLogoSize,
);

/// The audience screen in scene 7: the big screen on the right, the
/// audience's heads in front of its lower edge.
final audienceScreen = Rect.fromLTWH(room.right - 880, room.top + 30, 880, 495);

/// The audience in front of the screen.
final audienceRow = Rect.fromLTWH(
  audienceScreen.left + 20,
  audienceScreen.bottom - 50,
  audienceScreen.width - 40,
  room.bottom - audienceScreen.bottom + 40,
);

/// The presenter's laptop in scene 7, its screen and its base, on the
/// left and lower than the big screen, as a lectern stands.
final presenterWindow = Rect.fromLTWH(
  room.left,
  room.bottom - 580,
  audienceScreen.left - room.left - 40,
  570,
);

/// How tall the laptop's base is under its screen, and how far the screen
/// stands in from the base's ends.
const laptopBase = 34.0;
const laptopInset = 34.0;

/// How far the back card shows the presenter window, from 0 to 1.
final presenterFace = Signal.constant(0.0, debugLabel: "presenter face");

/// How far the presenter window wears a desktop app's title bar.
final appFrame = Signal.constant(0.0, debugLabel: "presenter app frame");

/// The handout in scene 7: pages fanned out in the middle of the room.
final handoutBounds = Rect.fromCenter(
  center: roomCenter,
  width: room.width,
  height: 700,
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
