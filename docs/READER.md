# Reading inside Ark

What was found on 2026-12-29, and what was built.

## Where the text comes from
- jw.org's public download list gives official links:
  `b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS` (`pub=nwt&fileformat=EPUB`,
  or `pub=w&issue=202601`).
- Its terms: downloads for personal use are fine; an app may not carry the
  text or put it on a server; free, non-commercial apps that download EPUB,
  PDF, MP3 or MP4 files from the public pages are allowed.
- So: each device downloads for itself. Never in the repo, the app or the
  mailbox. What Ark downloads is the plain EPUB, and since 2026-12-30
  the `.jwpub` where there's no EPUB. Luca decided that, knowing that the terms
  name EPUB, PDF, MP3 and MP4 and say nothing about `.jwpub`.
- JW Library's own downloads can't be read on Android (private to it).

## The Bible (built: `lib/reader/bible.dart`)
- NWT 2013, English, 16 MB once; 1.3 MB is kept. No setup, the same on every
  device. 66 books, 1,189 chapters, 31,078 verses, checked by
  `ARK_BIBLE=1 flutter test test/reader`.
- File `1001061105 + book - 1`, `-split<chapter>` from chapter 2; each verse
  starts at `id="chapterN_verseN"`. Some first verses aren't there (John 8
  begins at 12).
- The Study Edition is only offered as `.jwpub`: its study notes open in JW
  Library by link.

## Highlights on the words (`lib/reader/words.dart`)
A highlight is "words 3 to 9". How JW Library counts words isn't written down,
so `Count` knows 16 ways (dashes, apostrophes, footnote signs, the verse's
number) and `Count.best` takes the one under which the most highlights fit.
Proven by his screenshot of 2026-12-31 (six highlights in one paragraph): "1:6" is one word, "1:3, 4" is three.
Not proven either way: "144,000" (counted as three) and "5:3-5" (one). `lib/proof.dart` shows it on his own data:
JW Library titles a note with the words it's on. Before 0.14 "1:6" was three; `lib/recount.dart` puts what Ark marked
then right, once, and a mark's `count: 2` says it's done.
Proven by 13 highlights on his programmes (2027-01-02): "1:6" is one word only where the page links it to a
scripture; a time, "10:00", is three. `Block.skip` tells which. Marks made in Ark from 0.14 on are put right the same
way, and `clock: true` says so (an older Ark leaves that field alone).
A highlight that doesn't fit is a bar under the verse, never a guess. Settings,
Reading says how many fit.

## Publications (built: `lib/reader/shelf.dart`)
- Opening one reads only the parts of its EPUB that are needed, by byte range:
  the list of contents first, then each article when it's opened. What was
  read is kept (300 MB, a setting; read longest ago goes first).
- `article.dart` turns a page into blocks. `data-pid` is the backup's
  `BlockIdentifier`; the file's name holds the `DocumentId`.
- `week()` finds the workbook and Watchtower article of a date.
- The words of what was read are kept apart (`words/`, never tidied away: he asked for them), so a remembered sentence is found
  (`told.dart`: most of its words, near each other, in any order). Beside each lies a `.pairs`: which words, twos and threes are
  in it, in 32 or 64 KB. So most are never unpacked, the likeliest come first, and it stops once nothing better can come.
  It may say yes wrongly, never no (`test/modest_test.dart`). His own files' words are kept sealed, on that device only. `delve.dart` fetches more
  when he asks: a magazine is 4 requests and about 0.4 MB, 35 KB of words and its `.pairs` stay.
- At most four requests to jw.org at once, and everything nobody waits for goes through `hands`: see NOTES, "Battery".
- Not every publication is offered as EPUB: those open in JW Library.
- `ARK_BIBLE=1 flutter test test/reader` tries it on the real jw.org.

## Languages
- Bibles come from jw.org by language and are offered in Reading and on the Bible
  page; the verse box has its own choice. Highlights belong to words, so one
  is on its words only in the language it was made in, else a bar.

## Own files (`lib/reader/own.dart`)
- His private files, added by hand: PDF, `.jwpub`, EPUB, .docx, .txt, .html. The file stays on
  this device (`own file <key>`, never sent, not counted in the space and never
  cleared). Not in the repo, a test or the mailbox, and neither is the file's
  name.
- Highlights and notes on it sync like any. The key is made from the contents,
  so the same file added on another device finds them; where the document
  numbers match notes he has, it's JW Library's own name for it.
- Places on `own-` files don't exist in JW Library, so they're left out of its
  file (`_apart`), and their notes stay in Ark.

- PDF: as text to mark, or as pages. A scan has only pages.
- `.jwpub`: opened with a value that comes from the build
  (`String.fromEnvironment('JWPUB')`, the GitHub secret `JWPUB_KEY`). Without it
  Ark says it can't open them. Never write that value in the repo.

## References (`lib/reader/quote.dart`)
- Scriptures and references to other publications can be tapped in everything,
  linked or plain, also in notes and studies. They open in the floating box.
- Issues before October 2011 and many older books have no EPUB, and those of 2012
  to 2015 no page numbers: then it's the `.jwpub` (`_packed`). That's a zip in a
  zip, the outer one not packed, so only the database is fetched and kept
  (`pub.db`, `pack.json`), mostly 0.25 MB; Insight is 23 MB instead of 350. A
  picture comes when it's shown. A cover alone never fetches it.
- `it-1` and `it-2` are one file, `it`; the second volume counts its pages again.
- Without either, or in a build without the `JWPUB` value, the page is read from
  the issue's PDF (`_printed`), with two pages around it.
- `wp` and `g` change their numbering: `wp16.3` is May 2016, `g17.4` August 2017;
  before 2016 the Watchtower of the 1st is `wp` from 2008.
- What jw.org doesn't offer in any of these opens on the website.

## Making highlights (`lib/marking.dart`, `lib/mark_bar.dart`)
Luca compared Ark's highlights with JW Library's and found them right
(2026-12-30), so Ark makes them too, counted the same way.
- Words are chosen the device's own way (drag, or long press); whole words are
  taken. One highlight can run over several verses, one range each.
- Ark never puts a highlight over another: whether JW Library takes two on one
  word isn't known, so the new one takes its words from the old. The old keeps its first part (and its notes), what's after the
  new one becomes a highlight of its own, and one that's covered whole becomes
  the new one. `resized` marks those, so the file for JW Library may change
  their words; no other highlight's words ever change.
- Taking one off leaves its notes on the verse, in its colour (`tint`).
