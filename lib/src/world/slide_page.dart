import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";

/// The page of one slide of a deck as an actor: the slide's background with
/// what [Slide.build] draws on it and its footer, filling the world.
///
/// The play of a deck has one page per slide ([Playthrough.pages]). A page
/// is on stage like any other actor: it enters with its own
/// [Actor.transition] as the first move of its slide's [script], over the
/// page before it, which leaves once the turn has played. Pages are the
/// ground of the world: every other actor stands on them ([ground]), so an
/// actor that stays on stage is seen over the page of every later slide.
class SlidePage extends Actor {
  /// Creates the page of [slide], which is at [index] in its deck.
  SlidePage(this.slide, this.index)
    : super("slide ${index + 1}", order: ground);

  /// The [Actor.order] of every page, far below the order of any other
  /// actor.
  static const ground = -(1 << 30);

  /// The page of the slide that plays a move, as a parent a place can
  /// name where no page exists yet, such as a top level declaration
  /// ([Place.onPage]). It is never on stage itself: an actor that enters,
  /// or a move that starts, in a slide's script stands in that slide's
  /// page instead ([Place.withPage]).
  static final Actor playing = _PlayingPage();

  /// The slide whose page this is.
  final Slide slide;

  /// Where [slide] is in its deck, counting from 0.
  final int index;

  @override
  String? get partName => null;

  /// The script of [slide]: this page turns in as [Slide.turn] says, and
  /// then the slide's [Slide.script] plays.
  ///
  /// Throws a [StateError] when the slide's script plays without any
  /// stage block ([StageExtension.stage]): its stage could not be held,
  /// retimed or carry sounds by key. A slide whose script yields
  /// nothing shows as it is.
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* _turnIn(ref, slide.turn(ref));
    var plays = false;
    for (final step in slide.script(ref)) {
      plays = true;
      yield step;
    }
    if (!plays || ref.animator.closedStages > 0) return;
    throw StateError(
      'The script of slide ${index + 1} ("${slide.id}") plays without a '
      "stage block. Wrap what it plays in one, such as "
      'yield ref.stage("intro", (ref) sync* { ... }), so its stage has a '
      "key to be held, retimed and carry sounds by.",
    );
  }

  /// Puts this page on stage over the pages there and plays its [turn]:
  /// the page's entrance, what every other actor on stage does as the page
  /// turns ([Actor.onPageTurn]) and the turn's [Turn.beside]. Then the
  /// pages before leave, with every actor that stands in them.
  Iterable<Script> _turnIn(AnimationRef ref, Turn turn) sync* {
    final before = ref.read(Cast.onStage);
    ref.update(Cast.onStage, (cast) => cast.entered(this));
    final entrance = turn.entranceOf(this);
    if (entrance == null) ref.set(presence, 1.0);
    yield [
      ?entrance,
      for (final actor in before.actors) ?actor.onPageTurn(ref, this, turn),
      ...turn.beside,
    ].all();
    // What stands in a page that leaves, such as the parts of a picture a
    // slide draws on its own page, leaves with it.
    final reader = DerivedSignals(signals: ref.signals);
    final pages = before.pages;
    yield [
      for (final actor in ref.read(Cast.onStage).actors)
        if (pages.any((page) => actor.isWithin(page, reader)))
          actor.leave(duration: Duration.zero),
    ].all();
  }

  /// The page of the slide that plays stays when a scene clears the stage.
  @override
  bool keptWith(SlidePage page) => identical(this, page);

  @override
  Widget build(BuildContext context) {
    final scope = PageScope.maybeOf(context);
    return SlideSurface(
      slide: slide,
      index: index,
      title: scope?.title,
      child: _content(context, scope),
    );
  }

  Widget? _content(BuildContext context, PageScope? scope) {
    final errorBuilder = scope?.errorBuilder;
    if (errorBuilder == null) return slide.build(context);
    try {
      return slide.build(context);
    } on Exception catch (error) {
      return errorBuilder(context, error);
    }
  }
}

/// [SlidePage.playing]: a name for a parent, which draws nothing.
final class _PlayingPage extends Actor {
  _PlayingPage() : super("the playing page");

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// Finds the slide pages among the actors on stage.
extension PagesOnStage on Cast {
  /// The pages on stage, in the order they entered.
  List<SlidePage> get pages => actors.whereType<SlidePage>().toList();
}

/// The one world of a deck: the cast on stage, drawn on a material surface.
///
/// The surface gives every actor the text style, the icons and the ink of
/// the theme, as the page of a slide has them, so an actor that stands over
/// the pages draws text the way a page does. The pages below it are drawn
/// with [title] and [errorBuilder], as in [PageScope].
class DeckWorld extends StatelessWidget {
  /// Creates the world of a deck.
  const DeckWorld({this.title, this.errorBuilder, super.key});

  /// The name of the deck, shown in the footer of its slides.
  final String? title;

  /// Builds what to show instead of a slide when building it throws an
  /// [Exception].
  final Widget Function(BuildContext context, Exception error)? errorBuilder;

  @override
  Widget build(BuildContext context) => PageScope(
    title: title,
    errorBuilder: errorBuilder,
    child: const Material(type: MaterialType.transparency, child: World()),
  );
}

/// What the pages below it are drawn with: the name of the deck for their
/// footer, and what to show for a slide that throws while it is built.
class PageScope extends InheritedWidget {
  /// Gives the pages in [child] the deck's [title] and [errorBuilder].
  const PageScope({
    required super.child,
    this.title,
    this.errorBuilder,
    super.key,
  });

  /// The name of the deck, shown in the footer of its slides.
  final String? title;

  /// Builds what to show instead of a slide when building it throws an
  /// [Exception]. Without it the exception is reported like any other build
  /// error.
  final Widget Function(BuildContext context, Exception error)? errorBuilder;

  /// The scope around [context], or `null` when there is none.
  static PageScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageScope>();

  @override
  bool updateShouldNotify(PageScope oldWidget) =>
      title != oldWidget.title || errorBuilder != oldWidget.errorBuilder;
}
