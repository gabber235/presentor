# You didn’t hide that

A short talk for anyone who sends a screenshot or shares an editable slide. The entire exercise uses one invented Moon pass. Its number identifies no person, account or payment card.

Start with a vote. Ask which version of the pass you could send in a PowerPoint file without giving away its number. Wait ten seconds before opening the crop. Reveal only the first two digits and leave the room the other two. The yellow question mark is the presenter saving the answer. The moving rectangle is part of the slide.

On the match slide, let people compare the top row with the ten choices below. Give them the full sixteen seconds if they need it. Ask someone at the back to call the last two digits. Click once to confirm both. The audience has just read something the sender thought was gone.

The second vote belongs to the people who picked the box. They can still be right. In the new PNG the cover has replaced every pixel of the number. If you send a slide, use a fresh copy containing only the safe picture. The original, editable shapes, slide notes and other copies need their own checks. Exporting one picture does not sanitise a presentation.

## What the author writes

The sequence has seven slides and fifteen stops. The film plan is 137 seconds. In the web build, use the right and left arrows. The presenter can wait as long as needed. The complete spoken notes and timings are the `cues` alongside each slide in `lib/you_didnt_hide_that.dart`. The excerpts below omit them for the standard templates.

```dart
final deck = Deck(
  title: "Presentor",
  slides: orbitSlides(story, pixels: samples),
);
```

The optional samples are the sixty greys in the ticket mosaic. Each sample has one tile. For the vote, Orbit divides the tiles among the three rings. The puzzle restores their original grey and order. The chart stretches them into bands. The total gathers them in a circle. That circle splits around the two pictures and finally closes around the safe one. Bar length carries the value. Counting tiles would give the number of samples in the image.

### 1. Vote · Orbit opening

```dart
Opening("vote", "Which PowerPoint slide is safe to send?", choices: {
  "Cropped": cropped, "Pixelated": mosaic, "Boxed": covered,
}),
```

The three inputs are pictures. An author could give three ordinary image widgets. This example supplies three views of one ticket so each edit can move later.

### 2. Open the crop, then slide the cover · Custom

```dart
OrbitScene("reveal", "What did you actually send?", _reveal,
  rotating: true, cues: revealCues),
```

The staging in `_reveal` and the ticket widget `_Pass` belong to this talk. The named pictures stay on their original sides. The crop opens downward. The black rectangle moves right. Only the first two digits are shown. The middle pass grows to hand the other two to the audience.

### 3. Match the last two digits · Custom

```dart
OrbitScene("match", "Read the pixels", _match, cues: matchCues),
```

The sixty target squares, ten reference patterns and answer highlights are composed by `_match`. The framework moves named pictures and text and places individual tiles. It has no knowledge of the ticket, typography experiment or answer. The reference row stays still while people read it.

### 4. Count the choices · Orbit chart

```dart
Counts("pairs", "Two digits. Ten choices each.", {
  "Pairs\n10 × 10": 100, "Checks\n10 + 10": 20,
}),
```

### 5. Scale the thought experiment · Orbit number

```dart
Total("sixteen", 160, "16 digits like these.\n10 checks each."),
```

### 6. Give the box a second chance · Orbit comparison

```dart
Change("flatten", "When does the black box work?",
  before: "A shape you can move", after: "Black pixels in a new PNG",
  first: looseCover, last: flatImage),
```

The left image is the partly moved cover from the vote. The right one is a separate PNG. Both illustrations are inputs. The frame, change of scale, split and captions belong to Orbit.

### 7. Check the actual attachment · Orbit points

```dart
Points("send", "Before you hit Send", [
  "Cover every digit.", "Export a flat PNG.",
  "Reopen it. Send only the PNG.",
], picture: flatImage),
```

The template carries the safe picture forward. A segment of the ring takes the colour of each new point.

## What is true

* [Microsoft Support, Crop a picture in Office](https://support.microsoft.com/en-us/office/graphics-visuals/crop-a-picture-in-office). The section on deleting cropped areas says Office keeps those areas in the file by default. An author can remove them. A newly exported picture that contains only the visible area is a different case.
* [UK Information Commissioner’s Office, Disclosing documents to the public securely, pages 35 and 39](https://ico.org.uk/media2/pbwchh24/disclosing-documents-to-the-public-securely-all-1-0-0.pdf#page=35). An editable shape can leave the covered information in a document. [The image guidance on page 39](https://ico.org.uk/media2/pbwchh24/disclosing-documents-to-the-public-securely-all-1-0-0.pdf#page=39) describes complete masking with a solid colour and exporting to a simple image format without layers or edit history. Check the file you actually attach. Other content and metadata can still be sensitive.
* [Hill, Zhou, Saul and Shacham, PETS 2016, pages 403 to 417](https://petsymposium.org/popets/2016/popets-2016-0047.php). Pixelation and blur can leave enough information to read typed text. Their study varied fonts, sizes, grids, offsets and noise. [Bishop Fox’s demonstration](https://bishopfox.com/tools/unredacter) independently illustrates the danger. This exercise is deliberately easier than real screenshots. It uses typed digits in a known typeface and size, perfectly aligned blocks, equal spacing and a clean image. It makes no claim that every pixelated image is readable.
* The fictional number is **2974**. Its four glyphs use the repository’s IBM Plex Sans Italic at 40 pixels, weight 550. Each sits in a 24 by 40 pixel cell. Each displayed square is the rounded mean grey of an 8 by 8 block, with 3 columns and 5 rows per glyph. Four glyphs give 60 squares. The original and the reference strip are rendered independently. The test in `test/ticket_test.dart` checks the averages against the real `assets/pass.png`, checks all ten references against a fresh rendering, and verifies that the entire 96 by 40 digit area of `assets/flat.png` is opaque black. The original pass and its number are intentionally included in the teaching deck. Never distribute a teaching deck like this with a real secret.
* The two hidden positions admit all pairs from 00 to 99. That is 10 × 10 possible strings. Comparing ten candidates independently at each aligned position gives 10 + 10 comparisons. The same idealised count for sixteen positions is 16 × 10 = 160. Without any visible information there are 10¹⁶ possible strings, including those starting with zero. These are counts of possibilities and comparisons. They are neither timings nor a recovery benchmark. The film stays with the two digit example before scaling the count once.

## What still needs work

The visual puzzle needs good contrast and enough screen space. A live presenter can wait for the back row. The silent film has a fixed pause. The simple image descriptions do not give a blind audience an equivalent matching exercise. The layout assumes a widescreen stage. The pixel pattern is a prepared input, and the custom reveal and matching scenes still need code. Orbit only covers these five template types. The other templates are unchanged. No golden images were redrawn. If the example stays, the launcher needs stage goldens for the new talk.
