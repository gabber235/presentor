part of "studio_screen.dart";

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.studio,
    required this.onClose,
    required this.panels,
    required this.onSettings,
    required this.onConflicts,
    required this.onTakes,
    required this.inTakes,
  });

  final Widget panels;

  /// Shows what the talk lets the presenter change, or null for a talk
  /// without that.
  final VoidCallback? onSettings;

  /// Shows what there is to choose.
  final VoidCallback onConflicts;

  /// Shows the takes or the talk, or null where no takes are kept.
  final VoidCallback? onTakes;
  final bool inTakes;

  final StudioController studio;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final toast = studio.toast;
    final error = studio.error;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ChromeColors.line)),
      ),
      child: Row(
        children: [
          if (onSettings == null || MediaQuery.sizeOf(context).width >= 1040)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .22,
              ),
              child: Text(
                studio.deck.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 16.0.chrome(weight: 650),
              ),
            ),
          const SizedBox(width: 16),
          _ChromeButton(
            key: const ValueKey("studio_toggle"),
            label: "Studio",
            icon: Icons.chevron_left_rounded,
            onPressed: onClose,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: studio.importStatus != null
                  ? _ImportProgress(
                      status: studio.importStatus!,
                      file: studio.importFile,
                    )
                  : switch ((studio.brokenFile, error, toast)) {
                      (final broken?, _, _) => _BrokenFile(
                        broken,
                        onRepair: () => unawaited(studio.repair()),
                      ),
                      (_, final error?, _) => _Toast(
                        key: const ValueKey("studio_error"),
                        text: error.split("\n").first,
                        detail: error,
                        color: ChromeColors.ink,
                      ),
                      (_, _, final toast?) => _Toast(
                        key: const ValueKey("studio_toast"),
                        text: toast,
                        color: const Color(0xFF464260),
                      ),
                      _ => const PlaybackMeter(),
                    },
            ),
          ),
          if (studio.recording) ...[
            const Icon(Icons.fiber_manual_record, color: ChromeColors.ink),
            const SizedBox(width: 6),
            Text("Recording", style: 14.0.chrome(color: ChromeColors.ink)),
            const SizedBox(width: 16),
          ],
          if (studio.conflictCount case final left when left > 0) ...[
            Tooltip(
              message: "Compare versions and choose what to keep",
              child: _ChromeButton(
                key: const ValueKey("studio_conflicts"),
                label: MediaQuery.sizeOf(context).width >= 1100
                    ? "$left to choose"
                    : "$left",
                icon: Icons.call_split_rounded,
                on: true,
                tint: StudioColors.problem,
                onPressed: onConflicts,
              ),
            ),
            const SizedBox(width: 10),
          ],
          if (!inTakes && MediaQuery.sizeOf(context).width >= 760) ...[
            IconButton(
              tooltip: "Undo (Z)",
              icon: const Icon(Icons.undo_rounded, size: 18),
              color: ChromeColors.text,
              disabledColor: ChromeColors.line,
              onPressed: studio.canUndo && !studio.recording
                  ? studio.undo
                  : null,
            ),
            IconButton(
              tooltip: "Redo (Shift Z)",
              icon: const Icon(Icons.redo_rounded, size: 18),
              color: ChromeColors.text,
              disabledColor: ChromeColors.line,
              onPressed: studio.canRedo && !studio.recording
                  ? studio.redo
                  : null,
            ),
            const SizedBox(
              height: 18,
              child: VerticalDivider(width: 20, color: ChromeColors.line),
            ),
          ],
          if (!inTakes && onSettings != null) ...[
            _ChromeButton(
              key: const ValueKey("studio_settings_button"),
              label: "Settings",
              icon: Icons.tune_rounded,
              onPressed: onSettings,
            ),
            const SizedBox(width: 10),
          ],
          if (onTakes != null) ...[
            _ChromeButton(
              key: const ValueKey("studio_takes"),
              label: "Performances",
              icon: Icons.history_rounded,
              on: inTakes,
              onPressed: studio.recording ? null : onTakes,
            ),
            const SizedBox(width: 14),
          ],
          if (!inTakes) panels,
          if (!inTakes &&
              studio.talkId != null &&
              studio.workspacePath != null) ...[
            const SizedBox(width: 14),
            _ChromeButton(
              key: const ValueKey("studio_export"),
              label: "Export",
              on: true,
              icon: Icons.ios_share_rounded,
              onPressed: studio.recording || studio.importing
                  ? null
                  : () {
                      if (studio.playing) studio.togglePlay();
                      studio.stopPreview();
                      unawaited(
                        showStudioExport(
                          context,
                          studio,
                          onChoose: () {
                            studio.openToChoose(studio.conflicts.first);
                            onConflicts();
                          },
                        ),
                      );
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class _ImportProgress extends StatelessWidget {
  const _ImportProgress({required this.status, required this.file});
  final String status;
  final String? file;

  @override
  Widget build(BuildContext context) {
    final name = file;
    final dot = name?.lastIndexOf(".") ?? -1;
    final title = name == null
        ? null
        : audioTitle(dot > 0 ? name.substring(0, dot) : name);
    return Tooltip(
      message: name ?? status,
      child: LayoutBuilder(
        builder: (context, box) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (box.maxWidth >= 18)
              const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: StudioColors.accent,
                ),
              ),
            if (box.maxWidth >= 64) ...[
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: 13.0.chrome(weight: 550),
                ),
              ),
              if (title != null && box.maxWidth >= 260) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 13.0.chrome(color: ChromeColors.muted),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Says that nothing of the talk's studio file reads, and offers the way
/// back.
class _BrokenFile extends StatelessWidget {
  const _BrokenFile(this.broken, {required this.onRepair});

  final StudioFileBroken broken;
  final VoidCallback onRepair;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: _Toast(
          key: const ValueKey("studio_broken_file"),
          text: "The timings and sounds of this talk cannot be read",
          detail: broken.reason,
          color: ChromeColors.ink,
        ),
      ),
      const SizedBox(width: 10),
      _ChromeButton(
        key: const ValueKey("studio_repair"),
        label: switch (broken.backup) {
          final made? => "Restore the copy of ${made.stamp}",
          null => "Start a new file",
        },
        icon: Icons.settings_backup_restore_rounded,
        onPressed: onRepair,
      ),
    ],
  );
}

class _Toast extends StatelessWidget {
  const _Toast({
    required this.text,
    required this.color,
    this.detail,
    super.key,
  });

  final String text;
  final Color color;

  /// What the tooltip says, [text] when null.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Tooltip(
          message: detail ?? text,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 13.0.chrome(weight: 550),
          ),
        ),
      ),
    );
  }
}
