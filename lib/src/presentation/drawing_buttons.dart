import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The buttons of the tools a presenter draws and points with.
extension DrawingButtons on PresenterTool? {
  /// The dock buttons of the pen and the laser, with this tool chosen, and
  /// between them the one that clears the drawing in [ink], while the pen is
  /// chosen or the slide [slide] gives has one. It asks for the slide at each
  /// change of the ink, since a bar can stay as it is while the slide changes.
  /// Each sends the intent of its key to [invoke].
  List<Widget> drawingButtons({
    required SlideInk? ink,
    required int Function() slide,
    required void Function(Intent intent) invoke,
  }) => [
    DockButton(
      icon: Icons.edit_rounded,
      label: "Pen",
      keyLabel: "D",
      active: this == PresenterTool.pen,
      onPressed: () => invoke(const ToggleTool(PresenterTool.pen)),
    ),
    if (ink != null)
      ListenableBuilder(
        listenable: ink,
        builder: (context, _) {
          if (this != PresenterTool.pen && ink.strokesOf(slide()).isEmpty) {
            return const SizedBox.shrink();
          }
          return DockButton(
            icon: Icons.cleaning_services_rounded,
            label: "Clear drawing",
            keyLabel: "C",
            onPressed: () => invoke(const ClearInk()),
          );
        },
      ),
    DockButton(
      icon: Icons.highlight_rounded,
      label: "Laser",
      keyLabel: "L",
      active: this == PresenterTool.laser,
      onPressed: () => invoke(const ToggleTool(PresenterTool.laser)),
    ),
  ];
}
