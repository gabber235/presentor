import 'dart:typed_data';

import 'package:scene_core/src/base/foundation.dart' show listEquals;
import 'package:scene3d/src/material/environment.dart';
import 'package:scene3d/src/render/env_prefilter.dart';
import 'package:scene3d/src/render/frame_transients.dart';
import 'package:scene3d/src/render/radiance_layout.dart' show cubeFaceBases;
import 'package:scene3d/src/render/render_pass_compat.dart';
import 'package:scene3d/src/render/sky_bake.dart' show bakeSkyEnvironment;
import 'package:scene3d/src/render/uniform_slots.dart';
import 'package:scene3d/src/scene_encoder.dart' show resolvePipeline;
import 'package:scene3d/src/shaders.dart';
import 'package:scene3d/src/skybox.dart';
import 'package:scene3d/src/sky_sources.dart';
import 'package:scene_core/src/gpu/gpu.dart' as gpu;
import 'package:vector_math/vector_math.dart';

final gpu.DeviceBuffer _quad = gpu.gpuContext.createDeviceBufferWithCopy(
  ByteData.sublistView(
    Float32List.fromList(<double>[
      -1.0, -1.0, 1.0, -1.0, -1.0, 1.0, //
      -1.0, 1.0, 1.0, -1.0, 1.0, 1.0, //
    ]),
  ),
);
final gpu.BufferView _quadView = gpu.BufferView(
  _quad,
  offsetInBytes: 0,
  lengthInBytes: 6 * 2 * 4,
);

/// How much each of the three colors of a sky counts, as textures, and the
/// sizes they were baked with.
typedef _SkyWeights = ({
  int faceResolution,
  int equirectWidth,
  bool isCube,
  gpu.Texture atlas,
  gpu.Texture sh,
});

/// The environment of a gradient sky whose colors can change in every frame.
///
/// Everything a bake does to the light of a sky adds up, and a gradient is a
/// sum of three colors. So one bake holds how much each color counts, in red,
/// green and blue, for every sky there is, and [show] only has to mix the colors of that moment.
class SkyMix {
  /// Takes how much each color counts from the sky before, or bakes it in one
  /// call for the first.
  factory SkyMix({
    required int faceResolution,
    required int equirectWidth,
    required void Function() onLost,
  }) {
    final weights = _weightsFor(faceResolution, equirectWidth);
    final radiance = weights.atlas.textureType == gpu.TextureType.textureCube
        ? createRadianceCubeTexture(size: weights.atlas.width)
        : createPrefilterAtlasTexture();
    final sh = gpu.gpuContext.createTexture(
      gpu.StorageMode.devicePrivate,
      weights.sh.width,
      weights.sh.height,
      format: weights.sh.format,
      enableRenderTargetUsage: true,
      enableShaderReadUsage: true,
    );
    radiance.restoreContents = onLost;
    return SkyMix._(
      faceResolution,
      equirectWidth,
      weights.atlas,
      weights.sh,
      radiance,
      sh,
      EnvironmentMap.fromGpuTextures(
        prefilteredRadiance: radiance,
        diffuseShTexture: sh,
      ),
    );
  }

  static _SkyWeights? _weights;
  static bool _listens = false;

  /// How much each color counts, which is the same for every sky, so all of
  /// them share what the first one baked until the graphics context is lost. A
  /// web context that is still cold bakes wrongly, so nothing is kept of that.
  static _SkyWeights _weightsFor(int faceResolution, int equirectWidth) {
    final isCube = EnvironmentMap.effectiveMipRadianceLayout;
    final held = _weights;
    if (held != null &&
        held.faceResolution == faceResolution &&
        held.equirectWidth == equirectWidth &&
        held.isCube == isCube) {
      return held;
    }
    final (:atlas, :sh) = bakeSkyEnvironment(
      GradientSkySource(
        zenithColor: Vector3(1, 0, 0),
        horizonColor: Vector3(0, 1, 0),
        groundColor: Vector3(0, 0, 1),
        sunColor: Vector3.zero(),
      ),
      EnvironmentMap.empty(),
      faceResolution: faceResolution,
      equirectWidth: equirectWidth,
    );
    final baked = (
      faceResolution: faceResolution,
      equirectWidth: equirectWidth,
      isCube: isCube,
      atlas: atlas,
      sh: sh,
    );
    if (!EnvironmentMap.isContextWarm) return baked;
    if (!_listens) gpu.contextRestoredHooks.add(() => _weights = null);
    _listens = true;
    return _weights = baked;
  }

  SkyMix._(
    this.faceResolution,
    this.equirectWidth,
    this._radianceWeights,
    this._shWeights,
    this._radiance,
    this._sh,
    this.environment,
  );

  /// Whether [source] is a sum of three colors: a gradient without a sun disk.
  static bool fits(ShaderSkySource source) =>
      source.runtimeType == GradientSkySource &&
      (source as GradientSkySource).sunColor.length2 == 0;

  /// The size of the faces it was baked from.
  final int faceResolution;

  /// The width of the panorama it was baked from.
  final int equirectWidth;

  /// What the scene is lit with. It stays the same object while the sky
  /// changes, which its [EnvironmentMap.revision] tells.
  final EnvironmentMap environment;

  final gpu.Texture _radianceWeights;
  final gpu.Texture _shWeights;
  final gpu.Texture _radiance;
  final gpu.Texture _sh;

  Float32List _shown = Float32List(0);

  /// Lights [environment] with the colors [sky] has now.
  void show(GradientSkySource sky) {
    final colors = _colorsOf(sky, Float32List(12));
    if (!listEquals(colors, _shown)) environment.revision++;
    _shown = colors;
    final commandBuffer = gpu.gpuContext.createCommandBuffer();
    if (_radiance.textureType == gpu.TextureType.textureCube) {
      for (var band = 0; band < _radiance.mipLevelCount; band++) {
        for (var face = 0; face < cubeFaceBases.length; face++) {
          _mixFace(commandBuffer, sky, face, band);
        }
      }
    } else {
      _mix(commandBuffer, sky, _radianceWeights, _radiance);
    }
    _mix(commandBuffer, sky, _shWeights, _sh);
    rendererSubmissions.submit(commandBuffer);
  }

  static void _mix(
    gpu.CommandBuffer commandBuffer,
    GradientSkySource sky,
    gpu.Texture weights,
    gpu.Texture target,
  ) => _draw(
    commandBuffer,
    'SkyMixFragment',
    weights,
    gpu.ColorAttachment(texture: target, clearValue: Vector4.zero()),
    'SkyMixInfo',
    _colorsOf(sky, Float32List(12)),
  );

  void _mixFace(
    gpu.CommandBuffer commandBuffer,
    GradientSkySource sky,
    int face,
    int band,
  ) {
    final (right, up, forward) = cubeFaceBases[face];
    final info = _colorsOf(sky, Float32List(24));
    right.copyIntoArray(info, 12);
    info[15] = band.toDouble();
    up.copyIntoArray(info, 16);
    forward.copyIntoArray(info, 20);
    _draw(
      commandBuffer,
      'SkyMixCubeFragment',
      _radianceWeights,
      gpu.ColorAttachment(
        texture: _radiance,
        clearValue: Vector4.zero(),
        mipLevel: band,
        slice: face,
      ),
      'SkyMixCubeInfo',
      info,
    );
  }

  static Float32List _colorsOf(GradientSkySource sky, Float32List info) {
    sky.zenithColor.copyIntoArray(info, 0);
    sky.horizonColor.copyIntoArray(info, 4);
    sky.groundColor.copyIntoArray(info, 8);
    return info;
  }

  static void _draw(
    gpu.CommandBuffer commandBuffer,
    String fragment,
    gpu.Texture weights,
    gpu.ColorAttachment target,
    String block,
    Float32List info,
  ) {
    final vertexShader = baseShaderLibrary['FullscreenVertex']!;
    final fragmentShader = baseShaderLibrary[fragment]!;
    final pass = commandBuffer.createRenderPass(
      gpu.RenderTarget.singleColor(target),
    );
    pass.bindPipeline(resolvePipeline(vertexShader, fragmentShader));
    pass.setColorBlendEnable(false);
    pass.setCullMode(gpu.CullMode.none);
    pass.setPrimitiveType(gpu.PrimitiveType.triangle);
    bindVertexBufferCompat(pass, _quadView, 6);
    pass.bindTexture(
      fragmentShader.cachedUniformSlot('weights'),
      weights,
      sampler: gpu.SamplerOptions(),
    );
    pass.bindUniform(
      fragmentShader.cachedUniformSlot(block),
      uniformTransients.emplace(ByteData.sublistView(info)),
    );
    drawCompat(pass, 6);
  }
}
