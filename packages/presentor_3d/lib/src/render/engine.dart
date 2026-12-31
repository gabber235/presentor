import "dart:async";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_scene/scene.dart";
import "package:scene_core/gpu.dart" show resolveShaderBundleKey;
import "package:scene_core/src/gpu/gpu.dart" as gpu;

/// Thrown where nothing with depth can be drawn: the app or the test runs
/// without Flutter GPU. Trying again does not help.
class NoDepth implements Exception {
  /// Creates the exception for what Flutter says of it.
  const NoDepth(this.reason);

  /// What Flutter says.
  final String reason;

  @override
  String toString() =>
      "3D needs Impeller and Flutter GPU, and they are not both on here. "
      "The launcher of a talks folder switches them on (presentor doctor "
      "checks it); a test needs flutter test --enable-impeller "
      "--enable-flutter-gpu. Flutter says: $reason";
}

/// What every space shares: the engine's own resources and the few shaders
/// of this package, loaded once for the whole app.
class Engine {
  Engine._(this.shaders, this.cover);

  static Engine? _loaded;
  static Future<Engine>? _loading;

  /// The loaded engine, or null before [load] has finished.
  static Engine? get loaded => _loaded;

  /// Loads it, once for everyone who asks. After an error the next call
  /// tries again.
  ///
  /// It loads outside the zone of who asks first: a widget test leaves its zone
  /// with the clock standing still, and the next one would wait for ever.
  static Future<Engine> load() =>
      _loading ??= Zone.root.run<Future<Engine>>(_loadOnce);

  static Future<Engine> _loadOnce() async {
    try {
      return await _load();
    } on Object {
      _loading = null;
      rethrow;
    }
  }

  static Future<Engine> _load() async {
    FlutterScene.ensureInitialized();
    try {
      gpu.gpuContext;
    } on Object catch (error) {
      throw NoDepth("$error");
    }
    _tune();
    final parts = await (
      Scene.initializeStaticResources(),
      resolveShaderBundleKey(
        "space",
        package: "presentor_3d",
      ).then(gpu.loadShaderLibraryAsync),
      _shader("shaders/cover.frag"),
    ).wait;
    return _loaded = Engine._(parts.$2!, parts.$3);
  }

  /// The measured settings under which live light stays calm and cheap.
  static void _tune() {
    LightTuning.changeSigmas = 0;
    LightTuning.turns = 1;
    LightTuning.nearestLight = .05;
    LightTuning.remembered = 256;
    LightTuning.fresh = 16;
    LightTuning.depthSlices = 6;
    LightTuning.movingRounds = 8;
    LightTuning.restsAfter = 96;
    LightTuning.quickShadows = true;
    LightTuning.dimsMirror = true;
    LightTuning.fullLookup = {thinName};
    LightTuning.lens = .15;
    LightTuning.smoothShadows = true;
  }

  /// The name of the material of thin sheets. Light must not leak through them
  /// from the other side, which takes the exact way to look it up.
  static const thinName = "thin";

  // The tests of this package see its files without the name of the package.
  static Future<ui.FragmentProgram> _shader(String path) =>
      ui.FragmentProgram.fromAsset(
        "packages/presentor_3d/$path",
      ).onError((_, _) => ui.FragmentProgram.fromAsset(path));

  /// The shaders for passes in the engine.
  final gpu.ShaderLibrary shaders;

  /// Draws what is nearer than a flat thing over it again.
  final ui.FragmentProgram cover;
}

/// Textures of the engine as pictures that Flutter draws. Flutter may still be
/// busy with the last few when the next one comes, so those stay, and every one
/// before them is let go right away instead of when Dart gets to it.
class LentPictures {
  static const _kept = 3;

  final _lent = <ui.Image>[];

  /// [texture] as a picture to draw in this frame. This stays its owner.
  ui.Image of(gpu.Texture texture) {
    final image = gpu.gpuHost.textureToImage(texture) as ui.Image;
    _lent.add(image);
    while (_lent.length > _kept) {
      _lent.removeAt(0).dispose();
    }
    return image;
  }

  /// Lets go of all of them.
  void dispose() {
    for (final image in _lent) {
      image.dispose();
    }
    _lent.clear();
  }
}

/// Writes how far away everything in the picture is into a second picture,
/// which Flutter can read. Dart learns nothing from it: only the shader that
/// covers flat things does.
class AwayPass extends CustomRenderPass {
  /// Creates the pass with the [shaders] of this package.
  AwayPass(this._shaders);

  final gpu.ShaderLibrary _shaders;

  /// Whether anything flat stands among the solids.
  bool wanted = false;

  /// The distance that the brightest value stands for.
  double far = 1;

  // The raster thread may still read the picture before while this one is
  // drawn, so each frame takes the next.
  final _ring = List<gpu.Texture?>.filled(3, null);
  int _turn = 0;

  final _pictures = LentPictures();
  gpu.Texture? _pictured;
  ui.Image? _picture;

  /// The picture of the last frame, or null when none was [wanted].
  ui.Image? get picture {
    final latest = wanted ? _ring[_turn] : null;
    if (latest == null) return null;
    if (identical(latest, _pictured)) return _picture;
    _pictured = latest;
    return _picture = _pictures.of(latest);
  }

  /// Lets go of the pictures.
  void dispose() {
    _pictures.dispose();
    _picture = null;
    _pictured = null;
    for (final (index, texture) in _ring.indexed) {
      if (texture != null) gpu.gpuHost.releaseTexture(texture);
      _ring[index] = null;
    }
  }

  @override
  String get name => "how far away";

  @override
  RenderStage get stage => RenderStage.afterScene;

  @override
  Set<RenderInput> get inputs => wanted ? const {RenderInput.depth} : const {};

  @override
  void execute(RenderPassContext context) {
    final depth = context.sceneDepthLinear;
    if (!wanted || depth == null) return;
    _turn = (_turn + 1) % _ring.length;
    final width = context.dimensions.width.toInt();
    final height = context.dimensions.height.toInt();
    final last = _ring[_turn];
    final fits = last?.width == width && last?.height == height;
    if (!fits && last != null) gpu.gpuHost.releaseTexture(last);
    final target = fits
        ? last!
        : _ring[_turn] = gpu.gpuContext.createTexture(
            gpu.StorageMode.devicePrivate,
            width,
            height,
            format: gpu.gpuContext.defaultColorFormat,
          );
    const nearest = gpu.MinMagFilter.nearest;
    context.applyShader(
      _shaders["DepthPicture"]!,
      target: target,
      textures: {"depth": depth},
      samplers: {
        "depth": gpu.SamplerOptions(minFilter: nearest, magFilter: nearest),
      },
      uniforms: {
        "DepthRange": ByteData.sublistView(
          Float32List.fromList([far, 0, 0, 0]),
        ),
      },
    );
  }
}
