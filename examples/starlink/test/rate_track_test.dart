import "package:flutter_test/flutter_test.dart";
import "package:starlink/queue/rate_track.dart";

void main() {
  test("tracks with the same glides are equal", () {
    RateTrack played() => const RateTrack(100).glide(1, 340).glide(3, 50);

    expect(played(), equals(played()));
    expect(played().hashCode, equals(played().hashCode));
    expect(
      played().glide(5, 100),
      isNot(equals(played())),
      reason: "One more glide should make a different track",
    );
    expect(const RateTrack(50), isNot(equals(const RateTrack(100))));
  });
}
