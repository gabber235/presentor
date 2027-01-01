part of "studio_browser.dart";

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.on,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: Material(
      color: on ? const Color(0xFF323543) : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        canRequestFocus: false,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: 13.0.chrome(
              weight: on ? 600 : 500,
              color: on ? ChromeColors.text : _soft,
            ),
          ),
        ),
      ),
    ),
  );
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.color,
    required this.onTap,
    required this.size,
  });

  final IconData icon;
  final Color color;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        canRequestFocus: false,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: size, color: color),
        ),
      ),
    );
  }
}

/// A list that scrolls and fades out at its bottom edge.
class _Fading extends StatelessWidget {
  const _Fading({required this.slivers});

  final List<Widget> slivers;

  /// How far a row at hand keeps from the edges of the list.
  static const edge = 6.0;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
        slivers: [
          ...slivers,
          const SliverToBoxAdapter(child: SizedBox(height: edge)),
        ],
      ),
      const Align(
        alignment: Alignment.bottomCenter,
        child: IgnorePointer(
          child: SizedBox(
            height: edge,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00191C23), _panel],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.message,
    required this.icon,
    required this.onTap,
    this.on = false,
    super.key,
  });

  final String message;
  final IconData icon;
  final VoidCallback onTap;

  /// Whether what it switches is on.
  final bool on;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: message,
    child: Material(
      color: _button,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        canRequestFocus: false,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(icon, size: 17, color: on ? _iris : ChromeColors.text),
        ),
      ),
    ),
  );
}

class _GroupView extends StatelessWidget {
  const _GroupView({
    required this.title,
    required this.count,
    required this.open,
    required this.track,
    required this.first,
    required this.pinned,
    required this.apart,
    required this.onToggle,
    required this.children,
    super.key,
  });

  /// How high its heading is.
  static const heading = 28.0;

  final String title;
  final int count;
  final bool open;
  final ClipTrack? track;
  final bool first;

  /// Whether its heading stays while its sounds scroll.
  final bool pinned;

  /// Whether a line sets it apart from the groups above.
  final bool apart;
  final VoidCallback? onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final header = Material(
      color: _panel,
      child: Semantics(
        button: true,
        expanded: open,
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          canRequestFocus: false,
          onTap: onToggle,
          child: Container(
            height: heading,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: open ? 0.25 : 0,
                  duration: 120.ms,
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: _soft,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  track?.icon ?? Icons.folder_outlined,
                  size: 15,
                  color: track?.tint ?? _iris,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 12.0.chrome(color: _soft),
                  ),
                ),
                Text(
                  "$count",
                  style: 11.0.chrome(color: const Color(0xFF969EB0)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return SliverMainAxisGroup(
      slivers: [
        if (apart && !first)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 8, 5),
              child: Divider(height: 1, thickness: 1, color: _line),
            ),
          )
        else if (!first)
          const SliverToBoxAdapter(child: SizedBox(height: 3)),
        if (pinned)
          PinnedHeaderSliver(child: header)
        else
          SliverToBoxAdapter(child: header),
        if (open)
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...children, const SizedBox(height: 2)],
            ),
          ),
      ],
    );
  }
}

class _SoundRow extends StatelessWidget {
  const _SoundRow({
    required this.sound,
    required this.chosen,
    required this.focused,
    required this.playedOn,
    required this.auditioning,
    required this.onChoose,
    required this.onDragStarted,
    required this.onDropped,
    required this.onAudition,
    required this.onMenu,
    required this.onInsert,
    required this.rowKey,
    required this.markedLength,
    required this.added,
    required this.showsTrack,
    super.key,
  });

  /// Whether it stands among search results it was added from.
  final bool added;

  /// Whether it marks the track it plays on, which its group already says
  /// in the talk.
  final bool showsTrack;

  final StudioSound sound;
  final bool chosen;
  final bool focused;
  final ClipTrack? playedOn;
  final bool auditioning;
  final VoidCallback onChoose;
  final VoidCallback onDragStarted;
  final VoidCallback onDropped;
  final VoidCallback onAudition;
  final ValueChanged<Offset> onMenu;
  final VoidCallback? onInsert;
  final GlobalKey? rowKey;
  final Duration? markedLength;

  @override
  Widget build(BuildContext context) {
    final track = playedOn;
    return Draggable<StudioSound>(
      data: sound,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: onDragStarted,
      onDragCompleted: onDropped,
      feedback: _DragChip(
        sound: sound,
        track: track ?? ClipTrack.sound,
        length: markedLength ?? sound.length,
      ),
      child: Semantics(
        key: rowKey,
        button: true,
        selected: chosen,
        label: "${sound.name}, ${sound.length.browserLabel}",
        child: GestureDetector(
          onSecondaryTapUp: (details) => onMenu(details.globalPosition),
          child: SoundTile(
            title: audioTitle(sound.name),
            length: sound.length.listLabel,
            detail: sound.author,
            playback: auditioning
                ? SoundPlayback.sounding
                : SoundPlayback.silent,
            playKey: ValueKey("browser:audition:${sound.hash}"),
            onPlay: onAudition,
            onTap: onChoose,
            selected: chosen,
            focused: focused,
            cursor: SystemMouseCursors.grab,
            trailing: _mark(track),
            insert: switch (onInsert) {
              null => null,
              final insert => SoundInsert(
                key: ValueKey("browser:insert:${sound.hash}"),
                message: "Insert at playhead",
                onTap: insert,
              ),
            },
          ),
        ),
      ),
    );
  }

  Widget? _mark(ClipTrack? track) {
    if (track != null && showsTrack && !added) {
      return Semantics(
        key: ValueKey("browser:used:${sound.hash}"),
        label: "On the ${track.label} track",
        child: Icon(track.icon, size: 16, color: track.tint),
      );
    }
    if (!added) return null;
    return Semantics(
      label: "In Library",
      child: const SizedBox.square(
        dimension: 32,
        child: Icon(
          Icons.bookmark_added_rounded,
          size: 18,
          color: Color(0xFF7FD6A8),
        ),
      ),
    );
  }
}

class _DragChip extends StatelessWidget {
  const _DragChip({
    required this.sound,
    required this.track,
    required this.length,
  });
  final Duration length;

  final StudioSound sound;
  final ClipTrack track;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(8, 8),
      child: Material(
        color: _chosen,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: _iris),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(track.icon, size: 14, color: track.tint),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  sound.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: 12.0.chrome(),
                ),
              ),
              const SizedBox(width: 6),
              Text(length.browserLabel, style: 11.0.chrome(color: _soft)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuLine extends StatelessWidget {
  const _MenuLine({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Text(label, style: 13.0.chrome()),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.message, required this.onImport});

  final String message;
  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      key: const ValueKey("browser:empty"),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF15181E),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: _line),
        ),
        child: Column(
          children: [
            Icon(
              onImport == null
                  ? Icons.library_music_outlined
                  : Icons.graphic_eq_rounded,
              size: 26,
              color: _iris,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: 13.0.chrome(
                color: ChromeColors.text,
                weight: 600,
                height: 1.4,
              ),
            ),
            if (onImport != null) ...[
              const SizedBox(height: 16),
              Material(
                color: _iris,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  key: const ValueKey("browser:empty:import"),
                  borderRadius: BorderRadius.circular(6),
                  canRequestFocus: false,
                  onTap: onImport,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Text(
                      "Import audio",
                      style: 13.0.chrome(color: _panel, weight: 650),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InsertBar extends StatelessWidget {
  const _InsertBar({
    required this.label,
    required this.track,
    required this.onInsert,
    required this.onTrack,
  });

  final ClipTrack track;
  final String label;
  final VoidCallback? onInsert;
  final ValueChanged<ClipTrack> onTrack;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, size) {
        final roomy = size.maxWidth >= 260;
        return Row(
          spacing: 6,
          children: [
            Expanded(
              child: Material(
                color: _iris,
                borderRadius: BorderRadius.circular(9),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const ValueKey("browser:insert"),
                  canRequestFocus: false,
                  onTap: onInsert,
                  child: SizedBox(
                    height: 40,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: 13.0.chrome(weight: 600, color: _panel),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Material(
              color: _button,
              borderRadius: BorderRadius.circular(9),
              clipBehavior: Clip.antiAlias,
              child: PopupMenuButton<ClipTrack>(
                key: const ValueKey("browser:track"),
                tooltip: "Choose the track",
                padding: EdgeInsets.zero,
                color: _field,
                shape: _menuShape,
                onSelected: onTrack,
                itemBuilder: (_) => [
                  for (final option in insertTracks)
                    PopupMenuItem(
                      key: ValueKey("browser:track:${option.name}"),
                      value: option,
                      child: _MenuLine(
                        icon: option.icon,
                        color: option.tint,
                        label: option == track
                            ? "${option.label} (now)"
                            : option.label,
                      ),
                    ),
                ],
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (roomy) ...[
                        Icon(track.icon, size: 15, color: track.tint),
                        const SizedBox(width: 6),
                      ],
                      Text("To ${track.label}", style: 13.0.chrome()),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: _soft,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
