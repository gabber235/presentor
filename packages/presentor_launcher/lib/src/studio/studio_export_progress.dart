part of "studio_export.dart";

/// How a film being made is doing and how it ended.
extension _ExportProgress on _StudioExportDialogState {
  Widget _buildConfirmOverwrite(_ConfirmOverwriteView state) {
    final existingDisplay = _runner.displayPath(state.request.outputPath);
    final nextName = p.basename(state.nextAvailablePath);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(title: "Replace existing file?"),
        const SizedBox(height: 12),
        Text(
          "A video already exists at $existingDisplay. Replace it or save "
          "under a new name?",
          style: 14.0.chrome(color: ChromeColors.muted),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            _ExportButton(
              key: const ValueKey("export_overwrite_back"),
              label: "Back",
              onPressed: () => _redraw(() => _view = const _ConfigureView()),
            ),
            _ExportButton(
              key: const ValueKey("export_overwrite_rename"),
              label: "Save as $nextName",
              primary: true,
              onPressed: () {
                _outputController.text = _runner.displayPath(
                  state.nextAvailablePath,
                );
                unawaited(
                  _beginExport(
                    state.request.copyWith(
                      outputPath: state.nextAvailablePath,
                      overwriteConfirmed: false,
                    ),
                  ),
                );
              },
            ),
            _ExportButton(
              key: const ValueKey("export_overwrite_confirm"),
              label: "Replace",
              destructive: true,
              onPressed: () => unawaited(
                _beginExport(state.request.copyWith(overwriteConfirmed: true)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRunning(_RunningView state) {
    final StudioExportProgress(:phase, :detail, :fraction, :left) =
        state.progress;
    final muted = 13.0.chrome(color: ChromeColors.muted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: "Exporting video",
          subtitle: "${_studio.deck.title} · ${state.request.fps} fps",
          showClose: false,
          trailing: Text(
            "${formatExportElapsed(state.elapsed)} so far",
            key: const ValueKey("export_elapsed"),
            style: muted,
          ),
        ),
        const SizedBox(height: 18),
        if (phase.step case final step?) ...[
          Text("Step $step of ${StudioExportPhase.steps}", style: muted),
          const SizedBox(height: 2),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                phase.label,
                key: const ValueKey("export_phase"),
                style: 16.0.chrome(weight: 600),
              ),
            ),
            if (fraction != null)
              Text(
                "${(fraction * 100).floor()}%",
                key: const ValueKey("export_percent"),
                style: 16.0.chrome(weight: 600, color: const Color(0xFFC4B8FF)),
              ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            key: const ValueKey("export_progress"),
            value: fraction,
            minHeight: 6,
            color: const Color(0xFFB9AFFF),
            backgroundColor: const Color(0xFF2C303A),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                detail ?? "",
                key: const ValueKey("export_phase_detail"),
                style: muted,
              ),
            ),
            if (left != null)
              Text(
                formatExportLeft(left),
                key: const ValueKey("export_left"),
                style: 13.0.chrome(weight: 600),
              )
            else if (phase == StudioExportPhase.rendering)
              Text("Working out the time left", style: muted),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          _runner.displayPath(state.request.outputPath),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: 12.0.chrome(color: ChromeColors.muted),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_cancel_run"),
              label: _cancelling ? "Cancelling..." : "Cancel export",
              onPressed: _cancelling ? null : () => unawaited(_cancelRunning()),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _reveal(String path) async {
    try {
      await _runner.revealInFileManager(path);
      if (mounted) _redraw(() => _cannotOpen = false);
    } on Exception {
      if (mounted) _redraw(() => _cannotOpen = true);
    }
  }

  Widget _buildSucceeded(_SucceededView state) {
    final result = state.result;
    final metrics = [
      if (result.seconds case final seconds?) "${seconds.toStringAsFixed(2)}s",
      if (result.frames case final frames?) "$frames frames",
      "${result.fps} fps",
      result.theme.label,
      if (result.fileSizeBytes case final bytes?) bytes.asFileSize,
    ].join(" · ");

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: "Video exported",
          subtitle: metrics,
          trailing: const Icon(
            Icons.check_circle_rounded,
            size: 22,
            color: Color(0xFF75DFCA),
          ),
        ),
        const SizedBox(height: 16),
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF14171D),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ChromeColors.line.withValues(alpha: 0.6)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    _runner.displayPath(result.outputPath),
                    key: const ValueKey("export_success_path"),
                    style: 13.0.chrome(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  key: const ValueKey("export_copy_path"),
                  tooltip: _copiedFeedback ? "Copied" : "Copy path",
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _copiedFeedback
                        ? Icons.check_rounded
                        : Icons.content_copy_rounded,
                    size: 16,
                    color: _copiedFeedback
                        ? const Color(0xFF75DFCA)
                        : ChromeColors.muted,
                  ),
                  onPressed: () => unawaited(_copyText(result.outputPath)),
                ),
              ],
            ),
          ),
        ),
        if (_cannotOpen) ...[
          const SizedBox(height: 10),
          Text(
            "Could not open the folder.",
            style: 13.0.chrome(color: const Color(0xFFFFBF78)),
          ),
        ],
        if (result.audioClipCount case final count? when count > 0) ...[
          const SizedBox(height: 10),
          Text(
            count == 1 ? "1 audio clip mixed." : "$count audio clips mixed.",
            style: 13.0.chrome(color: ChromeColors.muted),
          ),
        ],
        if (!_useSelectionRange && result.audioCuts.isNotEmpty) ...[
          const SizedBox(height: 12),
          _StatusBanner(
            key: const ValueKey("export_audio_cuts"),
            icon: Icons.warning_amber_rounded,
            color: const Color(0xFFFFBF78),
            text: _cutSummary(result.audioCuts),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_reveal"),
              label: _runner.revealActionLabel,
              icon: Icons.folder_open_rounded,
              onPressed: () => unawaited(_reveal(result.outputPath)),
            ),
            const SizedBox(width: 10),
            _ExportButton(
              key: const ValueKey("export_done"),
              label: "Done",
              primary: true,
              onPressed: _closeDialog,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFailed(_FailedView state) {
    final failure = state.failure;
    final diagnosticBuffer = StringBuffer();
    if (failure.workingDirectory case final dir?) {
      diagnosticBuffer.writeln("Working folder: $dir");
    }
    if (failure.commandLine case final cmd?) {
      diagnosticBuffer.writeln("Command: $cmd");
    }
    if (failure.exitCode case final code?) {
      diagnosticBuffer.writeln("Exit code: $code");
    }
    if (failure.details case final details? when details.isNotEmpty) {
      if (diagnosticBuffer.isNotEmpty) diagnosticBuffer.writeln();
      diagnosticBuffer.write(details);
    }
    final diagnostics = diagnosticBuffer.toString().trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: "Export failed",
          subtitle: _studio.deck.title,
          trailing: const Icon(
            Icons.error_outline_rounded,
            size: 22,
            color: ChromeColors.ink,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          failure.message,
          key: const ValueKey("export_error_message"),
          style: 14.0.chrome(),
        ),
        if (diagnostics.isNotEmpty) ...[
          const SizedBox(height: 14),
          _DetailsDisclosure(
            toggleKey: const ValueKey("export_error_details_toggle"),
            label: "Technical details",
            expanded: _showErrorDetails,
            onToggle: () =>
                _redraw(() => _showErrorDetails = !_showErrorDetails),
            text: diagnostics,
            onCopy: () => unawaited(_copyText(diagnostics)),
            copied: _copiedFeedback,
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ExportButton(
              key: const ValueKey("export_close"),
              label: "Close",
              onPressed: _closeDialog,
            ),
            const SizedBox(width: 8),
            _ExportButton(
              key: const ValueKey("export_retry_back"),
              label: "Back",
              onPressed: () => _redraw(() => _view = const _ConfigureView()),
            ),
            const SizedBox(width: 8),
            _ExportButton(
              key: const ValueKey("export_retry"),
              label: "Try again",
              primary: true,
              onPressed: _onExportPressed,
            ),
          ],
        ),
      ],
    );
  }
}
