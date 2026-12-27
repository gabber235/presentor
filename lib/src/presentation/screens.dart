import "dart:ui";

import "package:flutter/foundation.dart";

/// A display attached to the computer, as the operating system describes it.
@immutable
class Screen {
  /// Creates a description of a display.
  const Screen({
    required this.id,
    required this.name,
    required this.frame,
    required this.pixelSize,
    required this.physicalSize,
    Rect? visibleFrame,
  }) : visibleFrame = visibleFrame ?? frame;

  /// The operating system's number for the display, which stays the same
  /// while it is attached, also when other displays come and go.
  final int id;

  /// The name the operating system shows for it, such as
  /// "Built-in Retina Display".
  final String name;

  /// Where the screen is on the desktop, in the operating system's logical
  /// points.
  final Rect frame;

  /// The usable area outside the menu bar and dock, or the whole frame
  /// when the platform does not distinguish it.
  final Rect visibleFrame;

  /// The size of the screen in device pixels.
  final Size pixelSize;

  /// The size of the screen in millimetres, or [Size.zero] when the display
  /// does not report it.
  final Size physicalSize;

  @override
  bool operator ==(Object other) =>
      other is Screen &&
      other.id == id &&
      other.name == name &&
      other.frame == frame &&
      other.visibleFrame == visibleFrame &&
      other.pixelSize == pixelSize &&
      other.physicalSize == physicalSize;

  @override
  int get hashCode =>
      Object.hash(id, name, frame, visibleFrame, pixelSize, physicalSize);

  @override
  String toString() => "Screen($id, $name, $frame)";
}

/// Which screen shows the slides and which the presenter view, which is
/// `null` with a single screen.
typedef ScreenAssignment = ({Screen slides, Screen? presenter});

/// Picks which screens show the slides and the presenter view.
extension ScreenPick on List<Screen> {
  /// Gives the slides the screen with the id [slides] while it is attached,
  /// and the biggest screen otherwise; the presenter view gets the biggest
  /// of the others.
  ///
  /// Screens compare by their size in millimetres when all of them report
  /// one, since a projector has fewer pixels than a laptop's screen but is far
  /// bigger. Otherwise they compare by pixels. With a single screen the
  /// slides get it.
  ScreenAssignment assign({int? slides}) {
    assert(isNotEmpty, "There is always at least one screen");
    final byPhysical = every((screen) => !screen.physicalSize.isEmpty);
    double area(Screen screen) => byPhysical
        ? screen.physicalSize.width * screen.physicalSize.height
        : screen.pixelSize.width * screen.pixelSize.height;
    final ranked = [...this]..sort((a, b) => area(b).compareTo(area(a)));
    final picked = ranked.where((screen) => screen.id == slides).firstOrNull;
    final slidesScreen = picked ?? ranked.first;
    return (
      slides: slidesScreen,
      presenter: ranked.where((screen) => screen != slidesScreen).firstOrNull,
    );
  }
}
