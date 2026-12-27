# Inspect the source

A `.pptx` is a ZIP archive. List its entries. Extract with path and size limits into an empty folder. Leave macros, programs and external connections closed. For protected files request a readable copy with notes.

* Follow `p:sldIdLst` in `ppt/presentation.xml` through `ppt/_rels/presentation.xml.rels`. Previews such as `soffice --headless --convert-to pdf talk.pptx` can skip hidden slides (`p:sld show="0"`). Match by content.
* Group `a:t` by shape and paragraph. Preserve table cells. Check reading order, layers, layouts and masters.
* Resolve `ppt/slides/_rels/` targets relative to each slide. Read the notes body. Ignore page numbers and placeholder prompts. Separate speech from directions.
* Match picture embeds to `ppt/media/`. Check rights, rotation and alt text. The file retains hidden pixels. Crop the file itself by `a:srcRect` (100000 is a full side, so `t="10000"` cuts the top 10%). Put cleared copies in the talk's `assets/`. Register them and load by package name as in **Add a picture** in the `presentor` recipes.
* In `ppt/charts/` pair categories and series by point index. Check units, axes, dates, scales and stacking. Compare cached values with the preview and any embedded workbook. Flag discrepancies. Never estimate from heights. Keep missing points as `null` in `ChartSlide.lines`. Draw grouped bars by hand (see `doc/charts.md`).
* For a `font` finding from `deck check`, bundle a font and set `fontFamilyFallback` to include `packages/<talk>/<family>` (see `style`, `palette.md`). Inspect pictures for missing emoji and signs too. Lint skips them.
