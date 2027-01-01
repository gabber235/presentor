/// Input from outside a script while a deck is presented, such as buttons,
/// sliders and the messages of a service: a [LiveInput] turns it into
/// scripts, and a [LiveSimulation] keeps a state that depends on all of it.
library;

import "package:presentor/src/live_input/live_input.dart";
import "package:presentor/src/live_input/live_simulation.dart";

export "src/live_input/live_input.dart";
export "src/live_input/live_simulation.dart";
