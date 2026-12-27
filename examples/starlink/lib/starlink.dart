import "dart:ui";

import "package:presentor/presentor.dart" hide TitleSlide;
import "package:starlink/slides/aqm_slide.dart";
import "package:starlink/slides/bandwidth_slide.dart";
import "package:starlink/slides/closing_slide.dart";
import "package:starlink/slides/flight_slide.dart";
import "package:starlink/slides/full_speed_slide.dart";
import "package:starlink/slides/head_drop_slide.dart";
import "package:starlink/slides/packet_path_slide.dart";
import "package:starlink/slides/prior_work_slide.dart";
import "package:starlink/slides/reconfiguration_slide.dart";
import "package:starlink/slides/shared_queue_slide.dart";
import "package:starlink/slides/tcp_slide.dart";
import "package:starlink/slides/timestamp_slide.dart";
import "package:starlink/slides/title_slide.dart";

const starlinkDeck = Deck(
  title: "Dissecting the Starlink",
  group: "Computer Networks",
  plannedDuration: Duration(minutes: 15),
  // Every scene is drawn in 1920 by 1080 units, so the canvas keeps that
  // shape on any screen.
  designSize: Size(1920, 1080),
  slides: [
    TitleSlide(),
    FlightSlide(),
    PacketPathSlide(),
    PriorWorkSlide(),
    TimestampSlide(),
    FullSpeedSlide(),
    BandwidthSlide(),
    AqmSlide(),
    HeadDropSlide(),
    ReconfigurationSlide(),
    SharedQueueSlide(),
    TcpSlide(),
    BackOnThePlaneSlide(),
  ],
);
