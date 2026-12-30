import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor_3d/presentor_3d.dart";

import "support.dart";

const blue = Surface(Color(0xff2f6fb0));

/// A model of one square, two units wide and orange, that lies in the page.
Uint8List _square() {
  final numbers = ByteData.sublistView(
    Float32List.fromList([
      for (final (x, z) in [
        (-1.0, -1.0),
        (-1.0, 1.0),
        (1.0, 1.0),
        (1.0, -1.0),
      ]) ...[x, 0, z],
      for (var corner = 0; corner < 4; corner++) ...[0, 1, 0],
    ]),
  );
  final binary = BytesBuilder()
    ..add(numbers.buffer.asUint8List())
    ..add(Uint16List.fromList([0, 1, 2, 0, 2, 3]).buffer.asUint8List());
  final words = utf8.encode(
    jsonEncode({
      "asset": {"version": "2.0"},
      "scene": 0,
      "scenes": [
        {
          "nodes": [0],
        },
      ],
      "nodes": [
        {"name": "square", "mesh": 0},
      ],
      "materials": [
        {
          "pbrMetallicRoughness": {
            "baseColorFactor": [1, .2, 0, 1],
            "metallicFactor": 0,
          },
        },
      ],
      "meshes": [
        {
          "primitives": [
            {
              "attributes": {"POSITION": 0, "NORMAL": 1},
              "indices": 2,
              "material": 0,
            },
          ],
        },
      ],
      "accessors": [
        {
          "bufferView": 0,
          "componentType": 5126,
          "count": 4,
          "type": "VEC3",
          "min": [-1, 0, -1],
          "max": [1, 0, 1],
        },
        {
          "bufferView": 0,
          "byteOffset": 48,
          "componentType": 5126,
          "count": 4,
          "type": "VEC3",
        },
        {"bufferView": 1, "componentType": 5123, "count": 6, "type": "SCALAR"},
      ],
      "bufferViews": [
        {"buffer": 0, "byteLength": 96},
        {"buffer": 0, "byteOffset": 96, "byteLength": 12},
      ],
      "buffers": [
        {"byteLength": 108},
      ],
    }),
  );
  final padded = [...words, for (var i = words.length; i % 4 != 0; i++) 0x20];
  final body = binary.toBytes();
  Uint8List number(int value) =>
      (ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List();
  return (BytesBuilder()
        ..add(utf8.encode("glTF"))
        ..add(number(2))
        ..add(number(28 + padded.length + body.length))
        ..add(number(padded.length))
        ..add(utf8.encode("JSON"))
        ..add(padded)
        ..add(number(body.length))
        ..add([0x42, 0x49, 0x4e, 0])
        ..add(body))
      .toBytes();
}

/// Has [asset] be what [bytes] gives, or missing for null.
void _serve(WidgetTester tester, String asset, Uint8List? Function() bytes) {
  tester.binding.defaultBinaryMessenger.setMockMessageHandler(
    "flutter/assets",
    (message) async {
      final key = Uri.decodeFull(
        utf8.decode(message!.buffer.asUint8List(message.offsetInBytes)),
      );
      if (key == asset) return bytes()?.buffer.asByteData();
      final folder = Platform.environment["UNIT_TEST_ASSETS"]!;
      final file = File("$folder/$key");
      if (!file.existsSync()) return null;
      return file.readAsBytesSync().buffer.asByteData();
    },
  );
}

void main() {
  testWidgets("a model that does not load says so, and comes at a click", (
    tester,
  ) async {
    var isThere = false;
    _serve(tester, "models/square.glb", () => isThere ? _square() : null);
    final room = Space("room", light: const Light());
    final model = Solid(
      "model",
      const Spot(320, 120),
      (read) => const Shape.model("models/square.glb"),
      space: room,
    );
    final stage = Stage(tester, [room, model]);
    await stage.show();
    expect(
      tester.takeException(),
      isNotNull,
      reason: "The console says which file is missing",
    );
    await stage.keep("missing");
    expect(stage.space.error, isNotNull, reason: "It could not be loaded");
    expect(
      stage.at(14, 280).r,
      lessThan(.5),
      reason: "The slide says that something is missing",
    );

    isThere = true;
    await tester.tapAt(const Offset(320, 280));
    await stage.settle();
    expect(stage.space.error, isNull, reason: "The file is there now");
    final color = stage.at(320, 120);
    expect(color.r, greaterThan(.6), reason: "The model is orange");
    expect(color.b, lessThan(.3), reason: "The model is orange");
    expect(
      stage.at(14, 280),
      looksLike(Colors.white),
      reason: "The message is gone",
    );
  });

  testWidgets("a model fades with its presence and keeps its colour flat", (
    tester,
  ) async {
    _serve(tester, "models/square.glb", _square);
    final room = Space("room");
    final model = Solid(
      "model",
      const Spot(320, 180),
      (read) => const Shape.model("models/square.glb"),
      space: room,
    );
    final stage = Stage(tester, [room, model]);
    await stage.show();
    final whole = stage.at(320, 180);
    expect(
      whole.r,
      greaterThan(.95),
      reason: "Page light shows its own colour",
    );
    expect(whole.b, lessThan(.05), reason: "Page light shows its own colour");

    stage.signals.set(model.presence, .5);
    await stage.settle();
    expect(
      stage.at(320, 180).b,
      inInclusiveRange(.3, .75),
      reason: "Half there, it lets the slide through",
    );
  });

  testWidgets("two views of the same space do not disturb each other", (
    tester,
  ) async {
    final room = Space("room");
    final box = Solid(
      "box",
      const Spot(160, 180, z: 20),
      (read) => const Shape.box(100, 100, 30, surface: blue),
      space: room,
    );
    final views = [
      Stage(tester, [room, box]),
      Stage(tester, [room, box]),
    ];
    views[1].signals.set(box.place, const Spot(480, 180, z: 20));
    await Stage.showAll(tester, views);
    for (final (index, view) in views.indexed) {
      final (there, empty) = index == 0 ? (160.0, 480.0) : (480.0, 160.0);
      expect(
        view.at(there, 180),
        looksLike(blue.color, within: 4),
        reason: "View $index has the box where its own signals say",
      );
      expect(
        view.at(empty, 180),
        looksLike(Colors.white),
        reason: "View $index does not show that of the other",
      );
    }

    views[0].signals.set(box.place, const Spot(320, 180, z: 20));
    await views[0].settle();
    await views[1].settle();
    expect(
      views[1].at(480, 180),
      looksLike(blue.color, within: 4),
      reason: "A move in one view leaves the other as it was",
    );
  });

  testWidgets("a space that leaves lets go of what it held", (tester) async {
    final room = Space("room", light: const Light());
    final box = Solid(
      "box",
      const Spot(320, 180),
      (read) => const Shape.box(200, 120, 40, surface: blue),
      space: room,
      page: (context) => const ColoredBox(color: Colors.white),
    );
    final stage = Stage(tester, [room, box]);
    await stage.show();
    final space = stage.space;
    await tester.pumpWidget(const SizedBox());
    expect(space.attached, isFalse, reason: "The view is gone");
    expect(space.holdsNothing, isTrue, reason: "Its pictures went with it");
  });
}
