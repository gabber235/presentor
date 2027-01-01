/// Numbers as the settings of a space say them.
extension NumberWords on double {
  /// It with no more digits than it needs: no two numbers read the same.
  String get inFull {
    final text = toStringAsFixed(6);
    final short = text.contains(".")
        ? text.replaceFirst(RegExp(r"\.?0+$"), "")
        : text;
    return double.parse(short) == this ? short : "$this";
  }
}
