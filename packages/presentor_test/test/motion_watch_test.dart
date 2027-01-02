import "dart:math";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_test/presentor_test.dart";

const _columns = 80;
const _rows = 45;
const _second = 60;

/// The light of a picture at a cell, from 0 to 255.
typedef _Picture = double Function(int column, int row);

LightGrid _grid(_Picture picture) => LightGrid(
  Float32List.fromList([
    for (var row = 0; row < _rows; row++)
      for (var column = 0; column < _columns; column++)
        picture(column, row).clamp(0, 255),
  ]),
  columns: _columns,
  rows: _rows,
);

/// A landscape of soft hills of light, seen by a camera turned by [turned]
/// cells.
_Picture _land(double turned) =>
    (column, row) =>
        110 +
        45 * sin((column + turned) / 7) +
        35 * cos(row / 5 + (column + turned) / 11);

/// The landscape while the camera turns by [speed] cells a frame.
_Picture Function(int frame) _turning(double speed) =>
    (frame) => _land(frame * speed);

_Picture _still(int frame) => _land(0);

extension on _Picture {
  _Picture times(double factor) =>
      (column, row) => this(column, row) * factor;

  _Picture within(bool Function(int column, int row) part, _Picture other) =>
      (column, row) =>
          part(column, row) ? other(column, row) : this(column, row);
}

/// A part of the picture of 16 by 12 cells at the top left.
bool _corner(int column, int row) =>
    column >= 4 && column < 20 && row >= 3 && row < 15;

List<MotionFinding> _judge(
  _Picture Function(int frame) film, {
  int frames = 3 * _second,
  bool keepsMoving = false,
}) {
  final watch = MotionWatch(fps: _second, keepsMoving: keepsMoving);
  for (var frame = 0; frame < frames; frame++) {
    watch.add(_grid(film(frame)));
  }
  return watch.finish();
}

Matcher _finds(MotionRule rule, {String says = ""}) => contains(
  isA<MotionFinding>()
      .having((it) => it.rule, "rule", rule)
      .having((it) => it.message, "message", contains(says)),
);

void main() {
  group("flicker", () {
    test("finds light that changes with every frame", () {
      final findings = _judge(
        (frame) => frame.isEven || frame < 60 || frame >= 120
            ? _still(frame)
            : _still(frame).times(0.97),
      );

      expect(
        findings,
        _finds(MotionRule.flicker, says: "with every frame"),
        reason: "Every other frame is a little darker for a second",
      );
      final flicker = findings.firstWhere((it) => it.rule == .flicker);
      expect(
        [flicker.first, flicker.last],
        [closeTo(60, 6), closeTo(120, 6)],
        reason: "The finding should name the frames that flicker",
      );
      expect(
        flicker.level,
        LintLevel.problem,
        reason: "The whole picture flickers, which everyone sees",
      );
    });

    test("says which part flickers while the camera turns", () {
      final findings = _judge((frame) {
        final land = _turning(0.4)(frame);
        return frame.isEven ? land : land.within(_corner, land.times(0.85));
      });

      expect(
        findings,
        _finds(MotionRule.flicker, says: "at the top left"),
        reason: "Only the corner flickers, in a picture that moves",
      );
    });

    test("finds light that swings several times a second", () {
      final findings = _judge(
        (frame) => _still(frame).times(1 - 0.1 * (1 - cos(frame * 2 * pi / 8))),
      );

      expect(
        findings,
        _finds(MotionRule.flicker, says: "turns between up and down"),
        reason: "The light swings more than seven times a second",
      );
    });

    test("finds noise over a picture that stays in place", () {
      final random = Random(3);
      final findings = _judge((frame) {
        final noise = [
          for (var cell = 0; cell < _columns * _rows; cell++)
            random.nextDouble() * 3,
        ];
        return (column, row) =>
            _land(0)(column * 4, row * 4) + noise[row * _columns + column];
      });

      expect(
        findings,
        _finds(MotionRule.flicker, says: "noisy"),
        reason: "Every frame has other noise over the same picture",
      );
    });
  });

  group("jump", () {
    test("finds one frame that is unlike the frames around it", () {
      for (final film in [_still, _turning(0.3)]) {
        final findings = _judge(
          (frame) => frame == 90 ? film(frame).times(0.4) : film(frame),
        );

        expect(
          findings,
          _finds(MotionRule.jump, says: "whole picture changes for one frame"),
          reason: "One dark frame shows, with the camera still or turning",
        );
        expect(
          findings.firstWhere((it) => it.rule == .jump).first,
          90,
          reason: "The finding should name the dark frame",
        );
      }
    });

    test("finds a part that is gone for two frames", () {
      final findings = _judge(
        (frame) => frame == 90 || frame == 91
            ? _still(frame).within(_corner, (_, _) => 0)
            : _still(frame),
      );

      expect(
        findings,
        _finds(MotionRule.jump, says: "for 2 frames and is then as it was"),
        reason: "The corner is black for two frames",
      );
    });

    test("finds frames that are left out of a move", () {
      final findings = _judge(
        (frame) => _turning(0.3)(frame < 90 ? frame : frame + 5),
      );

      expect(
        findings,
        _finds(MotionRule.jump, says: "skips ahead"),
        reason: "Five frames of an even turn are missing",
      );
    });
  });

  group("frozen", () {
    test("finds frames that stand still in the middle of a move", () {
      for (final (frames, says) in [(1, "one frame"), (4, "4 frames")]) {
        final findings = _judge(
          (frame) =>
              _turning(0.3)(frame >= 90 && frame < 90 + frames ? 89 : frame),
        );

        expect(
          findings,
          _finds(MotionRule.frozen, says: "stands still for $says"),
          reason: "The turn stops for $says and catches up",
        );
      }
    });

    test("tells once of a move that stands still again and again", () {
      final frozen = _judge(
        (frame) => _turning(0.3)((frame * 5 / 6).round()),
      ).where((it) => it.rule == .frozen);

      expect(
        frozen.single.message,
        matches("stands still [0-9]+ times"),
        reason: "Five steps of a simulation are shown in six frames",
      );
    });

    test("finds a rest only where the picture should keep moving", () {
      _Picture film(int frame) => _turning(0.3)(min(frame, 90));

      expect(
        _judge(film, keepsMoving: true),
        _finds(MotionRule.frozen, says: "should keep moving"),
        reason: "The picture stands still for the last second and a half",
      );
      expect(
        _judge(film).where((it) => it.rule == .frozen),
        isEmpty,
        reason: "Most slides come to rest",
      );
    });
  });

  group("uneven", () {
    test("finds a move of which every picture shows twice", () {
      final findings = _judge((frame) => _turning(0.3)(frame ~/ 2 * 2));

      expect(
        findings,
        _finds(MotionRule.uneven, says: "in jerks"),
        reason: "The camera turns at half the frames there are",
      );
    });

    test("finds a move at full speed that stops dead", () {
      final findings = _judge((frame) => _turning(0.5)(min(frame, 90)));

      expect(
        findings,
        _finds(MotionRule.uneven, says: "stops dead"),
        reason: "The camera turns evenly and then stands still at once",
      );
    });
  });

  group("stays silent about", () {
    void silent(String what, _Picture Function(int frame) film) {
      test(what, () {
        expect(
          _judge(film),
          isEmpty,
          reason: "This is how a picture is meant to move: $what",
        );
      });
    }

    silent("a picture that rests", _still);
    silent("a camera that turns slowly", _turning(0.05));
    silent("a camera that turns fast", _turning(1.5));
    silent(
      "a cut to another picture",
      (frame) => frame < 90
          ? _still(frame)
          : (column, row) => 120 + 80 * sin(row / 3) * cos(column / 9),
    );
    silent("a move that eases in and out", (frame) {
      final done = ((frame - 30) / 120).clamp(0.0, 1.0);
      return _land(40 * done * done * (3 - 2 * done));
    });
    silent(
      "waves",
      (frame) =>
          (column, row) =>
              90 +
              25 * sin(column / 3 + frame / 9) +
              20 * sin(row / 2 - frame / 13 + column / 8),
    );
    silent(
      "stars that twinkle",
      (frame) => (column, row) {
        final star = column * 31 + row * 17;
        if (star % 97 != 0) return 12;
        return 130 + 90 * sin(frame / 14 + star);
      },
    );
    silent(
      "a box that flies by",
      (frame) => _still(frame).within(
        (column, row) => (column - frame * 2 % 120).abs() < 5 && row > 20,
        (_, _) => 240,
      ),
    );
    silent(
      "a number that counts",
      (frame) => _still(frame).within(
        (column, row) => column >= 40 && column < 44 && row >= 20 && row < 23,
        (column, row) => (column * 7 + row * 5 + frame ~/ 6 * 3) % 4 * 60,
      ),
    );
    silent(
      "a label that appears at once and stays",
      (frame) => frame < 90
          ? _still(frame)
          : _still(frame).within(_corner, (_, _) => 250),
    );
    silent(
      "a flat background that fades by one level at a time",
      (frame) =>
          (column, row) => 200 + (frame ~/ 20).toDouble(),
    );
    silent(
      "a queue that moves up one place",
      (frame) => (column, row) {
        final moved = switch (frame) {
          < 90 => 0,
          90 => 2,
          _ => 4,
        };
        final place = column - 20 - moved;
        if (row < 20 || row > 22 || place < 0 || place > 27) return 230;
        if (column > 48) return 230;
        return place % 4 == 3 ? 230 : 90;
      },
    );
  });

  test("a light grid holds the mean light of its cells", () {
    final rgba = Uint8List.fromList([
      for (var row = 0; row < 2; row++)
        for (var column = 0; column < 4; column++)
          ...column < 2 ? [255, 255, 255, 255] : [0, 0, 0, 255],
    ]);

    final grid = LightGrid.ofRgba(rgba, width: 4, height: 2, columns: 2);

    expect(
      (grid.columns, grid.rows),
      (2, 1),
      reason: "Cells are about as high as they are wide",
    );
    expect(grid.light, [
      closeTo(255, 0.01),
      closeTo(0, 0.01),
    ], reason: "The left half is white and the right half black");
  });

  test("names a picture that does not fit", () {
    expect(
      () => LightGrid(Float32List(5), columns: 2, rows: 2),
      throwsArgumentError,
      reason: "Two by two cells are not five",
    );
    expect(
      () => LightGrid.ofRgba(Uint8List(4), width: 2, height: 2),
      throwsArgumentError,
      reason: "Four dots have sixteen bytes",
    );
    expect(
      () => MotionWatch(fps: _second)
        ..add(_grid(_land(0)))
        ..add(LightGrid(Float32List(4), columns: 2, rows: 2)),
      throwsArgumentError,
      reason: "Every frame of a series has the same size",
    );
    expect(
      () => MotionWatch(fps: 0),
      throwsArgumentError,
      reason: "A film without frames cannot be judged",
    );
  });
}
