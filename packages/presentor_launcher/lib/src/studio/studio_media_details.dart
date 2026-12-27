part of "studio_browser.dart";

/// What Media shows of the chosen sound, with its waveform.
extension _MediaDetails on _MediaState {
  Widget _details(StudioSound s, bool wide) {
    final h = s.hash;
    final l = labels[h];
    final p = profiles[h];
    final range = studio.sourceRange(s);
    final canEdit = l != null && !busy;
    final protected =
        tracks[h]!.any((t) => t != ClipTrack.sound && t != ClipTrack.pick) ||
        tags(
          h,
        ).any({"music", "voice", "speech", "narration", "dialogue"}.contains);
    final regions = protected ? const <MediaRange>[] : p?.ranges ?? [];
    final groups = kinds(h);
    final playing = studio.auditioning?.hash == h;
    Widget take(String name, MediaRange r) => _action(name, () {
      studio.markSource(s, r.start.ms, r.end.ms);
      focus.requestFocus();
      _redraw(() {});
    }, active: range?.start == r.start.ms && range?.end == r.end.ms);
    Future<void> save() async {
      if (l == null || range == null) return;
      final name = (await _ask(
        "Name this range",
        "Part ${l.saved.length + 1}",
      ))?.trim();
      if (name == null || name.isEmpty || !mounted) return;
      await _save(
        {h},
        (_, kept) => kept.copyWith(
          saved: {
            ...kept.saved,
            name: (
              start: range.start.inMilliseconds,
              end: range.end.inMilliseconds,
            ),
          },
        ),
      );
    }

    final track =
        destinations[h] ??
        tracks[h]!.where(insertTracks.contains).firstOrNull ??
        (tracks[h]!.contains(ClipTrack.voice)
            ? ClipTrack.narration
            : ClipTrack.sound);
    void findSimilar() {
      tag = null;
      similar = h;
      filter = "All";
      search.clear();
      _typed();
    }

    final more = PopupMenuButton<String>(
      tooltip: "Recording options",
      icon: const Icon(Icons.more_horiz, color: _soft),
      color: _field,
      shape: _menuShape,
      onSelected: (action) {
        switch (action) {
          case "Edit tags":
            _edit({h});
          case "Edit collections":
            _edit({h}, collections: true);
          case "Reset suggestions":
            _save(
              {h},
              (_, kept) =>
                  MediaLabels(collections: kept.collections, saved: kept.saved),
            );
          case "Show in sidebar":
            Navigator.pop(context, h);
          case "Find similar":
            findSimilar();
        }
      },
      itemBuilder: (_) => [
        for (final action in [
          "Show in sidebar",
          if (p != null && p.features.isNotEmpty) "Find similar",
          if (canEdit) ...[
            "Edit tags",
            "Edit collections",
            if (l.tags != null) "Reset suggestions",
          ],
        ])
          PopupMenuItem(
            value: action,
            height: 38,
            child: Text(action, style: 13.0.chrome()),
          ),
      ],
    );
    final title = Row(
      children: [
        Expanded(
          child: Text(
            s.name,
            style: 19.0.chrome(weight: 600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        more,
      ],
    );
    final cue = Text(
      groups.isEmpty
          ? "${location(h)}   ${s.length.browserLabel}"
          : "Auto sound   /   ${groups.join(', ')}",
      style: 12.0.chrome(color: _soft),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        title,
        const SizedBox(height: 8),
        cue,
        const SizedBox(height: 16),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final word in tags(h))
              Material(
                color: _button,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  onTap: () => _browse("All", word: word),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(9, 5, 5, 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            word,
                            style: 12.0.chrome(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: "Remove $word",
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: Size.zero,
                            maximumSize: const Size(25, 28),
                          ),
                          constraints: const BoxConstraints.tightFor(
                            width: 26,
                            height: 28,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close, size: 13, color: _soft),
                          onPressed: !canEdit
                              ? null
                              : () => _save(
                                  {h},
                                  (_, kept) => kept.copyWith(
                                    tags: {...index.tagsIn(h, kept)}
                                      ..remove(word),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Tooltip(
              message: "Edit tags",
              child: wide || tags(h).isEmpty
                  ? _action("+ Tag", canEdit ? () => _edit({h}) : null)
                  : SizedBox.square(
                      dimension: 28,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: canEdit ? () => _edit({h}) : null,
                        icon: const Icon(Icons.add, size: 17, color: _iris),
                      ),
                    ),
            ),
          ],
        ),
        if (l != null && l.collections.isNotEmpty)
          Text(l.collections.join(", "), style: 12.0.chrome(color: _soft)),
        if (index.isUnread(h))
          Text("Cannot read metadata", style: 12.0.chrome(color: _soft)),
        if (index.isUnheard(h))
          Text("Analysis unavailable", style: 12.0.chrome(color: _soft)),
      ],
    );
    final insert = _insertButton(
      track,
      onInsert: () {
        studio.insert(s, track, studio.playhead);
        Navigator.pop(context);
      },
      onTrack: (t) => _redraw(() => destinations[h] = t),
    );
    final wave = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _playButton(
              playing ? SoundPlayback.sounding : SoundPlayback.silent,
              () => studio.audition(s),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (l?.saved.isNotEmpty != true && wide)
                      Text(
                        range == null ? "Full recording" : "Preview selection",
                        style: 13.0.chrome(color: _soft),
                      ),

                    for (final e
                        in l?.saved.entries ??
                            const <MapEntry<String, MediaRange>>[]) ...[
                      take(e.key, e.value),
                      _tool(
                        "Remove range",
                        Icons.close,
                        canEdit
                            ? () => _save(
                                {h},
                                (_, kept) => kept.copyWith(
                                  saved: {...kept.saved}..remove(e.key),
                                ),
                              )
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (range != null)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF57596C)),
                  foregroundColor: _iris,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                onPressed: canEdit ? save : null,
                icon: const Icon(Icons.bookmark_border_rounded, size: 16),
                label: Text("Save range", style: 13.0.chrome(color: _iris)),
              ),
            const SizedBox(width: 8),
            insert,
          ],
        ),
        const SizedBox(height: 8),
        if (regions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(7, 0, 7, 5),
            child: LayoutBuilder(
              builder: (_, box) {
                double left(MediaRange r) =>
                    ((r.start + r.end) /
                                2 /
                                s.length.inMilliseconds *
                                box.maxWidth -
                            36)
                        .clamp(
                          0.0,
                          box.maxWidth > 72 ? box.maxWidth - 72 : 0.0,
                        );
                final spaced =
                    box.maxWidth >= 72 &&
                    List.generate(
                      regions.length - 1,
                      (i) => left(regions[i + 1]) - left(regions[i]),
                    ).every((v) => v >= 74);
                if (!spaced) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (i, r) in regions.indexed)
                          take("Part ${i + 1}", r),
                      ],
                    ),
                  );
                }
                return SizedBox(
                  height: 32,
                  child: Stack(
                    children: [
                      for (final (i, r) in regions.indexed)
                        Positioned(
                          left: left(r),
                          width: 72,
                          child: take("Part ${i + 1}", r),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        if (s.length >= 1.ms)
          _SourceEditor(
            key: editor,
            studio: studio,
            sound: s,
            onChanged: () => _redraw(() {}),
            onFocus: focus.requestFocus,
            waveHeight: regions.isEmpty ? (wide ? 80 : 62) : (wide ? 66 : 54),
          ),
      ],
    );
    return _frame(info, wave, wide);
  }

  Widget _playButton(SoundPlayback playback, VoidCallback? onTap) =>
      IconButton.outlined(
        tooltip: "Play selection",
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          side: const BorderSide(color: _iris),
          foregroundColor: _iris,
        ),
        onPressed: onTap,
        icon: _MediaState._playIcon(playback),
      );

  /// The details of a Freesound result: who made it, and its waveform to
  /// listen from.
  Widget _hitDetails(FreesoundHit hit, bool wide) {
    final finder = this.finder!;
    final track = destinations[hit.source] ?? ClipTrack.sound;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          audioTitle(hit.name),
          style: 19.0.chrome(weight: 600),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        Text(
          "${hit.length.browserLabel} by ${hit.author}",
          style: 12.0.chrome(color: _soft),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Icon(Icons.public_rounded, size: 15, color: _iris),
            const SizedBox(width: 6),
            Text("Freesound, CC0", style: 12.0.chrome(color: _soft)),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
    final wave = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _playButton(
              finder.playbackOf(hit),
              finder.busy ? null : () => _play((sound: null, hit: hit)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                finder.problem ?? "",
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(color: _wrong),
              ),
            ),
            MoreLikeButton(hit: hit, finder: finder),
            _action("Save", finder.busy ? null : () => _keep(hit)),
            const SizedBox(width: 8),
            _insertButton(
              track,
              onInsert: finder.busy ? null : () => _keepAndInsert(hit, track),
              onTrack: (t) => _redraw(() => destinations[hit.source] = t),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FreesoundWave(
          hit: hit,
          finder: finder,
          onJump: (hit, from) => _play((sound: null, hit: hit), from: from),
          height: wide ? 80 : 62,
        ),
        const SizedBox(height: 4),
        SoundRuler(hit.length),
        const SizedBox(height: 8),
      ],
    );
    return _frame(info, wave, wide);
  }
}
