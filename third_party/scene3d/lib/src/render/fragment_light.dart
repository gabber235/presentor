import 'dart:math' as math;
import 'dart:typed_data';

import 'package:scene_core/src/gpu/gpu.dart' as gpu;
import 'package:scene3d/src/global_illumination.dart';
import 'package:scene3d/src/material/environment.dart';
import 'package:scene3d/src/render/frame_transients.dart';
import 'package:scene3d/src/render/gi_scene.dart';
import 'package:scene3d/src/render/irradiance_field.dart';
import 'package:scene3d/src/render/irradiance_pass.dart';
import 'package:scene3d/src/render/render_graph.dart';
import 'package:scene3d/src/render/render_pass_compat.dart';
import 'package:scene3d/src/render/render_scene.dart';
import 'package:scene3d/src/render/uniform_slots.dart';
import 'package:scene3d/src/scene_encoder.dart' show resolvePipeline;
import 'package:scene3d/src/shaders.dart';
import 'package:vector_math/vector_math.dart';

/// One tree of world-space triangles as the fragment tracer reads it.
typedef LightTreeData = ({
  Float32List nodes,
  Float32List triangles,
  int nodesPerOrder,
  int orders,
});

/// Traces the irradiance field with fragment shaders only, so that it runs
/// where there is no compute: OpenGL and WebGL2.
///
/// The app hands over the shapes that light bounces off, already in the world:
/// a tree of what stands still with the materials, 8 floats each (albedo and 1
/// when two-sided or -1 when loose, then emission), and each frame a tree of
/// what moves. A triangle's fourth value is its material.
///
/// A probe inside a closed form is of no use and rests. One inside a loose form
/// measures the light around that form instead, as if it were not there.
class FragmentLight {
  FragmentLight({required LightTreeData still, required Float32List materials})
    : _still = still,
      _materials = materials;

  LightTreeData _still;
  Float32List _materials;
  LightTreeData? _moving;

  /// Whether probes step away from surfaces they sit in or against.
  bool relocates = true;

  /// Whether it skips a turn: the light stays as it is for this frame, and
  /// what has changed is gone after in the next one.
  bool waits = false;

  static const _wide = 1024;
  gpu.Texture? _stillTexture;
  Vector4 _stillInfo = Vector4.zero();
  Vector4 _movingInfo = Vector4.zero();
  final List<gpu.Texture?> _movingTextures = List.filled(3, null);
  bool _movingChanged = false;
  int _frame = 0;
  gpu.Texture? _rays, _raysBefore, _stateA, _stateB, _nothing, _directions;
  IrradianceFieldLayout? _layout;
  bool _bounceReady = false;
  math.Random _random = math.Random(1);
  int _turn = 0;
  int _edge = 0;
  int _frames = 0;

  /// For how many frames the shapes have been as the rays found them, up to
  /// the number in which each ray is shot again.
  int _sameShapes = 0;

  /// Where the probes were in the last frame, and how far their rays reached.
  (Vector3, Vector3, double)? _place;

  /// The texture that holds how far away everything is from each probe, or null
  /// when something has changed since.
  gpu.Texture? _measured;

  void _forgetDistances() {
    _sameShapes = 0;
    _measured = null;
  }

  /// Hands over other materials for the next frame. The light goes on from what
  /// it was.
  set materials(Float32List value) {
    _materials = value;
    _dropStill();
  }

  /// Hands over other shapes that stand still for the next frame. The light
  /// goes on from what it was.
  set still(LightTreeData value) {
    _still = value;
    _dropStill();
  }

  void _dropStill() {
    _release(_stillTexture);
    _stillTexture = null;
  }

  static void _release(gpu.Texture? texture) {
    if (texture != null) gpu.gpuHost.releaseTexture(texture);
  }

  Iterable<gpu.Texture> get _targets =>
      [_rays, _raysBefore, _stateA, _stateB, _directions].nonNulls;

  /// How many textures it holds.
  int get heldTextures => [
    _stillTexture,
    _nothing,
    ..._movingTextures,
    ..._targets,
  ].nonNulls.length;

  /// Lets go of every texture. A frame after this makes them anew.
  void dispose() {
    _dropStill();
    _targets.forEach(_release);
    _movingTextures
      ..forEach(_release)
      ..fillRange(0, _movingTextures.length, null);
    _release(_nothing);
    _nothing = _rays = _raysBefore = _stateA = _stateB = _directions = null;
    _layout = null;
    _movingChanged = _moving != null;
  }

  Float32List _met = Float32List(0);
  (EnvironmentMap, int)? _metEnvironment;
  int _unchanged = 0;

  /// Whether the light of a frame like this one is in the field already, so
  /// that it needs no rays. Asked once for each frame.
  bool rests({
    required IrradianceFieldState field,
    required RenderScene renderScene,
    required EnvironmentMap environment,
    required Matrix3 environmentTransform,
    required double environmentIntensity,
  }) {
    if (waits) return true;
    if (LightTuning.restsAfter == 0) return false;
    final placement = field.placement!;
    final sun = renderScene.primaryDirectionalLight;
    final met = Float32List.fromList([
      ...placement.spacing.storage,
      ...placement.anchor.storage,
      ...field.layout!.resolution.storage,
      ...environmentTransform.storage,
      environmentIntensity,
      if (sun != null) ...[
        ...sun.worldDirection.storage,
        ...sun.light.color.storage,
        sun.light.intensity,
      ],
      ...GiScene.packLights(renderScene).$1,
    ]);
    final isSame =
        !_movingChanged &&
        _stillTexture != null &&
        !field.resetPending &&
        _metEnvironment == (environment, environment.revision) &&
        met.length == _met.length &&
        Iterable<int>.generate(met.length).every((at) => met[at] == _met[at]);
    _met = met;
    _metEnvironment = (environment, environment.revision);
    _unchanged = isSame ? _unchanged + 1 : 0;
    return isAtRest;
  }

  /// Whether the last frame needed no rays, since nothing they meet has changed
  /// for a while.
  bool get isAtRest =>
      LightTuning.restsAfter > 0 && _unchanged > LightTuning.restsAfter;

  /// Hands over the moved shapes for the next frame.
  void move(LightTreeData tree) {
    _moving = tree;
    _movingChanged = true;
  }

  static int _rows(int floats) => (floats ~/ 4 + _wide - 1) ~/ _wide;

  static gpu.Texture _texture(int rows) => gpu.gpuContext.createTexture(
    gpu.StorageMode.hostVisible,
    _wide,
    rows,
    format: gpu.PixelFormat.r32g32b32a32Float,
    enableShaderReadUsage: true,
  );

  static Float32List _pack(List<Float32List> parts) {
    final all = Float32List(
      _rows(parts.fold(0, (sum, part) => sum + part.length)) * _wide * 4,
    );
    var at = 0;
    for (final part in parts) {
      all.setAll(at, part);
      at += part.length;
    }
    return all;
  }

  static Vector4 _describe(LightTreeData tree) => Vector4(
    tree.nodesPerOrder.toDouble(),
    tree.orders.toDouble(),
    tree.nodes.length / 4,
    (tree.nodes.length + tree.triangles.length) / 4,
  );

  void _upload() {
    if (_stillTexture == null) {
      _forgetDistances();
      final data = _pack([_still.nodes, _still.triangles, _materials]);
      _stillTexture = _texture(data.length ~/ 4 ~/ _wide)
        ..overwrite(ByteData.sublistView(data));
      _stillInfo = _describe(_still);
      _nothing ??= _texture(1)
        ..overwrite(ByteData.sublistView(Float32List(_wide * 4)));
    }
    final moving = _moving;
    if (moving == null || !_movingChanged) return;
    _movingChanged = false;
    _forgetDistances();
    _frame++;
    final data = _pack([moving.nodes, moving.triangles]);
    final slot = _frame % _movingTextures.length;
    final rows = data.length ~/ 4 ~/ _wide;
    final last = _movingTextures[slot];
    if (last?.height != rows) {
      _release(last);
      _movingTextures[slot] = _texture(rows);
    }
    _movingTextures[slot]!.overwrite(ByteData.sublistView(data));
    _movingInfo = _describe(moving);
  }

  gpu.Texture get _movingTexture => _moving == null
      ? _nothing!
      : _movingTextures[_frame % _movingTextures.length]!;

  void _allocate(IrradianceFieldLayout layout) {
    final edge = LightTuning.remembered == 256 ? 16 : 8;
    if (_layout == layout && _edge == edge) return;
    _layout = layout;
    _edge = edge;
    _frames = 0;
    _bounceReady = false;
    _forgetDistances();
    _targets.forEach(_release);
    gpu.Texture target(int width, int height) => gpu.gpuContext.createTexture(
      gpu.StorageMode.devicePrivate,
      width,
      height,
      format: gpu.PixelFormat.r16g16b16a16Float,
      enableRenderTargetUsage: true,
      enableShaderReadUsage: true,
    );
    _rays = target(layout.tilesPerRow * edge, layout.tileRows * edge);
    _raysBefore = target(layout.tilesPerRow * edge, layout.tileRows * edge);
    _directions = gpu.gpuContext.createTexture(
      gpu.StorageMode.hostVisible,
      edge * edge,
      1,
      format: gpu.PixelFormat.r32g32b32a32Float,
      enableShaderReadUsage: true,
    );
    _stateA = target(layout.tilesPerRow, layout.tileRows);
    _stateB = target(layout.tilesPerRow, layout.tileRows);
  }
}

final gpu.DeviceBuffer _fullscreenBuffer = gpu.gpuContext
    .createDeviceBufferWithCopy(
      ByteData.sublistView(
        Float32List.fromList(<double>[
          -1.0, -1.0, 1.0, -1.0, -1.0, 1.0, //
          -1.0, 1.0, 1.0, -1.0, 1.0, 1.0, //
        ]),
      ),
    );

final gpu.SamplerOptions _nearest = gpu.SamplerOptions(
  minFilter: gpu.MinMagFilter.nearest,
  magFilter: gpu.MinMagFilter.nearest,
  widthAddressMode: gpu.SamplerAddressMode.clampToEdge,
  heightAddressMode: gpu.SamplerAddressMode.clampToEdge,
);
final gpu.SamplerOptions _linear = gpu.SamplerOptions(
  minFilter: gpu.MinMagFilter.linear,
  magFilter: gpu.MinMagFilter.linear,
  mipFilter: gpu.MipFilter.linear,
  widthAddressMode: gpu.SamplerAddressMode.clampToEdge,
  heightAddressMode: gpu.SamplerAddressMode.clampToEdge,
);
final gpu.SamplerOptions _around = gpu.SamplerOptions(
  minFilter: gpu.MinMagFilter.linear,
  magFilter: gpu.MinMagFilter.linear,
  mipFilter: gpu.MipFilter.linear,
  widthAddressMode: gpu.SamplerAddressMode.repeat,
  heightAddressMode: gpu.SamplerAddressMode.clampToEdge,
);

void _draw(
  gpu.CommandBuffer commands,
  TransientWriter? transients,
  gpu.Texture target,
  String fragment,
  Map<String, Float32List> blocks,
  Map<String, (gpu.Texture, gpu.SamplerOptions)> textures, {
  bool keep = false,
}) {
  final shader = baseShaderLibrary[fragment]!;
  final pass =
      commands.createRenderPass(
          gpu.RenderTarget.singleColor(
            gpu.ColorAttachment(
              texture: target,
              loadAction: keep ? gpu.LoadAction.load : gpu.LoadAction.clear,
              clearValue: Vector4.zero(),
            ),
          ),
        )
        ..setColorBlendEnable(false)
        ..setCullMode(gpu.CullMode.none)
        ..setPrimitiveType(gpu.PrimitiveType.triangle)
        ..clearBindings()
        ..bindPipeline(
          resolvePipeline(baseShaderLibrary['FullscreenVertex']!, shader),
        );
  bindVertexBufferCompat(
    pass,
    gpu.BufferView(
      _fullscreenBuffer,
      offsetInBytes: 0,
      lengthInBytes: 6 * 2 * 4,
    ),
    6,
  );
  for (final MapEntry(:key, :value) in blocks.entries) {
    pass.bindUniform(
      shader.cachedUniformSlot(key),
      transients!.emplace(ByteData.sublistView(value)),
    );
  }
  for (final MapEntry(:key, value: (texture, sampler)) in textures.entries) {
    pass.bindTexture(shader.cachedUniformSlot(key), texture, sampler: sampler);
  }
  drawCompat(pass, 6);
}

/// Packs a float texture into eight bits with a shared exponent, for reading
/// it back where only such pictures can be read.
gpu.Texture packForReading(gpu.Texture source) {
  final target = gpu.gpuContext.createTexture(
    gpu.StorageMode.devicePrivate,
    source.width,
    source.height,
    format: gpu.PixelFormat.r8g8b8a8UNormInt,
    enableRenderTargetUsage: true,
    enableShaderReadUsage: true,
  );
  final commands = gpu.gpuContext.createCommandBuffer();
  _draw(commands, null, target, 'LightReadFragment', const {}, {
    'source': (source, _nearest),
  });
  rendererSubmissions.submit(commands);
  return target;
}

/// Feeds the irradiance field with [FragmentLight]: traces, moves the probes
/// and gathers, each in one draw per target.
class FragmentLightPass extends RenderGraphPass {
  FragmentLightPass({
    required this.light,
    required this.field,
    required this.settings,
    required this.renderScene,
    required this.environment,
    required this.environmentTransform,
    required this.environmentIntensity,
  });

  final FragmentLight light;
  final IrradianceFieldState field;
  final GlobalIlluminationSettings settings;
  final RenderScene renderScene;
  final EnvironmentMap environment;
  final Matrix3 environmentTransform;
  final double environmentIntensity;

  @override
  String get name => 'FragmentLightPass';

  @override
  void execute(RenderGraphContext context) {
    final layout = field.layout!;
    final placement = field.placement!;
    final atlas = field.sampledAtlas!;
    light
      .._upload()
      .._allocate(layout);
    if (field.resetPending) {
      light
        .._bounceReady = false
        .._frames = 0
        .._random = math.Random(1)
        .._forgetDistances();
    }
    final edge = light._edge;
    final (rowStart, rowEnd) = field.peekScheduleRows(field.probeUpdateBudget);
    if (LightTuning.turns > 0 && light._turn++ % LightTuning.turns == 0) {
      light._random = math.Random(1);
    }
    final rotation = Quaternion.random(light._random).asRotationMatrix();
    if (light._frames == 0 || LightTuning.turns != 1) {
      light._directions!.overwrite(
        ByteData.sublistView(_waysOf(rotation, edge * edge)),
      );
    }
    final directions = (light._directions!, _nearest);
    final sets = math.max(1, edge * edge ~/ LightTuning.fresh);
    final rounds = LightTuning.movingRounds;
    // While probes still move, all their rays are shot from the new place.
    final moving = rounds == 0 || light._frames < rounds;
    final all = sets == 1 || (rounds > 0 && light._frames <= rounds);
    final set = all ? -1 : light._frames % sets;
    light._frames++;
    // How far a ray reaches only depends on the shapes, so once each has been
    // shot among them the distances stay what they are.
    final repeats =
        LightTuning.turns == 1 &&
        !light.relocates &&
        rowStart == 0 &&
        rowEnd >= layout.tileRows;
    final place = (
      placement.spacing.clone(),
      placement.anchor.clone(),
      placement.maxProbeDistance,
    );
    if (light._place != place) light._forgetDistances();
    light._place = place;
    light._sameShapes = !repeats
        ? 0
        : all
        ? sets
        : math.min(light._sameShapes + 1, sets);
    final spacing = placement.spacing;
    final anchor = placement.anchor;
    final counts = layout.resolution;
    final (lights, lightCount) = GiScene.packLights(renderScene);
    final sun = renderScene.primaryDirectionalLight;

    final info = Float32List(72 + _lights * kGiLightStride);
    info.setAll(0, (Matrix4.identity()..setRotation(rotation)).storage);
    info.setAll(
      16,
      (Matrix4.identity()..setRotation(environmentTransform)).storage,
    );
    info
      ..setAll(32, [
        spacing.x,
        spacing.y,
        spacing.z,
        placement.maxProbeDistance,
      ])
      ..setAll(36, [anchor.x, anchor.y, anchor.z, 0])
      ..setAll(40, [
        counts.x,
        counts.y,
        counts.z,
        layout.tilesPerRow.toDouble(),
      ]);
    if (sun != null) {
      final toward = -sun.worldDirection.normalized();
      final radiance = sun.light.color * sun.light.intensity;
      info
        ..setAll(44, [toward.x, toward.y, toward.z, 1])
        ..setAll(48, [radiance.x, radiance.y, radiance.z]);
    }
    info
      ..[51] = settings.fireflyClamp
      ..setAll(52, [
        environmentIntensity,
        light._bounceReady ? 1 : 0,
        math.min(_lights, lightCount).toDouble(),
        .35,
      ])
      ..setAll(56, light._stillInfo.storage)
      ..setAll(
        60,
        light._moving == null ? [0, 1, 0, 0] : light._movingInfo.storage,
      )
      ..setAll(64, [
        rowStart.toDouble(),
        rowEnd.toDouble(),
        layout.probeCount.toDouble(),
        FragmentLight._wide.toDouble(),
      ])
      ..setAll(68, [edge.toDouble(), sets.toDouble(), set.toDouble(), 0])
      ..setAll(72, lights.take(_lights * kGiLightStride));

    final fieldInfo = Float32List.fromList([
      spacing.x, spacing.y, spacing.z, 1, //
      anchor.x, anchor.y, anchor.z, settings.shadowBias,
      counts.x, counts.y, counts.z, layout.tilesPerRow.toDouble(),
      layout.irradianceOriginY.toDouble(), layout.depthOriginY.toDouble(),
      1 / layout.atlasWidth, 1 / layout.atlasHeight,
      settings.visibility.clamp(0.0, 1.0),
      settings.visibilityBias * placement.minCellEdge,
      placement.maxProbeDistance, IrradianceFieldBinding.boundaryFadeCells,
    ]);

    final commands = gpu.gpuContext.createCommandBuffer();
    final transients = context.transientsBuffer;
    final cube = environment.usesCubeRadianceLayout;
    final before = light._rays!;
    light
      .._rays = light._raysBefore
      .._raysBefore = before;
    _draw(
      commands,
      transients,
      light._rays!,
      cube ? 'LightTraceCubeFragment' : 'LightTraceFragment',
      {
        'LightTraceInfo': info,
        'FieldInfo': fieldInfo,
        if (!cube)
          'RadianceLayoutInfo': Float32List(4)
            ..[0] = environment.usesMipRadianceLayout ? 1.0 : 0.0,
      },
      {
        'irradiance_field': (atlas, _linear),
        'prefiltered_radiance': (
          environment.prefilteredRadiance,
          cube ? _linear : _around,
        ),
        'still_tree': (light._stillTexture!, _nearest),
        'moving_tree': (light._movingTexture, _nearest),
        'before': (before, _nearest),
      },
    );
    final rays = (light._rays!, _nearest);

    // What moves may cover a probe at any time, so each frame asks which probes
    // lie inside something; they only step aside in the first rounds.
    _draw(
      commands,
      transients,
      light._stateB!,
      'LightStateFragment',
      {
        'LightStateInfo': Float32List(12)
          ..setAll(0, [
            spacing.x,
            spacing.y,
            spacing.z,
            placement.minCellEdge * .2,
            layout.probeCount.toDouble(),
            layout.tilesPerRow.toDouble(),
            light._bounceReady ? 0 : 1,
            light.relocates && moving ? 1 : 0,
            rowStart.toDouble(),
            rowEnd.toDouble(),
            edge.toDouble(),
          ]),
      },
      {
        'rays': rays,
        'before': (light._stateA!, _nearest),
        'directions': directions,
      },
    );
    final old = light._stateA;
    light
      .._stateA = light._stateB
      .._stateB = old;

    final slices = light._frames > _depthSettling ? LightTuning.depthSlices : 1;
    final slice = light._frames % slices;
    final depthRows = slices == 1
        ? (rowStart, rowEnd)
        : (
            layout.tileRows * slice ~/ slices,
            layout.tileRows * (slice + 1) ~/ slices,
          );
    field.depthRows = depthRows;
    void gather(gpu.Texture target, int tile, int interior, bool depth) =>
        _draw(
          commands,
          transients,
          target,
          'LightGatherFragment',
          {
            'LightGatherInfo': Float32List(12)
              ..setAll(0, [
                tile.toDouble(),
                interior.toDouble(),
                layout.tilesPerRow.toDouble(),
                depth ? 1 : 0,
                layout.probeCount.toDouble(),
                placement.maxProbeDistance,
                (depth ? depthRows.$1 : rowStart).toDouble(),
                (depth ? depthRows.$2 : rowEnd).toDouble(),
                edge.toDouble(),
              ]),
          },
          {'rays': rays, 'directions': directions},
        );

    gather(
      field.irradianceAccumulator!,
      IrradianceFieldLayout.irradianceTile,
      kIrradianceInterior,
      false,
    );
    final distances = field.depthAccumulator!;
    if (!repeats || !identical(light._measured, distances)) {
      gather(
        distances,
        IrradianceFieldLayout.depthTile,
        kDepthMomentInterior,
        true,
      );
      light._measured = light._sameShapes == sets && slices == 1
          ? distances
          : null;
    }
    _draw(
      commands,
      transients,
      atlas,
      'LightPlaceFragment',
      {
        'LightPlaceInfo': Float32List.fromList([
          IrradianceFieldLayout.stateOriginY.toDouble(),
          layout.tileRows.toDouble(),
          layout.tilesPerRow.toDouble(),
          0,
        ]),
      },
      {'source': (light._stateA!, _nearest)},
      keep: true,
    );
    rendererSubmissions.submit(commands);
    field.traceOwnsProbeState = true;
    light._bounceReady = true;
  }

  /// How many lamps the rays ask for, as `kMaxLights` in the shader.
  static const _lights = 16;

  /// Frames in which the distances are measured for every probe at once.
  static const _depthSettling = 60;

  static Float32List _waysOf(Matrix3 rotation, int count) {
    final out = Float32List(count * 4);
    final way = Vector3.zero();
    for (var i = 0; i < count; i++) {
      final z = 1 - (2 * i + 1) / count;
      final r = math.sqrt(math.max(0, 1 - z * z));
      final a = 2.399963229728653 * i;
      way.setValues(math.cos(a) * r, math.sin(a) * r, z);
      rotation.transform(way);
      out.setAll(i * 4, way.storage);
    }
    return out;
  }
}
