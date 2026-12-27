# Inspect a PowerPoint source

Work on a copy. A `.pptx` is a ZIP archive. List entries first. Use a standard archive tool in an empty scratch folder with safe paths and size limits. Leave embedded programs, macros, links and external data connections closed.

* Read `ppt/presentation.xml` in `p:sldIdLst` order. Resolve each `r:id` in `ppt/_rels/presentation.xml.rels`. Filename numbers can be out of order.
* On each slide, group `a:t` runs by paragraph and shape. Keep table rows and columns. Check the preview for reading order, diagrams and objects hidden behind others. Inspect layouts and masters for inherited labels.
* Resolve each slide's relationships in `ppt/slides/_rels/` relative to the slide. Read the notes body in the related notes slide. Exclude page numbers and placeholders. Distinguish instructions to the speaker from lines to say.
* Match picture embeds to `ppt/media/` through the relationships. Check crops, rotations, alt text and rights. Avoid exposing a cropped part of a private photo.
* Follow chart relationships to `ppt/charts/`. Pair categories with series by point index. Record missing points, axes, units, scales, dates, source and any stacking. Compare cached values with a readable embedded workbook and the preview. Flag disagreements. Never invent values from bar heights.

If the reader cannot open a protected file, ask for a readable copy or an export with notes. Report what is missing.
