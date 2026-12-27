# Keep an actor between slides

The first page brings in one card. The next moves that same card. Add this file as `lib/parcel.dart` in a talk, import it and point the talk's deck variable at `parcelDeck`.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

final parcel = BoxActor(
  "parcel",
  Place.rect(const Rect.fromLTWH(240, 380, 480, 320)),
  (context) => SlideCard(
    child: Center(child: Text("Fragile", style: context.slide.title)),
  ),
);

final parcelDeck = Deck(
  title: "Delivery",
  designSize: const Size(1920, 1080),
  slides: [Send(), Receive()],
);

class Send extends Slide {
  @override
  String get id => "dispatch";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("collect", (ref) sync* {
      ref.say("The parcel leaves the depot.");
      yield parcel.enter(Entrance.pop);
    });
  }
}

class Receive extends Slide {
  @override
  String get id => "delivery";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("arrive", (ref) sync* {
      ref.say("Here it is at the door.");
      final door = Place.rect(const Rect.fromLTWH(1200, 380, 480, 320));
      yield parcel.to(door, 800.ms);
    });
    yield parcel.leave();
  }
}
```

At the second stop the card should still be visible. Its exit plays when you leave that stop. Go back and check the first position. `ref.leaveOthers([parcel])` clears everything except the parcel.

## Slots and poses

For a flexible page, let a `SlotBox` reserve a place in the layout. Use a slot when text or a picture decides where the actor should stand. Use `Place.rect` for a fixed stage like the one above.

A `Pose` groups destinations. Give it a list of `actor.at(place)` values. Play it with `yield pose(800.ms)`. Actors left out stay where they are. `ItemList` moves a row of items as members change. `Room` moves neighbours aside for a new part.

Keep motion that spans clicks in the actor's `behaviour`. Give every round time to pass, for example with `yield nextFrame`. Use a [bounded wait](scripts.md) for a handoff and check the picture [during the move](checks.md).
