import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template with a [title] and one [body] centred in the room
/// below it.
///
/// The title is the running heading ([RunningHeading]); the body is
/// centred both ways under it, never pinned to the top, and limited to
/// [maxWidth]. The body can be any widget, such as a [SlideCard], a row of
/// cards or a figure in [SlideTheme.numbers]. It comes in once the title
/// reads, as one block ([Entrance.block]).
///
/// ```dart
/// ContentSlide(
///   title: "Why tiles",
///   body: Row(
///     mainAxisSize: MainAxisSize.min,
///     children: [SlideCard(child: ...), SlideCard(child: ...)],
///   ),
/// );
/// ```
class ContentSlide extends Slide {
  /// Creates a slide with [title] above a centred [body].
  ContentSlide({
    required this.id,
    required this.title,
    required this.body,
    this.maxWidth = 1400,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// The content, centred below the title.
  final Widget body;

  /// The widest the [body] may be laid out, in logical pixels.
  final double maxWidth;

  @override
  String get label => title;

  @override
  String get heading => title;

  @override
  Widget build(BuildContext context) {
    return SlideFrame.titled(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Transition(properties: _bodyTransition, child: body),
        ),
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* Reveal.together.play(ref, [
      (Entrance.block, [_bodyTransition]),
    ]);
  }

  late final _bodyTransition = TransitionProperties.hidden(
    debugLabel: "content_slide_body",
  );
}
