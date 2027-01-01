# The vault and sync

How Ark keeps things and how its devices stay the same. Code: `lib/vault/`,
`relay/`. Read this before changing either.

## The vault (one file per device)
- `ark.vault`: "ARKVAULT1", a 16-byte salt, then sealed pieces one after the
  other: length, then XChaCha20-Poly1305 over gzipped JSON. Each piece's
  number is part of its seal, so none can be moved, dropped or swapped.
- Only ever added to, and flushed before "saved" is said. A crash can only
  spoil the last piece: it's set aside as `.cut-<time>` and the rest opens.
  Damage anywhere else is refused, never skipped.
- Chosen over an encrypted database (SQLCipher): the same sealed changes go
  to the disk and to other devices, and there's no native library to trust.
- **Words being written** lie in `ark.vault.now` beside it: one change that each save
  replaces, sealed and flushed like the rest. It moves into the file when the page is
  closed, something else is saved or it's about to be sent. An hour of writing used to
  add 2 to 16 MB for good; now it's a few KB. Never sent while it can still change.
- A full disk: the half piece is cut off again, Ark says so and tries again. What
  couldn't be saved stays on the screen and is saved with the next one.
- Files (backups as they came) lie sealed in `ark.vault.files/`, named by a
  keyed hash of their contents.
- **The key**: 20 random bytes. Everything else is derived from it (HKDF).
  Kept in Android's Keystore or Windows' own protection, and shown as the
  recovery key: 9 groups of 4, with a check that catches any one typo.
- A device's own name is kept with the key, not in the file. A copied file,
  or a file that's gone, gets a new name: two devices must never write under
  one.
- "Lock Ark" (fingerprint, face, PIN) covers the screen. It isn't what
  encrypts: the key does that, on or off.

## Changes
Everything is a `Change`: who wrote it, its number there, what it's about
(`note/<guid>`), the fields, and what the writer had seen by then. That last
part tells "later" from "at the same time" without trusting clocks.
- Different fields changed apart: both stay.
- The same field changed apart: a question for Luca (`Rule.ask`). Times,
  place titles, tags on a note and settings: the later one (`Rule.latest`).
- Deleted here, edited there without knowing: a question. Merely still
  having the old one is no disagreement: deleted stays deleted. Nor is saying once more what
  was deleted. Writing in something that's in question keeps it.
- Words that another version knew and replaced are no version of their own, even if a second
  Ark takes in the same old backup later (`Record._unreplaced`). So nothing old comes back.
- Where a note is, is one thing: its verse and highlight follow its place (`Record._along`).
- Bookmarks and what else can't be merged: only the main device's count
  (`Rule.primary`), unless he picks another on the Questions page.
- What two devices did apart and would lose one of, without it being worth a question, is mended
  (`lib/mend.dart`, each device works out the same): a tag renamed or deleted here and put on
  something there comes back for that; the same words highlighted twice become one (the other says which took its place, `twin`, and its notes go along); a picture or
  free words put in a study while another device wrote in it go into the words that won.

## Backups as a source (`intake.dart`)
Each JW Library is a writer of its own. Its new backup is compared with its
own last one, by date: there then and gone now = deleted; never there = says
nothing. 10 or more gone and over a fifth of everything, or 25 or more: asks first.
What Ark last made for it is remembered. If the next backup holds things only
that file could have brought, it was restored, and that JW Library is known
to have seen all of it. When unsure: no. The worst that does is ask, or keep what was deleted.
A backup, its file and the memory of it are saved in one go, and one backup at a time.
One dated over a month ahead (a wrong clock) doesn't make the later ones "older".
A note whose own date went back in the same JW Library is of an older backup put back there: its
old words aren't new ones. A backup with notes from before the last one that weren't in it, and
that Ark never saw, is of another JW Library with the same name (two iPhones are both "iPhone"):
nothing missing in it counts as deleted.
Read from the folder on a PC with a picture no backup has: everything is taken in, but a file can
only be made after a full backup, else it would set newer things back.
A note that Ark knows elsewhere only through another JW Library stays put in the file until the
Ark it was moved in has been heard of.

**Years of use** (`test/years.dart`): three Arks, three JW Libraries, a bad line, wrong clocks,
backups through the wrong device, files restored late or never, all at random but repeatable, next to
an outside record of every version that knows nothing of how Ark works. After every step Ark must
show the newest and have lost nothing. `SEEDS=100-120 DAYS=60 flutter test test/years_test.dart`;
`OWN=1` leaves out the backups through the wrong device. `FROM=1 TO=100 flutter test test/mixed_up_test.dart`
mixes undo, tags, bookmarks and restores. Run both after any change to `lib/vault` or `lib/jw`.

## The mailbox (`relay/`, Cloudflare Worker `ark-relay`)
- Address and password are derived from the key; the Worker keeps only a
  hash of the password. It sees sizes (padded to 1 KB) and times, no content.
- Letters are numbered and only added. `GET ?after=n`, `POST`, and a
  WebSocket that says when something came. At most 20 boxes ever, 500 MB each.
- `Sync.round`: read what's new, then post what the mailbox lacks. Everything
  may arrive twice, late or out of order. Never moves past a letter whose
  changes still wait for others.
- A wiped mailbox has a new epoch: every device posts all it has again.
- **When**: 8 seconds after the last letter, at most 90 after the first. While Ark is in
  the background the line is hung up; it's opened again when he comes back.
- **No connection**: everything is kept here and goes across later, in order. Tried
  again after 30 s, then each minute; a server in trouble is left alone longer each time,
  up to half an hour. Words come before pictures, and a slow line has all the time it needs.
- **What comes in while a note is open** shows in it if nothing unsaved is there;
  otherwise both stay and it's a question. Old words are never put back over newer ones
  (`test/words_test.dart`).
- **Cost** (measured 2026-12-31): the box was 5 MB of its 500. The busiest day took 3,250
  requests of Cloudflare's free 100,000 (all Dingo apps: 22,000), and 1,600 of 100,000 rows.
- Once a day each device posts a digest. Same changes but another digest =
  "Two devices don't agree", shown on Backups.
- Off until a second device is added or the switch is turned on.
- Deploy: `relay/deploy.sh`.

## Recordings in the cloud (`lib/clouds.dart`)
- Only the ones he chose. A second box (`recordings address`, `recordings key`), the same Worker, 500 MB: full, it stops no note.
- Sealed in pieces of 950 KB, bound to the file's name and place. The record's `cloud` holds the epoch, the number of each letter and
  `on`. A device reads only those letters, when it's played, and checks the whole against the file's name.
- Cut off, both ways go on at the next piece (`cloud up`, on the device). A box that was emptied is noticed by its epoch.
- Taking one out brings the sound here first. `DELETE ?n=` clears its letters; **the Worker that's live can't yet** (405: the
  sealed letters stay, `on` is false, `tidy` tries again each time Ark opens) until `relay/deploy.sh` is run with Luca's OK.
- The notes' box never deletes: every device counts on all letters. Older Arks ignore `cloud`, so no new format.
- Coming here, each piece waits sealed in `coming/` till all are there. Without a connection they come later by themselves. Full:
  smaller ones still go up, the rest waits till something is taken out.

## Adding a device by QR (`lib/vault/join.dart`)
- Either side shows the code, the one with the camera scans it. The code holds only
  a room and a public key; the recovery key crosses the room sealed (X25519), after
  both show the same four digits and he agrees.
- A room on the Worker: three letters, each written once, 10 minutes.

## Versions
The middle number (`arkFormat`, `lib/version.dart`) says how things are kept and sent.
Two devices with the same one always understand each other, whatever the third.

**Raise only the third** for everything else, new things included, as long as:
- a new kind of record needs no rule of its own (`_rules` in `change.dart`), or an old
  Ark that keeps it without understanding it does no harm;
- a new field may be missing, and may be left standing by an Ark that doesn't know it;
- a new kind of part in a study has a name of its own (an older Ark shows "Made with a
  newer Ark" and keeps it, since 0.13.1).

**Raise the middle** when: the file, a letter or the sealing is laid out differently; a
rule in `_rules` changes or a kind gets one; the digest changes; a field or a part
that exists gets another meaning or shape; an older Ark would lose or spoil something
by editing it.

To raise it: `arkFormat` + 1 and the version to match. Old changes are never
rewritten (two devices would have two versions of one change): read the older form in
`Change.fromJson`, for good. Keep a new sample beside the others (`kept_0_….json`), and keep the old
ones passing. Write in `whatsnew.txt` that every device needs it.

**Raised so far:** 14 (0.14.0): a note that was moved can hang on a new highlight. An older
Ark took it as standing on none, and refused to make a file for JW Library.
15 (0.15.0): `ark.vault.now`, and the chapters a new plan leaves out (`had`). An older Ark put back on the device wouldn't see the last
words in it, and would write another change under the same number.

**What an older Ark does with what's newer** (from 0.13.1):
- Its own file (put back an older Ark on Windows): the first piece an Ark of a higher
  number adds says so (`n`). It isn't opened and not a byte changes; the screen says
  to update.
- Before that first piece, the newer Ark puts the file as it was beside it
  (`ark.vault.before-14`), read back whole. No room: it isn't raised.
- A backup made by Ark says it too, and isn't opened by an older one.
- The mailbox: a newer Ark first posts `{needs: 14}` in the oldest kind of letter, then its
  own are sealed as `ark letter 14`. An older one stops there: takes nothing, posts
  nothing, keeps what's written, says "Update Ark on this device" and looks for it.
  Updated, it reads the box from the top and posts what waited.
- A letter that opens but makes no sense stops it the same way, never skipped.
- 0.13.0 and older know none of this: they pass the new letters over (and say two
  devices don't agree), can't spoil them, and read them after an update.

## When it can't be saved
What's done shows at once (`Ark._onWay`). If the disk refuses, it stays shown, is said over every
page (`lib/wrong.dart`, `Ark.unsaved`), and is tried again every 10 seconds, with the next save and
on closing, oldest first and never over something newer. On Windows the window closes only the
second time. What came from other devices waits likewise (`Vault._owed`). Half a piece that couldn't be
taken away is taken away before anything else is written. What goes wrong is said with `plainly`,
never with the computer's own words.

## Limits, known
- The whole history is kept. 20,000 notes are 3 MB and open in 0.3 s, so
  there's room; tidying can come later.
- A device put back from an old copy that writes before syncing is detected
  and shown, not repaired.
- Of each JW Library the last backup is kept as it came, and the one before. The same goes for what it held
  (`lib/vault/intake.dart`, `_keep`). Gone after Ark was put back from an older copy of itself: the next one counts as a first backup.
- JW Library's backups themselves aren't synced, only what's in them. A file to restore is
  made on the Ark device that took in that JW Library's backup.
- One JW Library should go through one Ark device. Through a second one that hasn't heard of the first
  yet, a tag put on again can stay off, and what a restored file lacked can count as deleted (it's
  in the bin). In the years of use that's about 1 in 100 runs of 60 days.
- What was deleted in a JW Library before its first backup came in, nobody can tell: it stays (1 or 2 in 100 such runs).
- Own files never go to the mailbox. A recording's title does; its sound has a box of its own (below).
- A key can't be changed yet. If it leaked: start over with a new one.
