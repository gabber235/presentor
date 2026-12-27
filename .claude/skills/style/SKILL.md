---
name: style
description: Choose or change Presentor colours, background, layout and typography, or check a slide against the house style.
---

# Style a talk

Keep the existing look unless asked to change it. With `presentor run`, select the talk and open **Style**. Compare **This talk**, **Title**, **Content** and **Chart** in light and dark. Let the presenter choose. Save updates the selected talk if it has a style override, otherwise the folder.

Set `presentor.style` in the root `pubspec.yaml` or override just the keys for one talk beside its `deck` entry. Run `presentor generate`. Keep `colors: talkColors` and `background: talkBackground` on the deck. Never edit `lib/style.g.dart`.

For custom colours and fonts see [palette.md](palette.md). For layout and drawing see the [slide design system](https://github.com/gabber235/presentor/blob/main/doc/guide.md#slide-design-system).

## Check the picture

* Centre what matters now. Move it aside when something joins it. Give one change the audience's attention. Dim earlier motion.
* Start motion on the click. Let the audience read in peace.
* Show the idea. Keep labels and units. Put the explanation in spoken notes.
* Use the theme's type and colours. Check contrast on cards and paper. Use real logo files. Avoid pill labels.
* For fixed coordinates keep the 1.0 deck default, `designSize: const Size(1920, 1080)`. With `designSize: null` test the live window at several sizes. A preview alone cannot tell you how that will fit.

Use `presentor` for the visual checks.
