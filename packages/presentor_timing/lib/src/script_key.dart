import "package:presentor_timing/src/overrides.dart";

/// The keys that name the stages, beats and marks of a deck, such as
/// `Launch/fall/bounce#2/drop@hit`: how they are built from names, read
/// back and matched, in one place.
///
/// A key is a path of names from the slide down. Its separators are:
///
/// - `/` between a scope and a name in it ([scoped]), such as the stage
///   `fall` of the slide `Launch`;
/// - `#` before the round of a named loop, counted from 1 ([round]), such
///   as `bounce#2`;
/// - `@` before the name of an actor that plays a behaviour ([actor]),
///   such as `@queue`, and before a mark of a beat ([mark]), such as
///   `drop@hit`.
///
/// A name never holds a separator ([check]), so a key reads back one way.
/// A key without rounds, such as `Launch/fall/bounce/drop`, names a beat or
/// a mark in every round of its loops ([withoutRounds], [covers]): an
/// [Overrides] entry under it sets every round, and one under the key of a
/// round wins over it.
extension type ScriptKey._(String _) {
  /// The characters that join names into keys.
  static final _separators = RegExp("[/#@]");

  /// The round of a loop in a key: `#` and its number.
  static final _rounds = RegExp("#([0-9]+)");

  static const _name = "[^/#@]+";
  static const _scope = "@?$_name(?:#[0-9]+)?";
  static final _key = RegExp("^$_scope(?:/$_scope)*(?:(?<!/)@$_name)?\$");
  static final _markEnd = RegExp("[^/]@$_name\$");

  /// Whether [key] reads as a key: scopes joined by `/`, each a name with an
  /// optional `#round` or an `@actor`, and an optional `@mark` at the end,
  /// such as `Launch/fall/bounce#2/drop@hit`. Every key the builders here
  /// make reads as one, so a key read from outside, such as a row of the
  /// studio file, can be checked before anything plays it.
  static bool isKey(String key) => _key.hasMatch(key);

  /// Whether [key] is a key ([isKey]) of a mark of a beat ([mark]), such as
  /// `Launch/climb@arrive`, rather than of a stage or a beat.
  static bool isMark(String key) => isKey(key) && _markEnd.hasMatch(key);

  /// Returns [name], which [what] names, such as `stage name` or `slide
  /// id`: a name that is part of a key.
  ///
  /// Throws an [ArgumentError] naming [name] when it is empty or holds one
  /// of the characters that join names into keys (`/`, `#` and `@`), since
  /// its keys could then be read as another's.
  static String check(String name, String what) {
    if (name.isNotEmpty && !name.contains(_separators)) return name;
    throw ArgumentError.value(
      name,
      what,
      'The $what "$name" must not be empty or hold "/", "#" or "@", '
      "which join names into keys",
    );
  }

  /// [name] in [scope]: `scope/name`, or [name] alone in the empty scope.
  static String scoped(String scope, String name) =>
      scope.isEmpty ? name : "$scope/$name";

  /// Round [number] of the loop [name], counted from 1: `name#number`.
  static String round(String name, int number) => "$name#$number";

  /// The mark [name] of the beat [beat]: `beat@name`.
  static String mark(String beat, String name) => "$beat@$name";

  /// The name of the mark every beat has at its end ([end]), which no mark
  /// of code may take.
  static const endMark = "end";

  /// The mark at the end of the beat [beat], `beat@end`: a play cues it as
  /// the beat ends, as it cues each of the beat's marks.
  static String end(String beat) => mark(beat, endMark);

  /// The scope of the behaviour of the actor [name]: `@name`.
  static String actor(String name) => "@$name";

  /// Whether [key] lies in [scope]: it is [scope] or a key below it.
  static bool isWithin(String key, String scope) =>
      key == scope || key.startsWith("$scope/");

  /// [key] with the round of every loop left out, such as
  /// `Launch/fall/bounce/drop` for `Launch/fall/bounce#2/drop`: the key that
  /// names it in every round.
  static String withoutRounds(String key) => key.replaceAll(_rounds, "");

  /// The round of the innermost loop in [key], counted from 1, such as 2
  /// for `Launch/fall/bounce#2/drop`, or null for a key in no loop.
  static int? roundOf(String key) =>
      switch (_rounds.allMatches(key).lastOrNull) {
        final match? => int.parse(match[1]!),
        null => null,
      };

  /// Whether the entry [entry] of an [Overrides] names [key]: it is [key],
  /// or [key] without its rounds.
  static bool covers(String entry, String key) =>
      entry == key || entry == withoutRounds(key);
}
