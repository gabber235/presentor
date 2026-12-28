part of "heist.dart";

/// One named move of the talk: a beat of its stage in the script and a value
/// from 0 to 1 in the picture. The painters know moves, never seconds, so a
/// move retimed in Studio takes its picture along.
class _Move {
  /// Starts [at] seconds into its stage and takes [length] seconds.
  _Move(this.name, this.at, this.length, [this.curve = Curves.linear]);

  final String name;
  final double at;
  final double length;
  final Curve curve;
  late final done = Signal.constant(0.0, debugLabel: name);

  Script play(AnimationRef ref) => ref.beat(
    name,
    (length * 1000).round().ms,
    (time) => done(1, time, curve: curve),
    wait: (at * 1000).round().ms,
  );
}

/// The stretch of film between two clicks.
class _Shot {
  const _Shot(this.name, this.seconds, this.note, this.moves, {this.opens});

  final String name;
  final double seconds;
  final String note;
  final List<_Move> moves;

  /// Takes back what the presenter did live, each time the stretch starts.
  final void Function(AnimationRef ref)? opens;

  Script stage(AnimationRef ref) => ref.stage(name, (ref) sync* {
    opens?.call(ref);
    ref
      ..say(note)
      ..plan((seconds * 1000).round().ms);
    yield [for (final move in moves) move.play(ref)].all();
  });
}

/// Seconds since the talk opened, for what keeps moving while it waits.
final _breath = ClockSignal(debugLabel: "breath");

/// A slide that paints one stretch of the film from its [shots].
abstract class _Scene extends Slide {
  const _Scene();

  List<_Shot> get shots;

  void paint(_Frame frame);

  /// What the presenter can press on top of the picture.
  Widget? controls(BuildContext context, WidgetRef ref) => null;

  /// Signals besides the moves the picture depends on.
  List<Signal<Object?>> get choices => const [];

  @override
  bool get hasFooter => false;

  @override
  bool get movesWhileWaiting => true;

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    ref.set(_breath.speed, movesWhileWaiting ? 1.0 : 0.0);
    for (final shot in shots) {
      yield shot.stage(ref);
    }
  }

  @override
  Widget build(BuildContext context) => _Screen(this);
}

class _Screen extends ConsumerWidget {
  const _Screen(this.scene);

  final _Scene scene;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final still =
        Presentation.maybePresentorOf(context)?.reducesMotion ??
        MediaQuery.disableAnimationsOf(context);
    final controls = scene.controls(context, ref);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _Projector(
              scene,
              dark: context.slide.ink.computeLuminance() > .5,
              clock: still || !scene.movesWhileWaiting ? 0 : ref.watch(_breath),
              played: {
                for (final shot in scene.shots)
                  for (final move in shot.moves) move: ref.watch(move.done),
              },
              chosen: {
                for (final choice in scene.choices) choice: ref.watch(choice),
              },
            ),
          ),
        ),
        ?controls,
      ],
    );
  }
}

class _Projector extends CustomPainter {
  const _Projector(
    this.scene, {
    required this.dark,
    required this.clock,
    required this.played,
    required this.chosen,
  });

  final _Scene scene;
  final bool dark;
  final double clock;
  final Map<_Move, double> played;
  final Map<Signal<Object?>, Object?> chosen;

  @override
  bool shouldRepaint(_Projector old) =>
      old.dark != dark ||
      old.clock != clock ||
      !mapEquals(old.played, played) ||
      !mapEquals(old.chosen, chosen);

  @override
  void paint(Canvas canvas, Size size) {
    _Kept.printAll(dark: dark);
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(size.width / 1920, size.height / 1080);
    scene.paint(
      _Frame(canvas, dark: dark, clock: clock, played: played, chosen: chosen),
    );
  }
}
