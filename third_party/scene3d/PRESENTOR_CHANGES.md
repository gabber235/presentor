# What Presentor changed in scene3d

This folder is [scene3d](https://pub.dev/packages/scene3d) 0.25.0, the engine under [flutter_scene](https://pub.dev/packages/flutter_scene) 0.25.1, with the changes below. The original keeps its MIT license in [LICENSE](LICENSE), and its own bundled works stay listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The changes are under the same license.

The root `pubspec.yaml` puts this copy in place of the published package. That reaches this repository only: a folder that gets Presentor from pub.dev has to name the copy itself.

The settings of `LightTuning` start at the values of the original, except where a point below says it always holds.

## Live bounced light without compute shaders

- `lib/src/render/fragment_light.dart` and `shaders/flutter_scene_light_*.frag` (new): the probes of the irradiance field are fed by rays traced in fragment shaders, through a tree of triangles or cubes that the app hands over (`FragmentLight`). It works on OpenGL and WebGL2 as well.
- `irradiance_field.dart`, `irradiance_pass.dart`, `irradiance_trace.dart`, `gi_scene.dart`, `scene.dart`, `scene_encoder.dart`, `render_graph.dart`: connect that feed, remember directions instead of shooting random ones (`remembered`, `fresh`, `turns`), follow changes at one pace (`changeSigmas`), let probes settle (`movingRounds`), and spread the distances over frames (`depthSlices`).
- `irradiance_receiver.glsl`, `material_lighting.glsl`: the exact lookup for the materials named in `fullLookup`, and no lookup at all without `lookup`.

## Getting ready

- `statesExternalBytes` and `gpuTextureBytes` may be called from outside, for textures an app makes itself.
- `Scene.warmUp` takes `betweenSlices`: what to wait for between two slices, such as until nothing on the slide moves.

## A calmer and cheaper picture

- `quickShadows`, `fewerShadowSamples`, `smoothShadows` (`material_shadow_sampling.glsl`, `light.dart`, `punctual_lights.dart`): stop early inside a shadow, and hide the steps of a thin edge.
- `depthFirst`: draw depth alone first, so each dot is lit once. The lit draw then only tests depth and does not write it again; with the second write, whole tiles of depth got lost for a frame now and then on an AMD card under OpenGL (Mesa 25.2, Navi 10).
- `dimsMirror`: rough surfaces mirror less where little light arrives.
- `lens`, `edgeFinish`, `Scene.toneMappingStrength` (`resolve_pass.dart`, `resolve_info.dart`, `flutter_scene_resolve.frag`): soften the finest edges, choose the last edge filter, and fade the tone mapping out for a picture that has to match flat colors.

## Faults of the original

- `flutter_scene_irradiance_blend_depth.frag`, always: a probe that starts anew takes its first distances as they are. The original mixed them with whatever the texture held, and one value that is no number stayed for ever, which shows as black cells.
