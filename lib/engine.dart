/// The engine under a slide, for tools and tests that play one by hand or
/// show the controls of a talk, as Studio does.
///
/// A talk never needs it: a slide gets an [AnimationRef], and a host drives a
/// [Presentor]. What is here may change in any release.
library;

import "package:presentor/presentor.dart";

export "src/animation/animator.dart"
    show
        AnimationRefEngine,
        Animator,
        AnimatorResult,
        Finished,
        Running,
        Waiting;
export "src/animation/playthrough.dart" show PlaythroughEngine;
export "src/core/signal.dart" show KnobSignals;
export "src/knobs/knob_edit.dart" show HoldsEdit;
export "src/knobs/knob_handles.dart" show KnobHandles, SlideOverlay;
export "src/knobs/studio_control.dart" show ControlGuard;
