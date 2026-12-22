import "package:meta/meta.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/studio_clip.dart";

/// How much a [SoundKind] stands out: only its level, in decibels on top of
/// what brings the sound picked for it to the loudness of an effect
/// ([SoundBalance]).
enum SoundImportance {
  /// In the background, 6 dB under a normal sound, such as a whoosh.
  low(-6),

  /// As loud as an effect is by itself.
  normal(0),

  /// Up front, 3 dB over a normal sound, such as an impact.
  high(3);

  const SoundImportance(this.level);

  /// What it adds to the level of a sound, in decibels.
  final double level;
}

/// Which moment of a sound falls on the moment a [SoundKind] is cued for.
enum SoundLanding {
  /// Where it hits ([StudioSound.hit]), so it starts before its cue: a
  /// sound with one moment, such as a whoosh, a pop or an impact. A cue of
  /// one is the moment to hear it, not the start of what leads up to it.
  hit,

  /// Its start: a sound that goes along with something, such as a line
  /// that draws or a tank that fills.
  start,
}

/// When a sound of a [SoundKind] is over.
enum SoundEnding {
  /// At its own end, so it may ring on after its beat.
  own,

  /// With its beat at the latest: a sound that is something happening, such
  /// as the pencil of a line that draws itself, which must not go on once
  /// the line is there. A longer sound is cut there with a short fade.
  beat,
}

/// A [SoundKind] a beat hits, and the cue it hits it on: the beat's own
/// start, one of its marks ([mark]) or its end ([end]), each a cue of its
/// own key ([keyIn]). A kind on its own hits the start; [SoundKind.at] and
/// [SoundKind.atEnd] make the others. One element of a beat's `sounds`.
abstract interface class SoundHit {
  /// The kind that sounds.
  SoundKind get kind;

  /// The name of the mark of the beat it hits, or null.
  String? get mark;

  /// Whether it hits the end of its beat.
  bool get end;

  /// The key of the cue it plays with in the beat of [beat]: the beat's,
  /// its mark's ([ScriptKey.mark]) or its end's ([ScriptKey.end]).
  String keyIn(String beat);
}

/// A kind of sound a talk names in code, such as a whoosh, with how much it
/// stands out ([importance]): the folder's sound library holds a group of
/// sounds of each kind by its [name], and a film and the studio play one
/// of them for every beat that hits it, picked per cue.
///
/// A kind is its [name]: the same name is the same kind, whose group and
/// last played sound every declaration shares. A talk names its kinds
/// once, as constants:
///
/// ```dart
/// abstract final class Sounds {
///   static const whoosh = SoundKind("whoosh", importance: .low);
/// }
/// ```
@immutable
class SoundKind implements SoundHit {
  /// The kind [name], of [importance], whose sounds land on their cue by
  /// their hit or their start ([landing]) and end by themselves or with
  /// their beat ([ending]). Its name is one word of letters, digits, `_`
  /// and `-` ([check]).
  const SoundKind(
    this.name, {
    this.importance = SoundImportance.normal,
    this.landing = SoundLanding.hit,
    this.ending = SoundEnding.own,
  });

  /// The name of the kind, and of its group in the library, such as
  /// `whoosh`.
  final String name;

  /// How much it stands out, which sets its level.
  final SoundImportance importance;

  /// Which moment of its sounds falls on the moment it is cued for.
  final SoundLanding landing;

  /// When its sounds are over.
  final SoundEnding ending;

  @override
  SoundKind get kind => this;

  @override
  String? get mark => null;

  @override
  bool get end => false;

  @override
  String keyIn(String beat) => beat;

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
  bool operator ==(Object other) => other is SoundKind && other.name == name;

  @override
  int get hashCode => name.hashCode;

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
  String keyIn(String beat) => switch (mark) {
    final mark? => ScriptKey.mark(beat, mark),
    null => ScriptKey.end(beat),
  };

  @override
  bool operator ==(Object other) =>
      other is _Hit &&
      other.kind == kind &&
      other.mark == mark &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, mark, end);
}
