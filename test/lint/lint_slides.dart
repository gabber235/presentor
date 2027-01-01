import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

/// Shows [children] on a slide with nothing else on it.
class Still extends Slide {
  const Still(this.children);

  @override
  String get id => "Still";

  final List<Widget> children;

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => Stack(children: children);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {});
  }
}

/// A heading in a row [width] wide, too narrow for its text below about
/// 800 pixels.
Widget heading(double width) => Positioned(
  left: 100,
  top: 100,
  width: width,
  child: const Inspect(
    name: "heading",
    child: Row(
      children: [Text("Too wide for its row", style: TextStyle(fontSize: 40))],
    ),
  ),
);

/// Draws two packets 30 apart that are 40 wide, so they overlap.
class PacketsPainter extends CustomPainter {
  const PacketsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    for (final (index, left) in [10.0, 40.0].indexed) {
      canvas
        ..inspectAs("packet ${index + 1}")
        ..drawRect(Rect.fromLTWH(left, 10, 40, 40), Paint());
    }
  }

  @override
  bool shouldRepaint(PacketsPainter oldDelegate) => false;
}

const box = ColoredBox(color: Color(0xFF3366FF));

/// Shows slides to the lint.
extension LintTester on WidgetTester {
  Future<Take> takeOf(
    Slide slide, {
    Brightness brightness = Brightness.light,
  }) => take(
    Deck(title: "Lint", slides: [slide], designSize: const Size(1920, 1080)),
    0,
    brightness: brightness,
  );

  /// The findings for a slide that shows [children], once it settled.
  Future<List<LintFinding>> lintOf(
    List<Widget> children, {
    Brightness brightness = Brightness.light,
  }) async {
    final take = await takeOf(Still(children), brightness: brightness);
    return take.frame().lint();
  }
}

/// Findings by what they are about.
extension FindingsByRule on List<LintFinding> {
  Iterable<String> get rules => map((finding) => finding.rule);

  /// The findings of [rule].
  List<LintFinding> of(String rule) =>
      where((finding) => finding.rule == rule).toList();
}
