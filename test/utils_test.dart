import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  group("Font families", () {
    test("use the package prefix so dependent apps can resolve them", () {
      for (final family in [
        jetBrainsMonoFamily,
        ibmPlexSansFamily,
        lilexFamily,
      ]) {
        expect(
          family,
          startsWith("packages/presentor/"),
          reason:
              "Fonts declared by the presentor package are only registered under packages/presentor/",
        );
      }
    });
  });

  group("NumDurationExtensions", () {
    group("Microseconds", () {
      test("should convert integer to microseconds", () {
        expect(100.microseconds, equals(Duration(microseconds: 100)));
        expect(0.microseconds, equals(Duration.zero));
        expect(1.microseconds, equals(Duration(microseconds: 1)));
      });

      test("should convert double to microseconds with rounding", () {
        expect(100.5.microseconds, equals(Duration(microseconds: 101)));
        expect(100.4.microseconds, equals(Duration(microseconds: 100)));
        expect(100.6.microseconds, equals(Duration(microseconds: 101)));
      });

      test("should handle negative values", () {
        expect((-100).microseconds, equals(Duration(microseconds: -100)));
        expect((-0.5).microseconds, equals(Duration(microseconds: -1)));
      });
    });

    group("Milliseconds", () {
      test("should convert integer to milliseconds", () {
        expect(100.ms, equals(Duration(microseconds: 100000)));
        expect(1.ms, equals(Duration(microseconds: 1000)));
        expect(0.ms, equals(Duration.zero));
      });

      test("should convert using milliseconds property", () {
        expect(100.milliseconds, equals(Duration(microseconds: 100000)));
        expect(1.milliseconds, equals(Duration(microseconds: 1000)));
        expect(0.milliseconds, equals(Duration.zero));
      });

      test("should handle fractional milliseconds", () {
        expect(1.5.ms, equals(Duration(microseconds: 1500)));
        expect(0.001.ms, equals(Duration(microseconds: 1)));
        expect(0.0001.ms, equals(Duration.zero));
      });

      test("should handle negative milliseconds", () {
        expect((-100).ms, equals(Duration(microseconds: -100000)));
        expect((-1.5).ms, equals(Duration(microseconds: -1500)));
      });
    });

    group("Seconds", () {
      test("should convert integer to seconds", () {
        expect(1.seconds, equals(Duration(seconds: 1)));
        expect(60.seconds, equals(Duration(minutes: 1)));
        expect(0.seconds, equals(Duration.zero));
      });

      test("should convert fractional seconds", () {
        expect(1.5.seconds, equals(Duration(milliseconds: 1500)));
        expect(0.5.seconds, equals(Duration(milliseconds: 500)));
        expect(0.001.seconds, equals(Duration(milliseconds: 1)));
      });

      test("should handle negative seconds", () {
        expect((-1).seconds, equals(Duration(seconds: -1)));
        expect((-0.5).seconds, equals(Duration(milliseconds: -500)));
      });

      test("should handle large values", () {
        expect(3600.seconds, equals(Duration(hours: 1)));
        expect(86400.seconds, equals(Duration(days: 1)));
      });
    });

    group("Minutes", () {
      test("should convert integer to minutes", () {
        expect(1.minutes, equals(Duration(minutes: 1)));
        expect(60.minutes, equals(Duration(hours: 1)));
        expect(0.minutes, equals(Duration.zero));
      });

      test("should convert fractional minutes", () {
        expect(1.5.minutes, equals(Duration(seconds: 90)));
        expect(0.5.minutes, equals(Duration(seconds: 30)));
        expect((1.0 / 60).minutes, equals(Duration(seconds: 1)));
      });

      test("should handle negative minutes", () {
        expect((-1).minutes, equals(Duration(minutes: -1)));
        expect((-0.5).minutes, equals(Duration(seconds: -30)));
      });

      test("should handle large values", () {
        expect(1440.minutes, equals(Duration(days: 1)));
        expect(10080.minutes, equals(Duration(days: 7)));
      });
    });

    group("Hours", () {
      test("should convert integer to hours", () {
        expect(1.hours, equals(Duration(hours: 1)));
        expect(24.hours, equals(Duration(days: 1)));
        expect(0.hours, equals(Duration.zero));
      });

      test("should convert fractional hours", () {
        expect(1.5.hours, equals(Duration(minutes: 90)));
        expect(0.5.hours, equals(Duration(minutes: 30)));
        expect((1.0 / 60).hours, equals(Duration(minutes: 1)));
      });

      test("should handle negative hours", () {
        expect((-1).hours, equals(Duration(hours: -1)));
        expect((-0.5).hours, equals(Duration(minutes: -30)));
      });

      test("should handle large values", () {
        expect(168.hours, equals(Duration(days: 7)));
        expect(8760.hours, equals(Duration(days: 365)));
      });
    });

    group("Days", () {
      test("should convert integer to days", () {
        expect(1.days, equals(Duration(days: 1)));
        expect(7.days, equals(Duration(days: 7)));
        expect(0.days, equals(Duration.zero));
      });

      test("should convert fractional days", () {
        expect(1.5.days, equals(Duration(hours: 36)));
        expect(0.5.days, equals(Duration(hours: 12)));
        expect((1.0 / 24).days, equals(Duration(hours: 1)));
      });

      test("should handle negative days", () {
        expect((-1).days, equals(Duration(days: -1)));
        expect((-0.5).days, equals(Duration(hours: -12)));
      });

      test("should handle large values", () {
        expect(365.days, equals(Duration(days: 365)));
        expect(1000.days, equals(Duration(days: 1000)));
      });
    });

    group("Precision and Rounding", () {
      test("should round to nearest microsecond", () {
        expect(1.0001.ms, equals(Duration(microseconds: 1000)));
        expect(1.0009.ms, equals(Duration(microseconds: 1001)));
        expect(1.9999.ms, equals(Duration(microseconds: 2000)));
      });

      test("should handle very small values", () {
        expect(0.0001.ms, equals(Duration.zero));
        expect(0.0005.ms, equals(Duration(microseconds: 1)));
        expect(0.0009.ms, equals(Duration(microseconds: 1)));
      });

      test("should handle very large values", () {
        const largeValue = 1000000;
        expect(largeValue.seconds, equals(Duration(seconds: largeValue)));
        expect(largeValue.minutes, equals(Duration(minutes: largeValue)));
        expect(largeValue.hours, equals(Duration(hours: largeValue)));
        expect(largeValue.days, equals(Duration(days: largeValue)));
      });
    });

    group("Type Compatibility", () {
      test("should work with int values", () {
        const intValue = 5;
        expect(intValue.seconds, equals(Duration(seconds: 5)));
        expect(intValue.minutes, equals(Duration(minutes: 5)));
        expect(intValue.hours, equals(Duration(hours: 5)));
        expect(intValue.days, equals(Duration(days: 5)));
      });

      test("should work with double values", () {
        const doubleValue = 5.5;
        expect(doubleValue.seconds, equals(Duration(milliseconds: 5500)));
        expect(doubleValue.minutes, equals(Duration(seconds: 330)));
        expect(doubleValue.hours, equals(Duration(minutes: 330)));
        expect(doubleValue.days, equals(Duration(hours: 132)));
      });

      test("should work with num values", () {
        num numValue = 10;
        expect(numValue.seconds, equals(Duration(seconds: 10)));

        numValue = 10.5;
        expect(numValue.seconds, equals(Duration(milliseconds: 10500)));
      });
    });

    group("Comparison with Standard Duration", () {
      test("should match standard Duration constructors", () {
        expect(1.seconds, equals(Duration(seconds: 1)));
        expect(1.minutes, equals(Duration(minutes: 1)));
        expect(1.hours, equals(Duration(hours: 1)));
        expect(1.days, equals(Duration(days: 1)));
      });

      test("should be equivalent to Duration.zero", () {
        expect(0.seconds, equals(Duration.zero));
        expect(0.minutes, equals(Duration.zero));
        expect(0.hours, equals(Duration.zero));
        expect(0.days, equals(Duration.zero));
      });

      test("should support duration arithmetic", () {
        final duration1 = 1.seconds;
        final duration2 = 500.milliseconds;
        final sum = duration1 + duration2;

        expect(sum, equals(Duration(milliseconds: 1500)));
        expect(sum, equals(1.5.seconds));
      });
    });

    group("Edge Cases", () {
      test("should handle infinity", () {
        expect(() => double.infinity.seconds, throwsA(isA<UnsupportedError>()));
      });

      test("should handle NaN", () {
        expect(() => double.nan.seconds, throwsA(isA<UnsupportedError>()));
      });

      test("should handle maximum integer values", () {
        const maxInt = 9223372036854775807; // 2^63 - 1
        expect(() => maxInt.microseconds, returnsNormally);
      });

      test("should handle minimum integer values", () {
        const minInt = -9223372036854775808; // -2^63
        expect(() => minInt.microseconds, returnsNormally);
      });
    });

    group("Real-world Scenarios", () {
      test("should handle animation durations", () {
        expect(16.milliseconds, equals(Duration(milliseconds: 16)));
        expect(300.ms, equals(Duration(milliseconds: 300)));
        expect(1.5.seconds, equals(Duration(milliseconds: 1500)));
      });

      test("should handle presentation timings", () {
        expect(5.minutes, equals(Duration(minutes: 5)));
        expect(1.hours, equals(Duration(hours: 1)));
        expect(0.5.days, equals(Duration(hours: 12)));
      });

      test("should handle delay and timeout values", () {
        expect(100.ms, equals(Duration(milliseconds: 100)));
        expect(30.seconds, equals(Duration(seconds: 30)));
        expect(2.minutes, equals(Duration(minutes: 2)));
      });

      test("should handle frame rate calculations", () {
        final frameTime = (1000 / 60).ms; // 60 FPS
        expect(frameTime.inMicroseconds, closeTo(16666, 1));

        final slowFrame = (1000 / 30).ms; // 30 FPS
        expect(slowFrame.inMicroseconds, closeTo(33333, 1));
      });
    });

    group("Chaining and Composition", () {
      test("should allow chaining with other operations", () {
        final duration = 1.5.seconds;
        final doubled = Duration(microseconds: duration.inMicroseconds * 2);

        expect(doubled, equals(3.seconds));
      });

      test("should work in complex expressions", () {
        final totalTime = 1.minutes + 30.seconds + 500.milliseconds;

        expect(totalTime, equals(Duration(milliseconds: 90500)));
      });
    });
  });
}
