import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The room a titled page keeps for the running heading, at the top of
/// [SlideFrame.titled]: as large as the heading of that page.
///
/// It is a [Slot.steady] slot, so while the next page slides in under the
/// heading, the heading stands still and retypes.
final headingRow = Slot("heading row", steady: true);

/// The deck's one running heading, see [RunningHeading].
final runningHeading = RunningHeading._();

/// The running heading of a deck: one actor that stands in the [headingRow]
/// of every titled page and goes from one slide's [Slide.heading] to the
/// next.
///
/// A slide only says what its heading is, lays out the row with
/// [SlideFrame.titled] (or `SlotBox(headingRow, of: runningHeading)`) and
/// brings its body after the heading with [play]:
///
/// ```dart
/// @override
/// String get heading => "Why a network?";
///
/// @override
/// Turn turn(AnimationRef ref) => const Turn.slide();
///
/// @override
/// Iterable<Performer> animation(AnimationRef ref) sync* {
///   yield* ref.stage("bullets", (ref) sync* {
///     yield* ref(runningHeading.play(bullets.enter(Entrance.item)));
///   });
/// }
/// ```
///
/// What the heading does follows from what it showed and what the slide's
/// heading is:
///
/// * The page turns to a slide with another heading while the running
///   heading shows: it stays where it is while the page slides in under it and
///   retypes, keeping the letters both headings start with. Left to right:
///   the mark before it flips in place first, the text retypes a little
///   later, and once the text is nearly there the tiles after it flip one
///   by one. The mark and the tiles keep their size, so the heading never
///   moves.
/// * No heading showed (the first titled slide, or one after a splash): the
///   heading types in once the page is there, and the mark and the tiles
///   fade in, the mark first and the tiles once the text is nearly typed.
/// * The page turns to a slide without a heading: the running heading
///   erases and leaves during the turn, the tiles and the mark fading out.
///
/// The letters come in in the accent, a highlight drifting over them, and
/// wash back to ink from left to right once the body has landed.
class RunningHeading extends BoxActor {
  RunningHeading._()
    : mark = TransitionProperties.hidden(debugLabel: "heading mark"),
      tiles = TransitionProperties.hidden(debugLabel: "heading tiles"),
      highlight = LetterLoop(
        LetterEffect.drift(),
        phase: 0.3,
        period: const Duration(milliseconds: 2400),
        debugLabel: "heading highlight",
      ),
      ink = LetterRun(
        LetterEffect.ramp(
          (tokens) => [tokens.ink.withValues(alpha: 0), tokens.ink],
          curve: LetterEffect.calm,
        ),
        timing: const Sweep(curve: Curves.easeInOutSine, soft: 1.5),
        debugLabel: "heading ink",
      ),
      super("running heading", headingRow, _view);

  static Widget _view(BuildContext context) =>
      _RunningHeadingView(runningHeading);

  /// How long the heading takes to type in from nothing until it reads; what
  /// follows it starts then.
  static const readable = Duration(milliseconds: 700);

  /// How long the highlight takes to wash back to ink.
  static const wash = Duration(milliseconds: 900);

  /// How long the text takes to retype into another heading, erasing and
  /// typing together.
  static const retyping = Duration(milliseconds: 900);

  /// How long the mark or one tile takes to flip over.
  static const flipping = Duration(milliseconds: 360);

  /// How much later than the mark the text starts to retype: a small
  /// stagger, so the eye starts at the mark.
  static const textLag = Duration(milliseconds: 160);

  /// How much later than the text the first tile flips: a larger delay, so
  /// the tiles turn once the typing has come along to them.
  static const tilesLag = Duration(milliseconds: 600);

  /// How much later than the tile before it each tile flips.
  static const tilesApart = Duration(milliseconds: 90);

  /// How many tiles end the title's row.
  static const tileCount = 3;

  /// How long a retype takes, from the mark's flip to the last tile's.
  static Duration get retype =>
      textLag + tilesLag + tilesApart * (tileCount - 1) + flipping;

  /// How long the title takes to erase and leave, within a page's turn.
  static const leaving = Duration(milliseconds: 520);

  /// Fades the mark before the title in and out with the title.
  final TransitionProperties mark;

  /// Fades the tiles after the title in and out with the title.
  final TransitionProperties tiles;

  /// The accent held on the letters, its hue drifting along them, until
  /// the title settles back to ink.
  final LetterLoop highlight;

  /// The soft front that turns the letters back to ink in reading order.
  final LetterRun ink;

  /// The letters: a new letter focuses in from a blur in the accent as it
  /// is typed.
  late final letters = LetterTextProperties(
    "",
    typeIn:
        LetterEffect.focusIn() &
        LetterEffect(
          (letter, t) =>
              LetterLook(tint: letter.tokens.accent.withValues(alpha: 1 - t)),
        ).curved(LetterEffect.calm),
    tracks: [highlight, ink],
    debugLabel: "title",
  );

  /// The heading the mark and the tiles are picked from.
  final face = Signal.constant("", debugLabel: "heading face");

  /// The heading they were picked from before the last retype: the face
  /// they flip over from.
  final was = Signal.constant("", debugLabel: "heading was");

  /// How far the mark has flipped from [was] to [face].
  final markFlip = Signal.constant(1.0, debugLabel: "heading mark flip");

  /// How far each tile has flipped from [was] to [face], left to right.
  final tileFlips = List.generate(
    tileCount,
    (i) => Signal.constant(1.0, debugLabel: "heading tile flip $i"),
  );

  /// Whether the title is on stage.
  bool isOnStage(AnimationRef ref) => ref.read(Cast.onStage).contains(this);

  /// The heading the title shows, or null when it is not on stage.
  String? shown(AnimationRef ref) =>
      isOnStage(ref) ? ref.read(letters.typing).text : null;

  /// The heading of the slide whose page is on top, which is the slide
  /// that plays.
  static String? headingOf(AnimationRef ref) =>
      ref.read(Cast.onStage).pages.lastOrNull?.slide.heading;

  /// What the title does while [page] turns in: it retypes into that
  /// slide's heading, or erases and leaves when the slide has none. On a
  /// cut it leaves at once when the slide has no heading, and otherwise
  /// waits for the slide's [play], as a title that is not on stage does.
  @override
  Choreographer? onPageTurn(AnimationRef ref, SlidePage page, Turn turn) =>
      switch (page.slide.heading) {
        null when turn.isCut => leave(duration: Duration.zero),
        null => erase,
        _ when turn.isCut => null,
        final heading when heading == shown(ref) => null,
        final heading => _retype(ref, heading),
      };

  /// The title belongs to the pages while the slide that plays has a
  /// heading, so a scene that clears the stage keeps it.
  @override
  bool keptWith(SlidePage page) => page.slide.heading != null;

  /// Erases the title and takes it off stage: the tiles fade out first,
  /// the letters erase from the end and the mark fades out last.
  Choreographer get erase => _Erase(this);

  /// Brings the title to the heading of the slide that plays, [body] once
  /// the title reads, and the wash back to ink once the body has landed,
  /// so the wash never competes with what arrives.
  ///
  /// The title types in when it is not on stage, retypes when it shows
  /// another heading, and only settles when the page's turn already
  /// retyped it.
  ///
  /// A body that knows when it lands ([ArrivingChoreographer], such as an
  /// [EntranceChoreographer] or an [InTurnChoreographer]) settles the
  /// title once it looks there; any other body once it has ended.
  Choreographer play([Choreographer? body]) => _Play(this, body, null);

  /// [play] for [heading] instead of the slide's own: for a slide that
  /// pages through parts with a heading each, such as the versions of a
  /// design, so the title retypes as the part changes.
  Choreographer show(String heading, [Choreographer? body]) =>
      _Play(this, body, heading);

  /// [play] for a body that is a script of its own, such as a stagger or a
  /// reveal that plays more after each element: the title comes next to
  /// the script, [body] plays in the script once the title reads, and the
  /// title settles once the body has ended. The body must not wait for
  /// input.
  ///
  /// ```dart
  /// yield* runningHeading.introduce(ref, ref.stagger(cards, stagger: 150.ms));
  /// ```
  Iterable<Performer> introduce(
    AnimationRef ref,
    Iterable<Performer> body, {
    String? heading,
  }) sync* {
    final coming = _coming(ref, heading ?? headingOf(ref));
    if (coming != null) {
      yield ref(coming);
      yield* ref.waitFor(coming.arrival(ref));
    }
    yield* body;
    if (_unsettled(ref)) yield* ref(settle);
  }

  /// Washes the highlight back to ink from left to right and stops it, so
  /// the title rests in ink; it looks there after [wash].
  ArrivingChoreographer get settle => [
    ink.play(wash),
    highlight.stop(fade: Duration.zero),
  ].sequence().arrivesAfter(wash);

  /// Whether the title still holds the accent, to be washed to ink.
  bool _unsettled(AnimationRef ref) =>
      isOnStage(ref) && ref.read(ink.progress).shown < 1;

  /// How the title comes to [heading]: typed in, retyped, or null when it
  /// already shows it (or there is no heading).
  ArrivingChoreographer? _coming(AnimationRef ref, String? heading) {
    if (heading == null) return null;
    if (!isOnStage(ref)) return _typeIn(heading);
    if (heading == shown(ref)) return null;
    return _retype(ref, heading);
  }

  /// Types [heading] in from nothing: the mark fades in, the letters type
  /// a little later, and the tiles fade in once the letters are nearly
  /// typed. It reads after [readable].
  ArrivingChoreographer _typeIn(String heading) => [
    to(headingRow, Duration.zero),
    fadeIn(duration: Duration.zero),
    letters.show(""),
    ink.reset(),
    was.set(heading),
    face.set(heading),
    markFlip.set(1),
    for (final flip in tileFlips) flip.set(1),
    highlight.start(fade: Duration.zero),
    mark.fadeIn(Entrance.fade, fromOpacity: 0),
    letters.type(heading, readable - textLag, span: 6).delayed(textLag),
    tiles
        .fadeIn(Entrance.fade, fromOpacity: 0)
        .delayed(readable - Entrance.fade),
  ].all().arrivesAfter(readable);

  /// Retypes the title into [heading], left to right: the mark flips, the
  /// text retypes [textLag] later, the tiles flip [tilesLag] after the
  /// text, one by one. The letters take the accent back while they retype.
  ArrivingChoreographer _retype(AnimationRef ref, String heading) => [
    // Every part shows the old face until its own flip starts.
    was.set(ref.read(face)),
    face.set(heading),
    for (final flip in tileFlips) flip.set(0),
    markFlip(1, flipping, from: 0, curve: Curves.easeInOut),
    [
      highlight.start(fade: Duration.zero),
      ink.rewind(retyping * 0.5),
      letters.type(heading, retyping, span: 4),
    ].all().delayed(textLag),
    for (final (i, flip) in tileFlips.indexed)
      flip(
        1,
        flipping,
        curve: Curves.easeInOut,
      ).delayed(textLag + tilesLag + tilesApart * i),
  ].all().arrivesAfter(retype);
}

/// See [RunningHeading.erase].
class _Erase extends Choreographer {
  const _Erase(this.title);

  final RunningHeading title;

  @override
  Performer generate(AnimationRef ref) {
    if (!title.isOnStage(ref)) return const EmptyPerformer();
    const fade = Entrance.fade;
    return [
      [
        title.tiles.fadeOut(fade),
        title.letters.type("", RunningHeading.leaving - fade, span: 4),
        title.mark.fadeOut(fade).delayed(RunningHeading.leaving - fade),
      ].all(),
      title.highlight.stop(fade: Duration.zero),
      title.leave(duration: Duration.zero),
    ].sequence().generate(ref);
  }
}

/// See [RunningHeading.play].
class _Play extends Choreographer {
  const _Play(this.title, this.body, this.heading);

  final RunningHeading title;
  final Choreographer? body;
  final String? heading;

  @override
  Performer generate(AnimationRef ref) {
    final coming = title._coming(ref, heading ?? RunningHeading.headingOf(ref));
    final settles = coming != null || title._unsettled(ref);
    final body = this.body;
    final play = switch (body) {
      null => [?coming, if (settles) title.settle].inTurn(),
      final ArrivingChoreographer arriving => [
        ?coming,
        arriving,
        if (settles) title.settle,
      ].inTurn(),
      final other => [
        [?coming, other.delayed(coming?.arrival(ref) ?? Duration.zero)].all(),
        if (settles) title.settle,
      ].sequence(),
    };
    return play.generate(ref);
  }
}

class _RunningHeadingView extends ConsumerWidget {
  const _RunningHeadingView(this.title);

  final RunningHeading title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = context.slide.title;
    final row = _TitleRow(
      style: style,
      mark: Inspect(
        name: "heading mark",
        child: Transition(
          properties: title.mark,
          child: _Flipping(
            turn: ref.watch(title.markFlip),
            from: ref.watch(title.was),
            to: ref.watch(title.face),
            builder: (seed, size) => TileMark(seed, size: size),
            size: _TitleRow.markSize(style),
          ),
        ),
      ),
      text: LetterText(properties: title.letters, style: style),
      tiles: Inspect(
        name: "heading tiles",
        child: Transition(
          properties: title.tiles,
          child: _FlippingTiles(
            turns: [for (final flip in title.tileFlips) ref.watch(flip)],
            from: ref.watch(title.was),
            to: ref.watch(title.face),
            size: _TitleRow.markSize(style),
          ),
        ),
      ),
    );
    // A page measures the room it keeps: as large as its own heading, and
    // as the title it shows on the way there, so a title that wraps never
    // overflows its row while it retypes.
    final heading = SlideScope.maybeOf(context)?.heading;
    if (heading == null) return row;
    return Stack(
      children: [
        row,
        _TitleRow(
          style: style,
          mark: SizedBox.square(dimension: _TitleRow.markSize(style)),
          text: Text(heading, style: style),
          tiles: const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// The title's row: the [mark], the [text] filling the width it gets, and
/// the [tiles] at its end. The mark and the tiles stand beside the first
/// line, so a title that wraps keeps them where they are.
class _TitleRow extends StatelessWidget {
  const _TitleRow({
    required this.style,
    required this.mark,
    required this.text,
    required this.tiles,
  });

  final TextStyle style;
  final Widget mark;
  final Widget text;
  final Widget tiles;

  static double fontSize(TextStyle style) => style.fontSize ?? 64;

  /// How large the mark and every tile are.
  static double markSize(TextStyle style) => fontSize(style) * 0.62;

  @override
  Widget build(BuildContext context) {
    final size = fontSize(style);
    final line = (TextPainter(
      text: TextSpan(text: " ", style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout()).height;
    Widget besideFirstLine(Widget child) => SizedBox(
      height: line,
      child: Center(child: child),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        besideFirstLine(mark),
        SizedBox(width: size * 0.34),
        Expanded(child: text),
        SizedBox(width: size * 0.5),
        besideFirstLine(tiles),
      ],
    );
  }
}

/// A shape that flips in place from the one picked from [from] to the one
/// picked from [to], as far as [turn] says.
class _Flipping extends StatelessWidget {
  const _Flipping({
    required this.turn,
    required this.from,
    required this.to,
    required this.builder,
    required this.size,
  });

  final double turn;
  final String from;
  final String to;
  final Widget Function(String seed, double size) builder;
  final double size;

  @override
  Widget build(BuildContext context) => turn >= 1 || from == to
      ? builder(to, size)
      : Flip(turn: turn, front: builder(from, size), back: builder(to, size));
}

/// The row of tiles of [TileRow], each flipping in place from the tile
/// picked from [from] to the one picked from [to], as far as its turn in
/// [turns] says.
class _FlippingTiles extends StatelessWidget {
  const _FlippingTiles({
    required this.turns,
    required this.from,
    required this.to,
    required this.size,
  });

  final List<double> turns;
  final String from;
  final String to;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (from == to || turns.every((turn) => turn >= 1)) {
      return TileRow(to, size: size, count: turns.length);
    }
    TileDealer deal(String seed) => TileDealer(
      math.Random("$seed row".stableHash),
      colors: context.slide.shapes,
      paper: Theme.of(context).colorScheme.surface,
    );
    final before = deal(from);
    final after = deal(to);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final turn in turns)
          Flip(turn: turn, front: before.next(size), back: after.next(size)),
      ],
    );
  }
}
