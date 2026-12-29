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
  mailbox. Plain EPUB only, never the scrambled `.jwpub`.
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

## Highlights on the words: not yet
A highlight is "words 3 to 9". Whether Ark counts words like JW Library is
unproven, so a verse shows its colours under it, not on the words. To settle
it: a real backup, and a look at the same verse in both.

## Publications: next
A Watchtower EPUB has `data-pid` paragraphs and document numbers that look
like the backup's `DocumentId` and `BlockIdentifier`. To confirm with a real
backup. Until then a publication lists its notes and opens in JW Library.
