part of "studio_screen.dart";

class _Inspector extends StatelessWidget {
  const _Inspector({
    required this.studio,
    required this.onRecord,
    required this.conflicts,
  });

  final StudioController studio;
  final Future<void> Function() onRecord;

  /// The key of what there is to choose, to bring it into view.
  final GlobalKey conflicts;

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
      child: FocusTraversalGroup(
        child: Focus(
          debugLabel: "what a field of the inspector gives the focus back to",
          skipTraversal: true,
          child: _VersionsBelow(
            panel: conflicts,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (studio.asksAboutText > 0) const _UnreadCards(),
                ...children,
              ],
            ),
          ),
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
      if (studio.openConflict case final conflict?)
        _ConflictPanel(key: conflicts, studio: studio, conflict: conflict),
      AsSaved(
        studio: studio,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _belowChoice(stage, row),
        ),
      ),
    ];
  }

  List<Widget> _belowChoice(
    TimelineStage? stage,
    Widget Function(String kind, String label, Color color, VoidCallback select)
    row,
  ) {
    final at = studio.playhead;
    return [
      if (studio.hasControls) _Settings(studio: studio),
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
                color: StudioColors.accent,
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
