import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/src/film_encoder.dart";
import "package:presentor_test/src/shared_work.dart";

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
      ..writeAsStringSync("""
import "dart:io";
void main() {
  final alive = File("${folder.path}/1.worker").openSync(mode: FileMode.write);
  alive.lockSync();
  File("${folder.path}/a.claim").writeAsStringSync("1");
  print("ready");
  sleep(const Duration(minutes: 1));
  alive.closeSync();
}
""");
    final dart =
        "${Platform.environment["FLUTTER_ROOT"]}/bin/cache/dart-sdk/bin/dart";
    final worker = await Process.start(dart, [script.path]);
    await worker.stdout
        .transform(utf8.decoder)
        .firstWhere((text) => text.contains("ready"));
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
