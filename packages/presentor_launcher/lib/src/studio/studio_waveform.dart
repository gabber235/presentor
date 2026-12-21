part of "studio_timeline_view.dart";

class _SourceView extends StatefulWidget {
  const _SourceView({
    super.key,
    required this.studio,
    required this.placed,
    required this.peaks,
  });
  final StudioController studio;
  final PlacedClip placed;
  final Future<List<double>?> peaks;
  @override
  State<_SourceView> createState() => _SourceViewState();
}

class _SourceViewState extends State<_SourceView> {
  PlacedClip? _base;
  ClipField? _edge;
  double _origin = 0;
  double _scale = 1;
  double? _panOrigin;
  late double _viewStart;
  late double _span;
  late Duration _lastHead;

  double get _full => widget.placed.sound.length.inMicroseconds * 1.2;
  double get _from {
    final original = _base;
    if (original == null || _edge != null) return _viewStart;
    final current = widget.studio.placement ?? widget.placed;
    return _viewStart + (current.from - original.from).inMicroseconds;
  }

  @override
  void initState() {
    super.initState();
    _lastHead = widget.studio.playhead;
    final clip = widget.placed;
    _span = min(_full, max(100000.0, clip.played.inMicroseconds * 1.2));
    _viewStart =
        clip.from.inMicroseconds + (clip.played.inMicroseconds - _span) / 2;
  }

  @override
  void didUpdateWidget(_SourceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final head = widget.studio.playhead;
    if (head == _lastHead) return;
    _lastHead = head;
    if (_base != null || _panOrigin != null) return;
    final clip = widget.placed;
    final cursor = (clip.from + head - clip.start).inMicroseconds;
    if (cursor >= _viewStart && cursor < _viewStart + _span) return;
    final anchor = widget.studio.playing ? .15 : .5;
    _viewStart = _boundedStart(cursor - _span * anchor, _span);
  }

  double _boundedStart(double start, double span) {
    final length = widget.placed.sound.length.inMicroseconds;
    return start.clamp(-span / 10, max(-span / 10, length - span * .9));
  }

  void _navigate({double anchor = .5, double zoom = 1, double pan = 0}) {
    if (_base != null) return;
    final span = (_span / zoom).clamp(min(100000.0, _full), _full).toDouble();
    final start = _from + (_span - span) * anchor + _span * pan;
    setState(() {
      _span = span;
      _viewStart = _boundedStart(start, span);
    });
  }

  void _zoom(double factor) {
    final clip = widget.placed;
    final cursor =
        (clip.from + widget.studio.playhead - clip.start).inMicroseconds;
    final anchor = (cursor - _from) / _span;
    _navigate(anchor: anchor >= 0 && anchor <= 1 ? anchor : .5, zoom: factor);
  }

  @override
  void dispose() {
    if (widget.studio.cancelGesture == _cancel) {
      widget.studio.cancelGesture = null;
    }
    super.dispose();
  }

  void _cancel() {
    if (_panOrigin case final start?) {
      setState(() => _viewStart = start);
      _panOrigin = null;
    }
    _base = null;
    widget.studio.cancelGesture = null;
    widget.studio.preview(null);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.placed;
    final studio = widget.studio;
    final color = switch (p.clip.track) {
      ClipTrack.narration || ClipTrack.voice => const Color(0xFF75DFCA),
      ClipTrack.music => const Color(0xFF98B8FF),
      _ => const Color(0xFFFFBF78),
    };
    final length = max(1, p.sound.length.inMicroseconds);
    return ColoredBox(
      key: const ValueKey("source_view"),
      color: const Color(0xFF14171D),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Row(
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFC4B8FF),
                  ),
                  onPressed: studio.closeWaveform,
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text("Timeline"),
                ),
                Expanded(
                  child: Text(
                    p.sound.name,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 14.0.chrome(weight: 650),
                  ),
                ),
                IconButton(
                  tooltip: "Zoom out of source",
                  icon: const Icon(
                    Icons.remove_rounded,
                    size: 17,
                    color: ChromeColors.text,
                  ),
                  onPressed: () => _zoom(.5),
                ),
                IconButton(
                  tooltip: "Fit source",
                  icon: const Icon(
                    Icons.fit_screen_rounded,
                    size: 17,
                    color: ChromeColors.text,
                  ),
                  onPressed: () => setState(() {
                    _span = _full;
                    _viewStart = -_span / 12;
                  }),
                ),
                IconButton(
                  tooltip: "Zoom into source",
                  icon: const Icon(
                    Icons.add_rounded,
                    size: 17,
                    color: ChromeColors.text,
                  ),
                  onPressed: () => _zoom(2),
                ),
              ],
            ),
            SizedBox(
              height: 28,
              child: LayoutBuilder(
                builder: (context, size) {
                  void seek(double dx) => studio.seek(
                    p.start +
                        (_from + dx / size.maxWidth * _span).microseconds -
                        p.from,
                    sound: false,
                  );
                  return GestureDetector(
                    key: const ValueKey("source_ruler"),
                    behavior: HitTestBehavior.opaque,
                    supportedDevices: _dragDevices,
                    onTapUp: (d) => seek(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
                    child: ClipRect(
                      child: CustomPaint(
                        size: Size(size.maxWidth, 28),
                        painter: _RulerPainter(
                          perSecond: size.maxWidth * 1000000 / _span,
                          scroll: size.maxWidth * _from / _span,
                          end: length / 1000000,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, size) {
                  final width = size.maxWidth;
                  final from = _from;
                  final span = _span;
                  double x(Duration t) =>
                      (t.inMicroseconds - from) / span * width;
                  final left = x(p.from);
                  final right = x(p.from + p.played);
                  final cursor = x(p.from + studio.playhead - p.start);
                  return Listener(
                    onPointerSignal: (event) {
                      if (event is! PointerScrollEvent) return;
                      final delta = event.scrollDelta;
                      final zoom =
                          HardwareKeyboard.instance.isMetaPressed ||
                          HardwareKeyboard.instance.isControlPressed;
                      _navigate(
                        anchor: event.localPosition.dx / width,
                        zoom: zoom ? pow(1.002, -delta.dy).toDouble() : 1,
                        pan: zoom
                            ? 0
                            : (delta.dx != 0 ? delta.dx : delta.dy) / width,
                      );
                    },
                    onPointerPanZoomStart: (_) => _scale = 1,
                    onPointerPanZoomUpdate: (event) {
                      _navigate(
                        anchor: event.localPosition.dx / width,
                        zoom: event.scale / _scale,
                        pan: -event.panDelta.dx / width,
                      );
                      _scale = event.scale;
                    },
                    onPointerCancel: (_) => _cancel(),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => studio.seek(
                        p.start +
                            (from + d.localPosition.dx / width * span)
                                .microseconds -
                            p.from,
                        sound: false,
                      ),
                      dragStartBehavior: DragStartBehavior.down,
                      supportedDevices: _dragDevices,
                      onHorizontalDragStart: (d) {
                        studio.cancelGesture = _cancel;
                        _origin = d.globalPosition.dx;
                        final pos = d.localPosition.dx;
                        final nearLeft = (pos - left).abs();
                        final nearRight = (pos - right).abs();
                        _edge = min(nearLeft, nearRight) > 10
                            ? null
                            : nearLeft <= nearRight
                            ? ClipField.cutIn
                            : ClipField.cutOut;
                        if (_edge == null && (pos < left || pos > right)) {
                          _panOrigin = from;
                          return;
                        }
                        _base = p;
                      },
                      onHorizontalDragUpdate: (d) {
                        if (_panOrigin case final start?) {
                          final shift =
                              (d.globalPosition.dx - _origin) / width * span;
                          setState(
                            () =>
                                _viewStart = _boundedStart(start - shift, span),
                          );
                          return;
                        }
                        final original = _base;
                        if (original == null) return;
                        final delta =
                            ((d.globalPosition.dx - _origin) / width * span)
                                .microseconds;
                        studio.preview(
                          delta == Duration.zero
                              ? null
                              : studio.sourceEdit(
                                  original,
                                  _edge == null ? -delta : delta,
                                  _edge,
                                ),
                        );
                      },
                      onHorizontalDragEnd: (_) {
                        studio.cancelGesture = null;
                        _viewStart = _from;
                        _base = null;
                        _panOrigin = null;
                        studio.commitPreview();
                      },
                      onHorizontalDragCancel: _cancel,
                      child: Stack(
                        children: [
                          Positioned(
                            left: x(Duration.zero),
                            width: width * length / span,
                            top: 0,
                            bottom: 0,
                            child: FutureBuilder(
                              future: widget.peaks,
                              builder: (context, snapshot) => CustomPaint(
                                painter: _WavePainter(
                                  color: color,
                                  peaks: snapshot.data ?? const [],
                                  from: 0,
                                  to: 1,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            width: max(0, left),
                            top: 0,
                            bottom: 0,
                            child: const ColoredBox(color: Color(0xAE121622)),
                          ),
                          Positioned(
                            left: min(right, width),
                            right: 0,
                            top: 0,
                            bottom: 0,
                            child: const ColoredBox(color: Color(0xAE121622)),
                          ),
                          Positioned(
                            left: left,
                            width: max(0, right - left),
                            top: 0,
                            bottom: 0,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(color: color),
                                ),
                              ),
                            ),
                          ),
                          for (final at in [left, right])
                            Positioned(
                              key: ValueKey(
                                at == left ? "source_in" : "source_out",
                              ),
                              left: at - 6,
                              width: 12,
                              top: 0,
                              bottom: 0,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeLeftRight,
                                child: ColoredBox(
                                  color: color.withValues(alpha: .28),
                                  child: Center(
                                    child: ColoredBox(
                                      color: color,
                                      child: const SizedBox(
                                        width: 2,
                                        height: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (cursor >= left && cursor <= right)
                            Positioned(
                              key: const ValueKey("source_cursor"),
                              left: cursor,
                              width: 2,
                              top: 0,
                              bottom: 0,
                              child: const ColoredBox(color: Color(0xFFFA8177)),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(studioTime(p.from), style: 12.0.chrome(color: color)),
                Expanded(
                  child: Text(
                    "Drag edges to trim   ·   Drag inside to slip   ·   ${studioTime(p.played)}",
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 12.0.chrome(color: ChromeColors.muted),
                  ),
                ),
                Text(
                  studioTime(p.from + p.played),
                  style: 12.0.chrome(color: color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
