/// A small lesson on bandwidth that the presenter can take over: a download
/// follows a planned slowdown until someone moves the slider. All of it is
/// made up; nothing here uses the network.
///
/// Run it with `flutter run -t lib/live_network.dart`.
library;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/recovery.dart";
import "package:presentor/takes.dart";
import "package:simple_presentation/live_network/lab.dart";
import "package:simple_presentation/live_network/slides.dart";
import "package:simple_presentation/live_network/transfer.dart";

export "package:simple_presentation/live_network/lab.dart";
export "package:simple_presentation/live_network/slides.dart";
export "package:simple_presentation/live_network/transfer.dart";

void main() => liveNetworkDeck().run();

/// The lesson: the download, then what became of it.
Deck liveNetworkDeck() => Deck(
  title: "Live network",
  background: SlideBackground.sky,
  designSize: const Size(1920, 1080),
  builder: (context, child) => TakeSignals(
    saved: [
      SavedSignal(
        "transfer.clock",
        transferClock,
        codec: SavedCodec(
          encode: (time) => time.inMicroseconds,
          decode: (json, _) => transferTime(json),
        ),
      ),
      SavedSignal(
        "transfer.history",
        linkHistory,
        codec: SavedCodec(
          encode: (link) => link?.inputs.map(encodeChange).toList(),
          decode: (json, _) => restoreLink(json),
        ),
      ),
    ],
    child: child,
  ),
  slides: const [DownloadSlide(), ResultSlide()],
);
