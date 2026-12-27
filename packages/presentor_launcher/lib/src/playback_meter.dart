import "dart:async";
import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The engine's clock and peak, sampled only while a meter is visible.
class PlaybackOutput extends ValueNotifier<({double peak, bool failed})?> {
  /// Starts with no engine attached.
  PlaybackOutput() : super(null);

  /// The single output shared by Studio and live playback.
  static final shared = PlaybackOutput();

  ({Duration clock, bool active, double peak}) Function()? _read;
  ValueChanged<bool>? _visualize;
  Timer? _timer;
  Duration? _clock;
  int _stalled = 0;

  /// Supplies a new engine and switches on analysis if needed.
  void connect({
    required ({Duration clock, bool active, double peak}) Function() read,
    required ValueChanged<bool> visualize,
  }) {
    _stop();
    _read = read;
    _visualize = visualize;
    value = null;
    if (hasListeners) _start();
  }

  /// The device failed to open or start.
  void failed() => value = (peak: 0, failed: true);

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_timer == null && _read != null) _start();
  }

  void _start() {
    _visualize?.call(true);
    _timer = Timer.periodic(100.ms, (_) {
      final sample = _read!();
      if (sample.active && sample.clock == _clock) {
        _stalled++;
      } else {
        _stalled = 0;
      }
      final failed =
          _stalled >= 10 ||
          ((value?.failed ?? false) && sample.clock == _clock);
      _clock = sample.clock;
      value = (peak: sample.peak, failed: failed);
    });
  }

  void _stop() {
    if (_timer == null) return;
    _timer?.cancel();
    _timer = null;
    _visualize?.call(false);
    _stalled = 0;
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }
}

/// Output level over the last 60 dB of headroom, or a device warning.
class PlaybackMeter extends StatelessWidget {
  /// Shows the shared output unless given another [output].
  const PlaybackMeter({this.output, super.key});

  /// The output being monitored.
  final PlaybackOutput? output;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: output ?? PlaybackOutput.shared,
    builder: (context, reading, _) {
      if (reading == null) return const SizedBox.shrink();
      if (reading.failed) {
        return Semantics(
          liveRegion: true,
          child: Text(
            "Check audio output",
            style: 13.0.chrome(color: ChromeColors.ink),
          ),
        );
      }
      final level = (1 + log(max(.001, reading.peak)) / (3 * ln10)).clamp(
        0.0,
        1.0,
      );
      return SizedBox(
        width: 180,
        child: Row(
          children: [
            Text("Output", style: 13.0.chrome(color: ChromeColors.muted)),
            const SizedBox(width: 10),
            Expanded(
              child: LinearProgressIndicator(
                semanticsLabel: "Playback level",
                value: level,
                color: ChromeColors.accentLight,
                backgroundColor: ChromeColors.line,
                minHeight: 6,
              ),
            ),
          ],
        ),
      );
    },
  );
}
