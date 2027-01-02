import "dart:async";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";
import "package:flutter_scene/scene.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/render/bodies.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/opening.dart";
import "package:presentor_3d/src/render/outside.dart";
import "package:presentor_3d/src/render/pace.dart";
import "package:presentor_3d/src/render/page_picture.dart";
import "package:presentor_3d/src/render/solid_view.dart";
import "package:presentor_3d/src/render/warm_up.dart";
import "package:presentor_3d/src/shape.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/space.dart";
import "package:presentor_3d/src/spot.dart";
import "package:presentor_3d/src/viewpoint.dart";
import "package:scene_core/src/gpu/gpu.dart" as gpu;
import "package:vector_math/vector_math.dart" as v;

/// The view of a space: the picture of its solids, and out of sight the pages
/// of those that come next.
class SpaceView extends StatefulWidget {
  /// Creates the view of [space].
  const SpaceView(this.space, {super.key});

  /// The space it shows.
  final Space space;

  @override
  State<SpaceView> createState() => _SpaceViewState();
}

class _SpaceViewState extends State<SpaceView> {
  final _coming = ValueNotifier(const <Solid>[]);

  @override
  void dispose() {
    _coming.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _SpacePicture(widget.space, _coming),
      ValueListenableBuilder(
        valueListenable: _coming,
        builder: (context, coming, _) => Stack(
          fit: StackFit.expand,
          children: [
            for (final solid in coming) SolidWing(solid, key: ObjectKey(solid)),
          ],
        ),
      ),
    ],
  );
}

class _SpacePicture extends LeafRenderObjectWidget {
  const _SpacePicture(this.space, this.coming);

  final Space space;
  final ValueNotifier<List<Solid>> coming;

  @override
  RenderSpace createRenderObject(BuildContext context) => RenderSpace(
    space,
    Presentation.signalsOf(context),
    _screenOf(context),
    Presentation.maybePresentorOf(context),
    coming,
  )..firstPicture = FirstPicture.maybeOf(context);

  static SpaceScreen _screenOf(BuildContext context) => (
    window: View.of(context),
    ratio: max(
      MediaQuery.devicePixelRatioOf(context),
      DrawingFor.scaleOf(context) ?? 0,
    ),
    use: DrawnFor.of(context),
    isPassing: DrawingFor.passingOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderSpace renderObject) {
    renderObject
      ..signals = Presentation.signalsOf(context)
      ..screen = _screenOf(context)
      ..presentor = Presentation.maybePresentorOf(context)
      ..firstPicture = FirstPicture.maybeOf(context);
  }
}

/// Where a space is seen: the window it is in, the dots of a pixel where nothing
/// is scaled, or of the picture that is made where that has more, what its
/// pictures are for, and whether they are only passed now.
///
/// The window may not know its screen before its first frame is there.
typedef SpaceScreen = ({
  ui.FlutterView window,
  double ratio,
  DrawnFor use,
  ValueListenable<bool>? isPassing,
});

/// Whether an audience looks at a screen now, so pictures have to be in time.
extension LiveScreen on SpaceScreen {
  /// Whether it does.
  bool get isLive => use == DrawnFor.audience;
}

/// A point of a solid as the picture that shows has it.
class Projected {
  /// Creates the point [at] in the view, [away] from the camera.
  const Projected(this.at, this.away);

  /// Where it is in the view.
  final Offset at;

  /// How far from the camera, in the engine's units.
  final double away;
}

/// What the pointer is on.
class SolidHit {
  /// Creates a hit of [solid].
  const SolidHit(this.solid, this.toPage);

  /// The nearest solid there.
  final Solid solid;

  /// From the view to the page of the solid around that point, or null when
  /// it is not on its page.
  final Matrix4? toPage;
}

/// Where one solid is and what it looks like at one moment.
class Stance {
  /// Creates the stance of [solid].
  const Stance({
    required this.solid,
    required this.toSpace,
    required this.onPage,
    required this.presence,
    required this.shape,
    required this.isFlat,
  });

  /// The solid.
  final Solid solid;

  /// From the engine's axes about the solid to those of the space.
  final v.Matrix4 toSpace;

  /// From the slide about the solid to the page of the space.
  final v.Matrix4 onPage;

  /// How far it is there.
  final double presence;

  /// Its form.
  final Shape shape;

  /// Whether it lies in the page as a drawing.
  final bool isFlat;

  /// How many dots of the screen a pixel of its page covers for [view], of
  /// which a unit of the engine covers [dotsPerUnit] in the middle.
  double dotsPerPixel(Sight view, double dotsPerUnit) {
    final away = (toSpace.getTranslation() - view.eye).dot(-view.back);
    return dotsPerUnit *
        unitsPerPixel *
        toSpace.getMaxScaleOnAxis() *
        (view.distance / max(away, view.distance / 8));
  }
}

/// A shape and whether what it was made from is still so.
class _Shaped {
  const _Shaped(this.shape, this._reads);

  final Shape shape;
  final List<bool Function(SignalReader read)> _reads;

  bool holds(SignalReader read) => _reads.every((it) => it(read));
}

/// All of a space at one moment.
class _Moment {
  _Moment(
    this.stances,
    this.view,
    this.light, {
    required this.behind,
    required this.front,
    required this.isFlat,
  });

  final Map<Solid, Stance> stances;
  final Sight view;
  final Light light;
  final SpaceBackdrop? behind;
  final SpaceBackdrop? front;

  /// Whether it looks the same as an ordinary drawing on the slide.
  final bool isFlat;

  /// Whether this is no next step of a move from [other], so that the light
  /// has to settle anew.
  bool isFarFrom(_Moment? other) {
    if (other == null) return true;
    final near = view.distance * .08;
    if (view.eye.distanceTo(other.view.eye) > near) return true;
    if ((light.sun - other.light.sun).abs() > .1) return true;
    if ((light.flat - other.light.flat).abs() > .1) return true;
    if ((light.power - other.light.power).abs() > .1) return true;
    if ((light.turn - other.light.turn).abs() > 6) return true;
    if ((light.tilt - other.light.tilt).abs() > 6) return true;
    if (light.sky.gapTo(other.light.sky) > .1) return true;
    return stances.values.any((it) {
      final before = other.stances[it.solid];
      if (before == null) return it.presence > .1;
      if ((it.presence - before.presence).abs() > .1) return true;
      final moved = it.toSpace.getTranslation().distanceTo(
        before.toSpace.getTranslation(),
      );
      return moved > near;
    });
  }
}

/// Draws a space. While everything in it lies flat under the camera the
/// solids draw themselves as ordinary drawings and this draws nothing.
class RenderSpace extends RenderBox implements ViewPresenter, GettingReady {
  /// Creates the view of [space] with the values of [signals], in the show of
  /// a presentor when there is one.
  /// It says in [coming] which solids it wants to have the pages of ahead.
  RenderSpace(
    this.space,
    this._signals,
    this._screen, [
    this._presentor,
    this.coming,
  ]);

  /// The solids with a page that come next.
  final ValueNotifier<List<Solid>>? coming;

  /// The space it shows.
  final Space space;

  /// The view of the space in [view], or null when it shows no space.
  static RenderSpace? of(RenderObject view) {
    if (view is RenderSpace) return view;
    RenderSpace? found;
    view.visitChildren((child) => found ??= of(child));
    return found;
  }

  /// The view of the space that [view] is a part of, or null.
  static RenderSpace? around(RenderObject view) {
    for (var at = view.parent; at != null; at = at.parent) {
      if (at is RenderWorld) return null;
      final found = of(at);
      if (found != null) return found;
    }
    return null;
  }

  /// The view of the space that [solid] stands in, in the world that shows
  /// [view].
  static RenderSpace? beside(RenderObject view, Solid solid) {
    var world = view.parent;
    while (world != null && world is! RenderWorld) {
      world = world.parent;
    }
    RenderSpace? found;
    world?.visitChildren((child) {
      final data = child.parentData;
      if (data is WorldParentData && identical(data.actor, solid.room)) {
        found = of(child);
      }
    });
    return found;
  }

  static final _all = <RenderSpace>[];

  /// The view of [space] with the values of [signals], or null while there is
  /// none.
  static RenderSpace? showing(Space space, Signals signals) {
    for (final view in _all) {
      if (identical(view.space, space) && identical(view.signals, signals)) {
        return view;
      }
    }
    return null;
  }

  /// Where the values of all signals are.
  Signals get signals => _signals;
  Signals _signals;
  set signals(Signals value) {
    if (identical(value, _signals)) return;
    _signals = value;
    _forgetSignals();
    _changed();
  }

  /// The screen it is on.
  SpaceScreen get screen => _screen;
  SpaceScreen _screen;
  set screen(SpaceScreen value) {
    if (value == _screen) return;
    _screen = value;
    _changed();
  }

  VoidCallback? _endWait;
  VoidCallback? _endBetween;
  late var _breath = Breath(_presentor);

  /// The show it is in, whose clock waits for it.
  Presentor? get presentor => _presentor;
  Presentor? _presentor;
  set presentor(Presentor? value) {
    if (identical(value, _presentor)) return;
    _leaveClock();
    _presentor = value;
    _breath = Breath(value);
    _opening?.dispose();
    _opening = null;
    _hasChanged = false;
    if (attached) _joinClock();
  }

  void _joinClock() {
    if (!_screen.isLive) return;
    _endWait = _presentor?.holdWhile(() => _isWaiting);
  }

  void _leaveClock() {
    _looksAhead?.cancel();
    _looksAhead = null;
    _endWait?.call();
    _endBetween?.call();
    _endWait = _endBetween = null;
  }

  /// Whether something moves that cannot be shown yet. Where nothing comes
  /// nearer for a while the talk goes on without it, and the slide says so.
  bool get _isWaiting {
    if (error != null || _now.isFlat || _canShow && !_isOpening) {
      _progress = null;
      _tellLate(isLate: false);
      return false;
    }
    final progress = (stepsLeft, _slices);
    if (progress != _progress) {
      _progress = progress;
      _sinceProgress
        ..reset()
        ..start();
    }
    final isLate = _sinceProgress.elapsed >= CardWatch.patience;
    _tellLate(isLate: isLate);
    return !isLate;
  }

  bool _isLate = false;

  void _tellLate({required bool isLate}) {
    if (_isLate == isLate) return;
    _isLate = isLate;
    markNeedsPaint();
  }

  (int, int)? _progress;
  final _sinceProgress = Stopwatch();

  /// The pieces of work the card has done to get ready.
  int _slices = 0;

  /// Where the picture the talk opens with is, if it can have one.
  FirstPicture? firstPicture;
  Opening? _opening;
  bool _hasOpened = false;
  bool _hasChanged = false;

  /// Whether it comes with depth and has not shown itself yet.
  bool get _isOpening => !_hasOpened && !_hasLain && !_now.isFlat;

  /// What decides besides the code how this looks, when the talk opens with it
  /// and nothing in the talk has changed since. Null otherwise, and from then
  /// on. What a page that shows takes from the screen is not known, so with one
  /// that is no plain drawing it is null as well.
  String? get _openingLook {
    final presentor = _presentor;
    if (_hasChanged || firstPicture == null || presentor == null) return null;
    final isPlain = _now.stances.values.every(
      (it) => it.presence == 0 || it.solid.hasPlainPage,
    );
    if (!isPlain || !identical(presentor.opensWith, space)) {
      _hasChanged = true;
      return null;
    }
    return FirstPicture.lookOf(presentor, {
      "size": [size.width, size.height],
    });
  }

  /// Shows what there is until the space can show itself. It goes on from a
  /// picture of that moment, so that has to have its light at rest as well.
  void _paintOpening(Canvas canvas, Offset offset) {
    final look = _openingLook;
    if (look != _opening?.look) {
      _opening?.dispose();
      _opening = look == null
          ? null
          : Opening(firstPicture!, look, markNeedsPaint);
    }
    final opening = _opening;
    final isAtRest = !_isSettling && identical(_drawn, _now);
    if (_drawn != null && (opening == null || isAtRest)) {
      _hasOpened = true;
      opening?.end(size, _dotsPerPixel, (canvas) {
        _paintAll(canvas, Offset.zero);
      });
      _opening = null;
      return _paintAll(canvas, offset);
    }
    final box = offset & size;
    if (opening?.paint(canvas, box) ?? false) return;
    if (space.behind == null || !_screen.isLive) return;
    canvas.drawRect(box, Paint()..color = _now.light.onGround);
  }

  final _views = <Solid, RenderSolid>{};
  final _heard = <Signal, SignalSubscription>{};

  /// [view] draws a solid of this space.
  void join(RenderSolid view) {
    _views[view.solid] = view;
    _wake();
  }

  /// [view] no longer draws a solid of this space.
  void part(RenderSolid view) {
    if (!identical(_views[view.solid], view)) return;
    _views.remove(view.solid);
    _dropPictures();
  }

  final _pagePictures = <Solid, PagePicture>{};

  /// What stands on the surface of [solid].
  PagePicture pictureOf(Solid solid) =>
      _pagePictures[solid] ??= PagePicture(pageChanged);

  void _dropPictures() {
    final coming = this.coming?.value ?? const [];
    _pagePictures.removeWhere((solid, picture) {
      if (_views.containsKey(solid) || coming.contains(solid)) return false;
      picture.dispose();
      return true;
    });
  }

  Timer? _looksAhead;
  final _sinceChange = Stopwatch()..start();
  PresentationPosition? _lookedFrom;
  static const _calm = Duration(milliseconds: 500);

  /// Looks ahead as soon as the space has been at rest for a moment.
  void _lookAheadSoon() {
    if (!_screen.isLive || _presentor == null) return;
    if (_presentor!.position.value == _lookedFrom) return;
    _looksAhead ??= Timer(_calm - _sinceChange.elapsed, () {
      _looksAhead = null;
      if (!attached) return;
      if (_sinceChange.elapsed < _calm) return _lookAheadSoon();
      _lookAhead();
    });
  }

  /// Gets the pages and models of the next stage ready while nothing moves.
  void _lookAhead() {
    final scene = _scene;
    final presentor = _presentor;
    if (scene == null || presentor == null || !_isWarm) return;
    final at = _lookedFrom = presentor.position.value;
    final play = presentor.playthrough;
    if (at.slide >= play.slides.length) return _expect(const []);
    final isLast = at.stage + 1 >= play.stageCount(at.slide);
    if (isLast && at.slide + 1 >= play.slides.length) return _expect(const []);
    final next = Signals(overrides: _signals.overrides)
      ..patchAll(
        isLast
            ? play.worldAtEndOf(at.slide + 1, 0)
            : play.worldAtEndOf(at.slide, at.stage + 1),
      );
    final then = _lookAt(DerivedSignals(signals: next));
    _expect([
      for (final moment in [_now, then])
        for (final stance in moment.stances.values)
          if (stance.presence > 0) (stance, moment.view),
    ]);
  }

  /// Gets ready what [coming] shows, each as it is seen, and lets go of what
  /// was to come before.
  void _expect(List<(Stance, Sight)> coming) {
    _scene?.expect([for (final (stance, _) in coming) stance]);
    final wanted = <Solid>{};
    for (final (stance, view) in coming) {
      if (stance.solid.page == null) continue;
      if (!_views.containsKey(stance.solid)) wanted.add(stance.solid);
      pictureOf(stance.solid).refresh(
        stance.dotsPerPixel(view, _dotsPerPixel * size.height / view.height),
      );
    }
    this.coming?.value = wanted.toList();
    _dropPictures();
  }

  void _forgetSignals() {
    for (final subscription in _heard.values) {
      subscription.cancel();
    }
    _heard.clear();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _all.add(this);
    SchedulerBinding.instance.addTimingsCallback(Pace.shared.took);
    _joinClock();
    _changed();
  }

  @override
  void detach() {
    _all.remove(this);
    SchedulerBinding.instance.removeTimingsCallback(Pace.shared.took);
    _forgetSignals();
    _leaveClock();
    _card.stop();
    _moment = null;
    super.detach();
  }

  @override
  void dispose() {
    _lent.dispose();
    _opening?.dispose();
    _picture = null;
    for (final picture in _pagePictures.values) {
      picture.dispose();
    }
    _pagePictures.clear();
    _notice.dispose();
    _giveUpDrawing?.call();
    _scene?.dispose();
    _scene = null;
    super.dispose();
  }

  _Moment? _moment;

  /// How things stand now.
  _Moment get _now => _moment ??= _look();

  void _changed() {
    _moment = null;
    _rest = 0;
    _sinceChange.reset();
    if (!attached) return;
    _lookAheadSoon();
    markNeedsPaint();
    for (final view in _views.values) {
      view.markNeedsPaint();
      if (view.child != null) view.markNeedsLayout();
    }
  }

  _Moment _look() {
    final reader = DerivedSignals(signals: _signals);
    final moment = _lookAt(reader);
    for (final signal in reader.dependencies) {
      _heard[signal] ??= _signals.listen<Object?>(signal, (_, _) => _changed());
    }
    _heard.removeWhere((signal, subscription) {
      if (reader.dependencies.contains(signal)) return false;
      subscription.cancel();
      return true;
    });
    return moment;
  }

  final _isFlat = Expando<bool>();
  var _shapes = Expando<_Shaped>();

  /// The shape of [solid] by what [read] gives. It is asked for anew only when
  /// something it reads has changed, and one that says the same as before
  /// stays the one it was, so that what was worked out from it serves again.
  Shape _shapeOf(Solid solid, SignalReader read) {
    final before = _shapes[solid];
    if (before != null && before.holds(read)) return before.shape;
    final reads = <bool Function(SignalReader read)>[];
    T noted<T>(Signal<T> signal) {
      final value = read(signal);
      reads.add((read) => read(signal) == value);
      return value;
    }

    final shape = solid.shape(noted);
    final kept = before != null && before.shape == shape ? before.shape : shape;
    _shapes[solid] = _Shaped(kept, reads);
    return kept;
  }

  @override
  void reassemble() {
    _shapes = Expando();
    _moment = null;
    super.reassemble();
  }

  _Moment _lookAt(DerivedSignals reader) {
    final stances = <Solid, Stance>{};
    Stance? stanceOf(Solid solid) {
      final known = stances[solid];
      if (known != null) return known;
      final whole = solid.whole;
      final under = whole == null ? null : stanceOf(whole);
      if (whole == null ? !identical(solid.space, space) : under == null) {
        return null;
      }
      final spot = reader.read(solid.place);
      final shape = _shapeOf(solid, reader.read);
      final presence = reader.read(solid.presence).clamp(0.0, 1.0);
      final lies = spot.z == 0 && spot.tilt == 0 && spot.roll == 0;
      return stances[solid] = Stance(
        solid: solid,
        toSpace: under == null
            ? spot.toParent
            : under.toSpace * spot.toParent as v.Matrix4,
        onPage: under == null
            ? spot.onPage
            : under.onPage * spot.onPage as v.Matrix4,
        presence: presence * (under?.presence ?? 1),
        shape: shape,
        isFlat:
            under != null && under.isFlat && under._isPressed ||
            (under?.isFlat ?? true) &&
                lies &&
                (spot.depth == 0 || (_isFlat[shape] ??= shape.isFlat)),
      );
    }

    reader.read(Cast.onStage).actors.whereType<Solid>().forEach(stanceOf);
    final light = reader.read(space.light);
    final view = reader
        .read(space.camera)
        .resolve(size, (solid) => _around(stanceOf(solid)));
    return _Moment(
      stances,
      view,
      light,
      behind: space.behind?.call(reader.read),
      front: space.front?.call(reader.read),
      isFlat:
          view.tilt == 0 &&
          view.turn == 0 &&
          light.isFlat &&
          stances.values.every((it) => it.isFlat || it.presence == 0),
    );
  }

  (v.Vector3, double)? _around(Stance? stance) {
    if (stance == null) return null;
    final (middle, reach) = boundsOf(stance);
    final toSpace = stance.toSpace;
    return (toSpace.transformed3(middle), reach * toSpace.getMaxScaleOnAxis());
  }

  /// From where the space is seen now.
  Sight get sight => _now.view;

  /// What [shot] shows as things stand now.
  Sight sightOf(Shot shot) =>
      shot.resolve(size, (solid) => _around(stanceOf(solid)));

  /// How everything in the space stands now.
  Iterable<Stance> get stances => _now.stances.values;

  /// How [solid] stands now, or null when it is not there.
  Stance? stanceOf(Solid solid) => _now.stances[solid];

  /// The middle of what stands as [stance] says and how far it reaches from
  /// there, in the engine's axes about the solid.
  (v.Vector3, double) boundsOf(Stance stance) =>
      _scene?.boundsOf(stance) ?? stance.shape.around;

  /// Whether it has shown its solids as drawings. A space that opens with depth
  /// stays out of sight until it can show that.
  bool _hasLain = false;

  /// Whether the solids are ordinary drawings on the slide now.
  bool get isFlat => _now.isFlat || _drawn == null && _hasLain;

  /// From the slide about [solid] to this view while it is flat, or null
  /// when the solid is not there.
  Matrix4? onPage(Solid solid) {
    final stance = _now.stances[solid];
    if (stance == null) return null;
    final view = _now.view;
    final scale = size.height / (view.height / unitsPerPixel);
    return Matrix4.identity()
      ..translateByDouble(size.width / 2, size.height / 2, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(
        -view.middle.x / unitsPerPixel,
        -view.middle.z / unitsPerPixel,
        0,
        1,
      )
      ..multiply(
        Matrix4.fromFloat64List(Float64List.fromList(stance.onPage.storage)),
      );
  }

  /// The shape of [solid] now.
  Shape shapeOf(Solid solid) => _shapeOf(solid, _signals.read);

  /// The size of the page of [solid].
  Size pageSizeOf(Solid solid) => shapeOf(solid).face;

  SpaceScene? _scene;
  _Moment? _drawn;
  ui.Image? _picture;
  final _lent = LentPictures();
  Object? _error;
  bool _waking = false;

  /// New pictures since the last change, while the light still settles.
  int _rest = 0;

  /// New pictures still to come until the light has settled after a jump.
  int _unsettled = _settling;
  static const _settling = 48;

  /// How many pictures a still takes, never more or fewer: the light goes on a
  /// little with each. Stored pictures have to be redrawn when this changes.
  static const _forStill = _settling + 1;

  /// Whether the card has built what it needs, so nothing stops when the
  /// solids come.
  bool get isWarm => _isWarm;
  bool _isWarm = false;

  /// Whether the light still has to settle after a jump before the picture can
  /// be taken for a still or a film.
  bool get _isSettling =>
      !_hasPassed &&
      (_unsettled > 0 || _settlesMirror && (_scene?.isMirroring ?? false));

  /// Whether the light still has to settle after the next picture too.
  bool _settlesOn(SpaceScene scene) =>
      _unsettled > 1 || _settlesMirror && scene.mirrorsOn;

  /// Whether the last picture only brought the light further. An export waits
  /// for the one after which the light is at rest, so it alone is drawn.
  bool _isUnseen = false;

  /// Whether a test looks at every picture, also while the light of an export
  /// still settles.
  @visibleForTesting
  bool isWatched = false;

  /// Whether the mirrors of a room settle with the rest after a jump, instead
  /// of a little with every picture as they do in a move.
  bool get _settlesMirror => _screen.use != DrawnFor.film || _isAnew;
  bool _isAnew = true;

  /// Whether a picture is still to come for something that changed.
  bool _owes = false;

  /// When the picture that shows was drawn, by the clock of the frames.
  Duration? _drawnAt;

  /// Whether all there is to see now can be drawn: once the solids show they
  /// go on with the pages they have, and before that every page has to be as
  /// it is on the slide. For an export it always has to be.
  bool get _canShow {
    final scene = _scene;
    if (scene == null || !_isWarm) return false;
    final mayBeOld = _drawn != null && _screen.isLive;
    return mayBeOld ? scene.isThere : scene.isReady;
  }

  /// How long ago the bounced light takes the last picture to be, or null for as
  /// long as it was. An export cannot go by the clock, or its light would depend
  /// on how fast the computer is: a film goes on by a frame of the talk, and a
  /// still by the longest step the light knows, as it only has to come to rest.
  double? get _seconds => switch (_screen.use) {
    DrawnFor.audience => null,
    DrawnFor.film => 1 / 60,
    DrawnFor.still || DrawnFor.glance => .1,
  };

  /// Whether the picture shows everything as it stands now, with its light at
  /// rest.
  @override
  bool get isReady =>
      _isLeftOut ||
      error != null && identical(error, _told) ||
      _now.isFlat && _hasLayers ||
      _isDone && !isDrawing;

  bool get _isDone =>
      error == null &&
      _canShow &&
      _scene!.isReady &&
      !_owes &&
      identical(_drawn, _now) &&
      !_isSettling;

  /// Whether a still is as it stays. With more pictures it would depend on how
  /// often it was asked for.
  bool get _isTaken => _screen.use == DrawnFor.still && _isDone && !isWatched;

  /// Whether the card still works on the last picture of an export. The next
  /// one waits for it: a queue of them would hold up everything else that is
  /// asked of the card, such as the page a solid shows.
  bool get isDrawing => _isDrawing;
  bool _isDrawing = false;
  VoidCallback? _giveUpDrawing;

  late final _card = CardWatch(() {
    if (attached) markNeedsPaint();
  });

  /// Whether what the space draws around its solids is on the slide as it is
  /// now. It may have to load first, also while the solids lie flat.
  bool get _hasLayers =>
      space.behind == null && space.front == null || identical(_layered, _now);

  /// What [Space.behind] and [Space.front] last drew.
  _Moment? _layered;

  /// The pictures that are left, and before those what has to load and the
  /// graphics card to get ready.
  @override
  int get stepsLeft {
    if (isReady) return 0;
    final scene = _scene;
    final loads = scene == null ? 1 << 20 : scene.toLoad;
    return (loads + (_isWarm ? 0 : 1)) * 10000 +
        _unsettled +
        (scene?.toMirror ?? 0) +
        1;
  }

  @override
  String get waitsFor {
    final scene = _scene;
    final what = scene == null
        ? "the scene to load"
        : !_isWarm && scene.isReady
        ? "the graphics card to get ready"
        : !scene.isReady
        ? scene.waitsFor
        : _isDone
        ? "the graphics card to finish"
        : "lighting and reflections to finish "
              "(${_frames(max(0, _unsettled), "lighting")} and "
              "${_frames(scene.toMirror, "reflection")} left)";
    return '$what in 3D scene "${space.name}"';
  }

  static String _frames(int count, String kind) =>
      "$count $kind ${count == 1 ? "frame" : "frames"}";

  /// Why the solids cannot be shown, or null.
  @override
  Object? get error =>
      _error ??
      _scene?.error ??
      (_card.isStuck ? const StuckCard() : null) ??
      (_isLeftOut ? "Open the talk to see the 3D scene." : null);

  /// Whether nobody opened the talk, so that what needs the card stays away.
  bool get _isLeftOut =>
      _screen.use == DrawnFor.glance && !(_now.isFlat && _hasLayers);

  /// Shows on the slide that [error] is in the way.
  void _fail(Object error, StackTrace stack) {
    _error = error;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: "presentor_3d",
        context: ErrorDescription('while getting "${space.name}" ready'),
      ),
    );
  }

  /// Ends once the window shows the app, or when this is no longer on a slide.
  ///
  /// Getting 3D ready holds up every frame and every picture that comes after
  /// it. So what the app opens with goes first, when it waits for that. On Linux
  /// a window is one dot large until its first frame is there, and stays black
  /// until the next one has its real size.
  Future<void> _appIsSeen() async {
    final binding = WidgetsBinding.instance;
    bool isOpen() =>
        binding.sendFramesToEngine &&
        _screen.window.physicalSize.shortestSide > 1;
    if (isOpen()) return;
    while (attached && !isOpen()) {
      await binding.endOfFrame;
    }
    for (var frame = 0; attached && frame < _framesToShow; frame++) {
      await binding.endOfFrame;
    }
  }

  /// The frame in the real size of the window, and the one in which the window
  /// shows it.
  static const _framesToShow = 2;

  Future<void> _wake() async {
    if (_waking || _scene != null || _error != null || !attached) return;
    if (_screen.use == DrawnFor.glance) return;
    _waking = true;
    try {
      await _appIsSeen();
      if (!attached) return;
      final loads = outside(() async => space.loads?.call())..ignore();
      final engine = await Engine.load();
      await loads;
      if (!attached) return;
      _scene = SpaceScene(engine, pageChanged);
      _error = null;
    } on Object catch (error, stack) {
      _fail(error, stack);
    } finally {
      _waking = false;
    }
    if (attached) _changed();
  }

  bool _asked = false;

  /// A page or a model has something new to show.
  void pageChanged() {
    _owes = true;
    if (_asked) return;
    _asked = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _asked = false;
        if (!attached) return;
        if (_drawn == null) return _changed();
        _rest = 0;
        markNeedsPaint();
      })
      ..ensureVisualUpdate();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performResize() {
    super.performResize();
    _moment = null;
  }

  /// Whether it has let go of everything on the graphics card.
  bool get holdsNothing => _scene == null && _pagePictures.isEmpty;

  /// The solids as the engine draws them, for looking at what they hold.
  SpaceScene? get scene => _scene;

  final _notice = TextPainter(
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
  );

  /// The error the slide tells of.
  Object? _told;

  /// Says on the slide that something is missing, until a click brings it.
  void _paintError(Canvas canvas, Offset offset) {
    _told = error;
    _notice
      ..text = TextSpan(
        text: switch (error) {
          NoDepth() => "This app can't show 3D. You can continue without it.",
          StuckCard() =>
            "The graphics card isn't responding. You can continue without 3D.",
          null => "The 3D scene is still loading. You can continue.",
          _ => "The 3D scene didn't load. Click here to try again.",
        },
        style: const TextStyle(color: Color(0xffffffff), fontSize: 26),
      )
      ..layout(maxWidth: size.width - 48);
    final box = _noticeBox;
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.shift(offset), const Radius.circular(12)),
      Paint()..color = const Color(0xe6402020),
    );
    _notice.paint(canvas, offset + box.topLeft + const Offset(24, 14));
  }

  Rect get _noticeBox => Rect.fromCenter(
    center: Offset(size.width / 2, size.height - 80),
    width: _notice.width + 48,
    height: _notice.height + 28,
  );

  /// Tries again to load what did not come.
  void retry() {
    if (_error != null) {
      _error = null;
      unawaited(_wake());
    }
    _scene?.retry();
    _changed();
  }

  @override
  bool hitTestSelf(Offset position) =>
      error != null &&
      error is! NoDepth &&
      error is! StuckCard &&
      !_isLeftOut &&
      _noticeBox.contains(position);

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is PointerUpEvent) retry();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _wake();
    final scene = _scene;
    if (scene != null && !size.isEmpty) _prepare(scene);
    if (_isOpening && !_isLeftOut) {
      _paintOpening(context.canvas, offset);
    } else {
      _paintAll(context.canvas, offset);
    }
    if (_scene != null) _layered = _seen;
    if ((error != null || _isLate) && !_isLeftOut) {
      _paintError(context.canvas, offset);
    }
  }

  void _paintAll(Canvas canvas, Offset offset) {
    _paintLayer(_seen.behind, canvas, offset);
    _paintSolids(canvas, offset);
    _paintLayer(_seen.front, canvas, offset);
  }

  /// Draws a new picture when there is a turn for one.
  void _prepare(SpaceScene scene) {
    final now = _now;
    if (now.isFlat) {
      _hasLain = true;
      _drawn = null;
      _endBetween?.call();
      _endBetween = null;
      if (!_isWarm) _warm(scene);
      return;
    }
    _breath.isUrgent = true;
    if (!_isWarm) return _warm(scene);
    if (_screen.isLive) _endBetween ??= _presentor?.playBetweenFrames();
    if (_isTurn) _draw(scene, now);
    if (_drawn == null || _isTaken) return;
    if (_rest <= _settling || scene.isMirroring || !identical(_drawn, now)) {
      return _goOn();
    }
    if (_screen.isLive) Pace.shared.rest();
  }

  /// Draws what is behind or in front of the solids as it was for the picture
  /// of them.
  void _paintLayer(SpaceBackdrop? layer, Canvas canvas, Offset offset) {
    if (layer == null || _scene == null || size.isEmpty) return;
    if (_drawn == null && !isFlat) return;
    canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..clipRect(Offset.zero & size);
    layer(canvas, viewpointOf(_seen.view, size));
    canvas.restore();
  }

  void _paintSolids(Canvas canvas, Offset offset) {
    final picture = _picture;
    if (picture == null || _drawn == null || _isUnseen) return;
    canvas.drawImageRect(
      picture,
      Offset.zero & Size(picture.width.toDouble(), picture.height.toDouble()),
      offset & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _goOn() => SchedulerBinding.instance.scheduleFrameCallback((_) {
    if (attached) markNeedsPaint();
  });

  int _refresh = 0;

  /// Whether a new picture comes at this refresh of the screen.
  ///
  /// The light goes on from picture to picture. So a film gets one for each of
  /// its frames and as many more as that frame needs to settle, never one for
  /// a frame of Flutter that something else asked for.
  bool get _isTurn => switch (_screen.use) {
    _ when _drawn == null => true,
    DrawnFor.audience => _refresh++ % Pace.shared.step.every == 0,
    _ when _isDrawing => false,
    DrawnFor.still => !_isTaken,
    DrawnFor.glance => true,
    DrawnFor.film => !_isDone || _drawnAt != _frameTime,
  };

  Duration get _frameTime => SchedulerBinding.instance.currentFrameTimeStamp;

  int get _frame =>
      SchedulerBinding.instance.platformDispatcher.frameData.frameNumber;

  double get _dotsPerPixel =>
      _screen.ratio * getTransformTo(null).getMaxScaleOnAxis();

  void _bring(SpaceScene scene, _Moment now, double ratio, {Light? light}) =>
      scene.follow(
        now.stances.values,
        now.view,
        light ?? now.light,
        (solid) => _views.containsKey(solid) ? pictureOf(solid) : null,
        isMoving: _screen.isLive && _drawn != null,
        takesTurns: _drawn != null && (_screen.isLive || !_settlesMirror),
        standsAlone: _screen.use == DrawnFor.still,
        isExact: !_screen.isLive,
        dotsPerUnit: ratio * size.height / now.view.height,
        page: size,
        within: space.within,
      );

  void _draw(SpaceScene scene, _Moment now) {
    var ratio = _dotsPerPixel;
    final pace = Pace.shared;
    void Function(Duration work)? tellPace;
    if (_screen.isLive) {
      pace.open(
        refreshes: _screen.window.display.refreshRate,
        dots: size.width * size.height * ratio * ratio,
      );
      tellPace = pace.asked(frame: _frame, isBehind: isCardBehind);
      ratio *= pace.step.dots;
    }
    final standsAlone =
        _screen.use == DrawnFor.still && !identical(now, _drawn);
    if (standsAlone) scene.startAnew(now.light);
    if (standsAlone || _hasPassed || now.isFarFrom(_drawn)) {
      _unsettled = standsAlone ? _forStill : _settling;
      _hasPassed = false;
      _isAnew = true;
    }
    _bring(scene, now, ratio);
    _owes = true;
    if (!_canShow && error == null) return;
    _asDrawn = now;
    if (_screen.isPassing?.value ?? false) return _pass();
    _isUnseen = !_screen.isLive && !isWatched && _settlesOn(scene);
    scene.present(this, ratio, isUnseen: _isUnseen, seconds: _seconds);
    if (tellPace != null) {
      _card.look();
      whenCardIsDone(tellPace);
      return;
    }
    _isDrawing = true;
    _giveUpDrawing = whenCardIsDone((_) => _isDrawing = false);
  }

  /// Goes on as if the card had made the picture, with its light at rest. The
  /// first one that it does make starts that light anew.
  void _pass() {
    _takeAsDrawn();
    _isUnseen = true;
    _rest = 0;
    _hasPassed = true;
  }

  /// Whether the last picture was only passed.
  bool _hasPassed = false;

  /// Whether it gets the card ready now, or waits for it to do so.
  bool get isWarming => _isWarming;
  bool _isWarming = false;

  /// The faintest light there is. The light that bounces around is remembered
  /// from picture to picture, so getting ready in a bright one would make the
  /// first pictures too bright.
  static final _firstLight = Light.lerp(Light.page, const Light(), .001);

  /// Gets everything ready that the solids need, while the slide still shows
  /// them as drawings. The pages and models come first, and each that has come
  /// calls for another look.
  void _warm(SpaceScene scene) {
    if (_isWarming || _error != null) return;
    final now = _now;
    _bring(
      scene,
      now,
      _dotsPerPixel,
      light: now.light.isFlat ? _firstLight : null,
    );
    if (!scene.isReady && error == null) return;
    unawaited(_warmUp(scene));
  }

  /// A still starts anew and nobody waits for it, so it only needs the next
  /// frame: what the card has to build comes with its first picture.
  Future<void> _warmUp(SpaceScene scene) async {
    _isWarming = true;
    try {
      if (_screen.use != DrawnFor.still) {
        await scene.warmUp(
          _screen.isLive
              ? () {
                  _slices++;
                  _card.look();
                  return _breath();
                }
              : null,
        );
      } else {
        await null;
      }
      _isWarm = true;
    } on Object catch (error, stack) {
      if (identical(_scene, scene)) _fail(error, stack);
    } finally {
      _isWarming = false;
    }
    if (attached) _changed();
  }

  _Moment? _asDrawn;

  @override
  Rect2D get bounds => Rect2D.fromLTWH(0, 0, size.width, size.height);

  gpu.Texture? _shown;

  /// Called whenever there is a new picture, for measuring.
  VoidCallback? onDrawn;

  @override
  void present(
    gpu.Texture texture,
    int viewIndex,
    Rect2D source,
    Rect2D destination,
    SamplingQuality quality,
  ) {
    if (identical(texture, _shown)) return;
    _shown = texture;
    _scene?.hasDrawn();
    onDrawn?.call();
    _takeAsDrawn();
    _unsettled--;
    _rest++;
    if (!_isSettling) _isAnew = false;
    _picture = _lent.of(texture);
  }

  void _takeAsDrawn() {
    _drawn = _asDrawn;
    _drawnAt = _frameTime;
    _owes = false;
  }

  _Moment get _seen => _drawn ?? _now;

  /// Where [point] of [solid] is in the picture, in the engine's axes about
  /// the solid times pixels, or null when it is not in the picture.
  Projected? project(Solid solid, v.Vector3 point) {
    final moment = _seen;
    final stance = moment.stances[solid];
    if (stance == null || stance.presence == 0) return null;
    final seen = moment.view.project(
      stance.toSpace.transformed3(enginePoint(point.x, point.y, point.z)),
      size,
    );
    return seen == null ? null : Projected(seen.$1, seen.$2);
  }

  /// Draws what stands nearer than [away] over [canvas] again.
  void paintNearer(Canvas canvas, double away) {
    final scene = _scene;
    final picture = _picture;
    if (scene == null || picture == null || _drawn == null) return;
    scene.wantAway(pageChanged);
    if (_isUnseen) return;
    scene.paintNearer(canvas, size, picture, away - _onSurface);
  }

  /// How far behind a surface, in engine units, a flat thing still is on it,
  /// so a label at a point of a side is not cut by that side.
  static const _onSurface = .2;

  /// The nearest solid at [position], or null for none.
  SolidHit? hit(Offset position) {
    if (isFlat) return _hitFlat(position);
    final moment = _drawn;
    final scene = _scene;
    if (moment == null || scene == null) return null;
    final found = scene.hit(position, size);
    if (found == null) return null;
    final (solid, spot) = found;
    final page = shapeOf(solid).face;
    Matrix4? toPage;
    if (spot != null && !page.isEmpty) {
      Offset? next(Offset step) {
        for (final way in [1.0, -1.0]) {
          final beside = scene.hit(position + step * way, size);
          if (beside == null || !identical(beside.$1, solid)) continue;
          final there = beside.$2;
          if (there != null) return (there - spot) * way;
        }
        return null;
      }

      final across = next(const Offset(1, 0));
      final down = next(const Offset(0, 1));
      if (across != null && down != null) {
        final at = spot.scale(page.width, page.height);
        final a = across.scale(page.width, page.height);
        final b = down.scale(page.width, page.height);
        toPage = Matrix4(
          a.dx,
          a.dy,
          0,
          0, //
          b.dx,
          b.dy,
          0,
          0, //
          0,
          0,
          1,
          0, //
          at.dx,
          at.dy,
          0,
          1,
        )..translateByDouble(-position.dx, -position.dy, 0, 1);
      }
    }
    return SolidHit(solid, toPage);
  }

  SolidHit? _hitFlat(Offset position) {
    for (final stance in _now.stances.values.toList().reversed) {
      if (stance.presence == 0) continue;
      final place = Matrix4.tryInvert(onPage(stance.solid)!);
      if (place == null) continue;
      final at = MatrixUtils.transformPoint(place, position);
      if (!stance.shape.footprint.any((it) => it.$1.contains(at))) continue;
      final page = stance.shape.face;
      return SolidHit(
        stance.solid,
        Matrix4.translationValues(page.width / 2, page.height / 2, 0)
          ..multiply(place),
      );
    }
    return null;
  }
}

extension on Stance {
  /// Whether the solid itself has no height, so that its parts lie in it.
  bool get _isPressed => toSpace.getColumn(1).length < Spot.flat * 2;
}
