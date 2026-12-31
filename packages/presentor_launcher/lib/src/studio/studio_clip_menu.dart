import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

PopupMenuItem<VoidCallback> _action(
  IconData icon,
  String name,
  VoidCallback run, {
  Key? key,
  bool enabled = true,
  String? hint,
}) => PopupMenuItem(
  key: key,
  height: 34,
  enabled: enabled,
  value: run,
  child: Row(
    children: [
      Icon(
        icon,
        size: 16,
        color: enabled ? ChromeColors.text : ChromeColors.muted,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: 13.0.chrome(
            color: enabled ? ChromeColors.text : ChromeColors.muted,
          ),
        ),
      ),
      if (hint != null)
        Text(hint, style: 11.0.chrome(color: ChromeColors.muted)),
    ],
  ),
);

/// The action chosen from a menu of [items] at [point], which the caller
/// runs.
Future<VoidCallback?> _showActions(
  BuildContext context,
  Offset point,
  List<PopupMenuEntry<VoidCallback>> items, {
  double width = 228,
}) async {
  final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return showMenu<VoidCallback>(
    context: context,
    position: RelativeRect.fromRect(
      box.globalToLocal(point) & Size.zero,
      Offset.zero & box.size,
    ),
    color: const Color(0xFF22262F),
    constraints: BoxConstraints(minWidth: width, maxWidth: width),
    items: items,
  );
}

/// What can be done with all the selected clips at once.
Future<void> showClipsMenu(
  BuildContext context,
  StudioController studio,
  Offset point,
) async {
  final selected = studio.selected;
  final seen = studio.seen;
  final muted = studio.placements.every((p) => p.clip.muted);
  final chosen = await _showActions(context, point, [
    _action(
      muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
      muted ? "Unmute all" : "Mute all",
      () => studio.mutePlacements(muted: !muted),
    ),
    _action(
      Icons.delete_outline_rounded,
      "Remove all",
      studio.removePlacement,
      hint: "Del",
    ),
  ]);
  if (!context.mounted || studio.selected != selected) return;
  if (chosen != null) seen.edit(chosen);
}

/// The same actions from a timeline block and its inspector.
Future<void> showClipMenu(
  BuildContext context,
  StudioController studio,
  PlacedClip placed,
  Offset point,
) async {
  studio.selectPlacement(placed);
  final clip = placed.clip;
  final chosen = await _showActions(context, point, [
    _action(
      Icons.content_cut_rounded,
      "Split at playhead",
      studio.split,
      enabled: studio.canSplit,
      hint: Theme.of(context).platform == TargetPlatform.macOS
          ? "Cmd B"
          : "Ctrl B",
    ),
    if (studio.canLift)
      _action(
        Icons.remove_circle_outline_rounded,
        "Lift range",
        studio.lift,
        hint: "Del",
      ),
    _action(
      Icons.copy_rounded,
      "Duplicate",
      studio.duplicate,
      hint: Theme.of(context).platform == TargetPlatform.macOS
          ? "Cmd D"
          : "Ctrl D",
    ),
    _action(
      Icons.graphic_eq_rounded,
      studio.waveform == null ? "Edit waveform" : "Back to timeline",
      studio.waveform == null ? studio.openWaveform : studio.closeWaveform,
    ),
    _action(
      clip.muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
      clip.muted ? "Unmute" : "Mute",
      () => studio.setClip(clip.copyWith(muted: !clip.muted)),
    ),
    const PopupMenuDivider(),
    if (studio.takeStage != null)
      _action(Icons.mic_rounded, "Use as stage voice", studio.useAsTake),
    if (clip.track != ClipTrack.narration)
      _action(
        Icons.mic_none_rounded,
        clip.track == ClipTrack.voice
            ? "Convert to narration"
            : "Move to Voice",
        () => studio.moveTo(placed, ClipTrack.narration),
      ),
    if (clip.track != ClipTrack.sound)
      _action(
        Icons.graphic_eq_rounded,
        "Move to Sounds",
        () => studio.moveTo(placed, ClipTrack.sound),
      ),
    if (clip.track != ClipTrack.music)
      _action(
        Icons.music_note_rounded,
        "Move to Music",
        () => studio.moveTo(placed, ClipTrack.music),
      ),
    if (!clip.track.onePerKey && clip.key != StudioClip.fixed)
      _action(
        Icons.link_off_rounded,
        "Fix at current time",
        () => studio.attach(studio.targets(clip).first),
      ),
    const PopupMenuDivider(),
    _action(
      Icons.delete_outline_rounded,
      "Remove clip",
      studio.removePlacement,
      hint: studio.range == null ? "Del" : null,
    ),
  ]);
  if (!context.mounted || studio.placement?.clip != clip) return;
  chosen?.call();
}
