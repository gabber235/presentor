import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_timing/host.dart";

/// The folder at the root of a talks folder where Presentor keeps its state.
const stateFolder = ".presentor";

/// The suffix of the file next to a changed managed file that holds the new
/// template, for the person (or their agent) to merge.
const proposalSuffix = ".presentor-new";

/// The sha256 of [bytes] in hex.
String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

/// What Presentor knows of one file it manages.
class ManagedRecord {
  /// A record of a file whose content hashed to [written] when Presentor
  /// wrote it, based on the template that hashed to [template], with the
  /// template hashing to [proposed] waiting next to it when set.
  const ManagedRecord({
    required this.written,
    required this.template,
    this.proposed,
  });

  /// A record of a file written as the template hashing to [hash].
  const ManagedRecord.fresh(String hash) : this(written: hash, template: hash);

  /// Reads a record from `managed.json`.
  factory ManagedRecord.fromJson(Map<String, Object?> json) => ManagedRecord(
    written: json["sha256"]! as String,
    template: json["template"] as String? ?? json["sha256"]! as String,
    proposed: json["proposed"] as String?,
  );

  /// The hash of what Presentor last wrote to the file, or empty when it
  /// never wrote it (a folder older than the records).
  final String written;

  /// The hash of the template the file is based on: the one written, or the
  /// last proposal the person merged.
  final String template;

  /// The hash of the template in the file's [proposalSuffix] file, or `null`
  /// when none waits.
  final String? proposed;

  /// The record as `managed.json` holds it.
  Map<String, Object?> toJson() => {
    "sha256": written,
    if (template != written) "template": template,
    "proposed": ?proposed,
  };

  @override
  bool operator ==(Object other) =>
      other is ManagedRecord &&
      other.written == written &&
      other.template == template &&
      other.proposed == proposed;

  @override
  int get hashCode => Object.hash(written, template, proposed);

  @override
  String toString() => "ManagedRecord($written, $template, $proposed)";
}

/// What happens to one managed file.
enum ManagedOutcome {
  /// It was missing; the template was written.
  created("written"),

  /// It already equals the template.
  current("up to date"),

  /// Nobody changed it since Presentor wrote it; the new template replaced it.
  replaced("updated"),

  /// The person changed it and the template has not changed since; it stays.
  customised("changed here, kept"),

  /// The person changed it and the template changed too: it stays, and the
  /// new template waits next to it to be merged.
  needsMerge("changed here, kept"),

  /// It is no longer part of Presentor and nobody changed it; it was deleted.
  removed("removed"),

  /// It is no longer part of Presentor but the person changed it; it stays
  /// and is no longer tracked.
  released("no longer managed, kept");

  const ManagedOutcome(this.label);

  /// How the outcome reads in a report.
  final String label;

  /// Whether the file changes on disk.
  bool get writes => this == created || this == replaced || this == removed;
}

/// The decision for one managed file: what happens and the record after.
class ManagedDecision {
  /// A decision with [outcome] that leaves [record] (`null` to forget the
  /// file).
  const ManagedDecision(this.outcome, this.record);

  /// What happens to the file.
  final ManagedOutcome outcome;

  /// The record after the decision, or `null` when the file is forgotten.
  final ManagedRecord? record;

  @override
  String toString() => "ManagedDecision($outcome, $record)";
}

/// Decides what to do with a managed file whose template now hashes to
/// [template] (`null` when the file is no longer part of Presentor), whose
/// content hashes to [current] (`null` when missing), known by [record]
/// (`null` when Presentor has no record), with or without a proposal next to
/// it ([proposalExists]). [stock] holds the hashes of content that counts as
/// untouched though Presentor did not write it, such as what `flutter
/// create` makes.
///
/// A file nobody changed follows the template; a changed one is never
/// overwritten.
ManagedDecision decideManaged({
  required String? template,
  required String? current,
  required ManagedRecord? record,
  required bool proposalExists,
  Set<String> stock = const {},
}) {
  if (template == null) {
    if (current == null) {
      return const ManagedDecision(ManagedOutcome.removed, null);
    }
    final untouched =
        record != null &&
        (current == record.written || current == record.template);
    return ManagedDecision(
      untouched ? ManagedOutcome.removed : ManagedOutcome.released,
      null,
    );
  }
  if (current == null) {
    return ManagedDecision(
      ManagedOutcome.created,
      ManagedRecord.fresh(template),
    );
  }
  if (current == template) {
    return ManagedDecision(
      ManagedOutcome.current,
      ManagedRecord.fresh(template),
    );
  }
  if (stock.contains(current)) {
    return ManagedDecision(
      ManagedOutcome.replaced,
      ManagedRecord.fresh(template),
    );
  }
  if (record == null) {
    return ManagedDecision(
      ManagedOutcome.needsMerge,
      ManagedRecord(written: "", template: "", proposed: template),
    );
  }
  if (current == record.written) {
    return ManagedDecision(
      ManagedOutcome.replaced,
      ManagedRecord.fresh(template),
    );
  }
  // A proposal that is gone was merged (or turned down) by the person: the
  // file is now based on it.
  final base = record.proposed != null && !proposalExists
      ? record.proposed!
      : record.template;
  if (base == template) {
    return ManagedDecision(
      ManagedOutcome.customised,
      ManagedRecord(written: record.written, template: base),
    );
  }
  return ManagedDecision(
    ManagedOutcome.needsMerge,
    ManagedRecord(written: record.written, template: base, proposed: template),
  );
}

/// Presentor's state of a talks folder, kept in `.presentor/managed.json`:
/// the command line version that last synced the folder, the version its talks
/// were last moved to, the agents it writes skills for, and a [ManagedRecord]
/// per file it manages.
class ManagedState {
  /// A state of [version] and [migrated] for [agents] with [files].
  ManagedState({
    this.version,
    this.migrated,
    Set<String>? agents,
    Map<String, ManagedRecord>? files,
  }) : agents = agents ?? {},
       files = files ?? {};

  /// Reads the state of the folder at [root]; an empty state when it has
  /// none. Throws a [CommandException] that names the file when it is not
  /// valid, also when it lists a file that is not below [root] on every
  /// system, since what it lists may be deleted.
  factory ManagedState.read(String root) {
    final source = File(p.join(root, file));
    if (!source.existsSync()) return ManagedState();
    const fix =
        "Bring back its last good version, such as with git checkout -- "
        "$file, or delete it and run presentor upgrade, which keeps every "
        "file that differs.";
    final ManagedState state;
    try {
      state = ManagedState._of(
        jsonDecode(source.readAsStringSync()) as Map<String, Object?>,
      );
    } on Object catch (error) {
      if (error is! FormatException && error is! TypeError) rethrow;
      throw CommandException(
        "${source.path} cannot be read, so Presentor does not know which "
        "files you changed.\n$fix",
      );
    }
    for (final path in state.files.keys) {
      if (path._staysBelow) continue;
      throw CommandException(
        '${source.path} lists "$path", which is no file of this folder, so '
        "nothing was changed.\n$fix",
      );
    }
    return state;
  }

  factory ManagedState._of(Map<String, Object?> json) {
    final version = json["version"] as String?;
    return ManagedState(
      version: version,
      migrated: json.containsKey("migrated")
          ? json["migrated"] as String?
          : version,
      agents: {...(json["agents"] as List? ?? const []).cast<String>()},
      files: {
        for (final MapEntry(:key, :value)
            in (json["files"] as Map? ?? const {})
                .cast<String, Object?>()
                .entries)
          key: ManagedRecord.fromJson((value! as Map).cast<String, Object?>()),
      },
    );
  }

  /// The path of the state file below a folder's root.
  static const file = "$stateFolder/managed.json";

  /// Whether the folder at [root] has a state file.
  static bool existsIn(String root) => File(p.join(root, file)).existsSync();

  /// The command line version that last synced the folder, or `null`.
  String? version;

  /// The version whose upgrade notes were last printed, or `null` when none
  /// were. It is behind [version] while an upgrade is not done, such as after
  /// a sync of the skills alone.
  String? migrated;

  /// The agents the folder gets skills for, by their name in the agent table.
  final Set<String> agents;

  /// The managed files by their path below the root, with `/` separators.
  final Map<String, ManagedRecord> files;

  /// Writes the state to the folder at [root], and keeps the update check's
  /// cache out of version control.
  void write(String root) {
    Directory(p.join(root, stateFolder)).createSync(recursive: true);
    const ignored = GitLine("$stateFolder/.gitignore", "update-check.json");
    if (!ignored.metIn(root)) ignored.writeIn(root);
    final sorted = files.keys.toList()..sort();
    File(p.join(root, file)).replaceWithString(
      "${const JsonEncoder.withIndent("  ").convert({
        "version": ?version,
        "migrated": migrated,
        "agents": agents.toList()..sort(),
        "files": {for (final path in sorted) path: files[path]!.toJson()},
      })}\n",
    );
  }
}

/// One managed file with its decision.
class ManagedChange {
  /// The [decision] for the file at [path] whose template is [template].
  const ManagedChange(this.path, this.template, this.decision);

  /// The file's path below the folder's root.
  final String path;

  /// The bytes of the file's template, or `null` when it is no longer part
  /// of Presentor.
  final List<int>? template;

  /// What happens to it.
  final ManagedDecision decision;

  /// What happens to it, in short.
  ManagedOutcome get outcome => decision.outcome;
}

/// The decisions for every file of a group in the folder at [root]: each of
/// [templates] (their bytes by path below the root), and every recorded
/// file that [owns] claims for the group but that is no longer among them.
/// [stock] holds, by path, the hashes of content that counts as untouched
/// (see [decideManaged]).
///
/// Throws a [CommandException] when a link leads one of them out of the
/// folder.
List<ManagedChange> planManaged(
  String root,
  Map<String, List<int>> templates,
  ManagedState state, {
  required bool Function(String path) owns,
  Map<String, Set<String>> stock = const {},
}) {
  final paths = {...templates.keys, ...state.files.keys.where(owns)}.toList()
    ..sort();
  _refuseLinksOut(root, [...paths, ManagedState.file]);
  return [
    for (final path in paths)
      ManagedChange(
        path,
        templates[path],
        decideManaged(
          template: switch (templates[path]) {
            final bytes? => hashOf(bytes),
            null => null,
          },
          current: _hashOfFile(p.join(root, path)),
          record: state.files[path],
          proposalExists: File(
            p.join(root, "$path$proposalSuffix"),
          ).existsSync(),
          stock: stock[path] ?? const {},
        ),
      ),
  ];
}

/// Carries out [changes] in the folder at [root] and records them in
/// [state]. Writes proposals next to files that need a merge and deletes
/// proposals that are no longer needed. Does not write [state] to disk.
void applyManaged(
  String root,
  List<ManagedChange> changes,
  ManagedState state,
) {
  for (final change in changes) {
    final file = File(p.join(root, change.path));
    final proposal = File("${file.path}$proposalSuffix");
    switch (change.outcome) {
      case ManagedOutcome.created || ManagedOutcome.replaced:
        file.replaceWithBytes(change.template!);
      case ManagedOutcome.removed:
        if (file.existsSync()) file.deleteSync();
      case ManagedOutcome.needsMerge:
        proposal.replaceWithBytes(change.template!);
      case ManagedOutcome.current ||
          ManagedOutcome.customised ||
          ManagedOutcome.released:
        break;
    }
    if (change.outcome != ManagedOutcome.needsMerge && proposal.existsSync()) {
      proposal.deleteSync();
    }
    if (change.decision.record case final record?) {
      state.files[change.path] = record;
    } else {
      state.files.remove(change.path);
    }
  }
}

/// The lines that tell what [changes] did, leaving out files that were up
/// to date already.
List<String> describeManaged(List<ManagedChange> changes) => [
  for (final change in changes)
    if (change.outcome != ManagedOutcome.current)
      "  ${change.path}: ${change.outcome.label}"
          "${change.outcome == ManagedOutcome.needsMerge ? "; new template in ${change.path}$proposalSuffix" : ""}",
];

/// Throws a [CommandException] when a folder on the way to one of [paths],
/// below [root], is a link that does not end in [root].
void _refuseLinksOut(String root, Iterable<String> paths) {
  final home = Directory(root).resolveSymbolicLinksSync();
  for (final folder in {for (final path in paths) p.posix.dirname(path)}) {
    var place = root;
    for (final part in p.posix.split(folder)) {
      place = p.join(place, part);
      if (!FileSystemEntity.isLinkSync(place)) continue;
      if (_endOf(place) case final end? when p.isWithin(home, end)) continue;
      throw CommandException(
        "$place is a link that leads out of this talks folder, so nothing was "
        "changed.\n"
        "Put a folder in its place, then run the command again.",
      );
    }
  }
}

String? _endOf(String link) {
  try {
    return Link(link).resolveSymbolicLinksSync();
  } on FileSystemException {
    return null;
  }
}

extension on String {
  /// Whether this path, with `/` separators, is one below the folder it
  /// starts from on every system. Windows also takes `\` and `:` for
  /// separators, and leaves out dots and spaces at the end of a name.
  bool get _staysBelow =>
      split("/").every((name) => RegExp(r"[^\\:. ]$").hasMatch(name)) &&
      !contains(RegExp(r"[\\:]"));
}

/// The hash of the file at [path], or `null` when it is missing. Git can write
/// a text with the line endings of Windows, which is no change of a person, so
/// that hashes as the text Presentor wrote.
String? _hashOfFile(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  final bytes = file.readAsBytesSync();
  if (bytes.contains(0)) return hashOf(bytes);
  return hashOf([
    for (final (at, byte) in bytes.indexed)
      if (byte != _cr || at + 1 == bytes.length || bytes[at + 1] != _lf) byte,
  ]);
}

const _cr = 13;
const _lf = 10;
