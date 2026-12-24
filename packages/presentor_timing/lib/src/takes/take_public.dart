import "dart:convert";

import "package:meta/meta.dart";
import "package:presentor_timing/src/takes/take.dart";
import "package:presentor_timing/src/takes/take_resolved.dart";

/// What an editor approved to leave with a shared take. Everything else
/// stays: nothing is shared because nobody thought of it.
@immutable
class TakeDisclosure {
  /// Shares the timing and the numbers of the slides, and also [title] and
  /// [fields] when given.
  const TakeDisclosure({this.title, this.fields = const {}});

  /// The title to share, or null for none.
  final String? title;

  /// The fields of a result to share, by operation, such as
  /// `{"award@1": {"points"}}`.
  final Map<String, Set<String>> fields;
}

/// A take as it may be shared: the edited timing with the editor's approved
/// fields, without the talk's name, people, keys, sounds, dates or edits.
@immutable
class PublicTake {
  /// What of [take] may be shared under [disclosure].
  ///
  /// Throws a [StateError] while the take has conflicts to settle.
  factory PublicTake(
    ResolvedTake take, [
    TakeDisclosure disclosure = const TakeDisclosure(),
  ]) {
    if (take.conflicts.isNotEmpty) {
      throw StateError("Settle first: ${take.conflicts.first}");
    }
    final numbers = <String, int>{};
    int numberOf(String id) => numbers[id] ??= numbers.length + 1;
    final json = <String, Object?>{
      "presentorPublicTake": 1,
      "title": ?disclosure.title,
      "lengthUs": take.length.inMicroseconds,
      "visits": [
        for (final segment in take.segments)
          {
            "slide": segment.visit.slide + 1,
            "stage": segment.visit.stage + 1,
            "startUs": segment.start.inMicroseconds,
            "endUs": segment.end.inMicroseconds,
          },
      ],
      "outcomes": [
        for (final outcome in take.outcomes)
          if (outcome.output case final at?)
            {
              "outcome": numberOf(outcome.id),
              "atUs": at.isNegative ? 0 : at.inMicroseconds,
              if (outcome.corrects case final target?)
                "corrects": numberOf(target),
              if (disclosure.fields[outcome.record.operation]
                  case final approved?) ...{
                "operation": outcome.record.operation,
                "result": {
                  for (final name in approved)
                    if (outcome.record.result.containsKey(name))
                      name: outcome.record.result[name],
                },
              },
            },
      ],
    };
    return PublicTake._(
      json,
      List.unmodifiable(_leaksIn(json, take.take, disclosure)),
    );
  }

  const PublicTake._(this.json, this.leaks);

  /// The shared take.
  final Map<String, Object?> json;

  /// What the approved text gives away besides itself, such as a name in a
  /// caption, as lines for the editor. Share nothing while there are any.
  final List<String> leaks;

  /// The shared take as text.
  String encode() => "${const JsonEncoder.withIndent("  ").convert(json)}\n";

  static List<String> _leaksIn(
    Map<String, Object?> json,
    PerformanceTake take,
    TakeDisclosure disclosure,
  ) {
    final shared = _textsIn(json).map((text) => text.toLowerCase()).toSet();
    final secrets = _secretsOf(take, disclosure);
    return [
      for (final MapEntry(key: secret, value: what) in secrets.entries)
        if (shared.any((text) => _gives(text, secret)))
          'The shared text holds $what: "$secret"',
    ];
  }

  static bool _gives(String text, String secret) => secret.length < 3
      ? RegExp(
          "(^|[^\\p{L}\\p{N}])${RegExp.escape(secret)}([^\\p{L}\\p{N}]|\$)",
          unicode: true,
        ).hasMatch(text)
      : text.contains(secret);

  static Map<String, String> _secretsOf(
    PerformanceTake take,
    TakeDisclosure disclosure,
  ) {
    final secrets = <String, String>{};
    void hide(String text, String what) {
      final folded = text.trim().toLowerCase();
      if (folded.isNotEmpty) secrets.putIfAbsent(folded, () => what);
    }

    final manifest = take.manifest;
    hide(manifest.id, "the id of the take");
    hide(manifest.talk, "the id of the talk");
    if (disclosure.title == null) hide(manifest.title, "the talk's title");
    for (final slide in manifest.slides) {
      hide(slide, "the name of a slide");
    }
    for (final visit in take.visits) {
      hide(visit.key, "the name of a stage");
    }
    for (final sound in manifest.studio.sounds.values) {
      hide(sound.name, "the name of a sound");
      hide(sound.hash, "a sound");
    }
    _textsIn(
      manifest.initial,
    ).forEach((text) => hide(text, "something private"));
    final approved = <String>{};
    for (final outcome in take.outcomes.values) {
      final fields = disclosure.fields[outcome.operation] ?? const {};
      for (final MapEntry(:key, :value) in outcome.result.entries) {
        for (final text in _textsIn(value)) {
          fields.contains(key)
              ? approved.add(text.trim().toLowerCase())
              : hide(text, 'the private "$key" of an outcome');
        }
      }
      _textsIn(
        outcome.motion,
      ).forEach((text) => hide(text, "the choices of a motion"));
    }
    return secrets..removeWhere((text, _) => approved.contains(text));
  }

  static Iterable<String> _textsIn(Object? json) => switch (json) {
    final String text => [text],
    final Map<Object?, Object?> map => map.values.expand(_textsIn),
    final List<Object?> list => list.expand(_textsIn),
    _ => const [],
  };
}
