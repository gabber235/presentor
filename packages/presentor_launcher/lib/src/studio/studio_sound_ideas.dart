import "package:flutter/services.dart";
import "package:presentor/presentor.dart";

/// Names sounds to search for from words that say what happens on a slide,
/// or gives none where nothing here can.
typedef SoundIdeas = Future<List<String>> Function(String words);

const _channel = MethodChannel("presentor_launcher/sound_ideas");

/// The ideas of the language model built into the system, which only recent
/// Macs have. It runs on the device and is sent only what was typed. Anywhere
/// else, and when it takes too long, it gives none.
Future<List<String>> systemSoundIdeas(String words) async {
  try {
    final answer = await _channel
        .invokeMethod<String>("ideas", words)
        .timeout(6.seconds);
    return soundIdeasIn(answer ?? "");
  } on Object {
    return const [];
  }
}

/// The names in [answer], one to a comma or a line: plain words of one to
/// three each, without repeats, at most [most].
List<String> soundIdeasIn(String answer, {int most = 5}) => {
  for (final part in answer.toLowerCase().split(RegExp(r"[,;\n]")))
    if (part.replaceAll(RegExp(r"^[\s\d.*-]+|[\s.]+$"), "") case final name
        when _name.hasMatch(name))
      name,
}.take(most).toList();

final _name = RegExp(r"^[a-z]+(?:[ -][a-z]+){0,2}$");
