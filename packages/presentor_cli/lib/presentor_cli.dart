/// The parts of the `presentor` command line that other packages share: the
/// request a command sends to the Flutter side, the page of a talk on the web
/// that side describes, and the talks of a folder, for tests that run over all
/// of them.
library;

export "src/check/check_finding.dart";
export "src/check/check_memory.dart";
export "src/check/code_file.dart";
export "src/check/slide_code.dart";
export "src/check/talk_inputs.dart";
export "src/deck/deck_place.dart";
export "src/deck/moment_text.dart";
export "src/deck/tried_setting.dart";
export "src/deck_options.dart";
export "src/deck_request.dart";
export "src/doctor/space_checks.dart" show TalksWithSpace;
export "src/talks_folder.dart" show Talk, TalksFolder;
export "src/web/talk_page.dart";
