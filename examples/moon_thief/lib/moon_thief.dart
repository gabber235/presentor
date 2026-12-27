import "package:material_ui/material_ui.dart";
import "package:moon_thief/answer.dart";
import "package:moon_thief/case.dart";
import "package:moon_thief/dance.dart";
import "package:moon_thief/door.dart";
import "package:moon_thief/look.dart";
import "package:presentor/presentor.dart";

export "package:moon_thief/case.dart";
export "package:moon_thief/stage.dart" show guess, still;

/// The Moon Thief: at the yearly game at Moth House one masked guest hides
/// a brass moon, a flash catches the theft, and the visitor finds the face
/// behind the mask by asking who danced with whom.
///
/// It has no canvas of its own size: every slide lays itself out on the
/// page it gets, wide or upright.
final moonThiefDeck = Deck(
  title: "The Moon Thief",
  group: "Examples",
  theme: _night,
  darkTheme: _night,
  credit: false,
  plannedDuration: 3.minutes,
  slides: const [
    HouseSlide(),
    FlashSlide(),
    PhotographSlide(),
    RulesSlide(),
    InterviewSlide(Guest.nell),
    InterviewSlide(Guest.otto),
    InterviewSlide(Guest.pip),
    AccusationSlide(),
    VerdictSlide(),
    TideSlide(),
  ],
);

final _night = buildTheme(
  Brightness.dark,
).copyWith(scaffoldBackgroundColor: Tint.ink);
