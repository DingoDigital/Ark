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

## Formatted notes (`lib/rich.dart`)
- A note has three texts: `text` (plain, what JW Library gets), `rich` (the
  formatted one, Quill's list of pieces) and `before` (the version that lost).
  Ark writes `rich` and `text` together.
- When `text` no longer matches `rich`, JW Library changed it. `Rich.on` pairs
  the lines by likeness and works the new words in; unchanged words keep their
  style. The result always reads exactly as `text`: JW Library's words win.
  `test/rich_test.dart` proves it with 2,000 random changes.
- `rich`, `before`, `tint` (a colour without a highlight), `moved` and `resized` never go
  into a backup. `moved` is what lets the export change a note's place.

## Scriptures (`lib/scripture.dart`)
- `citesIn` finds every citation: the name, JW Library's short form and the
  publications' ("Gen."), any case, ranges, lists, and ";" within a book.
  "am 5:30" and "is 1:15" aren't Amos and Isaiah.
- Reading a note links them, or shows bubbles (Settings, Editor). They open
  `verse_box.dart`, which sits over the tabs in `home.dart`. The whole chapter
  is laid out from the start and only scrolled into place, so nothing can
  jump: the shape never changes, only the colour of the lines around.

## Screens
- `home.dart`: five tabs, each its own Navigator, so the side bar stays and
  each keeps its place. `go.dart` is how a screen opens another.
- From 720 wide a side bar (smaller on a phone held sideways), else a bottom
  bar. Bible, Notes and Settings show list and content side by side.
- `passages.dart` is the text of a chapter or an article with its notes. Beside
  the text, the verses after one with many notes go on next to them.
- A verse's number writes a note there; "Note on this chapter" goes to its
  very start (no verse). No questions asked.
- `writing.dart`: every editor. Saves by itself (leaving, background, a moment
  after typing). Existing notes open to read; the switch or a tap on the text
  goes to writing.
- No dialogs, except the two that protect: "Whose backup is this?" and "Was
  that on purpose?". Never a list of all tags: the most used, and typing.
- `look.dart`: every colour and shape: Lilac (Luca's pick), Plum, Dusk, light
  and dark. Plain text must name its font (`fontFamily`), or Windows uses its
  own. Fonts: Nunito for buttons and words, Gentium Book Plus for reading.
- `rainbow.dart`: Ark's sign, in the highlighter's six colours. Sparingly.
- Pictures of every screen: `SHOTS=<folder> flutter test test/shots.dart`.
- `flutter test --total-shards 4 --shard-index <0-3> test/app_test.dart`, all
  four at once, is the quick way through the screens.

## The icon
- `icon.svg` is a whole scene that runs on past its edges: Android cuts its own
  shape, Windows gets `icons/app.ico` (small sizes come closer to the boat).
  `node tool/icons.mjs` draws them all; the Windows job copies the `.ico` in.

## Movement (`lib/motion.dart`)
- Only where it answers something: a highlight is drawn, a note unfolds, the
  next chapter comes from its side, a tab fades in, the verse box grows. Once
  at the start: the rainbow, and the boat on the first screen (`boat.dart`).
- Short (under 250 ms, drawings aside), never looping. `still()` before each:
  Settings, Look, Movement, or the device's own setting turns it all off.
- `flutter test test/shots.dart --name mark-phone` shows highlighting step by step.
