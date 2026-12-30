import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

/// Shows slide [index] of [slides] the way a [Presentation] shows it at
/// [stage], without presenting it: there is no navigation, no ticker and no
/// slide transition.
///
/// Use it for anything that shows a slide other than the one being
/// presented, such as thumbnails, previews, exports and golden tests.
///
/// The slide gets its own [Signals]. From its first frame it shows the world
/// of the deck at that position, as [Presentor.jumpTo] does: the slide
/// starts from what the slides before it left behind, and plays to [stage]
/// as if next had been pressed as the [Playthrough.pacing] of its play
/// says, by default the moment every stage came to rest. When
/// [stage] is `null` it stops at the last stage, with every build shown and
/// before the animation that ends the slide.
///
/// With a [time], it shows [stage] that long after next was pressed for it
/// instead, mid animation, the way the [DebugHud] scrubs. When only the
/// time grows within the same stage, it plays on from the moment it showed,
/// so a film costs a frame per frame rather than a replay per frame. Use it
/// to look at a slide over time, such as for films and layout checks.
///
/// Nothing on a slide is measured into its signals, so it may show a slide
/// that is on screen elsewhere at the same time, such as the presented
/// slide.
class SlideAtStage extends StatefulWidget {
  /// Creates a view of slide [index] of [slides].
  const SlideAtStage({
    required this.slides,
    this.index = 0,
    this.stage,
    this.time,
    this.overrides = Overrides.none,
    this.playthrough,
    this.title,
    this.onSettled,
    this.errorBuilder,
    this.slice,
    this.state = const {},
    this.overlay,
    super.key,
  }) : assert(stage == null || stage >= 0, "stage must not be negative"),
       assert(time == null || stage != null, "a time needs the stage it is in"),
       assert(
         playthrough == null || overrides == Overrides.none,
         "a playthrough plays with its own overrides",
       );

  /// The deck the slide is part of.
  final List<Slide> slides;

  /// The place of the slide to show in [slides], counting from 0.
  final int index;

  /// The stage to show, counting from 0, or `null` for the last stage.
  final int? stage;

  /// How long after next was pressed for [stage] to show it, or `null` to
  /// show [stage] once it has animated to its end.
  final Duration? time;

  /// The values of the deck's knobs and the times of its stages, beats and
  /// marks, by key, in place of those of their code.
  final Overrides overrides;

  /// The play of [slides] to start from, such as the one of a presentation
  /// that shows the deck. Without it the slide starts from the play every
  /// view of these slides with [overrides] shares
  /// ([Playthrough.shared]).
  final Playthrough? playthrough;

  /// The name of the deck, shown in the footer of its slides.
  final String? title;

  /// Called each time the slide has been played to its stage, with the
  /// number of stages of the slide, once the frame that shows it at that
  /// stage has been laid out and painted.
  final ValueChanged<int>? onSettled;

  /// Builds what to show instead of the slide when building it throws an
  /// [Exception]. Without it the exception is reported like any other build
  /// error.
  final Widget Function(BuildContext context, Exception error)? errorBuilder;

  /// How long of a frame to spend at most on playing to another [time], or
  /// `null` to show it at once however long that takes.
  ///
  /// With it, a moment that needs the slide played again from its start is
  /// played to next to what is shown, over as many frames as it takes, and
  /// shows once it is reached. Use it where the moment follows a pointer,
  /// so the app around the slide keeps moving.
  final Duration? slice;

  /// Recorded values overlaid after the authored slide reaches its moment.
  /// They belong to this isolated preview and never change a live registry.
  final Map<Signal, SignalData> state;

  /// What a tool draws over the slide, such as the [KnobHandles] of Studio.
  /// It shares the signals of the slide, so it can follow them.
  final Widget? overlay;

  @override
  State<SlideAtStage> createState() => _SlideAtStageState();
}

/// A slide, a stage of it and the time in that stage.
typedef _Moment = (int, int?, Duration?);

/// A view that plays to a moment of [play], and the frames it has still to
/// play.
typedef _Next = ({
  _View view,
  Iterator<void> frames,
  _Moment moment,
  Playthrough play,
});

/// A play of a deck on signals of its own, which shows one moment of it.
class _View {
  _View(this.playthrough, int slide) {
    presentor = Presentor(
      signals: signals,
      slides: playthrough.slides,
      playthrough: playthrough,
      start: PresentationPosition(slide),
    );
  }

  final Playthrough playthrough;
  late final signals = Signals(overrides: playthrough.overrides);
  late final Presentor presentor;

  void dispose() => presentor.dispose();
}

class _SlideAtStageState extends State<SlideAtStage> {
  late _View _view = _View(_createPlaythrough(), widget.index);

  /// The view that plays to the next moment to show, and the frames it has
  /// still to play.
  _Next? _next;
  int? _frame;

  /// Whether this frame spent its slice already, which it has only one of.
  bool _sliced = false;

  _Moment get _asked => (widget.index, widget.stage, widget.time);

  Playthrough _createPlaythrough() =>
      widget.playthrough ??
      Playthrough.shared(widget.slides, overrides: widget.overrides);

  @override
  void initState() {
    super.initState();
    _settle();
  }

  @override
  void didUpdateWidget(SlideAtStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sameDeck =
        oldWidget.playthrough == widget.playthrough &&
        listEquals(oldWidget.slides, widget.slides) &&
        oldWidget.overrides == widget.overrides;
    if (sameDeck &&
        oldWidget.index == widget.index &&
        oldWidget.stage == widget.stage &&
        oldWidget.time == widget.time &&
        mapEquals(oldWidget.state, widget.state)) {
      return;
    }
    final sameSlides = listEquals(oldWidget.slides, widget.slides);
    if (_next != null && !sameSlides) _drop();
    if (widget.slice case final slice? when widget.time != null) {
      if (!sameDeck && sameSlides) {
        _view.signals.giveKnobs(_createPlaythrough().overrides);
      }
      return _settleIn(slice);
    }
    _drop();
    if (!sameDeck) _show(_View(_createPlaythrough(), widget.index));
    _settle();
  }

  @override
  void dispose() {
    _drop();
    _view.dispose();
    super.dispose();
  }

  @override
  void reassemble() {
    super.reassemble();
    // The slides may have changed in place, so the plays of their decks
    // are played again.
    Playthrough.forgetSharedInReload();
    if (widget.playthrough != null) return;
    _drop();
    _show(_View(_createPlaythrough(), widget.index));
    _settle();
  }

  void _show(_View view) {
    _view.dispose();
    _view = view;
  }

  /// Gives up on the view being played to its moment.
  void _drop() {
    if (_frame case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    }
    _frame = null;
    final view = _next?.view;
    _next = null;
    if (view != null && !identical(view, _view)) view.dispose();
  }

  /// Shows the moment asked for, spending no more than about [slice] on it
  /// now and in each frame after this one until it is reached. A moment
  /// asked for in the meantime, also one of the same slides with other
  /// overrides, waits for the one being played to, so what is shown keeps up
  /// with a pointer that never rests. The knobs a widget reads follow at
  /// once.
  void _settleIn(Duration slice) {
    if (_frame != null) return;
    if (_sliced) return _goOn(slice);
    _sliced = true;
    SchedulerBinding.instance.addPostFrameCallback((_) => _sliced = false);
    _next ??= _begin();
    final spent = Stopwatch()..start();
    while (_next!.frames.moveNext()) {
      if (spent.elapsed < slice) continue;
      return _goOn(slice);
    }
    final (:view, frames: _, :moment, :play) = _next!;
    _next = null;
    if (!identical(view, _view)) _show(view);
    final asked = _createPlaythrough();
    view.signals.giveKnobs(asked.overrides);
    _applyState(view);
    view.signals.tick();
    _tellSettled();
    if (moment != _asked || !identical(play, asked)) _goOn(slice);
  }

  void _goOn(Duration slice) {
    _frame = SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frame = null;
      final shown = _view;
      _settleIn(slice);
      if (!identical(shown, _view)) setState(() {});
    });
  }

  /// Begins to play to the moment asked for: on from the one shown where
  /// that leads there, and otherwise from the start of the slide in a view
  /// of its own.
  _Next _begin() {
    final play = _createPlaythrough();
    final at = PresentationPosition(widget.index, widget.stage!);
    final time = widget.time!;
    final same =
        identical(play, _view.playthrough) ||
        play.shares(widget.index, _view.playthrough);
    final view = same && _view.presentor.playsOnTo(at, time)
        ? _view
        : _View(play, widget.index);
    return (
      view: view,
      frames: _framesTo(view, at, time).iterator,
      moment: _asked,
      play: play,
    );
  }

  /// Plays the chapter of the slide first where its play has not yet, since
  /// getting to a moment of it asks how long its stages take.
  static Iterable<void> _framesTo(
    _View view,
    PresentationPosition at,
    Duration time,
  ) sync* {
    while (view.playthrough.played <= at.slide) {
      var asked = 0;
      view.playthrough.playAhead(() => asked++ == 0);
      yield null;
    }
    yield* view.presentor.jumpingTo(at, time: time);
  }

  /// Plays the deck to the stage before the slide is built, as a jump does:
  /// the world at a position is signals only, so the first frame already
  /// shows the slide at its stage.
  void _settle() {
    final stageCount = _view.playthrough.stageCount(widget.index);
    _view.presentor.jumpTo(
      PresentationPosition(widget.index, widget.stage ?? stageCount - 1),
      time: widget.time,
    );
    _applyState(_view);
    _view.signals.tick();
    _tellSettled();
  }

  void _applyState(_View view) {
    if (widget.state.isEmpty) return;
    view.signals.patchAll({...view.signals.clone(), ...widget.state});
  }

  void _tellSettled() {
    final onSettled = widget.onSettled;
    if (onSettled == null) return;
    final stageCount = _view.playthrough.stageCount(widget.index);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) onSettled(stageCount);
      })
      ..scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final world = DeckWorld(
      title: widget.title,
      errorBuilder: widget.errorBuilder,
    );
    return PresentationData(
      presentor: _view.presentor,
      signals: _view.signals,
      child: switch (widget.overlay) {
        null => world,
        final overlay => SlideOverlay(overlay: overlay, child: world),
      },
    );
  }
}
