import "package:presentor_cli/src/deck/moment_text.dart";

/// A place in a talk, as people write it after the name of the talk and as
/// every report names it.
///
/// Slides and stages count from 1 here, as in the slide footer, and so does
/// everything a person reads.
sealed class DeckPlace {
  const DeckPlace();

  /// Reads the places in [text]: numbers of slides (`7`, `7,9`, `7..9`), of
  /// stages (`7/2`, `7/2..4`), a moment or a stretch of the talk (`122.8s`,
  /// `96s..128s`), and otherwise a name: a key, such as `TcpSlide/drops`, or
  /// words of the title of a slide.
  ///
  /// Throws a [FormatException] for a number that can be no place.
  static List<DeckPlace> parse(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const FormatException("An empty text is no place in a talk");
    }
    if (_moment.hasMatch(trimmed)) {
      final time = parseMoment(trimmed);
      return [PlaceInTime(time, null)];
    }
    if (_stretch.firstMatch(trimmed) case final match?) {
      final start = parseMoment(match[1]!);
      final end = parseMoment(match[2]!);
      if (start >= end) {
        throw FormatException("The end of $trimmed comes before its start");
      }
      return [PlaceInTime(start, end)];
    }
    if (!_numbers.hasMatch(trimmed)) return [NamedPlace(trimmed)];
    final parts = trimmed.split(",");
    final places = [for (final part in parts) _numbered(part, of: trimmed)];
    final isMixed =
        places.any((place) => place.stages == null) &&
        places.any((place) => place.stages != null);
    if (isMixed) {
      throw FormatException(
        "$trimmed can be read in two ways. Name the slide of every stage, as "
        "in 7/2,7/4, and give slides apart from stages, as in 7/2 9",
      );
    }
    return places;
  }

  static final _moment = RegExp(r"^\d+(\.\d+)?(ms|s)$");
  static final _stretch = RegExp(
    r"^(\d+(?:\.\d+)?(?:ms|s)?)\.\.(\d+(?:\.\d+)?(?:ms|s))$",
  );
  static final _numbers = RegExp(r"^[\d/,.]+$");
  static final _range = RegExp(r"^(\d+)(?:\.\.(\d+))?$");

  static NumberedPlace _numbered(String part, {required String of}) {
    final halves = part.split("/");
    final slides = _range.firstMatch(halves.first);
    final stages = halves.length == 2 ? _range.firstMatch(halves.last) : null;
    if (slides == null ||
        halves.length > 2 ||
        halves.length == 2 && stages == null) {
      throw FormatException(
        "$of is no place in a talk. Write 7 or 7..9 for slides, 7/2 or "
        "7/2..4 for stages, and 96s..128s for a stretch of time",
      );
    }
    final place = NumberedPlace(
      _from(slides),
      stages: stages == null ? null : _from(stages),
    );
    if (place.stages != null && place.slides.first != place.slides.last) {
      throw FormatException(
        "$of names stages of several slides. Give one slide before the slash",
      );
    }
    return place;
  }

  static ({int first, int last}) _from(RegExpMatch match) {
    final first = int.parse(match[1]!);
    final last = int.parse(match[2] ?? match[1]!);
    if (first < 1) {
      throw const FormatException("Slides and stages count from 1");
    }
    if (last < first) {
      throw FormatException("${match[0]} ends before it starts");
    }
    return (first: first, last: last);
  }
}

/// The slides with these numbers, or [stages] of one of them.
class NumberedPlace extends DeckPlace {
  /// The numbers of the [slides], or of the [stages] of the one slide, the last
  /// one included.
  const NumberedPlace(this.slides, {this.stages});

  /// The first and the last slide, counting from 1.
  final ({int first, int last}) slides;

  /// The first and the last stage, counting from 1, or null for all of them.
  final ({int first, int last})? stages;
}

/// A slide, stage or beat by its key, or a slide by words of its title.
class NamedPlace extends DeckPlace {
  /// The place called [name].
  const NamedPlace(this.name);

  /// The key or the words.
  final String name;
}

/// A moment or a stretch on the clock of the whole talk, as a film plays it.
class PlaceInTime extends DeckPlace {
  /// From [start] until [end], or only [start].
  const PlaceInTime(this.start, this.end);

  /// The moment, or where the stretch starts.
  final Duration start;

  /// Where the stretch ends, or null for a moment.
  final Duration? end;
}
