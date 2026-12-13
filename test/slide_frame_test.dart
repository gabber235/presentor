import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

import "_test_helpers.dart";

const _content = Key("content");

Widget _box() => const SizedBox.expand(key: _content);

extension on WidgetTester {
  Future<Rect> contentRect(Widget slide) async {
    view.physicalSize = const Size(1920, 1080);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);

    await pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: presentationHarness(
          Signals(),
          Scaffold(body: Stack(children: [slide])),
        ),
      ),
    );
    return getRect(find.byKey(_content));
  }
}

void main() {
  testWidgets("frame pads its content with the page token", (tester) async {
    final content = await tester.contentRect(SlideFrame(child: _box()));
    final page = tester.element(find.byKey(_content)).slide.spacing.page;

    expect(
      content,
      equals(page.deflateRect(Offset.zero & const Size(1920, 1080))),
      reason: "The default frame should use the page padding token",
    );
  });

  testWidgets("centered frame matches the hand written centered skeleton", (
    tester,
  ) async {
    final before = await tester.contentRect(
      Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200, maxHeight: 700),
            child: _box(),
          ),
        ),
      ),
    );
    final after = await tester.contentRect(
      SlideFrame.centered(
        maxWidth: 1200,
        maxHeight: 700,
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: _box(),
      ),
    );

    expect(
      after,
      equals(before),
      reason: "SlideFrame.centered should match the networking skeleton",
    );
    expect(
      after.size,
      equals(const Size(1200, 700)),
      reason: "Centered content should be limited to the maximum size",
    );
  });

  testWidgets("titled frame puts the content below the running heading", (
    tester,
  ) async {
    final frame = await tester.titled();
    final spacing = _spacing;
    final title = frame.named("running heading").single.bounds;
    final content = frame.named("content").single.bounds;

    expect(
      title.topLeft,
      equals(spacing.page.topLeft),
      reason: "The title should start in the padded top left corner",
    );
    expect(
      content.top,
      moreOrLessEquals(title.bottom + spacing.xl),
      reason: "The content should start one title gap below the title",
    );
    expect(
      content.bottom,
      equals(1080 - spacing.page.bottom),
      reason: "The content should fill the rest of the slide",
    );
  });

  testWidgets("the title sits between a mark and a tile row, in the title "
      "token", (tester) async {
    final frame = await tester.titled();
    final spacing = _spacing;
    final letters = frame.textWithin("title").first;
    final mark = frame.named("heading mark").single.bounds;
    final tiles = frame.named("heading tiles").single.bounds;

    expect(
      mark.right < letters.bounds.left,
      isTrue,
      reason: "The mark leads the title",
    );
    expect(
      tiles.right,
      moreOrLessEquals(1920 - spacing.page.right),
      reason: "The row ends the line",
    );
    final text = find.byType(LetterText).first;
    expect(
      tester.widget<LetterText>(text).style,
      tester.element(text).slide.title,
      reason: "The title is drawn in SlideTheme.title",
    );
  });
}

/// The page padding and the title gap of [_Titled].
const _spacing = SlideSpacing();

/// A slide with a heading and a named box below it.
class _Titled extends Slide {
  @override
  String get id => "_Titled";

  @override
  String get heading => "Title";

  @override
  Widget build(BuildContext context) => SlideFrame.titled(
    padding: _spacing.page,
    gap: _spacing.xl,
    child: Inspect(name: "content", child: _box()),
  );

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(runningHeading.play());
    });
  }
}

extension on WidgetTester {
  /// The titled slide at rest.
  Future<Frame> titled() async {
    final deck = Deck(
      title: "Frame",
      slides: [_Titled()],
      designSize: const Size(1920, 1080),
    );
    final take = await this.take(deck, 0);
    await take.seek(stage: 0, time: 4.seconds);
    return take.frame();
  }
}
