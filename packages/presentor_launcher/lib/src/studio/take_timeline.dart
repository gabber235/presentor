part of "studio_screen.dart";

class _TakeTransport extends StatelessWidget {
  const _TakeTransport({required this.takes});

  final StudioTakes takes;

  String _labelOf(TakeRecord record) => switch (record) {
    TakeVisit(:final key) => key,
    TakeCue(:final key) => key,
    TakeOutcome() => record.label(takes.deck),
    TakeCancel(:final reason) => "stopped: $reason",
    _ => "",
  };

  @override
  Widget build(BuildContext context) {
    final message = takes.message;
    final last = takes.last;
    return ColoredBox(
      color: const Color(0xFF191C23),
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxWidth < 610;
          final status = message ?? (last == null ? "" : _labelOf(last));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 46,
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    if (box.maxWidth >= 400)
                      _IconAction(
                        name: "take_back",
                        label: "Visit before",
                        icon: Icons.skip_previous_rounded,
                        onPressed: () => takes.jumpVisit(forward: false),
                      ),
                    _IconAction(
                      name: "take_play",
                      label: takes.playing ? "Stop" : "Play",
                      icon: takes.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      onPressed: takes.togglePlay,
                    ),
                    if (box.maxWidth >= 400)
                      _IconAction(
                        name: "take_next",
                        label: "Next visit",
                        icon: Icons.skip_next_rounded,
                        onPressed: () => takes.jumpVisit(forward: true),
                      ),
                    const SizedBox(width: 8),
                    if (!compact)
                      Text(
                        "${studioTime(takes.playhead)} / "
                        "${studioTime(takes.resolved.length)}",
                        style: 13.0.chrome(weight: 600),
                      ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        compact ? studioTime(takes.playhead) : status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                    ),
                    _IconAction(
                      name: "take_undo",
                      label: "Undo",
                      icon: Icons.undo_rounded,
                      onPressed: takes.branch.steps.isEmpty ? null : takes.undo,
                    ),
                    _IconAction(
                      name: "take_redo",
                      label: "Redo",
                      icon: Icons.redo_rounded,
                      onPressed: takes.branch.undone.isEmpty
                          ? null
                          : takes.redo,
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
              if (compact && status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    status,
                    style: 12.0.chrome(color: ChromeColors.muted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.name,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String name;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: ValueKey(name),
    tooltip: label,
    icon: Icon(icon, size: 20),
    color: ChromeColors.text,
    disabledColor: ChromeColors.line,
    onPressed: onPressed,
  );
}

/// The visits of the open take in the order they play, each as long as it
/// lasts, with the outcomes of each below it. A detour sits lower than what
/// it left.
class _TakeTimeline extends StatefulWidget {
  const _TakeTimeline({required this.takes});

  final StudioTakes takes;

  @override
  State<_TakeTimeline> createState() => _TakeTimelineState();
}

class _TakeTimelineState extends State<_TakeTimeline> {
  final _scroll = ScrollController();
  double _zoom = 1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final takes = widget.takes;
    final resolved = takes.resolved;
    final length = resolved.length;
    return ColoredBox(
      color: const Color(0xFF13161C),
      child: LayoutBuilder(
        builder: (context, size) {
          final width = (size.maxWidth - 32) * _zoom;
          double x(Duration time) => length == Duration.zero
              ? 0
              : width * time.inMicroseconds / length.inMicroseconds;
          Duration timeAt(double x) =>
              length * (x / width).clamp(0, 1).toDouble();
          return Stack(
            children: [
              Positioned.fill(
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: width,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: 34,
                          child: GestureDetector(
                            key: const ValueKey("take_ruler"),
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (at) =>
                                takes.seek(timeAt(at.localPosition.dx)),
                            onHorizontalDragUpdate: (at) =>
                                takes.seek(timeAt(at.localPosition.dx)),
                            child: const Align(
                              alignment: Alignment.bottomCenter,
                              child: Divider(
                                height: 1,
                                color: ChromeColors.line,
                              ),
                            ),
                          ),
                        ),
                        for (final part in resolved.segments)
                          Positioned(
                            left: x(part.start),
                            width: max(2, x(part.end) - x(part.start) - 1),
                            top: part.visit.entry == VisitEntry.back ? 62 : 44,
                            height: 40,
                            child: _VisitBlock(
                              key: ValueKey("take_visit:${part.visit.id}"),
                              part: part,
                              isSelected: takes.selectedVisit == part.visit.id,
                              onTap: () {
                                takes
                                  ..select(visit: part.visit.id)
                                  ..seek(part.start);
                              },
                            ),
                          ),
                        for (final outcome in resolved.visibleOutcomes)
                          if (outcome.output case final at?)
                            Positioned(
                              left:
                                  x(at < Duration.zero ? Duration.zero : at) -
                                  9,
                              top: 112,
                              child: _OutcomeMark(
                                key: ValueKey("take_outcome:${outcome.id}"),
                                outcome: outcome,
                                label: outcome.record.label(takes.deck),
                                isSelected: takes.selectedOutcome == outcome.id,
                                onTap: () {
                                  takes
                                    ..select(outcome: outcome.id)
                                    ..seek(at);
                                },
                              ),
                            ),
                        Positioned(
                          key: const ValueKey("take_playhead"),
                          left: x(takes.playhead) - 1,
                          top: 0,
                          bottom: 0,
                          width: 2,
                          child: const IgnorePointer(
                            child: ColoredBox(color: Color(0xFFE8ECF2)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 2,
                child: Row(
                  children: [
                    _IconAction(
                      name: "take_zoom_out",
                      label: "Zoom out",
                      icon: Icons.zoom_out_rounded,
                      onPressed: _zoom <= 1
                          ? null
                          : () => setState(() => _zoom /= 2),
                    ),
                    _IconAction(
                      name: "take_zoom_in",
                      label: "Zoom in",
                      icon: Icons.zoom_in_rounded,
                      onPressed: _zoom >= 64
                          ? null
                          : () => setState(() => _zoom *= 2),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VisitBlock extends StatelessWidget {
  const _VisitBlock({
    required this.part,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final TakeSegment part;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDetour = part.visit.entry == VisitEntry.back;
    final ink = isDetour ? _detourInk : _takeInk;
    return Tooltip(
      message: "${part.visit.key}, ${part.visit.entry.label}",
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: ink.withValues(alpha: isSelected ? .55 : .22),
            border: Border.all(color: isSelected ? ink : Colors.transparent),
            borderRadius: BorderRadius.circular(5),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.centerLeft,
          child: Text(
            part.visit.key,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: 12.0.chrome(weight: 600),
          ),
        ),
      ),
    );
  }
}

class _OutcomeMark extends StatelessWidget {
  const _OutcomeMark({
    required this.outcome,
    required this.label,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final ResolvedOutcome outcome;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: GestureDetector(
      onTap: onTap,
      child: Icon(
        outcome.corrects == null ? Icons.circle : Icons.undo_rounded,
        size: 18,
        color: isSelected ? ChromeColors.text : _outcomeInk,
      ),
    ),
  );
}
