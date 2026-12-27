part of "studio_browser.dart";

/// The collections at the side of Media and the list of its sounds.
extension _MediaList on _MediaState {
  double _rowHeight(double height) {
    if (height < 100) return 54;
    final count = (height / 54).round();
    return (height / count).clamp(48.0, 66.0);
  }

  Widget _rail() {
    final counts = <String, int>{};
    final collections = <String, int>{};
    for (final h in sounds.keys) {
      for (final t in tags(h)) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
      for (final c in labels[h]?.collections ?? const <String>{}) {
        collections[c] = (collections[c] ?? 0) + 1;
      }
    }
    final words = counts.keys.toList()..sort();
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 21, 0, 9),
      child: Text(title, style: 12.0.chrome(color: _soft, weight: 600)),
    );
    return ColoredBox(
      color: _MediaState._ink,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 5, 0, 22),
            child: Row(
              children: [
                const Icon(
                  Icons.library_music_outlined,
                  color: _iris,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Text("Media", style: 21.0.chrome(weight: 600)),
              ],
            ),
          ),
          _nav(
            "All",
            Icons.graphic_eq_rounded,
            sounds.length,
            title: "All audio",
          ),
          _nav(
            "Talk",
            Icons.slideshow_rounded,
            local.length,
            title: "This talk",
          ),
          _nav(
            "Library",
            Icons.folder_open_rounded,
            library.sounds.length,
            title: "Library",
          ),
          if (finder != null)
            _nav(_MediaState._online, Icons.public_rounded, null),
          _nav(
            "Unused",
            Icons.layers_clear_outlined,
            tracks.values.where((t) => t.isEmpty).length,
          ),
          if (collections.isNotEmpty) heading("Collections"),
          for (final c in collections.keys.toList()..sort())
            _nav("★ $c", Icons.folder_outlined, collections[c], title: c),
          heading("Tags"),
          _nav(
            "Untagged",
            Icons.label_off_outlined,
            sounds.keys.where((h) => tags(h).isEmpty).length,
          ),
          for (final t in allTags ? words : {...words.take(3), ?tag})
            _nav("All", Icons.tag, counts[t] ?? 0, title: t, word: t),
          if (words.length > 3)
            Align(
              alignment: Alignment.centerLeft,
              child: _action(
                allTags ? "Show fewer tags" : "Show all ${words.length} tags",
                () => _redraw(() => allTags = !allTags),
              ),
            ),
        ],
      ),
    );
  }

  Widget _columns({
    required Widget name,
    required Widget preview,
    required Widget track,
    required Widget length,
  }) => Row(
    children: [
      Expanded(flex: 5, child: name),
      if (_roomy)
        Expanded(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.only(right: 24),
            child: preview,
          ),
        ),
      if (_roomy) SizedBox(width: 104, child: track),
      SizedBox(
        width: 64,
        child: Align(alignment: Alignment.centerRight, child: length),
      ),
      const SizedBox(width: 20),
    ],
  );

  /// The frame of a row: its play button, its name over [detail], and the
  /// other columns.
  Widget _row({
    required Key key,
    required _Item item,
    required bool selected,
    required String name,
    required SoundPlayback playback,
    required Widget detail,
    required Widget preview,
    required Widget track,
    required Duration length,
    Widget? check,
  }) => Material(
    color: selected ? _chosen : Colors.transparent,
    child: InkWell(
      key: key,
      onTap: () => _choose(item),
      child: Row(
        children: [
          Container(width: 3, color: selected ? _iris : Colors.transparent),
          const SizedBox(width: 7),
          ?check,
          IconButton(
            tooltip: "Preview $name",
            icon: _MediaState._playIcon(
              playback,
              selected || playback != SoundPlayback.silent ? _iris : _soft,
            ),
            onPressed: () => _play(item),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _columns(
              name: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 14.0.chrome(weight: 600),
                    ),
                    const SizedBox(height: 2),
                    detail,
                  ],
                ),
              ),
              preview: SizedBox(height: 28, child: preview),
              track: track,
              length: Text(
                length.browserLabel,
                style: 13.0.chrome(color: _soft),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _hitRow(FreesoundHit hit, bool selected) {
    final adding = finder!.adding == hit.id;
    return _row(
      key: ValueKey("media:hit:${hit.id}"),
      item: (sound: null, hit: hit),
      selected: selected,
      name: audioTitle(hit.name),
      playback: finder!.playbackOf(hit),
      detail: Text(
        hit.author,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: 12.0.chrome(color: _soft),
      ),
      preview: FutureBuilder(
        key: ValueKey(hit.id),
        future: finder!.waveOf(hit),
        builder: (_, drawn) => switch (drawn.data) {
          null => const Divider(color: _line),
          final peaks => Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Container(
                  height: 1,
                  color: _MediaState._unused.withValues(alpha: .25),
                ),
              ),
              CustomPaint(
                painter: StudioWavePainter(
                  color: _MediaState._unused,
                  strokeWidth: 1.55,
                  peaks: peaks,
                  from: 0,
                  to: 1,
                ),
              ),
            ],
          ),
        },
      ),
      track: Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: "Save to Library",
          child: InkWell(
            key: ValueKey("media:save:${hit.id}"),
            borderRadius: BorderRadius.circular(7),
            canRequestFocus: false,
            onTap: finder!.busy ? null : () => _keep(hit),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 7, 10, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.bookmark_add_outlined,
                    size: 17,
                    color: _iris,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    adding ? "Saving" : "Save",
                    style: 13.0.chrome(color: _iris),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      length: hit.length,
    );
  }

  Widget _list(List<StudioSound> rows, List<_Item> online, _Item? chosen) {
    if (rows.isEmpty && !showsOnline) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.library_music_outlined, size: 34, color: _soft),
            const SizedBox(height: 12),
            Text(
              sounds.isEmpty
                  ? "Every sound of this talk and its library is here. Import one in Studio to start."
                  : "No matching recordings",
              style: 15.0.chrome(),
            ),
            if (sounds.isNotEmpty)
              _action("Show all audio", () => _browse("All")),
          ],
        ),
      );
    }
    Widget title(String name) {
      final label = Text(name, style: 12.0.chrome(color: _soft));
      if (name == "Waveform" || similar != null) return label;
      return Align(
        alignment: name == "Length"
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: InkWell(
          onTap: () => _redraw(() {
            descending = order == name && !descending;
            order = name;
          }),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: label),
              if (order == name)
                Icon(
                  descending
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded,
                  size: 14,
                  color: _iris,
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(selecting ? 112 : 68, 4, 0, 10),
          child: _columns(
            name: title("Recording"),
            preview: title("Waveform"),
            track: title("Track"),
            length: title("Length"),
          ),
        ),
        const Divider(height: 1, color: _line),
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) {
              final extent = _rowHeight(box.maxHeight);
              return Scrollbar(
                controller: scroll,
                thumbVisibility: true,
                thickness: 4,
                child: CustomScrollView(
                  controller: scroll,
                  key: ValueKey((
                    filter,
                    similar,
                    tag,
                    search.text,
                    order,
                    descending,
                  )),
                  slivers: [
                    SliverFixedExtentList.builder(
                      itemExtent: extent,
                      itemCount: rows.length,
                      itemBuilder: (_, index) => _soundRow(
                        rows[index],
                        rows[index].hash == chosen?.sound?.hash,
                      ),
                    ),
                    if (showsOnline)
                      SliverToBoxAdapter(
                        child: Padding(
                          key: onlineHead,
                          padding: const EdgeInsets.fromLTRB(12, 6, 20, 0),
                          child: FreesoundResults(
                            finder: finder!,
                            query: search.text.trim(),
                            lists: false,
                            onSearch: (words) {
                              search.text = words;
                              _redraw(() {});
                              unawaited(finder!.search(words));
                            },
                            onListen: (_) {},
                            onAdd: (_) {},
                            added: (_) => null,
                          ),
                        ),
                      ),
                    SliverFixedExtentList.builder(
                      itemExtent: extent,
                      itemCount: online.length,
                      itemBuilder: (_, index) => switch (online[index]) {
                        (:final sound?, hit: _) => _soundRow(
                          sound,
                          sound.hash == chosen?.sound?.hash,
                        ),
                        (sound: _, :final hit?) => _hitRow(
                          hit,
                          hit.id == chosen?.hit?.id,
                        ),
                        _ => const SizedBox(),
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _soundRow(StudioSound s, bool selected) {
    final h = s.hash;
    final mark = studio.sourceRange(s);
    final track = tracks[h]!.firstOrNull;
    final color = track?.tint ?? _MediaState._unused;
    return _row(
      key: ValueKey("media:row:$h"),
      item: (sound: s, hit: null),
      selected: selected,
      name: s.name,
      playback: studio.auditioning?.hash == h
          ? SoundPlayback.sounding
          : SoundPlayback.silent,
      length: s.length,
      check: !selecting
          ? null
          : SizedBox(
              width: 44,
              child: Checkbox(
                value: checked.contains(h),
                activeColor: _iris,
                checkColor: _panel,
                side: const BorderSide(color: _soft),
                onChanged: busy || labels[h] == null
                    ? null
                    : (v) => _redraw(() {
                        if (v ?? false) {
                          checked.add(h);
                        } else {
                          checked.remove(h);
                        }
                      }),
              ),
            ),
      detail: Row(
        children: [
          Icon(
            local.contains(h)
                ? Icons.slideshow_rounded
                : Icons.folder_open_rounded,
            size: 13,
            color: _soft,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              location(h),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: 12.0.chrome(color: _soft),
            ),
          ),
          if (tags(h).isNotEmpty) ...[
            Container(
              height: 11,
              width: 1,
              color: const Color(0xFF515563),
              margin: const EdgeInsets.symmetric(horizontal: 9),
            ),
            Flexible(
              flex: 3,
              child: Text(
                tags(h).join("  ·  "),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(color: _soft, weight: 400),
              ),
            ),
          ],
        ],
      ),
      preview: FutureBuilder(
        key: ValueKey(h),
        future: previews.putIfAbsent(h, () => studio.sourcePeaks(s)),
        builder: (_, snapshot) {
          final data = snapshot.data;
          if (data == null || data.isEmpty) {
            return const Divider(color: _line);
          }
          final bounds = mark == null && !selected
              ? _audible.putIfAbsent(h, () => _bounds(data))
              : (0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Container(
                  height: 1,
                  color: color.withValues(alpha: .14),
                ),
              ),
              if (mark != null)
                LayoutBuilder(
                  builder: (_, box) => Padding(
                    padding: EdgeInsets.only(
                      left:
                          box.maxWidth *
                          mark.start.inMicroseconds /
                          s.length.inMicroseconds,
                      right:
                          box.maxWidth *
                          (1 -
                              mark.end.inMicroseconds /
                                  s.length.inMicroseconds),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .17),
                        border: Border.symmetric(
                          vertical: BorderSide(color: color),
                        ),
                      ),
                    ),
                  ),
                ),
              CustomPaint(
                painter: StudioWavePainter(
                  color: color,
                  strokeWidth: 1.55,
                  peaks: data,
                  from: bounds.$1,
                  to: bounds.$2,
                ),
              ),
            ],
          );
        },
      ),
      track: Text(
        track == null ? "Unused" : tracks[h]!.map((t) => t.label).join(", "),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: 13.0.chrome(
          color: track == null ? const Color(0xFFBBC1CF) : color,
        ),
      ),
    );
  }
}
