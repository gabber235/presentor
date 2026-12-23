# The Starlink talk's story

The approved order and wording of the talk from slide 3 on. Slides 1 and 2 (the title and the dive into the flight) stay as they are. Every slide answers the question the slide before it raised; the line in italics after each slide is that question.

The notes are what the presenter says, word for word, one per click. They follow the deck's notes voice: spoken openers ("So", "Now", "Here's the trick"), a question before its answer, "we" and "you", contractions, units in full, and never a colon list.

## The three questions

Slide 4 names them; each part ends by ticking its question off.

- **Q1** What happens inside the queue? (slides 6 to 10)
- **Q2** How do different flows share it? (slide 11)
- **Q3** What does that mean for TCP? (slide 12)

## One stage, no cuts

- Slides 1 to 6 already share one look: the sky, no header, no footer. Every slide after them keeps it.
- From slide 6 on, the queue lives on one card beside the satellite (`lib/queue/sky_stage.dart`). Slide 6 shows the card small; slide 7 opens it up. Later slides keep the card and change what is on it.
- The one second chart from slide 6 stays as the thumbnail in the top right corner (`lib/queue/corner_chart.dart`); slides 7, 8 and 9 tick its marks 1, 2 and 3 in that order.
- A slide change is never a cut to something new: each slide starts from exactly the picture the slide before it ended on, and moves from there.

## Plan per slide

The planned seconds per slide, which sum to about 14 minutes and leave slack in the 15:

| Slide | Seconds |
|---|---|
| 1 Title | 12 |
| 2 Flight | 48 |
| 3 Two queues | 58 |
| 4 Known, and not known | 40 |
| 5 Timestamp every packet | 59 |
| 6 One second at full speed | 46 |
| 7 The tap opens under pressure | 74 |
| 8 Starlink drops packets on purpose | 80 |
| 9 A full queue drops its oldest packet | 105 |
| 10 Every 15 seconds, start over | 85 |
| 11 One tap, one buffer | 75 |
| 12 What this does to TCP | 121 |
| 13 Back on the plane | 42 |

## 3. Two queues

1. **House, laptop** (on this slide already)
   > So let's follow a packet from that house.
2. **Upload queue in the dish** (on this slide already)
   > When you upload something, your packet leaves the laptop and first waits in a queue inside the dish. Only then does it go up.
3. **Download queue on the satellite** (on this slide already)
   > And when you download, it's the other way round. The packet comes from the server, and waits in a queue on the satellite before it comes down to you.
4. **Both queues glow** (on this slide already)
   > So there are two places where your packets wait. And that's where this whole talk happens.
   _The clock steps leave this slide; they move to slide 10._

Into the next slide: _So what did we already know about those queues?_

## 4. Known, and not known

1. **Earlier findings** (on this slide already)
   > Now, people have measured Starlink before. They found that the speed jumps around every 15 seconds, and that BBR does better than CUBIC.
2. **Zoom to one second** (on this slide already)
   > But they looked at whole seconds and minutes. Nobody looked at what happens within a single second.
3. **Three question chips** (new)
   > And that's exactly what this paper does. It zooms in on one second, and asks three questions. What happens inside the queue? How do different flows share it? And what does that mean for TCP?

Into the next slide: _But how do you even see inside one second?_

## 5. Timestamp every packet

1. **Both ends** (on this slide already)
   > The problem is, Starlink is a black box. We can't look inside. But the authors do control both ends: a computer behind the dish, and a server in the cloud.
2. **Stamp on leaving** (on this slide already)
   > So every packet gets a timestamp when it leaves,
3. **Stamp on arriving** (on this slide already)
   > and another one when it arrives. The gap between the two is the delay.
4. **Lost packet** (on this slide already)
   > And some packets never show up at all. Those are the ones that got lost.
5. **In and out counts** (on this slide already)
   > Now if you count how many packets went in, and how many came out, you know how full the queue is at any moment.
6. **The chart** (on this slide already)
   > Put all of that together, and you get a chart like this. We'll be looking at this chart a lot.
7. **Three dishes** (on this slide already)
   > They did this from three dishes, one in Munich and one on each US coast, and ended up with about 400 gigabytes of packet traces.

Into the next slide: _So what does one second look like?_

## 6. One second at full speed (Q1)

1. **Chip Q1 lights** (on this slide already)
   > So, first question: what happens inside the queue? And how do we find out? Well, what we'll do is send 500 megabits per second at the dish, for one second. Way more than it can carry.
2. **A normal link draws first** (new)
   > Let's first see what that does on a normal wired link. What comes out goes flat straight away, at whatever the link can carry. The queue fills up, so the delay rises once and then stays put. And whatever doesn't fit gets dropped, at a steady rate.
3. **Starlink draws over it; mark 1: the climb** (new)
   > Now here's what happened on Starlink. What comes out doesn't go flat. It keeps climbing, for almost half a second.
4. **Mark 2: the spike** (on this slide already)
   > Meanwhile, delay and loss both shoot up. Then the loss drops back down, but the delay stays high.
5. **Mark 3: the ending** (on this slide already)
   > And look at the very end. The delay goes up in a straight line, and suddenly nothing gets lost anymore.
6. **Three marks** (on this slide already)
   > So that's three strange things. Let's go through them one by one, starting with that climb.

Into the next slide: _Why does it keep climbing?_

## 7. The tap opens under pressure

1. **Queue rail with tap** (moved in)
   > To explain it, let's picture the queue like this. Packets wait in line, and they leave through this tap. How far the tap is open decides how fast the queue drains.
   _The rail is introduced here now, instead of on the head drop slide._
2. **Gentle flow** (on this slide already)
   > If you send gently, say 50 megabits per second, everything flows straight through. The queue stays empty.
3. **Hard flow, queue fills** (on this slide already)
   > But now we push hard, 500 megabits per second. At first, Starlink only gives you about 100, so the queue starts filling up.
4. **Tap widens** (on this slide already)
   > And here's the trick. If you keep that queue full, Starlink opens the tap. Within about 400 milliseconds, it's up to 3.4 times as wide.
5. **Uplink** (on this slide already)
   > The uplink does the same thing. It goes from about 30 megabits to about 60.
6. **Tap closes** (on this slide already)
   > And as soon as you stop sending, the tap closes again, within about 200 milliseconds.
7. **Chart, mark 1 ticks** (new)
   > So that's our climb. That's the tap opening up.

Into the next slide: _But while the tap is still narrow, the queue should just fill up to the top, right?_

## 8. Starlink drops packets on purpose

1. **Queue grows** (on this slide already)
   > Let's check. On the uplink, we send more than it can carry, and the queue grows to about a thousand packets.
   _The 4,000 limit is no longer said here: the head drop slide is where we learn it._
2. **Ghost: keeps growing** (on this slide already)
   > If the only limit were the size of the queue, you'd expect it to keep growing until it's full.
3. **Queue shrinks** (on this slide already)
   > But it doesn't. It shrinks again, to under 500, even though we're still sending way too much.
4. **Drops pick up** (on this slide already)
   > So something is throwing packets away on purpose. And the fuller the queue gets, the more it throws away.
5. **RED, CoDel** (on this slide already)
   > That's called active queue management. Think RED, or CoDel. And Starlink has confirmed they run their own version of it.
6. **Downlink** (on this slide already)
   > The downlink does it too, just more gently. There, the queue gets almost full before the drops really kick in.
7. **Chart, mark 2 ticks** (new)
   > And that's our second strange thing. While the tap is still narrow, the queue fills up and packets get dropped. Then the tap opens, and the drops die down.

Into the next slide: _But when Starlink drops a packet, which one does it pick?_

## 9. A full queue drops its oldest packet

1. **Tail drop** (on this slide already)
   > Most routers do something called tail drop. If the queue is full, the new packet just doesn't get in.
   _The general queue intro is gone: slide 7 did that._
2. **Head drop** (on this slide already)
   > Starlink does the opposite. It uses head drop. The new packet does get in, and instead the oldest one, at the front, gets thrown out. And if you keep pushing, it's always the front one that goes.
3. **Why** (on this slide already)
   > Why would you do that? Well, the packet at the front has already waited the longest. Throw that one out, and everyone behind it waits a little less.
4. **Gap shows up at once** (new)
   > And there's a second bonus. The receiver notices the missing packet right away, instead of only after the whole queue has drained. So the sender finds out much sooner that it should slow down.
5. **Burst of 3,000** (on this slide already)
   > So how do the authors know this? They send a burst of 3,000 packets, all at once.
6. **Last ones survive** (on this slide already)
   > With tail drop, the first packets would make it through. But here, it's the last ones that survive.
7. **Queue sizes** (on this slide already)
   > And where the survivors start tells us how big the queue is. About fifteen hundred packets on the downlink, and four thousand on the uplink. So on the uplink, AQM keeps the queue at just an eighth of what it could hold.
8. **Chart, mark 3 ticks** (on this slide already)
   > And this also explains that strange ending. Once we stop sending, nothing pushes packets out of the front anymore. They just drain in order, each one having waited a bit longer than the one before, and nothing gets dropped.

Into the next slide: _So now we've got our tap wide open. But does it stay that way?_

## 10. Every 15 seconds, start over

1. **The dips chart from slide 4 returns** (new)
   > Remember those dips from the earlier studies? Every 15 seconds, the speed fell off a cliff. We haven't explained those yet.
   _Pulls back out to the sky; the chart from slide 4 comes back._
2. **Globe, all links flash** (moved in)
   > Here's why. Every 15 seconds, Starlink reconfigures its entire network. All over the world, at the exact same moment.
   _Moved in from slide 3._
3. **The clock** (moved in)
   > Always at 12, 27, 42 and 57 seconds past the minute.
4. **Wide tap, clock hits 12** (on this slide already)
   > So we've got our wide tap, the clock hits 12, and the connection just drops out for about 50 milliseconds.
5. **New level** (on this slide already)
   > And when it comes back, it's at a different level. Often about 25 percent off from before.
6. **Both lines match** (on this slide already)
   > And this happens whether you switched satellites or not. It looks exactly the same either way.
7. **Dips line up, chip Q1 ticks** (on this slide already)
   > So those are the dips. Four times a minute, you lose the tap you worked for. And that answers our first question.

Into the next slide: _So far we've only looked at one flow. What happens when there's more than one?_

## 11. One tap, one buffer (Q2)

1. **Chip Q2 lights; two connections** (moved in)
   > That's our second question: how do flows share the queue? Let's start with the tap. Here we have two connections taking turns. One stops, and the other one starts.
   _Moved in from the tap slide._
2. **Tap stays wide** (moved in)
   > And look, the tap stays wide open. So the tap doesn't belong to your connection. It belongs to the dish.
3. **Two flows at once** (on this slide already)
   > Now let's run two flows at the same time on the downlink. One big download, and one smaller flow.
4. **Small flow skips ahead** (on this slide already)
   > The smaller flow's packets get to jump the line. They only wait about 12 milliseconds, while the download waits 77.
5. **Shared buffer drops** (on this slide already)
   > But they still share one buffer. So when it fills up, the packet at the front gets dropped, no matter whose it is.
6. **Uplink per flow** (on this slide already)
   > On the uplink, it's different. Drops happen per flow there, so the smaller flow is protected.
7. **Plane, chip Q2 ticks** (moved in)
   > So back on that plane, every passenger shares one dish, one tap, and one buffer.

Into the next slide: _So what does all of this mean for TCP?_

## 12. What this does to TCP (Q3)

1. **Chip Q3 lights** (on this slide already)
   > And that brings us to our last question. What does all of this mean for TCP?
2. **Queue full, tap wide** (on this slide already)
   > Remember, to get that wide tap, you have to keep the queue full.
3. **Drops** (on this slide already)
   > But a full queue is exactly what makes Starlink drop packets.
4. **CUBIC backs off** (on this slide already)
   > And CUBIC sees every drop as a sign of congestion, so it backs off.
5. **The loop** (on this slide already)
   > So the queue empties out, the tap closes, and we're back where we started. Over and over.
6. **Clock** (on this slide already)
   > And on top of that, every 15 seconds, the clock resets the tap anyway.
7. **BBR** (on this slide already)
   > BBR works differently. It measures the link itself, and mostly doesn't care about the odd drop.
8. **Measured lines** (on this slide already)
   > And you can see that in the measurements. Around a reconfiguration, BBR gets close to the maximum, while CUBIC stays way below.
9. **HyStart, SatPipe** (on this slide already)
   > Even the more careful designs struggle. HyStart stops growing too early, so it never gets the wide tap. And SatPipe pauses at the reset, and then takes too long to recover.
10. **Chip Q3 ticks** (on this slide already)
   > So the lesson is: on Starlink, a dropped packet doesn't always mean you should slow down.

Into the next slide: _And back to where we started._

## 13. Back on the plane

1. **The plane** (on this slide already)
   > So, back on that Korean Air flight. Now we know what's happening to your packets up there.
2. **Video call** (on this slide already)
   > And if your video call stutters every 15 seconds, well, now you know why.
3. **End** (on this slide already)
   > I made these slides with Presentor. It's free and open source, and you can find it on GitHub.
4. **Fade to black** (on this slide already)
   > Thank you.

