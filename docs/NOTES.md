# Notes

How each area works and why. Read the section before changing it.

## State
- `ark.dart` is the one thing screens talk to: opening, saving, backups, sync,
  settings. `study.dart` is what they show, made afresh from the vault after
  each change. `native.dart` is what's asked of the phone or PC; its Android
  side is `tool/MainActivity.kt`, put in place by `tool/native.mjs`.
- After a change everything is looked at again, so it must stay cheap: a part
  that's the same is kept (`_once` in `study.dart`, `_keep` in `passages.dart`).
  A page listens with `Follow` (`follow.dart`), not `ListenableBuilder`: one in
  another tab or under another page waits until it's seen. `ark.counting` tries
  every way of counting on every highlight: only once a tenth of them is new.
- Android: files are chosen and shared by `MainActivity.kt` itself. The plugin's
  chooser greys out .jwpub, renames it to .bin and leaves a readable copy behind.
  `rightName` (`library.dart`) goes by what's in a file when its name doesn't say.
  A file handed to the share menu lies in Ark's own cache until the next one, or
  until Ark starts an hour later.
- `Isolate.run` takes everything its closure can see with it. Call it from a
  small static function, or it fails on the first socket in reach.

## JW Library's format (`lib/jw/`)
- Only `backup.dart` knows it. Schema 16 only; any other is refused with
  "Ark needs an update first". That is on purpose: see ROADBLOCKS 0.
- Works in memory (sqlite3's in-memory file system): nothing readable touches
  the disk. The file's WAL header is set aside for the work and put back.
- A file to restore starts from that device's own last backup and changes
  only what differs, so favourites and bookmarks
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
- Reading a note links them, or shows bubbles (Settings, Notes and writing). They open
  `verse_box.dart`, which sits over the tabs in `home.dart`. The whole chapter
  is laid out from the start and only scrolled into place, so nothing can
  jump: the shape never changes, only the colour of the lines around.

## Screens
- `home.dart`: seven tabs, each its own Navigator, so the side bar stays and
  each keeps its place. A phone shows four and More. `go.dart` is how a screen opens another.
- From 720 wide a side bar (smaller on a phone held sideways), else a bottom
  bar. Bible, Notes and Settings show list and content side by side.
- `passages.dart` is the text of a chapter or an article with its notes. Beside
  the text, the verses after one with many notes go on next to them.
- In an article, a tap on a line shows a small plus; no plus on every line.
- A verse's number writes a note there; "Note on this chapter" goes to its
  very start (no verse). No questions asked.
- `writing.dart`: every editor. Saves by itself (leaving, background, a moment
  after typing). Existing notes open to read; the switch or a tap on the text
  goes to writing.
- Few dialogs: the two that protect ("Whose backup is this?", "Was that on
  purpose?"), all tags, and comparing two versions. In lists the most used tags.
- `bible_looks.dart`: the way into the Bible (`choice bible look`), `ChaptersPage`, and `ColourStrip` for chapters.
- A note beside the text keeps its size and letters when it's opened to edit:
  reading and writing use the same `Sheet`, or the tapped word moves away.
- `drawn` takes out signs no font can draw, `glance` the tick signs in lists.
- `look.dart`: every colour and shape: Lilac (Luca's pick), Plum, Dusk, light
  and dark. Plain text must name its font (`fontFamily`), or Windows uses its
  own. Fonts: Nunito for buttons and words, Gentium Book Plus for reading.
- `olive.dart`: an olive branch on Home's main tile (Luca, 2026-12-30). Sparingly.
- Pictures of every screen: `SHOTS=<folder> flutter test test/shots.dart`.
- `flutter test --total-shards 4 --shard-index <0-3> test/app_test.dart`, all
  four at once, is the quick way through the screens.

## Notes beside the text (`lib/beside.dart`)
- `Beside`: the text is one column without gaps; a note stands at its verse, or
  lower when the one before is in the way, then with its verse's number.
- `Fold`: at most eight lines or so, then an arrow. What's unfolded is only
  remembered while the page is open.
- Read, it's one field: `_field` scrolls both, and the text waits at its end while
  longer notes go on. While a note beside it is written the two come apart
  (`_part`, nothing moves); after Done the note stays put and the text glides back
  beside it (`_join`, `_back`). 40 under the last line, nothing more.
- A title that only repeats the highlighted words (JW Library fills it in by
  itself) isn't shown again under the quotation; one that holds them and more needs
  no quotation (`Echo` in `lib/reading.dart`). Only the look: the title itself stays.
  Writing, a tap on the quotation or "Add a title" opens it, chosen, to type over.
- "The whole screen" is `Go.whole`: a `NotePage` in the same tab without Ark's bar. The note it came from stays open
  under it (`NoteFormState._lent`): Back goes on writing there (`goOn`), the cross closes both.
  Under 480 high everything about the note goes below its words.

## Writing a note without anything moving
- The editor and the reader share size, weight (400), strut, `referred()` for references and
  the look of a ticked line (`citedSpan` in `lib/under.dart`). Change one, change both:
  `test/still_test.dart` measures every word before and after the tap.
- The tap is kept relative to the note, not the screen: the page may still shift.
- Keyboard: `SheetField.didChangeMetrics` corrects the scroll in the same picture as the
  keyboard's step. Don't animate it: that's what made the cursor drift.
- `Headed` folds the page's bar away while a phone's keyboard is up; Passages scrolls by the
  same amount. `toolsUnder`: buttons below on phones unless chosen.
- `Menu` instead of MenuAnchor: Back closes the menu and not the page.
- The format bar is only there while writing (`WhileWriting`); where it's above, its room stays, so no word moves.

## Spelling and grammar (`lib/spell.dart`, `lib/under.dart`)
- `words/english.gz` is made by `tool/words.py` from SCOWL (licence beside it).
- Learned words are in `words.json` on the device, only from the English Bible and
  English publications. Those of his own files are kept sealed on this device (`own words 1`).
- His dictionary is `setting/word:<word>` records, so it syncs.
- An unknown word with a capital is a name: only marked if it's nearly a known one.
- The lines are painted over the editor and are never part of the words.
- Ignored words stay on the device (`choice ignored words`), unlike the dictionary. `sheet.spelling` keeps the editor's own menu
  away when a marked word is right-clicked; a long finger press still gets the editor's.

## Speed while writing
- Nothing may go through a whole note for each letter. `Sheet.rich` is worked out
  when asked for; `Sheet.quiet` tells 0.3 s after the last letter.
- `Passages._keep` uses a drawn row again until something it's made from changes.
- Sync waits until the writing stops (8 s, `docs/SYNC.md`); `Ark.steps` tells how far it is, so
  the pages aren't drawn again for it.

## The icon
- `icon.svg` is a whole scene that runs on past its edges: Android cuts its own
  shape, Windows gets `icons/app.ico` (small sizes come closer to the boat).
  `node tool/icons.mjs` draws them all; the Windows job copies the `.ico` in.

## Floating boxes (`lib/verse_box.dart`, `_open` in `lib/home.dart`)
- The whole chapter or article is in it, opened at the place. That keeps a colour
  behind it; what's around is grey until it's scrolled. Words can be selected.
- A reference tapped in a box opens one on top, a step lower (`BoxPlace.on`); from
  the page it takes the place of them all. Back and Esc close the one in front.
- Marking, notes and bookmarks work in it as on the page (`lib/picking.dart` for both).
- `Cites` (`lib/reading.dart`): the list under a note; open or folded as last left
  anywhere (`Ark.citesOpen`), folded when long until then.
- What was meant is marked by `_Marked`: whole paragraphs, or only the words the
  reference brought along. `Ark.boxScale` (0.75 to 2) sizes box and letters.

## The look (`lib/parts.dart`, `lib/look.dart`)
- After Apple's Notes, with its own flavour: `Group` (rows in one card, a hair
  between), `Sign` (an icon on a tile in a sunset colour), `Tops` (a page's
  buttons on one slip), `Big` (a main page's name), `Porthole` (the boat, where
  nothing is yet). Corners are `Look.bend`. Dialogs by `pop`, sheets by `lift`.
- `On`: the coloured paper things lie on. Pills and tags on it take its colour.

## Linking (`lib/finder.dart`, `lib/reader/seek.dart`)
- **Editing one** (`editRef`, `rewriteRef`): from the menu of a reference or a bubble, in the editor, while reading and on the chips
  below (`Refers` says which sheet they're on). The window opens right at the place (`_reopen`); as long as nothing else is taken
  (`_same`) the reference keeps the way it's written. `_above` is the way up from any place. When a reference takes several
  paragraphs, the first tap narrows it to one, the next ones choose words.
- **Part a, b, c** (`verseParts`, `lib/scripture.dart`): at the strongest pause near the middle (for c: near the thirds): end of a
  sentence, then ; or :, a dash, a new line of poetry, a comma. Too weak, or two about as good: null, all of the verse counts and
  the letter only stays in the name. Chosen words that lie in one sure part give the name its letter.
- **Ways of writing** (`pubsIn`, `lib/reader/quote.dart`): what could be an ordinary sentence must say "page", "chapter" and so on. Try
  a change on real paragraphs, old against new, before believing it.
- **Pages through the year**: the Watchtower of 1951 to 1977 had 32 pages an issue, counted on (1950: 16 until August 1). `yearlyFrom`,
  `issueWith`, `asPrinted`. "w77 9/15 p. 7" means the seventh page of that issue. Awake! and Kingdom Ministry always began with 1.
- A tab is drawn as wide as one by `tabbed` (the engine draws a space). It's kept as `\t` everywhere, also in what JW Library gets.
- `Asked` reads what's typed (kind, date, page, paragraph, words). `Written`
  finds the shortest way to write the place that Ark can read back, so a link
  is only words, also in JW Library. Titles: what's on the device, then the
  lists at the end of each year; two files at a time, jw.org slows down.
- In a study the same window puts it in as words or as a bubble (the last choice stays).
  With the cursor on a written reference, that's what is turned into one.
- A sentence: `Shelf.told` (docs/READER.md). Links to his own files never hold their name (`PubCite.shown` adds it on the device).

## Search (`lib/search.dart`, `lib/kin.dart`, `lib/topics.dart`)
- One engine for notes, Bible, titles and names: an index of words by their stems,
  BM25, plus how many of the words are there, how close and in what order. Passes go
  from strict to loose and stop at the first that finds something; loose ones show six
  at most. Settings has its own (`lib/find_setting.dart`).
- A slip is only guessed at when the word isn't a real one (`realWord`, the speller's
  list). `kin.dart` holds words that mean the same, and older ones.
- Big indexes are made on another thread (`prepare`); pages show results once ready.
- `topics.dart`: stories and subjects with other names and their places. No Bible text.
- `FindPage` holds all of it. Publications: names, titles that are here, and the
  paragraphs of the last 200 articles read (`Shelf.passages`).

## Showing before saving (`_through` in `lib/ark.dart`, `Records.soon`)
- What's being written shows at once, on a copy of the records that's thrown away
  after. The real ones change only when the disk has it. If that fails the words stay
  on the screen, and Ark says they aren't saved.

## Menus (`lib/options.dart`)
- One look for all: `showOptions` with `Opt`s. `Held` opens it at a right click or a held
  finger; `noteOptions`, `leafOptions`, `pubOptions` and `citeOptions` say what's in it.
- Words that are chosen: every `TextField` gets `contextMenuBuilder: wordMenu`, a
  `SelectionArea` gets `areaMenu`, the editor its own list in `SheetField`.
- `openJot` is a small note over anything; a plain note in a study is a `pin` with the
  note's id (an older Ark says it isn't there yet, and keeps it).

## Movement (`lib/motion.dart`)
- `Grow`: a note goes to the whole window out of where it stood (`Grow.leave` first).
- No blur, nothing see-through that stays, no clipping of cards. At rest no
  frame is drawn: `test/rest_test.dart` looks at every page. `Give`, `Swap` and
  `Segments` only make something when touched.
- `Morph`: when one thing takes the place of another of a different size, what's
  around it glides along.
- Only where it answers something: a highlight is drawn, a note unfolds, the
  next chapter comes from its side, a tab fades in, the verse box grows. Once
  at the start: the olive branch, and the boat on the first screen (`boat.dart`).
- Short (under 250 ms, drawings aside), never looping. `still()` before each:
  Settings, Appearance, Movement, or the device's own setting turns it all off.
- `flutter test test/shots.dart --name mark-phone` shows highlighting step by step.

## Folders, sticky notes (`lib/notes.dart`)
- A page's `section` is its folder; "Talks/Public talks" is a folder in a
  folder; an empty one is kept as a `folder` record. After Apple Notes: boxes on
  a phone, a list at the side from 1060 wide.
- A sticky note is a page with `sticky`: colour, short, ticked off in the list. It opens
  over the page (`pop(under: true)`), not over all of Ark: the floating boxes come on
  top of it, and `Go` is there for its references.
- Kinds (All, Pages, JW notes, Bible) are a switch; tags are outlined with #.

## Parts of a study (`lib/inside.dart`, `lib/bubble.dart`, `lib/player.dart`)
- Pictures, tables, studies in studies, recordings and bubbles (a verse or a
  publication) are each one piece in `rich`. In a note one that is dragged drops between words
  or on a line of its own.
- Free on the page (`lib/loose.dart`, `packages/flutter_quill`): `Placed` stands before
  the first letter of a paragraph, takes no room there, and says how far from that
  paragraph's top and the column's left it lies. It goes along with its paragraph.
  `RenderFlowStage` lays out the pieces, then the words around them (`flow.dart`),
  then puts the pieces where the words made room. Reading and writing use the same.
- Dragging: the mouse at once, a finger after holding, or at once when it's chosen.
  While held it's exactly under the finger; let go, nothing moves. A width is a share of
  the column. Notes (`Sheet.home` empty) don't have this: JW Library couldn't show it.
- `PageControl` keeps typing and deleting from touching what lies free: the cursor steps
  over it, and joined paragraphs keep both their pieces. Only its own button, Delete
  when it's chosen, or emptying the page takes it out.
- Ark before 0.13.4 shows "Made with a newer Ark" there and keeps it.
- A pin (`Pin`) stands among the words like a bubble and holds only a sticky note's id.
  A new note is pinned when it's first kept. Deleted, its pin is faint while writing
  and unseen while reading. Ark before 0.12 doesn't know pins and drops them from a
  study that's changed there.
- "Study" is the name on screen since 0.7.0 (his pick; before: page, then scroll). In
  the data it's still `page`, a part of one still `scroll`: never rename those.
- A recording's wave is kept with it; drag along it to seek.

## Backups and history (`lib/copies.dart`, `lib/history.dart`)
- Once a day the whole vault is written anew into a sealed `ark-<day>.arkcopy`,
  opened again and compared. 7 daily, 4 weekly, 6 monthly. On Windows also to a
  folder of his, with the pictures.
- Going back never erases: `Records.asOf` rebuilds a day from the changes, and what's
  chosen is written as new changes, so it can be undone and syncs like the rest.
  What was made since stays unless ticked.
- An opened backup gets a new device name, and the old vault is moved aside.

## JW Library's folder on Windows (`lib/jw/folder.dart`)
- Reads `userData.db` and its log as bytes, twice, until both are the same; works
  the log in in memory. Never opens the database in place, never writes there.
- Every 15 minutes (or as chosen) and when Ark comes to the front. It only offers;
  taking in is a tap, and goes through the same `takeIn` as a backup.
- "Test it" in Settings makes a report of sizes and counts, no words. Without notes it names
  the folders there are (`jwLook`). Where the JW Library of 2027 keeps them isn't known yet.

## Keys, window, files (`lib/desktop.dart`, `lib/window.dart`)
- Ark's keys are heard after the page had its turn; those with Alt before it.
- The window's place is in `window.json` beside the vault.
- The title bar is Ark's (`lib/title_bar.dart`). `tool/titlebar.mjs` changes the made
  Windows project: the bar still counts as one for Windows, which does the dragging,
  snapping and resizing. Height and button width stand in both files. The build
  asks Windows what it sees there. The boat sails while something syncs.

## Updates (`lib/update.dart`)
- A download goes on where it stopped (Range), waits longer each time, and is
  checked against GitHub's SHA-256 before it's handed over; on Android also its name,
  version and signer (`tool/MainActivity.kt`). At most one file is kept, and none
  once it's in (`_tidy`, `Replaced`).
- A newer one shows as an arrow on Settings.
- Looks at the Releases page at every start, when Ark comes back to the front (20 minutes apart), and every five hours. Android asks the person; on Windows the
  installer (`tool/windows.iss`) runs silently, waits for Ark to close, and opens the new one.
  Its window is drawn in `[Code]` over `tool/setup-*.png`; the boat is the progress.
  The portable .zip (no `unins000.exe` beside it) only says there's a newer one.

## Questions (`lib/questions.dart`)
- Empty gives way to words, and two notes always both stay (`keepBoth`): neither
  is asked. What's left is shown on its real page, one button a device.
- Two devices with another bookmark in the same place: asked there too. Until
  then the main device's stays.

## Audio (`lib/sound.dart`, `lib/audio.dart`)
- Files lie sealed in the vault, on this device; the title and length travel. The sound only when he
  puts it in the cloud (`clouds.dart`, docs/SYNC.md); played elsewhere it's fetched then. 64 kbit AAC, 29 MB an hour. `Whereabouts`
  says whether it's here, in the cloud or only on another device; nothing plays or drags that isn't here. While recording, Android shows a notice and keeps going
  (`RecordingService`). What was recorded before a crash is put in the list
  (`_rescue`): each has a file of its own, so a new one never lands on it.

### Recording, and words from speech
- **The microphone gives the sound itself** (16 bits, 44100 a second). `Tape` hands each piece to `packages/sound_code` (AAC by Android, iOS or
  Windows: MediaCodec, ExtAudioFile, Media Foundation) and to `Ear`. The file is ADTS: readable up to wherever it stops, so a recording Ark was
  closed in the middle of is whole (`Ark.rescue`). `lib/m4a.dart` puts it into an .m4a at the end, without touching the sound. Where a device can't do that, `record` makes the file as before, without words.
- **Its id is known from the start**: a study holds the recording from the first second (`PageEditor._record`, `ClipCard._live`).
- **The small window** (`TapeBox`) is over every page but the Audio tab, the full recorder and a talk (`Tape.full` counts those).
- **Words** (`lib/ears.dart`): sherpa-onnx with Kroko (English, writes capitals and signs) and WeSpeaker for the voices, on a thread of its own.
  100 MB, fetched once when asked for, checked by size and SHA-256; nothing is sent. At each pause the stream is made afresh, from just after the last word: its times start over otherwise.
  Measured here: an hour takes about three minutes on one core; about 7 words in 100 are wrong in a clear reading, names more often. What voices sound like isn't kept.
- **Kept** (`lib/said.dart`) in the recording's own record: one field per paragraph (`said <when it begins>`: who, words, times) and per name (`voice <n>`), so changing a word sends a paragraph, not the hour. They go to the other devices like notes do, encrypted; the sound doesn't, unless asked.
- `lib/scribe.dart`: writes down what's there already, one after the other, waits while a recording is made or Ark isn't on the screen; and cuts (a new recording, the old one stays).
- `integration_test/sound_test.dart` tries all of it on a real Android, Windows and iPhone: run Build by hand with "sound" ticked. `test/ears_test.dart` runs the real thing on Linux if `EARS`, `EARS_LIB` and `EARS_WAV` say where it lies.
- Not there, unlike Google's Recorder: links for others, Google Docs, video clips, telling music from speech, other languages than English.

## Giving a talk (`lib/talk.dart`, `lib/times.dart`)
- `timeOf` reads a time at the end of a line; a clock time or a verse isn't one. Headings, and bold or short lines with a time,
  are the points. What's set on the page (`talk …` choices) stays on the device.
- A choice can only be read once it's written: wait for `ark.choose` before drawing again.
- **The same words stay in front** (`lib/spot.dart`): the place is a point, a paragraph and words, not a number of dots. Turning, letters, a window
  dragged, going on and changing the study all go by it; the meeting page uses it too.
- **What lies over a talk** (`lib/podium.dart`): a verse box takes the talk's letters and colours. While a box, a sheet or a picture is open
  (`_front` looks through every navigator) the page doesn't move by itself, and a remote's key closes that first. Messages float above the clock: the talk has its own `ScaffoldMessenger`.
- The point he goes to himself is the one (`_chosen`) till he scrolls; where everything is in sight the page keys go from point to point.
- `talk now <id>` is where it stopped, `talk last` which talk stopped against his will (Home offers it, `TalkWaiting`). `talk times <id>` keeps the last ten, each
  talk once (`at` is when it was begun). Finish changes nothing until "Once more" or "Done"; gone on with, it's recorded on, as soon as the last
  recording is put away (`_recordOn`, `_putAway`).
- A heading whose smaller headings share its minutes has none itself (`Point.holds`); what they leave over stays its own.
- Times set in the talk go by the heading's words, and by its place if those were changed (`setFor`).
- The points' sheet (`lib/points.dart`) reads the study again before it changes it: words from another device are never written over.
- When it opens, what it cites is fetched, and what isn't there is said before it begins (`_ready`).
- "A talk (30 min)" above points that add up to 30 is the whole, not a point.
- `lib/points.dart`: the points of a study, to drag, take out or go to. A point takes what stands under it along.

## Getting an outline in (`lib/pasted.dart`)
- Pasting reads the HTML of Word, Google Docs and pages: headings, lists, tables, bold and marks stay, letters, sizes and colours don't. Plain words:
  signs and numbers become lists, and lines broken by a PDF are whole again. Ordinary notes get a table as lines.
- "Make a study of it" on a file of his own (`studyOf`). The file's name never becomes the title: a study goes to the other devices.
- A numbered list stays a list only where it would count the same here (`countedRight`); otherwise its numbers are words.
- "Make a copy" (`copyStudy` in `lib/options.dart`) is for giving it again: sticky notes (pinned, in a box or lying free) and studies inside it are copied too, with ids of their own.
- A Word file's lists are read from `numbering.xml` (`_docx`): `ark-n` and `ark-step` on its items become `Block.count` and `Block.step`. The pieces of text stay as many as they were: highlights go by their number.
- **Numbers count in two places**: `Numbers` in `lib/rich.dart` and the editor (`_buildChildren` in `packages/flutter_quill`). Dots further in under "1." don't end the count. `Rich.on` knows the two older ways, so nothing kept changes by itself.

## Settings (`lib/settings.dart`, `lib/find_setting.dart`)
- `Room` is the list of pages. A new setting gets a line in `settings`, with other
  words for it: `test/settings_test.dart` looks each one up and checks it's there.
- Opened from another tab it starts at its first page (`home()`).

## Evening and screen (`lib/evening.dart`, `lib/awake.dart`)
- The sun is reckoned from the main city of the time zone (`lib/zones.dart`) or one
  that's chosen. Ark never asks where the device is. Choices stay on the device.
- The light fades over 90 minutes before sunset and 45 after sunrise, on a light Ark
  only. It's one coloured rectangle multiplied over the app: no second picture of it.
- `KeepsAwake`: pages to read or write hold the screen on, till nothing was touched for
  10 minutes (Reading). A talk: 30 minutes, and 2 hours more than it takes once the clock runs (`long`).

## Battery (`lib/reader/hands.dart`)
He may ask for as much as he likes; nothing is refused, and he needn't know what's heavy.
- `Hands`: two things at a time, in order; what somebody waits for goes first and gets a place of its own. With the battery
  saver on one at a time, with as long a rest after each. In a pocket nothing new is begun. The shelf has one, recordings another.
  A job in it never waits for another one in the same `Hands`: that's for ever.
- What was asked for is remembered (`look into`, `bibles wanted`, `cloud down`, `cloud up`) and comes by itself: after a lost
  connection less and less often, and after Ark was closed. What can't work (no room, damaged) isn't tried for ever.
- The words of his own files are kept too (`own words 1`), sealed and only there, so a start doesn't read every PDF anew. Another number
  when they're read in another way.
- A list like that lives in memory and is written from there: read, changed and written back, two at once lose one.
- Nothing ticks that isn't seen: no timer by the minute away from the screen, no redrawing for what hasn't changed (`Player.what`).
- Pictures on a page go in `Near` (`lib/near.dart`): made while within a screen of being seen, let go further off, and not opened for
  flying past. `Lately` holds the last opened by size. Never ask for a picture (or any `Future`) while drawing: each letter would open all.
- Lists that can be long: `NarrowRows`, rows or `cards`, so only what's seen is made. `Narrow` makes everything in it.
- With a key, over 100 KB: `beside` (`lib/vault/keys.dart`), off the screen's thread. Naming a file is work with a key as well.
- `Study.from` after one change looks only at what changed; a highlight touches just the note on it. Measured with 7,000 notes and
  20,000 highlights. Something new in it gets a stamp, not a walk over everything.
- The search in Notes keeps its last index until three seconds after the writing stopped; what it found shows what it says now.
- A long list of this device's own is kept one each (`vault.locals`): nothing written ever goes, so a whole list for each that's added grows
  with the square.
- New work in bulk goes through `hands`; a new timer gets a line in `test/idle_test.dart`. What's measured: `MEASURE=1 flutter test
  --plain-name measure test/modest_test.dart`.

## Browse (`lib/browse.dart`)
- Reads the last backup of each JW Library: favourites and files. Its pictures are only
  in memory, while Files is open.
- A typed answer that's only 1 or 0 is a ticked box (`Answer.tick`): not shown or counted
  here, otherwise treated like any other.
- Publications without a name (`hasName`) are only here, known by their articles.
  Shown, not changed. Playlists, typed answers and bookmarks come from the vault,
  all devices.

## Playlists (`lib/jw/lists.dart`)
- `list/<name>` holds the order, `listed/<name>|<print>` an item, `media/<hash>` a
  picture or file. An item has no id of its own in JW Library, so its print is made
  from what it is: label, what it plays, how it's cut. A renamed item is thus a new
  one and the old one gone.
- Columns are carried as they come. Added on two devices: both stay. Removed on one:
  gone everywhere. The later order wins; nothing is asked.
- Files go through the mailbox in pieces of 700 KB, each a file of the vault. Over
  40 MB one, or 200 MB together, they stay where they are, and Browse says so.
- An item whose file isn't here yet is left out of a file to restore and comes with
  the next. What was handed over is remembered, so that's no deletion.
- `lib/playlist.dart` opens an item: a picture of his own large; what's on jw.org by
  its share link (`PlaylistItem.link`), in the browser. Ark doesn't play video.
- `listsWrong` proves the new file: same items, same order, same details.

## Typed answers (`lib/answer.dart`)
- A record `answer/<place> <box>`, with `place` and `text`. In an article the box
  is a block of its own (`BlockKind.answer`), changed in place.
- Two different ones are a question. If one holds all of the other, the longer
  stays. "Both" puts them under each other in the one box.
- `_prove` refuses a file in which an answer Ark never knew would be lost.

## Settings
- Thought through five times: by what someone wants to do, not by how it works;
  what's most used first; one place per question (letters in Reading, menus in
  Appearance, everything about space in Downloads); a preview beside what
  changes the look; each group says in a line what's in it. No number on it.

## Speed on desktop
- Highlights were repainted with all the text on every frame. Each passage is a
  `RepaintBoundary` now, and Windows is asked for the fast graphics card.

## The installer (`tool/windows.iss`)
- The wizard's own buttons are parked outside the window, never hidden: a silent update
  presses them, and by hand Ark presses "Next" itself. It must go on in all three ways:
  silent, by hand, and by hand while Ark is open (the build tries each).
- To try it without Windows: Inno Setup from the NuGet package `Tools.InnoSetup`, under wine.

## Out of Ark (`lib/out/`)
- `give` turns a note or study into plain lines (`Given`); `words.dart` and `pdf.dart` make files of those.
  Sticky notes and links to other studies stay out of a shared page.
- `everything.dart` takes it all out: a page each, folders like his, pictures and sound beside them, `index.html`
  in front. Publications by reference only. On Android a .zip is made in Ark's own folder first
  (`taking-out.zip`, not encrypted): deleted afterwards, when stopped, and at the next start.

## Is everything safe? (`lib/safe.dart`)
- `Safe.of` works it all out from what Ark knows. A device was last heard from by its daily check letter
  (`by`, `at`; older Arks pass over them) or its last change. Home speaks up after 14 days for a device, 21 for a
  JW Library, 3 for the backup; "Later" is a week.
- `Copies.prove` opens the newest backup with the key, beside the screen, and compares every change in it. Once a
  week, and when the page opens. One that isn't right is made again.

## Moving a note (`placeNote` in `lib/finder.dart`)
- The link window, down to the words. The note's new highlight is made with it. In a restore file the moved note
  hangs on that highlight (`lib/jw/backup.dart`): this is why the format is 14.

## Without movement
- An `AnimatedSize` with no time at all trips over itself: use `grows`, not `takes`, for its duration.

## Daily reading (`lib/daily.dart`, `lib/daily_page.dart`)
- Two kinds of `setting`: `reading` is the plan, `read 2027-01-31` a day with a field for each
  chapter. Two devices on one day add up. The first file works everything out and draws nothing.
- By minutes, by chapters or until a date. A missed day moves the plan on; it never piles up.
- A date to finish by that has passed spreads the rest again, not all of it on today.

### For the midweek meeting, and the reminder
- `Plan.meeting` is the evening of the meeting (1 is Monday). The rest of the plan stays underneath and comes back when it's
  switched off. The chapters come from the workbook's weeks (`Shelf.readings`), kept as `setting/meetings`, so another device has
  them without a connection. After the meeting the next week's chapters start.
- Reminders (`lib/reminder.dart`) are set 14 days ahead, only for days with something open, and set again after each change. So a
  phone that wasn't opened doesn't know what was read elsewhere. With Ark locked the chapters aren't named.
- Android: `Reminders` in `MainActivity.kt` keeps the list and has only the next one set. Windows: `lib/toasts.dart`. iPhone:
  `docs/IPHONE.md`.

## What stays still
- **Whole screen** (`lib/steady.dart`): what lies under a page that covers everything, and the
  tabs that aren't shown, keep their size and aren't laid out or painted. The note grows out
  of its place as a picture of itself.
- `home.dart` keeps each tab's navigator (`_pages`): a navigator that's given a new widget
  draws every page in it anew.
- `Study.from` a save only looks at the note that changed (`test/quick_test.dart`).
- Long lists are made row by row (`NarrowRows`); the search keeps what it found until the words,
  the filter or the notes change.
- A page read and the same page edited are pixel for pixel alike (`test/same_test.dart`): a change
  to one goes in the other. So Ark's notes don't follow the phone's bold-text setting.
- Nothing is cut off: titles sit in `Whole`, choices in `Segments` have one size. Look at the
  `small` pictures (360 wide, letters x1.35) after changing a screen.

## Two halves (`lib/twin.dart`)
- Reading is always left, writing right, from wherever it's opened (`_read`, `_edit` in `home.dart`). The second half has a navigator of its own.
- **Ark's own bar leads both**: Bible and Library go to the reading half, Notes to the writing half (`_go`); a thin outline marks what the other half has. No switch of its own in a half (Luca, 2027-01-01).
- Only from `Halves.room` wide; narrower it waits, and is there again. Back goes in the half that was touched last.
- What's dragged or put in from the reading half lands at the cursor of the study beside it (`putBeside`).

## Catching a thought (`lib/catching.dart`)
- Lands as a study in the folder `Inbox`: an ordinary folder, so sorting is moving. Home says how many.
- The box stands over the lock and shows nothing that's in Ark; the lock asks for no finger while it's there. Left halfway, it's kept.
- Android: `askedIn` in `tool/MainActivity.kt` (words, pictures, and the three of `res/xml/shortcuts.xml`, made by `tool/native.mjs`). Shared files still go to the library. Afterwards back to the other app.
- Windows: `tool/titlebar.mjs` has the window ask for Ctrl+Alt+A (WM_APP + 7), which calls `quick`. `Pane.small` makes Ark's own window little and puts it on top, `Unmoved` keeps the page under it at its old size, `Pane.large` puts everything back. Ark has to be running. Checked by `integration_test/window_test.dart`.
- Not on iPhone yet: its share menu needs a part of its own.

## Taken along (`lib/along.dart`)
- The button in a note or study (`AlongButton`) closes its page and opens the very same editor in a window over all of Ark (`Home._take`), with the cursor where it was. Never by itself (Luca, 2027-01-01).
- Dragged by its strip, sized by the corner at the top left (kept as `along`), made small with the arrow: a pill, with the editor alive behind it. Chosen in a list or link meanwhile, it comes to the front (`Go.front`) and isn't opened twice.
- `Afloat` tells an editor it's one of these. With the keyboard of a phone up it leaves out its bar and tags (`Afloat.snug`).
- The mark bar's bubble goes straight into it, as with two halves (`putBeside`).

## What moves
Only what a finger just did, shown as it happens (Luca, 2027-01-01), a third to half a second, drawn by a painter so nothing else is built again, and nothing of it with Movement off (`still`).
- `Strokes` (reading.dart): new, another colour and gone are the same pen going along the words.
- `Tick` (motion.dart): at rest it's an icon. What's ticked is often drawn by another element afterwards, so `Tick.by(f, id)` says which one it was.
- `fly` (flight.dart): from where the finger came down (`lastDown`) to the bubble in the study, which stays unseen until it lands (`Lands`).
- See it in frames: `moves` in `test/shots.dart`.

## Notes in a study, and patterns
- `Pin` is the link, `NotePart` ("inside") all of it on a line of its own. An older Ark shows that as "Made with a newer Ark" and keeps it. Chosen when it's put in (`notes opened`), changed with the small arrows on it while writing. Both show the note as it is now; points of a sticky note are ticked right there. Shared pages leave both out, as before.
- A pattern is a setting of its own, `setting/pattern:<id>` with `name`, `rich`, `on`, so it syncs and older versions pass over it. The row is there until something is written (`_asGiven`); a pattern that was only looked at isn't kept.

## The page with the key
- Settings, Security, Recovery key: print or save as a PDF (`lib/out/sheet.dart`). The code holds `ark-key:` and the key. `ScanCode.onKey` takes it: on a new phone in the same place as another device's code, and wherever the key is typed.
- On Windows it's printed from the PDF program, so the file lies in the temporary folder: gone after ten minutes, or at the next start (`Native.tidy`).

## Questions to look up
- `list: ask` and `list: asked` on a line; its answer is what stands under it, up to an empty line, a heading or the next question. Enter after a question gives a plain line. An older Ark shows a tick there and keeps it.
- No sign goes into the plain words, so JW Library and older versions see the line as it is, and changing its words there keeps the question (`Rich._line`).

## Preparing a meeting
- At the meeting the numbers along the bottom go to a question (coloured: something is written there), and a tap on a question shows its paragraph with the highlights.
- `Part.of` takes the article apart: in the workbook every heading with a number, in a study article every question with its paragraphs, and the box at the end. Songs and the words at the start and the end aren't parts.
- What he types are JW Library's own boxes (`AnswerBox`) and ordinary notes at the paragraph, so it all goes back to JW Library. Without the article (no connection) what he wrote is shown by itself (`_written`); on its day Home fetches it. Ticks are `setting/prep:<document>` (a field for each part, and `all`), the days `setting/meeting days` (`mid`, `end`); without a day set, the one of the reading plan counts.

## A locked folder
- `folder/<path>` has `locked`, so it's locked on every device (a folder in it too). Which are open now is only known here (`Ark._opened`), and ends when another folder or tab is opened, or after "lock after" away.
- `Study.pages` never holds what's in one, open or not: lists, search, Home and taking everything out need no check of their own. `Study.kept` is what's in an open one, `Study.closed` in a closed one. `Study.page(id)` only knows the first two, so **null can mean locked**: ask `ark.hides(record)` before treating it as gone or new (a link, a pin, `go.page`).
- `Shut` covers an editor whose folder closed, with what was typed still under it.
- It hides, it doesn't encrypt apart: everything in Ark is encrypted on the disk with the same key already.

## Going back (`lib/backing.dart`)
- Android's swipe asks every page there is, also those under a window of another navigator. Only the
  page `_backing` in `home.dart` names takes it; otherwise it's an ordinary back, which closes what's on
  top. A small bar that back should close first is wrapped in `Shuts`.
- A tap beside a window (`pop`, `lift` in `motion.dart`) closes it, whatever steps it has.
