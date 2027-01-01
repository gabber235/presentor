import "dart:async";

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/user_settings.dart";

/// A part of a talk's sound the presenter hears or not while presenting.
enum LiveSoundPart {
  /// The sounds of what moves on the slides.
  effects,

  /// The music under the talk.
  music,

  /// The recorded voice.
  voice,
}

/// What of a talk's sound plays while it is presented: nothing unless it is
/// [on], and then its [parts].
@immutable
class LiveSoundChoice {
  /// Plays [parts] while [on].
  const LiveSoundChoice({
    this.on = false,
    this.parts = const {
      LiveSoundPart.effects,
      LiveSoundPart.music,
      LiveSoundPart.voice,
    },
  }) : _volumes = const {};

  const LiveSoundChoice._(this.on, this.parts, this._volumes);

  final Map<LiveSoundPart, int> _volumes;

  /// The loudest setting in percent of the authored volume.
  static const maximum = 150;

  /// The volume of [part] in percent, remembered even while muted.
  int volumeOf(LiveSoundPart part) => _volumes[part] ?? 100;

  /// This choice with [part] set to [percent] of its authored volume.
  LiveSoundChoice withVolume(LiveSoundPart part, int percent) {
    final level = percent.clamp(0, maximum);
    if (level == volumeOf(part)) return this;
    final volumes = {..._volumes, part: level};
    if (level == 100) volumes.remove(part);
    return LiveSoundChoice._(on, parts, volumes);
  }

  /// The choice [text] holds ([toString]), or null for any other text.
  static LiveSoundChoice? parse(String text) {
    final words = text.split(" ");
    if (words.first != "on" && words.first != "off") return null;
    var choice = LiveSoundChoice(
      on: words.first == "on",
      parts: {
        for (final part in LiveSoundPart.values)
          if (words.contains(part.name)) part,
      },
    );
    for (final word in words.skip(1)) {
      if (word.split("=") case [final name, final level]) {
        final part = LiveSoundPart.values.asNameMap()[name];
        final percent = int.tryParse(level);
        if (part != null && percent != null) {
          choice = choice.withVolume(part, percent);
        }
      }
    }
    return choice;
  }

  /// Whether anything plays.
  final bool on;

  /// What plays while it is on.
  final Set<LiveSoundPart> parts;

  /// Whether [part] plays.
  bool plays(LiveSoundPart part) => on && parts.contains(part);

  /// This choice turned on or off.
  LiveSoundChoice toggled() => LiveSoundChoice._(!on, parts, _volumes);

  /// This choice with [part], or without it when it has it.
  LiveSoundChoice toggledPart(LiveSoundPart part) => LiveSoundChoice._(
    on,
    parts.contains(part) ? parts.difference({part}) : {...parts, part},
    _volumes,
  );

  @override
  bool operator ==(Object other) =>
      other is LiveSoundChoice &&
      other.on == on &&
      setEquals(other.parts, parts) &&
      mapEquals(other._volumes, _volumes);

  @override
  int get hashCode => Object.hash(
    on,
    Object.hashAllUnordered(parts),
    Object.hashAll(LiveSoundPart.values.map(volumeOf)),
  );

  @override
  String toString() => [
    if (on) "on" else "off",
    for (final part in LiveSoundPart.values)
      if (parts.contains(part)) part.name,
    for (final part in LiveSoundPart.values)
      if (_volumes[part] case final level?) "${part.name}=$level",
  ].join(" ");
}

/// What of one talk's sound plays while it is presented, as the presenter
/// chose it, remembered between runs by [memory].
class LiveSoundSetting extends ValueNotifier<LiveSoundChoice> {
  /// Starts with what [memory] remembers, or as [fresh] says, which is
  /// without sound.
  LiveSoundSetting({
    this.memory = LiveSoundMemory.none,
    LiveSoundChoice fresh = const LiveSoundChoice(),
  }) : super(memory.read() ?? fresh);

  /// Where the choice is kept between runs.
  final LiveSoundMemory memory;
  Timer? _save;

  /// Changes the live mix immediately and saves once the slider rests.
  void adjustVolume(LiveSoundPart part, int percent) {
    final next = value.withVolume(part, percent);
    if (next == value) return;
    super.value = next;
    _save?.cancel();
    _save = Timer(200.ms, () => memory.write(value));
  }

  @override
  void dispose() {
    if (_save?.isActive ?? false) {
      _save?.cancel();
      memory.write(value);
    }
    super.dispose();
  }

  @override
  set value(LiveSoundChoice choice) {
    if (choice == value) return;
    _save?.cancel();
    super.value = choice;
    memory.write(choice);
  }
}

/// Remembers the [LiveSoundChoice] of a talk.
abstract class LiveSoundMemory {
  /// Creates a memory.
  const LiveSoundMemory();

  /// Remembers the choice of the talk called [talk] in the settings folder of
  /// the user, so it is kept per computer. It is not used on the web or
  /// under `flutter test`.
  const factory LiveSoundMemory.userFile(String talk) = _UserFileMemory;

  /// Does not remember anything.
  static const LiveSoundMemory none = _NoMemory();

  /// The remembered choice, or null when there is none.
  LiveSoundChoice? read();

  /// Remembers [choice], replacing what was remembered before.
  void write(LiveSoundChoice choice);
}

class _NoMemory extends LiveSoundMemory {
  const _NoMemory();

  @override
  LiveSoundChoice? read() => null;

  @override
  void write(LiveSoundChoice choice) {}
}

class _UserFileMemory extends LiveSoundMemory {
  const _UserFileMemory(this.talk);

  final String talk;

  UserSetting get _setting => UserSetting(
    "live_sound_${talk.toLowerCase().replaceAll(RegExp("[^a-z0-9]+"), "_")}",
  );

  @override
  LiveSoundChoice? read() => switch (_setting.read()) {
    null => null,
    final text => LiveSoundChoice.parse(text),
  };

  @override
  void write(LiveSoundChoice choice) => _setting.write("$choice");
}

/// Plays the sound of a talk while a [Presentor] presents it. The app around
/// the presentation makes one and provides it with a [LiveSoundScope].
abstract class LiveSound {
  /// What the presenter hears.
  LiveSoundSetting get setting;

  /// The parts the talk has sound for while it is presented: a clip that
  /// plays with a stage, a beat or a mark. A clip at a fixed time of the
  /// film has no place in a talk the presenter paces.
  ValueListenable<Set<LiveSoundPart>> get offers;

  /// Follows [presentor] until the callback it gives is called.
  VoidCallback follow(Presentor presentor);

  /// Immediately silences private recordings while the host is locked.
  void secretsHidden(bool hidden) {}
}

/// Provides the [sound] of the talk to the presentation below it, which
/// offers keys and dock buttons to turn it on.
class LiveSoundScope extends InheritedWidget {
  /// Provides [sound] to [child].
  const LiveSoundScope({
    required this.sound,
    required super.child,
    this.meter,
    super.key,
  });

  /// Optional output meter shown below the live mixer.
  final Widget? meter;

  /// The sound of the talk.
  final LiveSound sound;

  /// The sound around [context], or null when the app has none.
  static LiveSound? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiveSoundScope>()?.sound;

  @override
  bool updateShouldNotify(LiveSoundScope old) =>
      old.sound != sound || old.meter != meter;
}

/// The dock's speaker and the mixer above it while sound is on.
/// Nothing without a [LiveSoundScope].
class LiveSoundButtons extends StatelessWidget {
  /// Creates the buttons.
  const LiveSoundButtons({super.key});

  static (IconData, String, String) _shown(LiveSoundPart part) =>
      switch (part) {
        LiveSoundPart.effects => (Icons.graphic_eq_rounded, "Effects", "E"),
        LiveSoundPart.music => (Icons.music_note_rounded, "Music", "U"),
        LiveSoundPart.voice => (Icons.mic_none_rounded, "Voice", "V"),
      };

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LiveSoundScope>();
    final sound = scope?.sound;
    if (sound == null) return const SizedBox.shrink();
    void invoke(Intent intent) => Actions.maybeInvoke(context, intent);
    return ListenableBuilder(
      listenable: Listenable.merge([sound.setting, sound.offers]),
      builder: (context, _) {
        final choice = sound.setting.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DockSeparator(),
            DockFlyout(
              panel: choice.on
                  ? ChromeTheme(
                      child: Material(
                        type: MaterialType.transparency,
                        child: SizedBox(
                          width: 250,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              for (final part in LiveSoundPart.values)
                                _channel(
                                  sound,
                                  part,
                                  () => invoke(ToggleSoundPart(part)),
                                ),
                              ?scope?.meter,
                            ],
                          ),
                        ),
                      ),
                    )
                  : null,
              child: TooltipVisibility(
                visible: !choice.on,
                child: DockButton(
                  icon: choice.on
                      ? Icons.volume_up_rounded
                      : Icons.volume_off_rounded,
                  label: choice.on ? "Sound on" : "Sound off",
                  keyLabel: "A",
                  active: choice.on,
                  onPressed: () => invoke(const ToggleSound()),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _channel(LiveSound sound, LiveSoundPart part, VoidCallback toggle) {
    final (icon, name, key) = _shown(part);
    final linked = sound.offers.value.contains(part);
    final choice = sound.setting.value;
    final active = linked && choice.plays(part);
    final volume = choice.volumeOf(part);
    return Row(
      children: [
        TooltipVisibility(
          visible: false,
          child: DockButton(
            icon: icon,
            label: linked ? name : "$name unavailable",
            keyLabel: key,
            active: active,
            onPressed: linked ? toggle : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          name,
                          style: 14.0.chrome(
                            color: active
                                ? ChromeColors.text
                                : ChromeColors.muted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (!active)
                      Text(
                        linked ? "Muted" : "Not linked",
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                    if (linked)
                      Tooltip(
                        message: "Reset $name to 100%",
                        child: InkWell(
                          onTap: () => sound.setting.adjustVolume(part, 100),
                          borderRadius: BorderRadius.circular(5),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              "$volume%",
                              textAlign: TextAlign.end,
                              style: 13.0.chrome(
                                color: active
                                    ? ChromeColors.text
                                    : ChromeColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 28,
                child: Semantics(
                  label: "$name volume",
                  child: SliderTheme(
                    data: const SliderThemeData(
                      trackHeight: 4,
                      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: RoundSliderOverlayShape(overlayRadius: 12),
                      inactiveTrackColor: ChromeColors.line,
                      disabledInactiveTrackColor: ChromeColors.raised,
                      disabledActiveTrackColor: ChromeColors.raised,
                      disabledThumbColor: ChromeColors.line,
                    ),
                    child: Slider(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      value: linked ? volume.toDouble() : 0,
                      max: LiveSoundChoice.maximum.toDouble(),
                      activeColor: active
                          ? ChromeColors.accentLight
                          : ChromeColors.muted,
                      semanticFormatterCallback: (v) => "${v.round()}%",
                      onChanged: linked
                          ? (v) => sound.setting.adjustVolume(part, v.round())
                          : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
  }
}
