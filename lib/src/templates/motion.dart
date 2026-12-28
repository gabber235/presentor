import "dart:math" as math;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

part "orbit.dart";

/// Give a sequence one set of moving tiles. Each [pixels] entry gives one
/// tile its tone. A scene can gather them back into the original picture.
List<Slide> orbitSlides(
  List<Subject> subjects, {
  List<Color> pixels = const [],
}) {
  final clock = ClockSignal(debugLabel: "rotation");
  return [
    for (final (i, subject) in subjects.indexed)
      _MotionSlide(pixels, clock, i == 0 ? null : subjects[i - 1], subject),
  ];
}

/// Words or data for a moving slide.
sealed class Subject {
  const Subject(this.id, this.title, {this.cues = const []});

  /// Optional spoken words and film time, one per click.
  final List<(String, Duration)> cues;

  /// Stable script key.
  final String id;

  /// Heading or statement.
  final String title;

  /// Number of stages.
  int get stops => 1;

  /// Speaker text at [step].
  String note(int step) => title;

  /// Time from one advance to the next in a film.
  Duration plan(int step) => 5.seconds;
}

/// One question or statement.
final class Opening extends Subject {
  /// Set [title] as the largest type on the page.
  const Opening(super.id, super.title, {this.choices = const {}, super.cues});

  /// Up to four named pictures to vote on.
  final Map<String, Widget> choices;
}

/// One point in focus per click.
final class Points extends Subject {
  /// Start with the first point on arrival.
  const Points(super.id, super.title, this.items, {super.cues});

  /// Lines in reading order.
  final List<String> items;
  @override
  int get stops => math.max(1, items.length);
  @override
  String note(int step) => items.isEmpty ? title : items[step];
  @override
  Duration plan(int step) => step == 0 ? 4.seconds : 3.seconds;
}

/// A bar for each nonnegative whole count. A short scale shows every unit.
final class Counts extends Subject {
  /// Specify categories in the order they should appear.
  const Counts(super.id, super.title, this.values, {super.cues});

  /// Counts, starting at zero.
  final Map<String, int> values;
  @override
  int get stops => math.max(1, values.length);
  @override
  Duration plan(int step) => step == 0 ? 4.seconds : 2600.ms;
  @override
  String note(int step) => values.isEmpty
      ? title
      : "${values.keys.elementAt(step)}. ${values.values.elementAt(step)}.";
  int get _peak => values.values.fold(1, math.max);
}

/// One whole number and its meaning.
final class Total extends Subject {
  /// Pair the [value] with a short statement.
  const Total(super.id, this.value, super.title, {super.cues});

  /// A count or other whole number.
  final int value;
  @override
  String note(int step) => "$value. $title";
}

/// Two states of the same subject.
final class Change extends Subject {
  /// Put the first state on screen before the second is shown.
  const Change(
    super.id,
    super.title, {
    required this.before,
    required this.after,
    this.first,
    this.last,
    super.cues,
  });

  /// The earlier state.
  final String before;

  /// The later state.
  final String after;

  /// Optional illustration of [before].
  final ImageProvider? first;

  /// Optional illustration of [after].
  final ImageProvider? last;
  @override
  int get stops => 2;
  @override
  String note(int step) => step == 0 ? before : after;
  @override
  Duration plan(int step) => step == 0 ? 4.seconds : 5.seconds;
}

/// A custom scene between templates. Draw each stop at its destination.
/// Matching names move automatically. Progress is local to this click.
final class OrbitScene extends Subject {
  /// One [compose] call describes one pose.
  const OrbitScene(super.id, super.title, this.compose, {required super.cues});

  /// The current pose on a 1920 by 1080 stage.
  final void Function(OrbitFrame frame, int step, double progress) compose;

  @override
  int get stops => cues.length;
}

class _MotionSlide extends Slide {
  _MotionSlide(this.pixels, this.clock, this.previous, this.subject);
  final List<Color> pixels;
  final ClockSignal clock;
  final Subject? previous;
  final Subject subject;
  late final _step = Signal.constant(0, debugLabel: "$id focus");
  late final _move = Signal.constant(0.0, debugLabel: "$id change");

  @override
  String get id => subject.id;
  @override
  String get label => subject.title;
  @override
  bool get movesWhileWaiting => subject is! Counts && subject is! OrbitScene;
  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (var i = 0; i < subject.stops; i++) {
      yield ref.stage("show${i + 1}", (ref) sync* {
        final cue = subject.cues.elementAtOrNull(i);
        ref
          ..say(cue?.$1 ?? subject.note(i))
          ..plan(cue?.$2 ?? subject.plan(i))
          ..set(_step, i);
        final unroll =
            (previous is Counts || previous is OrbitScene) && movesWhileWaiting;
        if (i == 0 && !unroll) {
          ref.set(clock.speed, 1.0);
        }
        yield ref.beat(
          "move",
          i == 0
              ? 1750.ms
              : subject is Change || subject is OrbitScene
              ? 1600.ms
              : 970.ms,
          (duration) => _move(1, duration, from: 0, curve: Curves.linear),
        );
        if (!movesWhileWaiting) {
          ref.set(clock.speed, 0.0);
        }
        if (unroll && i == 0) {
          ref.set(clock.speed, 1.0);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) {
      final step = ref.watch(_step);
      final old = step == 0 ? previous : subject;
      final t = ref.watch(_move);
      final time = ref.watch(clock);
      OrbitFrame page(Subject source, int stop) => _orbit(
        source,
        stop,
        context.slide,
        time,
        pixels,
        source == subject && stop == step ? t : 1,
      );
      final from = old == null || t == 1
          ? null
          : page(old, step == 0 ? old.stops - 1 : step - 1);
      final to = page(subject, step);
      return FittedBox(
        child: SizedBox(
          width: 1920,
          height: 1080,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _Change(from, to, t)),
              ),
              ...to._photosFrom(from, t),
              ...to._artFrom(from, t),
              ...to._wordsFrom(from, t),
            ],
          ),
        ),
      );
    },
  );
}

double _ease(double t, [double start = 0, double end = 1]) {
  final u = ((t - start) / (end - start)).clamp(0.0, 1.0);
  return u * u * (3 - 2 * u);
}

double _mix(double a, double b, double t) => a + (b - a) * t;

/// A single arrangement of tiles, pictures and words. Reuse a name to move
/// a picture or a line from one arrangement to the next.
final class OrbitFrame {
  OrbitFrame._(this.theme, this.pixels, this._time);
  final double _time;

  /// Divide the samples among [of] rings, keeping their order.
  void ring(Offset center, double radius, {int index = 0, int of = 1}) {
    final begin = pixels.isEmpty ? 0 : pixels.length * index ~/ of;
    final end = pixels.isEmpty ? 20 : pixels.length * (index + 1) ~/ of;
    final color = theme.shape([0, 2, 4, 3][index % 4]);
    for (var j = begin; j < end; j++) {
      final angle = _turn * ((j - begin) / (end - begin) + _time / 36);
      final fill = pixels.isEmpty
          ? color
          : Color.lerp(color, theme.surface, pixels[j].r * .36)!;
      final side = math.min(radius * .18, radius * _turn / (end - begin) * .7);
      pixel(
        Rect.fromCenter(
          center: center + Offset.fromDirection(angle, radius),
          width: side,
          height: side,
        ),
        fill,
        angle: angle,
      );
    }
  }

  /// Colours and type for the current brightness.
  final SlideTheme theme;

  /// Colour samples, in their original order.
  final List<Color> pixels;

  final _art = <String, (Rect, Widget, double)>{};

  /// Fit a picture into [box] on the design stage.
  void place(String name, Rect box, Widget picture, {double delay = 0}) {
    _art[name] = (box, picture, delay);
  }

  /// Place one sample. Supply them in the same order at every stop.
  void pixel(Rect box, Color color, {double angle = 0}) {
    _pieces.add(_Piece(box.center, box.width, box.height, angle, color));
  }

  Iterable<Widget> _artFrom(OrbitFrame? from, double t) sync* {
    final old = from?._art ?? {};
    for (final key in {...old.keys, ..._art.keys}) {
      final a = old[key];
      final b = _art[key];
      final start = (from == null ? .08 : .48) + (b?.$3 ?? 0);
      final v = a == null
          ? _ease(t, start, start + .35)
          : b == null
          ? 1 - _ease(t, 0, .26)
          : 1.0;
      if (v <= 0) continue;
      final area = Rect.lerp(
        a?.$1 ?? b!.$1,
        b?.$1 ?? a!.$1,
        _ease(t, .18, .67),
      )!;
      yield Positioned.fromRect(
        key: ValueKey(key),
        rect: area.translate(0, 55 * (1 - v)),
        child: Opacity(
          opacity: v,
          child: Transform.scale(scale: .86 + .14 * v, child: (b ?? a)!.$2),
        ),
      );
    }
  }

  final _pieces = <_Piece>[];
  final _lines = <String, _Line>{};
  bool _rows = false;
  final _photos = <(Rect, ImageProvider)>[];
  Iterable<Widget> _photosFrom(OrbitFrame? from, double t) sync* {
    final old = from?._photos ?? [];
    for (var i = 0; i < math.max(old.length, _photos.length); i++) {
      final a = i < old.length ? old[i] : null;
      final b = i < _photos.length ? _photos[i] : null;
      final same = a != null && a.$2 == b?.$2;
      if (a != null && !same && t < .25) {
        yield _photo(a.$1, a.$2, 1 - _ease(t, 0, .25));
      }
      if (b == null) continue;
      final area = same ? Rect.lerp(a.$1, b.$1, _ease(t, 0, .62))! : b.$1;
      yield _photo(area, b.$2, same ? 1 : _ease(t, .56, .94));
    }
  }

  Widget _photo(Rect box, ImageProvider image, double reveal) =>
      Positioned.fromRect(
        rect: box,
        child: ClipOval(
          clipper: _Iris(reveal),
          child: Image(
            image: image,
            fit: BoxFit.cover,
            width: box.width,
            height: box.height,
            excludeFromSemantics: true,
          ),
        ),
      );

  /// Set a line in the largest type that fits its allotted area.
  void words(
    String key,
    String text,
    Rect box,
    double size, {
    bool center = false,
    bool digits = false,
    Color? color,
    double delay = 0,
  }) {
    _lines[key] = _Line(
      text,
      box,
      (digits ? theme.numbers : theme.display).copyWith(
        color: color ?? theme.ink,
        fontSize: size,
        height: 1.07,
        letterSpacing: digits ? 0 : -size * .028,
      ),
      center,
      delay,
    );
  }

  Iterable<Widget> _wordsFrom(OrbitFrame? from, double t) sync* {
    final old = from?._lines ?? {};
    for (final (i, key) in old.keys.indexed) {
      if (_lines[key]?.text == old[key]!.text) continue;
      final delay = .07 * i / old.length;
      final leave = _ease(t, delay, .21 + delay);
      if (leave < 1) yield old[key]!.draw(1 - leave);
    }
    for (final MapEntry(:key, :value) in _lines.entries) {
      final prior = old[key];
      if (prior?.text == value.text) {
        yield value.draw(1, prior: prior, travel: _ease(t, 0, .62));
        continue;
      }
      final start = (from == null ? .12 : .51) + value.delay;
      final enter = _ease(t, start, start + .31);
      if (enter > 0) yield value.draw(enter);
    }
  }
}

class _Iris extends CustomClipper<Rect> {
  const _Iris(this.reveal);
  final double reveal;
  @override
  Rect getClip(Size size) => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: size.width * reveal,
    height: size.height * reveal,
  );
  @override
  bool shouldReclip(_Iris oldClipper) => reveal != oldClipper.reveal;
}

class _Line {
  const _Line(this.text, this.box, this.style, this.center, this.delay);
  final String text;
  final Rect box;
  final TextStyle style;
  final bool center;
  final double delay;
  Widget draw(double visible, {_Line? prior, double travel = 1}) {
    final area = Rect.lerp(prior?.box ?? box, box, travel)!;
    final align = center ? Alignment.center : Alignment.centerLeft;
    return Positioned.fromRect(
      rect: area.translate(0, math.min(108, area.height * .28) * (1 - visible)),
      child: Opacity(
        opacity: visible,
        child: SlideFit(
          largest: 1,
          alignment: align,
          child: Text(
            text,
            textAlign: center ? TextAlign.center : TextAlign.left,
            style: TextStyle.lerp(prior?.style ?? style, style, travel),
          ),
        ),
      ),
    );
  }
}

class _Change extends CustomPainter {
  _Change(this.from, this.to, this.t);
  final OrbitFrame? from;
  final OrbitFrame to;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final old = from?._pieces ?? [];
    final next = to._pieces;
    if ((from?._rows ?? false) && !to._rows && next.isNotEmpty) {
      _pack(canvas, old, next);
      return;
    }
    final total = math.max(old.length, next.length);
    for (var i = 0; i < total; i++) {
      final a = i < old.length ? old[i] : null;
      final b = i < next.length ? next[i] : null;
      final offset = i / total;
      if (from != null && from!._rows != to._rows) {
        final rail = to._rows ? next : old;
        if (rail.isEmpty) continue;
        final tile = a;
        if (tile != null) {
          final left = tile.at.dx < 990;
          final j = (((tile.at.dx - 1005) / 850) * rail.length).floor().clamp(
            0,
            rail.length - 1,
          );
          final dot = _Piece(
            rail[j].at,
            54,
            54,
            0,
            to.theme.shape(0),
            round: 1,
          );
          final q = _ease(t, .07 + .105 * offset, .58);
          if (q < 1) tile.paint(canvas, left ? tile.folded : dot, q);
        }
        if (i < rail.length && t >= .58) {
          _Piece(rail[i].at, 54, 54, 0, to.theme.shape(0), round: 1).paint(
            canvas,
            rail[i],
            _ease(t, .58 + .15 * i / rail.length, .83 + .15 * i / rail.length),
          );
        }
        continue;
      }
      final p = from == null
          ? _ease(t, .41 * offset, .55 + .41 * offset)
          : to._photos.isNotEmpty && from!._photos.isNotEmpty
          ? a != null
                ? _ease(t, 0, .62)
                : _ease(t, .5 + .18 * offset, .96)
          : to._photos.isNotEmpty
          ? _ease(t, .19, .66)
          : i >= 41
          ? _ease(t, 0, .62)
          : _ease(t, .16 + .15 * offset, .7 + .15 * offset);
      final start = a ?? b!.folded;
      final end = b ?? a!.folded;
      if (p == 0 && a == null || p == 1 && b == null) continue;
      start.paint(canvas, end, p);
    }
  }

  void _pack(Canvas canvas, List<_Piece> old, List<_Piece> next) {
    final groups = <double, List<_Piece>>{};
    for (final tile in old) {
      (groups[tile.at.dy] ??= []).add(tile);
    }
    if (groups.isEmpty) return;
    final targets = [...next]..sort((a, b) => a.at.dy.compareTo(b.at.dy));
    for (final (row, tiles) in groups.values.indexed) {
      final start = (targets.length * row / groups.length).round();
      final end = (targets.length * (row + 1) / groups.length).round();
      final band = targets.sublist(start, end)
        ..sort((a, b) => a.at.dx.compareTo(b.at.dx));
      final total = math.max(tiles.length, band.length);
      for (var i = 0; i < total; i++) {
        final source = tiles[i * tiles.length ~/ total];
        final target = band.isEmpty
            ? source.folded
            : band[i * band.length ~/ total];
        final coin = _Piece(source.at, 36, 36, 0, source.fill, round: 1);
        final small = _Piece(target.at, 36, 36, 0, target.fill, round: 1);
        if (t < .23) {
          source.paint(canvas, coin, _ease(t, 0, .23));
          continue;
        }
        if (t < .69) {
          coin.paint(canvas, small, _ease(t, .23, .69));
          continue;
        }
        small.paint(
          canvas,
          target,
          _ease(t, .69, .83 + .14 * row / groups.length),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Change oldDelegate) => true;
}
