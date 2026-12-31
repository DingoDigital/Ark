# Where Ark stands (2026-12-31)

**0.8.0** pushed to `main` on his word. New: CHANGELOG 28 to 33.

**0.10.0** (with 0.9.0) pushed to `main` on his word, 2026-12-30: CHANGELOG 34 to 45.

**0.13.3** (build 37) is on `main`: search, Library filter, Browse, Windows title bar and installer
(CHANGELOG 64 to 77).

**0.14.0** is on the working branch, not pushed to `main`: he wants to see pictures first. CHANGELOG 71, 72 and
78 to 89. A new format (14): every device needs it. `a1894b3` is 0.13.4 by itself (71, 72, 78 to 81).

**iPhone** (90): `tool/native.mjs ios` has no permission texts and there's no native part like `MainActivity.kt`;
`lib/native.dart` falls back to Windows' ways there. The build job is ready, never run.

**0.13.2** (build 33): settings search, evening light, olive branch, playlist pictures
(CHANGELOG 60 to 63).

**0.13.1** (build 32): version rules and their guards (CHANGELOG 59, `docs/SYNC.md` "Versions").

**0.13.0** (build 31) was there before (with 0.10.1, 0.11 and 0.12): CHANGELOG 46 to 58. He wants finished versions
on `main` so Ark offers them, a word when they're there, and no files sent (2026-12-30).

Waits for him:
0. On the phone: is scrolling in the box of that older Watchtower smooth now (77)?
1. Settings, JW Library, "Test it" on the Surface: does the folder reading work?
2. Settings, Appearance on the phone: how many pictures a second. Tell the hub.
3. A new highlight made in Ark, restored in JW Library: on the same words?
4. After 2027-01-01: a fresh backup from each device (`tool/inspect_backup.py`).
5. A restore file through the share menu: is JW Library in the list?
6. A real playlist from one device to another: does it arrive whole?
7. A coloured note on a whole article, restored in JW Library: does it show the
   colour there?
8. A highlight made in Ark in a Watchtower of the 1990s or before, restored in
   JW Library: is it there? The file calls itself `w91`, Ark writes `w`.

Still open from the outset: a note on a whole book; audio on every device;
changing the recovery key; iPhone. More on the planner.

The app icon is his pick: the paper boat with a written sail, on paper waves at
sunset (`icon.svg`, `node tool/icons.mjs`).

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
- Builds: `"apps": true`. Every push to `main` makes `Ark-Android.apk` (opened
  on an emulator in CI) and `Ark-Windows.exe` (an installer,
  `tool/windows.iss`; CI installs, opens and updates it), with `Ark-Windows-Portable.zip` beside it, on Releases. No store; the Play job is a
  no-op without its secret; iPhone only with `[ios]`. Build 3 is the first
  good one. The app itself is still the starter's blank screen.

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
  bookmarks, Favourites, tag order. Playlists are merged too since 2026-12-30
  (item by item, nothing to ask). Typed answers (InputField) are
  merged since 2026-12-30: two different ones are a question, never newest wins.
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
