import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_launcher/src/studio/media_index.dart";
import "package:presentor_launcher/src/studio/media_store_io.dart";

void main() {
  Int16List tone(int hz) => Int16List.fromList([
    for (var i = 0; i < 3200; i++)
      (10000 * sin(i * 2 * pi * hz / 16000)).round(),
  ]);
  test("A filename can suggest several independent tags", () {
    expect(mediaWords("Sci-Fi_impactWood_heavy_003.wav"), {
      "sci-fi",
      "impact",
      "wood",
      "heavy",
    }, reason: "A variant number and extension are not tags");
    expect(
      mediaWords("important_laptop"),
      isEmpty,
      reason: "Partial word matches should not suggest a tap",
    );
  });
  test(
    "Quiet gaps produce padded suggestions without splitting single effects",
    () {
      final hit = tone(440);
      expect(
        MediaProfile.measure(hit).ranges,
        isEmpty,
        reason: "A single effect needs no regions",
      );
      final mix = Int16List.fromList([...hit, ...List.filled(3200, 0), ...hit]);
      expect(
        MediaProfile.measure(mix).ranges,
        [(start: 0, end: 245), (start: 390, end: 600)],
        reason:
            "Tails and attacks should have room without exceeding the recording",
      );
      expect(
        MediaProfile.measure(Int16List(4800)).features,
        isEmpty,
        reason: "Silence should never be a similarity candidate",
      );
    },
  );
  test("Acoustic ranking ignores the title and excludes the reference", () {
    final a = MediaProfile.measure(tone(220));
    final b = MediaProfile.measure(tone(220));
    final c = MediaProfile.measure(tone(3000));
    expect(a.nearest({"a": a, "a2": c, "other": b}), [
      "other",
      "a2",
    ], reason: "Identical samples should match even with unrelated names");
  });
  test(
    "Explicitly empty tags and ranges survive reopening and cache removal",
    () async {
      final folder = Directory.systemTemp.createTempSync("media-index");
      addTearDown(() => folder.deleteSync(recursive: true));
      const hash = "source";
      const labels = MediaLabels(
        tags: {},
        collections: {"Orbit"},
        saved: {"Pass": (start: 50, end: 120)},
      );
      await changeLabels(folder.path, hash, (_) => labels);
      final cache = File("${folder.path}/build/media/v1/$hash.json");
      await cache.parent.create(recursive: true);
      await cache.writeAsString("{\"features\":[],\"ranges\":[]}");
      expect(
        (await indexAudio(folder.path, hash, "missing")).features,
        isEmpty,
        reason: "A valid cache should avoid decoding the file again",
      );
      await cache.delete();
      expect(
        (await readLabels(folder.path, hash)).toJson(),
        labels.toJson(),
        reason: "A cache rebuild must retain user edits",
      );
    },
  );
  test("Two editors at once keep each other's labels", () async {
    final folder = Directory.systemTemp.createTempSync("media-index");
    addTearDown(() => folder.deleteSync(recursive: true));
    await Future.wait([
      changeLabels(
        folder.path,
        "source",
        (kept) => kept.copyWith(tags: {...?kept.tags, "wind"}),
      ),
      changeLabels(
        folder.path,
        "source",
        (kept) => kept.copyWith(collections: {...kept.collections, "Orbit"}),
      ),
    ]);
    expect(
      (await readLabels(folder.path, "source")).toJson(),
      const MediaLabels(tags: {"wind"}, collections: {"Orbit"}).toJson(),
      reason: "A collection saved here must not undo a tag saved there",
    );
  });
}
