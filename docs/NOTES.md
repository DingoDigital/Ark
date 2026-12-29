# Notes

How each area works and why. Read the section before changing it.

## Library screens
- `study.dart` is all the screens know (notes, highlights, books). The import
  fills it; until then `sample.dart` does, and the map says so at the foot.
  Remove both when import lands.
- `home.dart`: map, or search in its place; from 840 wide the chapter sits
  beside it. One widget shape for both, so resizing keeps the search.
- `book_map.dart`: shade = notes + highlights (6, 12); strip = share of each
  highlight colour. Always at least six a row, so a phone shows all 66.
- `chapter.dart`: only verses that hold something. Bars are word positions,
  one scale per chapter: the backup doesn't say how long a verse is, so the
  grey track is not the verse's end.
- Not on screen yet, on purpose (nothing there would work): publications,
  tags and bookmarks lists, devices, notebooks, "Send to JW Library".
- `look.dart`: every colour, light and dark. Fonts: Gentium Book Plus for
  notes, Noto Sans for the rest (both OFL, licences in `fonts/`).
