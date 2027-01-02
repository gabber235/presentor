/// How bad something a check found is.
enum LintLevel {
  /// The audience sees something broken, such as covered text or light that
  /// flickers.
  problem,

  /// Probably unintended, worth a look.
  warning,
}
