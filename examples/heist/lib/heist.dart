import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:zxing2/qrcode.dart" as qr;

part "attachment.dart";
part "bars.dart";
part "broadcast.dart";
part "crew.dart";
part "drawer.dart";
part "frame.dart";
part "grid.dart";
part "order.dart";
part "piece.dart";
part "prize.dart";
part "remote.dart";
part "room.dart";
part "score.dart";
part "strip.dart";
part "television.dart";
part "ticket.dart";
part "trap.dart";
part "vault.dart";
part "wallet.dart";

/// A paper safe, the television replay and a message to the room.
final heistDeck = Deck(
  title: "Stop the tape",
  group: "Examples",
  credit: false,
  plannedDuration: 152.seconds,
  slides: const [
    _Opening(),
    _Crew(),
    _Drawer(),
    _Grid(),
    _Bars(),
    _Prize(),
    _Piece(),
    _Order(),
    _Trap(),
    _Attachment(),
  ],
);

class _Opening extends _Scene {
  const _Opening();

  @override
  String get id => "paper_safe";

  @override
  List<_Shot> get shots => _openingShots;

  @override
  List<Signal<Object?>> get choices => [_held];

  @override
  Widget? controls(BuildContext context, WidgetRef ref) {
    final running =
        ref.watch(_approach.done) == 1 && ref.watch(_found.done) == 0;
    final presentor = Presentation.maybePresentorOf(context);
    if (!running || presentor == null) return null;
    return _TapeControls(presentor);
  }

  @override
  void paint(_Frame frame) =>
      frame(_retreat) > 0 ? frame.strip() : frame.vault();
}

final _openingShots = [
  _vaultShot,
  _offerShot,
  _copyShot,
  _remoteShot,
  _watchShot,
  _jogShot,
  _stripShot,
];

/// Everything that stands still somewhere in the film.
final _keptPictures = [
  _banknote,
  _enamel,
  _dialRing,
  _dialMarks,
  _dialCap,
  _softPage,
  _sharpPage,
  _blurredInk,
  _blankBack,
  _studio,
  _wall,
  _tabletop,
  _case,
  _glare,
  _handset,
  _deskTop,
  _fullPanel,
  _fibres,
  _machine,
  _lockPlate,
  _openSheet,
  _codeSide,
  _orderSide,
  _ticketFace,
  _coveredTicket,
];
