import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:clock/clock.dart";
import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// One slide of a deck, shown on its own at any moment of its animation:
/// the core of tools that look at a slide over time, such as films, layout
/// checks and signal timelines.
///
/// A take lays the slide out at the deck's canvas size, so every position
/// it reports is in canvas pixels. A [seek] shows a moment the way
/// [SlideAtStage] does with a time: the slide starts from what the slides
/// before it left behind and plays again from its start, or on from the
/// moment shown when it moves forward within the same stage (every moment
/// is rounded to the frame grid, so it can), with the clock
/// fixed and random choices seeded per slide ([DeckStills.repeatable]), so
/// the same moment always shows the same picture.
///
/// Create one with [DeckTakes.take].
class Take {
  Take._(
    this._tester,
    this.deck,
    this.slide,
    this.brightness,
    this.playthrough,
  );

  final WidgetTester _tester;

  /// The deck the slide belongs to.
  final Deck deck;

  /// The index of the slide in [deck].
  final int slide;

  /// Whether the slide is drawn light or dark.
  final Brightness brightness;

  /// The play of [deck] the slide starts from.
  final Playthrough playthrough;

  /// The knobs and the times of the stages, beats and marks the slide plays
  /// with, by key.
  Overrides get overrides => playthrough.overrides;

  /// Every knob the deck has read by the moment shown now, with its value.
  List<KnobSetting> get knobSettings => signals.knobSettings;

  /// The names of every knob the slide read at any moment this take showed,
  /// such as a knob only a widget of the first stage reads.
  Set<String> get knobsRead => {..._knobsRead};
  final _knobsRead = <String>{};

  /// The fixed moment the clock shows while a slide is shown headless, in
  /// takes and golden tests.
  static final now = DateTime(2026, 1, 5, 9);

  int _stage = 0;
  Duration _time = Duration.zero;

  /// The stage shown now, counting from 0.
  int get stage => _stage;

  /// How long after next was pressed for [stage] it is shown now.
  Duration get time => _time;

  /// One step per stage of the slide: what is said, how long it animates
  /// before it waits for the next press, and the time planned for it.
  late final List<ScriptStep> script = _repeatable(
    () => playthrough.steps(slide),
  );

  /// Shows [stage] [time] after next was pressed for it, rounded to the
  /// frame grid ([FrameTime.onFrame]): the nearest moment a sixtieth of a
  /// second apart, which [time] then reports.
  ///
  /// A stage past the end of the slide shows its last stage. A time past the
  /// end of the stage's animation shows the stage once it animated, with
  /// anything that keeps running in the background played on to [time].
  Future<void> seek({required int stage, Duration time = Duration.zero}) async {
    _stage = min(stage, script.length - 1);
    // On the frame grid, a later moment of the same stage plays on from the
    // moment shown ([Presentor.jumpTo]) and shows what a seek from the start
    // shows. Off the grid every seek plays the slide again from its first
    // stage, so a take that looks at a stage every few hundred milliseconds
    // would cost seconds per look instead of milliseconds.
    _time = time.onFrame;
    await _repeatable(_show);
    _knobsRead.addAll(knobSettings.map((knob) => knob.name));
  }

  /// The value [signal] has at the moment shown now.
  T read<T>(Signal<T> signal) => signals.read(signal);

  /// The signals of the slide at the moment shown now.
  Signals get signals => _tester
      .widget<PresentationData>(
        find.descendant(
          of: find.byKey(stillKey),
          matching: find.byType(PresentationData),
        ),
      )
      .signals;

  /// The render object that draws the whole canvas, for tools that walk
  /// what is on screen.
  RenderRepaintBoundary get canvas =>
      _tester.renderObject<RenderRepaintBoundary>(find.byKey(stillKey));

  /// The element of [canvas], for tools that walk the widgets on screen.
  Element get canvasElement => _tester.element(find.byKey(stillKey));

  /// Runs [work] in real time, which a test holds still, such as reading the
  /// pixels of a picture.
  Future<T> inRealTime<T>(Future<T> Function() work) async =>
      (await _tester.runAsync(work)) as T;

  /// The moment shown now as a PNG of the canvas drawn at [scale].
  Future<Uint8List> png({double scale = 0.5}) async {
    final bytes = await _tester.runAsync(() async {
      final image = await _draw(scale);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    });
    return bytes!;
  }

  /// The moment shown now as a picture of the canvas drawn at [scale], which
  /// the caller disposes.
  Future<ui.Image> image({double scale = 0.5}) async =>
      (await _tester.runAsync(() => _draw(scale)))!;

  Future<ui.Image> _draw(double scale) => canvas.toImage(pixelRatio: scale);

  R _repeatable<R>(R Function() body) => deck.repeatable(slide, body);

  Future<void> _show() async {
    _tester.keepErrors();
    await _tester.pumpWidget(
      deck.still(
        slide,
        stage: _stage,
        time: _time,
        playthrough: playthrough,
        brightness: brightness,
      ),
    );
    // The slide shows its stage from the first frame.
    await _tester.loadImages();
    _tester.takeOverflow();
  }
}

extension on Object {
  /// Whether this is the error of a box whose content does not fit in it.
  bool get isOverflow =>
      this is FlutterError &&
      (this as FlutterError).message.contains("overflowed");
}

/// The key of the [RepaintBoundary] that [DeckStills.still] draws a slide
/// in, to find it for a picture.
const stillKey = ValueKey("presentor still");

/// One slide of a deck shown headless the same way on every run, as takes
/// and golden tests show it.
extension DeckStills on Deck {
  /// Slide [slide] as an app of its own, at [stage] and [time] as
  /// [buildSlide] shows it, drawn [brightness], with live content
  /// ([LiveOnly]) replaced by its placeholder and the secrets of a deck
  /// with [Deck.secrets] hidden ([Secret]), inside a [RepaintBoundary]
  /// keyed [stillKey]. With [fit], the canvas is scaled to fit the view.
  Widget still(
    int slide, {
    required Brightness brightness,
    int? stage,
    Duration? time,
    Overrides? overrides,
    Playthrough? playthrough,
    ValueChanged<int>? onSettled,
    bool fit = false,
  }) {
    final content = LiveMode(
      enabled: false,
      child: Builder(
        builder: (context) => buildSlide(
          context,
          slide,
          stage: stage,
          time: time,
          overrides: overrides,
          playthrough: playthrough,
          brightness: brightness,
          onSettled: onSettled,
        ),
      ),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: themeFor(brightness),
      home: RepaintBoundary(
        key: stillKey,
        child: fit ? FittedBox(child: content) : content,
      ),
    );
  }

  /// Runs [body] with the clock fixed at [now], or at [Take.now], and the
  /// random choices of [random] seeded by the index of [slide], so every
  /// play of the slide makes the same choices and shows the same picture.
  R repeatable<R>(int slide, R Function() body, {DateTime? now}) => withClock(
    Clock.fixed(now ?? Take.now),
    () => withRandom(Random(slide), body),
  );
}

/// The errors Flutter reported in a test since [StillTester.takeOverflow]
/// last took them, once [StillTester.keepErrors] began to keep them.
final _reports = Expando<List<FlutterErrorDetails>>();

/// What showing a slide headless needs of a [WidgetTester].
extension StillTester on WidgetTester {
  /// Keeps every error Flutter reports from now on, each on its own, until
  /// the test ends. A test only remembers the first, and of two or more it
  /// says how many there were and no longer what they were. Call it before
  /// the first frame of a slide, so [takeOverflow] can say what went wrong.
  void keepErrors() {
    if (_reports[this] != null) return;
    final reports = _reports[this] = [];
    final report = FlutterError.onError;
    FlutterError.onError = (details) {
      reports.add(details);
      report?.call(details);
    };
  }

  /// Takes the layout overflow errors of the last frames, which a picture
  /// of the slide shows already and lint reports as an `overflow` problem
  /// at the box that overflows, and throws the first other error, with its
  /// own words and stack, to fail the test. Flutter reports an overflow
  /// only the first time a box shows it, so lint does not rely on this
  /// error; it asks the box itself.
  void takeOverflow() {
    final error = takeException();
    final reports = [...?_reports[this]];
    _reports[this]?.clear();
    if (error == null) return;
    final first = reports.where((report) => !report.exception.isOverflow);
    if (first.firstOrNull case FlutterErrorDetails(
      :final exception,
      :final stack,
    )) {
      Error.throwWithStackTrace(exception, stack ?? StackTrace.current);
    }
    if (reports.isNotEmpty || error.isOverflow) return;
    throw error;
  }

  /// Waits until every [Image] on screen has been decoded, at most [limit].
  ///
  /// A picture from a file is read while real time passes, and what comes of
  /// it only reaches the slide in the time of the test, so the two take turns
  /// until every picture is there. Throws a [StateError] that names the ones
  /// that are not.
  Future<void> loadImages({
    Duration limit = const Duration(seconds: 20),
  }) async {
    final images = find.byType(Image, skipOffstage: false).evaluate().toList();
    if (images.isEmpty) return;
    final waiting = <ImageProvider>{};
    final streams = <(ImageStream, ImageStreamListener)>[];
    final failed = <String>[];
    for (final element in images) {
      final image = element.widget as Image;
      final provider = image.image;
      final stream = provider.resolve(createLocalImageConfiguration(element));
      final listener = ImageStreamListener(
        (info, _) {
          info.dispose();
          waiting.remove(provider);
        },
        onError: (error, _) {
          waiting.remove(provider);
          if (image.errorBuilder == null) failed.add("$provider: $error");
        },
      );
      waiting.add(provider);
      stream.addListener(listener);
      streams.add((stream, listener));
    }
    try {
      final since = Stopwatch()..start();
      while (waiting.isNotEmpty) {
        if (since.elapsed > limit) {
          throw StateError(
            "The slide still waits for ${waiting.join(" and ")} after "
            "${since.elapsed.inSeconds} seconds",
          );
        }
        await runAsync(() => Future<void>.delayed(1.ms));
        await pump();
      }
    } finally {
      for (final (stream, listener) in streams) {
        stream.removeListener(listener);
      }
    }
    if (failed.isNotEmpty) {
      takeException();
      throw StateError(
        "The slide shows a picture that does not load: "
        "${failed.join(" and ")}",
      );
    }
    await pump();
    takeOverflow();
  }
}

/// Takes of the slides of a deck.
extension DeckTakes on WidgetTester {
  /// Shows slide [slide] of [deck] at the start of its first stage, drawn
  /// [brightness], laid out at the deck's canvas size, with the knobs and
  /// times of the deck ([Deck.playedOverrides]) and those of [overrides] merged
  /// over them ([Overrides.merge]). Seek the take to show other moments.
  ///
  /// Takes of the same deck with equal overrides start from one play of it
  /// ([Playthrough.shared]), so the deck is played through only once. A
  /// [playthrough] given here replaces that play and [overrides].
  Future<Take> take(
    Deck deck,
    int slide, {
    Brightness brightness = Brightness.light,
    Overrides? overrides,
    Playthrough? playthrough,
  }) async {
    view
      ..physicalSize = deck.canvasSize
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    final take = Take._(
      this,
      deck,
      slide,
      brightness,
      playthrough ??
          Playthrough.shared(
            deck.slides,
            overrides: deck.playedOverrides.merge(overrides ?? Overrides.none),
          ),
    );
    await take.seek(stage: 0);
    return take;
  }
}
