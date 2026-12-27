/// The parts of the `presentor` command line that other packages share: the
/// request the `deck` command sends to the Flutter side, and the page of a
/// talk on the web that side describes.
library;

export "src/deck_options.dart";
export "src/deck_parser.dart" show parseMoment;
export "src/deck_request.dart";
export "src/web/talk_page.dart";
