# Dissecting the Starlink

A 15 minute paper talk on queuing and flow dynamics in the Starlink network,
after the SIGCOMM paper "Dissecting the Starlink". It is the demo deck of
Presentor: thirteen scenes that flow into each other on one stage, from a
plane with Starlink Wi-Fi, down into the queues on the dish and the
satellite, and back on the plane. The slides and the narration are in English.

## Run it

From the root of this repository:

```sh
presentor run starlink           # the talk, in the launcher app
presentor run                    # the launcher's list of talks
presentor list starlink      # its slides and their stages
presentor build starlink pdf # the PDF handout
```

The package exports its deck, `starlinkDeck`, from `lib/starlink.dart`, and
names it in its pubspec (`presentor: {deck: starlinkDeck}`), so the launcher
finds it.

## What it shows

- **One stage across scenes**: the queues, the planet and the charts are
  actors that stay on screen from slide to slide, so a scene starts where the
  last one ended, and going back a stage brings the state back whole.
- **Actors with behaviour**: the queue plays the traffic a scene names
  (trickling, flooding, draining, bursting, sharing and more), finishes the
  old traffic by itself and carries it across slides.
- **Scripted steps with narration**: every step says its words with
  `ref.say` and plans its time with `ref.plan`, for the presenter view and
  rehearsals.
- **Timing in Studio**. Press S and select a beat to change how long an
  action takes. In the satellite stage, stretching
  `FlightSlide/satellite/reveal` moves the start of
  `FlightSlide/satellite/uplink`. Attach a sound to the uplink to keep it
  with that moment. Marks inside a beat give finer cues, such as
  `FlightSlide/free_wifi/approach_plane@plane`. The title, the shared
  buffer and the two stages that wait solely for the queue simulation
  have no timed actions to stretch. Use the stage hold to change pacing.
- **Clocks and loops**: `ClockSignal`s drive the satellites, the plane and
  the packet streams, slowing and fading when a new part takes focus.
- **Charts drawn on a canvas**: rate, delay, loss and queue charts with
  `drawSeries`, named with `inspectAs` so `presentor list` and `check` can find them.
- **The house look in light and dark**: colours and tile shapes come from the
  slide look; the launcher app keeps golden images of every stage
  (`apps/launcher/test/goldens/starlink`).
- **Tests on the deck**: the script, the queue model and its invariants, each
  scene's motion and the continuity between scenes.

## How the queue works

The queue scenes are choreographed over a plain value. `lib/queue/queue_state.dart`
does the bookkeeping (which packet is where, what drops, waiting times on its own
clock): every operation returns the queue after it and reports the change. Each
queue on screen keeps that value in a signal of its `QueueStage`, next to the
signals of its packet tiles, so a later slide carries on with the queue the slide
before it left, and a jump or a step back brings it back whole.
`lib/queue/queue_director.dart` applies the operations and shows every change with
hand made motion on the tiles, and the slide script decides what happens when.
Going back a stage replays the script, so a step starts again from just after its
opening moment.
