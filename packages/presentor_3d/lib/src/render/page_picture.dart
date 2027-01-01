import "dart:async";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";
import "package:flutter_scene/scene.dart";
import "package:scene3d/src/external_bytes.dart";
import "package:scene3d/src/texture/texture_registry.dart";
import "package:scene_core/src/gpu/gpu.dart" as gpu;

/// The page of one solid as a picture on its surface: drawn anew when what
/// it shows changes or when it is seen from much nearer.
///
/// A card that can read Flutter's pictures copies them itself; on others the
/// dots go through the processor.
class PagePicture {
  /// Creates the picture of a page of [size]; [changed] is called whenever
  /// there is a new one.
  PagePicture(this.changed);

  /// Called when a new picture is ready to be shown.
  final VoidCallback changed;

  /// What the surface shows, or null until the first picture is ready.
  TextureSource? get source => _source;
  TextureSource? _source;

  /// Whether there is something on the surface, or nothing to put there.
  bool get isThere => _isNothing || _source != null;

  /// Whether what is on the surface is what the page shows now.
  bool get isFresh => _isNothing || !_stale && !_busy && _source != null;

  bool get _isNothing => _layer != null && _size.isEmpty;

  PageLayer? _layer;
  Size _size = Size.zero;
  double _density = 0;
  bool _stale = true;
  bool _busy = false;
  bool _disposed = false;

  gpu.Texture? _raw;
  gpu.Texture? _kept;
  LiveTexture? _live;

  static const _densities = [1.0, 1.5, 2.0, 3.0, 4.0, 6.0, 8.0];
  static const _widest = 4096.0;

  bool _movesHouse = false;

  /// The page now is [layer], [size] large.
  void show(PageLayer layer, Size size) {
    if (identical(layer, _layer) && size == _size) return;
    // A page that was drawn ahead comes on the slide with the solid. It looks
    // the same there, so the first drawing of it changes nothing.
    _movesHouse = isFresh && size == _size;
    _layer = layer;
    _size = size;
    if (!_movesHouse) _stale = true;
  }

  /// What the page shows has changed.
  void markStale() {
    if (!_movesHouse) _stale = true;
    _movesHouse = false;
  }

  /// Draws the page as finely as [refresh] last asked for.
  void draw() {
    if (_stale && !_busy) unawaited(_draw());
  }

  /// Draws the page again when it is stale or needs more dots than it has:
  /// [scale] is how many dots of the screen one pixel of the page covers.
  /// While something [isMoving] it only does so when it is far too coarse. For
  /// a picture that [standsAlone] it never keeps the finer dots of an earlier
  /// one.
  void refresh(
    double scale, {
    bool isMoving = false,
    bool standsAlone = false,
  }) {
    final density = min(
      _densities.firstWhere(
        (it) => it >= scale * .95,
        orElse: () => _densities.last,
      ),
      _widest / max(1, _size.longestSide),
    );
    final isTooCoarse = density > _density * (isMoving ? 2.1 : 1);
    final isTooFine = density < _density / (standsAlone ? 1 : 2.5);
    if (isTooCoarse || !isMoving && isTooFine) {
      _density = density;
      _stale = true;
    }
    draw();
  }

  Future<void> _draw() async {
    final layer = _layer;
    if (layer == null || _size.isEmpty || !layer.attached) return;
    _density = min(_density, _widest / _size.longestSide);
    _stale = false;
    _busy = true;
    try {
      final image = await layer.draw(_size, _density);
      final raw = gpu.gpuHost.capabilities.imageToTexture
          ? gpu.gpuHost.imageToTexture(image)
          : null;
      if (raw != null) {
        image.dispose();
        _take(raw);
      } else {
        final live = _live ??= LiveTexture(
          sampling: const TextureSampling(
            addressMode: gpu.SamplerAddressMode.clampToEdge,
          ),
        );
        await live.update(image);
        image.dispose();
        _source = live;
      }
    } finally {
      _busy = false;
      if (_disposed) {
        dispose();
      } else {
        changed();
      }
    }
  }

  /// Makes room on the surface for [raw], which goes there before the solids
  /// are drawn the next time.
  void _take(gpu.Texture raw) {
    _raw = raw;
    statesExternalBytes(raw, gpuTextureBytes(raw));
    final kept = _kept;
    if (kept?.width == raw.width && kept?.height == raw.height) return;
    if (kept != null) gpu.gpuHost.releaseTexture(kept);
    final next = _kept = gpu.gpuContext.createTexture(
      gpu.StorageMode.devicePrivate,
      raw.width,
      raw.height,
      mipLevelCount: gpu.Texture.fullMipCount(raw.width, raw.height),
    );
    _source = GpuTextureSource(next);
    statesExternalBytes(next, gpuTextureBytes(next));
  }

  /// Copies a new picture to the surface with smaller copies of itself, so
  /// that it stays calm where it is seen small or from aside.
  void _keep(RenderPassContext context, gpu.ShaderLibrary shaders) {
    final raw = _raw;
    final kept = _kept;
    if (raw == null || kept == null) return;
    _raw = null;
    context
      ..applyShader(shaders["Page"]!, target: kept, textures: {"page": raw})
      ..generateMipmaps(kept);
  }

  /// Lets go of the pictures.
  void dispose() {
    _disposed = true;
    _live?.dispose();
    for (final texture in [?_raw, ?_kept]) {
      gpu.gpuHost.releaseTexture(texture);
    }
    _source = null;
    _raw = null;
    _kept = null;
    _layer = null;
  }
}

/// Puts new pictures of pages on their surfaces, before the solids are drawn.
class PagesPass extends CustomRenderPass {
  /// Creates the pass with the [shaders] of this package.
  PagesPass(this._shaders, this._pages);

  final gpu.ShaderLibrary _shaders;
  final Iterable<PagePicture> Function() _pages;

  @override
  String get name => "pages";

  @override
  RenderStage get stage => RenderStage.beforeScene;

  @override
  void execute(RenderPassContext context) {
    for (final page in _pages()) {
      page._keep(context, _shaders);
    }
  }
}

/// Holds the drawing of a page, on the slide or for a picture alone.
class PageLayer extends OffsetLayer {
  /// Whether the slide shows it itself, as an ordinary drawing.
  bool isOnSlide = true;

  bool _drawing = false;

  /// The page of [size] as a picture with [density] dots per pixel. What the
  /// slide shows of it stays as it was.
  Future<ui.Image> draw(Size size, double density) {
    _drawing = true;
    try {
      return toImage(Offset.zero & size, pixelRatio: density);
    } finally {
      _drawing = false;
    }
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    if (_drawing) {
      builder.pushOffset(offset.dx, offset.dy);
      addChildrenToScene(builder);
      builder.pop();
      return;
    }
    if (isOnSlide) return super.addToScene(builder);
    final aside = ui.SceneBuilder();
    super.addToScene(aside);
    aside.build().dispose();
    engineLayer = builder.pushOffset(
      0,
      0,
      oldLayer: engineLayer as ui.OffsetEngineLayer?,
    );
    builder.pop();
  }
}

/// Tells when anything in it is drawn differently, in the frame in which that
/// happens, however deep in it the change is.
class ChangeSensor extends SingleChildRenderObjectWidget {
  /// Watches [child].
  const ChangeSensor({required this.changed, super.child, super.key});

  /// Called while the frame with the change is put together.
  final VoidCallback changed;

  @override
  RenderChangeSensor createRenderObject(BuildContext context) =>
      RenderChangeSensor(changed);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderChangeSensor renderObject,
  ) => renderObject.changed = changed;
}

/// The render object of a [ChangeSensor].
class RenderChangeSensor extends RenderProxyBox {
  /// Creates the sensor.
  RenderChangeSensor(this.changed);

  /// Called while the frame with the change is put together.
  VoidCallback changed;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.pushLayer(_SensorLayer(() => changed()), super.paint, offset);
}

class _SensorLayer extends ContainerLayer {
  _SensorLayer(this._changed);

  final VoidCallback _changed;

  @override
  void addToScene(ui.SceneBuilder builder) {
    _changed();
    engineLayer = builder.pushOffset(
      0,
      0,
      oldLayer: engineLayer as ui.OffsetEngineLayer?,
    );
    addChildrenToScene(builder);
    builder.pop();
  }
}
