import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How the page of a slide turns in over the page of the slide before it,
/// and what plays beside the turn: the first move of every slide, which
/// the slide declares with [Slide.turn].
///
/// ```dart
/// @override
/// Turn turn(AnimationRef ref) => Turn.slide(beside: [card.to(corner, 600.ms)]);
/// ```
///
/// Guarantees:
///
/// * The page is on stage before anything of the slide's script runs, so
///   the script reads the slide it belongs to, such as its heading.
/// * Every actor on stage turns with the page as it says
///   ([Actor.onPageTurn]), such as the [RunningHeading] retyping.
/// * The turn ends when the page has arrived and every move in [beside]
///   has ended. Then the pages before leave, with every actor that stands in
///   them, each as [Actor.leave] makes an actor leave.
@immutable
final class Turn {
  /// The page is there at once.
  const Turn.cut()
    : _kind = _Kind.cut,
      duration = Duration.zero,
      beside = const [];

  /// The page slides in from the left over [duration], while [beside] plays:
  /// what the actors that stay on stage do as the page turns under them,
  /// such as moving to their new place or leaving with the page before.
  const Turn.slide({
    this.duration = const Duration(milliseconds: 600),
    this.beside = const [],
  }) : _kind = _Kind.slide;

  /// The page fades in over [duration], while [beside] plays, as in
  /// [Turn.slide].
  const Turn.fade({
    this.duration = const Duration(milliseconds: 600),
    this.beside = const [],
  }) : _kind = _Kind.fade;

  final _Kind _kind;

  /// How long the page takes to arrive.
  final Duration duration;

  /// What plays while the page arrives.
  final Iterable<Choreographer> beside;

  /// Whether the page is there at once, without a move of its own.
  bool get isCut => _kind == _Kind.cut;

  /// How [page] arrives, or null when it is there at once.
  Choreographer? entranceOf(SlidePage page) => switch (_kind) {
    _Kind.cut => null,
    _Kind.slide => page.transition.slideIn(
      duration,
      from: Edge.left,
      distance: 50,
    ),
    _Kind.fade => page.transition.opacity(1.0, duration, from: 0.0),
  };
}

enum _Kind { cut, slide, fade }
