import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that shows numbers as a chart below the [title]: bars
/// that compare a few things ([ChartSlide.bars]) or lines that show how
/// something changed ([ChartSlide.lines]).
///
/// The chart is honest and reads without a legend: the scale always
/// starts at zero, every bar carries its value and every line its name, in
/// the line's own colour. Bars lie on their side when their names are long
/// or the page is narrow. The bars grow and the lines draw themselves when
/// the slide comes in.
///
/// A line may miss a value: write `null` where nothing was measured, never
/// a zero. The line stops before the gap and goes on after it, and a value
/// alone between two gaps is a dot.
///
/// ```dart
/// ChartSlide.bars(
///   id: "tiles",
///   title: "Tiles per planet",
///   values: {"Sea": 620, "Land": 310, "Ice": 94},
///   highlight: "Sea",
/// );
///
/// ChartSlide.lines(
///   id: "growth",
///   title: "Planets made per year",
///   labels: ["2023", "2024", "2025", "2026"],
///   series: {"Sea": [2, 5, 9, 14], "Land": [1, null, 6, 8]},
/// );
/// ```
class ChartSlide extends Slide {
  /// Creates a chart with one bar per entry of [values], by name.
  ///
  /// With [highlight], the bar of that name has the deck's first colour
  /// and the others stand back; without it every bar has that colour.
  ChartSlide.bars({
    required this.id,
    required this.title,
    required Map<String, num> values,
    this.unit = "",
    this.highlight,
  }) : labels = values.keys.toList(),
       series = {"": values.values.toList()},
       _lines = false;

  /// Creates a chart with one line per entry of [series], by name, each
  /// with one value per entry of [labels], or `null` where it has none.
  ChartSlide.lines({
    required this.id,
    required this.title,
    required this.series,
    required this.labels,
    this.unit = "",
  }) : highlight = null,
       _lines = true,
       assert(
         series.values.every((values) => values.length == labels.length),
         "give every line one value per label",
       );

  @override
  final String id;

  /// The heading of the slide, which says what the chart shows.
  final String title;

  /// The name of every bar, or of every point along the lines.
  final List<String> labels;

  /// The values, by the name of their line, with `null` where a line has
  /// none. Bars are one series without a name.
  final Map<String, List<num?>> series;

  /// What is written after every value, such as "%" or " km".
  final String unit;

  /// The name of the bar that stands out, if any.
  final String? highlight;

  final bool _lines;

  @override
  String get label => title;

  @override
  String get heading => title;

  /// How long a bar takes to grow or a line to draw itself.
  static const growing = Duration(milliseconds: 900);

  /// How long after each other the bars or lines start.
  static const apart = Duration(milliseconds: 90);

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final base = DefaultTextStyle.of(context).style;
    final paper = Theme.of(context).colorScheme.surface;
    final page = MediaQuery.sizeOf(context);
    final small = base.merge(tokens.small);
    final heading = base.merge(tokens.heading);
    return SlideFrame.titled(
      child: ConsumerBuilder(
        builder: (context, ref) => CustomPaint(
          size: Size.infinite,
          painter: _ChartPainter(
            lines: _lines,
            labels: labels,
            series: series,
            unit: unit,
            highlight: highlight,
            grown: [for (final signal in _grown) ref.watch(signal)],
            name: small.readableOn(page),
            tick: small.readableOn(page, share: ReadableTextStyle.label),
            value: heading.readableOn(page, share: ReadableTextStyle.leading),
            ink: tokens.ink,
            muted: tokens.muted,
            colors: [
              for (final color in tokens.shapes)
                if (_lines) tokens.readable(color, on: paper) else color,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) => [
    ref.stage(
      "chart",
      (ref) => [
        runningHeading.play(
          [
            for (final (index, signal) in _grown.indexed)
              signal(
                1,
                growing,
                from: 0,
                curve: Curves.easeOutCubic,
              ).delayed(apart * index),
          ].all(),
        ),
      ],
    ),
  ];

  late final _grown = [
    for (
      var index = 0;
      index < (_lines ? series.length : labels.length);
      index++
    )
      Signal.constant(0.0, debugLabel: "$id grown ${index + 1}"),
  ];
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.lines,
    required this.labels,
    required this.series,
    required this.unit,
    required this.highlight,
    required this.grown,
    required this.name,
    required this.tick,
    required this.value,
    required this.ink,
    required this.muted,
    required this.colors,
  });

  final bool lines;
  final List<String> labels;
  final Map<String, List<num?>> series;
  final String unit;
  final String? highlight;

  /// How far each bar or line has grown, from 0 to 1.
  final List<double> grown;
  final TextStyle name;

  /// The style of the values along the scale of a line chart.
  final TextStyle tick;
  final TextStyle value;
  final Color ink;
  final Color muted;
  final List<Color> colors;

  static const _gap = 16.0;
  static const _stroke = 10.0;

  Iterable<double> get _values => series.values.expand(
    (values) => values.nonNulls.map((value) => value.toDouble()),
  );

  /// The values of the bars, in the order of [labels].
  List<num> get _bars => [...series.values.first.nonNulls];

  /// The lowest value on the scale, which is zero unless a value is below.
  double get _low => _values.fold(0, math.min);

  /// The highest value on the scale, which is zero unless a value is above.
  double get _high {
    final high = _values.fold(0.0, math.max);
    return high == _low ? _low + 1 : high;
  }

  /// [value] as the chart writes it: with as few decimals as say it
  /// exactly, up to three figures that say something, and as a power of
  /// ten when it is too small or too large to write out. [like] is the
  /// value that decides between the two, such as the step of a scale,
  /// whose lines then all read alike.
  String _written(num value, {num? like}) {
    if (value == 0) return "0$unit";
    final size = (like ?? value).abs();
    final power = size < 1e-4 || size >= 1e15;
    final most = power
        ? 2
        : math.max(2, 2 - (math.log(value.abs()) / math.ln10).floor());
    String write(int decimals) => power
        ? value.toStringAsExponential(decimals)
        : value.toStringAsFixed(decimals);
    final decimals = Iterable<int>.generate(most).firstWhere(
      (decimals) =>
          (double.parse(write(decimals)) - value).abs() <= value.abs() * 1e-9,
      orElse: () => most,
    );
    return "${write(decimals)}$unit";
  }

  TextPainter _text(
    String text,
    TextStyle style, {
    double width = double.infinity,
    TextAlign align = TextAlign.left,
    int? lines,
  }) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textAlign: align,
    maxLines: lines,
    ellipsis: lines == null ? null : "\u2026",
  )..layout(maxWidth: width);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || labels.isEmpty || series.isEmpty) return;
    if (lines) return _paintLines(canvas, size);
    final slot = size.width / labels.length;
    final upright =
        _widest(value) <= slot * 0.92 &&
        labels.every((label) {
          final painter = _text(label, name, width: slot * 0.92);
          final fits =
              painter.minIntrinsicWidth <= slot * 0.92 &&
              painter.computeLineMetrics().length <= 2;
          painter.dispose();
          return fits;
        });
    if (upright) return _paintColumns(canvas, size);
    _paintRows(canvas, size);
  }

  Color _barColor(int index) {
    final highlight = this.highlight;
    if (highlight == null || labels[index] == highlight) return colors.first;
    return colors.first.withValues(alpha: 0.32);
  }

  Color _valueColor(int index, double shown) =>
      (highlight == null || labels[index] == highlight ? ink : muted)
          .withValues(alpha: shown);

  void _paintColumns(Canvas canvas, Size size) {
    final values = _bars;
    final slot = size.width / labels.length;
    final names = [
      for (final label in labels)
        _text(label, name, width: slot * 0.92, align: TextAlign.center),
    ];
    final namesHeight = names.map((painter) => painter.height).reduce(math.max);
    final line = _text("0", value).height;
    final above = _high > 0 ? line + 4 : 0.0;
    final below = _low < 0 ? line + 4 : 0.0;
    final plot = size.height - namesHeight - _gap;
    final usable = plot - above - below;
    final zero = above + usable * _high / (_high - _low);
    final bar = math.min(slot * 0.78, 420.0);
    for (final (index, amount) in values.indexed) {
      final shown = grown[index].clamp(0.0, 1.0);
      final length = usable * amount.abs() / (_high - _low) * shown;
      final left = slot * index + (slot - bar) / 2;
      final rect = amount >= 0
          ? Rect.fromLTWH(left, zero - length, bar, length)
          : Rect.fromLTWH(left, zero, bar, length);
      const corner = Radius.circular(16);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: amount >= 0 ? corner : Radius.zero,
          topRight: amount >= 0 ? corner : Radius.zero,
          bottomLeft: amount >= 0 ? Radius.zero : corner,
          bottomRight: amount >= 0 ? Radius.zero : corner,
        ),
        Paint()..color = _barColor(index),
      );
      final written = _text(
        _written(amount),
        value.copyWith(color: _valueColor(index, shown)),
      );
      written
        ..paintNamed(
          canvas,
          Offset(
            slot * index + (slot - written.width) / 2,
            amount >= 0 ? rect.top - written.height - 4 : rect.bottom + 4,
          ),
        )
        ..dispose();
      names[index]
        ..paintNamed(
          canvas,
          Offset(slot * index + (slot - names[index].width) / 2, plot + _gap),
        )
        ..dispose();
    }
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()
        ..color = ink
        ..strokeWidth = 3,
    );
  }

  /// The width below which the name of a lying bar stands above it.
  static const _narrow = 900.0;

  /// The least share of the width lying bars need beside their names,
  /// below which the names stand above them.
  static const _least = 0.3;

  /// The width of the widest written value of the bars in [style].
  double _widest(TextStyle style) => _bars
      .map((amount) {
        final painter = _text(_written(amount), style);
        final width = painter.width;
        painter.dispose();
        return width;
      })
      .reduce(math.max);

  void _paintRows(Canvas canvas, Size size) {
    final values = _bars;
    final row = size.height / labels.length;
    final beside = [
      for (final label in labels) _text(label, name, width: size.width * 0.36),
    ];
    final besideWidth = beside.map((painter) => painter.width).reduce(math.max);
    for (final painter in beside) {
      painter.dispose();
    }
    final spare =
        size.width - besideWidth - (_widest(value) + _gap) * (_low < 0 ? 2 : 1);
    if (size.width < _narrow || spare < size.width * _least) {
      return _paintStackedRows(canvas, size);
    }
    final room = Size(size.width * 0.36, row * 0.9);
    final fitted = name.fitting(labels, room, largest: 1);
    final figure = value.fitting(
      values.map(_written),
      Size(size.width, row * 0.9),
      largest: 1,
    );
    final widest = _widest(figure);
    final names = [
      for (final label in labels) _text(label, fitted, width: room.width),
    ];
    final namesWidth =
        names.map((painter) => painter.width).reduce(math.max) + _gap;
    final left = namesWidth + (_low < 0 ? widest + _gap : 0);
    final usable = size.width - left - widest - _gap;
    final zero = left + usable * -_low / (_high - _low);
    final bar = (row * 0.7).clamp(_stroke * 2, 200.0);
    for (final (index, amount) in values.indexed) {
      final shown = grown[index].clamp(0.0, 1.0);
      final length = usable * amount.abs() / (_high - _low) * shown;
      final middle = row * (index + 0.5);
      final rect = amount >= 0
          ? Rect.fromLTWH(zero, middle - bar / 2, length, bar)
          : Rect.fromLTWH(zero - length, middle - bar / 2, length, bar);
      canvas.drawRRect(_lying(rect, amount), Paint()..color = _barColor(index));
      final written = _text(
        _written(amount),
        figure.copyWith(color: _valueColor(index, shown)),
      );
      written
        ..paintNamed(
          canvas,
          Offset(
            amount >= 0 ? rect.right + _gap : rect.left - _gap - written.width,
            middle - written.height / 2,
          ),
        )
        ..dispose();
      names[index]
        ..paintNamed(canvas, Offset(0, middle - names[index].height / 2))
        ..dispose();
    }
    canvas.drawLine(
      Offset(zero, 0),
      Offset(zero, size.height),
      Paint()
        ..color = ink
        ..strokeWidth = 3,
    );
  }

  /// A lying bar of [amount]: round at the end away from the axis.
  RRect _lying(Rect rect, num amount) {
    const corner = Radius.circular(16);
    return RRect.fromRectAndCorners(
      rect,
      topRight: amount >= 0 ? corner : Radius.zero,
      bottomRight: amount >= 0 ? corner : Radius.zero,
      topLeft: amount >= 0 ? Radius.zero : corner,
      bottomLeft: amount >= 0 ? Radius.zero : corner,
    );
  }

  /// The share of a row that the name and the value above a bar may take.
  static const _wordsShare = 0.68;

  /// Lying bars on a page too narrow for names beside them: the name and
  /// the value stand on a line above their bar, which has the whole width,
  /// so the words stay readable where they would have to shrink.
  void _paintStackedRows(Canvas canvas, Size size) {
    final values = _bars;
    final row = size.height / labels.length;
    final words = row * _wordsShare;
    final figure = value.fitting(
      values.map(_written),
      Size(size.width * 0.45, words),
      largest: 1,
    );
    final namesWidth = size.width - _widest(figure) - _gap;
    final fitted = name.fitting(labels, Size(namesWidth, words), largest: 1);
    final names = [
      for (final label in labels) _text(label, fitted, width: namesWidth),
    ];
    final high = math.max(
      names.map((painter) => painter.height).reduce(math.max),
      _text("0", figure).height,
    );
    final bar = (row * 0.9 - high - 4).clamp(_stroke, 200.0);
    final zero = size.width * -_low / (_high - _low);
    for (final (index, amount) in values.indexed) {
      final shown = grown[index].clamp(0.0, 1.0);
      final length = size.width * amount.abs() / (_high - _low) * shown;
      final top = row * index + (row - high - 4 - bar) / 2;
      final rect = amount >= 0
          ? Rect.fromLTWH(zero, top + high + 4, length, bar)
          : Rect.fromLTWH(zero - length, top + high + 4, length, bar);
      canvas.drawRRect(_lying(rect, amount), Paint()..color = _barColor(index));
      final written = _text(
        _written(amount),
        figure.copyWith(color: _valueColor(index, shown)),
      );
      written
        ..paintNamed(
          canvas,
          Offset(size.width - written.width, top + high - written.height),
        )
        ..dispose();
      names[index]
        ..paintNamed(canvas, Offset(0, top + high - names[index].height))
        ..dispose();
      canvas.drawLine(
        Offset(zero, rect.top - 4),
        Offset(zero, rect.bottom + 4),
        Paint()
          ..color = ink
          ..strokeWidth = 3,
      );
    }
  }

  /// A round step between the lines of the scale that gives about four.
  double get _step {
    final rough = (_high - _low) / 4;
    final power = math
        .pow(10, (math.log(rough) / math.ln10).floor())
        .toDouble();
    return const [
      1.0,
      2.0,
      2.5,
      5.0,
      10.0,
    ].map((round) => round * power).firstWhere((step) => step >= rough);
  }

  void _paintLines(Canvas canvas, Size size) {
    final step = _step;
    final first = (_low / step).floor();
    final last = (_high / step).ceil();
    final low = first * step;
    final high = last * step;
    final scale = tick.copyWith(color: muted);
    final marks = [
      for (var mark = first; mark <= last; mark++)
        _text(_written(mark * step, like: step), scale),
    ];
    final marksWidth = marks.map((painter) => painter.width).reduce(math.max);
    final below = [
      for (final label in labels)
        _text(
          label,
          scale,
          width: size.width / 3,
          align: TextAlign.center,
          lines: 2,
        ),
    ];
    final belowWidth = below.map((painter) => painter.width).reduce(math.max);
    final belowHeight = below.map((painter) => painter.height).reduce(math.max);
    final above = size.height - belowHeight;
    final drawn = {
      for (final (index, MapEntry(key: title, value: values))
          in series.entries.indexed)
        if (values.nonNulls.isNotEmpty) index: title,
    };
    final legend = value.fitting(
      drawn.values,
      Size(size.width * 0.28, above / math.max(1, drawn.length)),
      largest: 1,
    );
    final named = {
      for (final MapEntry(key: index, value: title) in drawn.entries)
        index: _text(
          title,
          legend.copyWith(
            color: colors[index % colors.length].withValues(
              alpha: ((grown[index] - 0.8) / 0.2).clamp(0.0, 1.0),
            ),
          ),
          width: size.width * 0.28,
        ),
    };
    final namesWidth = named.values
        .map((painter) => painter.width)
        .fold(0.0, math.max);
    final plot = Rect.fromLTRB(
      marksWidth + _gap,
      marks.first.height / 2,
      size.width - (namesWidth > 0 ? namesWidth + _gap * 1.5 : _gap),
      above - _gap,
    );
    double across(int index) => labels.length == 1
        ? plot.center.dx
        : plot.left + plot.width * index / (labels.length - 1);
    double up(num amount) =>
        plot.bottom - plot.height * (amount - low) / (high - low);

    for (final (index, painter) in marks.indexed) {
      final zero = first + index == 0;
      final y = up((first + index) * step);
      canvas.drawLine(
        Offset(plot.left, y),
        Offset(plot.right, y),
        Paint()
          ..color = ink.withValues(alpha: zero ? 1 : 0.1)
          ..strokeWidth = zero ? 3 : 2,
      );
      painter
        ..paintNamed(
          canvas,
          Offset(marksWidth - painter.width, y - painter.height / 2),
        )
        ..dispose();
    }
    final every = math.max(
      1,
      (labels.length * (belowWidth + _gap * 2) / plot.width).ceil(),
    );
    for (final (index, painter) in below.indexed) {
      if (index % every == 0) {
        painter.paintNamed(
          canvas,
          Offset(
            (across(index) - painter.width / 2).clamp(
              0.0,
              math.max(0.0, size.width - painter.width),
            ),
            plot.bottom + _gap,
          ),
        );
      }
      painter.dispose();
    }

    final ends = <int, double>{};
    for (final (index, values) in series.values.indexed) {
      final runs = values.runs;
      if (runs.isEmpty) continue;
      Offset at((int, num) value) => Offset(across(value.$1), up(value.$2));
      ends[index] = at(runs.last.last).dy;
      final shown = grown[index].clamp(0.0, 1.0);
      if (shown <= 0) continue;
      final color = colors[index % colors.length];
      final lines = [
        for (final run in runs)
          (Path()..addPolygon([for (final value in run) at(value)], false))
              .computeMetrics()
              .firstOrNull,
      ];
      var left =
          lines.nonNulls.fold(0.0, (sum, line) => sum + line.length) * shown;
      var pen = at(runs.first.first);
      for (final (run, line) in lines.indexed) {
        pen = at(runs[run].first);
        if (line == null) {
          canvas.drawCircle(pen, _stroke, Paint()..color = color);
          continue;
        }
        final length = math.min(line.length, left);
        canvas.drawPath(
          line.extractPath(0, length),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = _stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        );
        pen = line.getTangentForOffset(length)?.position ?? pen;
        if (left < line.length) break;
        left -= line.length;
      }
      canvas.drawCircle(pen, _stroke * 1.4, Paint()..color = color);
    }

    final order = [...ends.keys]..sort((a, b) => ends[a]!.compareTo(ends[b]!));
    final tops = <int, double>{};
    var free = 0.0;
    for (final index in order) {
      final painter = named[index]!;
      final top = math.max(ends[index]! - painter.height / 2, free);
      tops[index] = top;
      free = top + painter.height;
    }
    var room = above;
    for (final index in order.reversed) {
      final painter = named[index]!;
      final top = math.min(tops[index]!, room - painter.height);
      painter.paintNamed(canvas, Offset(plot.right + _gap * 1.5, top));
      room = top;
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.lines != lines ||
      old.unit != unit ||
      old.highlight != highlight ||
      old.name != name ||
      old.tick != tick ||
      old.value != value ||
      old.ink != ink ||
      old.muted != muted ||
      !listEquals(old.grown, grown) ||
      !listEquals(old.labels, labels) ||
      !listEquals(old.colors, colors) ||
      !mapEquals(old.series, series);
}

extension on TextPainter {
  /// Paints these words at [offset] under their own name, so a layout
  /// report can say which words of the chart it means.
  void paintNamed(Canvas canvas, Offset offset) {
    canvas.inspectAs(plainText);
    paintWords(canvas, offset);
  }
}

extension on List<num?> {
  /// The values that follow each other without a gap, run by run, each
  /// value with its place in this list.
  List<List<(int, num)>> get runs {
    final runs = <List<(int, num)>>[];
    for (final (index, value) in indexed) {
      if (value == null) continue;
      if (index == 0 || this[index - 1] == null) runs.add([]);
      runs.last.add((index, value));
    }
    return runs;
  }
}
