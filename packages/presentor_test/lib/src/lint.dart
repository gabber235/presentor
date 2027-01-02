import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/frame/frame.dart";
import "package:presentor_test/src/lint_level.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/take.dart";

/// One layout problem a [Frame] shows, such as text that a box covers.
class LintFinding {
  /// Creates a finding of [rule] about [shapes].
  const LintFinding({
    required this.rule,
    required this.level,
    required this.message,
    required this.shapes,
    this.moment,
  });

  /// The short name of the rule that found it, such as `overlap`.
  final String rule;

  /// How serious the problem is.
  final LintLevel level;

  /// What is wrong, naming the shapes it is about.
  final String message;

  /// The shapes it is about.
  final List<Shape> shapes;

  /// Where it was first seen, when it was found on a [Take].
  final Moment? moment;

  LintFinding _at(Moment moment) => LintFinding(
    rule: rule,
    level: level,
    message: message,
    shapes: shapes,
    moment: moment,
  );

  /// The finding as JSON, for the `deck` command's report.
  Map<String, Object?> toJson() => {
    "rule": rule,
    "level": level.name,
    "message": message,
    ...?moment?.toJson(),
  };

  @override
  String toString() {
    final at = moment == null ? "" : " at $moment";
    return "${level.name} $rule$at: $message";
  }
}

/// Layout checks of a frame.
extension FrameLint on Frame {
  /// Every layout problem this frame shows:
  ///
  /// - `overlap`: text that another text or a filled shape covers in part,
  ///   so it is hard to read: a shape painted in front of it, or a filled
  ///   shape behind it that only reaches under an edge of it. A filled
  ///   shape behind text that holds the middle of the text, such as a card
  ///   or a packet with its number, is what the text is written on. A shape
  ///   behind that an opaque fill painted after it covers where it meets
  ///   the text, such as an older card under the card a caption is on,
  ///   cannot be seen there. A painted shape is judged by its outline, so a
  ///   circle leaves its corners free, and one painted with a shader behind a
  ///   text is left out, since nobody can tell where it fades away. So is a
  ///   tip over a text that covers less than a tenth of a letter, a text whose lines or
  ///   letters are set so close that they only touch the next text, the room
  ///   below the letters of a word that has none reaching there, and what
  ///   stands in the line of the text itself, such as a [WidgetSpan].
  /// - `cut`: text that the canvas edge or a clip cuts off.
  /// - `small`: text drawn smaller than a sixtieth of the canvas height, too
  ///   small to read from the back of a room, one finding per family of
  ///   texts and size.
  /// - `touch`: shapes named with [Inspect] or `inspectAs` that keep less
  ///   than [touchGap] pixels apart or run into each other, such as packets
  ///   that should keep a gap, one finding per pair of families. A line is
  ///   judged by where it runs, not by its box, and a line that ends on a
  ///   shape or on the end of another line is joined to it on purpose,
  ///   such as the curve of a chart on the dot of its last value. The data
  ///   of one chart, its series ([Plot.drawSeries]) and their dots, may
  ///   cross.
  /// - `contrast`: text whose colour, after its opacity, has a contrast
  ///   ratio below 3:1 against what it is written on: the topmost filled
  ///   shape painted before it that holds its middle, else the background.
  ///   Text whose colour or backdrop is not known, such as text a painter
  ///   draws or text on a picture, is left out.
  /// - `escape`: a shape that is seen outside the [Inspect] region it is in.
  ///   An actor names a part too, but moves and draws where it likes, so it
  ///   is no border ([Inspect.isBorder]).
  ///   What a clip of the region cuts away is not seen, so it does not
  ///   count; `cut` reports text that loses a part that way.
  /// - `overflow`: a box whose content does not fit in it, which Flutter
  ///   marks with yellow and black stripes ([ShapeKind.overflow]), such as
  ///   a row too narrow for its text, with the region it is in and how far
  ///   its content reaches past which edge.
  ///
  /// Shapes drawn at less than a third of their opacity are left out of
  /// `overlap`, `touch` and `contrast`, since they are fading or in the
  /// background, and so is a fill in front of a text that lets more than two
  /// thirds of it through, such as the clear middle of a gradient that dims the
  /// edges of a picture. `overlap`, `touch` and `contrast` judge each page of a
  /// slide on its own ([Shape.page]) with the actors over it, so while the
  /// deck turns from one slide to the next, the page that leaves is never
  /// judged against the page that comes. Sizes, gaps and ratios are compared as they are printed,
  /// rounded, so a message never contradicts itself.
  List<LintFinding> lint() => [
    ..._overlaps(),
    ..._cuts(),
    ..._small(),
    ..._touching(),
    ..._contrasts(),
    ..._escapes(),
    ..._overflows(),
  ];

  /// The gap in pixels that named shapes keep at least, below which
  /// `touch` reports them.
  static const touchGap = 2;

  /// The lowest contrast ratio `contrast` accepts, the one WCAG asks of
  /// large text.
  static const readableContrast = 3.0;

  Iterable<LintFinding> _overlaps() sync* {
    final visible = [
      for (final (index, shape) in shapes.indexed)
        if (shape.opacity >= _faded && (shape.isText || shape.solid))
          (index, shape),
    ];
    for (final (textIndex, text) in visible) {
      if (!text.isText) continue;
      final isOnFills = _liesOnFills(text, textIndex);
      for (final (otherIndex, other) in visible) {
        if (identical(text, other) || !text.meets(other)) continue;
        if (other.isText && otherIndex < textIndex) continue;
        if (text.isPieceOf(other) || text.holds.contains(other)) continue;
        if (!_overlap(text.bounds, other.bounds)) continue;
        final behind = otherIndex < textIndex;
        if (behind && other.bounds.contains(text.bounds.center)) continue;
        if (behind && (other.isBlend || isOnFills)) continue;
        final shared = text.bounds.intersect(other.bounds);
        if (other.isText && text.onlyTouches(other)) continue;
        if (!behind && other.hides(shared) < _faded) continue;
        final covered = text.sharedArea(other);
        final tip = behind ? 0.0 : text.letterArea * _tipShare;
        if (covered <= tip) continue;
        if (behind && _hidden(shared, between: (otherIndex, textIndex))) {
          continue;
        }
        // A shape behind that only reaches under the edge of the text, such
        // as a dot right next to a label, crowds it but leaves it readable.
        final edge =
            behind &&
            covered < _edgeShare * text.bounds.width * text.bounds.height;
        yield LintFinding(
          rule: "overlap",
          level: edge ? LintLevel.warning : LintLevel.problem,
          message: edge
              ? "${text.describe} has ${other.describe} behind its edge"
              : "${text.describe} is covered by ${other.describe} "
                    "${behind ? "behind" : "in front of"} it",
          shapes: [text, other],
        );
      }
    }
  }

  /// Whether fills painted before the text at [index] hold all of it together
  /// and it can be read on each, such as a title over the folds of a curtain.
  bool _liesOnFills(Shape text, int index) {
    final ink = text.color;
    if (ink == null) return false;
    final below = [
      for (final shape in shapes.take(index))
        if (shape.solid &&
            !shape.isText &&
            shape.opacity >= 1 &&
            shape.color?.a == 1 &&
            shape.meets(text))
          shape,
    ];
    return text.bounds.grid.where(text.contains).every((point) {
      final fill = below.reversed
          .where((shape) => shape.contains(point))
          .firstOrNull
          ?.color;
      return fill != null &&
          ink.over(fill, text.opacity).contrastWith(fill) >= readableContrast;
    });
  }

  /// Whether an opaque fill painted after the shape at the first index of
  /// [between] and before the one at the second, and seen with the second,
  /// covers all of [area], so the first cannot be seen there.
  bool _hidden(Rect area, {required (int, int) between}) {
    final (first, last) = between;
    for (var index = first + 1; index < last; index++) {
      final shape = shapes[index];
      if (shape.meets(shapes[last]) &&
          shape.solid &&
          !shape.isText &&
          shape.opacity >= 1 &&
          shape.color?.a == 1 &&
          _contains(shape.bounds, area)) {
        return true;
      }
    }
    return false;
  }

  Iterable<LintFinding> _cuts() sync* {
    for (final shape in shapes) {
      if (!shape.isText || !shape.isCut) continue;
      final edge = _touchesEdge(shape.bounds) ? "the canvas edge" : "a clip";
      yield LintFinding(
        rule: "cut",
        level: LintLevel.problem,
        message: "${shape.describe} is cut off by $edge",
        shapes: [shape],
      );
    }
  }

  Iterable<LintFinding> _small() sync* {
    final readable = (canvas.height / 60).round();
    // Texts of one family at one size make one finding, so a row of
    // numbered packets reads as one problem.
    final families = <(String, int), List<Shape>>{};
    for (final shape in shapes) {
      final size = shape.fontSize?.round();
      if (shape.kind != ShapeKind.text || size == null || size >= readable) {
        continue;
      }
      families
          .putIfAbsent((_family(shape.label ?? ""), size), () => [])
          .add(shape);
    }
    for (final MapEntry(key: (family, size), value: texts)
        in families.entries) {
      final first = texts.first;
      yield LintFinding(
        rule: "small",
        level: LintLevel.warning,
        message: texts.length == 1
            ? "${first.describe} is drawn at $size px, below $readable px"
            : '${texts.length} texts "${_short(family)}" are drawn at '
                  "$size px, below $readable px, first ${first.describe}",
        shapes: texts,
      );
    }
  }

  Iterable<LintFinding> _touching() sync* {
    final named = [
      for (final shape in shapes)
        if (shape.label != null &&
            !shape.isText &&
            shape.kind != ShapeKind.region &&
            shape.opacity >= _faded)
          shape,
    ];
    // Pairs from the same families, such as packets of one queue, make one
    // finding, so a row of packets without gaps reads as one problem.
    final families = <String, List<(Shape, Shape, int)>>{};
    for (var first = 0; first < named.length; first++) {
      for (var second = first + 1; second < named.length; second++) {
        final (a, b) = (named[first], named[second]);
        if (!a.meets(b) || a.isJoinedTo(b) || a.isDataWith(b)) continue;
        // The boxes of two shapes are never further apart than the shapes.
        if (_gap(a.bounds, b.bounds).round() >= touchGap) continue;
        final gap = switch ((a.line, b.line)) {
          (final first?, final second?) => _piecesGap(first, second),
          (final line?, null) => _areaGap(line, b.bounds),
          (null, final line?) => _areaGap(line, a.bounds),
          (null, null) => _gap(a.bounds, b.bounds),
        }.round();
        if (gap >= touchGap) continue;
        families
            .putIfAbsent("${_family(a.label!)}|${_family(b.label!)}", () => [])
            .add((a, b, gap));
      }
    }
    for (final pairs in families.values) {
      final (a, b, gap) = pairs.first;
      final spacing = switch (gap) {
        < 0 => "runs into",
        0 => "touches",
        _ => "is $gap px from",
      };
      yield LintFinding(
        rule: "touch",
        level: LintLevel.warning,
        message: pairs.length == 1
            ? "${a.describe} $spacing ${b.describe}, "
                  "less than $touchGap px apart"
            : '${pairs.length} pairs of ${a.kind.name} "${_family(a.label!)}" '
                  "keep less than $touchGap px apart, first ${a.describe} "
                  "$spacing ${b.describe}",
        shapes: {
          for (final (a, b, _) in pairs) ...[a, b],
        }.toList(),
      );
    }
  }

  /// The part of a text's area below which a shape behind it only reaches
  /// under its edge.
  static const _edgeShare = 0.1;

  /// The part of a letter's area below which a shape only touches a text with
  /// a tip.
  static const _tipShare = 0.1;

  Iterable<LintFinding> _contrasts() sync* {
    // Texts of one family make one finding with the worst of them first, so
    // a row of numbered packets on light colours reads as one problem.
    final families = <String, List<(Shape, Shape?, double)>>{};
    for (final (index, text) in shapes.indexed) {
      final ink = text.color;
      if (!text.isText || ink == null || text.opacity < _faded) continue;
      final backdrop = shapes
          .take(index)
          .lastWhere(
            (shape) =>
                shape.meets(text) &&
                shape.solid &&
                !shape.isText &&
                shape.bounds.contains(text.bounds.center),
            orElse: () => text,
          );
      final behind = identical(backdrop, text)
          ? background
          : backdrop.color?.over(background, backdrop.opacity);
      if (behind == null) continue;
      final ratio = ink.over(behind, text.opacity).contrastWith(behind);
      if (double.parse(ratio.toStringAsFixed(1)) >= readableContrast) {
        continue;
      }
      families.putIfAbsent(_family(text.label ?? ""), () => []).add((
        text,
        identical(backdrop, text) ? null : backdrop,
        ratio,
      ));
    }
    final below = "below ${readableContrast.toStringAsFixed(0)}:1";
    for (final MapEntry(key: family, value: texts) in families.entries) {
      texts.sort((a, b) => a.$3.compareTo(b.$3));
      final (text, backdrop, ratio) = texts.first;
      final against = backdrop?.describe ?? "the background";
      final worst =
          "${text.describe} has a contrast of ${ratio.toStringAsFixed(1)}:1 "
          "against $against";
      yield LintFinding(
        rule: "contrast",
        level: LintLevel.problem,
        message: texts.length == 1
            ? "$worst, $below"
            : '${texts.length} texts "${_short(family)}" have a contrast '
                  "$below, worst $worst",
        shapes: [
          for (final (text, backdrop, _) in texts) ...[text, ?backdrop],
        ],
      );
    }
  }

  /// [label] with its numbers replaced by `*`, so "packet 3" and "packet 4"
  /// are of one family.
  static String _family(String label) =>
      label.replaceAll(RegExp("[0-9]+"), "*");

  Iterable<LintFinding> _escapes() sync* {
    for (final shape in shapes) {
      if (shape.kind == ShapeKind.region) continue;
      for (final region in shape.regions) {
        if (!region.isBorder) continue;
        // A region that is not seen, all of it clipped away, has no room
        // to leave.
        if (region.bounds.isEmpty) continue;
        if (_contains(region.bounds.inflate(1), shape.bounds)) continue;
        yield LintFinding(
          rule: "escape",
          level: LintLevel.warning,
          message: '${shape.describe} leaves the region "${region.label}"',
          shapes: [shape, region],
        );
      }
    }
  }

  Iterable<LintFinding> _overflows() sync* {
    for (final shape in shapes) {
      final reach = shape.overflow;
      if (shape.kind != ShapeKind.overflow || reach == null) continue;
      final region = shape.within.isEmpty
          ? ""
          : ' in the region "${shape.within.last}"';
      final sides = [
        for (final (side, pixels) in [
          ("left", reach.left),
          ("top", reach.top),
          ("right", reach.right),
          ("bottom", reach.bottom),
        ])
          if (pixels > 0) "${_pixels(pixels)} px on the $side",
      ];
      yield LintFinding(
        rule: "overflow",
        level: LintLevel.problem,
        message:
            "${shape.describe}$region overflowed"
            "${sides.isEmpty ? "" : " by ${sides.join(" and ")}"}",
        shapes: [shape],
      );
    }
  }

  /// [pixels] as a message prints them: whole above ten, with one decimal
  /// below, so a sliver of a pixel never reads as 0.
  static String _pixels(double pixels) =>
      pixels >= 10 ? "${pixels.round()}" : pixels.toStringAsFixed(1);

  bool _touchesEdge(Rect bounds) =>
      bounds.left <= 0.5 ||
      bounds.top <= 0.5 ||
      bounds.right >= canvas.width - 0.5 ||
      bounds.bottom >= canvas.height - 0.5;
}

/// Layout checks of a slide over time.
extension TakeLint on Take {
  /// The pictures shown now that tell nothing to whoever cannot see them.
  ///
  /// An [Image] says what it shows with its [Image.semanticLabel]. One that
  /// only decorates says so with [Image.excludeFromSemantics]. A label on
  /// something around it, such as a [Semantics] widget, covers it too.
  Iterable<LintFinding> _undescribed() sync* {
    final pictures = <Image>[];
    void look(Element element) {
      switch (element.widget) {
        case ExcludeSemantics(excluding: true) ||
            Offstage(offstage: true) ||
            Opacity(opacity: 0):
          return;
        case Semantics(:final properties)
            when properties.label?.isNotEmpty ?? false:
          return;
        case final Image image:
          if (image.semanticLabel == null && !image.excludeFromSemantics) {
            pictures.add(image);
          }
          return;
        default:
          element.visitChildElements(look);
      }
    }

    canvasElement.visitChildElements(look);
    for (final image in pictures) {
      yield LintFinding(
        rule: "alt",
        level: LintLevel.warning,
        message:
            "${image.image} says nothing to who cannot see it: give it a "
            "semanticLabel, or excludeFromSemantics when it only decorates",
        shapes: const [],
      );
    }
  }

  /// The layout problems of every stage of the slide, or of each of
  /// [stages] when given, counting from 0, each reported once with the
  /// stage and moment it was first seen. Stages past the slide's end are
  /// left out.
  ///
  /// It looks at each stage once it has animated, when it rests while the
  /// presenter talks, and one and two seconds later, for what keeps moving
  /// in the background. Mid motion, things that cover each other, fade,
  /// slide in cut off or pass close by are what motion looks like, so at
  /// rest it judges only what stands still: a problem with a shape that has
  /// moved [step] later (a packet of a loop flying past) is left out.
  /// Rules that are wrong whether a shape moves or not ([_wrongInMotion],
  /// such as a box its content overflows) are always judged. With
  /// [during], it also looks at every [step] while the stage animates, for
  /// those rules alone.
  ///
  /// Leaves the take at the end of its last stage.
  Future<List<LintFinding>> lint({
    bool during = false,
    Duration step = const Duration(milliseconds: 100),
    Iterable<int>? stages,
  }) async {
    final found = <String, List<LintFinding>>{};
    for (final (stage, steps) in script.indexed) {
      if (stages != null && !stages.contains(stage)) continue;
      final end = steps.duration;
      final rest = [
        for (final extra in const [0, 1, 2]) end + Duration(seconds: extra),
      ];
      final moments = [
        if (during)
          // On the frame grid, so each moment plays on from the last.
          for (var time = Duration.zero; time < end; time += step) time.onFrame,
        ...rest,
      ];
      for (final time in moments) {
        await seek(stage: stage, time: time);
        var findings = [...frame().lint(), ..._undescribed()];
        if (rest.contains(time)) {
          await seek(stage: stage, time: (time + step).onFrame);
          final later = frame().shapes;
          findings = [
            for (final finding in findings)
              if (_wrongInMotion.contains(finding.rule) ||
                  finding.shapes.every((shape) => shape.standsIn(later)))
                finding,
          ];
        } else {
          findings = [
            for (final finding in findings)
              if (_wrongInMotion.contains(finding.rule)) finding,
          ];
        }
        // Merged with what earlier moments found, never within one frame:
        // two texts a painter draws without a name share a key, and both
        // are problems.
        final now = <String, List<LintFinding>>{};
        for (final finding in findings) {
          if (found.containsKey(finding._key)) continue;
          now
              .putIfAbsent(finding._key, () => [])
              .add(finding._at(Moment(stage, time)));
        }
        found.addAll(now);
      }
    }
    return [for (final findings in found.values) ...findings]._byText;
  }
}

extension on List<LintFinding> {
  /// These findings with everything that covers one text at one moment in one
  /// of them, so a panel with many parts over a text reads as one problem.
  List<LintFinding> get _byText {
    final covers = <(Shape, LintLevel), List<LintFinding>>{};
    final merged = <List<LintFinding>>[];
    for (final finding in this) {
      if (finding.rule != "overlap") {
        merged.add([finding]);
        continue;
      }
      final key = (finding.shapes.first, finding.level);
      final known = covers[key];
      if (known != null) {
        known.add(finding);
        continue;
      }
      merged.add(covers[key] = [finding]);
    }
    return [
      for (final findings in merged)
        if (findings.length == 1)
          findings.single
        else
          LintFinding(
            rule: findings.first.rule,
            level: findings.first.level,
            message:
                "${findings.first.message}, and by ${findings.length - 1} more",
            shapes: {
              for (final finding in findings) ...finding.shapes,
            }.toList(),
            moment: findings.first.moment,
          ),
    ];
  }
}

/// The rules whose findings are wrong whether their shapes move or not.
///
/// Only `overflow`: a box its content does not fit is laid out wrong in
/// every frame it shows, and no motion means it. The others report what
/// motion looks like on its way: `overlap` and `touch` when things pass
/// each other, `contrast` while text fades, `cut` while text slides in from
/// an edge or crosses the edge of a card that clips it, `small` while text
/// scales in, and `escape` while a shape comes into its region from
/// outside. What they find at rest on shapes that stand still is judged.
const _wrongInMotion = {"overflow"};

/// Opacity below which a shape counts as fading or in the background.
const _faded = 1 / 3;

/// Whether [a] and [b] share an area of more than a pixel each way.
bool _overlap(Rect a, Rect b) {
  final shared = a.intersect(b);
  return shared.width > 1 && shared.height > 1;
}

/// How far apart [a] and [b] are along the axis that parts them, negative
/// when they share an area.
double _gap(Rect a, Rect b) => max(
  max(b.left - a.right, a.left - b.right),
  max(b.top - a.bottom, a.top - b.bottom),
);

/// How far apart lines of the straight pieces [a] and [b] are, negative
/// when they cross or run into each other.
double _piecesGap(List<LineEnds> a, List<LineEnds> b) {
  var gap = double.infinity;
  for (final first in a) {
    for (final second in b) {
      gap = min(gap, _lineGap(first, second));
    }
  }
  return gap;
}

/// How far a line of the straight pieces [line] is from [area], negative
/// when it runs into it.
double _areaGap(List<LineEnds> line, Rect area) {
  final corners = [
    area.topLeft,
    area.topRight,
    area.bottomRight,
    area.bottomLeft,
  ];
  var gap = double.infinity;
  for (final piece in line) {
    if (area.contains(piece.from) || area.contains(piece.to)) {
      return -piece.halfWidth;
    }
    for (final (index, corner) in corners.indexed) {
      final edge = (from: corner, to: corners[(index + 1) % 4], halfWidth: 0.0);
      gap = min(gap, _lineGap(piece, edge));
    }
  }
  return gap;
}

/// How far apart the strokes of lines [a] and [b] are, negative when they
/// cross or run into each other.
double _lineGap(LineEnds a, LineEnds b) {
  double cross(Offset o, Offset p, Offset q) =>
      (p.dx - o.dx) * (q.dy - o.dy) - (p.dy - o.dy) * (q.dx - o.dx);
  final crosses =
      cross(a.from, a.to, b.from) * cross(a.from, a.to, b.to) < 0 &&
      cross(b.from, b.to, a.from) * cross(b.from, b.to, a.to) < 0;
  final reach = a.halfWidth + b.halfWidth;
  if (crosses) return -reach;
  double toSegment(Offset point, LineEnds line) {
    final way = line.to - line.from;
    final length = way.distanceSquared;
    if (length == 0) return (point - line.from).distance;
    final along =
        ((point - line.from).dx * way.dx + (point - line.from).dy * way.dy) /
        length;
    return (point - (line.from + way * along.clamp(0.0, 1.0))).distance;
  }

  return [
        toSegment(a.from, b),
        toSegment(a.to, b),
        toSegment(b.from, a),
        toSegment(b.to, a),
      ].reduce(min) -
      reach;
}

bool _contains(Rect outer, Rect inner) =>
    outer.left <= inner.left + 0.5 &&
    outer.top <= inner.top + 0.5 &&
    outer.right >= inner.right - 0.5 &&
    outer.bottom >= inner.bottom - 0.5;

extension on LintFinding {
  /// What makes two findings the same problem when a take is checked at
  /// many moments: the rule and the families of the shapes, so packets that
  /// move on, or a row that gains a member, are not reported again.
  String get _key => [
    rule,
    if (shapes.isEmpty) message,
    ...{
      for (final shape in shapes)
        "${shape.kind.name}:${FrameLint._family(shape.label ?? "")}:"
            "${shape.source}",
    },
  ].join("|");
}

extension on Shape {
  /// Whether this shape is still where it was among [later], the shapes of
  /// a frame a moment on.
  bool standsIn(List<Shape> later) => later.any(
    (other) =>
        other.kind == kind &&
        other.source == source &&
        other.label == label &&
        (other.bounds.topLeft - bounds.topLeft).distance <= 0.5 &&
        (other.bounds.bottomRight - bounds.bottomRight).distance <= 0.5,
  );

  /// Whether lint judges this shape and [other] together: shapes of one
  /// page, or a shape and an actor over the pages. While the deck turns
  /// from one slide to the next, the page that leaves and the page that
  /// comes are each judged on their own, never against each other.
  bool meets(Shape other) =>
      page == null || other.page == null || page == other.page;

  /// Whether this shape and [other] are data of one chart, which may cross
  /// as data does.
  bool isDataWith(Shape other) => chart != null && chart == other.chart;

  /// Whether this shape and [other] are joined at the end of a line, as
  /// drawn on purpose: a line that ends on a shape, such as a curve of a
  /// chart on the dot of its last value, or two lines that share an end,
  /// such as the pieces of one curve.
  bool isJoinedTo(Shape other) {
    final (mine, theirs) = (line?.ends, other.line?.ends);
    if (mine != null && theirs != null) {
      final reach = line!.first.halfWidth + other.line!.first.halfWidth;
      return mine.any(
        (end) => theirs.any((their) => (end - their).distance <= reach),
      );
    }
    if (mine != null) return mine.any(other.bounds.contains);
    if (theirs != null) return theirs.any(bounds.contains);
    return false;
  }

  /// Whether this text and [other] are pieces of one word that one text
  /// draws side by side, such as a word whose letters a letter text draws
  /// apart while they look different: their glyphs touch as the font sets
  /// them, which is no text covering another. Pieces whose middles reach
  /// into each other, such as a letter that moves onto its neighbour, are
  /// not side by side.
  bool isPieceOf(Shape other) =>
      kind == ShapeKind.text &&
      other.kind == ShapeKind.text &&
      label != null &&
      label == other.label &&
      source == other.source &&
      listEquals(regions, other.regions) &&
      !bounds.contains(Offset(other.bounds.center.dx, bounds.center.dy)) &&
      !other.bounds.contains(Offset(bounds.center.dx, other.bounds.center.dy));

  /// Whether a shader paints it, whose colours and clear parts nobody knows,
  /// such as a glow that fades out to its edge.
  bool get isBlend =>
      !isText && color == null && strength == null && outline != null;

  /// About the area of one of its letters, in pixels of the canvas.
  double get letterArea {
    final size = min(fontSize ?? double.infinity, bounds.height);
    return size * size;
  }

  /// How many pixels of the canvas this shape and [other] both hold.
  double sharedArea(Shape other) {
    final shared = bounds.intersect(other.bounds);
    final points = shared.grid.where(
      (point) => contains(point) && other.contains(point),
    );
    return shared.width * shared.height * points.length / Grid.points;
  }

  /// Whether this text and [other] only touch, as tight lines and letters
  /// do: the area of a line holds room that most of its letters leave free.
  bool onlyTouches(Shape other) {
    final shared = bounds.intersect(other.bounds);
    final height = min(bounds.height, other.bounds.height);
    return shared.height < height * 0.2 || shared.width < height * 0.1;
  }

  /// The shape for a message: its text or name, what it is and where.
  String get describe {
    final where = "at ${bounds.left.round()},${bounds.top.round()}";
    final size = "${bounds.width.round()}x${bounds.height.round()}";
    final name = switch (label) {
      _ when kind == ShapeKind.icon => "icon",
      _ when kind == ShapeKind.overflow => source,
      final label? when isText => '"${_short(label)}"',
      final label? => '${kind.name} "$label"',
      null => kind.name,
    };
    return "$name ($size $where)";
  }
}

/// Points spread evenly over an area.
extension Grid on Rect {
  static const _side = 24;

  /// How many points [grid] gives.
  static const points = _side * _side;

  /// The points.
  Iterable<Offset> get grid sync* {
    for (var row = 0; row < _side; row++) {
      for (var column = 0; column < _side; column++) {
        yield Offset(
          left + width * (column + 0.5) / _side,
          top + height * (row + 0.5) / _side,
        );
      }
    }
  }
}

extension on List<LineEnds> {
  /// Where a line of these straight pieces starts and ends.
  List<Offset> get ends => [first.from, last.to];
}

/// [text] on one line, cut short to 40 characters.
String _short(String text) {
  final line = text.replaceAll("\n", " ");
  return line.length <= 40 ? line : "${line.substring(0, 37)}...";
}

extension on Color {
  /// This colour drawn at [opacity] over [below], or as it is when nothing
  /// is known to be below it.
  Color over(Color? below, double opacity) => below == null
      ? withValues(alpha: 1)
      : Color.alphaBlend(withValues(alpha: a * opacity), below);

  /// The contrast ratio of this colour and [other], from 1 to 21, as WCAG
  /// defines it from their relative luminance.
  double contrastWith(Color other) {
    final (light, dark) = (computeLuminance(), other.computeLuminance());
    return (max(light, dark) + 0.05) / (min(light, dark) + 0.05);
  }
}
