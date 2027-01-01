import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" show Colors;
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// A picture that is red for its first [frames] and then green, or stays red
/// and says that it is [broken].
class _Slow extends LeafRenderObjectWidget {
  const _Slow({this.frames = 12, this.broken, this.comesNearer = true});

  final int frames;

  /// Whether each frame is one less to wait for.
  final bool comesNearer;
  final String? broken;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSlow(frames, broken, comesNearer: comesNearer);
}

class _RenderSlow extends RenderBox implements GettingReady {
  _RenderSlow(this._left, this._broken, {required this.comesNearer});

  int _left;
  int _asked = 0;
  final bool comesNearer;
  final String? _broken;

  @override
  bool get isReady => _left == 0;

  @override
  String get waitsFor => "$_left more frames, asked ${_asked++} times";

  @override
  int get stepsLeft => _left;

  @override
  Object? get error => isReady ? _broken : null;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.drawRect(
      offset & size,
      Paint()..color = isReady && _broken == null ? Colors.green : Colors.red,
    );
    if (isReady) return;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      if (comesNearer) _left--;
      if (attached) markNeedsPaint();
    });
  }
}

class _SlowSlide extends Slide {
  const _SlowSlide([this.picture = const _Slow()]);

  final Widget picture;

  @override
  String get id => "slow";

  @override
  Widget build(BuildContext context) => picture;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

void main() {
  testWidgets("a still waits until everything on the slide is ready", (
    tester,
  ) async {
    final take = await tester.take(
      Deck(title: "Test", slides: const [_SlowSlide()]),
      0,
    );
    final picture = await take.image(scale: .1);
    addTearDown(picture.dispose);
    final data = await tester.runAsync(
      () => picture.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    final middle =
        (picture.height ~/ 2 * picture.width + picture.width ~/ 2) * 4;
    expect(Uint8List.sublistView(data!, middle, middle + 3), [
      for (final part in [Colors.green.r, Colors.green.g, Colors.green.b])
        (part * 255).round(),
    ], reason: "The picture is taken after the last frame of getting ready");
  });

  testWidgets("a still of something broken fails and says why", (tester) async {
    final take = await tester.take(
      Deck(
        title: "Test",
        slides: const [_SlowSlide(_Slow(broken: "There is no paint."))],
      ),
      0,
    );
    await expectLater(
      take.image(scale: .1),
      throwsA(
        isA<NotReady>().having(
          (error) => "$error",
          "message",
          contains("There is no paint."),
        ),
      ),
      reason: "A picture of the notice should not pass for the slide",
    );
  });

  testWidgets("a wait ends when nothing comes nearer, not when it is long", (
    tester,
  ) async {
    await tester.pumpWidget(const _Slow(frames: 9999));
    final slide = tester.renderObject(find.byType(_Slow));
    final wait = ReadyWait(slide, limit: 60.ms);
    for (var frame = 0; frame < 8; frame++) {
      await tester.runAsync(() => Future<void>.delayed(20.ms));
      await tester.pump();
      expect(wait.goesOn(), isTrue, reason: "Frame $frame came nearer");
    }
    await tester.runAsync(() => Future<void>.delayed(100.ms));
    expect(
      wait.goesOn,
      throwsA(
        isA<NotReady>().having(
          (error) => error.reason,
          "reason",
          allOf(
            startsWith("No progress for 0 seconds."),
            contains("Presentor was waiting for"),
            contains("more frames"),
          ),
        ),
      ),
      reason: "It should say what it was waiting for",
    );
  });

  test("a wait that came no further says for how long", () {
    for (final (limit, words) in [
      (5.minutes, "5 minutes"),
      (1.minutes, "1 minute"),
      (90.seconds, "90 seconds"),
      (1.seconds, "1 second"),
    ]) {
      expect(
        NotReady.stuck(limit, "the scene to load").reason,
        "No progress for $words. Presentor was waiting for the scene to load.",
        reason: "Only whole minutes read better as minutes",
      );
    }
  });

  testWidgets("a wait ends where only what it says changes", (tester) async {
    await tester.pumpWidget(const _Slow(comesNearer: false));
    final wait = ReadyWait(
      tester.renderObject(find.byType(_Slow)),
      limit: 60.ms,
    );
    expect(wait.goesOn(), isTrue, reason: "It has only just begun");
    Future<void> waitOn() async {
      for (var frame = 0; frame < 9; frame++) {
        await tester.runAsync(() => Future<void>.delayed(20.ms));
        await tester.pump();
        wait.goesOn();
      }
    }

    await expectLater(
      waitOn(),
      throwsA(isA<NotReady>()),
      reason: "It says something else each time and comes no nearer",
    );
  });

  testWidgets("a still does not wait for what does not show", (tester) async {
    const slow = _Slow(frames: 9999);
    for (final hidden in <Widget>[
      const Offstage(child: slow),
      const Opacity(opacity: 0, child: slow),
      const FadeTransition(opacity: AlwaysStoppedAnimation(0), child: slow),
      const IndexedStack(children: [SizedBox(), slow]),
    ]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(child: hidden),
        ),
      );
      final slide = tester.renderObject(find.byType(SizedBox).first);
      expect(
        slide.isAllReady,
        isTrue,
        reason: "${hidden.runtimeType} never paints it, so it never gets ready",
      );
    }
    await tester.pumpWidget(const Opacity(opacity: .1, child: slow));
    expect(
      tester.renderObject(find.byType(Opacity)).isAllReady,
      isFalse,
      reason: "The faintest bit of it is on the slide",
    );
  });

  testWidgets("a wait ends when what it waited for leaves", (tester) async {
    Widget slide({required bool isSlow}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(children: [if (isSlow) const _Slow(frames: 9999)]),
    );
    await tester.pumpWidget(slide(isSlow: true));
    final wait = ReadyWait(tester.renderObject(find.byType(Stack)));
    expect(wait.goesOn(), isTrue, reason: "It is still on the slide");
    await tester.pumpWidget(slide(isSlow: false));
    expect(wait.goesOn(), isFalse, reason: "Nothing is left to wait for");
  });

  testWidgets("what a slide is drawn for follows what shows it", (
    tester,
  ) async {
    late DrawnFor use;
    final look = Builder(
      builder: (context) {
        use = DrawnFor.of(context);
        return const SizedBox();
      },
    );
    await tester.pumpWidget(look);
    expect(use, DrawnFor.audience, reason: "Somebody looks at a talk");
    await tester.pumpWidget(LiveMode(enabled: false, child: look));
    expect(use, DrawnFor.still, reason: "Without live content it is a still");
    await tester.pumpWidget(
      DrawingFor(DrawnFor.film, child: LiveMode(enabled: false, child: look)),
    );
    expect(use, DrawnFor.film, reason: "An export can say what it makes");
  });
}
