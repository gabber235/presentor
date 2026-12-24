import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/user_settings.dart";

export "package:presentor/src/presentation/lane_play.dart";
export "package:presentor/src/presentation/sound_bed.dart";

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
    this.parts = const {LiveSoundPart.effects, LiveSoundPart.music},
  });

  /// The choice [text] holds ([toString]), or null for any other text.
  static LiveSoundChoice? parse(String text) {
    final words = text.split(" ");
    if (words.first != "on" && words.first != "off") return null;
    return LiveSoundChoice(
      on: words.first == "on",
      parts: {
        for (final part in LiveSoundPart.values)
          if (words.contains(part.name)) part,
      },
    );
  }

  /// Whether anything plays.
  final bool on;

  /// What plays while it is on.
  final Set<LiveSoundPart> parts;

  /// Whether [part] plays.
  bool plays(LiveSoundPart part) => on && parts.contains(part);

  /// This choice turned on or off.
  LiveSoundChoice toggled() => LiveSoundChoice(on: !on, parts: parts);

  /// This choice with [part], or without it when it has it.
  LiveSoundChoice toggledPart(LiveSoundPart part) => LiveSoundChoice(
    on: on,
    parts: parts.contains(part) ? parts.difference({part}) : {...parts, part},
  );

  @override
  bool operator ==(Object other) =>
      other is LiveSoundChoice &&
      other.on == on &&
      setEquals(other.parts, parts);

  @override
  int get hashCode => Object.hash(on, Object.hashAllUnordered(parts));

  @override
  String toString() => [
    if (on) "on" else "off",
    for (final part in LiveSoundPart.values)
      if (parts.contains(part)) part.name,
  ].join(" ");
}

/// What of one talk's sound plays while it is presented, as the presenter
/// chose it, remembered between runs by [memory].
class LiveSoundSetting extends ValueNotifier<LiveSoundChoice> {
  /// Starts with what [memory] remembers, or without sound.
  LiveSoundSetting({this.memory = LiveSoundMemory.none})
    : super(memory.read() ?? const LiveSoundChoice());

  /// Where the choice is kept between runs.
  final LiveSoundMemory memory;

  @override
  set value(LiveSoundChoice choice) {
    if (choice == value) return;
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
}

/// Provides the [sound] of the talk to the presentation below it, which
/// offers keys and dock buttons to turn it on.
class LiveSoundScope extends InheritedWidget {
  /// Provides [sound] to [child].
  const LiveSoundScope({required this.sound, required super.child, super.key});

  /// The sound of the talk.
  final LiveSound sound;

  /// The sound around [context], or null when the app has none.
  static LiveSound? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiveSoundScope>()?.sound;

  @override
  bool updateShouldNotify(LiveSoundScope old) => old.sound != sound;
}

/// The dock's button that turns the talk's sound on or off, and beside it one
/// for each part while it is on. Nothing without a [LiveSoundScope].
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
    final sound = LiveSoundScope.maybeOf(context);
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
            DockButton(
              icon: choice.on
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              label: choice.on ? "Sound on" : "Sound off",
              keyLabel: "A",
              active: choice.on,
              onPressed: () => invoke(const ToggleSound()),
            ),
            if (choice.on)
              for (final part in LiveSoundPart.values)
                if (_shown(part) case (final icon, final name, final key))
                  if (sound.offers.value.contains(part))
                    DockButton(
                      icon: icon,
                      label: name,
                      keyLabel: key,
                      active: choice.parts.contains(part),
                      onPressed: () => invoke(ToggleSoundPart(part)),
                    )
                  else
                    DockButton(
                      icon: icon,
                      label: "$name: nothing is linked to a slide yet",
                      keyLabel: key,
                      onPressed: null,
                    ),
          ],
        );
      },
    );
  }
}
