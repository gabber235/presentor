import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:zxing2/qrcode.dart" as qr;

part "broadcast.dart";
part "vault.dart";
part "evidence.dart";
part "table.dart";
part "ticket.dart";
part "wallet.dart";

/// A paper safe, the television replay and a message to the room.
final heistDeck = Deck(
  title: "Stop the tape",
  group: "Examples",
  credit: false,
  plannedDuration: 152.seconds,
  slides: const [
    _Heist(),
    _Evidence(
      "crew",
      9,
      "Michel Sassano was about to email his friend Clément Storck. Clément’s screenshot got there first.",
      _Shot.mail,
    ),
    _Evidence(
      "drawer",
      9,
      "The Bitcoin wallet’s almost empty. Somebody beat us? Wrong drawer. He put it in Bitcoin Cash.",
      _Shot.drawer,
    ),
    _Evidence(
      "grid",
      11,
      "Even cleaned up, the picture won’t scan. So they bring in the heavy equipment. A Google spreadsheet.",
      _Shot.grid,
    ),
    _Evidence(
      "bolts",
      10,
      "Some squares help the reader repair others. Listen for four clicks. That’s three.",
      _Shot.bolts,
    ),
    _Evidence(
      "prize",
      10,
      "Two million possibilities left. Half an hour into the search… First match. They’re in.",
      _Shot.prize,
    ),
    _Evidence(
      "piece",
      13,
      "Our code holds a message for you. Which end had the big square? Left or right? Watch the holes above it.",
      _Shot.piece,
    ),
    _Evidence(
      "order",
      16,
      "Scan it. Just text. Don’t tell me. Show the person next to you. Phones down.",
      _Shot.order,
    ),
    _Evidence(
      "send",
      11,
      "Oh, you wanted the slides. Hang on, that’s my ticket for tomorrow. Cover that. Crop there. And…",
      _Shot.send,
    ),
    _Evidence(
      "attachment",
      17,
      "The box moves. PowerPoint kept the crop. Even a blur can leave clues. Cover both with solid colour. Export a new flat PNG. Reopen it. Which seat? That’s all I meant to send.",
      _Shot.attachment,
    ),
  ],
);

final _time = Signal.constant(0.0, debugLabel: "replay seconds");

class _Heist extends Slide {
  const _Heist();

  @override
  String get id => "paper_safe";

  @override
  bool get hasFooter => false;

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    const opening = [
      (
        "vault",
        7,
        "A thousand dollars. And the key is on television.",
        {
          "slam": 2.52,
          "bolt_one": 2.74,
          "bolt_two": 2.965,
          "bolt_three": 3.19,
          "paper": 5.04,
        },
      ),
      (
        "offer",
        17,
        "France 2. Roger Ver offers the money to the first viewer who can scan the code on his paper wallet.",
        {"signal": 8.4, "focus": 14.8, "refusal": 16.4},
      ),
      (
        "copy",
        25,
        "France 2 blurred it. Viewers asked Ver for his copy. His answer? I deleted it.",
        {"crease": 18.2, "answer": 21.64},
      ),
      (
        "remote",
        32,
        "I’ll work the remote. You’re the eyes. Find one sharp square.",
        {"cut": 25.5, "rewind": 26.4, "ready": 29.0},
      ),
      (
        "watch",
        37,
        "Ready? Yell stop when you see it.",
        {"play": 32.25, "brake": 36.75},
      ),
      ("rewind", 40, "Back a touch. There.", {"jog": 37.45, "latch": 38.75}),
      (
        "strip",
        46,
        "Remember which end has the big square. You’re looking after this.",
        {"shutter": 40.4, "lift": 41.9, "land": 45.3},
      ),
    ];
    var before = 0;
    for (final (name, end, note, hits) in opening) {
      final start = before;
      final length = (end - start).seconds;
      yield ref.stage(name, (ref) sync* {
        ref
          ..say(note)
          ..plan(length);
        yield ref.beat(
          "shot",
          length,
          (time) => _time(
            end.toDouble(),
            time,
            from: start.toDouble(),
            curve: Curves.linear,
          ),
          marks: {
            for (final hit in hits.entries)
              hit.key: (hit.value - start) / (end - start),
          },
        );
      });
      before = end;
    }
  }

  @override
  Widget build(BuildContext context) => const _Projection();
}

class _Projection extends ConsumerWidget {
  const _Projection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(_time);
    final dark = context.slide.ink.computeLuminance() > .5;
    if (t > 32 && t <= 37) return _Tape(t, dark);
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size(1920, 1080),
        painter: HeistOpening(t, dark),
      ),
    );
  }
}

class _Tape extends StatefulWidget {
  const _Tape(this.t, this.dark);
  final double t;
  final bool dark;
  @override
  State<_Tape> createState() => _TapeState();
}

class _TapeState extends State<_Tape> {
  double? stopped;

  @override
  Widget build(BuildContext context) {
    final t = stopped ?? widget.t;
    final play = Curves.easeInOutCubic.transform(((t - 32) / 1.57).clamp(0, 1));
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: HeistOpening(t, widget.dark)),
        ),
        Positioned(
          left: 1432 + 151 * play - 291 * (1 - .27 * play),
          top: 486 + 262 * play,
          width: 582 * (1 - .27 * play),
          height: 145 * (1 - .27 * play),
          child: Transform.rotate(
            angle: -.36 + .24 * play,
            child: SlideButton(
              label: stopped == null ? "Stop the tape" : "Release the brake",
              onTap: () =>
                  setState(() => stopped = stopped == null ? widget.t : null),
            ),
          ),
        ),
        if (play == 1)
          Positioned(
            left: 1446,
            top: 884,
            width: 340,
            height: 196,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (details) => setState(
                () => stopped = (t + details.delta.dx / 137).clamp(33.58, 37),
              ),
            ),
          ),
      ],
    );
  }
}

const _night = Color(0xFF090E2D);
const _ink = Color(0xFF111940);
const _grape = Color(0xFF864CF8);
const _paper = Color(0xFFFFF3D0);
const _white = Color(0xFFFFFFFF);
const _blue = Color(0xFF365BFF);
const _sun = Color(0xFFFFBD2D);
const _mint = Color(0xFF35E2C2);
const _red = Color(0xFFFF6137);

/// Paints the replay at an exact time in the opening, in seconds.
class HeistOpening extends CustomPainter {
  /// Draws the vault and replay in the selected house theme.
  const HeistOpening(this.t, this.dark);

  /// Position in the first 46 seconds of the film.
  final double t;

  /// Whether the room is lit for an evening screening.
  final bool dark;

  @override
  bool shouldRepaint(HeistOpening oldDelegate) =>
      oldDelegate.t != t || oldDelegate.dark != dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 1920, size.height / 1080);
    if (t < 7) {
      _Vault(canvas, t, dark).paint();
      return;
    }
    _Broadcast(canvas, t, dark).paint();
  }
}

class _Engraving extends TextPainter {
  _Engraving(
    String words,
    double height,
    Color ink, {
    bool number = false,
    double weight = 700,
    double spacing = 0,
    bool italic = false,
  }) : super(
         text: TextSpan(
           text: words,
           style: TextStyle(
             fontFamily: number
                 ? "packages/presentor/AtkinsonHyperlegibleMono"
                 : ibmPlexSansFamily,
             fontVariations: [ui.FontVariation("wght", weight)],
             fontSize: height,
             height: 1,
             letterSpacing: spacing,
             color: ink,
             fontStyle: italic ? FontStyle.italic : FontStyle.normal,
           ),
         ),
         textDirection: TextDirection.ltr,
       ) {
    layout();
  }

  void stamp(Canvas canvas, double x, double y) {
    paintWords(canvas, Offset(x - width / 2, y - height / 2));
    dispose();
  }
}
