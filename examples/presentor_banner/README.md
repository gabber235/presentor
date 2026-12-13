# Presentor banner

The animated banner at the top of the repository README, made with Presentor itself: one 1280 by 320 slide that plays a seamless loop of about 23 seconds.

1. The ball hops across the name and back into the icon.
2. A wave from the ball changes the theme; every letter and tagline word flips into it as the wave passes.
3. The text steps aside and floats while the mark's parts bloom into the room it left.
4. Another theme.
5. The icon acts as a dealer: it swallows the letters one by one, puffs up, winds up and deals them back to their places, then bows.
6. Back to the first theme, where the loop started.

The light film cycles the sky, ocean and ember light palettes, the dark film their dark ones.

```sh
presentor run presentor_banner                     # play it in the launcher
examples/presentor_banner/tool/render.sh           # film both themes into assets/readme/banner-*.webp
```

- `lib/timeline.dart`: the whole loop as a pure function of time, so the last frame leads into the first
- `lib/banner_view.dart`: the looks, the layout measured from the fonts, and the view that draws a frame
- `lib/presentor_banner.dart`: the deck, whose stages move the time along
