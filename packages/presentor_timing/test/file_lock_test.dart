@Timeout(Duration(minutes: 5))
library;

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

/// How long a program may take on a slow machine before it counts as stuck.
final _patience = 2.minutes;

void main() {
  late Directory folder;
  setUp(() {
    folder = Directory.systemTemp.createTempSync("file_lock");
    File(p.join(folder.path, "count")).writeAsStringSync("0");
  });
  tearDown(() => folder.deleteSync(recursive: true));

  final program = p.join(
    Directory.systemTemp.path,
    "counting_program_$pid.dill",
  );
  setUpAll(() async {
    final made = await Process.run(Platform.resolvedExecutable, [
      ...["compile", "kernel", "-o", program],
      p.join("test", "counting_program.dart"),
    ]);
    expect(made.exitCode, 0, reason: "It should compile: ${made.stderr}");
  });
  tearDownAll(() => File(program).deleteSync());

  File lock() => File(p.join(folder.path, "lock"));

  int count() =>
      int.parse(File(p.join(folder.path, "count")).readAsStringSync());

  /// A program that counts [times] times, and does what [also] says in
  /// `counting_program.dart`.
  Future<Process> counting(int times, {String? also}) async {
    final process = await Process.start(Platform.resolvedExecutable, [
      ...[program, folder.path, "$times", ?also],
    ]);
    addTearDown(() async {
      process.kill(ProcessSignal.sigkill);
      await process.exitCode;
    });
    return process;
  }

  Future<String> firstLineOf(Process process) => process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .first;

  /// One that counted [times] times and is in there now.
  Future<Process> holding({int times = 0}) async {
    final process = await counting(times, also: "stays");
    expect(
      await firstLineOf(process),
      "holding",
      reason: "Setup: it should be in there alone",
    );
    return process;
  }

  for (final programs in [2, 3]) {
    test("$programs programs at once are in there one by one", () async {
      final others = [for (var i = 0; i < programs; i++) await counting(200)];
      final said = await Future.wait([
        for (final process in others)
          process.stdout.transform(utf8.decoder).join(),
      ]);
      for (final process in others) {
        expect(
          await process.exitCode,
          0,
          reason: "Every program should come to its turn",
        );
      }
      expect(
        said.join(),
        isEmpty,
        reason: "No two programs should be in there together",
      );
      expect(
        count(),
        programs * 200,
        reason: "What one program wrote should never be lost to another",
      );
    });
  }

  for (final waiting in [1, 2]) {
    test("$waiting that wait go on when the one in there is killed", () async {
      final holder = await holding(times: 20);
      final others = [
        for (var i = 0; i < waiting; i++) await counting(50, also: "asks"),
      ];
      for (final process in others) {
        expect(
          await firstLineOf(process),
          "refused",
          reason: "It should have asked while the other was in there",
        );
      }
      await Future<void>.delayed(500.ms);
      expect(count(), 20, reason: "Nobody else should get in meanwhile");
      holder.kill(ProcessSignal.sigkill);
      for (final process in others) {
        expect(
          await process.exitCode.timeout(_patience),
          0,
          reason: "It should not wait for what is gone",
        );
      }
      expect(
        count(),
        20 + waiting * 50,
        reason: "All of them should have done their work",
      );
    });
  }

  test("work that throws lets the next program in", () async {
    expect(
      () => lock().alone<void>(() => throw StateError("no space")),
      throwsStateError,
      reason: "The caller should hear what went wrong",
    );
    final next = await counting(1);
    expect(
      await next.exitCode.timeout(_patience),
      0,
      reason: "The next one should have its turn",
    );
  });

  test("the system says that another program has it", () async {
    final holder = await holding();
    final mine = lock().openSync(mode: FileMode.append);
    addTearDown(mine.closeSync);
    expect(
      mine.lockSync,
      throwsA(
        isA<FileSystemException>().having(
          (error) => error.isHeld,
          "isHeld",
          isTrue,
        ),
      ),
      reason: "The code of this system should be known",
    );
    holder.kill(ProcessSignal.sigkill);
    await holder.exitCode;
    await expectLater(
      mine.lock(FileLock.blockingExclusive).timeout(_patience),
      completes,
      reason: "The lock should come free once its program is gone",
    );
  });
}
