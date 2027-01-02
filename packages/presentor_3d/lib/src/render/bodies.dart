import "dart:async";
import "dart:math";
import "dart:ui" as ui;

import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:flutter_scene/scene.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/render/bounce.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/page_picture.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_3d/src/shape.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";
import "package:vector_math/vector_math.dart";

/// The solids of one view as the engine draws them.
class SpaceScene {
  /// Creates an empty scene; [_changed] is called when something in it, such
  /// as a model, has become ready to show.
  SpaceScene(this._engine, this._changed) : _away = AwayPass(_engine.shaders) {
    _scene
      ..toneMapping = ToneMappingMode.pbrNeutral
      ..skyEnvironment = SkyEnvironment(_sky)
      ..directionalLight = _sun
      ..renderQuality.tier = RenderQualityTier.high
      ..renderQuality.adaptive = false
      // The pace chooses which refreshes get a picture. The engine only steps
      // in for a card that is stuck.
      ..maxGpuFramesInFlight = 3
      ..ambientOcclusion.method = AmbientOcclusionMethod.groundTruth
      ..ambientOcclusion.radius = .3
      ..ambientOcclusion.power = 1
      ..ambientOcclusion.specularMode = SpecularAmbientOcclusionMode.simple
      ..addRenderPass(PagesPass(_engine.shaders, () => _pages))
      ..addRenderPass(_away)
      ..add(Node()..addComponent(_volume))
      ..globalIllumination.volumeMode = IrradianceVolumeMode.component
      ..globalIllumination.receiver = IrradianceFieldReceiver.sphericalHarmonics
      ..globalIllumination.feed = IrradianceFeed.screenSpace
      ..globalIllumination.hysteresis = .8
      ..globalIllumination.enabled = false;
  }

  final Engine _engine;
  final VoidCallback _changed;
  final Scene _scene = Scene();
  late final _bounce = Bounce(_scene);
  final _volume = IrradianceVolumeComponent(resolution: Vector3(14, 6, 10));

  /// What smooth things in a room mirror, or null on an open page.
  ReflectionProbeComponent? _room;
  (Light, int)? _mirrored;
  int _toMirror = 0;
  final AwayPass _away;
  ui.FragmentShader? _cover;
  final _bodies = <Solid, _Body>{};
  final _pages = <PagePicture>{};

  final _sky = GradientSkySource(
    zenithColor: Sky.day.zenith.linear,
    horizonColor: Sky.day.horizon.linear,
    groundColor: Sky.day.ground.linear,
    sunColor: Vector3.zero(),
  );
  Sky _skyShown = Sky.day;

  void _paintSky(Sky sky) {
    if (sky == _skyShown) return;
    _skyShown = sky;
    _sky
      ..zenithColor = sky.zenith.linear
      ..horizonColor = sky.horizon.linear
      ..groundColor = sky.ground.linear;
    _scene.skyEnvironment!.invalidate();
  }

  final _sun = DirectionalLight(
    castsShadow: true,
    cacheStaticShadows: false,
    shadowCascadeCount: 2,
    shadowFilter: DirectionalShadowFilter.pcss,
  );

  PerspectiveCamera? _camera;
  bool _wantsAway = false;

  /// The middle of what [stance] shows and how far it reaches from there, in
  /// the engine's axes about the solid, or null when its shape knows that.
  (Vector3, double)? boundsOf(Stance stance) =>
      _bodies[stance.solid]?.boundsWith(stance.shape);

  /// The solids that come soon and do not show yet.
  final _expected = <Solid>{};

  /// How many solids it holds, those that come soon included.
  int get held => _bodies.length;

  /// Loads what the solids of [stances] need, which come soon, and lets go of
  /// those that were to come before and are not among them.
  void expect(List<Stance> stances) {
    final coming = {for (final stance in stances) stance.solid};
    for (final solid in _expected.difference(coming)) {
      _expected.remove(solid);
      _bodies.remove(solid)?.dispose();
    }
    for (final stance in stances) {
      if (_bodies.containsKey(stance.solid)) continue;
      _expected.add(stance.solid);
      _bodies[stance.solid] = _Body(_scene, _changed)..prepare(stance.shape);
    }
  }

  /// Brings every solid, the camera and the light to where they are now. While
  /// it [isMoving] a page is drawn anew only when it changes or is far too
  /// coarse, as that may take longer than a frame. While it [takesTurns] the
  /// heavy parts of the light come one at a time over the pictures. One that
  /// [standsAlone] is a still, which [startAnew] came before. Where it
  /// [isExact] the light follows even what cannot be seen.
  /// [dotsPerUnit] is how many dots of the screen one unit of the engine
  /// covers in the middle of the picture.
  void follow(
    Iterable<Stance> stances,
    Sight view,
    Light light,
    PagePicture? Function(Solid solid) pictureOf, {
    required double dotsPerUnit,
    required ui.Size page,
    ((double, double, double), (double, double, double))? within,
    bool isMoving = false,
    bool takesTurns = false,
    bool standsAlone = false,
    bool isExact = false,
  }) {
    if (within == null) {
      _reach(page);
    } else {
      _reachWithin(within);
    }
    final hasLamps = stances.any((it) => it.shape.lamps.isNotEmpty);
    final gone = _bodies.keys.toSet()..removeAll(_expected);
    _pages.clear();
    for (final stance in stances) {
      if (stance.presence <= 0) continue;
      gone.remove(stance.solid);
      _expected.remove(stance.solid);
      final body = _bodies[stance.solid] ??= _Body(_scene, _changed);
      final page = pictureOf(stance.solid);
      if (page != null && stance.solid.page != null) {
        _pages.add(page);
        page.refresh(
          stance.dotsPerPixel(view, dotsPerUnit),
          isMoving: isMoving,
          standsAlone: standsAlone,
        );
      }
      body.follow(
        stance,
        _sink * stance.toSpace as Matrix4,
        light,
        stance.solid.page == null ? null : page,
        keepsShadows: hasLamps,
      );
    }
    for (final solid in gone) {
      _bodies.remove(solid)!.dispose();
    }
    if (!light.isFlat) {
      _bounce.follow(
        [
          for (final stance in stances)
            if (stance.presence > .5)
              (stance.shape, _sink * stance.toSpace as Matrix4),
        ],
        room: _roomBox,
        waits: _mirror(
          light,
          stances,
          takesTurns: takesTurns,
          standsAlone: standsAlone,
        ),
        isExact: isExact,
      );
    }
    _light(
      light,
      farthest: max(_groundIn(view), _acrossRoomFrom(view.eye)),
      softness: page.height * unitsPerPixel * _sunSize,
    );
    _camera = PerspectiveCamera(
      position: _sink.transformed3(view.eye),
      target: _sink.transformed3(view.middle),
      up: view.up,
      fovRadiansY: view.lens * degrees2Radians,
      fovNear: max(.02, view.distance * .02),
      fovFar: view.distance * 12 + 100,
    );
    _away
      ..wanted = _wantsAway
      ..far = view.distance * 4 + 20;
  }

  /// Lets light bounce in the room above the page. The light fades to that of
  /// the open sky over the outermost cell, so the page lies a cell inside.
  void _reach(ui.Size page) {
    final wide = page.width * unitsPerPixel;
    final deep = page.height * unitsPerPixel;
    final cells = _volume.resolution - Vector3.all(1);
    final cell = Vector3(
      wide / (cells.x - 2 * _margin),
      deep / 2 / (cells.y - 1),
      deep / (cells.z - 2 * _margin),
    );
    final extents = Vector3(
      cell.x * cells.x,
      cell.y * cells.y,
      cell.z * cells.z,
    )..scale(.5);
    if (_volume.extents == extents) return;
    _volume
      ..extents = extents
      ..node.localTransform = Matrix4.translationValues(
        wide / 2,
        extents.y - cell.y,
        deep / 2,
      );
    _sink.setTranslationRaw(0, -cell.y * .35, 0);
  }

  static const _margin = 1.3;

  /// Lets light bounce between two corners of a box instead, with about as
  /// many cells as the room above the page has. What stands on an open page
  /// has the same light all around it, but a room has walls, so there every
  /// surface asks which of the light around it can reach it.
  void _reachWithin(((double, double, double), (double, double, double)) box) {
    final ((ax, ay, az), (bx, by, bz)) = box;
    final a = enginePoint(ax, ay, az);
    final b = enginePoint(bx, by, bz);
    final size = (b - a)..absolute();
    _roomBox = (Vector3.zero(), Vector3.zero());
    Vector3.min(a, b, _roomBox!.$1);
    Vector3.max(a, b, _roomBox!.$2);
    final cell = pow(size.x * size.y * size.z / _cells, 1 / 3);
    double count(double length) => (length / cell).ceilToDouble().clamp(4, 22);
    final counts = Vector3(count(size.x), count(size.y), count(size.z));
    // The outermost cell fades to the light of the open sky, so that one lies
    // around the box.
    final extents = (size + (size.clone()..divide(counts)) * 2).scaled(.5);
    if (_volume.extents == extents) return;
    _volume
      ..extents = extents
      ..resolution = counts + Vector3.all(3)
      ..node.localTransform = Matrix4.translation((a + b).scaled(.5));
    _sink.setIdentity();
    _scene
      ..globalIllumination.receiver = IrradianceFieldReceiver.full
      ..ambientOcclusion.radius = _roomReach
      ..ambientOcclusion.power = 1.5;
    final room = _room;
    if (room != null) _scene.remove(room.node);
    _room = ReflectionProbeComponent(
      extents: size.scaled(.5),
      perSurface: true,
      affectDiffuse: false,
      near: .02,
    );
    _scene.add(
      Node(localTransform: Matrix4.translation((a + b).scaled(.5)))
        ..addComponent(_room!),
    );
  }

  /// The lowest and the highest corner of the room, or null on an open page.
  (Vector3, Vector3)? _roomBox;

  /// How far the furthest corner of the room is from [eye]. Close to something
  /// in a room its floor still shows, so shadows have to reach that far.
  double _acrossRoomFrom(Vector3 eye) {
    final room = _roomBox;
    if (room == null) return 0;
    final (from, to) = room;
    final least = (eye - from)..absolute();
    final most = (eye - to)..absolute();
    Vector3.max(least, most, most);
    return most.length;
  }

  static const _untilSettled = 144;

  /// How far things in a room take light from each other in the smallest folds.
  /// The bounced light knows what is larger than its cells.
  static const _roomReach = 1.6;

  /// Has the room mirror itself again when its light or what stands in it has
  /// become visibly different, until the bounced light has settled too. What
  /// only moves keeps the picture it had. While it [takesTurns], one side of
  /// the room, the rays of the bounced light and neither come in one picture
  /// each, as a picture with both would be late. Tells whether the rays have to
  /// wait.
  bool _mirror(
    Light light,
    Iterable<Stance> stances, {
    required bool takesTurns,
    required bool standsAlone,
  }) {
    final room = _room;
    if (room == null) return false;
    final solids = Object.hashAllUnordered([
      for (final stance in stances)
        if (stance.presence > .5) stance.solid,
    ]);
    final (mirrored, had) = _mirrored ?? (null, null);
    if (mirrored == null || had != solids || light.showsFrom(mirrored)) {
      _mirrored = (light, solids);
      _toMirror = _untilSettled;
    }
    _step = takesTurns ? 1 : 3;
    final turn = _toMirror % 3;
    final isDue = standsAlone
        ? _toMirror == _lastSide || _toMirror > _lastSide && _showsMirrors
        : turn == 1 || !takesTurns;
    room.refreshMode = isMirroring && isDue
        ? ReflectionProbeRefreshMode.everyFrame
        : ReflectionProbeRefreshMode.onDemand;
    return isMirroring && takesTurns && turn != 0;
  }

  int _step = 1;

  /// How many pictures a still has left when the last round of six sides of its
  /// room is complete. The sides of one more round would never be seen.
  static const _lastSide = 18;

  /// Whether anything is smooth enough to show the room. Without that one look
  /// at the room is enough, as nothing in it shows an earlier one.
  bool get _showsMirrors => _bodies.values.any((it) => it.isMirror);

  /// Forgets the light, the mirrors and the drawing order of the pictures
  /// before, so that the next one starts as the first one did and never shows
  /// what was drawn earlier. In [light] that bounces the room only takes its
  /// picture when that is of use.
  void startAnew(Light light) {
    _scene
      ..invalidateGlobalIllumination()
      ..resetDrawOrder()
      ..holdShadows();
    _room?.discardCapture(waits: !light.isFlat);
    _mirrored = null;
  }

  /// Tells that a new picture has come. The engine leaves some out when the
  /// card is late, and those are no turn of the room that mirrors itself.
  void hasDrawn() {
    if (isMirroring) _toMirror = max(0, _toMirror - _step);
    if (!isMirroring) _scene.releaseShadows();
  }

  /// Whether a room still takes pictures of itself.
  bool get isMirroring => _toMirror > 0;

  /// Whether it still does after the next picture.
  bool get mirrorsOn => _toMirror > _step;

  static const _cells = 600;

  /// Moves everything a little under where the engine gathers light, which it
  /// does at whole steps from 0: in the page itself that light would be dark.
  final _sink = Matrix4.identity();

  /// How bright the page is lit: a little over 1, for the darkening that keeps
  /// highlights from burning out.
  static const _bright = 1.15;

  /// How wide the edge of a shadow gets, as a part of the height of the page.
  static const _sunSize = .0075;

  /// How far the ground in [view] is seen, so that shadows reach as far
  /// whatever stands there. What the camera looks at may stand well above it.
  static double _groundIn(Sight view) {
    final middle = cosOf(view.tilt);
    final top = cosOf(min(90, view.tilt + view.lens / 2));
    final nearness = middle <= 0 ? 0.0 : top / middle;
    return view.distance * max(2, 1.2 / max(nearness, .25));
  }

  void _light(
    Light light, {
    required double farthest,
    required double softness,
  }) {
    final color = light.sunColor.linear;
    final real = 1 - light.flat;
    final bright = _bright * light.power;
    _paintSky(light.sky);
    _sun
      ..direction = -engineWayAt(light.turn, light.tilt)
      ..color = color
      ..angularRadius = light.soft / 2 * degrees2Radians
      ..intensity = pi * bright * real * light.sun / max(.25, cosOf(light.tilt))
      // Also in light too weak for a shadow: without one the card needs
      // another program, which would stop the first move.
      ..castsShadow = !light.isFlat
      ..shadowMaxDistance = farthest
      ..shadowFadeRange = farthest * .1
      ..shadowDepthBias = farthest * .0007
      ..shadowNormalBias = farthest * .001
      ..shadowSoftness = softness * max(1, light.soft / 1.5);
    _scene
      ..environmentIntensity = bright * real * (1 - light.sun)
      ..toneMappingStrength = real
      ..filmStrength =
          real * max(light.film, (2 * (1 - light.power)).clamp(0, 1))
      // A dark picture has so few steps of light left that they would show.
      ..postProcess.dither = light.power < 1
      ..ambientOcclusion.enabled = !light.isFlat
      ..globalIllumination.enabled = !light.isFlat;
  }

  /// Whether every page and model is there as it is now.
  bool get isReady => _pages.every((page) => page.isFresh) && _hasModels;

  /// Whether every page has a picture and every model is there.
  bool get isThere => _pages.every((page) => page.isThere) && _hasModels;

  /// How many pages and models [isReady] still waits for.
  int get toLoad =>
      _pages.where((page) => !page.isFresh).length +
      _bodies.entries
          .where((it) => !_expected.contains(it.key) && it.value.isLoading)
          .length;

  /// What [isReady] waits for.
  String get waitsFor {
    if (!_hasModels) return "a model to load";
    final pages = _pages.where((page) => !page.isFresh).length;
    return "$pages ${pages == 1 ? "page" : "pages"} to be drawn";
  }

  /// How many pictures a room still needs until it mirrors itself as it is.
  int get toMirror => _toMirror;

  bool get _hasModels => _bodies.entries.every(
    (it) => _expected.contains(it.key) || !it.value.isLoading,
  );

  /// Has the graphics card build all it needs to draw the solids that
  /// [follow] brought, a piece at a time with a [breath] in between, so that
  /// they come without a stop later. Without a [breath] it is done at once.
  Future<void> warmUp(Future<void> Function()? breath) async {
    final wanted = _away.wanted;
    _away.wanted = true;
    try {
      await _scene.warmUp(
        [RenderView(camera: _camera!)],
        includeOffscreen: true,
        sliceBudget: breath == null ? null : const Duration(milliseconds: 1),
        betweenSlices: breath,
      );
    } finally {
      _away.wanted = wanted;
    }
  }

  /// Why a model of a solid that shows is not there, or null. One that comes
  /// later says so when it does.
  Object? get error => [
    for (final MapEntry(key: solid, value: body) in _bodies.entries)
      if (!_expected.contains(solid)) ?body.error,
  ].firstOrNull;

  /// Loads the models again that did not come.
  void retry() {
    for (final body in _bodies.values) {
      body.retry();
    }
  }

  /// Draws the solids for [presenter] with [ratio] dots per pixel. Of one that
  /// [isUnseen] only the light and the mirrors are worked out, which the
  /// pictures after it go on from. It comes [seconds] after the last one, or null
  /// for the time that passed.
  void present(
    ViewPresenter presenter,
    double ratio, {
    required bool isUnseen,
    required double? seconds,
  }) {
    if (seconds != null) _scene.update(seconds);
    _scene
      ..isUnseen = isUnseen
      ..presentView(
        _camera!,
        presenter,
        viewport: presenter.bounds,
        pixelRatio: ratio,
      );
  }

  /// Something flat stands among the solids, so the picture has to say how
  /// far away everything is; [asked] is called when it did not yet.
  void wantAway(VoidCallback asked) {
    if (_wantsAway) return;
    _wantsAway = true;
    asked();
  }

  /// Draws what in [picture] is nearer than [away] over a flat thing again.
  void paintNearer(
    ui.Canvas canvas,
    ui.Size size,
    ui.Image picture,
    double away,
  ) {
    final image = _away.picture;
    if (image == null) return;
    final shader = (_cover ??= _engine.cover.fragmentShader())
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, image.width.toDouble())
      ..setFloat(3, image.height.toDouble())
      ..setFloat(4, _away.far)
      ..setFloat(5, away)
      ..setImageSampler(0, picture, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(1, image);
    canvas.drawRect(ui.Offset.zero & size, ui.Paint()..shader = shader);
  }

  /// The nearest solid at [position] of a view of [size], and where on its
  /// page from 0 to 1 that is, or null for the page when it is beside it.
  (Solid, ui.Offset?)? hit(ui.Offset position, ui.Size size) {
    final camera = _camera;
    if (camera == null) return null;
    final ray = camera.screenPointToRay(
      Vector2(position.dx, position.dy),
      Size2D(size.width, size.height),
    );
    final found = _scene.raycast(ray);
    if (found == null) return null;
    for (final MapEntry(key: solid, value: body) in _bodies.entries) {
      if (!body.holds(found.node)) continue;
      final uv = body.pieceOf(found.node)?.top ?? false ? found.uv : null;
      return (solid, uv == null ? null : ui.Offset(uv.x, uv.y));
    }
    return null;
  }

  /// How many textures its bounced light holds.
  int get lightTextures => _scene.fragmentLight?.heldTextures ?? 0;

  /// Whether the light that bounces around stays as it is, since nothing it
  /// meets has changed for a while.
  bool get isLightAtRest => _scene.fragmentLight?.isAtRest ?? false;

  /// Lets go of everything on the graphics card.
  void dispose() {
    for (final body in _bodies.values) {
      body.dispose();
    }
    _bodies.clear();
    _pages.clear();
    _away.dispose();
    _cover?.dispose();
    _scene.dispose();
  }
}

/// One solid in the engine.
class _Body {
  _Body(this._scene, this._changed) {
    _scene.add(_node);
  }

  final Scene _scene;
  final VoidCallback _changed;
  final Node _node = Node();
  final _pieces = <_PieceBody>[];
  final _models = <_ModelBody>[];
  final _lamps = <_LampBody>[];
  Shape? _shape;

  /// Whether a model of it is still on its way.
  bool get isLoading => _models.any((it) => it.isLoading);

  /// Whether a part of it may be smooth enough to show what stands around it, as
  /// the engine has it: from a roughness of .4 on nothing of the room is left.
  /// Grain makes patches smoother, and a model has its own materials.
  bool get isMirror =>
      _models.isNotEmpty ||
      _pieces.any((it) {
        final surface = it.piece.surface;
        return surface.rough < .4 || surface.grain != null;
      });

  /// Why a model of it is not there, or null.
  Object? get error => _models.map((it) => it.error).nonNulls.firstOrNull;

  /// Loads the models again that did not come.
  void retry() {
    for (final model in _models) {
      if (model.error != null) model.load();
    }
  }

  /// What its models and the rest of [shape] reach, or null without models
  /// that are there.
  (Vector3, double)? boundsWith(Shape shape) {
    final models = _models.map((it) => it.bounds).nonNulls;
    if (models.isEmpty) return null;
    return [
      ...models,
      if (shape.footprint.isNotEmpty) shape.around,
    ].reduce(_around);
  }

  /// The smallest ball around two others, each its middle and its radius.
  static (Vector3, double) _around((Vector3, double) a, (Vector3, double) b) {
    final apart = a.$1.distanceTo(b.$1);
    if (apart + b.$2 <= a.$2) return a;
    if (apart + a.$2 <= b.$2) return b;
    final radius = (apart + a.$2 + b.$2) / 2;
    final way = (b.$1 - a.$1).scaled((radius - a.$2) / apart);
    return (a.$1 + way, radius);
  }

  /// Whether [node] is a surface of this solid or a part of its model.
  bool holds(Node node) {
    for (Node? at = node; at != null; at = at.parent) {
      if (identical(at, _node)) return true;
    }
    return false;
  }

  Piece? pieceOf(Node node) =>
      _pieces.firstWhereOrNull((it) => identical(it.node, node))?.piece;

  /// Makes its form without showing it yet.
  void prepare(Shape shape) {
    _node.visible = false;
    _reshape(shape);
  }

  /// Brings it to where it is now. With [keepsShadows] the shadows that lamps
  /// throw of it are kept from picture to picture while it stands still.
  void follow(
    Stance stance,
    Matrix4 place,
    Light light,
    PagePicture? page, {
    required bool keepsShadows,
  }) {
    _node.visible = true;
    if (stance.shape != _shape) _reshape(stance.shape);
    _node.localTransform = place;
    for (final piece in _pieces) {
      piece.color(
        stance.presence,
        light.flat,
        piece.piece.top ? page?.source : null,
        place,
      );
      piece.node.shadowStatic = keepsShadows && !piece.isBending;
    }
    for (final lamp in _lamps) {
      lamp.shine(stance.presence * (1 - light.flat));
    }
    for (final model in _models) {
      model.follow(stance.presence, light.flat);
    }
  }

  void _reshape(Shape shape) {
    final first = _shape == null;
    _shape = shape;
    _stand(shape.models);
    _hang(shape.lamps);
    final pieces = shape.pieces;
    final fits =
        !first &&
        pieces.length == _pieces.length &&
        pieces.indexed.every((it) => _pieces[it.$1].fits(it.$2));
    if (fits) {
      for (final (index, piece) in pieces.indexed) {
        _pieces[index].become(piece);
      }
      return;
    }
    _clearForm();
    for (final piece in pieces) {
      final body = _PieceBody(piece);
      _pieces.add(body);
      _node.add(body.node);
    }
  }

  void _hang(List<LampForm> lamps) {
    if (listEquals([for (final lamp in _lamps) lamp.form], lamps)) return;
    for (final lamp in _lamps) {
      _node.remove(lamp.node);
    }
    _lamps
      ..clear()
      ..addAll(lamps.map(_LampBody.new));
    for (final lamp in _lamps) {
      _node.add(lamp.node);
    }
  }

  /// Brings the models of its shape to [forms]. One that was there already
  /// is not loaded again, wherever it stands now.
  void _stand(List<ModelForm> forms) {
    final left = _models.toList();
    _models.clear();
    for (final form in forms) {
      final known = left.firstWhereOrNull((it) => it.fits(form));
      left.remove(known);
      if (known != null) {
        _models.add(known..become(form));
        continue;
      }
      final model = _ModelBody(form, _changed);
      _models.add(model);
      _node.add(model.node);
    }
    for (final model in left) {
      model.dispose();
      _node.remove(model.node);
    }
  }

  void _clearForm() {
    for (final piece in _pieces) {
      _node.remove(piece.node);
    }
    _pieces.clear();
  }

  void dispose() {
    _clearForm();
    _stand(const []);
    _hang(const []);
    _scene.remove(_node);
  }
}

/// A light of a shape in the engine.
class _LampBody {
  _LampBody(this.form) {
    final color = form.color.linear;
    final range = form.reach * unitsPerPixel;
    final panel = form.panel;
    node = Node(localTransform: form.place);
    if (panel == null) {
      final light = PointLight(
        color: color,
        range: range,
        radius: form.radius * unitsPerPixel,
        castsShadow: true,
        shadowMapResolution: 256,
        shadowNear: .02,
        shadowNormalBias: .01,
      );
      node.addComponent(PointLightComponent(light));
      _setIntensity = (strength) => light.intensity = pi * strength;
      return;
    }
    final width = panel.width * unitsPerPixel;
    final height = panel.height * unitsPerPixel;
    final light = RectAreaLight(
      color: color,
      width: width,
      height: height,
      range: range,
    );
    // The panel of the engine shines along its own -z, ours out of the page.
    node
      ..localTransform = form.place * Matrix4.rotationX(pi / 2) as Matrix4
      ..addComponent(RectAreaLightComponent(light));
    _setIntensity = (strength) =>
        light.intensity = pi * strength / (width * height);
  }

  final LampForm form;
  late final Node node;
  late final void Function(double strength) _setIntensity;

  /// Lets it shine with the share [much] of its strength.
  void shine(double much) => _setIntensity(form.strength * much);
}

/// A finished model of a shape in the engine, which loads itself.
class _ModelBody {
  _ModelBody(this._form, this._changed) {
    become(_form);
    load();
  }

  final VoidCallback _changed;
  ModelForm _form;

  /// Holds it where it stands, also before it is there.
  final node = Node();
  final _paints = <_ModelPaint>[];
  (Vector3, double)? _bounds;
  bool _isGone = false;

  /// Whether it is still on its way.
  bool isLoading = false;

  /// Why it is not there, or null.
  Object? error;

  /// Whether [form] is this model, there or in another place or colour.
  bool fits(ModelForm form) =>
      form.asset == _form.asset && form.part == _form.part;

  /// Brings it to the place and the colour of [form], which it [fits].
  void become(ModelForm form) {
    _form = form;
    node.localTransform = form.place;
  }

  /// Its middle and how far it reaches from there, once it is there.
  (Vector3, double)? get bounds {
    final bounds = _bounds;
    if (bounds == null) return null;
    final (middle, reach) = bounds;
    final place = _form.place;
    return (place.transformed3(middle), reach * place.getMaxScaleOnAxis());
  }

  void follow(double presence, double flat) {
    for (final paint in _paints) {
      paint.follow(presence, flat, _form.tint);
    }
  }

  /// Loads it, also again after an [error].
  void load() {
    error = null;
    isLoading = true;
    unawaited(
      _show()
          .onError<Object>((error, stack) {
            if (_isGone) return;
            this.error = error;
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stack,
                library: "presentor_3d",
                context: ErrorDescription("while loading $_form"),
              ),
            );
          })
          .whenComplete(() {
            if (_isGone) return;
            isLoading = false;
            _changed();
          }),
    );
  }

  Future<void> _show() async {
    final whole = await Node.fromGlbAsset(_form.asset);
    if (_isGone) return;
    final part = _form.part;
    final model = part == null ? whole : whole.getChildByName(part);
    if (model == null) {
      throw FlutterError('The model "${_form.asset}" has no part "$part".');
    }
    model
      ..detach()
      ..localTransform = Matrix4.identity();
    if (model.combinedWorldBounds case final box?) {
      _bounds = (box.center, (box.max - box.min).length / 2);
    }
    node.add(model);
    _paints.addAll(_ModelPaint.of(model));
  }

  /// Lets it go, also when it is still on its way.
  void dispose() => _isGone = true;
}

/// A material of a finished model, with the looks it was made with.
class _ModelPaint {
  _ModelPaint(this._material)
    : _color = _material.baseColorFactor.clone(),
      _shine = _material.emissiveFactor.clone(),
      _shineTexture = _material.emissiveTexture,
      _alphaMode = _material.alphaMode;

  final PhysicallyBasedMaterial _material;
  final Vector4 _color;
  final Vector4 _shine;
  final TextureSource? _shineTexture;
  final AlphaMode _alphaMode;

  /// Those of all of [model].
  static Iterable<_ModelPaint> of(Node model) sync* {
    for (final part in model.mesh?.primitives ?? const <MeshPrimitive>[]) {
      final material = part.material;
      if (material is PhysicallyBasedMaterial) yield _ModelPaint(material);
    }
    yield* model.children.expand(of);
  }

  /// Shows it for [presence] behind a glass of the colour [tint], and the more
  /// in its own colour the more the light is [flat].
  void follow(double presence, double flat, ui.Color tint) {
    final glass = tint.linear;
    final own = _color.rgb..multiply(glass);
    final shine = flat > 0 ? own.scaled(flat) : (_shine.rgb..multiply(glass));
    final alpha = presence * tint.a;
    _material
      ..baseColorFactor = Vector4(own.x, own.y, own.z, _color.w * alpha)
      ..emissiveFactor = Vector4(shine.x, shine.y, shine.z, 1)
      ..emissiveTexture = flat > 0 ? _material.baseColorTexture : _shineTexture
      ..alphaMode = alpha < 1 ? AlphaMode.blend : _alphaMode;
  }
}

/// The triangles of one surface in the engine.
class _PieceBody {
  _PieceBody(this.piece) {
    node = Node(mesh: Mesh(_geometry, _material));
  }

  Piece piece;
  late final Node node;

  /// Whether its form has changed since it was made, as that of a sheet that
  /// bends does.
  bool isBending = false;

  late final MeshGeometry _geometry = MeshGeometry.fromArrays(
    positions: piece.positions,
    normals: piece.normals,
    texCoords: piece.onPage,
    indices: piece.indices,
    storage: GeometryStorage.updatable,
  );

  late final _material = PhysicallyBasedMaterial()
    ..name = piece.isOpen ? Engine.thinName : "solid";

  bool fits(Piece other) =>
      other.top == piece.top &&
      other.isOpen == piece.isOpen &&
      other.positions.length == piece.positions.length &&
      listEquals(other.indices, piece.indices);

  void become(Piece other) {
    final isAsBefore = identical(other.positions, piece.positions);
    piece = other;
    if (isAsBefore) return;
    isBending = true;
    _geometry
      ..updatePositions(other.positions)
      ..updateNormals(other.normals);
  }

  void color(double presence, double flat, TextureSource? page, Matrix4 place) {
    final surface = piece.surface;
    final paint = surface.color.through(piece.tint);
    final own = page == null ? paint.linear : piece.tint.linear;
    final alpha = presence * (page == null ? paint.a : piece.tint.a);
    final isClear = alpha < 1 || surface.color.a < 1;
    final shines = own.scaled(flat) + paint.linear.scaled(surface.glow);
    _material
      ..baseColorTexture = page
      ..emissiveTexture = page
      ..baseColorFactor = Vector4(own.x, own.y, own.z, alpha)
      ..emissiveFactor = Vector4(shines.x, shines.y, shines.z, 1)
      ..roughnessFactor = surface.rough
      ..metallicFactor = surface.metal
      ..doubleSided = piece.isOpen
      ..alphaMode = isClear ? AlphaMode.blend : AlphaMode.opaque;
    _grain(surface.grain, flat, place);
  }

  Matrix4? _grainedAt;

  void _grain(Grain? grain, double flat, Matrix4 place) {
    if (grain == null || flat == 1) {
      _material.grain = null;
      _grainedAt = null;
      return;
    }
    if (flat == 0 && _grainedAt == place) return;
    _grainedAt = flat == 0 ? place.clone() : null;
    _material.grain = SurfaceGrain(
      place: Matrix4.inverted(place),
      size: grain.size * unitsPerPixel,
      depth: grain.depth * (1 - flat),
      patchSize: grain.patches * unitsPerPixel,
      uneven: grain.uneven * (1 - flat),
    );
  }
}

extension on Light {
  /// Whether anybody would see in a mirror that this light is not [other].
  bool showsFrom(Light other) {
    bool differs(double a, double b, double much) => (a - b).abs() > much;
    return engineWayAt(turn, tilt).dot(engineWayAt(other.turn, other.tilt)) <
            .997 ||
        differs(sun, other.sun, .03) ||
        differs(film, other.film, .03) ||
        differs(flat, other.flat, .03) ||
        differs(power, other.power, .04 * max(power, other.power)) ||
        sky.gapTo(other.sky) > .03;
  }
}

/// How one sky differs from another.
extension SkyGap on Sky {
  /// How far the most different part of their colours is apart.
  double gapTo(Sky other) => [
    for (final (one, two) in [
      (zenith, other.zenith),
      (horizon, other.horizon),
      (ground, other.ground),
    ]) ...[one.r - two.r, one.g - two.g, one.b - two.b],
  ].map((gap) => gap.abs()).reduce(max);
}
