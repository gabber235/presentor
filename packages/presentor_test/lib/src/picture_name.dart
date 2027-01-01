import "package:presentor/presentor.dart";

/// The file names of pictures of the slides of a [Deck].
extension PictureName on Deck {
  /// The name every picture of the slide at [index] starts with, for the
  /// deck commands and the golden images alike: the number of the slide,
  /// counted from 1 as its footer does, and its id in snake case, such as
  /// `04_problem_gap_slide` for a `ProblemGapSlide` or `04_goals` for a slide
  /// with the id `goals`.
  ///
  /// The underscore of a private class is left out, and characters a file
  /// name should not hold become `_`.
  String pictureName(int index) =>
      "${"${index + 1}".padLeft(2, "0")}_${slides[index].id._snakeCase}";
}

extension on String {
  String get _snakeCase => replaceAll(RegExp("^_"), "")
      .replaceAllMapped(
        RegExp("(?<=[a-z0-9])([A-Z])|(?<=[A-Z])([A-Z])(?=[a-z])"),
        (match) => "_${match[0]}",
      )
      .toLowerCase()
      .replaceAll(RegExp("[^a-z0-9_]"), "_");
}
