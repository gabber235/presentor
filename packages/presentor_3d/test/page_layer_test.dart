import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/src/render/page_picture.dart";

const _size = Size(8, 8);

/// The first dot of what [root] shows on the screen now.
Future<Color> _shown(ContainerLayer root) async {
  final scene = root.buildScene(ui.SceneBuilder());
  final image = await scene.toImage(8, 8);
  final dots = (await image.toByteData())!;
  scene.dispose();
  image.dispose();
  return Color.fromARGB(
    dots.getUint8(3),
    dots.getUint8(0),
    dots.getUint8(1),
    dots.getUint8(2),
  );
}

void main() {
  testWidgets("a page drawn for a surface stays out of sight on the slide", (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xff00ff00), BlendMode.src);
      final page = PageLayer()
        ..isOnSlide = false
        ..append(
          PictureLayer(Offset.zero & _size)..picture = recorder.endRecording(),
        );
      final slide = OffsetLayer()
        ..append(page)
        ..attach(Object());
      expect(
        (await _shown(slide)).a,
        0,
        reason: "Only the surface shows the page",
      );

      final image = await page.draw(_size, 1);
      final dots = (await image.toByteData())!;
      expect(dots.getUint8(1), 255, reason: "Its picture has the drawing");
      expect(
        (await _shown(slide)).a,
        0,
        reason: "The frame after its picture was made does not show it either",
      );
      slide.detach();
    });
  });
}
