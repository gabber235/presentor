import "dart:async";
import "dart:convert";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// Keeps what a drawing that takes seconds to get ready showed first, so that
/// the next time the talk opens the audience sees that picture until the
/// drawing goes on from it.
///
/// An app that keeps them puts a [FirstPicturesScope] around its talk. Without
/// one a drawing shows nothing of the kind, as in an export and in a test.
abstract interface class FirstPictures {
  /// The picture of [look], for who asks to dispose, or null when there is none
  /// that is still true. It comes at once when it was [expect]ed in time.
  FutureOr<ui.Image?> find(FirstLook look);

  /// Makes the pictures of [moments] ready ([FirstLook.momentOf]), where the
  /// talk is and where it may go next, and lets go of the others.
  void expect(Set<String> moments);

  /// Keeps [picture] as that of [look], and disposes it.
  void keep(FirstLook look, ui.Image picture);

  /// The ones for what is drawn at [context], or null.
  static FirstPictures? maybeOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<FirstPicturesScope>();
    if (scope == null || scope.use != DrawnFor.of(context)) return null;
    return scope.pictures;
  }
}

/// Gives the drawings in [child] their [FirstPictures].
class FirstPicturesScope extends InheritedWidget {
  /// Gives [child] the [pictures].
  const FirstPicturesScope(
    this.pictures, {
    required super.child,
    this.use = DrawnFor.audience,
    super.key,
  });

  /// What the drawings find and keep their pictures in.
  final FirstPictures pictures;

  /// Only what is drawn for this has them, so that a handout made while the
  /// talk shows waits for the drawing itself.
  final DrawnFor use;

  @override
  bool updateShouldNotify(FirstPicturesScope oldWidget) =>
      !identical(pictures, oldWidget.pictures) || use != oldWidget.use;
}

/// Which drawing shows something for the first time, and everything besides
/// the code of the talk that decides what that is.
@immutable
class FirstLook {
  /// The look at [moment] of the drawing called [name], made with [made].
  const FirstLook(this.moment, this.name, this.made);

  /// The drawing called [name] where [presentor] is, [made] with what else it
  /// is made from, such as its size.
  ///
  /// Null where the slide does not show what it shows when a talk opens there
  /// ([Presentor.opensAt]): such a moment does not come back.
  static FirstLook? of(
    Presentor presentor,
    String name,
    Map<String, Object?> made,
  ) {
    final slide = presentor.currentSlide;
    final at = slide == null ? null : presentor.opensAt;
    if (slide == null || at == null) return null;
    return FirstLook(
      momentOf(slide, presentor.position.value.stage),
      name,
      jsonEncode({
        ...made,
        "at": at.name,
        "still": presentor.reducesMotion,
        "knobs": [
          for (final MapEntry(key: cell, value: value)
              in presentor.signals.overrides.toJson().entries)
            if (value[StudioSetting.knob.name] case final knob?) [cell, knob],
        ],
      }),
    );
  }

  /// The moment that [slide] begins [stage].
  static String momentOf(Slide slide, int stage) => "${slide.id}/$stage";

  /// Where it is in the talk ([momentOf]).
  final String moment;

  /// What the drawing is called.
  final String name;

  /// What it is made with, as text.
  final String made;

  @override
  bool operator ==(Object other) =>
      other is FirstLook &&
      other.moment == moment &&
      other.name == name &&
      other.made == made;

  @override
  int get hashCode => Object.hash(moment, name, made);

  @override
  String toString() => "$moment/$name $made";
}
