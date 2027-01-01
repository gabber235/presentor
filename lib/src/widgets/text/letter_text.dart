import "dart:math" as math;

import "package:flutter/rendering.dart" show RenderCustomPaint;
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A timeline of an effect on a range of a [LetterText]: what makes letters
/// move, change colour or get marked. A text composes the looks of all its
/// tracks, in the order it lists them, on top of how far each letter is
/// typed.
sealed class LetterTrack {
  /// The letters the effect runs over.
  LetterRange get on;

  /// The look of each letter of [on] now, reading the track's signals with
  /// [ref].
  LetterLook Function(Letter letter) resolve(WidgetRef ref);
}

/// How far a [LetterRun] has come: the part of its run from [tail] to
/// [head] that shows, each from 0 to 1.
///
/// Playing moves the head from 0 to 1. Taking the effect away moves the
/// tail up to the head, from wherever the head got, so an effect drawn
/// off ([LetterLeave.drawnOff]) goes out the way it came in, and any other
/// effect plays backwards as far as the head is ahead of the tail
/// ([shown]). Once the tail reaches the head the run is back at [rest].
@immutable
class LetterRunProgress {
  /// Creates the progress from [tail] to [head].
  const LetterRunProgress(this.tail, this.head);

  /// Nothing played: the effect at its start.
  static const rest = LetterRunProgress(0, 0);

  /// Played to its end.
  static const done = LetterRunProgress(0, 1);

  /// How far the end of the run has gone, from 0 to 1.
  final double tail;

  /// How far the front of the run has come, from 0 to 1.
  final double head;

  /// How far the run shows, from 0 to 1: how far the head is ahead of the
  /// tail.
  double get shown => math.max(0, head - tail);

  @override
  bool operator ==(Object other) =>
      other is LetterRunProgress && other.tail == tail && other.head == head;

  @override
  int get hashCode => Object.hash(tail, head);

  @override
  String toString() => "LetterRunProgress($tail..$head)";
}

/// An [effect] that runs once over the letters [on], each letter at its
/// time in [timing] (the effect's own timing unless given another), as far
/// as its [progress] has come.
///
/// The progress is a signal, so the look of every letter follows from it:
/// a jump or a replay to any moment shows what playing shows there. It
/// passes at constant speed; the effect and its timing ease.
///
/// ```dart
/// final shimmer = LetterRun(
///   LetterEffect.shimmer(),
///   on: LetterRange.word(-1),
///   debugLabel: "title shimmer",
/// );
///
/// yield shimmer.play(900.ms);
/// ```
class LetterRun implements LetterTrack {
  /// Creates a run of [effect] over the letters [on].
  LetterRun(
    this.effect, {
    this.on = LetterRange.all,
    LetterTiming? timing,
    String? debugLabel,
  }) : timing = timing ?? effect.timing,
       progress = Signal.constant(
         LetterRunProgress.rest,
         debugLabel: debugLabel,
       );

  /// What the run does to each letter.
  final LetterEffect effect;
  @override
  final LetterRange on;

  /// How the run shares its time between the letters.
  final LetterTiming timing;

  /// How far the run has come and gone.
  final Signal<LetterRunProgress> progress;

  /// Runs the effect from its start to its end in [duration].
  Script play(Duration duration) => progress(
    LetterRunProgress.done,
    duration,
    from: LetterRunProgress.rest,
    curve: Curves.linear,
    builder: (begin, end) => ClosureTween(
      begin: begin,
      end: end,
      closure: (t) => LetterRunProgress(0, t),
    ),
  );

  /// Takes the effect away in [duration], from wherever it got: its tail
  /// follows its head, so an effect drawn off ([LetterLeave.drawnOff]) goes
  /// out the way it came in and any other plays backwards (see
  /// [LetterRunProgress]).
  Script rewind(Duration duration) => progress(
    LetterRunProgress.rest,
    duration,
    curve: Curves.linear,
    builder: (begin, end) => ClosureTween(
      begin: begin,
      end: end,
      closure: (t) => LetterRunProgress(
        begin.tail + (begin.head - begin.tail) * t,
        begin.head,
      ),
    ),
  );

  /// Puts the effect back at its start at once.
  Script reset() => progress.set(LetterRunProgress.rest);

  @override
  LetterLook Function(Letter letter) resolve(WidgetRef ref) {
    final now = ref.watch(progress);
    if (effect.leaves == LetterLeave.backwards || now.shown <= 0) {
      return (letter) => effect(letter, timing.timeOf(letter, now.shown));
    }
    return (letter) => effect.look(
      letter,
      timing.timeOf(letter, now.tail),
      timing.timeOf(letter, now.head),
    );
  }
}

/// An [effect] that loops over the letters [on], one cycle per [period],
/// each letter [phase] of a cycle after the one before it in [order].
///
/// It runs on a [ClockSignal], so it keeps going between clicks and into
/// the next slide, and comes and goes as far as its [amount].
class LetterLoop implements LetterTrack {
  /// Creates a loop of [effect] over the letters [on].
  LetterLoop(
    this.effect, {
    this.on = LetterRange.all,
    this.order = LetterOrder.leftToRight,
    this.phase = 0.8,
    this.period = const Duration(seconds: 1),
    String? debugLabel,
  }) : clock = ClockSignal(debugLabel: debugLabel),
       amount = Signal.constant(
         0.0,
         debugLabel: childDebugLabel(debugLabel, "amount"),
       );

  /// What the loop does to each letter.
  final LetterEffect effect;
  @override
  final LetterRange on;

  /// The order the letters take their turn in.
  final LetterOrder order;

  /// How many cycles the last letter is behind the first.
  final double phase;

  /// How long one cycle takes.
  final Duration period;

  /// The cycles that have passed.
  final ClockSignal clock;

  /// How far the effect shows, from 0 (at rest) to 1.
  final Signal<double> amount;

  /// Starts the loop and fades it in over [fade].
  Script start({Duration fade = const Duration(milliseconds: 400)}) =>
      [clock.speed.set(1e6 / period.inMicroseconds), amount(1, fade)].all();

  /// Fades the loop out over [fade] and stops it.
  Script stop({Duration fade = const Duration(milliseconds: 400)}) =>
      [amount(0, fade), clock.speed.set(0)].sequence();

  @override
  LetterLook Function(Letter letter) resolve(WidgetRef ref) {
    final cycles = ref.watch(clock);
    final shown = ref.watch(amount);
    if (shown <= 0) return (_) => LetterLook.rest;
    return (letter) =>
        effect(letter, cycles - order.rank(letter) * phase).mix(shown);
  }
}

/// An [effect] over the letters [on] whose time follows [value] through
/// [time], so the letters show a value of the scene as it changes: a count
/// whose digits roll with a rate, a colour that deepens with a level.
///
/// ```dart
/// final speed = LetterFollow(
///   LetterEffect.count(curve: Curves.linear),
///   rate,
///   time: (mbps) => mbps / 999,
///   on: LetterRange.digits,
/// );
/// final label = LetterTextProperties("999 Mbps", tracks: [speed]);
/// ```
class LetterFollow implements LetterTrack {
  /// Creates an effect whose time follows [value] through [time].
  LetterFollow(
    this.effect,
    this.value, {
    required this.time,
    this.on = LetterRange.all,
    LetterTiming? timing,
  }) : timing = timing ?? effect.timing;

  /// What the effect does to each letter.
  final LetterEffect effect;

  /// The value of the scene the letters follow.
  final Signal<double> value;

  /// The effect's time, from 0 to 1, for a [value].
  final double Function(double value) time;
  @override
  final LetterRange on;

  /// How the effect shares its time between the letters.
  final LetterTiming timing;

  @override
  LetterLook Function(Letter letter) resolve(WidgetRef ref) {
    final now = time(ref.watch(value)).clamp(0.0, 1.0);
    return (letter) => effect(letter, timing.timeOf(letter, now));
  }
}

/// The signals of a [LetterText]: what it shows, how a letter looks while
/// it is typed, and the [tracks] of effects that run over its letters.
///
/// ```dart
/// final pop = LetterRun(LetterEffect.pop(), debugLabel: "title pop");
/// final title = LetterTextProperties(
///   "Hello DNS",
///   tracks: [pop],
///   debugLabel: "title",
/// );
///
/// yield title.type("Hello world", 900.ms);
/// yield pop.play(600.ms);
/// ```
class LetterTextProperties {
  /// Creates the signals of a text that starts as [text].
  LetterTextProperties(
    String text, {
    LetterEffect? typeIn,
    LetterEffect? erase,
    LetterEffect? overwrite,
    this.tracks = const [],
    this.debugLabel,
  }) : typeIn = typeIn ?? LetterEffect.appear,
       erase = erase ?? typeIn ?? LetterEffect.appear,
       overwrite = overwrite ?? LetterEffect.overwrite(),
       typing = Signal.constant(
         Typing(text),
         debugLabel: childDebugLabel(debugLabel, "typing"),
       ),
       caret = Signal.constant(
         0.0,
         debugLabel: childDebugLabel(debugLabel, "caret"),
       ),
       blink = ClockSignal(debugLabel: childDebugLabel(debugLabel, "blink"));

  /// How a letter looks while it is typed, from 0 (not there) to 1
  /// (typed).
  final LetterEffect typeIn;

  /// How a letter looks while it is erased, running backwards from 1
  /// (there) to 0 (gone): [typeIn] unless given another, so a letter
  /// leaves the way it came. Like [typeIn], it rests at 1.
  final LetterEffect erase;

  /// How a letter looks while it is written over an old one (see
  /// [TypingWrites.overwrite]), from 0 (its turn has not come) to 1 (it is
  /// written), resting at both ends: [LetterEffect.overwrite] unless given
  /// another. The text itself turns the old glyph into the new one when the
  /// front reaches it, [TypedLetters.overwriteTurn] into the letter's turn.
  final LetterEffect overwrite;

  /// The effects that run over the letters, composed in this order.
  final List<LetterTrack> tracks;

  /// The name of the text in debug output and layout reports.
  final String? debugLabel;

  /// What the text shows.
  final Signal<Typing> typing;

  /// How visible the caret is, from 0 to 1.
  final Signal<double> caret;

  /// The time the caret blinks by, in blinks.
  final ClockSignal blink;

  /// Erases what the text shows and types [text] in [duration], keeping
  /// the letters [keeps] says (by default those both start with) and
  /// writing the others as [writes] says. Each
  /// letter takes [span] letters' time (see [Typing.between]), so with a
  /// span above 1 the [typeIn] and [erase] looks of neighbours overlap.
  Script type(
    String text,
    Duration duration, {
    Curve curve = Curves.linear,
    TypingKeeps keeps = TypingKeeps.letters,
    TypingWrites writes = TypingWrites.retype,
    double span = 1,
  }) => typing(
    Typing(text),
    duration,
    curve: curve,
    builder: (begin, end) => ClosureTween(
      begin: begin,
      end: end,
      closure: (t) => Typing.between(
        begin.text,
        end.text,
        t,
        keeps: keeps,
        writes: writes,
        span: span,
      ),
    ),
  );

  /// Shows [text] at once.
  Script show(String text) => typing.set(Typing(text));

  /// Shows a blinking caret after the typed letters.
  Script showCaret() => [caret.set(1), blink.speed.set(1.6)].all();

  /// Hides the caret.
  Script hideCaret() => [caret.set(0), blink.speed.set(0)].all();
}

/// A text whose every letter an effect can move, colour or mark.
///
/// It lays its text out once and draws each letter where that layout puts
/// it, so at rest it looks the same as a [Text] with the same style, and
/// letters never jump while the text is typed or animated: effects change
/// how a letter is drawn, and only a letter that claims more room
/// ([LetterLook.advance]) moves the letters after it on its line. The look
/// of every letter follows from signals, so a jump shows what playing
/// shows. Layout checks see each letter where it is drawn, named after the
/// [LetterTextProperties]'s label and its word.
class LetterText extends ConsumerWidget {
  /// Creates a text drawn from [properties].
  const LetterText({
    required this.properties,
    this.style,
    this.textAlign = TextAlign.start,
    super.key,
  });

  /// The signals that say what the text shows and how its letters look.
  final LetterTextProperties properties;

  /// The style of the text, or the ambient style without one.
  final TextStyle? style;

  /// How the lines are aligned.
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.slide;
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    final typing = ref.watch(properties.typing);
    // The caret stays lit while letters are typed, and blinks at rest.
    final lit = typing.progress < 1 || ref.watch(properties.blink) % 1 < 0.55;
    final painted = _LetterTextPaint(
      typing: typing,
      typeIn: properties.typeIn,
      erase: properties.erase,
      overwrite: properties.overwrite,
      tracks: [
        for (final track in properties.tracks) (track.on, track.resolve(ref)),
      ],
      caret: lit ? ref.watch(properties.caret) : 0,
      tokens: tokens,
      style: style.copyWith(color: style.color ?? tokens.ink),
      textAlign: textAlign,
      textScaler: MediaQuery.textScalerOf(context),
      name: properties.debugLabel,
    );
    final name = properties.debugLabel;
    return name == null ? painted : Inspect(name: name, child: painted);
  }
}

typedef _ResolvedTrack = (LetterRange, LetterLook Function(Letter));

class _LetterTextPaint extends LeafRenderObjectWidget {
  const _LetterTextPaint({
    required this.typing,
    required this.typeIn,
    required this.erase,
    required this.overwrite,
    required this.tracks,
    required this.caret,
    required this.tokens,
    required this.style,
    required this.textAlign,
    required this.textScaler,
    required this.name,
  });

  final Typing typing;
  final LetterEffect typeIn;
  final LetterEffect erase;
  final LetterEffect overwrite;
  final List<_ResolvedTrack> tracks;
  final double caret;
  final SlideTheme tokens;
  final TextStyle style;
  final TextAlign textAlign;
  final TextScaler textScaler;
  final String? name;

  @override
  RenderBox createRenderObject(BuildContext context) =>
      _RenderLetterText()..update(this);

  @override
  void updateRenderObject(BuildContext context, RenderBox renderObject) {
    (renderObject as _RenderLetterText).update(this);
  }
}

/// Paints the letters of a [_RenderLetterText]. It is a painter, so the
/// layout tools, which replay painters, see every letter where it is drawn.
class _LetterPainter extends CustomPainter {
  _LetterPainter(this._text);

  final _RenderLetterText _text;

  @override
  void paint(Canvas canvas, Size size) => _text._paintLetters(canvas);

  @override
  bool shouldRepaint(_LetterPainter oldDelegate) => true;
}

/// What a letter is drawn with besides its colour: how much heavier and
/// wider it is, its blur and its glows. Letters that differ only in colour are shaped
/// alike, so one piece of text can hold them all.
typedef _Face = (int, int, double, String);

/// The render object of [LetterText]: as large as its typed letters'
/// box, painted by a [_LetterPainter].
class _RenderLetterText extends RenderCustomPaint {
  _RenderLetterText() {
    painter = _LetterPainter(this);
  }

  _LetterTextPaint? _widget;

  /// What the widget asks for now.
  _LetterTextPaint get _setup => _widget!;

  final _frames = <(String, double, double), TextFrame>{};
  late TypedLetters _typed;
  final _pieces = <(String, String, _Face), TextPainter>{};
  final _widths = <String, double>{};

  void update(_LetterTextPaint widget) {
    final old = _widget;
    if (old == null ||
        widget.style != old.style ||
        widget.textAlign != old.textAlign ||
        widget.textScaler != old.textScaler) {
      _frames.clear();
      _widths.clear();
      _forgetPieces();
    }
    _widget = widget;
    markNeedsLayout();
  }

  /// What the text shows, laid out within the widths [constraints] allow:
  /// as a [Text] does, its lines are aligned within at least the least
  /// width.
  TypedLetters _typedWithin(BoxConstraints constraints) {
    TextFrame frameOf(String text, double least, double most) {
      if (_frames.length > 16) _frames.clear();
      return _frames[(text, least, most)] ??= TextFrame.layout(
        text,
        style: _setup.style,
        textAlign: _setup.textAlign,
        minWidth: least,
        maxWidth: most,
        textScaler: _setup.textScaler,
      );
    }

    return TypedLetters.layout(
      _setup.typing,
      (text, minWidth) => frameOf(
        text,
        math.max(minWidth, constraints.minWidth),
        constraints.maxWidth,
      ),
      line: (text) => frameOf(text, 0, double.infinity),
      widthOf: _widthOf,
      leastWidth: constraints.minWidth,
      textAlign: _setup.textAlign,
    );
  }

  Size _sizeOf(TypedLetters typed) =>
      Size(typed.width, typed.frame.size.height);

  @override
  void performLayout() {
    _typed = _typedWithin(constraints);
    super.performLayout();
  }

  @override
  Size computeSizeForNoChild(BoxConstraints constraints) =>
      constraints.constrain(_sizeOf(_typed));

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(_sizeOf(_typedWithin(constraints)));

  /// The baseline of the first line, as a [Text] reports it, so a row that
  /// lines its children up by their baselines lines this text up too.
  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _typed.frame.baselines.firstOrNull;

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => _typedWithin(constraints).frame.baselines.firstOrNull;

  @override
  double computeMinIntrinsicWidth(double height) =>
      _typedWithin(const BoxConstraints()).width;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _typedWithin(const BoxConstraints()).width;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _sizeOf(_typedWithin(BoxConstraints(maxWidth: width))).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _sizeOf(_typedWithin(BoxConstraints(maxWidth: width))).height;

  /// The look of every letter of the frame: how the typing has it stand
  /// ([TypedLetter.look]), how far it is typed or erased, how far it is
  /// written over, then every track in order.
  List<LetterLook> _looks() {
    final frame = _typed.frame;
    final everything = RangeLetters(frame, LetterRange.all.select(frame));
    LetterLook typingOf(int index) {
      final letter = Letter(
        index: index,
        rangeIndex: index,
        range: everything,
        tokens: _setup.tokens,
      );
      final typed = _typed.letters[index];
      final written = typed.written;
      return typed.look
          .then(
            (typed.leaving ? _setup.erase : _setup.typeIn)(letter, typed.typed),
          )
          .then(
            written == null || written >= 1
                ? LetterLook.rest
                : _setup.overwrite(letter, written),
          );
    }

    final looks = [
      for (var index = 0; index < frame.length; index++) typingOf(index),
    ];
    for (final (on, look) in _setup.tracks) {
      final range = RangeLetters(frame, on.select(frame));
      for (final (rangeIndex, index) in range.indices.indexed) {
        looks[index] = looks[index].then(
          look(
            Letter(
              index: index,
              rangeIndex: rangeIndex,
              range: range,
              tokens: _setup.tokens,
            ),
          ),
        );
      }
    }
    return looks;
  }

  /// How wide [glyph] is on its own in the text's style.
  double _widthOf(String glyph) => _widths[glyph] ??= () {
    final painter = TextPainter(
      text: TextSpan(text: glyph, style: _setup.style),
      textDirection: TextDirection.ltr,
      textScaler: _setup.textScaler,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }();

  /// Where each letter of the frame is drawn now, in the box: its place
  /// ([TypedLetters.placeOf]), moved aside by the room the letters before
  /// it on its line take, and as wide as the room it takes itself. The
  /// room the typing takes is in the box already; the room the tracks
  /// claim beyond it grows the line around its alignment.
  List<Rect> _places(List<LetterLook> looks) {
    final frame = _typed.frame;
    final align = TypedLetters.alignmentOf(_setup.textAlign);
    final rooms = [
      for (var index = 0; index < frame.length; index++)
        TypedLetters.roomOf(frame, index, looks[index], _widthOf),
    ];
    final claimed = <int, double>{};
    for (var index = 0; index < frame.length; index++) {
      final line = frame.lines[index];
      claimed[line] = (claimed[line] ?? 0) + rooms[index] - _typed.rooms[index];
    }
    final before = <int, double>{};
    return [
      for (var index = 0; index < frame.length; index++)
        () {
          final line = frame.lines[index];
          final box = frame.boxes[index];
          final left =
              box.left +
              _typed.shift -
              align * claimed[line]! +
              (before[line] ?? 0);
          before[line] = (before[line] ?? 0) + rooms[index];
          return Rect.fromLTWH(
            left,
            box.top,
            box.width + rooms[index],
            box.height,
          );
        }(),
    ];
  }

  void _paintLetters(Canvas canvas) {
    final frame = _typed.frame;
    final looks = _looks();
    final places = _places(looks);
    final baselines = frame.baselines;
    final em = frame.fontSize;

    _paintMarks(canvas, looks, places, baselines, behind: true);
    var next = 0;
    while (next < frame.length) {
      final index = next;
      final look = looks[index];
      final place = places[index];
      final letter = frame.letters[index];
      final glyph = look.glyph ?? letter;
      final from = look.glyphFrom ?? letter;
      final rolls = look.roll != 0 && look.glyphChange < 1 && from != glyph;
      next++;
      if (frame.boxes[index].isEmpty ||
          look.opacity <= 0 ||
          (glyph.trim().isEmpty && (!rolls || from.trim().isEmpty))) {
        continue;
      }
      if (rolls) {
        _paintRoll(canvas, look, place, frame.boxes[index], index);
        continue;
      }

      // Neighbours in one word that stand still and share a face are drawn
      // as one piece of text, each letter in its own colour, shaped as the
      // whole text shapes them, so kerning and ligatures stay as a plain
      // text draws them, also where an effect colours letter by letter.
      // A letter a typing is changing takes another room than the frame
      // gives it, so it stands apart from its neighbours.
      final word = frame.words[index];
      final face = _faceOf(look);
      bool still(int letter) => _isStill(looks[letter], frame.letters[letter]);
      if (still(index)) {
        while (next < frame.length &&
            frame.words[next] == word &&
            !frame.boxes[next].isEmpty &&
            still(next) &&
            _faceOf(looks[next]) == face) {
          next++;
        }
      }
      final text = next - index > 1
          ? frame.letters.sublist(index, next).join()
          : glyph;
      final piece = _piece(text, look, [
        for (var each = index; each < next; each++) _colorOf(looks[each]),
      ]);
      final baseline = baselines[frame.lines[index]];
      // The letter itself stands where the text puts it, in the middle of
      // any room it claims: the piece's first letter box goes onto the
      // letter's box, as a piece puts it as far in as the whole text does
      // (half a letter spacing). Another glyph is centred on the room.
      final left = text == glyph && glyph != letter
          ? place.left + (place.width - piece.width) / 2
          : place.left +
                (place.width - frame.boxes[index].width) / 2 -
                piece
                    .getBoxesForSelection(
                      TextSelection(baseOffset: 0, extentOffset: letter.length),
                    )
                    .first
                    .left;
      // Both baselines come from line metrics, which round a line's height
      // the same way for the piece as for the whole text; the paragraph's
      // own alphabetic baseline does not.
      final at = Offset(
        left,
        baseline - piece.computeLineMetrics().first.baseline,
      );

      if (_setup.name != null) {
        canvas.inspectAs(
          word < 0
              ? "${_setup.name}"
              : "${_setup.name} ${frame.wordTexts[word]}",
        );
      }
      if (!look.moves) {
        piece.paint(canvas, at);
        continue;
      }
      final centre = place.center;
      canvas
        ..save()
        ..translate(
          centre.dx + look.offset.dx * em,
          centre.dy + look.offset.dy * em,
        )
        ..rotate(look.rotation)
        ..scale(look.scale)
        ..translate(-centre.dx, -centre.dy);
      piece.paint(canvas, at);
      canvas.restore();
    }
    _paintMarks(canvas, looks, places, baselines, behind: false);
    _paintCaret(canvas, frame);
  }

  /// Draws a letter whose glyph rolls from [LetterLook.glyphFrom] to
  /// [LetterLook.glyph]: the old one rolls out of the letter's slot as the
  /// new one rolls in, each centred on the letter's room, and the slot
  /// (its room, as high as its box) clips both.
  void _paintRoll(
    Canvas canvas,
    LetterLook look,
    Rect place,
    Rect box,
    int index,
  ) {
    final frame = _typed.frame;
    final em = frame.fontSize;
    final letter = frame.letters[index];
    final baseline = frame.baselines[frame.lines[index]];
    final travel = look.roll * box.height;
    final change = look.glyphChange.clamp(0.0, 1.0);
    final centre = place.center;
    canvas
      ..save()
      ..translate(
        centre.dx + look.offset.dx * em,
        centre.dy + look.offset.dy * em,
      )
      ..rotate(look.rotation)
      ..scale(look.scale)
      ..translate(-centre.dx, -centre.dy)
      ..clipRect(
        Rect.fromLTRB(
          place.left - 0.1 * em,
          box.top,
          place.right + 0.1 * em,
          box.bottom,
        ),
      );
    for (final (glyph, shift) in [
      (look.glyphFrom ?? letter, -change * travel),
      (look.glyph ?? letter, (1 - change) * travel),
    ]) {
      if (glyph.trim().isEmpty) continue;
      final piece = _piece(glyph, look, [_colorOf(look)]);
      if (_setup.name != null) {
        final word = frame.words[index];
        canvas.inspectAs(
          word < 0
              ? "${_setup.name}"
              : "${_setup.name} ${frame.wordTexts[word]}",
        );
      }
      piece.paint(
        canvas,
        Offset(
          place.left + (place.width - piece.width) / 2,
          baseline - piece.computeLineMetrics().first.baseline + shift,
        ),
      );
    }
    canvas.restore();
  }

  /// Whether a letter in [look] stands at its place, as large as at rest,
  /// showing itself.
  static bool _isStill(LetterLook look, String letter) =>
      !look.moves &&
      look.advance == 0 &&
      (look.glyph ?? letter) == letter &&
      (look.glyphChange >= 1 || (look.glyphFrom ?? letter) == letter);

  Color _colorOf(LetterLook look) {
    final tinted = Color.alphaBlend(look.tint, _setup.style.color!);
    return tinted.withValues(alpha: (tinted.a * look.opacity).clamp(0.0, 1.0));
  }

  /// What a letter in [look] is drawn with besides its colour: two letters
  /// with the same face are shaped alike.
  _Face _faceOf(LetterLook look) => (
    look.weight.round(),
    look.width.round(),
    look.blur,
    [
      for (final glow in look.glows) "${glow.color.toARGB32()}@${glow.radius}",
    ].join(","),
  );

  /// [text] laid out on its own in the weight, blur and glows of [look],
  /// each of its letters in its colour of [colors].
  TextPainter _piece(String text, LetterLook look, List<Color> colors) {
    final face = _faceOf(look);
    final key = (
      text,
      [for (final color in colors) color.toARGB32()].join(","),
      face,
    );
    final cached = _pieces[key];
    if (cached != null) return cached;
    if (_pieces.length > 600) _forgetPieces();

    final color = colors.first;
    final heavier = face.$1;
    final wider = face.$2;
    final base = _setup.style;
    final em = _setup.textScaler.scale(base.fontSize ?? 14);
    // A blur on the letter's own paint: no layer per letter.
    Paint blurred(Color color) => Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, look.blur * em);
    var style = base.copyWith(color: color);
    if (heavier != 0) {
      final variations = base.fontVariations ?? const <FontVariation>[];
      final weight =
          variations
              .where((variation) => variation.axis == "wght")
              .firstOrNull
              ?.value ??
          (base.fontWeight ?? FontWeight.w400).value.toDouble();
      final heavy = (weight + heavier).clamp(100, 900).toDouble();
      style = style.copyWith(
        fontWeight: FontWeight.lerp(
          FontWeight.w100,
          FontWeight.w900,
          (heavy - 100) / 800,
        ),
        fontVariations: [
          for (final variation in variations)
            if (variation.axis != "wght") variation,
          FontVariation("wght", heavy),
        ],
      );
    }
    if (wider != 0) {
      final variations = style.fontVariations ?? const <FontVariation>[];
      final width =
          variations
              .where((variation) => variation.axis == "wdth")
              .firstOrNull
              ?.value ??
          100;
      style = style.copyWith(
        fontVariations: [
          for (final variation in variations)
            if (variation.axis != "wdth") variation,
          FontVariation("wdth", (width + wider).clamp(25, 200).toDouble()),
        ],
      );
    }
    if (look.blur > 0) {
      style = TextStyle(
        fontFamily: style.fontFamily,
        fontFamilyFallback: style.fontFamilyFallback,
        fontSize: style.fontSize,
        fontWeight: style.fontWeight,
        fontStyle: style.fontStyle,
        fontVariations: style.fontVariations,
        fontFeatures: style.fontFeatures,
        letterSpacing: style.letterSpacing,
        wordSpacing: style.wordSpacing,
        height: style.height,
        leadingDistribution: style.leadingDistribution,
        locale: style.locale,
        textBaseline: style.textBaseline,
        foreground: blurred(color),
      );
    }
    if (look.glows.isNotEmpty) {
      // The glow is the letter drawn again behind itself, blurred: a text
      // shadow without an offset.
      style = style.copyWith(
        shadows: [
          for (final glow in look.glows)
            if (glow.color.a > 0)
              Shadow(
                color: glow.color,
                blurRadius: _radiusOf(glow.radius * em),
              ),
        ],
      );
    }
    // Laid out by a text painter, as a plain text is: it lays the paragraph
    // out at its own width, as a paragraph as wide as infinity would make
    // the bounds of the whole picture infinite.
    // Colour does not change how text is shaped, so letters in their own
    // colours kern and join as they do in one colour.
    final letters = text.characters.toList();
    final oneColor = colors.every((each) => each == color);
    final painter = TextPainter(
      text: oneColor
          ? TextSpan(text: text, style: style)
          : TextSpan(
              style: style,
              children: [
                for (final (index, letter) in letters.indexed)
                  TextSpan(
                    text: letter,
                    style: look.blur > 0
                        ? TextStyle(foreground: blurred(colors[index]))
                        : TextStyle(color: colors[index]),
                  ),
              ],
            ),
      textDirection: TextDirection.ltr,
      textScaler: _setup.textScaler,
    )..layout();
    return _pieces[key] = painter;
  }

  void _forgetPieces() {
    for (final piece in _pieces.values) {
      piece.dispose();
    }
    _pieces.clear();
  }

  @override
  void dispose() {
    _forgetPieces();
    super.dispose();
  }

  /// The blur radius of a [Shadow] that blurs by [sigma]: the inverse of
  /// [Shadow.convertRadiusToSigma].
  static double _radiusOf(double sigma) => math.max(0, (sigma - 0.5) / 0.57735);

  /// Draws the marks of every typed letter, merging the marks of
  /// neighbouring letters on a line into one shape: the fills behind the
  /// letters, or the lines in front of them.
  void _paintMarks(
    Canvas canvas,
    List<LetterLook> looks,
    List<Rect> places,
    List<double> baselines, {
    required bool behind,
  }) {
    final frame = _typed.frame;
    final em = frame.fontSize;
    final ink = _setup.style.color!;
    final open = <(LetterMarkKind, int, int, TextDecorationStyle), Rect>{};
    void flush((LetterMarkKind, int, int, TextDecorationStyle) key) {
      final span = open.remove(key);
      if (span == null) return;
      final (kind, color, _, style) = key;
      final paint = Paint()..color = Color(color);
      if (_setup.name != null) canvas.inspectAs("${_setup.name} ${kind.name}");
      switch (kind) {
        case LetterMarkKind.highlight:
          // Ends with the letters' own room, which holds their side
          // bearings, so the fill stays in the box the text keeps.
          canvas.drawRRect(
            RRect.fromRectAndRadius(span, Radius.circular(0.16 * em)),
            paint,
          );
        case LetterMarkKind.underline || LetterMarkKind.strike:
          _paintLine(
            canvas,
            span.left,
            span.right,
            span.center.dy,
            em,
            style,
            paint,
          );
      }
    }

    for (var index = 0; index < frame.length; index++) {
      final place = places[index];
      final shown =
          !frame.boxes[index].isEmpty && _typed.letters[index].typed > 0;
      final line = frame.lines[index];
      final baseline = baselines[line];
      final marks = shown ? looks[index].marks : const <LetterMark>[];
      for (final mark in marks) {
        if ((mark.kind == LetterMarkKind.highlight) != behind) continue;
        if (mark.to <= mark.from) continue;
        final left = place.left + place.width * mark.from;
        final right = place.left + place.width * mark.to;
        final span = switch (mark.kind) {
          LetterMarkKind.highlight => Rect.fromLTRB(
            left,
            baseline - 0.88 * em,
            right,
            baseline + 0.26 * em,
          ),
          LetterMarkKind.underline => Rect.fromLTRB(
            left,
            baseline + 0.14 * em,
            right,
            baseline + 0.14 * em,
          ),
          LetterMarkKind.strike => Rect.fromLTRB(
            left,
            baseline - 0.3 * em,
            right,
            baseline - 0.3 * em,
          ),
        };
        final key = (
          mark.kind,
          (mark.color ?? ink).toARGB32(),
          line,
          mark.style,
        );
        final current = open[key];
        if (current != null && (span.left - current.right).abs() < 1.5) {
          open[key] = current.expandToInclude(span);
        } else {
          flush(key);
          open[key] = span;
        }
      }
      // A letter without the mark ends it, so marks only join neighbours.
      for (final key in [...open.keys]) {
        final carries = marks.any(
          (mark) =>
              mark.kind == key.$1 &&
              (mark.color ?? ink).toARGB32() == key.$2 &&
              line == key.$3 &&
              mark.style == key.$4,
        );
        if (!carries) flush(key);
      }
    }
    for (final key in [...open.keys]) {
      flush(key);
    }
  }

  /// Draws a line from [left] to [right] at [y] in [style], its dashes,
  /// dots and waves counted from [left].
  static void _paintLine(
    Canvas canvas,
    double left,
    double right,
    double y,
    double em,
    TextDecorationStyle style,
    Paint paint,
  ) {
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.07 * em;
    switch (style) {
      case TextDecorationStyle.solid:
        canvas.drawLine(Offset(left, y), Offset(right, y), paint);
      case TextDecorationStyle.double:
        paint.strokeWidth = 0.045 * em;
        for (final dy in [-0.065 * em, 0.065 * em]) {
          canvas.drawLine(Offset(left, y + dy), Offset(right, y + dy), paint);
        }
      case TextDecorationStyle.dashed || TextDecorationStyle.dotted:
        final dotted = style == TextDecorationStyle.dotted;
        final length = dotted ? 0.0 : 0.28 * em;
        final step = dotted ? 0.2 * em : 0.46 * em;
        if (dotted) paint.strokeWidth = 0.09 * em;
        for (var x = left; x <= right; x += step) {
          canvas.drawLine(
            Offset(x, y),
            Offset(math.min(x + length, right), y),
            paint,
          );
        }
      case TextDecorationStyle.wavy:
        final wave = Path()..moveTo(left, y);
        final length = 0.4 * em;
        final height = 0.08 * em;
        for (var x = left; x < right; x += 1) {
          final to = math.min(x + 1, right);
          wave.lineTo(
            to,
            y - height * math.sin(2 * math.pi * (to - left) / length),
          );
        }
        paint
          ..strokeWidth = 0.06 * em
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(wave, paint);
    }
  }

  void _paintCaret(Canvas canvas, TextFrame frame) {
    if (_setup.caret <= 0) return;
    final em = frame.fontSize;
    final at = _typed.caret;
    final height = frame.length == 0
        ? frame.size.height
        : frame.boxes
              .firstWhere((box) => !box.isEmpty, orElse: () => Rect.zero)
              .height;
    if (_setup.name != null) canvas.inspectAs("${_setup.name} caret");
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(at.dx + 0.03 * em, at.dy, 0.07 * em, height),
        Radius.circular(0.035 * em),
      ),
      Paint()..color = _setup.tokens.accent.withValues(alpha: _setup.caret),
    );
  }
}
