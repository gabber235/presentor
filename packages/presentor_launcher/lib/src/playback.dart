import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter_soloud/flutter_soloud.dart";
import "package:presentor_launcher/src/playback_meter.dart";

/// Opens desktop audio through the user's sound server when available.
extension Playback on SoLoud {
  static bool _watching = false;

  /// PulseAudio also routes through PipeWire. Fall back to the default
  /// backend for a Linux system with only a hardware output.
  Future<void> openPlayback() async {
    final output = PlaybackOutput.shared;
    try {
      await _openDevice();
    } on Object {
      output.failed();
      rethrow;
    }
    if (!_watching) {
      audioDeviceStartFailures.listen((_) => output.failed());
      _watching = true;
    }
    output.connect(
      read: () => (
        clock: getEngineTime(),
        active: getActiveVoiceCount() > 0,
        peak: max(getApproximateVolume(0), getApproximateVolume(1)),
      ),
      visualize: (enabled) =>
          setVisualizationEnabled(enabled, kind: VisualizationKind.wave),
    );
  }

  Future<void> _openDevice() async {
    Future<void> open(LinuxAudioBackend backend) =>
        init(sampleRate: 48000, bufferSize: 1024, linuxAudioBackend: backend);
    if (defaultTargetPlatform == TargetPlatform.linux) {
      try {
        await open(LinuxAudioBackend.pulseAudio);
        return;
      } on SoLoudCppException {
        if (isInitialized) rethrow;
      }
    }
    await open(LinuxAudioBackend.auto);
  }
}
