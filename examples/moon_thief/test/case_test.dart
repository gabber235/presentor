import "package:flutter_test/flutter_test.dart";
import "package:moon_thief/case.dart";

void main() {
  test("Each of six evenings has exactly the expected contradictions", () {
    final conflicts = {
      for (final evening in evenings)
        (
          evening.maskOf(Guest.nell),
          evening.maskOf(Guest.otto),
          evening.maskOf(Guest.pip),
        ): Statement.values
            .where((s) => !s.holdsOn(evening))
            .toSet(),
    };
    expect(conflicts, {
      (Mask.fox, Mask.owl, Mask.hare): {Statement.nell},
      (Mask.fox, Mask.hare, Mask.owl): {Statement.nell},
      (Mask.owl, Mask.fox, Mask.hare): {Statement.otto},
      (Mask.owl, Mask.hare, Mask.fox): <Statement>{},
      (Mask.hare, Mask.fox, Mask.owl): {Statement.otto, Statement.pip},
      (Mask.hare, Mask.owl, Mask.fox): {Statement.pip},
    }, reason: "Neither a dance nor a bow can involve just one guest");
    for (final missing in Statement.values) {
      final rest = Statement.values.where((s) => s != missing);
      expect(
        rest.possible.map((e) => e.thief).toSet(),
        hasLength(2),
        reason: "Without ${missing.by.title}'s clue another thief must fit",
      );
    }
  });

  test("Only Otto wore the mask in the photograph", () {
    expect(photographed, Mask.hare, reason: "The print shows two long ears");
    expect(solution.thief, Guest.otto, reason: "Only Otto could wear the hare");
    for (final guest in Guest.values) {
      expect(
        Verdict.of(guest).caught,
        guest == Guest.otto,
        reason: "The verdict for ${guest.title} must agree with the photograph",
      );
    }
  });
}
