import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/src/film_encoder.dart";
import "package:presentor_test/src/shared_work.dart";
import "package:presentor_timing/host.dart";

final _dart =
    "${Platform.environment["FLUTTER_ROOT"]}/bin/cache/dart-sdk/bin/dart"
    "${Platform.isWindows ? ".exe" : ""}";

/// Where a script finds the packages of this one.
String get _packages {
  for (var folder = Directory.current; ; folder = folder.parent) {
    final file = File("${folder.path}/.dart_tool/package_config.json");
    if (file.existsSync()) return file.path;
    if (folder.path == folder.parent.path) {
      throw StateError("The packages are not there yet: flutter pub get");
    }
  }
}

extension on Process {
  /// Waits until it says that it is ready. Throws what it says instead when it
  /// ends before that.
  Future<void> untilReady() async {
    final wrong = this.stderr.transform(utf8.decoder).join();
    final lines = this.stdout.transform(utf8.decoder);
    await for (final text in lines) {
      if (text.contains("ready")) return;
    }
    throw StateError("It never got ready: ${await wrong}");
  }
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("shared_work"));
  tearDown(() => folder.deleteSync(recursive: true));

  SharedWork join(int worker) {
    final work = SharedWork(folder, worker);
    addTearDown(work.close);
    return work;
  }

  test("an item is done by one worker and read by the one that leads", () {
    final (lead, other) = (join(0), join(1));

    expect(other.claim("a"), isTrue, reason: "nobody claimed the item yet");
    expect(lead.claim("a"), isFalse, reason: "the other worker has the item");
    expect(lead.allClaimed(["a"]), isTrue, reason: "the only item is claimed");
    expect(
      lead.allClaimed(["a", "b"]),
      isFalse,
      reason: "one item is still free",
    );

    other.finish("a", "made");
    expect(lead.result("a"), "made", reason: "the lead should read the result");
  });

  test("a worker that fails stops the others and says why", () {
    final (lead, other) = (join(0), join(1));
    other
      ..claim("a")
      ..fail(StateError("no picture"));

    expect(
      () => lead.claim("b"),
      throwsStateError,
      reason: "a run that failed should not go on",
    );
    expect(
      () => lead.result("a"),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          "message",
          contains("no picture"),
        ),
      ),
      reason: "the lead should say what went wrong in the other worker",
    );
  });

  test("only a complete claim can prevent another worker taking an item", () {
    final lead = join(0);
    File("${folder.path}/a.claim.1.part").createSync();
    expect(
      lead.claim("a"),
      isTrue,
      reason: "A private write should leave the item free",
    );
    File("${folder.path}/b.claim").createSync();
    expect(
      () => lead.result("b"),
      throwsStateError,
      reason: "A corrupt claim should never leave the lead waiting",
    );
  });

  test("a worker that is killed never keeps the lead waiting", () async {
    final script = File("${folder.path}/worker.dart")
      ..writeAsStringSync(r"""
import "dart:io";
void main(List<String> arguments) {
  final folder = arguments.single;
  final alive = File("$folder/1.worker").openSync(mode: FileMode.write);
  alive.lockSync();
  File("$folder/a.claim").writeAsStringSync("1");
  print("ready");
  sleep(const Duration(minutes: 1));
  alive.closeSync();
}
""");
    final worker = await Process.start(_dart, [script.path, folder.path]);
    await worker.untilReady();
    final lead = join(0);

    expect(lead.result("a"), isNull, reason: "the worker is still at it");

    worker.kill(ProcessSignal.sigkill);
    await worker.exitCode;
    expect(
      () => lead.result("a"),
      throwsStateError,
      reason: "nobody will finish the item of a worker that is gone",
    );
  });

  test("only a lock of another worker shows that it lives", () {
    FileSystemException failed(int code) =>
        FileSystemException("lock failed", "1.worker", OSError("", code));
    final held = switch (Platform.operatingSystem) {
      "windows" => 33,
      "macos" => 35,
      _ => 11,
    };
    expect(failed(held).isHeld, isTrue, reason: "another process has it");
    expect(
      failed(5).isHeld,
      isFalse,
      reason: "a disk that fails should end the run, not be waited for",
    );
    expect(
      const FileSystemException("lock failed").isHeld,
      isFalse,
      reason: "nothing says that somebody has it",
    );
  });

  test("a note that a dead worker never finished is not read", () {
    final lead = join(0)..note(7);
    File("${folder.path}/.1.12-3.part.progress").createSync();
    expect(lead.progress, 7, reason: "Only notes in their place count");
  });

  test("how far a run is can be read while a worker writes it", () async {
    final script = File("${folder.path}/writer.dart")
      ..writeAsStringSync(r"""
import "dart:io";
import "package:presentor_test/src/shared_work.dart";
void main(List<String> arguments) {
  final work = SharedWork(Directory(arguments.single), 1);
  print("ready");
  final since = Stopwatch()..start();
  for (var count = 1000; since.elapsed < const Duration(seconds: 6); count++) {
    work..note(count)..finish("a", "$count");
  }
  work.note(9999999);
}
""");
    Directory("${folder.path}/run").createSync();
    final lead = SharedWork(Directory("${folder.path}/run"), 0);
    addTearDown(lead.close);
    lead.note(0);
    final writer = await Process.start(_dart, [
      "--packages=$_packages",
      script.path,
      lead.folder.path,
    ]);
    var isGone = false;
    final ended = writer.exitCode.whenComplete(() => isGone = true);
    await writer.untilReady();

    var last = 0;
    var reads = 0;
    while (last < 9999999) {
      final wasGone = isGone;
      final progress = lead.progress;
      expect(
        progress,
        greaterThanOrEqualTo(last),
        reason: "read $reads should see all of what the worker noted, once",
      );
      last = progress;
      expect(
        wasGone && last < 9999999,
        isFalse,
        reason: "the writer stopped with ${isGone ? await ended : "nothing"}",
      );
      if (lead.result("a") case final done?) {
        expect(
          int.tryParse(done),
          isNotNull,
          reason: "a result should never be read while it is half written",
        );
      }
      reads++;
      if (reads % 100 == 0) await Future<void>.delayed(Duration.zero);
    }
    expect(await ended, 0, reason: "the writer should end well");
  });

  test("the stretches of a film hold each of its frames once", () {
    for (final (skip, stop, fps) in [
      (0, 1, 60),
      (0, 120, 60),
      (37, 1392, 60),
      (100, 40001, 30),
    ]) {
      final stretches = FilmStretches(skip: skip, stop: stop, fps: fps);
      final ends = [
        for (var frame = skip; frame < stop; frame++)
          if (stretches.endsAt(frame)) stretches.of(frame),
      ];
      expect(
        ends,
        List.generate(stretches.count, (stretch) => stretch),
        reason: "every stretch of $skip..$stop should end once, in order",
      );
    }
  });
}
