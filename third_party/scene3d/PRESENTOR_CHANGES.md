# What Presentor changed in scene3d

This folder is [scene3d](https://pub.dev/packages/scene3d) 0.25.0, the engine under [flutter_scene](https://pub.dev/packages/flutter_scene) 0.25.1, with the changes below. The original keeps its MIT license in [LICENSE](LICENSE), and its own bundled works stay listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The changes are under the same license.

The root `pubspec.yaml` puts this copy in place of the published package. That reaches this repository only: a folder that gets Presentor from pub.dev has to name the copy itself. `publish_to: none` keeps the copy from going to pub.dev under the name of the original.

The settings of `LightTuning` start at the values of the original, except where a point below says it always holds.

## Live bounced light without compute shaders

- `lib/src/render/fragment_light.dart` and `shaders/flutter_scene_light_*.frag` (new): the probes of the irradiance field are fed by rays traced in fragment shaders, through a tree of triangles or cubes that the app hands over (`FragmentLight`). It works on OpenGL and WebGL2 as well.
- `irradiance_field.dart`, `irradiance_pass.dart`, `irradiance_trace.dart`, `gi_scene.dart`, `scene.dart`, `render_graph.dart`: connect that feed, remember directions instead of shooting random ones (`remembered`, `fresh`, `turns`), follow changes at one pace (`changeSigmas`), let probes settle (`movingRounds`), and spread the distances over frames (`depthSlices`).
- `irradiance_receiver.glsl`, `material_lighting.glsl`: the exact lookup for the materials named in `fullLookup`, and no lookup at all without `lookup`.

- `FragmentLight.dispose`: a scene that goes lets go of the light's textures too, and one that is replaced by another size is released at once.

## Getting ready

- `statesExternalBytes` and `gpuTextureBytes` may be called from outside, for textures an app makes itself.
- `ReflectionProbeComponent.discardCapture`: a probe can start over, so that a picture does not depend on the ones before it.
- `Scene.warmUp` takes `betweenSlices`: what to wait for between two slices, such as until nothing on the slide moves.
- `Scene.warmUp`, always (`scene.dart`, `frame_transients.dart`): a slice waits until the card has drawn the one before. The original goes on after a sixtieth of a second, so a card that takes longer never catches up, and the warm-up only ends after a thousand slices.

## A calmer and cheaper picture

- `restsAfter` (`fragment_light.dart`, `scene.dart`): once nothing has changed for a while that the rays meet, the light stays as it is and costs nothing, also while the camera moves. `EnvironmentMap.revision` (`environment.dart`, `sky_mix.dart`) tells it that the sky has other colors now, as the environment is the same object then. `isAtRest` says whether it rests.
- `FragmentLight.still` and `FragmentLight.waits`: the app can hand over other shapes that stand still, and can have the rays skip a frame that has other heavy work.
- `material_lighting.glsl`: an opaque surface that faces away from a lamp skips it before it looks for its shadow.
- `quickShadows`, `fewerShadowSamples`, `smoothShadows` (`material_shadow_sampling.glsl`, `light.dart`, `punctual_lights.dart`): stop early inside a shadow, and hide the steps of a thin edge.
- `sky_mix.dart`, `flutter_scene_sky_mix.frag`, `flutter_scene_sky_mix_cube.frag` (new), `sky_environment.dart`: what surfaces mirror of a gradient sky without a sun disk is mixed anew in every frame its colors change. The original bakes it anew over sixteen frames and shows it at once, so a sky that kept changing lit the scene in steps. A frame costs less, too.
- `dimsMirror`: rough surfaces mirror less where little light arrives.
- `lens`, `edgeFinish`, `Scene.toneMappingStrength` (`resolve_pass.dart`, `resolve_info.dart`, `flutter_scene_resolve.frag`): soften the finest edges, choose the last edge filter, and fade the tone mapping out for a picture that has to match flat colors.

## Less work for the same picture

Each of these gives the same dots as the work it leaves out.

- `sky_mix.dart`, always: how much each color of a gradient sky counts is baked once for all skies, and again when the graphics context is lost.
- `fragment_light.dart`, always: how far everything is from the probes is measured again only when a shape or the field has moved.
- `Scene.isUnseen` (`scene.dart`): for pictures that nobody looks at, which only bring the light and the mirrors further. What their views show is not drawn.
- `Scene.holdShadows`, `Scene.releaseShadows` (`scene.dart`, `shadow_pass.dart`): while nothing that throws a shadow changes, what a probe captures draws its shadows once for each side.
- `ReflectionProbeComponent.discardCapture` takes `waits`: the next capture then comes when `refreshMode` asks for it, not with the next frame.

## Lamps in the dark

- `Scene.filmStrength` (`scene.dart`, `resolve_pass.dart`, `resolve_info.dart`, `flutter_scene_resolve.frag`, `tone_mapping.glsl`): fades to a tone curve that exposes the picture as film does, for scenes with little light.
- `point_shadow.dart`: eight point lights may throw shadows, where the original stops at four.
- `material_shadow_sampling.glsl`: a surface steps further out of the shadow of a point light the further it is from it and the more it slants. The original steps by one fixed length, which leaves stripes on far walls.
- `fragment_light.dart`, `flutter_scene_light_trace.frag`, `gi_scene.dart`: the traced rays know sixteen lamps, and rectangles that give light besides points, spots and suns.

## Rooms and surfaces

- `SurfaceGrain` on `PhysicallyBasedMaterial` (`physically_based_material.dart`, `texture_transform_cache.dart`, `grain.glsl`, `flutter_scene_standard.frag`): fine bumps and uneven patches worked out in the shader from the place on the object, without a texture. A material without it draws as before.
- `ReflectionProbeComponent.perSurface` (`reflection_probe_component.dart`, `light.dart`, `engine_lighting.dart`, `scene.dart`, `material_scene_inputs.glsl`, `material_lighting.glsl`): every surface decides by its own place whether it mirrors what the probe captured. The original lets the camera decide for the whole view, so one picture could not show a room and the world outside it. What the capture sees through an opening is the environment, not black.
- `scene.dart`: what a probe captures is lit by the traced light of the picture before. The original lit it with the open sky alone, so a mirror in a dark room showed bright walls.
- `fragment_light.dart`, `flutter_scene_light_trace.frag`: a material can be loose. A probe inside a loose form measures the light around that form instead of resting, so a hand that passes over a probe no longer changes the light of the whole cell from one picture to the next.
- `material_shadow_sampling.glsl`: with `smoothShadows`, a shadow with an edge wider than 16 dots of its map is read with one smooth read per sample, which hides the pattern of the samples.

## Faults of the original

- `flutter_scene_irradiance_blend_depth.frag`, always: a probe that starts anew takes its first distances as they are. The original mixed them with whatever the texture held, and one value that is no number stayed for ever, which shows as black cells.
- `draw_order.dart`, `render_scene.dart`, `scene.dart`, `scene_encoder.dart`, `scene_pass.dart`, `depth_prepass.dart`, `velocity_pass.dart`, always: groups of draws go in the order in which the scene's walk first meets what they share, and keep it for as long as the scene lives. The original sorts them by identity hash, which is another one in every run, so chance decided which of two parts at the same depth was seen. `Scene.resetDrawOrder` gives the order out anew, for a picture that stands by itself.
- `frame_transients.dart`, `scene.dart`, always: a scene that goes while it gets ready ends its wait for the graphics card. The original waits until the card answers, which holds the scene for ever when it never does.
