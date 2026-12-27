/// Scripts: descriptions of what to do over time, and the player that plays
/// them on a [Signals].
library;

import "package:presentor/src/core/signal.dart";

export "src/core/signal.dart"
    show Binding, Signal, SignalLayer, SignalReader, Signals;
export "src/script/script.dart"
    show
        ContextScript,
        Script,
        ScriptCondition,
        ScriptDecision,
        ScriptGroup,
        ScriptPoint,
        ScriptTiming,
        ScriptTransaction,
        TweenChain,
        TweenScript,
        TweenSequenceScript,
        act,
        contextual,
        cue,
        fork,
        nextFrame,
        nothing,
        steps,
        wait,
        waitUntil;
export "src/script/script_event.dart";
export "src/script/script_player.dart" hide ScriptPeers;
