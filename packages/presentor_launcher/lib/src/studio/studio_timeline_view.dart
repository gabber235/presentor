import "dart:async";
import "dart:math";

import "package:desktop_drop/desktop_drop.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/clock_reading.dart";
import "package:presentor_launcher/src/studio/code_sound.dart";
import "package:presentor_launcher/src/studio/studio_as_saved.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_browser.dart"
    show BrowserTrack;
import "package:presentor_launcher/src/studio/studio_clip_menu.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_sound_chooser.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio/studio_watch.dart";
import "package:presentor_launcher/src/studio/studio_wave_painter.dart";

part "studio_control_blocks.dart";
part "studio_drop.dart";
part "studio_timed_block.dart";
part "studio_timeline_blocks.dart";
part "studio_timeline_gestures.dart";
part "studio_timeline_layout.dart";
part "studio_timeline_tracks.dart";
part "studio_transport.dart";
part "studio_waveform.dart";

const _dragDevices = {
  PointerDeviceKind.mouse,
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
};

/// The tracks of the timeline, each with the height one of its rows starts
/// at.
enum _Track {
  notes("Notes", 20),
  stages("Stages", 26),
  beats("Beats", 22),
  controls("Controls", 20),
  voice("Voice", 58, {
    ClipTrack.voice,
    ClipTrack.narration,
  }, "What you say: record it on a stage, or drop a recording here"),
  sounds("Sounds", 54, {
    ClipTrack.sound,
    ClipTrack.pick,
  }, "Effects on a beat or a stage: drop one here"),
  music("Music", 50, {
    ClipTrack.music,
  }, "Music under the talk: drop a piece here");

  const _Track(
    this.label,
    this.height, [
    this.clips = const {},
    this.purpose = "",
  ]);

  final String label;
  final double height;

  /// The clip tracks whose clips it shows.
  final Set<ClipTrack> clips;

  /// What it is for, said while it is empty.
  final String purpose;

  /// Whether it stays below the ruler while the tracks under it scroll.
  bool get pinned => clips.isEmpty;
}

/// What the fingers or the wheel do until they rest: move along the time,
/// along the tracks, or zoom.
enum _Scrolls { time, tracks, zoom }

class _LaneLabel extends StatelessWidget {
  const _LaneLabel(this.studio, this.track, this.name);

  final StudioController studio;
  final _Track track;
  final String name;

  Future<void> _menu(
    BuildContext context,
    Offset point,
    StudioAudioLane lane,
  ) async {
    final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final action = await showMenu<VoidCallback>(
      context: context,
      color: const Color(0xFF22262F),
      position: RelativeRect.fromRect(
        box.globalToLocal(point) & Size.zero,
        Offset.zero & box.size,
      ),
      items: [
        for (final (label, run) in <(String, VoidCallback)>[
          (
            studio.soloLane == lane ? "Stop solo" : "Solo ${track.label}",
            () => studio.toggleMonitor(lane, solo: true),
          ),
          if (studio.soloLane != lane)
            (
              studio.monitors(lane)
                  ? "Mute ${track.label}"
                  : "Unmute ${track.label}",
              () => studio.toggleMonitor(lane),
            ),
          ("Hear all tracks", studio.resetMonitor),
        ])
          PopupMenuItem(
            value: run,
            height: 34,
            child: Text(label, style: 13.0.chrome()),
          ),
      ],
    );
    if (context.mounted) action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: 12.0.chrome(color: track.tint),
    );
    if (track.clips.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Align(alignment: Alignment.centerLeft, child: label),
      );
    }
    final lane = StudioAudioLane.of(track.clips.first);
    final heard = studio.monitors(lane);
    final solo = studio.soloLane == lane;
    final modifier = Theme.of(context).platform == TargetPlatform.macOS
        ? "Option"
        : "Alt";
    return Tooltip(
      message: solo
          ? "Stop solo"
          : "${heard ? "Mute" : "Unmute"} ${track.label} in preview · $modifier + click to solo",
      child: InkWell(
        key: ValueKey("monitor:${track.label}"),
        onSecondaryTapDown: (details) =>
            unawaited(_menu(context, details.globalPosition, lane)),
        onTap: () => studio.toggleMonitor(
          lane,
          solo: HardwareKeyboard.instance.isAltPressed,
        ),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 7),
          child: Row(
            children: [
              Expanded(child: label),
              Icon(
                solo
                    ? Icons.headphones_rounded
                    : heard
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                size: 14,
                color: solo || !heard
                    ? track.tint
                    : ChromeColors.muted.withValues(alpha: .65),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkLine extends CustomPainter {
  const _LinkLine(this.from, this.to);
  final Offset from;
  final Offset to;
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0xB0FFBF78)
      ..strokeWidth = 1;
    canvas
      ..drawLine(from, Offset(from.dx, to.dy), line)
      ..drawLine(Offset(from.dx, to.dy), to, line)
      ..drawLine(Offset(from.dx, to.dy - 4), Offset(from.dx, to.dy + 4), line)
      ..drawPath(
        Path()
          ..moveTo(from.dx - 4, from.dy)
          ..lineTo(from.dx, from.dy - 4)
          ..lineTo(from.dx + 4, from.dy)
          ..lineTo(from.dx, from.dy + 4)
          ..close(),
        line..color = StudioColors.problem,
      );
  }

  @override
  bool shouldRepaint(_LinkLine oldDelegate) =>
      from != oldDelegate.from || to != oldDelegate.to;
}

/// The continuous talk timeline with playback controls above the tracks.
class StudioTimelineView extends StatefulWidget {
  /// Keeps playback available even when the tracks are hidden.
  const StudioTimelineView({
    super.key,
    required this.studio,
    required this.height,
    required this.clockFocus,
    required this.visible,
  });

  /// Requests precise time entry from the keyboard.
  final FocusNode clockFocus;

  /// Height of the track area when expanded.
  final double height;

  /// Whether the tracks are expanded.
  final bool visible;

  /// The single playback clock and edit session for this talk.
  final StudioController studio;

  /// Where on the screen the part from [start] to [end] is on the timeline
  /// with [key], or null while it is hidden.
  static Offset? pointAt(GlobalKey key, Duration start, Duration end) =>
      switch (key.currentState) {
        final _TimelineViewState view => view.pointAt(start, end),
        _ => null,
      };

  @override
  State<StudioTimelineView> createState() => _TimelineViewState();
}

/// The rows of a track: its clips and the sounds that have nothing to play,
/// each with the row it is on.
typedef _RowLayout = ({
  int count,
  List<(PlacedClip, int)> items,
  List<(SilentHit, int)> silent,
  List<(CodeSound, int)> code,
});

class _TimelineViewState extends State<StudioTimelineView>
    with SingleTickerProviderStateMixin {
  static const _labels = 84.0;
  static const _ruler = 34.0;
  static const _gap = 4.0;
  static const _rowGap = 3.0;
  Duration? _anchor;
  Duration? _lastPlayhead;
  bool _fitted = false;
  bool _zoomed = false;
  bool _manualPan = false;

  double _perSecond = 80;
  double _scroll = 0;
  double _width = 0;
  final _source = GlobalKey<_SourceViewState>();

  StudioController get _studio => widget.studio;

  /// Where on the screen the part from [start] to [end] is, or as much of it
  /// as is in sight: the middle of it at the top of the ruler. Null while
  /// the timeline is hidden.
  Offset? pointAt(Duration start, Duration end) {
    final box = _surface.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final left = _x(start).clamp(0.0, _width);
    final right = _x(end).clamp(0.0, _width);
    return box.localToGlobal(Offset(_labels + (left + right) / 2, 0));
  }

  Duration _time(double x) => ((x + _scroll) / _perSecond).seconds;

  double _wide(Duration length) => length.inMicroseconds / 1000000 * _perSecond;

  Duration _span(double dx) => (dx / _perSecond).seconds;

  static const _edgeZone = 32.0;
  static const _edgeRows = 20.0;
  static const _edgeSlop = 8.0;
  static const _edgeSpeed = 600.0;
  Ticker? _edgeTicker;
  Duration _edgeLast = Duration.zero;
  double _edgeRate = 0;
  double _edgeRowRate = 0;
  double? _edgeLimit;
  VoidCallback? _edgeReplay;

  ({Duration start, Duration end})? _rangeBefore;
  bool _rangeLoop = false;
  bool _rangePlaying = false;
  Duration _rangePlayhead = Duration.zero;
  ({bool fitted, bool zoomed, double scroll}) _rangeView = (
    fitted: false,
    zoomed: false,
    scroll: 0,
  );
  Offset _rangeFrom = Offset.zero;
  Offset _rangeAt = Offset.zero;
  bool _rangeMoved = false;

  bool? _adjustStart;
  double _grabOffset = 0;

  bool _scrubbing = false;

  void _stopScrub() {
    _scrubbing = false;
    _edge(null);
    if (_studio.cancelGesture == _stopScrub) _studio.cancelGesture = null;
  }

  void _rangeCancel() {
    if (_anchor == null) return;
    _rangeStop();
    if (!_rangeMoved) return;
    _studio.restoreRange(
      _rangeBefore,
      _rangePlayhead,
      loop: _rangeLoop,
      play: _rangePlaying,
    );
    if (!mounted) return;
    _redraw(() {
      _fitted = _rangeView.fitted;
      _zoomed = _rangeView.zoomed && _rangeBefore != null;
      _scroll = _rangeView.scroll;
    });
  }

  void _boxCancel() {
    final had = _box?.had;
    if (had == null) return;
    _boxEnd();
    _studio.selectPlacements(had);
  }

  @override
  void dispose() {
    if (_studio.cancelGesture == _rangeCancel) _studio.cancelGesture = null;
    if (_studio.cancelGesture == _stopScrub) _studio.cancelGesture = null;
    if (_studio.cancelGesture == _boxCancel) _studio.cancelGesture = null;
    _edgeTicker?.dispose();
    _edgeTicker = null;
    _beatRows.dispose();
    super.dispose();
  }

  double _gestureScale = 1;

  final _heights = <_Track, double>{};

  /// How many rows of beats show, part of one while they open or close.
  late final _beatRows = AnimationController.unbounded(vsync: this, value: 1)
    ..addListener(() => setState(() {}));
  int _beatRowsTo = 1;

  StudioTimeline? _beatTimeline;
  Map<String, int> _beatRowsByKey = const {};

  double _rowScroll = 0;
  double _mostRowScroll = 0;
  double _pinnedEnd = 0;
  double _panel = 0;
  StudioItem? _revealed;

  /// The least width of a note, so its number fits.
  static const _noteWidth = 30.0;

  /// The most room the words of a note on a moment take beside it.
  static const _noteRoom = 200.0;

  /// The blocks of the controls, with the row each of them has.
  var _spans = const <_SpanPlace>[];
  var _spanRows = const <(StudioControl, int), int>{};
  var _controlTracks = const <ControlTrack>[];

  /// The notes on each row, none over another.
  var _noteRows = const <List<PlacedNote>>[];

  /// How tall one row of [track] is, which the presenter may change.
  double _rowHeight(_Track track) => _heights[track] ?? track.height;

  _Scrolls? _scrolls;
  Duration _scrolledAt = Duration.zero;

  static bool get _zoomKey =>
      HardwareKeyboard.instance.isMetaPressed ||
      HardwareKeyboard.instance.isControlPressed;

  /// Gives the keys to the studio around the timeline, away from a sound list
  /// or text field that had them.
  void _takeKeys() =>
      Focus.maybeOf(context, createDependency: false)?.requestFocus();

  @override
  Widget build(BuildContext context) {
    if (_studio.range == null) _zoomed = false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioWatch(
          shows: (
            _studio,
            (_studio.playhead, _studio.waveform, _studio.range),
            (_studio.playing, _studio.preparingAudio, _studio.listening),
            (_studio.looping, _studio.snapping),
            (_zoomed, widget.visible, widget.clockFocus),
          ),
          builder: () => _Transport(
            clockFocus: widget.clockFocus,
            studio: _studio,
            zoomed: _zoomed,
            visible: widget.visible,
            onZoom: _zoom,
            onFit: _studio.waveform == null
                ? _fit
                : () => _source.currentState?._fit(),
            onRange: () => _fit(range: true),
          ),
        ),
        if (widget.visible || _studio.waveform != null)
          SizedBox(
            height: widget.height,
            child: AsSaved(
              studio: _studio,
              child: Listener(
                onPointerDown: (_) => _takeKeys(),
                child: switch (_studio.waveform) {
                  final p? => _SourceView(
                    key: _source,
                    studio: _studio,
                    placed: p,
                    peaks: _studio.waveformPeaks(p),
                  ),
                  null => _acceptAudio(_withSlide()),
                },
              ),
            ),
          ),
      ],
    );
  }

  _Landing? _ghost;

  final _surface = GlobalKey();
  final _bands = <_Track, Rect>{};
  StudioTarget? _hover;
  Offset? _pointer;

  /// Whether [global] lies on the stages or beats, which hold no clips, so a
  /// clip dragged there can only mean to follow one of them.
  bool _overCues(Offset global) {
    final box = _surface.currentContext?.findRenderObject() as RenderBox?;
    final track = box == null ? null : _trackAt(box.globalToLocal(global));
    return track == _Track.stages || track == _Track.beats;
  }

  /// Where a box over the tracks started, in the time and the rows scrolled
  /// so far, and what was selected before it.
  ({Offset from, List<PlacedClip> had})? _box;
  Offset _boxFrom = Offset.zero;
  Offset _boxAt = Offset.zero;

  /// How long a sound that has nothing to play is drawn.
  static final _silentLength = 600.ms;

  StudioTimeline? _packedTimeline;
  final _packed = <_Track, _RowLayout>{};

  /// The first row that is free at [start], taken until [end]. [ends] holds
  /// when each row is free again.
  static int _freeRow(List<Duration> ends, Duration start, Duration end) {
    final free = ends.indexWhere((taken) => taken <= start);
    if (free < 0) {
      ends.add(end);
      return ends.length - 1;
    }
    ends[free] = end;
    return free;
  }

  void _redraw(VoidCallback change) => setState(change);
}

/// Drags out a range with the right mouse button. It takes over only once
/// the pointer clearly moved, so a right click still opens a menu.
class _RangeDrag extends HorizontalDragGestureRecognizer {
  _RangeDrag()
    : super(
        supportedDevices: _dragDevices,
        allowedButtonsFilter: (buttons) => buttons == kSecondaryButton,
      );

  static const _slop = 4.0;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) => globalDistanceMoved.abs() > _slop;
}

/// The bottom of a track's label, dragged to make its rows taller; a double
/// tap puts them back.
class _RowGrip extends StatelessWidget {
  const _RowGrip({required this.onDrag, required this.onReset, super.key});

  final ValueChanged<double> onDrag;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeUpDown,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      supportedDevices: _dragDevices,
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragUpdate: (details) => onDrag(details.delta.dy),
      onDoubleTap: onReset,
      child: const Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ChromeColors.line,
            borderRadius: BorderRadius.all(Radius.circular(1)),
          ),
          child: SizedBox(width: 22, height: 2),
        ),
      ),
    ),
  );
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter({
    required this.perSecond,
    required this.scroll,
    this.end,
  });

  final double? end;

  final double perSecond;
  final double scroll;

  @override
  void paint(Canvas canvas, Size size) {
    final step = [
      0.001,
      0.005,
      0.01,
      0.05,
      0.1,
      0.5,
      1,
      5,
      10,
      30,
      60,
      300,
    ].firstWhere((seconds) => seconds * perSecond >= 60, orElse: () => 600);
    final line = Paint()..color = ChromeColors.line;
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      line,
    );
    final first = max(0, (scroll / perSecond / step).floor());
    for (var index = first; ; index++) {
      final seconds = index * step;
      final x = seconds * perSecond - scroll;
      if (x > size.width || (end != null && seconds > end!)) break;
      for (var tick = 1; tick < 5; tick++) {
        if (end != null && seconds + step * tick / 5 > end!) break;
        final minor = x + step * perSecond * tick / 5;
        canvas.drawLine(
          Offset(minor, size.height - 4),
          Offset(minor, size.height),
          line,
        );
      }
      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), line);
      if (x < 0 || x + (step >= 1 ? 34 : 56) > size.width) continue;
      TextPainter(
          text: TextSpan(
            text: step >= 1
                ? studioTime(seconds.seconds).split(".").first
                : studioTime(seconds.seconds),
            style: 10.0.chrome(color: ChromeColors.muted),
          ),
          textDirection: TextDirection.ltr,
        )
        ..layout()
        ..paint(canvas, Offset(x + 3, 9))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_RulerPainter oldDelegate) =>
      oldDelegate.perSecond != perSecond ||
      oldDelegate.scroll != scroll ||
      oldDelegate.end != end;
}
