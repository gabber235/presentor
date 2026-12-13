import "dart:math";
import "dart:ui" show lerpDouble;

import "package:collection/collection.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How much each line of a [SignaledCode] is in focus, from 0 (dimmed) to 1.
///
/// Lines count from 1, like the line numbers next to the code.
@immutable
class LineFocus {
  const LineFocus._(this._lines, this._others);

  /// Every line [lines], counted from 1, in focus and the other lines
  /// dimmed, or every line in focus when [lines] is empty.
  factory LineFocus.on(Iterable<int> lines) {
    if (lines.isEmpty) return all;
    return LineFocus._({for (final line in lines) line: 1}, 0);
  }

  /// The focus [t] of the way from [a] to [b].
  factory LineFocus.lerp(LineFocus a, LineFocus b, double t) => LineFocus._({
    for (final line in {...a._lines.keys, ...b._lines.keys})
      line: lerpDouble(a.of(line), b.of(line), t)!,
  }, lerpDouble(a._others, b._others, t)!);

  /// Every line in focus, which is how code starts.
  static const all = LineFocus._({}, 1);

  final Map<int, double> _lines;
  final double _others;

  /// How much [line], counted from 1, is in focus.
  double of(int line) => _lines[line] ?? _others;

  /// How much [line] stands out from the dimmed lines around it: 0 while
  /// every line is in focus.
  double highlightOf(int line) => of(line) * (1 - _others);

  @override
  bool operator ==(Object other) =>
      other is LineFocus &&
      other._others == _others &&
      const MapEquality<int, double>().equals(other._lines, _lines);

  @override
  int get hashCode =>
      Object.hash(_others, const MapEquality<int, double>().hash(_lines));
}

/// The code a [SignaledCode] shows and the signals that animate it.
///
/// ```dart
/// final code = CodeProperties("""
/// int total = 0;
/// for (final price in prices) {
///   total += price;
/// }
/// """, debugLabel: "sum");
///
/// yield* ref.stage("loop", (ref) => ref(code.highlight(lines: [2, 3])));
/// yield* ref.stage("sum", (ref) sync* {
///   yield* ref(code.highlight(lines: []));
///   yield* ref(code.morph("final total = prices.sum;", 1.seconds));
/// });
/// ```
class CodeProperties {
  /// Creates the properties of [code], colored as [language].
  CodeProperties(
    String code, {
    this.language = CodeLanguage.dart,
    String? debugLabel,
  }) : text = Signal.constant(
         CodeText(code),
         debugLabel: childDebugLabel(debugLabel, "text"),
       ),
       focus = Signal.constant(
         LineFocus.all,
         debugLabel: childDebugLabel(debugLabel, "focus"),
       );

  /// The code that is shown, and the code it morphs from.
  final Signal<CodeText> text;

  /// Which lines are in focus.
  final Signal<LineFocus> focus;

  /// How the code is colored.
  final CodeLanguage language;

  /// Brings [lines], counted from 1, into focus and dims the other lines,
  /// or brings every line back when [lines] is empty.
  SignalTweenChoreographer<LineFocus> highlight({
    required Iterable<int> lines,
    Duration duration = const Duration(milliseconds: 400),
    Curve curve = Curves.easeInOutCubic,
  }) => focus(
    LineFocus.on(lines),
    duration,
    curve: curve,
    builder: (from, to) => ClosureTween(
      begin: from,
      end: to,
      closure: (t) => LineFocus.lerp(from, to, t),
    ),
  );

  /// Changes the code to [code] line by line: lines that stay slide to
  /// their new place, lines that go fold away and new lines fold open.
  ///
  /// The highlight keeps its line numbers, which may point at other code
  /// afterwards; clear it first with `highlight(lines: [])` when lines move.
  SignalTweenChoreographer<CodeText> morph(
    String code,
    Duration duration, {
    Curve curve = Curves.easeInOutCubic,
  }) => text(
    CodeText(code),
    duration,
    curve: curve,
    builder: (from, to) => ClosureTween(
      begin: from,
      end: to,
      closure: (t) => CodeText.morphing(from.code, to.code, t),
    ),
  );

  /// Changes the code to [code] by typing over only the characters that
  /// differ, with [diffTypingTween].
  SignalTweenChoreographer<CodeText> type(
    String code,
    Duration duration, {
    Curve curve = Curves.linear,
  }) => text(
    CodeText(code),
    duration,
    curve: curve,
    builder: (from, to) {
      final typing = diffTypingTween(from.code, to.code);
      // The line numbers keep room for the longer of the two codes the
      // whole way, whether lines are typed in or erased.
      final reserve = max(from.lastLineNumber, to.lastLineNumber);
      return ClosureTween(
        begin: from,
        end: to,
        closure: (t) =>
            t >= 1 ? to : CodeText(typing.transform(t), reserve: reserve),
      );
    },
  );
}

/// The colors of the parts of highlighted code.
@immutable
class CodeColors {
  /// Creates a set of code colors; most slides use [CodeColors.of].
  const CodeColors({
    required this.plain,
    required this.keyword,
    required this.type,
    required this.function,
    required this.string,
    required this.number,
    required this.comment,
    required this.highlight,
    required this.focus,
  });

  /// Colors that follow the [SlideTheme] at [context].
  factory CodeColors.of(BuildContext context) {
    final slide = context.slide;
    final accents = slide.accents;
    Color accent(int index) => accents[index % accents.length];
    return CodeColors(
      plain: slide.code.color ?? Theme.of(context).colorScheme.onSurface,
      keyword: accent(0),
      type: accent(2),
      function: slide.code.color ?? Theme.of(context).colorScheme.onSurface,
      string: accent(1),
      number: accent(3),
      comment: slide.muted,
      highlight: slide.accent.withValues(alpha: 0.09),
      focus: slide.accent,
    );
  }

  /// The color of code that is none of the other kinds.
  final Color plain;

  /// The color of keywords.
  final Color keyword;

  /// The color of type names.
  final Color type;

  /// The color of function calls.
  final Color function;

  /// The color of strings.
  final Color string;

  /// The color of numbers.
  final Color number;

  /// The color of comments.
  final Color comment;

  /// The band behind the lines in focus.
  final Color highlight;

  /// The edge of the band and the numbers of the lines in focus.
  final Color focus;

  /// The style of a token of [kind], on top of [base].
  TextStyle styleOf(CodeTokenKind kind, TextStyle base) => switch (kind) {
    CodeTokenKind.plain => base.copyWith(color: plain),
    CodeTokenKind.keyword => base.copyWith(
      color: keyword,
      fontVariations: const [boldWeight],
    ),
    CodeTokenKind.type => base.copyWith(color: type),
    CodeTokenKind.function => base.copyWith(
      color: function,
      fontVariations: const [boldWeight],
    ),
    CodeTokenKind.string => base.copyWith(color: string),
    CodeTokenKind.number => base.copyWith(color: number),
    CodeTokenKind.comment => base.copyWith(
      color: comment,
      fontStyle: FontStyle.italic,
    ),
  };
}

/// Shows the code of [code] with syntax colors and line numbers, the lines
/// in focus on a band and the other lines dimmed.
class SignaledCode extends ConsumerWidget {
  /// Creates a view of [code].
  const SignaledCode(
    this.code, {
    this.lineNumbers = true,
    this.style,
    this.colors,
    super.key,
  });

  /// The code and the signals that animate it.
  final CodeProperties code;

  /// Whether line numbers are shown in front of the lines.
  final bool lineNumbers;

  /// The text style of the code. Defaults to the [SlideTheme] code style.
  final TextStyle? style;

  /// Defaults to [CodeColors.of].
  final CodeColors? colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = ref.watch(code.text);
    final focus = ref.watch(code.focus);
    final style = this.style ?? context.slide.code;
    final colors = this.colors ?? CodeColors.of(context);
    final rows = text.rows(code.language);
    // Room for the last line number the code reaches, so the numbers never
    // widen and push the code aside while lines arrive.
    final digits = "${text.lastLineNumber}".length;

    return IntrinsicWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in rows)
            _CodeLine(
              row: row,
              focus: focus,
              colors: colors,
              style: style,
              digits: lineNumbers ? digits : null,
            ),
        ],
      ),
    );
  }
}

class _CodeLine extends StatelessWidget {
  const _CodeLine({
    required this.row,
    required this.focus,
    required this.colors,
    required this.style,
    required this.digits,
  });

  final CodeRow row;
  final LineFocus focus;
  final CodeColors colors;
  final TextStyle style;

  /// How many digits the line numbers have, or `null` without them.
  final int? digits;

  @override
  Widget build(BuildContext context) {
    // A leaving line has no number; line 0 never exists, so it gets the
    // focus of the lines outside the highlight.
    final number = row.number ?? 0;
    final band = focus.highlightOf(number);
    final opacity = lerpDouble(dimmedOpacity, 1, focus.of(number).clamp(0, 1))!;
    final fontSize = style.fontSize ?? 14;
    final strength = band.clamp(0.0, 1.0);
    final line = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.highlight.withValues(
          alpha: colors.highlight.a * strength,
        ),
        border: Border(
          left: BorderSide(
            color: colors.focus.withValues(alpha: strength),
            width: 3,
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: fontSize / 2),
        child: Opacity(
          opacity: opacity * row.presence,
          child: Row(
            children: [
              if (digits case final digits?) ...[
                Text(
                  "${row.number ?? ""}".padLeft(digits),
                  style: style.copyWith(
                    color: Color.lerp(colors.comment, colors.focus, strength),
                    fontVariations: strength > 0.5
                        ? const [boldWeight]
                        : style.fontVariations,
                  ),
                ),
                SizedBox(width: fontSize),
              ],
              Text.rich(
                row.tokens.span(colors, style),
                style: style,
                softWrap: false,
              ),
            ],
          ),
        ),
      ),
    );
    return RoomBox.share(
      row.presence,
      axes: const {Axis.vertical},
      alignment: Alignment.topLeft,
      clip: true,
      child: line,
    );
  }
}

/// Turns a line of highlighted code into text.
extension CodeLineSpan on List<CodeToken> {
  /// This line of code as text in [style], colored with [colors].
  TextSpan span(CodeColors colors, TextStyle style) => TextSpan(
    style: style,
    children: [
      for (final token in this)
        TextSpan(text: token.text, style: colors.styleOf(token.kind, style)),
    ],
  );
}
