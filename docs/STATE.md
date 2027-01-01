# Where Ark stands (2026-12-31)

**0.15.0** (build 47) is on `main`, on his word of 2026-12-31 (CHANGELOG 94 to 97): daily reading and the deep dive.
A new format (15): every device needs it. Before it: 0.14.0 (build 45), 0.13.3 (37), all on `main`.
He wants finished versions on `main` so Ark offers them, a word when they're there, and no files sent.

## The deep dive of 2026-12-31, in short
Measured before and after, with made-up data (debug builds on the build machine, so only the difference counts):
- An hour of writing: 2.4 to 16 MB for good, now 7 to 32 KB. The mailbox: 5 MB of its 500; the busiest day 3 % of the free requests.
- Note to the whole screen (tablet): 65 ms a picture, now 3; closing 110, now 16. Cause: the sliding side bar changed the
  width of everything below at each picture.
- Opening Ark (17,000 changes) 380 ms, now 200, off the screen's thread. A joining device (14,000 changes) 1,031, now 67.
- After a save (7,000 notes) 10 ms, now 1.6. The daily check froze the screen for 89 ms, now under 7.
Ways of looking: numbers, every screen in seven sizes and themes, the code from below, two readers with fresh eyes (40 findings),
and random taps: about 9,000 steps in 25 runs, the last 2,400 without a find.
Left, and why: the first opening of Library and Bible takes one long picture (only once); undo with nothing in it does
nothing for one press; the caret on a line with a card is drawn at its right edge; a first picture of a large note (~200 ms
in debug) is the layout itself.

**Next: 0.15.1**, on the working branch, waits for "push" (CHANGELOG 98 to 101): the midweek meeting plan, the reminder, writing at a desk, and the
iPhone's part (`docs/IPHONE.md`). Build 50 on the branch is good for all four: Android, Windows, iPhone, iPad (start pictures looked at).
The push needs `[ios]` in its commit message for TestFlight. He's asked about France (the encryption form).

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
