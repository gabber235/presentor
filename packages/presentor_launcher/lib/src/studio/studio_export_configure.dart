part of "studio_export.dart";

/// What a film is made of, before it starts.
extension _ExportConfigure on _StudioExportDialogState {
  /// The end of the first stage in the film from [start], where all it builds
  /// is there, so the preview does not open on an empty slide.
  Duration _firstPicture(Duration start) => switch (_takes) {
    final takes? => takes.resolved.segmentAt(start)?.end ?? start,
    null => _studio.timeline.at(start)?.stage.end ?? start,
  };

  void _movePoster(Duration at) {
    _redraw(() => _poster = at);
    _takes?.preview?.want(at);
  }

  Widget? _posterPicture(Duration at) {
    final brightness = _theme == StudioExportTheme.dark
        ? Brightness.dark
        : Brightness.light;
    if (_takes case final takes?) {
      return TakePicture(takes: takes, at: at, brightness: brightness);
    }
    final frame = _studio.timeline.at(at);
    if (frame == null) return null;
    return _studio.deck
        .withStudio(_studio.layer)
        .buildSlide(
          context,
          frame.stage.slide,
          stage: frame.stage.index,
          time: frame.within.onFrame,
          playthrough: _studio.play,
          brightness: brightness,
        );
  }

  Widget _posterPanel(String summary, Duration start, Duration end) {
    final deck = _studio.deck;
    final last = end - 1.frames > start ? end - 1.frames : start;
    final chosen = _poster ?? _firstPicture(start);
    final at = chosen < start
        ? start
        : chosen > last
        ? last
        : chosen;
    return SizedBox(
      width: 254,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_posterPicture(at) case final picture?) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: AspectRatio(
                aspectRatio: deck.canvasSize.aspectRatio,
                child: IgnorePointer(
                  key: const ValueKey("export_poster"),
                  child: FittedBox(child: picture),
                ),
              ),
            ),
            if (last > start) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                      ),
                      child: Slider(
                        key: const ValueKey("export_poster_time"),
                        padding: const EdgeInsets.only(left: 7, right: 12),
                        value: at.inMicroseconds.toDouble(),
                        min: start.inMicroseconds.toDouble(),
                        max: last.inMicroseconds.toDouble(),
                        semanticFormatterCallback: (value) =>
                            studioTime(value.round().microseconds),
                        activeColor: StudioColors.accent,
                        inactiveColor: ChromeColors.line,
                        onChanged: (value) =>
                            _movePoster(value.round().microseconds.onFrame),
                      ),
                    ),
                  ),
                  Text(
                    studioTime(at),
                    style: 12.0
                        .chrome(color: ChromeColors.muted)
                        .copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
          ],
          Text(
            deck.title,
            style: 17.0.chrome(weight: 650),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 5),
          Text(summary, style: 12.0.chrome(color: ChromeColors.muted)),
          const SizedBox(height: 6),
          Text(
            "${_format.label} · ${_format.summary} · $_fps fps",
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigure(_ConfigureView state) {
    final size = _studio.deck.canvasSize;
    final selectedRange = widget.take ? null : _studio.range;
    final (:skip, :stop) = widget.take
        ? (
            skip: 0,
            stop:
                (_takes!.resolved.length.inMicroseconds *
                        _fps /
                        Duration.microsecondsPerSecond)
                    .ceil(),
          )
        : _studio.timeline.filmFrames(
            _fps,
            range: _useSelectionRange ? selectedRange : null,
          );
    final frames = stop - skip;
    final length = (frames * (framesPerSecond ~/ _fps)).frames;
    final preview = _studio.monitorMix;
    final summary = [
      studioTime(length),
      if (frames == 1) "1 frame" else "$frames frames",
      "${size.width.round()}×${size.height.round()}",
    ].join(" · ");
    final validationError = _validationError;
    final exists = validationError == null && _targetExists;
    final canStart = !_studioBusy && validationError == null;

    final settings = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.take) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _OptionChip(
                key: const ValueKey("export_locked"),
                label: "Keep secrets hidden",
                selected: !_privateFilm,
                onTap: () => _redraw(() => _privateCopy = null),
              ),
              _OptionChip(
                key: const ValueKey("export_private"),
                label: "Include private content",
                selected: _privateFilm,
                onTap: () => _redraw(() => _privateCopy = _recording),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _StatusBanner(
            icon: _privateFilm
                ? Icons.warning_amber
                : Icons.movie_creation_outlined,
            color: _privateFilm ? StudioColors.problem : StudioColors.accent,
            text: _privateFilm
                ? "This file can reveal protected photos, answers and voices, even where this preview stays locked. Keep it private."
                : "Protected pictures and private audio stay hidden. Check visible names and voices before sharing.",
          ),
          const SizedBox(height: 12),
        ],
        if (state.notice case final notice?) ...[
          const SizedBox(height: 12),
          _StatusBanner(
            key: const ValueKey("export_notice"),
            icon: Icons.info_outline_rounded,
            color: StudioColors.accent,
            text: notice,
          ),
        ],
        if (_studio.recording) ...[
          const SizedBox(height: 12),
          _StatusBanner(
            key: const ValueKey("export_recording_warning"),
            icon: Icons.fiber_manual_record,
            color: ChromeColors.ink,
            text: "Recording is in progress. Stop recording before exporting.",
            action: _ExportButton(
              key: const ValueKey("export_stop_recording"),
              label: "Stop recording",
              onPressed: () => unawaited(_studio.stopRecording()),
            ),
          ),
        ] else if (_studio.importing) ...[
          const SizedBox(height: 12),
          const _StatusBanner(
            key: ValueKey("export_importing_warning"),
            icon: Icons.hourglass_top_rounded,
            color: StudioColors.problem,
            text: "Wait for audio import to finish before exporting.",
          ),
        ],
        Text("Save to", style: 13.0.chrome(weight: 600)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey("export_output_field"),
                controller: _outputController,
                style: 13.0.chrome(),
                cursorColor: StudioColors.accent,
                onSubmitted: (_) {
                  if (canStart) _onExportPressed();
                },
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFF101318),
                  hintText: "~/Downloads/${_studio.talkId}.mp4",
                  hintStyle: 13.0.chrome(color: ChromeColors.muted),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: StudioColors.accent),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _ExportButton(
              key: const ValueKey("export_browse"),
              label: "Browse...",
              onPressed: () => unawaited(_pickOutputPath()),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (validationError != null)
          Text(
            validationError,
            key: const ValueKey("export_validation_error"),
            style: 12.0.chrome(color: ChromeColors.ink),
          )
        else if (exists)
          Text(
            "A file already exists here. You will be asked before replacing it.",
            key: const ValueKey("export_exists_hint"),
            style: 12.0.chrome(color: StudioColors.problem),
          )
        else if (!_wide)
          Text(
            "${_format.label} · ${_format.summary} · $_fps fps",
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Text("Frame rate", style: 13.0.chrome(color: ChromeColors.muted)),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.end,
                runSpacing: 4,
                spacing: 5,
                children: [
                  for (final rate in studioExportPrimaryFrameRates)
                    _OptionChip(
                      key: ValueKey("export_fps_$rate"),
                      label: "$rate fps",
                      selected: _fps == rate,
                      onTap: () => _redraw(() => _fps = rate),
                    ),
                  PopupMenuButton<int>(
                    tooltip: "More frame rates",
                    color: const Color(0xFF1B1E26),
                    initialValue: _fps,
                    onSelected: (rate) => _redraw(() => _fps = rate),
                    itemBuilder: (_) => [
                      for (final rate in studioExportFrameRates)
                        if (!studioExportPrimaryFrameRates.contains(rate))
                          PopupMenuItem(
                            key: ValueKey("export_fps_$rate"),
                            value: rate,
                            child: Text("$rate fps", style: 13.0.chrome()),
                          ),
                    ],
                    child: Container(
                      height: 31,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: studioExportPrimaryFrameRates.contains(_fps)
                            ? const Color(0xFF13161C)
                            : const Color(0xFF393552),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            studioExportPrimaryFrameRates.contains(_fps)
                                ? "More"
                                : "$_fps fps",
                            style: 13.0.chrome(),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.expand_more_rounded,
                            color: ChromeColors.muted,
                            size: 15,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (selectedRange != null) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 6,
            children: [
              Text("Range", style: 13.0.chrome(color: ChromeColors.muted)),

              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _OptionChip(
                    key: const ValueKey("export_range_full"),
                    label: "Full talk",
                    selected: !_useSelectionRange,
                    onTap: () => _redraw(() => _useSelectionRange = false),
                  ),
                  _OptionChip(
                    key: const ValueKey("export_range_selection"),
                    label:
                        "Selection  ${studioTime(selectedRange.end - selectedRange.start)}",
                    selected: _useSelectionRange,
                    onTap: () => _redraw(() => _useSelectionRange = true),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_useSelectionRange)
            Text(
              "${studioTime(selectedRange.start)}  →  ${studioTime(selectedRange.end)}",
              textAlign: TextAlign.end,
              style: 12.0.chrome(color: StudioColors.accent),
            ),
          const SizedBox(height: 12),
        ],
        if (preview.length < StudioAudioLane.all.length) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 6,
            children: [
              Text("Audio", style: 12.0.chrome(color: ChromeColors.muted)),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _OptionChip(
                    key: const ValueKey("export_all_tracks"),
                    label: "All tracks",
                    selected: _audioLanes.length == StudioAudioLane.all.length,
                    onTap: () =>
                        _redraw(() => _audioLanes.addAll(StudioAudioLane.all)),
                  ),
                  _OptionChip(
                    key: const ValueKey("export_preview_tracks"),
                    label: preview.isEmpty
                        ? "Silent preview"
                        : "Preview · ${preview.map((lane) => lane.label).join(", ")}",
                    selected:
                        _audioLanes.length == preview.length &&
                        _audioLanes.containsAll(preview),
                    onTap: () => _redraw(
                      () => _audioLanes
                        ..clear()
                        ..addAll(preview),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_audioTail case final extra when extra > Duration.zero) ...[
          _StatusBanner(
            key: const ValueKey("export_tail"),
            icon: Icons.warning_amber_rounded,
            color: StudioColors.problem,
            text:
                "Audio continues for ${studioTime(extra)} past the video. "
                "Extend the final stage in Studio to include it.",
          ),
          const SizedBox(height: 12),
        ],
        _buildAdvancedDisclosure(),
      ],
    );
    final from = (skip * (framesPerSecond ~/ _fps)).frames;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(
          title: widget.take ? "Export film" : "Export video",
          subtitle: _wide ? null : "${_studio.deck.title} · $summary",
          showClose: false,
        ),
        const SizedBox(height: 20),
        Flexible(
          child: SingleChildScrollView(
            child: _wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _posterPanel(summary, from, from + length),
                      const SizedBox(width: 26),
                      Expanded(child: settings),
                    ],
                  )
                : settings,
          ),
        ),
        const Divider(height: 32, color: ChromeColors.line, thickness: 1),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (!widget.take)
              if (_studio.conflicts.filmNote case final note?) ...[
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _QuietLine(
                      key: const ValueKey("export_choices"),
                      text: note,
                      onTap: _openChoices,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
              ],
            _ExportButton(
              key: const ValueKey("export_cancel"),
              label: "Cancel",
              onPressed: _closeDialog,
            ),
            const SizedBox(width: 10),
            _ExportButton(
              key: const ValueKey("export_start"),
              label: _privateFilm
                  ? "Export private film"
                  : widget.take
                  ? "Export film"
                  : "Export video",
              icon: Icons.movie_creation_outlined,
              primary: true,
              onPressed: canStart ? _onExportPressed : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAdvancedDisclosure() {
    final summaryParts = [
      if (_audioLanes.isEmpty)
        "Muted"
      else if (_audioLanes.length < StudioAudioLane.all.length)
        [
          for (final lane in StudioAudioLane.values)
            if (_audioLanes.contains(lane)) lane.label,
        ].join(", "),
      if (_audioLanes.length == StudioAudioLane.all.length) "All tracks",
      "${_theme.label} theme",
      if (!_wide) _format.label,
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: const Border(top: BorderSide(color: ChromeColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey("export_advanced_toggle"),
            borderRadius: BorderRadius.circular(10),
            onTap: () => _redraw(() => _showAdvanced = !_showAdvanced),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Icon(
                    _showAdvanced
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: ChromeColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Text("Advanced options", style: 13.0.chrome(weight: 600)),
                  if (!_showAdvanced)
                    Expanded(
                      child: Text(
                        summaryParts.join(" · "),
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_showAdvanced)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        "Audio",
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                      const Spacer(),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final lane in StudioAudioLane.values)
                            _OptionChip(
                              key: ValueKey("export_audio_${lane.cliValue}"),
                              label: lane.label,
                              selected: _audioLanes.contains(lane),
                              onTap: () => _toggleAudioLane(lane),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        "Theme",
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                      const Spacer(),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final theme in StudioExportTheme.values)
                            _OptionChip(
                              key: ValueKey("export_theme_${theme.cliValue}"),
                              label: theme.label,
                              selected: _theme == theme,
                              onTap: () => _redraw(() => _theme = theme),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        "Format",
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                      const Spacer(),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final format in StudioExportFormat.values)
                            _OptionChip(
                              key: ValueKey("export_format_${format.name}"),
                              label: format.label,
                              selected: _format == format,
                              onTap: () => _setFormat(format),
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
