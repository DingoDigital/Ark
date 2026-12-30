# Where Ark stands (2026-12-30)

**0.4.0**, on the working branch: the whole look and every screen redone after
Luca tried 0.3.0 ("works, but is very basic"). Waiting for him to try it and
say "push".

To try first, in this order:
1. Highlights: do they sit on the same words as in JW Library? (Settings,
   Reading says how many fit.)
2. Make a file to restore, and restore it on the device that matters least.
3. Make a new backup there and bring it in: Ark should say nothing was lost.

Open for Luca: the app icon (ten were drawn; the old hull stays until he picks).

Next: that icon; a fresh backup from after the 2027-01-01 overhaul (Ark refuses
unknown formats until it's checked); making highlights in Ark; QR code for
adding a device; pictures and audio in pages; reading JW Library's folder on
Windows.

# The handover


Moved from the session "JW Library backup automation" to the Ark session.

## Done
- Name: Ark (Luca picked it from Unison, Gleaner, Concord, Margin, Ark).
- Repo started from the Dingo starter (`flutter`, no site, app id
  `com.dingo.ark`, colour `#44609c`). Not on dingodigital.app, the front
  page or the hub: Luca said don't post on the site yet.
- Docs: `VISION.md` (his words), `FORMAT.md` (the backup format, from his
  Surface backup of 2026-12-28, schema 16), `ROADBLOCKS.md` (with his
  answers), `CHANGELOG.md` (requests 1-3).
- `tool/inspect_backup.py`: structure summary of any backup, no content.
- Planner: https://claude.ai/artifact/UAS6RSEJW2h8yzpzdEoeKq (slug
  `dbf7e6f3-5434-4e99-9097-8fa88ceb38b8`), 25+ items in four groups, its
  link in `CLAUDE.md`. Every decision below is on it too.
- Builds: `"apps": true`. Every push to `main` makes `ark-<n>.apk` (opened
  on an emulator in CI) and `ark-windows-<n>.zip` (Flutter Windows desktop,
  zipped; not yet run on a real PC) on Releases. No store; the Play job is a
  no-op without its secret; iPhone only with `[ios]`. Build 3 is the first
  good one. The app itself is still the starter's blank screen.
- `icon.svg`: a placeholder mark (hull with a house), icons made from it.
  The Look item replaces it.

## Luca's decisions
- Easiest path per device (Android: Backup > Share > Ark; Surface: read JW
  Library's folder directly if possible).
- Restore protections: only right after that device's backup, check the
  export holds all it had, one-tap undo, compare the next backup.
- Rich notes: an Ark layer on top of the plain JW note (tied by GUID) that
  travels with it between Ark devices and stays backwards compatible.
- Reader: explore the limits first (study item).
- Proper conflict handling; deleted stays deleted.
- Sync on Dingo's Cloudflare, if well encrypted and reliable.
- One primary device (the phone, for now) decides what can't be merged:
  bookmarks, Favourites, tag order, playlists, InputField.
- Native bookmarks in Ark.
- First version: core first (import, vault, Library tab, merge, export),
  rich notes after.
- The repo stays public (2026-12-29, replaces "make it private"): code only,
  nothing confidential. Downloads stay on its Releases page.
- Deletions count anywhere: Ark compares a device's new backup with that
  same device's earlier one, by date. There before and gone now = deleted;
  never there = just not on that device.
- Layout: the book map opens into the chapter view; the note list is search.
  "Keep it simple but pretty": nothing on screen that does nothing yet.
- JW Library on the Surface is the Microsoft Store app.
- Android APK and Windows straight from GitHub, no store; a web app was
  fine with him for Windows, but a native Windows app was chosen (offline,
  can read JW Library's folder).

## Open (on the planner)
- JW Library gets a big overhaul on 2027-01-01: a fresh backup from each
  device afterwards, before format-specific code.

## Not in the repo, on purpose
- Luca's backup (`UserdataBackup_2026-12-28_<device>.jwlibrary`): it was
  only ever in the old session's scratchpad. To study it again, he attaches
  it in this session; keep it out of the repo.
