import "dart:math" as math;

import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:presentor/src/debug/inspect.dart";

const _wordsByLength = <int, List<String>>{
  1: ["a"],
  2: ["et", "ut", "in"],
  3: ["sit", "sed", "non"],
  4: ["amet", "elit", "enim"],
  5: ["lorem", "ipsum", "dolor"],
  6: ["tempor", "labore", "magna"],
  7: ["commodo", "aliquip", "nostrud"],
  8: ["pariatur", "deserunt", "proident"],
  9: ["consequat", "voluptate", "excepteur"],
  10: ["adipiscing", "incididunt", "cupidatat"],
  11: ["consectetur"],
  12: ["exercitation"],
};

final _number = RegExp(
  r"^[\p{N}\p{P}\p{Sc}]*\p{N}[\p{N}\p{P}\p{Sc}]*$",
  unicode: true,
);
final _digit = RegExp(r"\p{N}", unicode: true);
final _word = RegExp(r"\S+");
final _inPunctuation = RegExp(
  r"^(\p{P}*)(.*?)(\p{P}*)$",
  unicode: true,
  dotAll: true,
);

/// Neutral words in place of a text that must stay a surprise.
extension StandInText on String {
  /// As many neutral words as this text has, each as long as the word it
  /// stands for, with the same capitals and punctuation. A number becomes
  /// zeros. The same text always gives the same words.
  ///
  /// ```dart
  /// final hidden = SecretMode.hiddenOf(context);
  /// RisingText(hidden ? answer.standIn : answer, shown: ref.watch(shown))
  /// ```
  String get standIn {
    var index = 0;
    return replaceAllMapped(_word, (word) => _standInFor(word[0]!, index++));
  }
}

String _standInFor(String word, int index) {
  final core = _coreOf(word);
  return core.isEmpty
      ? _zeroed(word)
      : _dressed(_neutral(core.characters.length, index), like: word);
}

/// The letters and signs of [word] that could give it away: what is between
/// its punctuation, or nothing for a number or for punctuation alone.
String _coreOf(String word) =>
    _number.hasMatch(word) ? "" : _inPunctuation.firstMatch(word)![2]!;

String _zeroed(String number) => number.replaceAll(_digit, "0");

/// [neutral] with the capitals and the punctuation of the word it is [like].
String _dressed(String neutral, {required String like}) {
  final parts = _inPunctuation.firstMatch(like)!;
  final core = parts[2]!;
  final cased = switch (core) {
    _ when core.toLowerCase() == core => neutral,
    _ when core.length > 1 && core.toUpperCase() == core =>
      neutral.toUpperCase(),
    _ => neutral[0].toUpperCase() + neutral.substring(1),
  };
  return "${parts[1]}$cased${parts[3]}";
}

String _neutral(int length, int index) {
  final words = _wordsByLength[length];
  if (words != null) return words[index % words.length];
  final first = _wordsByLength[_wordsByLength.length]!.first;
  return first + _neutral(length - first.length, index);
}

/// Draws the text of [child] in neutral words ([StandInText.standIn]) while
/// [enabled]. Every word fills the place of the one it stands for, so the
/// lines break where they do in the text itself.
class StandIn extends SingleChildRenderObjectWidget {
  /// Covers the words of [child] while [enabled].
  const StandIn({required this.enabled, super.child, super.key});

  /// Whether the neutral words show.
  final bool enabled;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderStandIn(enabled);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderStandIn).enabled = enabled;
  }
}

class _RenderStandIn extends RenderProxyBox implements RenderCover {
  _RenderStandIn(this._enabled);

  bool get enabled => _enabled;
  bool _enabled;
  set enabled(bool value) {
    if (value == _enabled) return;
    _enabled = value;
    markNeedsPaint();
  }

  List<_PlacedWord>? _words;
  InlineSpan? _wordsFor;

  void _forgetWords() {
    for (final word in _words ?? const <_PlacedWord>[]) {
      word.painter.dispose();
    }
    _words = null;
  }

  @override
  void performLayout() {
    super.performLayout();
    _forgetWords();
  }

  @override
  void dispose() {
    _forgetWords();
    super.dispose();
  }

  @override
  bool get covers => _enabled;

  @override
  bool get standInFills => false;

  @override
  ({RenderParagraph paragraph, String words})? get standInWords {
    final paragraph = _paragraphIn(child);
    if (paragraph == null) return null;
    return (
      paragraph: paragraph,
      words: [for (final word in _wordsOf(paragraph)) word.word].join(" "),
    );
  }

  /// The neutral words in the places of the words of [paragraph].
  List<_PlacedWord> _wordsOf(RenderParagraph paragraph) {
    if (paragraph.text != _wordsFor) _forgetWords();
    _wordsFor = paragraph.text;
    return _words ??= _place(paragraph);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_enabled) return super.paint(context, offset);
    final paragraph = _paragraphIn(child);
    if (paragraph == null) return;
    for (final word in _wordsOf(paragraph)) {
      word.paint(context.canvas, offset);
    }
  }

  static RenderParagraph? _paragraphIn(RenderObject? below) {
    if (below is RenderParagraph?) return below;
    RenderParagraph? found;
    below.visitChildren((child) => found ??= _paragraphIn(child));
    return found;
  }

  static List<_PlacedWord> _place(RenderParagraph paragraph) {
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
    final placed = <_PlacedWord>[];
    for (final word in _word.allMatches(text)) {
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: word.start, extentOffset: word.end),
      );
      if (boxes.isEmpty) continue;
      placed.add(
        _PlacedWord.closest(
          word[0]!,
          boxes.first.toRect(),
          like: paragraph,
          after: placed.lastOrNull?.word,
        ),
      );
    }
    return placed;
  }
}

/// A neutral word drawn in the [place] of a real one.
class _PlacedWord {
  _PlacedWord(this.word, this.place, {required RenderParagraph like})
    : painter = TextPainter(
        text: TextSpan(text: word, style: like.text.style),
        textDirection: like.textDirection,
        textScaler: like.textScaler,
        maxLines: 1,
      )..layout();

  /// The neutral word that needs the least stretching to fill the [place] of
  /// [real], and is not the one [after] which it comes.
  factory _PlacedWord.closest(
    String real,
    Rect place, {
    required RenderParagraph like,
    required String? after,
  }) {
    final core = _coreOf(real);
    if (core.isEmpty) return _PlacedWord(_zeroed(real), place, like: like);
    final length = core.characters.length;
    final candidates = [
      for (var other = math.max(1, length - 3); other <= length + 3; other++)
        for (var index = 0; index < 3; index++) _neutral(other, index),
    ];
    _PlacedWord? closest;
    for (final candidate in candidates.toSet()) {
      final word = _dressed(candidate, like: real);
      if (word.toLowerCase() == after?.toLowerCase()) continue;
      final tried = _PlacedWord(word, place, like: like);
      if (closest != null && closest._stretch <= tried._stretch) {
        tried.painter.dispose();
        continue;
      }
      closest?.painter.dispose();
      closest = tried;
    }
    return closest!;
  }

  final String word;
  final Rect place;
  final TextPainter painter;

  double get _scale => place.width / math.max(painter.width, 1);

  double get _stretch => math.log(_scale).abs();

  void paint(Canvas canvas, Offset offset) {
    final top = painter
        .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: word.length),
        )
        .first
        .top;
    canvas
      ..save()
      ..translate(offset.dx + place.left, offset.dy + place.top - top)
      ..scale(_scale, 1);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
  }
}
