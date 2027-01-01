import "dart:async";
import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/opening/stored_picture.dart";

const _settleTime = Duration(seconds: 2);

/// The widest a still of a stage is captured, in logical pixels: twice the
/// stage row thumbnails, so they stay sharp without holding full size images.
const _stageStillWidth = 320.0;

/// How many dots wide the picture a talk opens with is read for its cover.
const _coverWidth = 1280;

/// What the launcher shows about a deck besides its slides.
extension DeckDetails on Deck {
  /// The subtitle of the splash screen this deck opens with, if any.
  String? get subtitle => switch (slides.firstOrNull) {
    SplashScreenSlide(:final subtitle) => subtitle,
    _ => null,
  };

  /// The number of slides in words, such as "8 slides".
  String get slideCountLabel =>
      slides.length == 1 ? "1 slide" : "${slides.length} slides";
}

/// A slide of a deck, by index.
typedef DeckSlide = (Deck deck, int slide);

/// A still of a slide at a stage, or with every build shown when the stage
/// is `null`.
typedef SlideStill = (Deck deck, int slide, int? stage);

/// Still images of slides and their stages, how many stages each slide has,
/// and which slides are being built live right now.
///
/// Slides may hold global keys, so like in a presentation one slide must
/// never be built twice at the same time, whatever stage it shows. A widget
/// that wants to build a slide live first [claim]s it and [release]s it when
/// done; everyone else shows the still or waits for it. Listeners hear about
/// new stills, stage counts and released slides. The owner disposes the
/// images with [dispose].
class SlideStills extends ChangeNotifier {
  /// Creates an empty set of stills. The cover of a talk in [openings] shows
  /// the picture it opened with the last time.
  SlideStills({this.openings = const {}});

  /// The picture each talk with 3D opens with.
  final Map<Deck, StoredPicture> openings;
  final _openings = <Deck, Future<Uint8List?>>{};

  final _images = <SlideStill, ui.Image>{};
  final _stageCounts = <DeckSlide, int>{};
  final _live = <DeckSlide>{};
  var _disposed = false;

  /// The still of [still], or `null` when none was captured yet.
  ui.Image? operator [](SlideStill still) => _images[_shared(still)];

  /// Stores [image] as the still of [still], disposing any older one.
  void operator []=(SlideStill still, ui.Image image) {
    final key = _shared(still);
    _images[key]?.dispose();
    _images[key] = image;
    _notifyLater();
  }

  /// The picture [deck] opened with the last time, as a PNG file. Null for a
  /// talk that keeps none, and it gives null for one that never opened.
  Future<Uint8List?>? openingOf(Deck deck) => switch (openings[deck]) {
    null => null,
    final picture => _openings[deck] ??= picture.glance(),
  };

  /// How many stages [slide] has, once a thumbnail has played it through.
  int? stageCount(DeckSlide slide) => _stageCounts[slide];

  /// Records that [slide] has [count] stages, once a thumbnail played it through.
  void recordStageCount(DeckSlide slide, int count) {
    if (_stageCounts[slide] == count) return;
    _stageCounts[slide] = count;
    _notifyLater();
  }

  /// The last stage shows every build, so it shares the still of the slide.
  SlideStill _shared(SlideStill still) {
    final (deck, slide, stage) = still;
    if (stage == null) return still;
    final count = _stageCounts[(deck, slide)];
    if (count == null || stage < count - 1) return still;
    return (deck, slide, null);
  }

  /// Reserves [slide] to be built live. Returns false when it already is.
  bool claim(DeckSlide slide) => _live.add(slide);

  /// Frees [slide] after the current frame, once its live build has left the
  /// tree, so the next thumbnail builds it in a later frame and the global
  /// keys inside the slide never belong to two elements at once.
  void release(DeckSlide slide) {
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (_live.remove(slide)) _notifyLater();
      })
      ..scheduleFrame();
  }

  void _notifyLater() => scheduleMicrotask(() {
    if (!_disposed) notifyListeners();
  });

  @override
  void dispose() {
    _disposed = true;
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    super.dispose();
  }
}

/// Slide [slide] of [deck] at [stage], or at its last stage with every build
/// shown when [stage] is `null`, laid out at the deck's canvas size and
/// scaled to fit a 16:9 box.
///
/// Unless [live] is set, the slide is shown live only until it settles, then
/// captured into [stills] and unmounted, so videos and other running
/// content stop using the CPU. A [live] thumbnail keeps the slide running and
/// still contributes its image to [stills]. Once settled, it also captures
/// the stills of the other stages of its slide that [stills] lacks, one
/// after another, while showing a still of itself on top; a thumbnail of a
/// stage that is not [live] only ever shows that still. While another
/// thumbnail builds
/// the same slide, this one shows the still, or a blank slide until the still
/// is ready. A slide that hosts a native view (a web view or a video) is
/// never rendered here; it and any slide that fails to build or capture show
/// a cover instead. So does one that leaves something out for a list of talks
/// ([DrawnFor.glance]). The cover of the first slide is the picture the talk
/// opened with the last time ([SlideStills.openingOf]); any other shows the
/// deck title.
class SlideThumbnail extends StatefulWidget {
  /// Creates a thumbnail of [slide] of [deck].
  const SlideThumbnail({
    required this.deck,
    required this.stills,
    this.slide = 0,
    this.stage,
    this.live = false,
    super.key,
  });

  /// The deck the slide belongs to.
  final Deck deck;

  /// Shared stills, so each slide is built live only once.
  final SlideStills stills;

  /// The index of the slide to show.
  final int slide;

  /// The stage to show, or `null` for the slide with every build shown.
  final int? stage;

  /// Whether to build the slide live and play its stages, instead of only showing a still.
  final bool live;

  @override
  State<SlideThumbnail> createState() => _SlideThumbnailState();
}

class _SlideThumbnailState extends State<SlideThumbnail> {
  final _boundary = GlobalKey();
  Timer? _settle;

  /// Looks again whether the slide is ready, which it may never paint.
  Timer? _readyCheck;
  ReadyWait? _readyWait;
  var _building = false;
  var _failed = false;

  /// Whether the cover hides the slide, which is only built still to learn how
  /// many stages it has.
  var _isCovered = false;

  /// Receives the next image of the boundary, while one is asked for.
  ValueChanged<ui.Image>? _onImage;
  var _imageWidth = double.infinity;

  /// The stage the live slide is settled at. Differs from the widget's stage
  /// only while the stills of other stages are captured.
  late int? _settledStage = widget.stage;

  /// What a live thumbnail shows on top of the slide while it captures the
  /// stills of other stages, taken at its own size so it stays sharp.
  ui.Image? _frozen;

  DeckSlide get _slide => (widget.deck, widget.slide);
  SlideStill get _still => (widget.deck, widget.slide, widget.stage);

  @override
  void initState() {
    super.initState();
    widget.stills.addListener(_onStillsChanged);
    _startBuilding();
  }

  @override
  void dispose() {
    widget.stills.removeListener(_onStillsChanged);
    _stopBuilding();
    _frozen?.dispose();
    super.dispose();
  }

  void _onStillsChanged() {
    if (!mounted || _building || _failed) return;
    setState(_startBuilding);
  }

  /// Builds the slide live when no still is needed from elsewhere and no
  /// other thumbnail is building it. A thumbnail of a stage waits for the
  /// live thumbnail of its slide to capture the still instead.
  void _startBuilding() {
    final hasStill = widget.stills[_still] != null;
    if (!widget.live && (hasStill || widget.stage != null)) return;
    if (!widget.stills.claim(_slide)) return;
    _building = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _coverWhatIsMissing());
    _settle = Timer(
      _settleTime,
      () => hasStill ? _captureStages() : _capture(_storeStill),
    );
  }

  void _stopBuilding() {
    _settle?.cancel();
    _readyCheck?.cancel();
    if (!_building) return;
    _building = false;
    widget.stills.release(_slide);
  }

  void _storeStill(ui.Image image) {
    widget.stills[_still] = image;
    if (!widget.live) return setState(_stopBuilding);
    _captureStages();
  }

  /// Starts capturing the stills of the other stages of a live slide, after
  /// freezing the preview on an image of the slide as it is now.
  void _captureStages() {
    if (!mounted || !_building || !widget.live || _missingStage == null) {
      return;
    }
    _capture((image) {
      setState(() => _frozen = image);
      _settleNextMissingStage();
    });
  }

  void _unfreeze() {
    final frozen = _frozen;
    setState(() => _frozen = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => frozen?.dispose());
  }

  /// The first stage of this slide without a still, if the stage count is
  /// known.
  int? get _missingStage {
    final count = widget.stills.stageCount(_slide);
    if (count == null) return null;
    for (var stage = 0; stage < count; stage++) {
      if (widget.stills[(widget.deck, widget.slide, stage)] == null) {
        return stage;
      }
    }
    return null;
  }

  /// Settles the live slide at the next stage that lacks a still, or back at
  /// the shown stage once every stage has one.
  void _settleNextMissingStage() {
    final next = _missingStage ?? widget.stage;
    if (next == _settledStage && next == widget.stage) return _unfreeze();
    setState(() => _settledStage = next);
  }

  /// Records the number of stages, starts the stage captures when it is
  /// learned after the settle time, and captures the stage the slide just
  /// settled at once the next frame has painted it.
  void _onSettled(int? stageCount) {
    if (stageCount != null) widget.stills.recordStageCount(_slide, stageCount);
    if (!mounted) return;
    if (_isCovered) {
      if (stageCount != null) _showCover();
      return;
    }
    if (_frozen == null) {
      final settleTimePassed = !(_settle?.isActive ?? true);
      if (stageCount != null && settleTimePassed && _onImage == null) {
        _captureStages();
      }
      return;
    }
    final stage = _settledStage;
    if (stage == widget.stage) return _unfreeze();
    WidgetsBinding.instance
      ..addPostFrameCallback(
        (_) => _capture(maxWidth: _stageStillWidth, (image) {
          widget.stills[(widget.deck, widget.slide, stage)] = image;
          _settleNextMissingStage();
        }),
      )
      ..scheduleFrame();
  }

  /// Shows the cover instead of a slide that never shows here as it is.
  void _coverWhatIsMissing() {
    final slide = _boundary.currentContext;
    if (!mounted || slide is! Element) return;
    if (slide.hostsNativeView) return _showCover();
    if (slide.findRenderObject()?.readyError == null) return;
    if (widget.stills.stageCount(_slide) != null) return _showCover();
    _settle?.cancel();
    setState(() => _isCovered = true);
  }

  void _showCover() => setState(() {
    _stopBuilding();
    _failed = true;
  });

  /// Asks for the image once the slide has settled. It is taken as soon as
  /// the boundary holds a freshly painted layer, which may be much later for
  /// a thumbnail that is laid out but scrolled out of view, because those
  /// are not painted.
  ///
  /// [onImage] receives the image, at most [maxWidth] logical pixels wide,
  /// and owns it from then on.
  void _capture(
    ValueChanged<ui.Image> onImage, {
    double maxWidth = double.infinity,
  }) {
    if (!mounted || !_building) return;
    _onImage = onImage;
    _imageWidth = maxWidth;
    _readyWait = null;
    _takeImageIfClean();
  }

  void _onBoundaryPainted() {
    if (_onImage == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeImageIfClean());
  }

  Future<void> _takeImageIfClean() async {
    final onImage = _onImage;
    if (!mounted || !_building || onImage == null) return;
    final boundary = _boundary.currentContext?.findRenderObject();
    final shown = context.size;
    if (boundary is! _RenderStillBoundary || shown == null) {
      return _showCover();
    }
    if (!boundary.isClean) return;
    final wait = _readyWait ??= ReadyWait(boundary);
    try {
      if (wait.goesOn()) {
        _readyCheck?.cancel();
        _readyCheck = Timer(1.seconds, _takeImageIfClean);
        return;
      }
    } on NotReady {
      return _showCover();
    }
    _onImage = null;
    final pixelRatio =
        min(shown.width, _imageWidth) *
        MediaQuery.devicePixelRatioOf(context) /
        widget.deck.canvasSize.width;
    try {
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      if (!mounted) return image.dispose();
      onImage(image);
    } on Exception {
      if (mounted) _showCover();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canvas = widget.deck.canvasSize;
    final image = widget.stills[_still];
    return AspectRatio(
      aspectRatio: canvas.aspectRatio,
      child: ClipRect(
        child: switch ((_failed, _building, image)) {
          (true, _, _) => _Cover(slide: _slide, stills: widget.stills),
          (_, true, _) => Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: ExcludeSemantics(
                  child: FittedBox(
                    child: _StillBoundary(
                      key: _boundary,
                      onPainted: _onBoundaryPainted,
                      child: widget.deck.buildSlide(
                        context,
                        widget.slide,
                        stage: _settledStage,
                        onSettled: _onSettled,
                        errorBuilder: (context, _) =>
                            _Cover(slide: _slide, stills: widget.stills),
                      ),
                    ),
                  ),
                ),
              ),
              if (_isCovered) _Cover(slide: _slide, stills: widget.stills),
              if (_frozen case final frozen?)
                RawImage(image: frozen, fit: BoxFit.fill),
            ],
          ),
          (_, _, final ui.Image image) => RawImage(
            image: image,
            fit: BoxFit.fill,
          ),
          _ => ColoredBox(
            color: widget.deck
                .themeFor(Theme.of(context).brightness)
                .colorScheme
                .surface,
          ),
        },
      ),
    );
  }
}

/// A repaint boundary that knows whether its layer shows the current state of
/// its subtree, which [RenderRepaintBoundary.toImage] requires.
class _StillBoundary extends SingleChildRenderObjectWidget {
  const _StillBoundary({
    required this.onPainted,
    required super.child,
    super.key,
  });

  /// Called during paint, each time the boundary has painted its subtree.
  final VoidCallback onPainted;

  @override
  _RenderStillBoundary createRenderObject(BuildContext context) =>
      _RenderStillBoundary(onPainted);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderStillBoundary renderObject,
  ) => renderObject.onPainted = onPainted;
}

class _RenderStillBoundary extends RenderRepaintBoundary {
  _RenderStillBoundary(this.onPainted);

  VoidCallback onPainted;
  var _painted = false;

  /// Whether the layer was painted since the subtree last changed. False
  /// until the first paint, and for a boundary that is laid out but not
  /// painted, such as a list item in the cache area outside the viewport.
  bool get isClean => _painted && attached;

  @override
  void markNeedsPaint() {
    _painted = false;
    super.markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    _painted = true;
    onPainted();
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.slide, required this.stills});

  final DeckSlide slide;
  final SlideStills stills;

  @override
  Widget build(BuildContext context) {
    final (deck, index) = slide;
    final title = _TitleCover(deck: deck, slide: index);
    final opening = index == 0 ? stills.openingOf(deck) : null;
    if (opening == null) return title;
    return FutureBuilder(
      future: opening,
      builder: (context, read) => switch (read) {
        AsyncSnapshot(:final data?) => Image.memory(
          data,
          fit: BoxFit.cover,
          cacheWidth: _coverWidth,
          excludeFromSemantics: true,
          errorBuilder: (context, _, _) => title,
        ),
        AsyncSnapshot(connectionState: ConnectionState.done) => title,
        _ => ColoredBox(
          color: deck
              .themeFor(Theme.of(context).brightness)
              .colorScheme
              .surface,
        ),
      },
    );
  }
}

class _TitleCover extends StatelessWidget {
  const _TitleCover({required this.deck, required this.slide});

  final Deck deck;
  final int slide;

  @override
  Widget build(BuildContext context) {
    final theme = deck.themeFor(Theme.of(context).brightness);
    final style = TextStyle(
      fontFamily: ibmPlexSansFamily,
      color: theme.colorScheme.onSurface,
    );
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: deck.canvasSize,
          child: Padding(
            padding: const EdgeInsets.all(160),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deck.title,
                  style: style.copyWith(
                    fontSize: 120,
                    height: 1.1,
                    fontVariations: const [FontVariation.weight(700)],
                  ),
                ),
                if (slide > 0)
                  Text(
                    "Slide ${slide + 1}",
                    style: style.copyWith(
                      fontSize: 64,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
