/// The parts of the `presentor` command line that other packages share: the
/// request the `deck` command sends to the Flutter side, the page of a talk on
/// the web that side describes, and the talks of a folder, for tests that run
/// over all of them.
library;

export "src/deck_options.dart";
export "src/deck_parser.dart" show parseMoment;
export "src/deck_request.dart";
export "src/doctor/space_checks.dart" show TalksWithSpace;
export "src/talks_folder.dart" show Talk, TalksFolder;
export "src/web/talk_page.dart";
