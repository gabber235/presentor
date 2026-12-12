import "package:dart_casing/dart_casing.dart";

/// Helpers on text.
extension StringX on String {
  /// This text in title case.
  String titleCase() {
    if (isEmpty) return this;
    return Casing.titleCase(this);
  }
}

/// A hash of text that stays the same between runs.
extension StableHash on String {
  /// A hash of this text that is the same on every run and platform, unlike
  /// [hashCode], so it can seed choices that goldens compare.
  int get stableHash {
    var hash = 0x811c9dc5;
    for (final unit in codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
