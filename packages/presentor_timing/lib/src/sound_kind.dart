import "package:meta/meta.dart";

/// How much a [SoundKind] stands out: only its level, in decibels on top of
/// the evened loudness of the sound picked for it
/// ([StudioSound.evenedGain]).
enum SoundImportance {
  /// In the background, 6 dB under a normal sound, such as a whoosh.
  low(-6),

  /// As loud as every sound of the library is evened to.
  normal(0),

  /// Up front, 3 dB over a normal sound, such as an impact.
  high(3);

  const SoundImportance(this.level);

  /// What it adds to the level of a sound, in decibels.
  final double level;
}

/// Where a [SoundKind] hits in a beat: its start, a mark of it ([mark]) or
/// its end ([end]). A kind on its own hits the start; [SoundKind.at] and
/// [SoundKind.atEnd] make the others.
abstract interface class SoundHit {
  /// The kind that sounds.
  SoundKind get kind;

  /// The name of the mark of the beat it hits, or null.
  String? get mark;

  /// Whether it hits the end of its beat.
  bool get end;
}

/// A kind of sound a talk names in code, such as a whoosh, with how much it
/// stands out ([importance]): the folder's sound library holds a group of
/// sounds of each kind by its [name], and a film and the studio play one
/// of them for every beat that hits it, picked per cue.
///
/// A talk names its kinds once, as constants:
///
/// ```dart
/// abstract final class Sounds {
///   static const whoosh = SoundKind("whoosh", importance: .low);
/// }
/// ```
@immutable
class SoundKind implements SoundHit {
  /// The kind [name], of [importance]. Its name is one word of letters,
  /// digits, `_` and `-` ([check]).
  const SoundKind(this.name, {this.importance = SoundImportance.normal});

  /// The name of the kind, and of its group in the library, such as
  /// `whoosh`.
  final String name;

  /// How much it stands out, which sets its level.
  final SoundImportance importance;

  @override
  SoundKind get kind => this;

  @override
  String? get mark => null;

  @override
  bool get end => false;

  /// This kind hitting the mark [mark] of its beat.
  SoundHit at(String mark) => _Hit(this, mark: mark);

  /// This kind hitting the end of its beat.
  SoundHit get atEnd => _Hit(this, end: true);

  static final _name = RegExp(r"^[A-Za-z0-9_-]+$");

  /// Throws a [FormatException] when [name] is no name of a kind: one
  /// word of letters, digits, `_` and `-`.
  static void check(String name) {
    if (_name.hasMatch(name)) return;
    throw FormatException(
      '"$name" is no name of a sound kind: give it one word of letters, '
      "digits, _ and -, such as whoosh",
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SoundKind &&
      other.name == name &&
      other.importance == importance;

  @override
  int get hashCode => Object.hash(name, importance);

  @override
  String toString() => "SoundKind($name, ${importance.name})";
}

@immutable
class _Hit implements SoundHit {
  const _Hit(this.kind, {this.mark, this.end = false});

  @override
  final SoundKind kind;

  @override
  final String? mark;

  @override
  final bool end;

  @override
  bool operator ==(Object other) =>
      other is _Hit &&
      other.kind == kind &&
      other.mark == mark &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, mark, end);
}
