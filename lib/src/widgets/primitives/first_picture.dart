import "dart:async";
import "dart:convert";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// Keeps the picture a talk opens with, for a drawing that takes seconds to get
/// ready. The next time the talk opens, the audience sees that picture until the
/// drawing goes on from it.
///
/// It is only for the first moment of a talk that opens from its beginning
/// ([Presentor.opensWith]), and only where nothing but the code, Studio and the
/// screen decides what that looks like ([Deck.opensAlike]). Anywhere else a
/// drawing shows nothing of the kind.
///
/// An app that keeps one puts a [FirstPictureScope] around its talk.
abstract interface class FirstPicture {
  /// The picture when it shows exactly [look] ([lookOf]), for who asks to
  /// dispose, or null.
  FutureOr<ui.Image?> find(String look);

  /// Whether it takes a new picture when it has none.
  bool get keeps;

  /// Keeps [picture], which shows [look], in place of what it had, and disposes
  /// it.
  void keep(String look, ui.Image picture);

  /// The one for what is drawn at [context], or null.
  static FirstPicture? maybeOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<FirstPictureScope>();
    return scope?.use == DrawnFor.of(context) ? scope?.picture : null;
  }

  /// What decides besides the code how the first moment of [presentor] looks,
  /// as text: what Studio and the viewer set, and what the drawing itself says
  /// it is [made] with, such as its size.
  static String lookOf(Presentor presentor, Map<String, Object?> made) =>
      jsonEncode({
        ...made,
        "still": presentor.reducesMotion,
        "studio": [
          for (final MapEntry(key: (:key, :setting), :value)
              in presentor.signals.overrides.cells.entries)
            jsonEncode([key, setting.name, setting.value.store(value)]),
        ]..sort(),
      });
}

/// Gives the drawings in [child] the [FirstPicture] of their talk.
class FirstPictureScope extends InheritedWidget {
  /// Gives [child] the [picture].
  const FirstPictureScope(
    this.picture, {
    required super.child,
    this.use = DrawnFor.audience,
    super.key,
  });

  /// Where the drawing finds and keeps its picture, or null for nowhere.
  final FirstPicture? picture;

  /// Only what is drawn for this has it, so that a handout made while the talk
  /// shows waits for the drawing itself.
  final DrawnFor use;

  @override
  bool updateShouldNotify(FirstPictureScope oldWidget) =>
      !identical(picture, oldWidget.picture) || use != oldWidget.use;
}
