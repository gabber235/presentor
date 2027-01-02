import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/check/check_finding.dart";
import "package:presentor_timing/host.dart";

/// What `presentor check` saw of a stage the last time it looked at it.
class SeenStage {
  /// A stage that was made of [stamp] and looked like [looks].
  const SeenStage({
    required this.stamp,
    required this.at,
    required this.looks,
    required this.pictures,
    required this.findings,
    this.motion,
    this.undrawn,
    this.reads,
    this.isDeep = false,
  });

  /// Reads what [toJson] wrote.
  factory SeenStage.fromJson(Map<String, Object?> json) => SeenStage(
    stamp: (json["stamp"]! as Map).cast<String, String>(),
    at: DateTime.parse(json["at"]! as String),
    looks: (json["looks"]! as Map).cast<String, String>(),
    pictures: (json["pictures"]! as Map).cast<String, String>(),
    findings: [
      for (final finding in json["findings"]! as List)
        CheckFinding.fromJson(finding as Map<String, Object?>),
    ],
    motion: json["motion"] as String?,
    undrawn: switch (json["undrawnSeconds"]) {
      final int seconds => Duration(seconds: seconds),
      _ => null,
    },
    reads: (json["reads"] as List?)?.cast<String>().toSet(),
    isDeep: json["isDeep"] as bool? ?? false,
  );

  /// What stands for everything the stage is made of, by what it is.
  final Map<String, String> stamp;

  /// When it was looked at.
  final DateTime at;

  /// What stands for how it looks, by theme.
  final Map<String, String> looks;

  /// The name of its picture at rest in [CheckMemory.pictures], by theme.
  final Map<String, String> pictures;

  /// What was found on it.
  final List<CheckFinding> findings;

  /// What stands for how it moves, or null when that was not looked at.
  final String? motion;

  /// How long it takes to draw its motion, when that was too long to look at
  /// it: 3D without a graphics card.
  final Duration? undrawn;

  /// The names of the signals it reads, or null when that cannot be told.
  final Set<String>? reads;

  /// Whether it holds what gets ready by itself, such as 3D, whose look and
  /// motion nothing here stands for.
  final bool isDeep;

  /// The stage as JSON.
  Map<String, Object?> toJson() => {
    "stamp": stamp,
    "at": at.toIso8601String(),
    "looks": looks,
    "pictures": pictures,
    "findings": [for (final finding in findings) finding.toJson()],
    "motion": ?motion,
    "undrawnSeconds": ?undrawn?.inSeconds,
    "reads": ?reads?.toList(),
    if (isDeep) "isDeep": true,
  };
}

/// What `presentor check` remembers of a talk from one run to the next, in the
/// folder of its results.
class CheckMemory {
  /// Reads the memory in [folder], which is empty without one or when another
  /// form of it was written there.
  factory CheckMemory.read(Directory folder) {
    final file = File(p.join(folder.path, _file));
    if (!file.existsSync()) return CheckMemory._(folder, const {});
    try {
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      return CheckMemory._(folder, json["form"] == _form ? json : const {});
    } on FormatException {
      return CheckMemory._(folder, const {});
    }
  }

  CheckMemory._(this.folder, this._json);

  static const _file = "memory.json";

  /// Counts up when what is remembered, or how it is looked at, changes.
  static const _form = 2;

  /// The folder of the results.
  final Directory folder;

  final Map<String, Object?> _json;

  /// Where the pictures are.
  Directory get pictures => Directory(p.join(folder.path, "seen"));

  /// The stages that were looked at, by [key and round].
  late final Map<String, SeenStage> stages = {
    for (final MapEntry(:key, :value)
        in ((_json["stages"] as Map?) ?? const {}).entries)
      "$key": SeenStage.fromJson(value as Map<String, Object?>),
  };

  /// What stood for the files every slide may show, by file.
  late final Map<String, String> shared = {
    ...?(_json["shared"] as Map?)?.cast<String, String>(),
  };

  /// What stood for the whole talk when all of it was last looked at, or null.
  String? get digest => _json["digest"] as String?;

  /// The report of the last run that looked at all that changed.
  Map<String, Object?>? get report =>
      (_json["report"] as Map?)?.cast<String, Object?>();

  /// When the last run ended, or null without one.
  DateTime? get at => switch (_json["at"]) {
    final String at => DateTime.parse(at),
    _ => null,
  };

  /// Remembers [stages], of which only [names] are still in the talk, with what
  /// stood for its [shared] files. With a [digest] everything that talk shows
  /// was looked at, so a next run with the same one can give [report].
  void write(
    Map<String, SeenStage> stages, {
    required Set<String> names,
    required Map<String, String> shared,
    required DateTime at,
    String? digest,
    Map<String, Object?>? report,
  }) {
    folder.createSync(recursive: true);
    File(p.join(folder.path, ".memory.lock")).alone(() {
      final now = CheckMemory.read(folder);
      final kept = {
        for (final MapEntry(:key, :value) in {...now.stages, ...stages}.entries)
          if (names.contains(key)) key: value,
      };
      File(p.join(folder.path, _file)).replaceWithString(
        jsonEncode({
          "form": _form,
          "at": at.toIso8601String(),
          "digest": ?digest,
          "report": ?report,
          "shared": shared,
          "stages": {
            for (final MapEntry(:key, :value) in kept.entries)
              key: value.toJson(),
          },
        }),
      );
      _removeUnused({
        for (final stage in kept.values) ...stage.pictures.values,
      });
    });
  }

  void _removeUnused(Set<String> used) {
    if (!pictures.existsSync()) return;
    final old = DateTime.now().subtract(const Duration(hours: 1));
    for (final file in pictures.listSync().whereType<File>()) {
      if (used.contains(p.basename(file.path))) continue;
      // A run next to this one may have just drawn it.
      if (file.lastModifiedSync().isAfter(old)) continue;
      file.deleteSync();
    }
  }
}
