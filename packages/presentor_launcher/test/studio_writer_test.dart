import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

import "knob_studio.dart";

/// The strengths of two lamps, of a talk that keeps a picture to draw them
/// with in the kind itself.
class _LampsKind extends KnobKind<Map<String, double>>
    with PartsKind<Map<String, double>> {
  _LampsKind();

  final glow = ui.Path()..lineTo(3, 4);

  @override
  Map<String, double> load(Object saved) => (saved as Map).cast();

  @override
  Map<String, Object?> save(Map<String, double> value) => value;

  @override
  Widget control(BuildContext context, KnobEdit<Map<String, double>> edit) =>
      const SizedBox();
}

/// A kind that sends its picture along with every change, which no file can
/// take.
class _HeavyKind extends _LampsKind {
  @override
  PartsRule ruleIn(SignalReader? read) => _HeavyRule(glow);
}

class _HeavyRule extends PartsRule {
  const _HeavyRule(this.glow);

  final ui.Path glow;
}

final _heavy = Knob<Map<String, double>>("heavy", const {
  "left": 1,
}, kind: _HeavyKind());

final _size = Knob.number("size", 4);

final _lamps = Knob<Map<String, double>>("lamps", const {
  "left": 1,
  "right": 1,
}, kind: _LampsKind());

class _Page extends Slide {
  const _Page();

  @override
  String get id => "One";

  @override
  List<StudioControl> get controls => [_lamps, _heavy, _size];

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {});
  }
}

void main() {
  late TalkFolder folder;

  setUp(() => folder = TalkFolder(background: true));

  tearDown(() => folder.delete());

  Future<StudioController> open(WidgetTester tester) =>
      tester.openControls(folder, const [_Page()]);

  Future<bool> closes(WidgetTester tester, StudioController studio) async =>
      await tester.live(studio.close().then((_) => true)) ?? false;

  testWidgets("a setting whose kind holds a drawing is saved as the app saves "
      "it", (tester) async {
    final studio = await open(tester);
    studio.editOf(_lamps).of(_lamps).set(const {"left": 2, "right": 1});
    await tester.pump();
    expect(tester.takeException(), isNull, reason: "It should just be saved");
    expect(await closes(tester, studio), isTrue, reason: "Studio should close");
    expect(folder.saved("lamps"), {
      "left": 2,
      "right": 1,
    }, reason: "It should be in the file");
  });

  for (final background in [true, false]) {
    final where = background ? "as the app saves it" : "as most tests save it";
    testWidgets("a change that cannot be sent to the file is a failed one, "
        "$where", (tester) async {
      folder.delete();
      folder = TalkFolder(background: background);
      final studio = await open(tester);
      studio.editOf(_size).of(_size).set(6);
      await tester.written(studio);
      studio.editOf(_size).of(_size).set(7);
      studio.editOf(_heavy).of(_heavy).set(const {"left": 3});
      await tester.pump();
      expect(
        tester.takeException(),
        isNull,
        reason: "Studio should tell of it",
      );
      await tester.written(studio);
      expect(studio.error, isNotNull, reason: "It should say what went wrong");
      expect(
        find.descendant(
          of: find.byTooltip(
            "This edit wasn't saved.\nYou can still edit other settings. Ask "
            "the person who made the talk to fix this setting.",
          ),
          matching: find.text("This edit wasn't saved."),
        ),
        findsOne,
        reason: "The line should say it, and the tooltip what to do",
      );
      expect(studio.editOf(_heavy).of(_heavy).value, const {
        "left": 1,
      }, reason: "The slide should show what is saved");
      expect(
        folder.saved("size"),
        7,
        reason: "What was sent before it is another change",
      );
      await tester.live(studio.undo());
      await tester.written(studio);
      expect(
        folder.saved("size"),
        6,
        reason: "The change before it should be the one that is undone",
      );
      studio.editOf(_size).of(_size).set(8);
      await tester.written(studio);
      expect(folder.saved("size"), 8, reason: "Studio should go on saving");
      expect(
        await closes(tester, studio),
        isTrue,
        reason: "Studio should close",
      );
      expect(folder.saved("heavy"), isNull, reason: "It could not be saved");
    });
  }

  testWidgets("a change that fails on the way out is told of before Studio "
      "closes", (tester) async {
    final studio = await open(tester);
    Future<bool?> leaves() => tester.live(studio.settle());
    studio.editOf(_heavy).of(_heavy).change(const {"left": 3});
    await tester.pump();
    expect(await leaves(), isFalse, reason: "The presenter should know first");
    await tester.pumpAndSettle();
    const line =
        "This edit wasn't saved. Close Studio again to leave without it.";
    expect(
      find.descendant(
        of: find.byTooltip(
          "$line\nYou can still edit other settings. Ask the person who made "
          "the talk to fix this setting.",
        ),
        matching: find.text(line),
      ),
      findsOne,
      reason: "It should say why Studio is still open and how to leave",
    );
    expect(await leaves(), isTrue, reason: "They know it now");
    expect(await closes(tester, studio), isTrue, reason: "Studio should close");
  });
}
