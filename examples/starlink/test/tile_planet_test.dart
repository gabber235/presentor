import "dart:math" as math;

import "package:flutter_test/flutter_test.dart";
import "package:starlink/sky/tile_paint.dart";
import "package:starlink/sky/tile_planet.dart";

/// Moments over five minutes of sky time, ten a second.
Iterable<double> get _moments sync* {
  for (var tenth = 0; tenth <= 3000; tenth++) {
    yield tenth / 10;
  }
}

void main() {
  test("no visible satellite reaches the title text", () {
    final reach = math.sqrt(satelliteHalfWidth * satelliteHalfWidth + 11 * 11);
    final closest = [
      for (final time in _moments)
        for (final satellite in satellitesAt(time))
          if (fade(satellite.position.dx) > 0) satellite.position.dx - reach,
    ].reduce(math.min);

    expect(
      closest,
      greaterThan(textRight),
      reason: "Satellites fade out before they could touch the text",
    );
  });

  test("no visible star reaches the title text", () {
    final closest = [
      for (final time in _moments.where((time) => time % 1 == 0))
        for (final star in stars.stars)
          if (stars.positionOf(
                star,
                time,
                passing: [
                  for (final satellite in satellitesAt(time))
                    satellite.position,
                ],
              )
              case final position when fade(position.dx) > 0)
            position.dx - star.size,
    ].reduce(math.min);

    expect(
      closest,
      greaterThan(textRight),
      reason: "Stars fade out before they could touch the text",
    );
  });

  test(
    "the dish hands over to a nearer satellite before following one far",
    () {
      var longest = 0.0;
      var since = 0.0;
      int? current;
      for (final time in _moments) {
        final id = linkAt(time)?.id;
        if (id != current) {
          current = id;
          since = time;
        }
        longest = math.max(longest, time - since);
      }

      expect(
        longest,
        lessThan(15),
        reason:
            "The beam should never keep one satellite longer than Starlink's "
            "own 15 second slot, so it never trails one across the sky",
      );
    },
  );

  test("a new link grows from the dish", () {
    final handovers = [
      for (final time in _moments.skip(1))
        if (linkAt(time)?.id != linkAt(time - 0.1)?.id) time,
    ];

    expect(handovers, isNotEmpty, reason: "Setup: the link changes");
    expect(
      linkGrowth(handovers.first),
      lessThan(0.5),
      reason: "Right after a handover the beam has only just left the dish",
    );
  });

  test("the dish always has a route soon", () {
    var longest = 0.0;
    var since = 0.0;
    for (final time in _moments) {
      if (routeAt(time) != null) since = time;
      longest = math.max(longest, time - since);
    }

    expect(
      longest,
      lessThan(2),
      reason: "The dish should never sit for long with nowhere to send",
    );
  });

  test("every hop between satellites is one laser link", () {
    for (final time in _moments) {
      final route = routeAt(time);
      if (route == null) continue;
      expect(route.first, dish);
      expect(route.last, gateway);
      for (var index = 2; index < route.length - 1; index++) {
        expect(
          (route[index] - route[index - 1]).distance,
          lessThanOrEqualTo(laserRange),
        );
      }
    }
  });

  test("routes cross rings, so every ring carries traffic", () {
    final ringsUsed = {
      for (final time in _moments)
        if (routeAt(time) case final route?)
          for (final point in route.skip(1).take(route.length - 2))
            for (final satellite in satellitesAt(time))
              if (satellite.position == point) satellite.ring,
    };

    expect(ringsUsed, containsAll(rings));
  });

  test("no route reaches the title text", () {
    final closest = [
      for (final time in _moments) ...[
        for (final point in routeAt(time) ?? const <Offset>[]) point.dx,
      ],
    ].reduce(math.min);

    expect(closest, greaterThan(textRight));
  });

  test("a new route draws in while the old one fades", () {
    String? ids(double time) => hopsAt(time)?.map((hop) => hop.id).join();
    final changes = [
      for (final time in _moments.skip(1))
        if ((ids(time), ids(time - 0.02)) case (
          final now?,
          final was?,
        ) when now != was)
          time,
    ];

    expect(changes, isNotEmpty, reason: "Setup: the route changes");
    final change = rerouteAt(changes.first);
    expect(change.growth, lessThan(0.5));
    expect(change.before, isNotNull, reason: "The old route fades out");
  });
}
