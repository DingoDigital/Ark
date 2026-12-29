# Notes

How each area works and why. Read the section before changing it.

## State
- `ark.dart` is the one thing screens talk to: opening, saving, backups, sync,
  settings. `study.dart` is what they show, made afresh from the vault after
  each change. `native.dart` is what's asked of the phone or PC; its Android
  side is `tool/MainActivity.kt`, put in place by `tool/native.mjs`.
- `Isolate.run` takes everything its closure can see with it. Call it from a
  small static function, or it fails on the first socket in reach.

## JW Library's format (`lib/jw/`)
- Only `backup.dart` knows it. Schema 16 only; any other is refused with
  "Ark needs an update first". That is on purpose: see ROADBLOCKS 0.
- Works in memory (sqlite3's in-memory file system): nothing readable touches
  the disk. The file's WAL header is set aside for the work and put back.
- A file to restore starts from that device's own last backup and changes
  only what differs, so playlists, favourites, bookmarks and typed answers
  come through untouched. `_prove` then reads the new file and refuses it if
  anything is missing or moved.
- `test/jw/made_up.dart` makes backups with the oddities of real ones.

## Screens
- `home.dart`: Library, Pages, Backups. From 840 wide: a rail, and the chapter
  beside the map. The body keeps its state when the window is resized.
- `book_map.dart`: shade = notes + highlights (6, 12); strip = share of each
  highlight colour. Always at least six a row, so a phone shows all 66.
- `chapter.dart`: with the Bible text, every verse; without, only verses that
  hold something, with highlights as bars at their word positions.
- `editor.dart`: saves by itself (leaving, background, 8 s after typing).
- `pages.dart`: plain text with `#`, `-`, `[ ]`, `**`, `*`, shown as it's
  written. A verse named in a page links both ways.
- `look.dart`: every colour, light and dark. Fonts: Gentium Book Plus for
  notes, Noto Sans for the rest (both OFL, licences in `fonts/`).
- Pictures of every screen: `SHOTS=<folder> flutter test test/shots.dart`.
  There's no web version to look at any more (files, sqlite).
