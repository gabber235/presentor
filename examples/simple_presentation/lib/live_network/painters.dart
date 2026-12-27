import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:simple_presentation/live_network/transfer.dart";

double _across(Duration time) =>
    time.inMicroseconds / transferLength.inMicroseconds;

/// The server, the link and the file as it fills up. Each tile is one
/// megabyte, and the tiles on the link are the ones that arrive next.
class LinkPainter extends CustomPainter {
  /// Creates the painter.
  LinkPainter(this.state, this.time, this.tokens);

  final Transfer state;
  final Duration time;
  final SlideTheme tokens;

  static const _tilesOnLink = 9;
  static const _columns = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height * 0.44;
    final screen = Rect.fromLTWH(size.width - 720, middle - 200, 720, 400);
    final link = Rect.fromLTRB(150, middle, screen.left, middle);
    _drawLink(canvas, link);
    _drawServer(canvas, Rect.fromLTWH(0, middle - 150, 170, 300));
    _drawFile(canvas, screen);
  }

  void _drawLink(Canvas canvas, Rect line) {
    final width = 80 + state.bandwidth * 1.8;
    final pipe = Rect.fromCenter(
      center: line.center,
      width: line.width,
      height: width,
    );
    final shared = width * state.videoSpeed / state.bandwidth;
    final lane = Rect.fromLTRB(
      pipe.left,
      pipe.top,
      pipe.right,
      pipe.bottom - shared,
    );
    canvas
      ..inspectAs("link")
      ..drawRect(pipe, Paint()..color = tokens.accent.withValues(alpha: 0.24))
      ..save()
      ..clipRect(pipe);
    final side = math.min(52.0, lane.height - 8);
    final first = state.megabytes.floor();
    final last = math.min(first + _tilesOnLink + 1, fileSize);
    for (var tile = first; tile < last; tile++) {
      final share = 1 - (tile + 1 - state.megabytes) / _tilesOnLink;
      _drawTile(
        canvas,
        Offset(lane.left + share * lane.width, lane.center.dy),
        side,
        tile,
      );
    }
    canvas.restore();
    if (state.videos > 0) _drawVideos(canvas, pipe, shared);
  }

  void _drawVideos(Canvas canvas, Rect pipe, double height) {
    final color = videoColor(tokens);
    final band = Rect.fromLTRB(
      pipe.left,
      pipe.bottom - height,
      pipe.right,
      pipe.bottom,
    );
    canvas
      ..drawRect(band, Paint()..color = color)
      ..save()
      ..clipRect(band);
    const spacing = 90.0;
    final arrow = math.min(12.0, height * 0.3);
    final shift = time.inMilliseconds * 0.25 % spacing;
    final light = Paint()..color = tokens.textOn(color);
    for (var x = band.left - spacing + shift; x < band.right; x += spacing) {
      canvas.drawPath(_play(Offset(x, band.center.dy), arrow), light);
    }
    canvas.restore();
    for (var video = 0; video < state.videos; video++) {
      final screen = Rect.fromLTWH(
        pipe.right - 130 - video * 124,
        pipe.bottom + 28,
        104,
        68,
      );
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(screen, const Radius.circular(12)),
          Paint()..color = color,
        )
        ..drawPath(_play(screen.center, 16), light);
    }
  }

  static Path _play(Offset at, double half) => Path()
    ..moveTo(at.dx - half * 0.7, at.dy - half)
    ..lineTo(at.dx + half, at.dy)
    ..lineTo(at.dx - half * 0.7, at.dy + half)
    ..close();

  void _drawServer(Canvas canvas, Rect box) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(22)),
      Paint()..color = tokens.ink,
    );
    for (var unit = 0; unit < 4; unit++) {
      final slot = Rect.fromLTWH(
        box.left + 18,
        box.top + 20 + unit * 68,
        box.width - 36,
        54,
      );
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(slot, const Radius.circular(10)),
          Paint()..color = tokens.surface.withValues(alpha: 0.18),
        )
        ..drawCircle(
          slot.centerLeft + const Offset(24, 0),
          8,
          Paint()..color = tokens.shape(unit),
        );
    }
  }

  void _drawFile(Canvas canvas, Rect screen) {
    final frame = RRect.fromRectAndRadius(screen, const Radius.circular(28));
    canvas
      ..drawRRect(frame, Paint()..color = tokens.ink)
      ..drawRRect(frame.deflate(12), Paint()..color = tokens.surface);

    const side = 54.0;
    const step = 64.0;
    final corner =
        screen.center -
        const Offset(
          (_columns - 1) * step / 2,
          (fileSize / _columns) * step / 2 - step / 2,
        );
    for (var tile = 0; tile < fileSize; tile++) {
      final at =
          corner + Offset(tile % _columns * step, (tile ~/ _columns) * step);
      final landed = ((state.megabytes - tile - 1) / 0.4).clamp(0.0, 1.0);
      if (landed < 1) {
        canvas.drawRRect(
          _tile(at, side),
          Paint()..color = tokens.muted.withValues(alpha: 0.13),
        );
      }
      if (state.megabytes < tile + 1) continue;
      final isLast = tile == fileSize - 1;
      _drawTile(canvas, at, side * (isLast ? 1 : 0.6 + 0.4 * landed), tile);
    }
    canvas
      ..drawText(
        "${state.megabytes.floor()}",
        tokens.numbers.copyWith(fontSize: 64),
        Offset(screen.center.dx - 12, screen.bottom + 52),
        anchor: Alignment.centerRight,
      )
      ..drawText(
        "of $fileSize MB",
        tokens.body,
        Offset(screen.center.dx + 6, screen.bottom + 57),
      );
  }

  static RRect _tile(Offset center, double side) => RRect.fromRectAndRadius(
    Rect.fromCenter(center: center, width: side, height: side),
    Radius.circular(side * 0.24),
  );

  void _drawTile(Canvas canvas, Offset center, double side, int tile) =>
      canvas.drawRRect(
        _tile(center, side),
        Paint()..color = tokens.shape(tile * 7 ~/ 3),
      );

  @override
  bool shouldRepaint(LinkPainter old) =>
      old.state != state || old.time != time || old.tokens != tokens;
}

/// The color of everything about the videos: their button, their share of
/// the link and their screens.
/// The colour of everything about videos.
Color videoColor(SlideTheme tokens) => tokens.shape(1);

const _chartMargin = EdgeInsets.fromLTRB(150, 12, 250, 34);

/// The speed of the download so far, second by second.
class SpeedPainter extends CustomPainter {
  /// Creates the painter.
  SpeedPainter(this.link, this.time, this.tokens);

  final LinkHistory? link;
  final Duration time;
  final SlideTheme tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Plot(Offset.zero & size, _chartMargin);
    final color = tokens.accent;
    plot.drawAxis(canvas, tokens.muted.withValues(alpha: 0.5));
    for (final second in [0, 5, 10, 15, 20]) {
      canvas.drawText(
        "$second s",
        tokens.small,
        Offset(plot.x(second / 20), plot.area.bottom + 6),
        anchor: Alignment.topCenter,
      );
    }
    canvas.drawText(
      "Speed",
      tokens.small,
      Offset(plot.area.left - 24, plot.area.center.dy),
      anchor: Alignment.centerRight,
    );
    final link = this.link;
    if (link == null || time == Duration.zero) return;
    double up(double across) =>
        link.stateAt(transferLength * across).speed / fastestLink;
    final end = _across(time);
    final line = plot.trace(0, end, up);
    canvas.drawPath(
      Path.from(line)
        ..lineTo(plot.x(end), plot.area.bottom)
        ..lineTo(plot.x(0), plot.area.bottom)
        ..close(),
      Paint()..color = color.withValues(alpha: 0.25),
    );
    plot.drawSeries(canvas, line, color, name: "speed");
    canvas.drawCircle(plot.at(end, up(end)), 11, Paint()..color = color);
  }

  @override
  bool shouldRepaint(SpeedPainter old) =>
      old.link != link || old.time != time || old.tokens != tokens;
}

/// What was delivered over time, against what the plan would have.
class ResultPainter extends CustomPainter {
  /// Creates the painter.
  ResultPainter(this.link, this.end, this.drawn, this.tokens);

  final LinkHistory? link;
  final Duration end;
  final double drawn;
  final SlideTheme tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Plot(Offset.zero & size, _chartMargin, stroke: 9);
    final top = fileSize * 1.08;
    double share(LinkHistory link, double across) =>
        link.stateAt(transferLength * across).megabytes / top;

    final goal = plot.y(fileSize / top);
    canvas
      ..drawPath(
        (Path()
              ..moveTo(plot.area.left, goal)
              ..lineTo(plot.area.right, goal))
            .dashed(dash: 4, gap: 14),
        Paint()
          ..color = tokens.muted
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      )
      ..drawText(
        "$fileSize MB",
        tokens.body,
        Offset(plot.area.left - 24, goal),
        anchor: Alignment.centerRight,
      );
    plot.drawAxis(canvas, tokens.muted.withValues(alpha: 0.5));
    if (drawn == 0) return;

    final run = link ?? plannedLink;
    final until = _across(end) * drawn;
    final accent = tokens.accent;
    final quiet = tokens.muted;
    final names = tokens.label.copyWith(fontSize: 30);
    String amount(LinkHistory link, double across) =>
        "${link.stateAt(transferLength * across).megabytes.floor()} MB";

    final tookOver = link != null && !_followsPlan(run);
    if (tookOver) {
      plot.drawSeries(
        canvas,
        plot.trace(0, drawn, (across) => share(plannedLink, across)),
        quiet,
        name: "planned",
        dashed: (dash: 18, gap: 18),
      );
    }
    plot.drawSeries(
      canvas,
      plot.trace(0, until, (across) => share(run, across)),
      accent,
      name: "delivered",
    );
    final tip = plot.at(until, share(run, until));
    canvas.drawCircle(tip, 14, Paint()..color = accent);
    plot.drawNames(
      canvas,
      [
        PlotName(
          amount(run, until),
          names.copyWith(color: tokens.readable(accent, on: tokens.surface)),
          tip,
        ),
        if (tookOver)
          PlotName(
            "Plan ${amount(plannedLink, drawn)}",
            names.copyWith(color: quiet),
            plot.at(drawn, share(plannedLink, drawn)),
          ),
      ],
      gap: 28,
      spacing: 44,
    );
  }

  bool _followsPlan(LinkHistory run) {
    final planned = plannedChanges.where((change) => change.at <= end).toList();
    if (run.inputs.length != planned.length) return false;
    for (final (index, change) in planned.indexed) {
      if (run.inputs[index] != change) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(ResultPainter old) =>
      old.link != link ||
      old.end != end ||
      old.drawn != drawn ||
      old.tokens != tokens;
}
