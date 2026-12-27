part of "studio_screen.dart";

class _Inspector extends StatelessWidget {
  const _Inspector({required this.studio, required this.onRecord});

  final StudioController studio;
  final Future<void> Function() onRecord;

  @override
  Widget build(BuildContext context) {
    final children = switch (studio.selected) {
      SelectedStage() => _stage(studio.selectedStage),
      SelectedBeat() => _beat(studio.selectedBeat),
      SelectedClip() => _clip(studio.selectedClip),
      SelectedClips() => [_ClipsPanel(studio: studio)],
      SelectedCodeSound() => _codeSound(studio.selectedCodeSound),
      SelectedNote() => switch (studio.selectedNote) {
        final placed? => [_NotePanel(studio: studio, placed: placed)],
        null => _atPlayhead(),
      },
      null => _atPlayhead(),
    };
    return Container(
      key: const ValueKey("studio_inspector"),
      decoration: const BoxDecoration(
        color: Color(0xFF191C23),
        border: Border(left: BorderSide(color: ChromeColors.line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  List<Widget> _atPlayhead() {
    final at = studio.playhead;
    final stage = studio.timeline.at(at)?.stage;
    Widget row(String kind, String label, Color color, VoidCallback select) {
      return InkWell(
        onTap: select,
        borderRadius: BorderRadius.circular(5),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                child: Text(kind, style: 12.0.chrome(color: color)),
              ),
              Expanded(
                child: Text(
                  label,
                  style: 13.0.chrome(weight: 600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: ChromeColors.muted,
              ),
            ],
          ),
        ),
      );
    }

    return [
      if (studio.range case final r?) ...[
        _Heading("Selection", studioTime(r.end - r.start)),
        Row(
          children: [
            for (final start in [true, false])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: start ? 6 : 0),
                  child: _TextEntry(
                    label: start ? "In" : "Out",
                    text: studioTime(start ? r.start : r.end),
                    onSubmit: (raw) {
                      final time = StudioValue.duration.parse(
                        studioTimeInput(raw),
                      );
                      if (time is! Duration ||
                          time > studio.timeline.length ||
                          (start ? r.end - time : time - r.start) < 1.frames) {
                        throw const FormatException("Outside range");
                      }
                      studio.selectRange(
                        start ? time : r.start,
                        start ? r.end : time,
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
        const Divider(height: 22, color: ChromeColors.line),
      ],
      Text("At playhead", style: 14.0.chrome(weight: 650)),
      const SizedBox(height: 4),
      Text(
        "Select a block on the timeline to change it.",
        style: 12.0.chrome(color: ChromeColors.muted),
      ),
      const SizedBox(height: 6),
      if (stage != null && stage.key.isNotEmpty) ...[
        row(
          "Stage",
          studioName(stage.key),
          const Color(0xFFC6BAFF),
          () => studio.select(SelectedStage(stage.key)),
        ),
        for (final beat in stage.beats)
          if (beat.start <= at && at < beat.end)
            row(
              "Beat",
              studioName(beat.key),
              const Color(0xFFC6BAFF),
              () => studio.select(SelectedBeat(beat.key)),
            ),
      ],
      for (final p in studio.timeline.clips)
        if (p.start <= at && at < p.end && !p.clip.muted && p.kind == null)
          switch (p.clip.track) {
            ClipTrack.voice || ClipTrack.narration => row(
              "Voice",
              p.sound.name,
              const Color(0xFF75DFCA),
              () => studio.selectPlacement(p),
            ),
            ClipTrack.music => row(
              "Music",
              p.sound.name,
              const Color(0xFF98B8FF),
              () => studio.selectPlacement(p),
            ),
            _ => row(
              "Sound",
              p.sound.name,
              const Color(0xFFF5BE83),
              () => studio.selectPlacement(p),
            ),
          },
      for (final sound in studio.codeSounds)
        if (sound.start <= at && at < sound.end)
          row(
            StudioAudioLane.of(sound.track).label,
            sound.name,
            sound.track.tint,
            () => studio.select(SelectedCodeSound(sound.lane, sound.index)),
          ),
      if (studio.audioEnd > studio.timeline.length) _Overhang(studio: studio),
      if (studio.notes.isNotEmpty) _NoteList(studio: studio),
    ];
  }

  List<Widget> _stage(TimelineStage? stage) {
    if (stage == null) return _atPlayhead();
    final voice = studio.voiceOf(stage.key);
    return [
      _Heading("Stage", studioName(stage.key), color: const Color(0xFFC6BAFF)),
      _TimingSpan(studio, stage.start, stage.end),
      _TimeField(
        key: const ValueKey("inspector_hold"),
        label: "Hold",
        value: StudioController.lengthOf(stage),
        from: stage.holdFrom,
        onSet: (hold) => studio.setHold(stage.key, hold),
        onReset: stage.holdFrom == StudioSource.studio
            ? () => studio.unset(StudioSetting.hold.on(stage.key))
            : null,
      ),
      if (stage.rests > Duration.zero)
        _Speed(
          key: ValueKey("speed:${stage.key}"),
          studio: studio,
          of: stage,
          speed: stage.speed,
          slowest: StudioValue.slowest,
          fastest: StudioValue.fastest,
          back: "Back to its own speed",
          edits: studio.stageSpeedEdit,
        ),
      if (studio.playhead > stage.start &&
          studio.playhead != stage.end &&
          !studio.recording)
        _ChromeButton(
          key: const ValueKey("stage_end_here"),
          label: "End at playhead",
          icon: Icons.vertical_align_center_rounded,
          onPressed: () =>
              studio.setHold(stage.key, studio.playhead - stage.start),
        ),
      const Divider(height: 24, color: ChromeColors.line),
      if (voice != null) ...[
        _Fact("Voice", voice.talkSound?.name ?? voice.id),
        const SizedBox(height: 8),
      ],
      _ChromeButton(
        key: const ValueKey("inspector_record"),
        label: studio.recording
            ? "Stop recording"
            : studio.savingVoice
            ? "Saving voice"
            : "Record voice",
        icon: studio.recording ? Icons.stop_rounded : Icons.mic_rounded,
        on: studio.recording,
        onPressed: studio.savingVoice ? null : () => unawaited(onRecord()),
      ),
    ];
  }

  List<Widget> _codeSound(CodeSound? sound) {
    if (sound == null) return _atPlayhead();
    return [
      _Heading(
        "${StudioAudioLane.of(sound.track).label} from the code",
        sound.name,
        color: sound.track.tint,
      ),
      _TimingSpan(studio, sound.start, sound.end),
      if (!sound.bed.secret)
        for (final (:track, :name, :found) in sound.tracks)
          _Fact(
            audioTitle(name),
            [
              if (!found)
                "not found"
              else
                StudioValue.decibels.show(track.gain),
              if (track.level != null) "follows the talk",
            ].join(", "),
          ),
      const Divider(height: 24, color: ChromeColors.line),
      Text(
        "The code of this talk plays it. Change it there.",
        style: 13.0.chrome(color: ChromeColors.muted),
      ),
      if (studio.session.code case final code?)
        _CodeButton(
          key: ValueKey("code:${sound.tracks.first.track.name}"),
          studio: studio,
          code: code,
          sound: sound,
        ),
    ];
  }

  List<Widget> _beat(TimelineBeat? beat) {
    if (beat == null) return _atPlayhead();
    final key = ScriptKey.withoutRounds(beat.key);
    VoidCallback? reset(StudioSetting setting) =>
        studio.layer.settings.cells.containsKey(setting.on(key))
        ? () => studio.unset(setting.on(key))
        : null;
    return [
      _Heading("Beat", studioName(beat.key), color: const Color(0xFFC6BAFF)),
      _TimingSpan(studio, beat.start, beat.end),
      _TimeField(
        key: const ValueKey("inspector_wait"),
        label: "Wait before",
        value: beat.wait,
        from: beat.waitFrom,
        onSet: (wait) => studio.setWait(beat.key, wait),
        onReset: reset(StudioSetting.wait),
      ),
      _TimeField(
        key: const ValueKey("inspector_length"),
        label: "Length",
        value: beat.length,
        from: beat.lengthFrom,
        onSet: (length) => studio.setLength(beat.key, length),
        onReset: reset(StudioSetting.length),
      ),
    ];
  }

  List<Widget> _clip(StudioClip? clip) {
    if (clip == null) return _atPlayhead();
    final placed = studio.placement;
    final name = placed?.sound.name ?? clip.talkSound?.name ?? "Automatic";
    return [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(clip.track.icon, size: 15, color: clip.track.tint),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        switch (placed?.kind) {
                          final kind? => "Sound of ${kind.name}",
                          null when clip.track == ClipTrack.voice => "Voice",
                          null => clip.track.label,
                        },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: 12.0.chrome(color: clip.track.tint, weight: 600),
                      ),
                    ),
                    if (clip.muted || placed != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        clip.muted ? "Muted" : placed!.played.browserLabel,
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Tooltip(
                  message: name,
                  child: Text(
                    audioTitle(name),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: 17.0.chrome(weight: 600, height: 1.2),
                  ),
                ),
              ],
            ),
          ),
          if (placed != null && placed.kind == null && studio.waveform == null)
            Builder(
              builder: (context) => IconButton(
                tooltip: "Clip actions",
                icon: const Icon(
                  Icons.more_horiz_rounded,
                  size: 18,
                  color: ChromeColors.text,
                ),
                onPressed: () {
                  final box = context.findRenderObject()! as RenderBox;
                  final at = box.localToGlobal(Offset(0, box.size.height));
                  unawaited(showClipMenu(context, studio, placed, at));
                },
              ),
            ),
          if (placed != null)
            IconButton(
              tooltip: studio.listeningTo(clip) ? "Stop preview" : "Listen",
              icon: Icon(
                studio.listeningTo(clip)
                    ? Icons.stop_rounded
                    : Icons.headphones_rounded,
                size: 18,
                color: ChromeColors.text,
              ),
              onPressed: studio.recording ? null : studio.listen,
            ),
        ],
      ),
      if (placed != null && studio.waveform == null) ...[
        const SizedBox(height: 6),
        _ClipPreview(studio: studio, placed: placed),
        if (placed.kind != null) ...[
          const SizedBox(height: 8),
          Builder(
            builder: (context) => _ChromeButton(
              key: const ValueKey("inspector_choose"),
              label: "Change sound",
              icon: Icons.swap_horiz_rounded,
              onPressed: () =>
                  unawaited(showSoundChooser(context, studio, placed.key)),
            ),
          ),
        ],
        const SizedBox(height: 14),
      ],
      if (studio.waveform == null) ...[
        if (placed != null && !clip.track.onePerKey)
          _Placement(studio: studio, placed: placed)
        else
          _Fact(
            placed?.kind == null ? "Stage" : "Plays at",
            studioName(clip.key),
          ),
        Row(
          children: [
            Expanded(
              child: _ClipField(
                key: const ValueKey("inspector_offset"),
                label: clip.key == StudioClip.fixed ? "Start" : "Offset",
                clip: clip,
                field: ClipField.offset,
                onSet: studio.setClip,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: clip.key == StudioClip.fixed
                  ? "Move start to playhead"
                  : "Reset offset",
              onPressed: () => studio.setClip(
                clip.copyWith(
                  offset: clip.key == StudioClip.fixed
                      ? studio.playhead.inMilliseconds.ms
                      : Duration.zero,
                ),
              ),
              icon: Icon(
                clip.key == StudioClip.fixed
                    ? Icons.vertical_align_center_rounded
                    : Icons.restart_alt_rounded,
                size: 17,
                color: const Color(0xFFC4B8FF),
              ),
            ),
          ],
        ),
      ],
      _Gain(
        key: ValueKey(clip.id),
        value: clip.gain,
        level: clip.track.levelled ? placed?.level : null,
        onSet: (gain) => studio.setClip(clip.copyWith(gain: gain)),
      ),
      if (placed != null && clip.track.levelled)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final edge in [ClipField.fadeIn, ClipField.fadeOut])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: _FadeField(studio: studio, placed: placed, edge: edge),
                ),
              ),
          ],
        ),
      if (placed != null && clip.track.levelled && studio.waveform == null) ...[
        if (clip.track == ClipTrack.music)
          _Music(studio: studio, placed: placed),
        if (!placed.loops) _Length(studio: studio, placed: placed),
      ],
      if (placed != null && clip.track.levelled) _soundSpeed(studio, placed),
      const SizedBox(height: 4),
      if (studio.waveform != null)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final edge in [ClipField.cutIn, ClipField.cutOut])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: _ClipField(
                    key: ValueKey(
                      edge == ClipField.cutIn
                          ? "inspector_in"
                          : "inspector_out",
                    ),
                    label: edge == ClipField.cutIn ? "In" : "Out",
                    clip: clip,
                    field: edge,
                    hint: placed == null
                        ? null
                        : edge == ClipField.cutIn
                        ? placed.part.start
                        : placed.part.end,
                    onSet: (updated) {
                      final to = updated.values[edge] as Duration?;
                      if (placed?.kind != null && to != null) {
                        studio.setPart(placed!, edge, to);
                      } else if (edge == ClipField.cutIn && placed != null) {
                        studio.setClip(studio.trimmedStart(placed, updated));
                      } else {
                        studio.setClip(updated);
                      }
                    },
                  ),
                ),
              ),
          ],
        ),
      if (placed != null && placed.kind == null) ...[
        const SizedBox(height: 4),
        _ClipActions(studio: studio, clip: clip, compact: false),
      ],
      if (placed != null && placed.end > studio.timeline.length && !clip.muted)
        _Overhang(studio: studio),
    ];
  }
}

class _ClipPreview extends StatelessWidget {
  const _ClipPreview({required this.studio, required this.placed});
  final StudioController studio;
  final PlacedClip placed;

  @override
  Widget build(BuildContext context) {
    final color = placed.clip.track.tint;
    final length = max(1, placed.sound.length.inMicroseconds);
    final cursor =
        (studio.playhead - placed.start).inMicroseconds /
        max(1, placed.played.inMicroseconds);
    return Material(
      color: const Color(0xFF101318),
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: studio.openWaveform,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 5, 7, 0),
          child: Column(
            children: [
              SizedBox(
                height: MediaQuery.sizeOf(context).height < 680 ? 22 : 36,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FutureBuilder(
                      key: ValueKey(placed.sound.hash),
                      future: studio.waveformPeaks(placed),
                      builder: (context, snapshot) => CustomPaint(
                        painter: StudioWavePainter(
                          color: color,
                          peaks: snapshot.data ?? const [],
                          from: placed.part.start.inMicroseconds / length,
                          to: placed.part.end.inMicroseconds / length,
                        ),
                      ),
                    ),
                    if (cursor >= 0 && cursor <= 1)
                      Align(
                        alignment: Alignment(cursor * 2 - 1, 0),
                        child: const ColoredBox(
                          color: ChromeColors.text,
                          child: SizedBox(width: 1, height: 34),
                        ),
                      ),
                  ],
                ),
              ),
              _TimingSpan(studio, placed.start, placed.end, editColor: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClipActions extends StatelessWidget {
  const _ClipActions({
    required this.studio,
    required this.clip,
    this.compact = true,
  });
  final bool compact;
  final StudioController studio;
  final StudioClip clip;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (!compact || studio.waveform != null) ...[
        Expanded(
          child: _ChromeButton(
            label: "Split",
            icon: Icons.content_cut_rounded,
            onPressed: studio.canSplit ? studio.split : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ChromeButton(
            dense: true,
            label: clip.muted ? "Unmute clip" : "Mute clip",
            icon: clip.muted
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            onPressed: studio.recording
                ? null
                : () => studio.setClip(clip.copyWith(muted: !clip.muted)),
          ),
        ),
      ] else ...[
        Flexible(
          child: _ChromeButton(
            label: "Edit waveform",
            icon: Icons.graphic_eq_rounded,
            onPressed: studio.openWaveform,
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: studio.canSplit
              ? "Split at playhead"
              : "Move the playhead inside this clip to split",
          icon: const Icon(Icons.content_cut_rounded, size: 17),
          color: ChromeColors.text,
          disabledColor: ChromeColors.muted,
          onPressed: studio.canSplit ? studio.split : null,
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: clip.muted ? "Unmute clip" : "Mute clip",
          icon: Icon(
            clip.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            size: 18,
          ),
          color: clip.muted ? const Color(0xFFFFBF78) : ChromeColors.text,
          onPressed: studio.recording
              ? null
              : () => studio.setClip(clip.copyWith(muted: !clip.muted)),
        ),
      ],
    ],
  );
}

class _ClipStrip extends StatelessWidget {
  const _ClipStrip({required this.studio, required this.placed});
  final StudioController studio;
  final PlacedClip placed;
  @override
  Widget build(BuildContext context) {
    final clip = placed.clip;
    return SizedBox(
      height: 42,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: Text(
                  placed.sound.name,
                  overflow: TextOverflow.ellipsis,
                  style: 13.0.chrome(color: clip.track.tint, weight: 650),
                ),
              ),
              const SizedBox(width: 14),
              if (!clip.track.onePerKey && studio.waveform == null)
                SizedBox(
                  width: 220,
                  child: _Placement(studio: studio, placed: placed),
                ),
              if (studio.waveform == null &&
                  MediaQuery.sizeOf(context).width >= 1000)
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: SizedBox(
                    width: 168,
                    child: _ClipField(
                      key: const ValueKey("inspector_offset"),
                      label: clip.key == StudioClip.fixed ? "Start" : "Offset",
                      clip: clip,
                      field: ClipField.offset,
                      onSet: studio.setClip,
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              SizedBox(
                width: 260,
                child: _Gain(
                  key: ValueKey(clip.id),
                  value: clip.gain,
                  level: clip.track.levelled ? placed.level : null,
                  told: false,
                  onSet: (gain) => studio.setClip(clip.copyWith(gain: gain)),
                ),
              ),
              if (clip.track.levelled) ...[
                const SizedBox(width: 12),
                SizedBox(width: 260, child: _soundSpeed(studio, placed)),
              ],
              if (placed.kind == null)
                SizedBox(
                  width: 230,
                  child: _ClipActions(studio: studio, clip: clip),
                )
              else if (studio.waveform == null) ...[
                SizedBox(
                  width: 150,
                  child: _ChromeButton(
                    label: "Edit waveform",
                    icon: Icons.graphic_eq_rounded,
                    onPressed: studio.openWaveform,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 150,
                  child: _ChromeButton(
                    label: "Change sound",
                    icon: Icons.swap_horiz_rounded,
                    onPressed: () => unawaited(
                      showSoundChooser(context, studio, placed.key),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Overhang extends StatelessWidget {
  const _Overhang({required this.studio});
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final extra = studio.audioEnd - studio.timeline.length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Audio ends ${extra.browserLabel} after the video.",
            style: 12.0.chrome(color: const Color(0xFFFFBF78)),
          ),
          TextButton(
            onPressed: studio.extendToAudio,
            child: const Text("Extend final stage"),
          ),
        ],
      ),
    );
  }
}

class _Placement extends StatelessWidget {
  const _Placement({required this.studio, required this.placed});
  final StudioController studio;
  final PlacedClip placed;
  @override
  Widget build(BuildContext context) {
    final clip = placed.clip;
    final targets = studio.targets(clip);
    final current = targets
        .where(
          (t) =>
              t.key == clip.key &&
              (t.occurrence == null || t.occurrence == placed.key),
        )
        .firstOrNull;
    final button = Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: const Color(0xFF2C303A),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              current?.label ?? studioName(clip.key),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: 13.0.chrome(),
            ),
          ),
          const Icon(Icons.expand_more, size: 16, color: ChromeColors.muted),
        ],
      ),
    );
    const key = ValueKey("placement");
    return Row(
      children: [
        SizedBox(
          width: 66,
          child: Text(
            "Placement",
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ),
        Expanded(
          child: targets.length <= 12
              ? PopupMenuButton<StudioTarget>(
                  key: key,
                  tooltip: "Change placement",
                  color: const Color(0xFF1B1E24),
                  onSelected: studio.attach,
                  itemBuilder: (_) => [
                    for (final target in targets)
                      PopupMenuItem(
                        value: target,
                        child: Text(target.label, style: 13.0.chrome()),
                      ),
                  ],
                  child: button,
                )
              : Tooltip(
                  message: "Change placement",
                  child: InkWell(
                    key: key,
                    onTap: () async {
                      final target = await showDialog<StudioTarget>(
                        context: context,
                        builder: (_) => _TargetPicker(
                          targets: targets,
                          current: current,
                          at: placed.start,
                          note:
                              "Changing placement keeps this clip at "
                              "${studioTime(placed.start)}.",
                        ),
                      );
                      if (context.mounted &&
                          target != null &&
                          studio.placement?.clip.id == clip.id) {
                        studio.attach(target);
                      }
                    },
                    child: button,
                  ),
                ),
        ),
      ],
    );
  }
}

class _TargetPicker extends StatefulWidget {
  const _TargetPicker({
    required this.targets,
    required this.current,
    required this.at,
    required this.note,
  });

  /// What choosing one does, below the list.
  final String note;
  final List<StudioTarget> targets;
  final StudioTarget? current;
  final Duration at;

  @override
  State<_TargetPicker> createState() => _TargetPickerState();
}

class _TargetPickerState extends State<_TargetPicker> {
  String _query = "";
  late final _ordered = [
    widget.targets.first,
    ...([...widget.targets.skip(1)]..sort(
      (a, b) => (a.at - widget.at).abs().compareTo((b.at - widget.at).abs()),
    )),
  ];

  @override
  Widget build(BuildContext context) {
    final results = [
      for (final target in _ordered)
        if (_query.isEmpty ||
            "${target.label} ${target.key} ${studioTime(target.at)}"
                .toLowerCase()
                .contains(_query))
          target,
    ];
    void choose(StudioTarget target) => Navigator.of(context).pop(target);
    return Dialog(
      backgroundColor: const Color(0xFF1B1E24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SizedBox(
        width: 400,
        height: 410,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: TextField(
                autofocus: true,
                style: 14.0.chrome(),
                decoration: InputDecoration(
                  hintText: "Search stages, beats, marks or audio",
                  hintStyle: 13.0.chrome(color: ChromeColors.muted),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 18,
                    color: ChromeColors.muted,
                  ),
                  filled: true,
                  fillColor: const Color(0xFF292D36),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: BorderSide.none,
                  ),
                  isDense: true,
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                onSubmitted: (_) {
                  if (results.isNotEmpty) choose(results.first);
                },
              ),
            ),
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Text(
                        "No matching cues or clips",
                        style: 13.0.chrome(color: ChromeColors.muted),
                      ),
                    )
                  : ListView.builder(
                      key: ValueKey(_query),
                      itemCount: results.length,
                      itemExtent: 40,
                      itemBuilder: (context, index) {
                        final t = results[index];
                        final fixed = t.key == StudioClip.fixed;
                        return InkWell(
                          onTap: () => choose(t),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: Row(
                              children: [
                                Icon(
                                  t == widget.current
                                      ? Icons.check
                                      : fixed
                                      ? Icons.schedule
                                      : t.audio != null
                                      ? Icons.graphic_eq
                                      : t.stage
                                      ? Icons.layers_outlined
                                      : Icons.flag_outlined,
                                  size: 16,
                                  color: t == widget.current
                                      ? const Color(0xFFC6BAFF)
                                      : ChromeColors.muted,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    t.label,
                                    style: 13.0.chrome(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!fixed && t.audio == null)
                                  Text(
                                    studioTime(t.at),
                                    style: 12.0.chrome(
                                      color: ChromeColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const Divider(height: 1, color: ChromeColors.line),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                widget.note,
                style: 12.0.chrome(color: ChromeColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How loud a clip plays, as it is heard: the level Presentor gives it with
/// the presenter's change on top. What it sets is that change, so the clip
/// keeps following the voice.
class _Gain extends StatefulWidget {
  const _Gain({
    required this.value,
    required this.level,
    required this.onSet,
    this.told = true,
    super.key,
  });

  /// The change on top of [level], in decibels.
  final double value;

  /// What Presentor plays it at by itself, or null for a voice, which plays
  /// as recorded.
  final double? level;
  final ValueChanged<double> onSet;

  /// Whether a line below the slider tells how it compares to [level].
  final bool told;

  @override
  State<_Gain> createState() => _GainState();
}

class _GainState extends State<_Gain> {
  static const _least = -40.0;
  static const _most = 6.0;

  double? _drag;

  double get _level => widget.level ?? 0;

  String _decibels(double value) {
    final shown = value.toStringAsFixed(1);
    return "${shown == "-0.0" ? "0.0" : shown.replaceFirst("-", "−")} dB";
  }

  String _compared(double change) {
    final to = widget.level == null ? "recorded" : "automatic";
    if (change.abs() < .05) {
      return widget.level == null
          ? "As recorded"
          : "Automatic, set against your voice";
    }
    final by = _decibels(change.abs());
    return "$by ${change > 0 ? "louder" : "softer"} than $to";
  }

  String get _back =>
      widget.level == null ? "Back to as recorded" : "Back to automatic";

  double _changeTo(double volume) {
    final change = volume - _level;
    return change.abs() < .6 ? 0 : (change * 10).roundToDouble() / 10;
  }

  @override
  Widget build(BuildContext context) {
    final change = _drag ?? widget.value;
    final volume = _level + change;
    final row = _Dial(
      sliderKey: const ValueKey("inspector_gain"),
      label: "Volume",
      value: volume,
      least: _least,
      most: _most,
      mark: _level,
      show: _decibels,
      typed: volume.toStringAsFixed(1),
      unit: " dB",
      range: "−96 to +12 dB",
      accepts: (value) => value >= -96 && value <= 12,
      tooltip: "${_compared(change)}. Click to type a volume",
      back: _back,
      onDrag: (value) => setState(() => _drag = _changeTo(value)),
      onDragEnd: (value) {
        setState(() => _drag = null);
        widget.onSet(_changeTo(value));
      },
      onType: (value) {
        final change = value - _level;
        widget.onSet(change.abs() < .05 ? 0 : (change * 100).round() / 100);
      },
      onReset: change == 0 ? null : () => widget.onSet(0),
    );
    if (!widget.told) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.only(left: 66, bottom: 4),
          child: Text(
            _compared(change),
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ),
      ],
    );
  }
}

/// How fast something plays, as a share of how it was made. What it sets
/// shows on the timeline while the slider is dragged.
class _Speed<T> extends StatefulWidget {
  const _Speed({
    required this.studio,
    required this.of,
    required this.speed,
    required this.slowest,
    required this.fastest,
    required this.back,
    required this.edits,
    super.key,
  });

  final StudioController studio;

  /// What plays, as it stands now.
  final T of;
  final double speed;
  final double slowest;
  final double fastest;
  final String back;

  /// The edits that play what a drag started from at another speed.
  final List<RowEdit> Function(T from, double speed) edits;

  @override
  State<_Speed<T>> createState() => _SpeedState<T>();
}

/// The speed of the sound of [placed], at its own pitch.
_Speed<PlacedClip> _soundSpeed(StudioController studio, PlacedClip placed) =>
    _Speed(
      key: ValueKey("speed:${placed.clip.id}"),
      studio: studio,
      of: placed,
      speed: placed.stretch,
      slowest: PlacedClip.stretches.slowest,
      fastest: PlacedClip.stretches.fastest,
      back: "Back to as recorded",
      edits: (from, speed) => [?studio.speedEdit(from, speed)],
    );

class _SpeedState<T> extends State<_Speed<T>> {
  T? _from;

  static double _speedAt(double doublings) =>
      doublings.abs() < .07 ? 1 : (pow(2, doublings) * 100).round() / 100;

  void _set(double speed) {
    widget.studio
      ..previewAll(widget.edits(widget.of, speed))
      ..commitPreview();
  }

  @override
  Widget build(BuildContext context) {
    final _Speed(:studio, :speed, :slowest, :fastest) = widget;
    return _Dial(
      sliderKey: const ValueKey("inspector_speed"),
      label: "Speed",
      value: log(speed) / ln2,
      least: log(slowest) / ln2,
      most: log(fastest) / ln2,
      mark: 0,
      show: (doublings) => speedText(pow(2, doublings).toDouble()),
      typed: speed.toStringAsFixed(2),
      unit: "×",
      range: "$slowest to ${fastest.round()}×",
      accepts: (value) => value >= slowest && value <= fastest,
      tooltip: "Click to type a speed",
      back: widget.back,
      onDrag: (value) =>
          studio.previewAll(widget.edits(_from ??= widget.of, _speedAt(value))),
      onDragEnd: (_) {
        _from = null;
        studio.commitPreview();
      },
      onType: _set,
      onReset: speed == 1 ? null : () => _set(1),
    );
  }
}

/// A value on a slider, with a box that shows it and takes a typed one, and
/// a button back to the value it has by itself, which [mark] shows.
class _Dial extends StatefulWidget {
  const _Dial({
    required this.sliderKey,
    required this.label,
    required this.value,
    required this.least,
    required this.most,
    required this.mark,
    required this.show,
    required this.typed,
    required this.unit,
    required this.range,
    required this.accepts,
    required this.tooltip,
    required this.back,
    required this.onDrag,
    required this.onDragEnd,
    required this.onType,
    required this.onReset,
  });

  final Key sliderKey;
  final String label;
  final double value;
  final double least;
  final double most;
  final double mark;
  final String Function(double value) show;

  /// What the box holds when typing starts, without its [unit].
  final String typed;
  final String unit;

  /// What the box says it takes, where it does not [accepts] a value.
  final String range;
  final bool Function(double value) accepts;
  final String tooltip;
  final String back;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final ValueChanged<double> onType;
  final VoidCallback? onReset;

  @override
  State<_Dial> createState() => _DialState();
}

class _DialState extends State<_Dial> {
  bool _typing = false;
  String? _problem;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _finish() {
    setState(() {
      _typing = false;
      _problem = null;
    });
    Focus.maybeOf(context, createDependency: false)?.requestFocus();
  }

  void _submit(String text) {
    final bare = text.trim().replaceFirst("−", "-").replaceFirst(",", ".");
    final value = double.tryParse(bare);
    if (value == null || !value.isFinite || !widget.accepts(value)) {
      setState(() => _problem = widget.range);
      _focus.requestFocus();
      return;
    }
    widget.onType(value);
    _finish();
  }

  @override
  Widget build(BuildContext context) {
    final _Dial(:least, :most) = widget;
    return Row(
      children: [
        SizedBox(
          width: 59,
          child: Text(
            widget.label,
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              trackShape: _MarkedTrack(
                ((widget.mark - least) / (most - least)).clamp(0.0, 1.0),
              ),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              key: widget.sliderKey,
              padding: const EdgeInsets.only(left: 7, right: 12),
              value: widget.value.clamp(least, most),
              min: least,
              max: most,
              semanticFormatterCallback: widget.show,
              activeColor: const Color(0xFFC4B8FF),
              inactiveColor: ChromeColors.line,
              onChanged: widget.onDrag,
              onChangeEnd: widget.onDragEnd,
            ),
          ),
        ),
        if (_typing)
          SizedBox(
            width: 80,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _finish,
              },
              child: TextFormField(
                autofocus: true,
                focusNode: _focus,
                initialValue: widget.typed,
                style: 13.0.chrome(),
                decoration: InputDecoration(
                  isDense: true,
                  errorText: _problem,
                  errorStyle: 11.0.chrome(color: const Color(0xFFFFBF78)),
                  suffixText: widget.unit,
                  suffixStyle: 12.0.chrome(color: ChromeColors.muted),
                ),
                onTapOutside: (_) => _finish(),
                onFieldSubmitted: _submit,
              ),
            ),
          )
        else
          Tooltip(
            message: widget.tooltip,
            child: InkWell(
              onTap: () => setState(() => _typing = true),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                alignment: Alignment.center,
                width: 70,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFF2C303A),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  widget.show(widget.value),
                  style: 13.0.chrome().copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: widget.back,
          icon: const Icon(Icons.restart_alt_rounded, size: 17),
          color: const Color(0xFFC4B8FF),
          disabledColor: ChromeColors.line,
          onPressed: widget.onReset,
        ),
      ],
    );
  }
}

/// A slider's track with a tick at [mark] of its width: the value a clip has
/// by itself.
class _MarkedTrack extends RoundedRectSliderTrackShape {
  const _MarkedTrack(this.mark);

  final double mark;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    context.canvas.drawRect(
      Rect.fromCenter(
        center: Offset(track.left + track.width * mark, track.center.dy),
        width: 2,
        height: 13,
      ),
      Paint()..color = ChromeColors.text,
    );
  }
}

/// How long a clip plays: all of its sound, cut off where the movement it
/// plays with ends, or slower or faster to end with it, and the time itself.
class _Length extends StatelessWidget {
  const _Length({required this.studio, required this.placed});

  final StudioController studio;
  final PlacedClip placed;

  static String _told(ClipFit fit, {required bool beat}) => switch (fit) {
    ClipFit.whole => "Plays all of the sound",
    ClipFit.cut => "Stops when the movement ends",
    ClipFit.stretch when beat => "Slower or faster, to end with the movement",
    ClipFit.stretch => "Drag a side to play it slower or faster",
  };

  @override
  Widget build(BuildContext context) {
    final beat = placed.beatEnd != null;
    final trimmed = placed.fit == ClipFit.whole && placed.clip.cutOut != null;
    final fits = [ClipFit.whole, if (beat) ClipFit.cut, ClipFit.stretch];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Length", style: 12.0.chrome(color: ChromeColors.muted)),
          const SizedBox(height: 5),
          _Segments(
            children: [
              for (final fit in fits)
                _Segment(
                  key: ValueKey("inspector_fit_${fit.name}"),
                  label: switch (fit) {
                    ClipFit.whole => "Whole",
                    ClipFit.cut => "Cut",
                    ClipFit.stretch => "Stretch",
                  },
                  message: _told(fit, beat: beat),
                  on: placed.fit == fit && !trimmed,
                  onTap: () => studio.setFit(placed, fit),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _TextEntry(
            key: const ValueKey("inspector_plays"),
            label: "Plays",
            text:
                "${(placed.played.inMilliseconds / 1000).toStringAsFixed(2)} s",
            onSubmit: (text) => studio.setPlayed(placed, _seconds(text)),
          ),
        ],
      ),
    );
  }
}

/// A time typed as seconds, or with its unit.
Duration _seconds(String text) {
  final bare = double.tryParse(text) == null ? text : "${text}s";
  return StudioValue.duration.parse(bare.replaceAll(" ", "")) as Duration;
}

class _Segments extends StatelessWidget {
  const _Segments({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF101318),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [for (final child in children) Expanded(child: child)],
      ),
    ),
  );
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.message,
    required this.on,
    required this.onTap,
    super.key,
  });

  final String label;
  final String message;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: on,
    child: Tooltip(
      message: message,
      child: Material(
        color: on ? const Color(0xFF423F5C) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: SizedBox(
            height: 28,
            child: Center(
              child: Text(
                label,
                style: 13.0.chrome(
                  weight: on ? 650 : 500,
                  color: on ? const Color(0xFFDCD5FF) : ChromeColors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// How a piece of music goes on: whether it starts over, where it stops and
/// how long it takes to make room for the next piece.
class _Music extends StatelessWidget {
  const _Music({required this.studio, required this.placed});

  final StudioController studio;
  final PlacedClip placed;

  static const _free = StudioTarget(
    StudioClip.fixed,
    Duration.zero,
    "The next piece",
  );

  List<StudioTarget> get _targets => [
    _free,
    for (final target in studio.targets(placed.clip))
      if (target.key != StudioClip.fixed &&
          target.audio == null &&
          target.at > placed.start)
        target,
  ];

  Future<void> _choose(BuildContext context, List<StudioTarget> targets) async {
    final clip = placed.clip;
    final target = await showDialog<StudioTarget>(
      context: context,
      builder: (_) => _TargetPicker(
        targets: targets,
        current: _currentOf(targets),
        at: studio.playhead,
        note: "The music fades out where this starts.",
      ),
    );
    final now = studio.placement?.clip;
    if (target == null || now == null || now.id != clip.id) return;
    studio.setClip(
      now.copyWith(until: () => target == _free ? null : target.key),
    );
  }

  StudioTarget _currentOf(List<StudioTarget> targets) =>
      targets.where((t) => t.key == placed.clip.until).firstOrNull ?? _free;

  @override
  Widget build(BuildContext context) {
    final clip = placed.clip;
    final targets = _targets;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioSwitch(
            key: const ValueKey("inspector_loop"),
            label: "Loop",
            on: clip.loop,
            onChanged: (on) => studio.setClip(clip.copyWith(loop: on)),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              SizedBox(
                width: 66,
                child: Text(
                  "Until",
                  style: 12.0.chrome(color: ChromeColors.muted),
                ),
              ),
              Expanded(
                child: Material(
                  color: const Color(0xFF2C303A),
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    key: const ValueKey("inspector_until"),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => unawaited(_choose(context, targets)),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _currentOf(targets).label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: 13.0.chrome(),
                            ),
                          ),
                          const Icon(
                            Icons.expand_more,
                            size: 16,
                            color: ChromeColors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          _TextEntry(
            key: const ValueKey("inspector_handover"),
            label: "Fade over",
            text:
                "${(clip.handover.inMilliseconds / 1000).toStringAsFixed(1)} s",
            onSubmit: (text) =>
                studio.setClip(clip.copyWith(handover: _seconds(text))),
          ),
        ],
      ),
    );
  }
}

/// The seconds a clip fades at one of its sides.
class _FadeField extends StatelessWidget {
  const _FadeField({
    required this.studio,
    required this.placed,
    required this.edge,
  });

  final StudioController studio;
  final PlacedClip placed;
  final ClipField edge;

  @override
  Widget build(BuildContext context) {
    final rises = edge == ClipField.fadeIn;
    final fade = rises ? placed.fadeIn : placed.fadeOut;
    return _TextEntry(
      key: ValueKey(rises ? "inspector_fade_in" : "inspector_fade_out"),
      label: rises ? "Fade in" : "Fade out",
      text: "${(fade.inMilliseconds / 1000).toStringAsFixed(1)} s",
      onSubmit: (text) {
        studio
          ..preview(studio.fadeEdit(placed, edge, _seconds(text)))
          ..commitPreview();
      },
    );
  }
}

/// Opens the line of the talk's code that plays a sound, once it is found.
class _CodeButton extends StatefulWidget {
  const _CodeButton({
    required this.studio,
    required this.code,
    required this.sound,
    super.key,
  });

  final StudioController studio;
  final TalkCode code;
  final CodeSound sound;

  @override
  State<_CodeButton> createState() => _CodeButtonState();
}

class _CodeButtonState extends State<_CodeButton> {
  CodeLine? _line;

  @override
  void initState() {
    super.initState();
    unawaited(_find());
  }

  Future<void> _find() async {
    final line = await widget.code.lineNaming(
      widget.sound.tracks.first.track.name,
    );
    if (mounted) setState(() => _line = line);
  }

  @override
  Widget build(BuildContext context) => switch (_line) {
    null => const SizedBox.shrink(),
    final line => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _ChromeButton(
        key: const ValueKey("inspector_code"),
        label: "Open ${line.file.split("/").last}, line ${line.line}",
        icon: Icons.code_rounded,
        onPressed: () => unawaited(widget.studio.openCode(line)),
      ),
    ),
  };
}

class _Heading extends StatelessWidget {
  const _Heading(this.kind, this.name, {this.color = const Color(0xFFFFBF78)});
  final Color color;

  final String kind;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kind,
            style: 12.0.chrome(color: color),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 19.0.chrome(weight: 650),
          ),
        ],
      ),
    );
  }
}

class _TimingSpan extends StatelessWidget {
  const _TimingSpan(this.studio, this.start, this.end, {this.editColor});
  final Color? editColor;

  final StudioController studio;
  final Duration start;
  final Duration end;

  @override
  Widget build(BuildContext context) {
    Widget jump(String label, Duration time) => Tooltip(
      message: "Go to $label",
      child: InkWell(
        onTap: () => studio.seek(time, sound: false),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            studioTime(time),
            style: (editColor == null ? 13.0 : 11.0)
                .chrome(color: ChromeColors.muted)
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ),
    );
    return Row(
      children: [
        jump("start", start),
        if (editColor != null)
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                "Edit waveform",
                style: 12.0.chrome(color: editColor!, weight: 600),
              ),
            ),
          )
        else
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Divider(color: ChromeColors.line),
            ),
          ),
        jump("end", end),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: 13.0.chrome(color: ChromeColors.muted)),
          ),
          Expanded(child: Text(value, style: 13.0.chrome())),
        ],
      ),
    );
  }
}

/// A field that edits a time and says where its value comes from.
class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.from,
    required this.onSet,
    this.onReset,
    super.key,
  });

  final String label;
  final Duration value;
  final StudioSource? from;
  final ValueChanged<Duration> onSet;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    return _TextEntry(
      label: label,
      text: studioTime(value),
      note: from?.name,
      onSubmit: (text) {
        final time = StudioValue.duration.parse(studioTimeInput(text));
        if (time is Duration) onSet(time);
      },
      onReset: onReset,
    );
  }
}

class _ClipField extends StatelessWidget {
  const _ClipField({
    required this.label,
    required this.clip,
    required this.field,
    required this.onSet,
    this.hint,
    super.key,
  });

  final String label;
  final StudioClip clip;
  final ClipField field;

  /// The value in effect where [clip] sets none.
  final Duration? hint;
  final ValueChanged<StudioClip> onSet;

  @override
  Widget build(BuildContext context) {
    final set = clip.values[field] != null;
    return _TextEntry(
      label: label,
      text: set ? studioTime(clip.values[field]! as Duration) : "",
      hint: switch (hint) {
        final hint? => studioTime(hint),
        null => null,
      },
      onSubmit: (text) => onSet(
        clip.withText(
          field,
          studioTimeInput(text),
          sounds: {?clip.talkSound?.hash: ?clip.talkSound},
        ),
      ),
      onReset: set && field.fallback == null
          ? () => onSet(clip.withValues({field: null}))
          : null,
    );
  }
}

/// A field that keeps what is typed on Enter and on leaving it. Escape puts
/// the value in effect back, and what does not read stays with the reason.
class _TextEntry extends StatefulWidget {
  const _TextEntry({
    required this.label,
    required this.text,
    required this.onSubmit,
    this.note,
    this.hint,
    this.onReset,
    super.key,
  });

  final String label;
  final String text;
  final String? note;
  final String? hint;
  final ValueChanged<String> onSubmit;
  final VoidCallback? onReset;

  @override
  State<_TextEntry> createState() => _TextEntryState();
}

class _TextEntryState extends State<_TextEntry> {
  late final _text = TextEditingController(text: widget.text);
  final _focus = FocusNode();
  String? _problem;

  /// Whether what stands in the field was typed and is not in effect yet.
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_settle);
  }

  void _settle() {
    if (!_focus.hasFocus && _typing && _problem == null) _keep();
  }

  void _restore() {
    _show();
    if (_problem != null) setState(() => _problem = null);
    _leave();
  }

  void _show() {
    _typing = false;
    _text.text = widget.text;
  }

  void _leave() {
    Focus.maybeOf(context, createDependency: false)?.requestFocus();
  }

  @override
  void didUpdateWidget(_TextEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text || _typing) return;
    _show();
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Whether what is typed is now the value in effect.
  bool _keep() {
    try {
      widget.onSubmit(_text.text.trim());
    } on FormatException catch (error) {
      setState(() => _problem = error.message);
      return false;
    }
    setState(() {
      _problem = null;
      _typing = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_typing) _show();
    });
    return true;
  }

  void _submit() {
    if (_keep()) _leave();
  }

  void _leaveKeeping() {
    if (!_focus.hasFocus) return;
    if (_typing) _keep();
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    final inline = const {
      "Start",
      "Offset",
      "Plays",
      "Fade over",
    }.contains(widget.label);
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.label, style: 12.0.chrome(color: ChromeColors.muted)),
        if (widget.note case final note?)
          Text(" ($note)", style: 12.0.chrome(color: ChromeColors.muted)),
        if (widget.onReset case final reset?) ...[
          const SizedBox(width: 8),
          GestureDetector(
            onTap: reset,
            child: Text(
              widget.note == null ? "Reset" : "use code",
              style: 12.0.chrome(color: const Color(0xFFC4B8FF)),
            ),
          ),
        ],
      ],
    );
    final input = CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _restore},
      child: TextField(
        focusNode: _focus,
        controller: _text,
        onEditingComplete: () {},
        textAlign: inline ? TextAlign.end : TextAlign.start,
        style: 13.0.chrome().copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        cursorColor: const Color(0xFFC4B8FF),
        onChanged: (_) => _typing = true,
        onSubmitted: (_) => _submit(),
        onTapOutside: (_) => _leaveKeeping(),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          fillColor: const Color(0xFF2C303A),
          hintText: widget.hint,
          hintStyle: 13.0.chrome(color: ChromeColors.muted),
          errorText: _problem,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(5),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: inline
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SizedBox(width: 66, child: label),
                Expanded(child: input),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, const SizedBox(height: 4), input],
            ),
    );
  }
}

/// All the selected clips: what to do with every one of them, and which they
/// are.
class _ClipsPanel extends StatelessWidget {
  const _ClipsPanel({required this.studio});

  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final clips = studio.placements;
    if (clips.isEmpty) return const SizedBox();
    final muted = clips.every((p) => p.clip.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          clips.length == 1 ? "1 sound" : "${clips.length} sounds",
          style: 17.0.chrome(weight: 600),
        ),
        const SizedBox(height: 12),
        _ChromeButton(
          key: const ValueKey("clips_note"),
          label: "Note on all of them",
          icon: Icons.flag_rounded,
          on: true,
          onPressed: () => unawaited(_writeNote(context, studio)),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _ChromeButton(
                key: const ValueKey("clips_mute"),
                label: muted ? "Unmute" : "Mute",
                dense: true,
                onPressed: () => studio.mutePlacements(muted: !muted),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ChromeButton(
                key: const ValueKey("clips_remove"),
                label: "Remove",
                dense: true,
                onPressed: clips.every((p) => p.kind != null)
                    ? null
                    : studio.removePlacement,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final placed in clips)
          InkWell(
            onTap: () => studio.selectPlacement(placed),
            borderRadius: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      audioTitle(placed.sound.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 13.0.chrome(weight: 550),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    studioTime(placed.start),
                    style: 12.0.chrome(color: ChromeColors.muted),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
