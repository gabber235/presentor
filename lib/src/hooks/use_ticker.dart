import "package:flutter/foundation.dart";
import "package:flutter_hooks/flutter_hooks.dart";

/// Called every frame with the time since the ticker started.
typedef TickerCallback = void Function(Duration elapsed);

/// Calls [onTick] every frame with the time since the widget was first
/// built.
///
/// While [running] is false the ticker rests: it asks for no frames and
/// skips its callback, but its time keeps going, so the first tick after
/// resting gets the real time since the start.
void useTicker(TickerCallback onTick, {ValueListenable<bool>? running}) {
  final vsync = useSingleTickerProvider();
  final callback = useRef(onTick)..value = onTick;
  final ticker = useMemoized(
    () => vsync.createTicker((elapsed) => callback.value(elapsed))..start(),
    [vsync],
  );
  useEffect(() => ticker.dispose, [ticker]);
  useEffect(() {
    if (running == null) return null;
    void follow() => ticker.muted = !running.value;
    follow();
    running.addListener(follow);
    return () => running.removeListener(follow);
  }, [ticker, running]);
}
