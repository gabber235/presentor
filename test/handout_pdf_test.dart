import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

/// A [width] by [height] image filled with one opaque color.
HandoutPage _page(int width, int height, List<int> rgb) => HandoutPage.fromRgba(
  width,
  height,
  Uint8List.fromList([
    for (var pixel = 0; pixel < width * height; pixel++) ...[...rgb, 255],
  ]),
);

extension on Uint8List {
  String get text => latin1.decode(this);

  /// The object that the cross reference table says starts at [number].
  String objectAt(int number) {
    final table = text.substring(text.lastIndexOf("\nxref\n") + 1);
    final line = table.split("\n")[number + 2];
    final offset = int.parse(line.substring(0, 10));
    return text.substring(offset, text.indexOf("endobj", offset));
  }

  /// The decompressed data of the stream in object [number].
  List<int> streamOf(int number) {
    final object = objectAt(number);
    final length = int.parse(
      RegExp(r"/Length (\d+)").firstMatch(object)!.group(1)!,
    );
    final start = text.indexOf("stream\n", text.indexOf("$number 0 obj")) + 7;
    return sublist(start, start + length);
  }
}

void main() {
  test("a handout has one page per image, in order", () {
    final pdf = [
      _page(4, 2, [255, 0, 0]),
      _page(4, 2, [0, 0, 255]),
    ].toPdf(title: "Networks & IP");

    expect(
      pdf.text,
      startsWith("%PDF-1.4"),
      reason: "Readers recognise a PDF by its header",
    );
    expect(
      pdf.text,
      contains("/Count 2"),
      reason: "The page tree should count both pages",
    );
    expect(
      zlib.decode(pdf.streamOf(6)),
      equals([
        for (var i = 0; i < 8; i++) ...[255, 0, 0],
      ]),
      reason: "The first page should hold the red image, without alpha",
    );
    expect(
      zlib.decode(pdf.streamOf(9)),
      equals([
        for (var i = 0; i < 8; i++) ...[0, 0, 255],
      ]),
      reason: "The second page should hold the blue image",
    );
  });

  test("every object starts where the cross reference table says", () {
    final pdf = [
      _page(2, 2, [0, 0, 0]),
    ].toPdf(title: "x");

    for (var number = 1; number <= 6; number++) {
      expect(
        pdf.objectAt(number),
        startsWith("$number 0 obj"),
        reason: "Readers jump to object $number through the table",
      );
    }
  });

  test("pages are the size of their image at half a point per pixel", () {
    final pdf = [
      _page(1920, 1080, [0, 0, 0]),
    ].toPdf(title: "x");

    expect(
      pdf.objectAt(4),
      contains("/MediaBox [0 0 960 540]"),
      reason: "A full HD slide should make a widescreen 13.3 by 7.5 inch page",
    );
  });

  test("the title survives characters outside ASCII", () {
    final pdf = [
      _page(1, 1, [0, 0, 0]),
    ].toPdf(title: "Café été");

    expect(
      pdf.objectAt(3),
      contains("/Title <FEFF00430061006600e9002000e9007400e9>"),
      reason: "The title should be written as UTF-16 so accents survive",
    );
  });

  test("an image of the wrong size is rejected", () {
    expect(
      () => HandoutPage.fromRgba(2, 2, Uint8List(4)),
      throwsArgumentError,
      reason: "Four bytes cannot hold a 2 by 2 image",
    );
  });
}
