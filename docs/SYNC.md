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
