part of "studio_screen.dart";

const _takeInk = Color(0xFFB9AFFF);
const _detourInk = Color(0xFFE8B45E);
const _outcomeInk = Color(0xFF6BD6A8);
const _problemInk = Color(0xFFFF9C8A);

/// The recorded performances of a talk: their list, and the open one with
/// its slides, its visits in the order they were performed and its edits.
class _TakeWorkspace extends StatefulWidget {
  const _TakeWorkspace({
    required this.studio,
    required this.takes,
    required this.onPerform,
    required this.onFilm,
    required this.onLeaveField,
  });

  final StudioController studio;
  final StudioTakes takes;
  final VoidCallback? onPerform;
  final VoidCallback? onFilm;
  final VoidCallback onLeaveField;

  @override
  State<_TakeWorkspace> createState() => _TakeWorkspaceState();
}

class _TakeWorkspaceState extends State<_TakeWorkspace>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Brightness _brightness = Brightness.light;

  StudioTakes get _takes => widget.takes;

  @override
  void initState() {
    super.initState();
    _takes.addListener(_changed);
  }

  @override
  void dispose() {
    _takes.removeListener(_changed);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _brightness = Theme.of(context).brightness;
    _drawPreview();
  }

  /// Has the archived code draw in the theme of this screen, once this frame
  /// is built.
  void _drawPreview() {
    final preview = _takes.preview;
    if (preview == null || preview.brightness == _brightness) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takes.preview?.drawIn(_brightness);
    });
  }

  void _tick(Duration elapsed) {
    final step = elapsed - _last;
    _last = elapsed;
    _takes.advance(step);
  }

  void _changed() {
    final ticking = _takes.playing && !_takes.preparing;
    if (ticking && !_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    }
    if (!ticking && _ticker.isActive) _ticker.stop();
    _drawPreview();
    setState(() {});
  }

  Future<void> _remove(TakeEntry entry) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => _TakeDialog(
        title: "Remove this performance?",
        text:
            "The recording and its edits are deleted from this computer. This "
            "cannot be undone.",
        actions: [
          _ChromeButton(
            label: "Keep it",
            onPressed: () => Navigator.of(context).pop(false),
          ),
          _ChromeButton(
            key: const ValueKey("take_remove_confirm"),
            label: "Remove",
            on: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (remove ?? false) await _takes.remove(entry.id);
    widget.onLeaveField();
  }

  @override
  Widget build(BuildContext context) {
    final open = _takes.opened != null;
    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 1060;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide || !open)
              SizedBox(
                width: open ? 250 : min(420, size.maxWidth),
                child: _TakeList(
                  takes: _takes,
                  onPerform: widget.onPerform,
                  onRemove: _remove,
                ),
              ),
            if (open) ...[
              const VerticalDivider(width: 1, color: ChromeColors.line),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _TakeSlideView(takes: _takes)),
                    _TakeTransport(takes: _takes),
                    SizedBox(height: 170, child: _TakeTimeline(takes: _takes)),
                  ],
                ),
              ),
              const VerticalDivider(width: 1, color: ChromeColors.line),
              SizedBox(
                width: min(290, size.maxWidth * .4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!wide ||
                        widget.onFilm != null ||
                        _takes.resolved.visibleOutcomes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          runSpacing: 6,
                          children: [
                            if (_takes.resolved.visibleOutcomes.isNotEmpty)
                              _ChromeButton(
                                key: const ValueKey("take_browse"),
                                label: "Outcomes",
                                icon: Icons.search_rounded,
                                onPressed: () {
                                  if (_takes.playing) _takes.togglePlay();
                                  unawaited(
                                    showDialog<void>(
                                      context: context,
                                      builder: (_) => _OutcomeBrowser(_takes),
                                    ),
                                  );
                                },
                              ),
                            if (!wide)
                              _ChromeButton(
                                label: "All performances",
                                onPressed: () => unawaited(_takes.close()),
                              ),
                            if (widget.onFilm case final film?)
                              _ChromeButton(
                                key: const ValueKey("take_film"),
                                label: "Export film",
                                icon: Icons.movie_outlined,
                                on: true,
                                onPressed: film,
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: _TakeInspector(
                        studio: widget.studio,
                        takes: _takes,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (wide)
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Text(
                      "Record a run of your talk to replay it, trim it and "
                      "export it as a film. It stays on this computer.",
                      textAlign: TextAlign.center,
                      style: 15.0.chrome(color: ChromeColors.muted),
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

class _TakeSlideView extends StatelessWidget {
  const _TakeSlideView({required this.takes, this.preview});

  final StudioTakes takes;
  final ResolvedTake? preview;

  @override
  Widget build(BuildContext context) {
    final size = takes.deck.canvasSize;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: AspectRatio(
          aspectRatio: size.width / size.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: ChromeColors.line),
            ),
            child: ClipRect(
              child: FittedBox(
                child: TakePicture(takes: takes, draft: preview),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on VisitEntry {
  String get label => switch (this) {
    VisitEntry.start => "where the performance started",
    VisitEntry.next => "reached with next",
    VisitEntry.back => "looked at again",
    VisitEntry.resume => "gone on with",
    VisitEntry.restart => "started anew",
    VisitEntry.jump => "jumped to",
    VisitEntry.reload => "shown again after the talk changed",
  };
}

class _TakeDialog extends StatelessWidget {
  const _TakeDialog({
    required this.title,
    required this.text,
    required this.actions,
    this.child,
  });

  final String title;
  final String text;
  final List<Widget> actions;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    child: ChromeSurface(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: 17.0.chrome(weight: 650)),
                const SizedBox(height: 10),
                Text(text, style: 14.0.chrome(color: ChromeColors.muted)),
                ?child,
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 8, children: actions),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
