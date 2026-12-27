import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";

/// Names a part of a slide, such as "queue rail" or "upload card", for the
/// tools that check a slide's layout.
///
/// It changes nothing about how [child] looks. A layout check reports the
/// part by its [name], and knows which named parts every text and shape is
/// in, so a slide's own checks can say things like "every packet stays
/// inside the queue rail".
class Inspect extends SingleChildRenderObjectWidget {
  /// Names [child] [name] for layout reports.
  const Inspect({required this.name, this.meant, super.child, super.key});

  /// What the part is called in layout reports.
  final String name;

  /// An overlap of this part that is meant, so a check does not count it as
  /// a problem.
  final MeantOverlap? meant;

  @override
  RenderInspect createRenderObject(BuildContext context) =>
      RenderInspect(name, meant: meant);

  @override
  void updateRenderObject(BuildContext context, RenderInspect renderObject) {
    renderObject
      ..name = name
      ..meant = meant;
  }
}

/// Says that a named part of a slide overlaps one other named part on
/// purpose, such as a word that a planet hides until the next step.
///
/// It stands on either of the two: on a widget as [Inspect.meant], or on what
/// a painter draws next as the `meant` of [InspectCanvas.inspectAs]. A layout
/// check still lists the overlap, with the reason, and reports any other
/// overlap of the two parts as before. It warns about a mark whose two parts
/// never overlap, so it cannot outlive what it was for.
@immutable
class MeantOverlap {
  /// Means the overlap with the part called [other], [because] of a reason.
  const MeantOverlap(this.other, {required this.because})
    : assert(because != "", "Say why the overlap is meant");

  /// The name of the part it may overlap.
  final String other;

  /// Why the overlap is meant, for who reads the report.
  final String because;
}

/// The render object of [Inspect]: lays out and paints exactly like its
/// child, and carries the [name] for layout checks.
class RenderInspect extends RenderProxyBox {
  /// Creates the render object for the part called [name].
  RenderInspect(this.name, {this.meant});

  /// What the part is called in layout reports.
  String name;

  /// An overlap of this part that is meant.
  MeantOverlap? meant;
}

/// A canvas that records what is drawn on it for the tools that check a
/// slide's layout, instead of drawing it.
///
/// Painters do not use it directly; they name what they draw next with
/// [InspectCanvas.inspectAs], which does nothing on an ordinary canvas.
abstract interface class InspectingCanvas implements Canvas {
  /// Names the next thing drawn on this canvas, and says it is data of the
  /// chart that fills [chart] when given, and which overlap of it is [meant].
  /// A layer ([Canvas.saveLayer]) is one thing, with all that is drawn in it.
  void nameNext(String name, {Rect? chart, MeantOverlap? meant});

  /// Says which [words] the next text drawn on this canvas holds, in their
  /// style, so they can be judged like the words of a text widget.
  void wordsNext(InlineSpan words);
}

/// A render object that paints shapes on its own canvas, without a
/// [CustomPainter], such as the lines of [ActorEdges]. The tools that check a
/// slide's layout see a [CustomPainter]'s shapes by painting it again on an
/// [InspectingCanvas]; they see these the same way, through
/// [paintShapes].
abstract interface class ShapePainting implements RenderBox {
  /// Paints what this render object paints, at its own origin.
  void paintShapes(Canvas canvas);
}

/// A render object that can draw a stand-in in place of what is below it,
/// such as neutral words for an answer or a blur for a photo ([Secret]).
///
/// While it [covers], what is below it is not on the slide. The tools that
/// describe a slide in words (layout reports, lints) see the stand-in and
/// never read what is below it, so a report holds no more than the picture
/// shows.
abstract interface class RenderCover implements RenderBox {
  /// Whether the stand-in is drawn in place of what is below.
  bool get covers;

  /// The words the stand-in draws and the paragraph whose place they take,
  /// or `null` when it draws no words.
  ({RenderParagraph paragraph, String words})? get standInWords;

  /// Whether the stand-in is a picture that fills this box, such as a blur.
  bool get standInFills;
}

/// Names for what a [CustomPainter] draws, for layout checks.
extension InspectCanvas on Canvas {
  /// Names the next thing drawn, such as one packet of a queue, so layout
  /// reports and checks can refer to it. Costs nothing when the slide is
  /// presented; only the layout tools look at it. A layer
  /// ([Canvas.saveLayer]) is one thing, with all that is drawn in it.
  ///
  /// An overlap of it that is on purpose is given as [meant].
  ///
  /// What is data of a chart, a series as [Plot.drawSeries] draws it or a
  /// dot on one, gives the box the chart fills as [chart]: the data of one
  /// chart may cross or touch, as data does, where other lines should keep
  /// apart.
  void inspectAs(String name, {Rect? chart, MeantOverlap? meant}) {
    if (this case final InspectingCanvas canvas) {
      canvas.nameNext(name, chart: chart, meant: meant);
    }
  }
}

/// Words a painter draws, for layout checks.
extension InspectText on TextPainter {
  /// Paints this text at [offset], as [TextPainter.paint] does, and tells a
  /// canvas that checks the slide which words it draws. A check can then
  /// judge them like the words of a text widget, such as whether a font of
  /// the talk has every letter. Costs nothing when the slide is presented.
  void paintWords(Canvas canvas, Offset offset) {
    if ((canvas, text) case (final InspectingCanvas inspecting, final words?)) {
      inspecting.wordsNext(words);
    }
    paint(canvas, offset);
  }
}
