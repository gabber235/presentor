import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

/// The same actions from a timeline block and its inspector.
Future<void> showClipMenu(
  BuildContext context,
  StudioController studio,
  PlacedClip placed,
  Offset point,
) async {
  studio.selectPlacement(placed);
  final clip = placed.clip;
  final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final position = box.globalToLocal(point);
  PopupMenuItem<VoidCallback> action(
    IconData icon,
    String name,
    VoidCallback run, {
    bool enabled = true,
    String? hint,
  }) => PopupMenuItem(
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
  final chosen = await showMenu<VoidCallback>(
    context: context,
    position: RelativeRect.fromRect(
      position & Size.zero,
      Offset.zero & box.size,
    ),
    color: const Color(0xFF22262F),
    constraints: const BoxConstraints.tightFor(width: 228),
    items: [
      action(
        Icons.content_cut_rounded,
        "Split at playhead",
        studio.split,
        enabled: studio.canSplit,
        hint: Theme.of(context).platform == TargetPlatform.macOS
            ? "Cmd B"
            : "Ctrl B",
      ),
      if (studio.canLift)
        action(
          Icons.remove_circle_outline_rounded,
          "Lift range",
          studio.lift,
          hint: "Del",
        ),
      action(
        Icons.copy_rounded,
        "Duplicate",
        studio.duplicate,
        hint: Theme.of(context).platform == TargetPlatform.macOS
            ? "Cmd D"
            : "Ctrl D",
      ),
      action(
        Icons.graphic_eq_rounded,
        studio.waveform == null ? "Edit waveform" : "Back to timeline",
        studio.waveform == null ? studio.openWaveform : studio.closeWaveform,
      ),
      action(
        clip.muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
        clip.muted ? "Unmute" : "Mute",
        () => studio.setClip(clip.copyWith(muted: !clip.muted)),
      ),
      const PopupMenuDivider(),
      if (studio.takeStage != null)
        action(Icons.mic_rounded, "Use as stage take", studio.useAsTake),
      if (clip.track != ClipTrack.narration)
        action(
          Icons.mic_none_rounded,
          clip.track == ClipTrack.voice
              ? "Convert to narration"
              : "Move to Voice",
          () => studio.moveTo(placed, ClipTrack.narration),
        ),
      if (clip.track != ClipTrack.sound)
        action(
          Icons.graphic_eq_rounded,
          "Move to Sounds",
          () => studio.moveTo(placed, ClipTrack.sound),
        ),
      if (clip.track != ClipTrack.music)
        action(
          Icons.music_note_rounded,
          "Move to Music",
          () => studio.moveTo(placed, ClipTrack.music),
        ),
      if (!clip.track.onePerKey && clip.key != StudioClip.fixed)
        action(
          Icons.link_off_rounded,
          "Fix at current time",
          () => studio.attach(studio.targets(clip).first),
        ),
      const PopupMenuDivider(),
      action(
        Icons.delete_outline_rounded,
        "Remove clip",
        studio.removePlacement,
        hint: studio.range == null ? "Del" : null,
      ),
    ],
  );
  if (!context.mounted || studio.placement?.clip != clip) return;
  chosen?.call();
}
