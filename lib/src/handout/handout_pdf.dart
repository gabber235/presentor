import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter/foundation.dart";

/// One page of a handout: an opaque image, kept compressed so a deck with
/// many stages fits in memory.
@immutable
class HandoutPage {
  const HandoutPage._(this.width, this.height, this._deflatedRgb);

  /// Takes the image in [rgba], four bytes per pixel row by row, as returned
  /// by `Image.toByteData()`. Transparency is dropped, so the image should
  /// be opaque, which slides are.
  ///
  /// Compressing a full HD image takes a moment, so call this from a
  /// background isolate, for example with `Isolate.run`.
  factory HandoutPage.fromRgba(int width, int height, Uint8List rgba) {
    if (width <= 0 || height <= 0) {
      throw ArgumentError("A page needs a size, not ${width}x$height");
    }
    if (rgba.length != width * height * 4) {
      throw ArgumentError(
        "Expected ${width * height * 4} bytes for ${width}x$height, "
        "got ${rgba.length}",
      );
    }
    final rgb = Uint8List(width * height * 3);
    for (var pixel = 0; pixel < width * height; pixel++) {
      rgb[pixel * 3] = rgba[pixel * 4];
      rgb[pixel * 3 + 1] = rgba[pixel * 4 + 1];
      rgb[pixel * 3 + 2] = rgba[pixel * 4 + 2];
    }
    return HandoutPage._(width, height, zlib.encode(rgb));
  }

  /// The width of the page in pixels.
  final int width;

  /// The height of the page in pixels.
  final int height;
  final List<int> _deflatedRgb;
}

/// Writes handout pages into a PDF.
extension HandoutPdf on List<HandoutPage> {
  /// A PDF with one page per image, in order, titled [title].
  ///
  /// Each page is as large as its image at 72 pixels per inch times
  /// [pointsPerPixel], so a 1920 by 1080 slide makes a 13.3 by 7.5 inch
  /// page at the default, the size of a widescreen presentation.
  Uint8List toPdf({required String title, double pointsPerPixel = 0.5}) {
    final pdf = _PdfWriter();
    const catalog = 1;
    const pageTree = 2;
    const info = 3;
    int pageObject(int page) => 4 + page * 3;

    final kids = [for (var page = 0; page < length; page++) pageObject(page)];
    pdf
      ..object(catalog, "<< /Type /Catalog /Pages $pageTree 0 R >>")
      ..object(
        pageTree,
        "<< /Type /Pages /Count $length "
        "/Kids [${kids.map((kid) => "$kid 0 R").join(" ")}] >>",
      )
      ..object(
        info,
        "<< /Title ${_textString(title)} /Producer (Presentor) >>",
      );

    for (final (index, page) in indexed) {
      final object = pageObject(index);
      final width = _number(page.width * pointsPerPixel);
      final height = _number(page.height * pointsPerPixel);
      pdf
        ..object(
          object,
          "<< /Type /Page /Parent $pageTree 0 R "
          "/MediaBox [0 0 $width $height] "
          "/Resources << /XObject << /Slide ${object + 2} 0 R >> >> "
          "/Contents ${object + 1} 0 R >>",
        )
        ..stream(
          object + 1,
          "",
          ascii.encode("q $width 0 0 $height 0 0 cm /Slide Do Q"),
        )
        ..stream(
          object + 2,
          "/Type /XObject /Subtype /Image /Width ${page.width} "
          "/Height ${page.height} /ColorSpace /DeviceRGB "
          "/BitsPerComponent 8 /Filter /FlateDecode",
          page._deflatedRgb,
        );
    }
    return pdf.finish(root: catalog, info: info);
  }
}

/// [value] without a trailing `.0`, as PDF numbers are written.
String _number(double value) =>
    value == value.roundToDouble() ? "${value.round()}" : "$value";

/// [text] as a PDF text string, in UTF-16 so any title survives.
String _textString(String text) {
  final hex = StringBuffer("<FEFF");
  for (final unit in text.codeUnits) {
    hex.write(unit.toRadixString(16).padLeft(4, "0"));
  }
  return "$hex>";
}

/// Writes numbered PDF objects and the cross reference table that tells
/// readers where each one starts.
class _PdfWriter {
  _PdfWriter() {
    // The second line holds bytes above 127, so tools treat the file as
    // binary.
    _bytes
      ..add(ascii.encode("%PDF-1.4\n%"))
      ..add(const [0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
  }

  final _bytes = BytesBuilder(copy: false);
  final _offsets = <int, int>{};

  void object(int number, String body) {
    _offsets[number] = _bytes.length;
    _bytes.add(latin1.encode("$number 0 obj\n$body\nendobj\n"));
  }

  void stream(int number, String dictionary, List<int> data) {
    _offsets[number] = _bytes.length;
    _bytes
      ..add(
        latin1.encode(
          "$number 0 obj\n<< $dictionary /Length ${data.length} >>\nstream\n",
        ),
      )
      ..add(data)
      ..add(latin1.encode("\nendstream\nendobj\n"));
  }

  Uint8List finish({required int root, required int info}) {
    final size = _offsets.length + 1;
    assert(
      _offsets.keys.toSet().containsAll([for (var i = 1; i < size; i++) i]),
      "PDF objects must be numbered 1 to ${size - 1} without gaps",
    );
    final crossReference = _bytes.length;
    final table = StringBuffer("xref\n0 $size\n0000000000 65535 f \n");
    for (var number = 1; number < size; number++) {
      table.write(
        "${_offsets[number]!.toString().padLeft(10, "0")} 00000 n \n",
      );
    }
    table.write(
      "trailer\n<< /Size $size /Root $root 0 R /Info $info 0 R >>\n"
      "startxref\n$crossReference\n%%EOF\n",
    );
    _bytes.add(latin1.encode(table.toString()));
    return _bytes.takeBytes();
  }
}
