import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";

/// A model of one square, two units wide and orange, that lies in the page.
Uint8List squareModel() {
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

/// Gives a test files of its own.
extension ServedAssets on WidgetTester {
  /// Has [asset] be what [bytes] gives once it is there, or missing for null.
  /// Every other asset is the one of the test tool, or of the app when the test
  /// runs as one.
  void serve(String asset, FutureOr<Uint8List?> Function() bytes) {
    binding.defaultBinaryMessenger.setMockMessageHandler("flutter/assets", (
      message,
    ) async {
      final key = Uri.decodeFull(
        utf8.decode(message!.buffer.asUint8List(message.offsetInBytes)),
      );
      if (key == asset) return (await bytes())?.buffer.asByteData();
      final folder = Platform.environment["UNIT_TEST_ASSETS"];
      if (folder == null) {
        return binding.defaultBinaryMessenger.delegate.send(
          "flutter/assets",
          message,
        );
      }
      final file = File("$folder/$key");
      if (!file.existsSync()) return null;
      return file.readAsBytesSync().buffer.asByteData();
    });
  }
}
