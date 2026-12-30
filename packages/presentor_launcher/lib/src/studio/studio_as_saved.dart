import "package:material_ui/material_ui.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

/// Has [child] change only what the file holds: while the talk shows a version
/// that is only looked at, a press on it ends that and does nothing else, so
/// the next one works on what is there.
class AsSaved extends StatelessWidget {
  /// Guards [child], which edits [studio].
  const AsSaved({required this.studio, required this.child, super.key});

  /// What [child] edits.
  final StudioController studio;

  /// The part of the studio to press on.
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: studio.looking ? (_) => studio.look(null) : null,
    child: AbsorbPointer(absorbing: studio.looking, child: child),
  );
}
