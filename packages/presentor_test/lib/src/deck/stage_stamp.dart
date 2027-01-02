import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:flutter/painting.dart";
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
        deck: inputs["deck"] as String?,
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

  /// The parts of a stamp, each with how a report says that it changed.
  static const words = {
    "code": "its code",
    "shared": "a file every slide can use",
    "settings": "its times, settings or sounds",
    "start": "what the slides before it leave behind",
  };

  /// The stamp of [stage] of [slide], which [reads] the signals of these names.
  /// Without them it may show anything, so all there is counts as its own.
  Map<String, String> of(int slide, int stage, {required Set<String>? reads}) {
    final start = _start(
      slide,
      reads == null ? null : {...reads, ..._scripts[slide]},
    );
    return {
      "code": reads == null ? _everyFile : _codeOf(slide),
      "shared": _shared,
      "settings": _settings(slide, stage, reads),
      "start": _digest([
        ...start.values,
        for (final earlier in start.from) _whole(earlier),
        // The page before turns away in the first stage and is gone after it.
        if (stage == 0)
          for (final page in start.pages) _codeOf(page),
      ]),
    };
  }

  String _codeOf(int slide) =>
      switch (_code.of(_classOf(session.deck.slides[slide]))) {
        null => _everyFile,
        final parts => _digest(parts),
      };

  String _settings(int slide, int stage, Set<String>? reads) => _digest([
    for (final MapEntry(key: cell, :value)
        in session.deck.playedOverrides.cells.entries)
      if (cell.setting == StudioSetting.knob &&
          (reads == null || reads.contains(cell.key)))
        "${cell.key}=$value",
    for (final stage in session.filmed.slides[slide].stages.take(stage + 1))
      ..._timesOf(stage),
  ]);

  /// What the script of each slide reads, by slide.
  late final List<Set<String>> _scripts = () {
    final play = session.playAgain();
    final scripts = <Set<String>>[];
    for (var slide = 0; slide < session.deck.slides.length; slide++) {
      final reads = <String>{};
      startNotingReads(slide, into: reads);
      try {
        play.steps(slide);
      } finally {
        stopNotingReads();
      }
      scripts.add(reads);
    }
    return scripts;
  }();

  final _wholes = <int, String>{};

  /// What stands for all that decides what [slide] leaves behind.
  String _whole(int slide) => _wholes[slide] ??= () {
    final start = _start(slide, _scripts[slide]);
    return _digest([
      _codeOf(slide),
      _settings(slide, session.play.stageCount(slide), null),
      ...start.values,
      for (final earlier in start.from) _whole(earlier),
    ]);
  }();

  /// What [slide] starts from of the signals it [reads], or of all without
  /// them: the values that can be written down, the earlier slides that decide
  /// what the others hold, and the slides whose pages are still on stage.
  ({List<String> values, List<int> from, List<int> pages}) _start(
    int slide,
    Set<String>? reads,
  ) {
    final values = <String>[];
    final from = <int>{};
    final pages = <int>[];
    final defaults = Signals(overrides: session.play.overrides);
    for (final MapEntry(key: signal, value: data)
        in session.play.worldAt(slide).entries) {
      final name = signal.nameOn(slide);
      if (reads != null && !reads.contains(name)) continue;
      if (data.value case Cast(:final actors)) {
        // The number of a page says which slide it is, and moves on when a slide
        // is put before it.
        final others = actors.where((actor) => actor is! SlidePage);
        values.add(
          "$name=${[for (final actor in others) actor.name]} "
          "${actors.length - others.length}",
        );
        for (final actor in actors) {
          if (actor is SlidePage) {
            pages.add(actor.index);
            continue;
          }
          bool isThere(SignalData data) => (data.value as Cast).contains(actor);
          from.add(_makerOf(signal, slide, isThere));
        }
        continue;
      }
      final text = _inWords(data.value);
      values.add("$name=${text ?? data.value.runtimeType}");
      final atFirst = defaults.initialData(signal);
      if (text == null && !identical(data.value, atFirst.value)) {
        from.add(_makerOf(signal, slide, (data) => data.value));
      }
      if (data is ReactiveSignalData && !identical(data._rule, atFirst._rule)) {
        from.add(_makerOf(signal, slide, (data) => data._rule));
      }
    }
    // The random choices of a slide go by its number.
    if (reads?.contains(_chance) ?? true) values.add("$_chance=$slide");
    return (values: values..sort(), from: from.toList()..sort(), pages: pages);
  }

  /// The last slide before [slide] that gave [signal] the [part] it starts with.
  int _makerOf(
    Signal signal,
    int slide,
    Object? Function(SignalData data) part,
  ) {
    Object? at(int slide) => switch (session.play.worldAt(slide)[signal]) {
      null => null,
      final data => part(data),
    };
    final now = at(slide);
    var earlier = slide - 1;
    while (earlier > 0 && identical(at(earlier), now)) {
      earlier--;
    }
    return earlier;
  }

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

/// What stands for random choices among the names of signals.
const _chance = "chance";

/// Writes the name of every signal that is read from now on, for [slide], [into]
/// this set, until [stopNotingReads].
void startNotingReads(int slide, {required Set<String> into}) {
  Signals.debugOnRead = (signal) => into.add(signal.nameOn(slide));
  debugOnRandom = () => into.add(_chance);
}

/// Ends what [startNotingReads] began.
void stopNotingReads() {
  Signals.debugOnRead = null;
  debugOnRandom = null;
}

/// The name of a signal in what `presentor check` remembers.
extension SignalInStamps on Signal {
  /// What a stamp of [slide] calls this signal by. Signals of one name count as
  /// one. That of a page says how far the page is from the slide, as its number
  /// moves on when a slide is put before it.
  String nameOn(int slide) {
    final name = debugLabel ?? "a signal without a name";
    return name.replaceFirstMapped(
      _ofPage,
      (found) => "page ${int.parse(found[1]!) - 1 - slide}",
    );
  }

  static final _ofPage = RegExp(r"^slide (\d+)(?=_|$)");
}

extension on SignalData {
  /// What works its value out, or null when nothing does.
  Object? get _rule => switch (this) {
    ConstantSignalData() => null,
    DerivedSignalData(:final derive) => derive,
    ComputedSignalData(:final compute) => compute,
  };
}

/// All of [value] in words, or null when words may leave something out.
String? _inWords(Object? value) => switch (value) {
  null => "null",
  num() => "${value.runtimeType} $value",
  bool() => "$value",
  String() => jsonEncode(value),
  Duration() => "${value.inMicroseconds} us",
  Enum() => "${value.runtimeType}.${value.name}",
  Offset() => "Offset ${value.dx} ${value.dy}",
  Size() => "Size ${value.width} ${value.height}",
  Rect() => "Rect ${value.left} ${value.top} ${value.right} ${value.bottom}",
  Alignment() => "Alignment ${value.x} ${value.y}",
  Color() when value.runtimeType == Color =>
    "Color ${value.a} ${value.r} ${value.g} ${value.b} ${value.colorSpace}",
  Map() => _listInWords([
    for (final MapEntry(:key, :value) in value.entries) ...[key, value],
  ]),
  List() || Set() => _listInWords(value as Iterable),
  _ => null,
};

String? _listInWords(Iterable<Object?> values) {
  final texts = [for (final value in values) _inWords(value)];
  return texts.contains(null) ? null : "$texts";
}
