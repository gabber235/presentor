/// A framework for slide decks written in Dart and Flutter, where every
/// slide is code and every animation is a script.
///
/// A deck is a list of [Slide]s. Each slide draws its page in `build` and
/// tells its story in `script`: a script that yields what to show, move
/// and say, one stage per press of the clicker. What moves is held in
/// [Signal]s, so going back, jumping to any slide and rendering a still all
/// show exactly what playing would show.
///
/// Wrap the slides in a [Deck] and show it with [DeckApp], or list several
/// decks in the launcher of the `presentor_launcher` package. Slide
/// templates such as [BulletPointSlide] and [CodeSlide] cover common
/// layouts, and [SlideTheme] gives every slide the same look.
library;

export "package:presentor_timing/presentor_timing.dart";

export "script.dart";
export "src/animation/animator.dart" show AnimationRef, ScriptGenerator;
export "src/animation/beat.dart";
export "src/animation/closure_tween.dart";
export "src/animation/countdown.dart";
export "src/animation/entrance.dart";
export "src/animation/flow.dart";
export "src/animation/frame_grid.dart";
export "src/animation/hermite.dart";
export "src/animation/overrides.dart";
export "src/animation/pacing.dart";
export "src/animation/playthrough.dart" hide PlaythroughEngine;
export "src/animation/slide_script.dart";
export "src/animation/spring.dart";
export "src/animation/stage.dart";
export "src/core/consumer.dart";
export "src/core/random.dart";
export "src/core/signal.dart" hide GivenSignalData, KnobSignals;
export "src/core/signals/clock.dart";
export "src/core/signals/matrix4.dart";
export "src/core/signals/positioned.dart";
export "src/core/slide.dart";
export "src/debug/debug_hud.dart";
export "src/debug/inspect.dart";
export "src/extensions/strings.dart";
export "src/handout/handout_export.dart"
    if (dart.library.js_interop) "src/handout/handout_none.dart";
export "src/handout/handout_pdf.dart"
    if (dart.library.js_interop) "src/handout/handout_none.dart";
export "src/hooks/use_ticker.dart";
export "src/knobs/knob.dart";
export "src/knobs/knob_choice.dart";
export "src/knobs/knob_color.dart";
export "src/knobs/knob_edit.dart" hide HoldsEdit;
export "src/knobs/knob_entry.dart";
export "src/knobs/knob_handles.dart" hide KnobHandles, SlideOverlay;
export "src/knobs/knob_keys.dart";
export "src/knobs/knob_kind.dart";
export "src/knobs/knob_number.dart";
export "src/knobs/knob_rows.dart";
export "src/knobs/studio_control.dart" hide ControlGuard;
export "src/presentation/autoplay.dart";
export "src/presentation/captions.dart";
export "src/presentation/chrome/chrome.dart";
export "src/presentation/chrome/presenter_dock.dart";
export "src/presentation/chrome/studio_colors.dart";
export "src/presentation/clock.dart";
export "src/presentation/deck.dart";
export "src/presentation/design_canvas.dart";
export "src/presentation/extension.dart";
export "src/presentation/fullscreen.dart";
export "src/presentation/ink.dart";
export "src/presentation/interaction.dart";
export "src/presentation/lane_play.dart";
export "src/presentation/live_sound.dart";
export "src/presentation/live_sounds.dart";
export "src/presentation/overview.dart";
export "src/presentation/position.dart";
export "src/presentation/presentation.dart";
export "src/presentation/presentation_event.dart";
export "src/presentation/presentation_history.dart"
    hide PresentationHistoryScope, ProjectorSurface;
export "src/presentation/presenter_interface.dart";
export "src/presentation/presenter_view.dart";
export "src/presentation/presentor.dart" hide SignalWriter;
export "src/presentation/rehearsal.dart";
export "src/presentation/slide_at_stage.dart";
export "src/presentation/slide_links.dart";
export "src/presentation/slide_surface.dart";
export "src/presentation/sound_bed.dart";
export "src/presentation/studio_timeline.dart";
export "src/presentation/talk_clock.dart";
export "src/presentation/theme_mode.dart";
export "src/presentation/typing_guard.dart";
export "src/presentation/windows.dart";
export "src/script/tween.dart";
export "src/templates/big_text_slide.dart";
export "src/templates/bullet_point_slide.dart";
export "src/templates/closing_slide.dart";
export "src/templates/code_slide.dart";
export "src/templates/comparison_slide.dart";
export "src/templates/content_slide.dart";
export "src/templates/image_slide.dart";
export "src/templates/prompt_slide.dart";
export "src/templates/quote_slide.dart";
export "src/templates/reveal.dart";
export "src/templates/section_slide.dart";
export "src/templates/splash_screen.dart";
export "src/templates/two_column_slide.dart";
export "src/theme/slide_background.dart";
export "src/theme/slide_palette.dart";
export "src/theme/slide_theme.dart";
export "src/theme/themes.dart";
export "src/widgets/code/code_block.dart";
export "src/widgets/code/code_language.dart";
export "src/widgets/code/code_text.dart";
export "src/widgets/code/diff_typing.dart";
export "src/widgets/graph/edge_properties.dart";
export "src/widgets/graph/graph.dart";
export "src/widgets/graph/graph_layout.dart";
export "src/widgets/graph/graph_scripts.dart";
export "src/widgets/layout/comparison_table.dart";
export "src/widgets/layout/running_heading.dart";
export "src/widgets/layout/slide_components.dart";
export "src/widgets/layout/slide_frame.dart";
export "src/widgets/pager/page_view.dart";
export "src/widgets/pager/picture_frame.dart";
export "src/widgets/pager/wipe.dart";
export "src/widgets/paint/canvas_kit.dart";
export "src/widgets/paint/plot.dart";
export "src/widgets/primitives/color.dart";
export "src/widgets/primitives/drawing_for.dart";
export "src/widgets/primitives/first_picture.dart";
export "src/widgets/primitives/flip.dart";
export "src/widgets/primitives/getting_ready.dart";
export "src/widgets/primitives/interactive_viewer.dart";
export "src/widgets/primitives/live_only.dart";
export "src/widgets/primitives/number.dart";
export "src/widgets/primitives/opacity.dart";
export "src/widgets/primitives/positioned.dart";
export "src/widgets/primitives/presentor_credit.dart";
export "src/widgets/primitives/rolling_number.dart";
export "src/widgets/primitives/secret.dart";
export "src/widgets/primitives/slide_button.dart";
export "src/widgets/primitives/stand_in.dart" show StandInText;
export "src/widgets/primitives/text.dart";
export "src/widgets/primitives/transform.dart";
export "src/widgets/text/letter_effect.dart";
export "src/widgets/text/letter_look.dart";
export "src/widgets/text/letter_range.dart";
export "src/widgets/text/letter_text.dart";
export "src/widgets/text/letter_typing.dart";
export "src/widgets/text/oklab.dart";
export "src/widgets/text/rising_text.dart";
export "src/widgets/text/text_frame.dart";
export "src/widgets/tiles/tile.dart";
export "src/widgets/tiles/tile_marks.dart";
export "src/widgets/transition/spotlight.dart";
export "src/widgets/transition/transition.dart";
export "src/world/actor.dart";
export "src/world/actor_edges.dart";
export "src/world/actors_paint.dart";
export "src/world/item_list.dart";
export "src/world/place.dart";
export "src/world/room.dart";
export "src/world/slide_page.dart";
export "src/world/slot_box.dart";
export "src/world/turn.dart";
export "src/world/world.dart";
