import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:zxing2/qrcode.dart" as qr;

part "vault.dart";
part "wallet.dart";

/// A paper safe, the television replay and a message to the room.
final heistDeck = Deck(
  title: "Stop the tape",
  group: "Examples",
  credit: false,
  plannedDuration: 7.seconds,
  slides: const [_Heist()],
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
    yield ref.stage("vault", (ref) sync* {
      ref
        ..say("A thousand dollars. And the key is on television.")
        ..plan(7.seconds);
      yield ref.beat("lock", 7.seconds,(time) => _time(7, time,curve:Curves.linear));
    });
  }

  @override
  Widget build(BuildContext context) => const _Projection();
}

class _Projection extends ConsumerWidget {
  const _Projection();

  @override
  Widget build(BuildContext context, WidgetRef ref) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(1920,1080),
      painter: _Film(ref.watch(_time),context.slide.ink.computeLuminance() > .5),
    ),
  );
}

const _night=Color(0xFF090E2D);
const _ink=Color(0xFF111940);
const _grape=Color(0xFF864CF8);
const _paper=Color(0xFFFFF3D0);
const _white=Color(0xFFFFFFFF);
const _blue=Color(0xFF365BFF);
const _sun=Color(0xFFFFBD2D);
const _mint=Color(0xFF35E2C2);
const _red=Color(0xFFFF6137);

class _Film extends CustomPainter {
  const _Film(this.t, this.dark);

  final double t;
  final bool dark;

  @override
  bool shouldRepaint(_Film oldDelegate) => oldDelegate.t != t || oldDelegate.dark != dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width/1920,size.height/1080);
    _Vault(canvas,t,dark).paint();
  }
}

class _Engraving extends TextPainter {
  _Engraving(String words,double height,Color ink,{bool number=false,double weight=700,double spacing=0,bool italic=false}):super(
    text: TextSpan(text: words, style: TextStyle(
      fontFamily:number?"packages/presentor/AtkinsonHyperlegibleMono":ibmPlexSansFamily,
      fontVariations:[ui.FontVariation("wght",weight)],
      fontSize:height,height:1,letterSpacing:spacing,color:ink,fontStyle:italic?FontStyle.italic:FontStyle.normal,
    )),
    textDirection:TextDirection.ltr,
  ){
    layout();
  }

  void stamp(Canvas canvas,double x,double y){
    paint(canvas,Offset(x-width/2,y-height/2));
    dispose();
  }
}
