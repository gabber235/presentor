import "dart:convert";
import "dart:io";
import "dart:math";

import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

import "studio_repository.dart";

/// Plays random sequences of what people do with a studio file, on real git
/// with the `presentor` on the path, and checks the rule after every step: a
/// version leaves the file only because someone chose about it, or because an
/// undo or git brought back an earlier file.
///
/// It gets the first seed, how many to play and how far apart they are, and
/// prints a line of JSON for each. It is a program of its own as starting git
/// from one as large as a test takes twenty times as long.
void main(List<String> arguments) {
  final [first, count, apart] = arguments.map(int.parse).toList();
  for (var seed = first; seed < first + count * apart; seed += apart) {
    final played = _Sequence(seed).play();
    stdout.writeln(
      jsonEncode({"counts": played.counts, "broken": played.broken}),
    );
  }
}

/// A value or a whole row: its table, its key and its column, empty for the
/// row. A setting is its one value.
typedef _Spot = (String table, String key, String column);

/// One version, as it reads as JSON.
typedef _Version = String;

/// What a file holds and has open, by [_Spot].
class _Held {
  _Held(this.rows) {
    for (final conflict in rows.conflicts) {
      (open[spotOf(conflict)] ??= {}).addAll([
        for (final version in conflict.versions) versionOf(conflict, version),
      ]);
    }
  }

  final StudioRows rows;
  final open = <_Spot, Set<_Version>>{};

  static final _settings = StudioTable.settings.name;
  static final _clips = StudioTable.clips.name;

  static _Spot spotOf(StudioConflict conflict) => (
    conflict.table,
    jsonEncode(conflict.key),
    conflict.table == _settings ? "" : conflict.column ?? "",
  );

  static _Version versionOf(StudioConflict conflict, Object? version) =>
      jsonEncode(
        conflict.table == _settings && version is Map
            ? version[SettingField.value.columnName]
            : version,
      );

  late final _all = {
    for (final row in rows.rowsOf(StudioTable.settings))
      (_settings, jsonEncode(StudioTable.settings.keyOf(row)), ""): jsonEncode(
        row[SettingField.value.columnName],
      ),
    for (final row in rows.rowsOf(StudioTable.clips)) ...{
      (_clips, jsonEncode([row["id"]]), ""): jsonEncode(row),
      for (final MapEntry(key: column, :value) in row.entries)
        (_clips, jsonEncode([row["id"]]), column): jsonEncode(value),
    },
  };

  Set<_Spot> get spots => {..._all.keys, ...open.keys};

  /// What is in use at [spot].
  _Version at(_Spot spot) => _all[spot] ?? "null";

  /// Whether a value at [spot] is one of a row that is there.
  bool has(_Spot spot) {
    final (table, key, column) = spot;
    return table == _settings || column.isEmpty || _all.containsKey(spot);
  }

  Set<_Version> openAt(_Spot spot) => open[spot] ?? const {};

  /// Whether someone can still come by [version] of [spot]: it is in use, or
  /// open to choose, by itself or as part of a row that is.
  bool offers(_Spot spot, _Version version) {
    if (at(spot) == version && has(spot)) return true;
    if (openAt(spot).contains(version)) return true;
    final (table, key, column) = spot;
    if (column.isEmpty) return false;
    return openAt((table, key, ""))
        .map(jsonDecode)
        .any((row) => row is Map && jsonEncode(row[column]) == version);
  }
}

/// A write of the store that can be undone, and of a choice what it settled.
class _Done {
  _Done(this.change, this.time, {this.choice});

  final StudioChange change;

  /// Which file it was written to, as [_Sequence] counts them.
  final int time;
  final _Choice? choice;
}

class _Choice {
  _Choice(this.conflict, this.settled, {required this.was, required this.now});

  final StudioConflict conflict;
  final Set<StudioConflict> settled;
  final _Version was;
  final _Version now;
}

class _Sequence {
  _Sequence(this.seed) : random = Random(seed);

  final int seed;
  final Random random;
  final repository = StudioRepository(const {});
  final List<String> log = [];
  final Map<String, int> counts = {};
  final List<String> branches = ["main"];
  String branch = "main";

  /// What was chosen about in the history of each branch.
  final chosen = <String, Set<(_Spot, _Version)>>{"main": {}};
  final List<_Done> undos = [];
  final List<_Done> redos = [];

  /// Counts the files there were: git puts another one in the place of the one
  /// it changes.
  int time = 0;
  late String file = identity;

  String get identity {
    final listed = Process.runSync("ls", ["-i", repository.file]);
    return "${listed.stdout}".trim().split(" ").first;
  }

  /// Looks whether git put another file there.
  void touched() {
    final now = identity;
    if (now == file) return;
    file = now;
    time++;
  }

  int next = 100;
  late final StudioStore store = StudioStore.open(repository.file);

  static final _keys = ["One/start", "Two/start"];
  static final _ids = ["a", "b"];
  static final _sounds = [
    for (final (letter, seconds) in [("1", 2), ("2", 5), ("3", 9)])
      StudioSound(
        hash: letter * 64,
        name: "sound $letter",
        format: "wav",
        length: seconds.seconds,
      ),
  ];

  T pick<T>(List<T> of) => of[random.nextInt(of.length)];
  bool chance(double of) => random.nextDouble() < of;
  void count(String step) => counts[step] = (counts[step] ?? 0) + 1;

  _Held get held => _Held(repository.rows);

  Never fail(String why) => throw StateError(why);

  void check(bool holds, String Function() why) {
    if (!holds) fail(why());
  }

  /// Plays it, and gives how often it came to each step and what broke the
  /// rule.
  ({Map<String, int> counts, String? broken}) play() {
    try {
      store.apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on(_keys.first), 1.seconds),
          RowEdit.clip("a", clip("a")),
        ]),
      );
      repository.commit();
      meet();
      for (var step = 0; step < 14; step++) {
        act();
        offered();
      }
      return (counts: counts, broken: null);
    } on Object catch (error, trace) {
      final where = "$trace".split("\n").take(6).join("\n");
      return (
        counts: counts,
        broken: "Sequence $seed: $error\n  ${log.join("\n  ")}\n$where",
      );
    } finally {
      store.close();
      repository.delete();
    }
  }

  /// Has three branches change the same thing, or things that may not go
  /// together, where the last may remove it, and often merges two of them
  /// without choosing, for two branches to choose from there.
  void meet() {
    final about = random.nextInt(7);
    for (var side = 0; side < 3; side++) {
      fork("main");
      side == 2 && chance(.5)
          ? remove()
          : write(
              StudioChange([changed(theClip, about < 2 ? side * 2 : about)]),
              "edit",
            );
      if (chance(.4)) write(edit(), "edit");
    }
    if (chance(.3)) return;
    turn(to: branches[1]);
    merge(from: branches[2], settling: false);
    for (var side = 0; side < 2; side++) {
      fork(branches[1]);
      if (chance(.7)) choose();
    }
  }

  StudioClip clip(String id) => StudioClip(
    id: id,
    track: ClipTrack.sound,
    key: _keys.first,
    sound: TalkSound(pick(_sounds)),
    gain: gain(),
  );

  /// A value nothing else has, or one of a few, so that versions meet that are
  /// the same.
  int value() => chance(.75) ? next++ : 6 + random.nextInt(3);
  double gain() => -value() / 10;

  StudioClip get theClip => repository.rows.layer.clips.single;

  void act() {
    final open = repository.rows.conflicts;
    final steps = <(int, void Function())>[
      (open.isEmpty ? 0 : 3, () => second(about: pick(open))),
      (7, () => write(edit(), "edit")),
      (2, remove),
      (1, prune),
      (2, second),
      (open.isEmpty ? 0 : 7, choose),
      (undos.isEmpty ? 0 : 4, () => back(undos, redos, "undo")),
      (redos.isEmpty ? 0 : 14, () => back(redos, undos, "redo")),
      (branches.length > 5 ? 0 : 1, () => fork(branch)),
      (4, turn),
      (9, merge),
      (3, rebase),
      (2, cherryPick),
    ];
    var at = random.nextInt(steps.fold(0, (sum, step) => sum + step.$1));
    steps.firstWhere((step) => (at -= step.$1) < 0).$2();
  }

  /// Everything that is open can be chosen, unless what it is a value of is
  /// gone, and the store reads the file as it is.
  void offered() {
    store.refresh();
    final rows = repository.rows;
    check(store.rows == rows, () => "the store holds something else");
    check(rows.unread.isEmpty, () => "it does not read: ${rows.unread}");
    check(
      !"${rows.conflicts}".contains(studioConflictMarker),
      () => "a mark of the merge is among ${rows.conflicts}",
    );
    for (final conflict in rows.conflicts) {
      final versions = conflict.versions;
      check(
        versions.length > 1 && versions.distinct.length == versions.length,
        () => "it leaves nothing to choose, or the same twice: $conflict",
      );
      if (versions.length > 2) count("several");
      check(
        !versions.contains(null) ||
            conflict.column == null ||
            conflict.column == ClipField.cutOut.columnName ||
            conflict.table == StudioTable.settings.name,
        () => "nothing is no value of $conflict",
      );
      final row = rows
          .rowsOf(StudioTable.clips)
          .where((row) => row["id"] == conflict.key.first)
          .firstOrNull;
      for (final version in versions) {
        try {
          conflict.taking(version, rows: rows);
        } on FormatException catch (error) {
          final column = conflict.column;
          check(
            column != null &&
                (row == null ||
                    rows.unreadable(StudioTable.clips, {
                          ...row,
                          column: version,
                        }) !=
                        null),
            () => "$version of $conflict cannot be taken: $error",
          );
          count(row == null ? "gone" : "unfit");
        }
      }
    }
  }

  StudioChange edit() {
    final rows = repository.rows;
    final id = chance(.7) ? _ids.first : _ids.last;
    final held = rows.layer.clips.where((clip) => clip.id == id).firstOrNull;
    if (chance(.4)) {
      final cell = StudioSetting.hold.on(chance(.7) ? _keys.first : _keys.last);
      return StudioChange([
        RowEdit.cell(cell, chance(.15) ? null : value().seconds),
      ]);
    }
    if (held == null) return StudioChange([RowEdit.clip(id, clip(id))]);
    return StudioChange([changed(held, random.nextInt(7))]);
  }

  /// Changes one thing of [held]: its sound and the cut in it are of different
  /// lengths, so what two branches make of them may not go together.
  RowEdit changed(StudioClip held, int about) {
    try {
      return switch (about) {
        0 || 1 => RowEdit.clipFields(
          held.copyWith(sound: TalkSound(pick(_sounds))),
          {ClipField.sound},
        ),
        2 || 3 => RowEdit.clipFields(
          held.copyWith(cutOut: () => (1 + random.nextInt(8)).seconds),
          {ClipField.cutOut},
        ),
        4 => RowEdit.clipFields(held.copyWith(offset: value().ms), {
          ClipField.offset,
        }),
        _ => RowEdit.clipFields(held.copyWith(gain: gain()), {ClipField.gain}),
      };
    } on FormatException {
      return RowEdit.clipFields(held.copyWith(gain: gain()), {ClipField.gain});
    }
  }

  /// Writes a plain change, which leaves everything open that is.
  void write(StudioChange change, String step) {
    count(step);
    log.add("$step on $branch: $change");
    final before = repository.rows.conflicts;
    final applied = store.update((_) => change);
    if (!applied.undo.isEmpty) undos.add(_Done(applied.undo, time));
    redos.clear();
    same(before);
  }

  void same(List<StudioConflict> before) {
    final after = repository.rows.conflicts;
    check(
      after.length == before.length && before.every(after.contains),
      () => "nobody chose, but $before became $after",
    );
  }

  void remove() {
    final clips = repository.rows.layer.clips;
    if (clips.isEmpty) return;
    final open = clips.where(
      (clip) =>
          repository.rows.conflicts.any((one) => one.key.first == clip.id),
    );
    final clip = pick(open.isEmpty ? clips : open.toList());
    write(StudioChange.removeClips(clips, {clip.id}), "remove");
  }

  void prune() {
    count("prune");
    log.add("prune on $branch");
    final before = repository.rows.conflicts;
    store.update((held) => held.pruning);
    same(before);
  }

  /// Another process writes something, or something else where [about] is
  /// open.
  void second({StudioConflict? about}) {
    count("second");
    final change = about == null ? edit() : beside(about);
    log.add("a second process on $branch: $change");
    final before = repository.rows.conflicts;
    repository.write((_) => change);
    same(before);
  }

  StudioChange beside(StudioConflict conflict) {
    if (conflict.table == StudioTable.settings.name) {
      return StudioChange([
        RowEdit.cell(
          StudioSetting.hold.on("${conflict.key.first}"),
          value().seconds,
        ),
      ]);
    }
    final id = "${conflict.key.first}";
    final held = repository.rows.layer.clips
        .where((clip) => clip.id == id)
        .firstOrNull;
    if (held == null) return StudioChange([RowEdit.clip(id, clip(id))]);
    final about = switch (conflict.column) {
      "sound" => 0,
      "out_ms" => chance(.7) ? 0 : 2,
      "offset_ms" => 4,
      _ => 5,
    };
    return StudioChange([changed(held, about)]);
  }

  void choose() {
    final seen = repository.rows;
    if (seen.conflicts.isEmpty) return;
    final removable = [
      for (final one in seen.conflicts)
        if (one.column == null &&
            one.versions.contains(null) &&
            seen.conflicts.any(
              (other) => other != one && other.key.first == one.key.first,
            ))
          one,
    ];
    final conflict = pick(
      removable.isNotEmpty && chance(.6) ? removable : seen.conflicts,
    );
    final version = chance(.3)
        ? conflict.heldIn(seen)
        : conflict.versions.contains(null) && chance(.6)
        ? null
        : pick(conflict.versions);
    final StudioChange change;
    try {
      change =
          _Held.versionOf(conflict, version) ==
              _Held.versionOf(conflict, conflict.heldIn(seen))
          ? conflict.keepingIn(seen)
          : conflict.taking(version, rows: seen);
    } on FormatException {
      return;
    }
    if (chance(.25)) second(about: conflict);
    final before = held;
    final spot = _Held.spotOf(conflict);
    log.add("choose $version of $conflict on $branch");
    final applied = store.update((_) => change);
    final after = held;
    if (!applied.skipped.isEmpty) {
      count("unseen");
      check(
        after.rows == before.rows,
        () => "a choice that was not made changed something",
      );
      return;
    }
    final now = _Held.versionOf(conflict, version);
    count(change.edits.any((edit) => edit.row != null) ? "choose" : "keep");
    final settled = before.rows.conflicts.toSet().difference(
      after.rows.conflicts.toSet(),
    );
    final said = {for (final edit in change.edits) ...edit.settles};
    check(
      settled.length == said.length && settled.containsAll(said),
      () => "it said to settle $said and settled $settled",
    );
    check(
      after.rows.conflicts.every(before.rows.conflicts.contains),
      () => "a choice opened something",
    );
    final removes = change.edits.any(
      (edit) => edit.table.name == conflict.table && edit.row == null,
    );
    check(removes || settled.length == 1, () => "one choice settled $settled");
    if (settled.length > 1) count("moot");
    check(
      after.at(spot) == now && (!before.has(spot) || before.offers(spot, now)),
      () => "it holds ${after.at(spot)} and not the $now that was chosen",
    );
    for (final other in settled) {
      final at = _Held.spotOf(other);
      chosen[branch]!.addAll([
        for (final version in other.versions)
          (at, _Held.versionOf(other, version)),
      ]);
    }
    undos.add(
      _Done(
        applied.undo,
        time,
        choice: _Choice(conflict, settled, was: before.at(spot), now: now),
      ),
    );
    redos.clear();
  }

  /// Undoes or does again: a value and its choice go together or not at all,
  /// and nothing opens in a file it never was open in.
  void back(List<_Done> from, List<_Done> to, String step) {
    count(step);
    final done = from.removeLast();
    if (done.choice case final choice? when chance(.4)) {
      second(about: choice.conflict);
    }
    log.add("$step on $branch: ${done.change}");
    final before = held;
    final applied = store.update((_) => done.change);
    final after = held;
    if (!applied.undo.isEmpty) {
      to.add(_Done(applied.undo, time, choice: done.choice));
    }
    if (done.choice != null && !applied.undo.isEmpty) count("$step a choice");
    final was = before.rows.conflicts.toSet();
    final now = after.rows.conflicts.toSet();
    final opened = now.difference(was);
    final settled = was.difference(now);
    final choice = done.choice;
    if (choice == null) {
      check(
        opened.isEmpty && settled.isEmpty,
        () => "the $step of an edit settled $settled and opened $opened",
      );
      return;
    }
    check(
      opened.isEmpty || done.time == time,
      () => "it opened $opened in another file",
    );
    check(
      choice.settled.containsAll(opened) && choice.settled.containsAll(settled),
      () => "it settled $settled and opened $opened",
    );
    final spot = _Held.spotOf(choice.conflict);
    if (opened.contains(choice.conflict)) {
      check(
        after.at(spot) == choice.was,
        () => "it is open again without the value there was",
      );
    }
    if (settled.contains(choice.conflict)) {
      check(
        after.at(spot) == choice.now,
        () => "it is settled without the value that was chosen",
      );
    }
  }

  void commit() {
    if (repository.ask(["status", "--porcelain"]).isEmpty) return;
    log.add("commit on $branch");
    repository.commit();
  }

  void fork(String from) {
    commit();
    final name = "branch${branches.length}";
    log.add("branch $name from $from");
    repository.branch(name, from: from);
    chosen[name] = {...chosen[from]!};
    branches.add(name);
    branch = name;
    touched();
  }

  void turn({String? to}) {
    commit();
    final next = to ?? pick<String>(others);
    log.add("go to $next");
    repository.on(next);
    branch = next;
    touched();
  }

  List<String> get others => [
    for (final name in branches)
      if (name != branch) name,
  ];

  /// The other branches with something this one does not have.
  List<String> get news => [
    for (final name in others)
      if (repository.ask(["rev-list", "-n1", "$branch..$name"]).isNotEmpty)
        name,
  ];

  String commitOf(String name) => repository.ask(["rev-parse", name]).single;

  void merge({String? from, bool settling = true}) {
    commit();
    final other = from ?? (news.isEmpty ? null : pick(news));
    if (other == null) return;
    final bases = repository.ask(["merge-base", "--all", branch, other]);
    final (ours, theirs) = (commitOf(branch), commitOf(other));
    log.add("merge $other into $branch");
    count("merge");
    final stopped =
        repository.run(["merge", "-q", "--no-edit", other]).exitCode != 0;
    touched();
    log.add(stopped ? "it stopped: ${repository.rows.conflicts}" : "it went");
    met(bases, ours, theirs, from: other, stopped: stopped);
    if (!stopped) {
      chosen[branch]!.addAll(chosen[other]!);
      return;
    }
    count("stopped");
    if (settling && chance(.25)) {
      count("aborted");
      log.add("abort");
      if (chance(.7)) choose();
      repository.git(["merge", "--abort"]);
      touched();
      check(
        repository.rows == repository.rowsAt(ours),
        () => "the merge left something behind",
      );
      if (undos.isNotEmpty && chance(.6)) back(undos, redos, "undo");
      return;
    }
    chosen[branch]!.addAll(chosen[other]!);
    if (settling) settle();
    repository.commit();
  }

  /// What someone does while git waits.
  void settle() {
    for (var left = random.nextInt(4); left > 0; left--) {
      chance(.7) ? choose() : write(edit(), "edit");
    }
  }

  void rebase() {
    commit();
    final onto = news.isEmpty ? null : pick(news);
    if (onto == null) return;
    final range = "$onto..$branch";
    if (repository.ask(["rev-list", "--merges", range]).isNotEmpty) return;
    final replayed = repository.ask(["rev-list", "--reverse", range]);
    if (replayed.isEmpty) return;
    final start = commitOf(onto);
    log.add("rebase $branch onto $onto, ${replayed.length} commits");
    count("rebase");
    chosen[branch]!.addAll(chosen[onto]!);
    final stops = <String>{};
    var done = repository.run([
      ...["rebase", "-q", "--empty=keep", "--reapply-cherry-picks", onto],
    ]);
    touched();
    while (done.exitCode != 0) {
      final stop = repository.ask(["rev-parse", "REBASE_HEAD"]).single;
      check(stops.add(stop), () => "git stays at $stop: ${done.stderr}");
      count("stopped");
      log.add("it stopped at $stop: ${repository.rows.conflicts}");
      met(["$stop^"], "HEAD", stop, stopped: true);
      settle();
      repository.git(["add", "-A"]);
      done = repository.run(["rebase", "--continue"]);
      touched();
    }
    final made = repository.ask(["rev-list", "--reverse", "$start..HEAD"]);
    check(
      made.length == replayed.length,
      () => "of ${replayed.length} commits ${made.length} are left",
    );
    for (final (index, commit) in replayed.indexed) {
      if (stops.contains(commit)) continue;
      met(
        ["$commit^"],
        index == 0 ? start : made[index - 1],
        commit,
        result: made[index],
      );
    }
  }

  void cherryPick() {
    commit();
    final from = news.isEmpty ? null : pick(news);
    if (from == null) return;
    final commits = repository.ask([
      ...["rev-list", "--no-merges", "$branch..$from"],
    ]);
    if (commits.isEmpty) return;
    final picked = pick(commits);
    final ours = commitOf(branch);
    log.add("pick $picked of $from on $branch");
    count("pick");
    final stopped =
        repository.run([
          ...["cherry-pick", "--allow-empty", "--keep-redundant-commits"],
          picked,
        ]).exitCode !=
        0;
    touched();
    log.add(stopped ? "it stopped: ${repository.rows.conflicts}" : "it went");
    chosen[branch]!.addAll(chosen[from]!);
    met(["$picked^"], ours, picked, stopped: stopped);
    if (!stopped) return;
    count("stopped");
    settle();
    repository
      ..git(["add", "-A"])
      ..git([
        ...["-c", "core.editor=true", "commit", "-q", "--allow-empty"],
        ...["-m", "picked"],
      ]);
  }

  /// Checks that what git made of [ours] and [theirs], both from [bases],
  /// still offers every version that is open on a side and that the other did
  /// not choose about since, and everything a side set. With several [bases],
  /// it goes by the history of the other side: someone there chose about it, or
  /// had it in use and wrote another value over it.
  void met(
    List<String> bases,
    String ours,
    String theirs, {
    String? from,
    String? result,
    bool stopped = false,
  }) {
    final base = [for (final commit in bases) _Held(repository.rowsAt(commit))];
    final (o, t) = (
      _Held(repository.rowsAt(ours)),
      _Held(repository.rowsAt(theirs)),
    );
    final after = result == null ? held : _Held(repository.rowsAt(result));
    final single = base.length == 1 ? base.single : null;
    final spots = {...o.spots, ...t.spots};
    for (final spot in spots) {
      for (final (side, beside, name) in [
        (o, t, from ?? branch),
        (t, o, branch),
      ]) {
        for (final version in side.openAt(spot)) {
          final against = single == null
              ? chosen[name]!.contains((spot, version)) ||
                    base.any((base) => base.at(spot) == version) &&
                        beside.at(spot) != version
              : single.openAt(spot).contains(version) &&
                    !beside.openAt(spot).contains(version) &&
                    beside.at(spot) != version;
          check(
            against || after.offers(spot, version),
            () =>
                "$version of $spot was open on ${side == o ? "ours" : "theirs"} "
                "and is gone; it holds ${after.at(spot)} with "
                "${after.openAt(spot)} open",
          );
        }
        if (!isSet(spot, side, beside, base)) continue;
        check(
          after.offers(spot, side.at(spot)),
          () =>
              "${side == o ? "ours" : "theirs"} set $spot to ${side.at(spot)}, "
              "which is gone; it holds ${after.at(spot)} with "
              "${after.openAt(spot)} open",
        );
      }
    }
    final known = o.rows.conflicts;
    final fresh = after.rows.conflicts.where((one) => !known.contains(one));
    if (stopped) {
      check(fresh.isNotEmpty, () => "git stopped with nothing new to choose");
    } else if (single != null && o.rows != single.rows && result == null) {
      check(fresh.isEmpty, () => "git went on with $fresh to choose");
    }
  }

  /// Whether [row] at [spot] is one git put together: each value of it is that
  /// of one of several [bases].
  bool isMadeOf(_Version row, _Spot spot, List<_Held> bases) {
    if (bases.length < 2) return false;
    final values = jsonDecode(row);
    if (values is! Map) return false;
    final there = [for (final base in bases) jsonDecode(base.at(spot))];
    return values.entries.every(
      (value) => there.whereType<Map<String, Object?>>().any(
        (base) => base[value.key] == value.value,
      ),
    );
  }

  /// Whether [side] set what it holds at [spot] since each of [bases]: another
  /// value, a choice, a new row beside another, or the removal of one the other
  /// side changed. A row that only puts together what several [bases] have is
  /// the work of git.
  bool isSet(_Spot spot, _Held side, _Held beside, List<_Held> bases) {
    final (table, _, column) = spot;
    if (column.isNotEmpty && !side.has(spot)) return false;
    if (column.isEmpty && isMadeOf(side.at(spot), spot, bases)) return false;
    bool since(_Held base) {
      if (base.openAt(spot).isNotEmpty && side.openAt(spot).isEmpty) {
        return true;
      }
      if (table == StudioTable.clips.name && column.isEmpty) {
        final gone = side.at(spot) == "null";
        final was = base.at(spot) == "null";
        if (gone != was) return true;
        return beside.at(spot) == "null" && side.at(spot) != base.at(spot);
      }
      return base.has(spot) && side.at(spot) != base.at(spot);
    }

    return bases.every(since);
  }
}
