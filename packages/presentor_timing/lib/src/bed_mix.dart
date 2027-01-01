import "dart:math";

import "package:meta/meta.dart";
import "package:presentor_timing/src/clip_mix.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/placed_clip.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_sound.dart";

/// How a level runs from one end of a change to the other.
enum LevelLaw {
  /// Straight, for sounds that share their material, such as the stems of one
  /// piece, a duck or a switch: halfway is half as loud a signal.
  linear,

  /// Straight in power, for sounds that have nothing to do with each other,
  /// such as two songs: as one goes and the other comes their sum stays as
  /// loud, also when a third takes over halfway.
  power;

  /// The level at [part], from 0 to 1, of a change from [from] to [to].
  double between(double from, double to, double part) => switch (this) {
    linear => from + (to - from) * part,
    power => sqrt(max(0, from * from + (to * to - from * from) * part)),
  };
}

/// One change of a level: [at] a moment it leaves [from] and is [to] once
/// [length] has passed.
typedef LevelTurn = ({
  Duration at,
  double from,
  double to,
  Duration length,
  LevelLaw law,
});

/// A level over time, kept as every change it was given. A change that comes
/// while another is under way goes on from the level there, so it never
/// jumps, and the level at any earlier moment can still be read.
class LevelLine {
  /// A level that stands at [start] until its first [turn].
  LevelLine(this.start);

  /// The level before the first change.
  final double start;

  final _turns = <LevelTurn>[];

  /// The shortest change: shorter than this is heard as a click.
  static final shortest = 8.ms;

  /// Every change so far, in order.
  List<LevelTurn> get turns => List.unmodifiable(_turns);

  /// Where the last change ends up.
  double get target => _turns.lastOrNull?.to ?? start;

  /// When the last change is done, or null when it never changed.
  Duration? get settles => switch (_turns.lastOrNull) {
    final turn? => turn.at + turn.length,
    null => null,
  };

  /// Changes to [to] over [over], from the level it has [at] that moment. A
  /// moment before the last change counts as that of the last change.
  void turn(
    double to, {
    required Duration at,
    required Duration over,
    LevelLaw law = LevelLaw.linear,
  }) {
    final last = _turns.lastOrNull;
    final from = last != null && at < last.at ? last.at : at;
    final level = levelAt(from);
    if (last?.at == from) _turns.removeLast();
    _turns.add((
      at: from,
      from: level,
      to: to,
      length: over < shortest ? shortest : over,
      law: law,
    ));
  }

  /// Changes to [to] as [turn] does, unless that is where it goes already.
  void aim(double to, {required Duration at, required Duration over}) {
    if (to != target) turn(to, at: at, over: over);
  }

  /// The level [at] a moment.
  double levelAt(Duration at) {
    for (final turn in _turns.reversed) {
      if (turn.at > at) continue;
      if (at >= turn.at + turn.length) return turn.to;
      final part = (at - turn.at).inMicroseconds / turn.length.inMicroseconds;
      return turn.law.between(turn.from, turn.to, part);
    }
    return start;
  }

  /// The changes under way at some moment after [from] and before [until].
  Iterable<LevelTurn> turnsIn(Duration from, Duration until) sync* {
    var next = until;
    for (final turn in _turns.reversed) {
      final end = turn.at + turn.length;
      if (turn.at < until &&
          _earlier(end, next) > from &&
          turn.from != turn.to) {
        yield turn;
      }
      if (turn.at <= from) return;
      next = turn.at;
    }
  }

  static Duration _earlier(Duration a, Duration b) => a < b ? a : b;
}

/// A sound a bed plays, with where in it the bed plays and how loud.
@immutable
class BedSource {
  /// Plays [sound] from [from] to [to], its whole length without them,
  /// [gain] decibels over how it was recorded; [inLibrary] when its audio is
  /// the folder's sound library's rather than the talk's.
  ///
  /// Throws a [FormatException] when that keeps nothing of the sound.
  BedSource(
    this.sound, {
    this.inLibrary = false,
    this.gain = 0,
    this.from = Duration.zero,
    Duration? to,
  }) : to = to == null || to > sound.length ? sound.length : to {
    if (from.isNegative || from >= this.to) {
      throw FormatException(
        "${sound.name} plays from ${from.inMilliseconds}ms to "
        "${this.to.inMilliseconds}ms, which is nothing",
      );
    }
    if (!gain.isFinite) {
      throw FormatException("${sound.name} has no gain: $gain");
    }
  }

  /// The sound.
  final StudioSound sound;

  /// Whether its audio lies in the sound library rather than in the talk.
  final bool inLibrary;

  /// How loud it plays over how it was recorded, in decibels.
  final double gain;

  /// Where in the sound it starts.
  final Duration from;

  /// Where in the sound it stops.
  final Duration to;

  /// How long it plays.
  Duration get length => to - from;

  /// It as a clip that starts at [start], which finds its audio as every
  /// placed clip does ([AudioFolders.pathOf]).
  PlacedClip placedAt(Duration start) => PlacedClip(
    StudioClip(
      id: inLibrary ? null : "bed",
      track: inLibrary ? ClipTrack.pick : ClipTrack.music,
      key: _key,
      sound: inLibrary ? PinnedSound(sound.hash) : TalkSound(sound),
      gain: gain,
      cutIn: from,
      cutOut: to,
    ),
    sound,
    _key,
    start,
  );

  static const _key = "Bed/sound";

  @override
  bool operator ==(Object other) =>
      other is BedSource &&
      other.sound == sound &&
      other.inLibrary == inLibrary &&
      other.gain == gain &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(sound, inLibrary, gain, from, to);
}

/// What a bed plays when, on a clock of its own that starts at zero: rounds,
/// one after the other, each of one source or of several that start on the
/// same sample. Where a round follows another they may overlap, the one
/// fading into the other.
///
/// It is the same every time it is asked, so any moment of a bed can be
/// found without playing it.
class BedProgram {
  BedProgram._(
    this.sources,
    this.overlap, {
    this.rounds,
    List<int>? order,
    _Bag? bag,
  }) : _order = order,
       _bag = bag {
    if (sources.isEmpty) throw ArgumentError("a bed needs a sound to play");
  }

  /// Plays [source] once.
  factory BedProgram.once(BedSource source) =>
      BedProgram._([source], Duration.zero, rounds: 1, order: const [0]);

  /// Plays [source] again and again, each round fading into the next over
  /// [overlap].
  factory BedProgram.loop(BedSource source, {Duration overlap = .zero}) =>
      BedProgram._([source], overlap, order: const [0]);

  /// Plays [sources] in order, again from the first after the last.
  factory BedProgram.playlist(
    List<BedSource> sources, {
    Duration overlap = .zero,
  }) => BedProgram._(
    List.unmodifiable(sources),
    overlap,
    order: [for (var index = 0; index < sources.length; index++) index],
  );

  /// Plays [sources] shuffled by [seed]: each of them once before any comes
  /// again, and never one twice in a row, also where one shuffle ends and the
  /// next begins, unless it is the only one. The same seed and sources give
  /// the same order on every platform and in every version.
  factory BedProgram.shuffle(
    List<BedSource> sources, {
    required int seed,
    Duration overlap = .zero,
  }) {
    final distinct = List<BedSource>.unmodifiable(sources.toSet());
    return BedProgram._(distinct, overlap, bag: _Bag(distinct.length, seed));
  }

  /// Plays [sources] together, all from the same sample, again and again. A
  /// round lasts as long as the longest of them.
  factory BedProgram.together(
    List<BedSource> sources, {
    Duration overlap = .zero,
  }) => BedProgram._(List.unmodifiable(sources), overlap);

  /// The sounds it plays.
  final List<BedSource> sources;

  /// How long a round and the next one overlap, at most half of either.
  final Duration overlap;

  /// How many rounds it plays, or null when it never ends.
  final int? rounds;

  final List<int>? _order;
  final _Bag? _bag;
  final _starts = <Duration>[Duration.zero];

  late final Duration _longest = sources
      .map((source) => source.length)
      .reduce((a, b) => a > b ? a : b);

  /// Whether every round is the same.
  late final bool _isUniform = _bag == null && (_order?.length ?? 1) == 1;

  /// Which of [sources] play in [round], by index.
  List<int> layersOf(int round) {
    if (_bag case final bag?) return [bag[round]];
    if (_order case final order?) return [order[round % order.length]];
    return [for (var index = 0; index < sources.length; index++) index];
  }

  /// How long [round] lasts.
  Duration lengthOf(int round) =>
      _isUniform ? _longest : sources[layersOf(round).single].length;

  /// How long [round] and the one after it overlap.
  Duration overlapAfter(int round) {
    if (rounds case final rounds? when round >= rounds - 1) return .zero;
    var over = overlap.isNegative ? Duration.zero : overlap;
    for (final length in [lengthOf(round), lengthOf(round + 1)]) {
      if (length ~/ 2 < over) over = length ~/ 2;
    }
    return over;
  }

  /// When [round] starts on the clock of the bed.
  Duration startOf(int round) {
    if (_isUniform) return (_longest - overlapAfter(0)) * round;
    while (_starts.length <= round) {
      final last = _starts.length - 1;
      _starts.add(_starts[last] + lengthOf(last) - overlapAfter(last));
    }
    return _starts[round];
  }

  /// The last round that started by [at] on the clock of the bed.
  int roundAt(Duration at) {
    if (at <= Duration.zero) return 0;
    if (rounds case final rounds? when at >= startOf(rounds - 1)) {
      return rounds - 1;
    }
    if (_isUniform) return at.inMicroseconds ~/ startOf(1).inMicroseconds;
    while (_starts.last <= at) {
      startOf(_starts.length);
    }
    var (low, high) = (0, _starts.length - 1);
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      if (_starts[middle] <= at) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }
}

/// The order of a shuffle: bags of every index once, each bag shuffled on.
class _Bag {
  _Bag(this.size, int seed) : _state = (seed ^ 0x9e3779b9) & _bits {
    if (_state == 0) _state = 1;
    for (var step = 0; step < 16; step++) {
      _next();
    }
  }

  static const _bits = 0xffffffff;

  final int size;
  final _drawn = <int>[];
  int _state;

  int operator [](int index) {
    while (_drawn.length <= index) {
      _draw();
    }
    return _drawn[index];
  }

  void _draw() {
    final bag = [for (var index = 0; index < size; index++) index];
    for (var last = size - 1; last > 0; last--) {
      _swap(bag, last, _next() % (last + 1));
    }
    if (size > 1 && bag.first == _drawn.lastOrNull) {
      _swap(bag, 0, 1 + _next() % (size - 1));
    }
    _drawn.addAll(bag);
  }

  static void _swap(List<int> bag, int a, int b) {
    final moved = bag[a];
    bag[a] = bag[b];
    bag[b] = moved;
  }

  /// A step of xorshift, whose 32 bits come out the same on the web.
  int _next() {
    var state = _state;
    state ^= (state << 13) & _bits;
    state ^= state >> 17;
    state ^= (state << 5) & _bits;
    return _state = state & _bits;
  }
}

/// Where a bed goes on when its lane comes back to it.
enum BedReturn {
  /// Where it would have been had it never left.
  playsOn,

  /// Where it was last heard.
  holds,

  /// From its start.
  restarts,
}

/// What a lane is asked to play: a [program], by the [bed] it stands for.
@immutable
class BedSelection {
  /// Plays [program] for [bed], which a lane compares to know whether it
  /// plays it already.
  const BedSelection(
    this.bed,
    this.program, {
    required this.fade,
    this.returns = BedReturn.playsOn,
  });

  /// What it stands for, such as the author's description of it.
  final Object bed;

  /// What plays when.
  final BedProgram program;

  /// How long it takes over from what played before it.
  final Duration fade;

  /// Where it goes on when the lane comes back to it.
  final BedReturn returns;
}

/// One stretch in which a lane played a bed, from when it was selected until
/// it faded out.
class BedRun {
  BedRun._(
    this.lane,
    this.selection,
    this.start,
    this.origin,
    List<double> levels,
  ) : _levels = [for (final level in levels) LevelLine(level)];

  /// The lane that plays it.
  final BedLane lane;

  /// What it plays.
  final BedSelection selection;

  /// When it was first heard.
  final Duration start;

  /// When its program was at zero, before [start] for one that goes on.
  final Duration origin;

  final _share = LevelLine(0);
  final List<LevelLine> _levels;

  /// When it has faded out, or null while it is selected.
  Duration? get silentFrom => _share.target == 0 ? _share.settles : null;

  /// The level of each source of its program over time.
  List<LevelLine> get levels => List.unmodifiable(_levels);
}

/// A lane of a talk's sound that holds one bed at a time, such as its music
/// or its ambience, as it was played: every bed it was given and every change
/// of a level, by when it happened on the clock of the performance.
///
/// What is asked of it is what should be true from a moment on; how it gets
/// there from whatever sounds then is worked out here. Nothing is ever
/// rewritten, so the mix of any earlier stretch comes out as it was heard
/// ([BedMixing.mixFrom]), also from inside a fade that was interrupted.
class BedLane {
  /// An empty lane called [name].
  BedLane(this.name);

  /// What the lane is called.
  final String name;

  final _runs = <BedRun>[];
  final _gate = LevelLine(1);
  final _duck = LevelLine(1);
  BedRun? _current;

  /// Every stretch it played, in the order they started.
  List<BedRun> get runs => List.unmodifiable(_runs);

  /// The stretch it plays now, or null when it was asked for silence.
  BedRun? get current => _current;

  /// Plays [next] from [at] on, or nothing. What plays already goes on as it
  /// is; anything else gives way over the fade of what comes, or its own when
  /// nothing does. Everything that sounds fades on one clock from where it is,
  /// so a switch in the middle of another neither jumps nor dips.
  ///
  /// The sources of [next] start at [levels], or at full. An explicit
  /// [position] joins the program there when switching to it.
  void select(
    BedSelection? next, {
    required Duration at,
    List<double>? levels,
    Duration? position,
  }) {
    final before = _current;
    if (before?.selection.bed == next?.bed) return;
    final over = (next ?? before!.selection).fade;
    final run = next == null ? null : _runOf(next, at, levels, position);
    for (final other in _runs) {
      if (other == run) continue;
      if (other.silentFrom case final silent? when silent <= at) continue;
      other._share.turn(0, at: at, over: over, law: LevelLaw.power);
    }
    run?._share.turn(1, at: at, over: over, law: LevelLaw.power);
    _current = run;
  }

  BedRun _runOf(
    BedSelection next,
    Duration at,
    List<double>? levels,
    Duration? position,
  ) {
    final last = _runs.where((run) => run.selection.bed == next.bed).lastOrNull;
    final silent = last?.silentFrom;
    if (position == null &&
        last != null &&
        silent != null &&
        silent > at &&
        next.returns != BedReturn.restarts) {
      return last;
    }
    final origin = position != null
        ? at - position
        : switch (next.returns) {
            BedReturn.playsOn => last?.origin,
            BedReturn.holds =>
              last == null ? null : last.origin + (at - silent!),
            BedReturn.restarts => null,
          };
    final run = BedRun._(
      this,
      next,
      at,
      origin ?? at,
      levels ?? List.filled(next.program.sources.length, 1),
    );
    _runs.add(run);
    return run;
  }

  /// Brings the source [index] of the bed it plays to [level], from 0 to 1,
  /// over [over].
  void level(
    int index,
    double level, {
    required Duration at,
    required Duration over,
  }) => _current?._levels[index].aim(level, at: at, over: over);

  /// Lets the lane be heard or not. A lane that is not heard keeps its place.
  void hear({
    required bool heard,
    required Duration at,
    required Duration over,
  }) => _gate.aim(heard ? 1 : 0, at: at, over: over);

  /// Brings the whole lane to [level] under something else, such as a voice.
  void duck(double level, {required Duration at, required Duration over}) =>
      _duck.aim(level, at: at, over: over);

  /// Whether nothing of the lane is heard [at] a moment because it was turned
  /// off ([hear]).
  bool isShutAt(Duration at) => _gate.levelAt(at) == 0;

  /// What of the lane sounds after [from] and before [until].
  Iterable<BedPart> partsIn(Duration from, Duration until) sync* {
    for (final run in _runs) {
      if (run.start >= until) continue;
      if (run.silentFrom case final silent? when silent <= from) continue;
      final program = run.selection.program;
      final first = max(0, program.roundAt(from - run.origin) - 1);
      for (var round = first; round < (program.rounds ?? round + 1); round++) {
        if (run.origin + program.startOf(round) >= until) break;
        for (final layer in program.layersOf(round)) {
          final part = BedPart._(run, round, layer);
          if (part.start < until && part.end > from && part.end > part.start) {
            yield part;
          }
        }
      }
    }
  }
}

/// One source of one round of a bed as a lane plays it: a single stretch of
/// one audio file.
@immutable
class BedPart {
  const BedPart._(this.run, this.round, this.layer);

  /// The stretch it is part of.
  final BedRun run;

  /// The round of the program.
  final int round;

  /// Which source of the program it plays.
  final int layer;

  BedProgram get _program => run.selection.program;

  /// The source it plays.
  BedSource get source => _program.sources[layer];

  Duration get _roundStart => run.origin + _program.startOf(round);

  /// When its source is over, whether or not it is still heard by then.
  Duration get roundEnd => _roundStart + source.length;

  /// When it is first heard.
  Duration get start => _roundStart > run.start ? _roundStart : run.start;

  /// When it is last heard: sooner than [roundEnd] once its bed gives way.
  Duration get end => switch (run.silentFrom) {
    final silent? when silent < roundEnd => silent,
    _ => roundEnd,
  };

  List<LevelLine> get _lines {
    final shape = LevelLine(round > 0 && _into > Duration.zero ? 0 : 1);
    if (shape.start == 0) {
      shape.turn(1, at: _roundStart, over: _into, law: LevelLaw.power);
    }
    final out = _program.overlapAfter(round);
    if (out > Duration.zero) {
      final ends = _roundStart + _program.lengthOf(round);
      shape.turn(0, at: ends - out, over: out, law: LevelLaw.power);
    }
    return [
      run._share,
      run._levels[layer],
      run.lane._gate,
      run.lane._duck,
      shape,
    ];
  }

  Duration get _into => round == 0 ? .zero : _program.overlapAfter(round - 1);

  /// The share of its volume it plays at [at].
  double levelAt(Duration at) =>
      _lines.fold(1, (level, line) => level * line.levelAt(at));

  /// Whether its level changes at some moment after [from] and before
  /// [until].
  bool changesIn(Duration from, Duration until) =>
      _lines.any((line) => line.turnsIn(from, until).isNotEmpty);

  /// How it sounds in a mix that starts at [from], up to [until] or its
  /// [roundEnd].
  ClipMix mixFrom(Duration from, {Duration? until}) {
    final starts = start > from ? start : from;
    final ends = until != null && until < roundEnd ? until : roundEnd;
    final placed = source.placedAt(_roundStart);
    return ClipMix.levelled(
      placed,
      delay: starts - from,
      seek: placed.from + (starts - _roundStart),
      plays: ends - starts,
      startsAt: levelAt(starts),
      fades: _fadesIn(starts, ends),
      cutBefore: starts - start,
      cutAfter: (end > ends ? end : ends) - ends,
    );
  }

  /// The longest a straight fade stands in for a bent one, and the most of
  /// them one change takes.
  static final _piece = 20.ms;
  static const _pieces = 32;

  /// Its level from [from] to [until] as straight fades, counted from [from].
  List<ClipFade> _fadesIn(Duration from, Duration until) {
    final lines = _lines;
    final edges = {
      from,
      until,
      for (final line in lines)
        for (final turn in line.turns) ...[turn.at, turn.at + turn.length],
    }.where((edge) => edge >= from && edge <= until).toList()..sort();
    final fades = <ClipFade>[];
    for (var index = 1; index < edges.length; index++) {
      final (starts, ends) = (edges[index - 1], edges[index]);
      final length = ends - starts;
      final turns = [for (final line in lines) ...line.turnsIn(starts, ends)];
      if (turns.isEmpty) continue;
      final straight = turns.length == 1 && turns.single.law == LevelLaw.linear;
      final pieces = straight
          ? 1
          : (length.inMicroseconds / _piece.inMicroseconds).ceil().clamp(
              1,
              _pieces,
            );
      Duration edge(int piece) =>
          starts + (length.inMicroseconds * piece ~/ pieces).microseconds;
      for (var piece = 0; piece < pieces; piece++) {
        final (a, b) = (edge(piece), edge(piece + 1));
        final (low, high) = (levelAt(a), levelAt(b));
        if (low == high || a == b) continue;
        fades.add(
          ClipFade(after: a - from, from: low, to: high, length: b - a),
        );
      }
    }
    return List.unmodifiable(fades);
  }

  @override
  bool operator ==(Object other) =>
      other is BedPart &&
      identical(other.run, run) &&
      other.round == round &&
      other.layer == layer;

  @override
  int get hashCode => Object.hash(identityHashCode(run), round, layer);
}

/// The mix of the beds of several lanes, for whoever plays or renders it.
extension BedMixing on Iterable<BedLane> {
  /// Everything heard after [from] and before [until], on a mix that starts at
  /// [from]: a sound that plays by then goes on from where it is, as loud as
  /// it is there. It is what a studio plays and a film mixes, in the same form
  /// as placed clips ([ClipMixing.mixFrom]).
  List<ClipMix> mixFrom(Duration from, {required Duration until}) => [
    for (final lane in this)
      for (final part in lane.partsIn(from, until))
        part.mixFrom(from, until: part.end < until ? part.end : until),
  ];
}
