import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/studio/handles.dart";
import "package:presentor_3d/src/studio/path_knob.dart";
import "package:presentor_3d/src/studio/space_handle.dart";

/// Looks around, moves and turns the camera of a path from what it shows now,
/// with its way ahead drawn in the picture.
class PathHandle extends StatelessWidget {
  /// Creates the handle of the path of [space], which [edit] changes.
  const PathHandle(
    this.space,
    this.edit,
    this.look, {
    required this.isChosen,
    super.key,
  });

  /// The space.
  final Space space;

  /// The changes.
  final KnobEdit<PathEdits> edit;

  /// How the space lies on the slide.
  final SpaceLook look;

  /// Whether to show the way of the camera.
  final bool isChosen;

  /// Degrees the camera goes around for a pixel of the screen.
  static const _perPixel = .3;

  @override
  Widget build(BuildContext context) {
    final moment = Presentation.signalsOf(context).read(space.camera).moment;
    if (moment == null) return const SizedBox.expand();
    final pixel = KnobHandle.of(context).pixel;
    final tool = PathTool(look.view, moment);
    final foot = look.box.bottomCenter - Offset(0, 34 * pixel);
    final tall = look.box.height;
    final tools =
        <(String, IconData, MouseCursor, Sight Function(Sight now, Offset by))>[
          (
            "Look around",
            Icons.visibility_rounded,
            SystemMouseCursors.move,
            (now, by) => now.pannedBy(by.dx / tall, by.dy / tall),
          ),
          (
            "Move camera",
            Icons.open_with_rounded,
            SystemMouseCursors.move,
            (now, by) => now.movedBy(by.dx / tall, by.dy / tall),
          ),
          (
            "Move around subject",
            Icons.threesixty_rounded,
            SystemMouseCursors.grab,
            (now, by) => now.orbitedBy(
              -by.dx / pixel * _perPixel,
              -by.dy / pixel * _perPixel,
            ),
          ),
          (
            "Closer or farther",
            Icons.zoom_in_rounded,
            SystemMouseCursors.resizeUpDown,
            (now, by) => now.fartherBy(exp(by.dy / pixel / 200)),
          ),
        ];
    return KnobGrips(
      children: [
        if (isChosen) HandleLines(_way(tool, moment)),
        for (final (at, (name, icon, cursor, change)) in tools.indexed)
          () {
            final place =
                foot + Offset((at - (tools.length - 1) / 2) * 46 * pixel, 0);
            return KnobGrip(
              key: ValueKey(name),
              edit,
              action: name,
              icon: icon,
              cursor: cursor,
              step: 4 * pixel,
              at: (_) => place,
              move: (edits, to) =>
                  tool.made(edits, (now) => change(now, to - place)),
            );
          }(),
      ],
    );
  }

  /// The way that is still to go, where the picture shows it.
  List<Path> _way(PathTool tool, PathMoment moment) {
    final near = look.sight.distance * .3;
    final end = tool.nearby.end;
    return [
      lineThrough([
        for (var at = moment.seconds; at <= end; at += .1)
          switch (tool.sightAt(at).eye) {
            final eye when eye.distanceTo(look.sight.eye) > near => look.at(
              eye,
            ),
            _ => null,
          },
      ]),
    ];
  }
}
