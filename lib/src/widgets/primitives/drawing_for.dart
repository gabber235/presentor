import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:presentor/src/widgets/primitives/live_only.dart";

/// What the pictures of a slide are for, for a drawing that can choose
/// between coming in time and being as good as it can be.
///
/// An export says it with a [DrawingFor]. Without one an [audience] looks,
/// except where live content is off ([LiveMode]): that is a [still].
enum DrawnFor {
  /// Somebody looks now, so a picture that comes too late is worth less than
  /// one with fewer dots.
  audience,

  /// The pictures of a film, each one frame after the one before. Every one is
  /// drawn in full however long it takes, by the clock of the talk alone, so
  /// that whoever films the same frames gets the same pictures.
  film,

  /// A picture that stands by itself, drawn in full.
  still,

  /// A small picture in a list of talks that nobody opened yet. A drawing that
  /// has to load much or needs the graphics card does not begin for it, and
  /// says so with its error, so that the list shows a cover instead.
  glance;

  /// What the pictures at [context] are for.
  static DrawnFor of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DrawingFor>()?.use ??
      (LiveMode.of(context) ? audience : still);
}

/// Says what the pictures of [child] are for. It changes nothing else: what
/// only shows live ([LiveOnly]) still goes by the [LiveMode] around it.
class DrawingFor extends InheritedWidget {
  /// Says that [child] is drawn for [use].
  const DrawingFor(
    this.use, {
    required super.child,
    this.scale,
    this.isPassing,
    super.key,
  });

  /// What the pictures are for.
  final DrawnFor use;

  /// How many dots the picture that is made gets for a pixel of the slide. Null
  /// is what the [DrawingFor] around this one says, and without one as many as the
  /// screen has. What Flutter draws is as sharp as that by itself. A drawing that
  /// makes a picture of its own looks here ([scaleOf]).
  final double? scale;

  /// Whether the pictures are only passed now, on the way to the part of a film
  /// that is made. Nobody sees them. A drawing that has the graphics card make a
  /// picture of its own can leave that out as long as it lasts, and nothing
  /// else: what a slide can read from the drawing stays as it is without it.
  ///
  /// A widget that takes a picture of a drawing and shows it later, such as a
  /// freeze frame, needs that drawing in full. It puts one of its own around it,
  /// which does not pass anything unless it says so:
  ///
  /// ```dart
  /// DrawingFor(
  ///   DrawnFor.of(context),
  ///   child: RepaintBoundary(key: frozen, child: drawing),
  /// )
  /// ```
  final ValueListenable<bool>? isPassing;

  /// The [isPassing] of the pictures at [context], or null.
  static ValueListenable<bool>? passingOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DrawingFor>()?.isPassing;

  /// The [scale] of the pictures at [context], or null.
  static double? scaleOf(BuildContext context) {
    var nearest = context.getElementForInheritedWidgetOfExactType<DrawingFor>();
    while (nearest != null) {
      final scale = (nearest.widget as DrawingFor).scale;
      context.dependOnInheritedElement(nearest);
      if (scale != null) return scale;
      InheritedElement? around;
      nearest.visitAncestorElements((parent) {
        around = parent.getElementForInheritedWidgetOfExactType<DrawingFor>();
        return false;
      });
      nearest = around;
    }
    return null;
  }

  @override
  bool updateShouldNotify(DrawingFor oldWidget) =>
      use != oldWidget.use ||
      scale != oldWidget.scale ||
      isPassing != oldWidget.isPassing;
}
