import "package:presentor_studio/src/studio_times.dart";

/// The grammar of the keys the studio stores, the same as the framework's
/// `ScriptKey` builds them (a test in presentor_test holds the two to the
/// same answers), so a row can only name something a play can reach.
///
/// A key is a path of scopes from the slide down, joined by `/`, such as
/// `Launch/fall/bounce#2/drop@hit`:
///
/// - a scope is a name, with `#` and the round of a named loop after it
///   (`bounce#2`), or `@` and the name of an actor that plays a behaviour
///   (`@queue`);
/// - a mark ends the key with `@` and its name after a beat (`drop@hit`).
///
/// A name is never empty and holds none of [separators].
extension type StudioKey._(String _) {
  /// The characters that join names into keys; no name holds one.
  static const separators = "/#@";

  static const _name = "[^/#@]+";
  static const _scope = "@?$_name(?:#[0-9]+)?";
  static final _key = RegExp("^$_scope(?:/$_scope)*(?:(?<!/)@$_name)?\$");
  static final _mark = RegExp("[^/]@$_name\$");
  static final _rounds = RegExp("#[0-9]+");

  /// Whether [name] can be part of a key: not empty, and without any of
  /// [separators].
  static bool isName(String name) => RegExp("^$_name\$").hasMatch(name);

  /// Whether [key] is a key of the grammar.
  static bool isKey(String key) => _key.hasMatch(key);

  /// Whether [key] names a mark of a beat, such as `Launch/climb@arrive`.
  static bool isMark(String key) => isKey(key) && _mark.hasMatch(key);

  /// [key] with the round of every loop left out, such as
  /// `Launch/fall/bounce/drop` for `Launch/fall/bounce#2/drop`.
  static String withoutRounds(String key) => key.replaceAll(_rounds, "");

  /// Throws a [FormatException] saying why when [key] is not a key of the
  /// grammar, or not one of [kind]: only a mark key sets a mark, and a mark
  /// key sets nothing else.
  static void check(String key, StudioKind kind) {
    if (!isKey(key)) {
      throw FormatException(
        '"$key" is not a key: names joined by "/", each with an optional '
        '"#round", and an optional "@mark" at the end, such as '
        "Launch/fall/bounce#2/drop@hit",
      );
    }
    if (isMark(key) == (kind == StudioKind.mark)) return;
    throw FormatException(
      kind == StudioKind.mark
          ? '"$key" names no mark; a mark key ends in @name, such as '
                "Launch/climb@arrive"
          : '"$key" names a mark, which sets no ${kind.name}',
    );
  }
}
