part of "studio_screen.dart";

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
          color: clip.muted ? StudioColors.problem : ChromeColors.text,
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
            style: 12.0.chrome(color: StudioColors.problem),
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
        color: StudioColors.field,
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
              ? PopupMenuButton<VoidCallback>(
                  key: key,
                  tooltip: "Change placement",
                  color: const Color(0xFF1B1E24),
                  onSelected: (run) => run(),
                  itemBuilder: (_) {
                    final seen = studio.seen;
                    return [
                      for (final target in targets)
                        PopupMenuItem(
                          value: () => seen.edit(() => studio.attach(target)),
                          child: Text(target.label, style: 13.0.chrome()),
                        ),
                    ];
                  },
                  child: button,
                )
              : Tooltip(
                  message: "Change placement",
                  child: InkWell(
                    key: key,
                    onTap: () async {
                      final seen = studio.seen;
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
                        seen.edit(() => studio.attach(target));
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
