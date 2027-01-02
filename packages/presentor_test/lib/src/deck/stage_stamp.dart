import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/src/deck/deck_session.dart";

/// What the stages of a talk are made of, each by what stands for it, so one
/// that is made of the same as before need not be looked at again.
///
/// Every part that cannot be told for sure is taken as all there is.
class StageStamps {
  /// The stamps of the talk [session] shows, whose files are written down in
  /// [inputs].
  StageStamps(DeckSession session, File inputs)
    : this._(
        session,
        jsonDecode(inputs.readAsStringSync()) as Map<String, Object?>,
      );

  StageStamps._(this.session, Map<String, Object?> inputs)
    : shared = (inputs["shared"]! as Map).cast<String, String>(),
      _code = SlideCode(
        {
          for (final MapEntry(:key, :value) in (inputs["code"]! as Map).entries)
            "$key": CodeFile.fromJson(value as Map<String, Object?>),
        },
        [for (final slide in session.deck.slides) _classOf(slide)],
      );

  /// Shows the talk.
  final DeckSession session;

  /// What stands for every file any slide may show, by file.
  final Map<String, String> shared;

  final SlideCode _code;

  static String _classOf(Slide slide) =>
      "${slide.runtimeType}".replaceFirst(RegExp("<.*"), "");

  late final _everyFile = _digest([
    for (final file in _code.files.entries) "${file.key} ${file.value.digest}",
  ]);

  late final _shared = _digest([
    for (final file in shared.entries) "${file.key} ${file.value}",
  ]);

  late final _knobs = [
    for (final MapEntry(key: cell, :value)
        in session.deck.playedOverrides.cells.entries)
      if (cell.setting == StudioSetting.knob) "${cell.key}=$value",
  ]..sort();

  /// The parts of a stamp, each with how a report says that it changed.
  static const words = {
    "code": "its code",
    "shared": "a file every slide can use",
    "settings": "its times, settings or sounds",
    "start": "what the slides before it leave behind",
  };

  /// The stamp of [stage] of [slide]. One that [isDeep] shows what no stamp
  /// stands for, so all code counts as its own.
  Map<String, String> of(int slide, int stage, {required bool isDeep}) {
    final files = isDeep
        ? null
        : _code.of(_classOf(session.deck.slides[slide]));
    final start = _start(slide);
    return {
      "code": files == null || start.isOpaque
          ? _everyFile
          : _digest([
              for (final file in files.toList()..sort())
                "$file ${_code.files[file]!.digest}",
            ]),
      "shared": _shared,
      "settings": _digest([
        ..._knobs,
        for (final stage in session.filmed.slides[slide].stages.take(stage + 1))
          ..._timesOf(stage),
      ]),
      "start": start.digest,
    };
  }

  final _starts = <int, ({String digest, bool isOpaque})>{};

  /// What [slide] starts from: every value the slides before it leave.
  ({String digest, bool isOpaque}) _start(int slide) => _starts[slide] ??= () {
    final values = [
      for (final data in session.play.worldAt(slide).values)
        "${data.debugLabel}=${data.value}",
    ]..sort();
    return (digest: _digest(values), isOpaque: values.any(_opaque.hasMatch));
  }();

  /// A value whose text says nothing of what it holds.
  static final _opaque = RegExp("Instance of '|Closure");

  static Iterable<String> _timesOf(TimelineStage stage) => [
    "${stage.key} ${stage.length} ${stage.rests} ${stage.speed}",
    for (final beat in stage.beats) ...[
      "${beat.key} ${beat.start - stage.start} ${beat.length} ${beat.wait} "
          "${beat.speed}",
      for (final mark in beat.marks) "${mark.key} ${mark.at}",
      for (final clip in beat.clips) _soundOf(clip, stage),
    ],
    for (final clip in stage.clips) _soundOf(clip, stage),
  ];

  static String _soundOf(PlacedClip clip, TimelineStage stage) =>
      jsonEncode(clip.movedBy(-stage.start).toJson());

  static String _digest(Iterable<String> parts) =>
      "${md5.convert(utf8.encode(parts.join("\n")))}";
}
