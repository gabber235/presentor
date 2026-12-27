import "dart:math";

import "package:presentor/presentor.dart";

/// A line of text on screen from [start] to [end].
typedef Caption = ({Duration start, Duration end, String text});

/// Something with notes that is up from [start] to [end], such as a stage of
/// a film.
typedef CaptionedStretch = ({
  Duration start,
  Duration end,
  List<ScriptNote> notes,
});

/// What a film says, as captions for whoever cannot hear it.
///
/// The words are the notes of the stages ([AnimationRef.say]). Each note
/// starts at its own moment, is cut into pieces short enough to read at a
/// glance, and gives way to the next.
extension CaptionedStretches on Iterable<CaptionedStretch> {
  static const _longest = 84;
  static const _lettersPerSecond = 14;
  static final _shortest = 1200.ms;

  /// The captions of the notes, in order. Secret notes are left out, unless
  /// [includeSecrets]. A note that began before its stretch, such as one a
  /// cut runs through, shows for what is left of it.
  List<Caption> captions({bool includeSecrets = false}) => [
    for (final (:start, :end, :notes) in this)
      for (final (index, note) in notes.indexed)
        if (includeSecrets || !note.secret)
          for (final caption in _captionsOf(
            note.text,
            from: start + note.at,
            until: index + 1 < notes.length
                ? _earlier(start + notes[index + 1].at, end)
                : end,
          ))
            if (caption.end > start)
              (
                start: _later(caption.start, start),
                end: caption.end,
                text: caption.text,
              ),
  ];

  static Iterable<Caption> _captionsOf(
    String text, {
    required Duration from,
    required Duration until,
  }) sync* {
    final room = until - from;
    final pieces = _pieces(text);
    final letters = pieces.fold(0, (sum, piece) => sum + piece.length);
    if (letters == 0 || room <= Duration.zero) return;
    final wanted = _later(
      (1.seconds * letters) ~/ _lettersPerSecond,
      _shortest * pieces.length,
    );
    final length = _earlier(wanted, room);
    var said = 0;
    for (final piece in pieces) {
      final start = from + (length * said) ~/ letters;
      said += piece.length;
      yield (start: start, end: from + (length * said) ~/ letters, text: piece);
    }
  }

  /// [text] in pieces of at most [_longest] letters, cut after a sentence
  /// where one ends and between words otherwise.
  static List<String> _pieces(String text) {
    final pieces = <String>[];
    for (final sentence in text.trim().split(RegExp(r"(?<=[.!?…])\s+"))) {
      final words = sentence.split(RegExp(r"\s+")).where((it) => it.isNotEmpty);
      final lines = max(1, (sentence.length / _longest).ceil());
      final width = max(1, (sentence.length / lines).ceil());
      var line = "";
      for (final word in words) {
        final longer = line.isEmpty ? word : "$line $word";
        final isFull =
            longer.length > _longest || line.length + word.length / 2 > width;
        if (line.isNotEmpty && isFull) {
          pieces.add(line);
          line = word;
        } else {
          line = longer;
        }
      }
      if (line.isNotEmpty) pieces.add(line);
    }
    return pieces;
  }

  static Duration _earlier(Duration a, Duration b) => a < b ? a : b;
  static Duration _later(Duration a, Duration b) => a > b ? a : b;
}

/// The files players read captions from.
extension CaptionFiles on Iterable<Caption> {
  /// These captions on a film that starts at [start] and stops at [end].
  List<Caption> within(Duration start, Duration end) => [
    for (final caption in this)
      if (caption.end > start && caption.start < end)
        (
          start: caption.start < start ? Duration.zero : caption.start - start,
          end: (caption.end > end ? end : caption.end) - start,
          text: caption.text,
        ),
  ];

  /// As a SubRip file (`.srt`), which video players and sites take.
  String toSrt() => [
    for (final (index, (:start, :end, :text)) in indexed)
      "${index + 1}\n${_clock(start, ",")} --> ${_clock(end, ",")}\n$text\n",
  ].join("\n");

  /// As a WebVTT file (`.vtt`), which the `track` of a web page takes.
  String toVtt() => [
    "WEBVTT\n",
    for (final (:start, :end, :text) in this)
      "${_clock(start, ".")} --> ${_clock(end, ".")}\n${_escaped(text)}\n",
  ].join("\n");

  static String _escaped(String text) => text
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;");

  static String _clock(Duration time, String point) {
    String two(int number) => "$number".padLeft(2, "0");
    final millis = "${time.inMilliseconds % 1000}".padLeft(3, "0");
    return "${two(time.inHours)}:${two(time.inMinutes % 60)}:"
        "${two(time.inSeconds % 60)}$point$millis";
  }
}
