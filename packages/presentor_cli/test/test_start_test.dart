import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

extension on Directory {
  /// Deletes it. On Windows a stopped program may hold on to its files for a
  /// moment after it has ended, so this tries again for a while.
  Future<void> deleteOnceLeft() async {
    final waited = Stopwatch()..start();
    while (true) {
      try {
        return deleteSync(recursive: true);
      } on FileSystemException {
        if (waited.elapsed > 20.seconds) rethrow;
      }
      await Future<void>.delayed(100.ms);
    }
  }
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync(r"start $one"));
  tearDown(() => folder.deleteOnceLeft());

  final program = p.join(
    Directory.systemTemp.path,
    "starting_command_$pid.dill",
  );
  setUpAll(() async {
    final made = await Process.run(Platform.resolvedExecutable, [
      ...["compile", "kernel", "-o", program],
      p.join("test", "starting_command.dart"),
    ]);
    expect(made.exitCode, 0, reason: "It should compile: ${made.stderr}");
  });
  tearDownAll(() => File(program).deleteSync());

  /// Another command that starts [times] times and fills for [fills].
  Future<Process> other({required Duration fills, int times = 1}) =>
      Process.start(Platform.resolvedExecutable, [
        ...[program, folder.path, "$times", "${fills.inMilliseconds}"],
      ]);

  /// Another command that has the start, for [fills] unless it is stopped.
  Future<Process> holder(Duration fills) async {
    final process = await other(fills: fills);
    addTearDown(() async {
      process.kill();
      await process.exitCode;
    });
    final said = await process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;
    expect(said, "filling", reason: "Setup: it should have the start");
    return process;
  }

  test("commands that start at once fill the folder one by one", () async {
    final others = [
      for (var i = 0; i < 4; i++) await other(times: 40, fills: 3.ms),
    ];
    final said = await Future.wait([
      for (final process in others)
        process.stdout.transform(utf8.decoder).join(),
    ]);
    final lines = said.expand(const LineSplitter().convert);
    expect(
      lines.where((line) => line == "filling"),
      hasLength(160),
      reason: "Every start should come to its turn",
    );
    expect(
      lines,
      isNot(contains("collided")),
      reason: "Only one may fill the folder at a time",
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test("says once that it waits, and goes on after the other", () async {
    await holder(2500.ms);
    final said = <String>[];
    final gives = await TestStart(
      folder.path,
      say: said.add,
    ).run(() async => "done");
    expect(gives, "done", reason: "It gives what the tests give");
    expect(said, [
      "Waiting for another presentor command that is starting.",
    ], reason: "The presenter should know why nothing happens");
    expect(
      File(p.join(folder.path, "filling")).existsSync(),
      isFalse,
      reason: "The other should be done with the folder",
    );
  });

  test("says nothing when nobody has the start", () async {
    final said = <String>[];
    await TestStart(folder.path, say: said.add).run(() async {});
    expect(said, isEmpty, reason: "There is nothing to wait for");
  });

  test("goes on at once when the one that has the start is killed", () async {
    final process = await holder(1.minutes);
    final waited = Stopwatch()..start();
    final run = TestStart(folder.path, say: (_) {}).run(() async => "done");
    await Future<void>.delayed(200.ms);
    process.kill(ProcessSignal.sigkill);
    expect(await run, "done", reason: "Nobody has the start any more");
    expect(
      waited.elapsed,
      lessThan(20.seconds),
      reason: "It should not wait for what is gone",
    );
  });

  test("never goes on beside another when it has to be alone", () async {
    await holder(2500.ms);
    final start = TestStart(folder.path, patience: 500.ms, say: (_) {});
    expect(await start.alone(() async => "done"), "done", reason: "It goes on");
    expect(
      File(p.join(folder.path, "filling")).existsSync(),
      isFalse,
      reason: "The other should be done by then, however long that takes",
    );
  });

  test("does not wait for ever", () async {
    await holder(1.minutes);
    final said = <String>[];
    final start = TestStart(folder.path, patience: 1500.ms, say: said.add);
    expect(
      await start.run(() async => "done"),
      "done",
      reason: "A command that hangs should not stop every other",
    );
    expect(said, [
      "Waiting for another presentor command that is starting.",
      "The other presentor command is still starting. Going on.",
    ], reason: "The presenter should know both");
  });

  test("lets the next one start while its own tests run", () async {
    final start = TestStart(folder.path);
    final path = RegExp(r'File\((".*")\)').firstMatch(start.sign)!.group(1)!;
    final sign = File((jsonDecode(path.replaceAll(r"\$", r"$"))) as String);
    await start.run(() async {
      sign.createSync();
      await Future<void>.delayed(200.ms);
      final next = await other(fills: 1.ms);
      expect(
        await next.exitCode.timeout(20.seconds),
        0,
        reason: "From the first test on they run side by side",
      );
    });
    expect(sign.existsSync(), isFalse, reason: "It leaves no sign behind");
  });

  test("passes on what goes wrong and lets go", () async {
    final start = TestStart(folder.path);
    await expectLater(
      start.run<void>(() async => throw StateError("no Flutter")),
      throwsStateError,
      reason: "Whoever started it should hear of it",
    );
    final next = await other(fills: 1.ms);
    expect(
      await next.exitCode.timeout(20.seconds),
      0,
      reason: "The next one should have its turn",
    );
  });

  test("does not take the sign of an earlier run for its own", () async {
    final left = File(
      p.join(folder.path, "build", "presentor_start", "started_$pid"),
    )..createSync(recursive: true);
    var wasThere = true;
    await TestStart(folder.path).run(() async => wasThere = left.existsSync());
    expect(wasThere, isFalse, reason: "It would let go too early");
  });
}
