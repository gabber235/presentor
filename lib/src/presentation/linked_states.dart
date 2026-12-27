import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/presentation/presentor.dart" show SignalWriter;
import "package:presentor/src/presentation/tab_link.dart";

/// A value both tabs have, such as whether the timer shows.
class LinkedValue<T> extends LinkedState {
  /// Links [value] as [name], written with [toJson] and read with
  /// [fromJson].
  LinkedValue(
    this.name,
    this.value, {
    required this.toJson,
    required this.fromJson,
  });

  /// Links the switch [value] as [name].
  static LinkedValue<bool> toggle(String name, ValueNotifier<bool> value) =>
      LinkedValue(
        name,
        value,
        toJson: (on) => on,
        fromJson: (json) => json == true,
      );

  /// Links the pick [value] of [options], or of none, as [name].
  static LinkedValue<E?> option<E extends Enum>(
    String name,
    ValueNotifier<E?> value,
    List<E> options,
  ) => LinkedValue(
    name,
    value,
    toJson: (option) => option?.name,
    fromJson: (json) =>
        options.where((option) => option.name == json).firstOrNull,
  );

  @override
  final String name;

  /// The value here.
  final ValueNotifier<T> value;

  /// Writes a value as JSON.
  final Object? Function(T value) toJson;

  /// Reads what [toJson] wrote.
  final T Function(Object? json) fromJson;

  @override
  Object? get snapshot => toJson(value.value);

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    void changed() => tell(snapshot);
    value.addListener(changed);
    return () => value.removeListener(changed);
  }

  @override
  void apply(Object? change) => value.value = fromJson(change);
}

/// Where the talk is: its slide and stage, and the live place left behind
/// while something earlier is looked at.
///
/// What moved the talk is not told, only where it went, and the other tab
/// goes there the way a presenter would, so its slides move as they do here.
class LinkedMoves extends LinkedState {
  /// Links the moves of [presentor].
  LinkedMoves(this.presentor);

  /// The talk in this tab.
  final Presentor presentor;

  late _Place _known;
  bool _restarted = false;
  bool _finished = false;
  bool _pending = false;
  bool _applying = false;

  @override
  String get name => "moves";

  _Place get _here => (presentor.position.value, presentor.parked.value);

  bool get _isMoving =>
      presentor.currentSlide != null &&
      !presentor.animationRef.animator.waitsForInput;

  Map<String, Object?> _told([String? how]) => {
    "at": "${presentor.position.value}",
    "parked": presentor.parked.value?.toString(),
    if (_isMoving) "time": presentor.stageTime.inMicroseconds,
    "how": ?how,
  };

  @override
  Object? get snapshot => _told();

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    var following = true;
    _known = _here;
    void told() {
      _pending = false;
      if (!following) return;
      final how = _restarted
          ? "restart"
          : _finished && _here == _known
          ? "finish"
          : null;
      final moved = _here != _known;
      _restarted = _finished = false;
      _known = _here;
      if (moved || how != null) tell(_told(how));
    }

    void soon() {
      if (_applying || _pending) return;
      _pending = true;
      scheduleMicrotask(told);
    }

    void happened(PresentationEvent event) {
      if (_applying || event is! PresentationHurry) return;
      _finished = true;
      soon();
    }

    void changed() {
      if (_applying) return;
      final (at, parked) = _known;
      final now = presentor.position.value;
      if ((now == at || now == parked) &&
          presentor.currentSlide != null &&
          _isMoving &&
          presentor.stageTime == Duration.zero) {
        _restarted = true;
      }
      soon();
    }

    presentor
      ..position.addListener(soon)
      ..parked.addListener(soon)
      ..addListener(changed);
    final stop = presentor.listen(happened);
    return () {
      following = false;
      stop();
      presentor
        ..position.removeListener(soon)
        ..parked.removeListener(soon)
        ..removeListener(changed);
    };
  }

  @override
  void apply(Object? change) {
    final told = change! as Map<String, Object?>;
    final at = PresentationPosition.tryParse(told["at"]! as String);
    if (at == null) return;
    final parked = switch (told["parked"]) {
      final String place => PresentationPosition.tryParse(place),
      _ => null,
    };
    final time = switch (told["time"]) {
      final int time => time.microseconds,
      _ => null,
    };
    _applying = true;
    try {
      switch (told["how"]) {
        case "finish" when presentor.position.value == at:
          if (_isMoving) presentor.nextStage();
        case "restart":
          if (presentor.position.value != at) presentor.jumpTo(at);
          presentor.restartStage();
        default:
          _goTo(at, parked, time);
      }
    } finally {
      _applying = false;
      _known = _here;
    }
  }

  @override
  void restore(Object? snapshot) {
    apply(snapshot);
    final told = snapshot! as Map<String, Object?>;
    if (told["parked"] != null || told["at"] != "${presentor.position.value}") {
      return;
    }
    final time = told["time"];
    if (time == null && !_isMoving) return;
    _applying = true;
    try {
      presentor.jumpTo(
        presentor.position.value,
        time: time == null ? null : (time as int).microseconds,
      );
    } finally {
      _applying = false;
      _known = _here;
    }
  }

  void _goTo(
    PresentationPosition at,
    PresentationPosition? live,
    Duration? time,
  ) {
    final here = presentor.position.value;
    final left = presentor.parked.value;
    if (here == at && left == live) return;
    if (live == null) {
      if (left != null && at == left) return presentor.returnToLive();
      if (left == null && _playsOnTo(at)) return;
      return _jumpTo(at, time);
    }
    if ((left ?? here) != live) _jumpTo(live, null);
    if (left == live && _playsOnTo(at)) return;
    presentor.review(at);
  }

  void _jumpTo(PresentationPosition at, Duration? time) {
    if (at.slide < presentor.slides.length) {
      return presentor.jumpTo(at, time: time);
    }
    final last = presentor.slides.length - 1;
    presentor
      ..jumpTo(
        PresentationPosition(last, presentor.playthrough.stageCount(last) - 1),
      )
      ..nextSlide();
  }

  /// Presses next when [at] is what follows, as the other tab did, and says
  /// whether that got there. A press while the slide still moves only ends
  /// the motion, so it may take another.
  bool _playsOnTo(PresentationPosition at) {
    final here = presentor.position.value;
    if (here.slide >= presentor.slides.length) return false;
    final isLast =
        here.stage >= presentor.playthrough.stageCount(here.slide) - 1;
    final next = isLast
        ? PresentationPosition(here.slide + 1)
        : PresentationPosition(here.slide, here.stage + 1);
    if (at != next) return false;
    for (var press = 0; press < 3; press++) {
      presentor.nextStage();
      if (presentor.position.value != here) break;
    }
    return presentor.position.value == at;
  }
}

typedef _Place = (PresentationPosition at, PresentationPosition? parked);

/// The time the talk has been going.
class LinkedClock extends LinkedState {
  /// Links [clock].
  LinkedClock(this.clock);

  /// The clock of the talk in this tab.
  final TalkClock clock;

  @override
  String get name => "clock";

  @override
  Object? get snapshot => clock.toJson();

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    var state = clock.state;
    void changed() {
      if (clock.state == state) return;
      state = clock.state;
      tell(snapshot);
    }

    clock.addListener(changed);
    return () => clock.removeListener(changed);
  }

  @override
  void apply(Object? change) => clock.restore(change! as Map<String, Object?>);
}

/// The lines drawn on the slides and the dot of the laser.
class LinkedInk extends LinkedState {
  /// Links [ink], drawn on [slides] slides.
  LinkedInk(this.ink, {required this.slides});

  /// The drawings in this tab.
  final SlideInk ink;

  /// How many slides there are to draw on.
  final int slides;

  final _told = <int, List<int>>{};
  Offset? _pointed;

  @override
  String get name => "ink";

  @override
  bool get isWhole => false;

  List<int> _lengthsOf(int slide) => [
    for (final line in ink.strokesOf(slide)) line.length,
  ];

  static List<double> _flat(Iterable<Offset> line) => [
    for (final point in line) ...[point.dx, point.dy],
  ];

  static Iterable<Offset> _points(Object? flat) sync* {
    final numbers = (flat! as List).cast<num>();
    for (var index = 0; index + 1 < numbers.length; index += 2) {
      yield Offset(numbers[index].toDouble(), numbers[index + 1].toDouble());
    }
  }

  @override
  Object? get snapshot => {
    "lines": {
      for (var slide = 0; slide < slides; slide++)
        if (ink.strokesOf(slide) case final lines when lines.isNotEmpty)
          "$slide": [for (final line in lines) _flat(line)],
    },
  };

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    void drawn() {
      for (var slide = 0; slide < slides; slide++) {
        final before = _told[slide] ?? const [];
        final now = _lengthsOf(slide);
        if (listEquals(before, now)) continue;
        _told[slide] = now;
        final lines = ink.strokesOf(slide);
        final isLonger =
            now.length >= before.length &&
            [for (final (index, length) in before.indexed) now[index] >= length]
                .every((longer) => longer);
        if (!isLonger) tell({"slide": slide, "clear": true});
        final known = isLonger ? before : const <int>[];
        for (final (index, line) in lines.indexed) {
          final from = index < known.length ? known[index] : 0;
          if (from == line.length) continue;
          tell({
            "slide": slide,
            "new": from == 0,
            "points": _flat(line.skip(from)),
          });
        }
      }
    }

    void pointed() {
      final point = ink.laserPoint;
      if (point == _pointed) return;
      _pointed = point;
      tell({
        "laser": point == null ? null : [point.dx, point.dy],
      });
    }

    ink.addListener(drawn);
    ink.laser.addListener(pointed);
    return () {
      ink.removeListener(drawn);
      ink.laser.removeListener(pointed);
    };
  }

  @override
  void apply(Object? change) {
    switch (change) {
      case {"laser": final Object? point}:
        ink.pointAt(
          _pointed = point == null ? null : _points(point).firstOrNull,
        );
      case {"slide": final int slide, "clear": true}:
        ink.clear(slide);
        _told[slide] = const [];
      case {"slide": final int slide, "new": final bool isNew}:
        final points = _points((change as Map)["points"]).toList();
        if (points.isEmpty) return;
        if (isNew) ink.startStroke(slide, points.removeAt(0));
        for (final point in points) {
          ink.extendStroke(slide, point);
        }
        _told[slide] = _lengthsOf(slide);
    }
  }

  @override
  void restore(Object? snapshot) {
    final lines = (snapshot! as Map)["lines"] as Map;
    for (final MapEntry(key: slide, value: drawn) in lines.entries) {
      for (final line in drawn as List) {
        apply({
          "slide": int.parse(slide as String),
          "new": true,
          "points": line,
        });
      }
    }
  }
}

/// The live state a talk names with [TakeSignals], such as what a live input
/// changed on a slide.
///
/// What the scripts of the slides move, every tab moves by itself. What an
/// input starts plays in the tab it was given to, so that tab tells every
/// change, also while it moves. What a cue starts plays in both tabs, and
/// there the slides are right.
class LinkedSignals extends LinkedState {
  /// Links [saved] of [presentor].
  LinkedSignals(this.presentor, this.saved, {required this.isPresenter});

  /// The talk in this tab.
  final Presentor presentor;

  /// The state and how it is written.
  final List<SavedSignal> saved;

  /// Whether this tab shows the presenter view.
  final bool isPresenter;

  bool _isTaking = false;

  @override
  String get name => "signals";

  @override
  bool get isWhole => false;

  Map<String, Object?> _told(Iterable<SavedSignal> entries) => {
    "at": "${presentor.position.value}",
    "values": {
      for (final entry in entries)
        entry.key: {
          ...entry.capture(presentor.signals),
          "accepted": presentor.hasAccepted(entry.signal),
          "free": !presentor.isMovedBySlides(entry.signal),
        },
    },
  };

  @override
  Object? get snapshot => _told(saved);

  @override
  VoidCallback follow(void Function(Object? change) tell) {
    final changed = <SavedSignal>{};
    final foreign = <SavedSignal, SignalData>{};
    var following = true;
    var pending = false;

    void settle() {
      pending = false;
      if (!following) return;
      _take(() {
        presentor.signals.publish({
          for (final MapEntry(key: entry, value: before) in foreign.entries)
            if (!changed.contains(entry)) entry.signal: before,
        });
      });
      foreign.clear();
      if (changed.isEmpty) return;
      final told = _told(changed);
      changed.clear();
      tell(told);
    }

    void happened(SavedSignal entry, Object? before) {
      if (_isTaking) return;
      final phase = SchedulerBinding.instance.schedulerPhase;
      switch (presentor.writerOf(entry.signal)) {
        case SignalWriter.slides:
          return;
        case SignalWriter.cue when isPresenter:
          foreign.putIfAbsent(entry, () => entry.signal.dataOf(before));
        case SignalWriter.other
            when isPresenter && phase == SchedulerPhase.transientCallbacks:
          return;
        case SignalWriter.cue || SignalWriter.input || SignalWriter.other:
          changed.add(entry);
      }
      if (pending) return;
      pending = true;
      scheduleMicrotask(settle);
    }

    final subscriptions = [
      for (final entry in saved)
        presentor.signals.listen(
          entry.signal,
          (before, _) => happened(entry, before),
        ),
    ];
    return () {
      following = false;
      for (final subscription in subscriptions) {
        subscription.cancel();
      }
    };
  }

  void _take(VoidCallback change) {
    _isTaking = true;
    try {
      change();
    } finally {
      _isTaking = false;
    }
  }

  @override
  void apply(Object? change) {
    final {"at": at, "values": values as Map<String, Object?>} =
        change! as Map<String, Object?>;
    final isHere = at == "${presentor.position.value}";
    final taken = <Signal, SignalData>{};
    final accepted = <Signal>{};
    final free = <Signal>{};
    for (final entry in saved) {
      final told = values[entry.key] as Map<String, Object?>?;
      if (told == null) continue;
      taken[entry.signal] = entry.load(told);
      if (told["accepted"] == true) accepted.add(entry.signal);
      if (isHere && told["free"] == true) free.add(entry.signal);
    }
    _take(() => presentor.takeOver(taken, accepted: accepted, free: free));
  }
}
