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
  having the old one is no disagreement: deleted stays deleted.
- Bookmarks and what else can't be merged: only the main device's count
  (`Rule.primary`), unless he picks another on the Questions page.

## Backups as a source (`intake.dart`)
Each JW Library is a writer of its own. Its new backup is compared with its
own last one, by date: there then and gone now = deleted; never there = says
nothing. 10 or more gone, and over a fifth of everything: asks first.
What Ark last made for it is remembered. If the next backup holds things only
that file could have brought, it was restored, and that JW Library is known
to have seen all of it. When unsure: no. The worst that does is ask.

## The mailbox (`relay/`, Cloudflare Worker `ark-relay`)
- Address and password are derived from the key; the Worker keeps only a
  hash of the password. It sees sizes (padded to 1 KB) and times, no content.
- Letters are numbered and only added. `GET ?after=n`, `POST`, and a
  WebSocket that says when something came. At most 20 boxes ever, 500 MB each.
- `Sync.round`: read what's new, then post what the mailbox lacks. Everything
  may arrive twice, late or out of order. Never moves past a letter whose
  changes still wait for others.
- A wiped mailbox has a new epoch: every device posts all it has again.
- Once a day each device posts a digest. Same changes but another digest =
  "Two devices don't agree", shown on Backups.
- Off until a second device is added or the switch is turned on.
- Deploy: `relay/deploy.sh`.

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
`Change.fromJson`, for good. Keep a new sample beside `kept_0_13.json` and `kept_0_14.json`, and keep the old
ones passing. Write in `whatsnew.txt` that every device needs it.

**Raised so far:** 14 (0.14.0): a note that was moved can hang on a new highlight. An older
Ark took it as standing on none, and refused to make a file for JW Library.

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

## Limits, known
- The whole history is kept. 20,000 notes are 3 MB and open in 0.3 s, so
  there's room; tidying can come later.
- A device put back from an old copy that writes before syncing is detected
  and shown, not repaired.
- JW Library's backups themselves aren't synced, only what's in them. A file to restore is
  made on the Ark device that took in that JW Library's backup.
- One JW Library should go through one Ark device.
- Audio and own files never go to the mailbox. A recording's title does.
- A key can't be changed yet. If it leaked: start over with a new one.
