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

**0.15.1** (build 55, CHANGELOG 98 to 110) **0.15.2** (build 61, 111 and 112) and **0.15.3** (build 63, 113) are out.
Build the branch before every push to `main`: two tries of 0.15.2 stopped at the check, on things only a slow machine shows.
 TestFlight: the four secrets work, France is left out (Luca, 2027-01-02). Still needed: `com.dingo.ark` registered at
Apple, the app made by him in App Store Connect, and a push with `[ios]` (`docs/IPHONE.md`). The Worker needs one deploy (his OK) so that recordings taken out of the cloud make room (`docs/SYNC.md`).

**0.15.5** (CHANGELOG 135 to 141) is out, build 89, on his word of 2027-01-02. 140 stays open until his PC's "Test it" says where the new JW Library keeps its notes. TestFlight: Apple's keys work; registering `com.dingo.ark` is on hold (Luca, 2027-01-02).

## The deep dive "from an outline to the platform", in short (0.15.6, on the working branch, waits for "push")
Made-up talks and meeting parts played through before and after:
- Turned over, other letters, going on: the page was up to two paragraphs off, now the same words stay.
- Back in the talk after the app was closed by the system: 5 or more taps, now 1 from Home.
- Pasted from Word 1 of 2 points kept, from Google Docs 0 of 1; now all, with lists, tables and the numbers they had.
- Twenty answers at a meeting: scrolling to find one, now one tap on its number.
- With 7,000 notes a 30-minute talk opens in 0.44 s (debug), worst picture while scrolling 32 ms.
Ways of looking: step by step with numbers, pictures in every size, the code from below, readers with fresh eyes, very large letters, and
random taps on the talk page (3,600 in 4 runs, none found).
Three readers found 9, 10 and 4 things; the last two rounds (6,000 random outlines, very large letters) none.
Left, and why: a table in a file of his own becomes lines in the study (pasted from Word it stays a table). A real tablet, a real call and a real microphone in a hall can only be tried by him. Word's own view of a printed file
wasn't looked at, only measured.

**0.15.4** (CHANGELOG 114 to 134) went to `main` on his word of 2027-01-01. The iPhone try-out hung once in the simulator (run 53207006009, a very slow machine) and passed whole the next time with the same app (53214194877, recorder too). If it hangs again, the build shows the screen and the log. Its recorder (NOTES "Recording, and words from speech") adds
parts that aren't Dart: run Build by hand with "sound" ticked after changing them.

## The deep dive on battery and efficiency, in short (0.15.4)
Ask for anything, in any number: nothing is refused, and it's done bit by bit (`docs/NOTES.md`, "Battery"). Before and now, made-up data:
- 40 issues of a magazine: 840 requests, now 160; at most 4 things at once instead of 24. Waking up in an hour: 121, now 61 in front and 1 away.
- A sentence looked for in 70 real publications: 870 ms of work, now 146, with the same best find 20 times out of 20.
- A study with 40 pictures: all opened again at each letter, now none; about six are held instead of all.
- A highlight, with 20,000 there: 141 ms, now 58. Merging a tag on 500 notes: 178, now 70.
- Six recordings put in the cloud at once: one was remembered, now all.
- "Also in a folder of yours" copied his own files too, sealed; now only pictures and recordings go there, and what an older Ark
  put there of his own goes again at the next backup (not of files he had removed from Ark by then: nobody knows those any more).
- 100 own PDFs of 200 pages: 2.8 MB for good and 746 ms at each start, now 0.1 MB and 33 ms (each kept on its own, `own file <key>`).
- "Are highlights in place?" fetches in its turn, so it rests with the phone in a pocket.
- Comparing with JW Library (on Windows at every return to Ark after highlighting there): the screen stood still for 535 ms, now 41;
  taking in a backup 695, now 63. What's remembered of each JW Library no longer piles up: the last two stay.
Seven readers with fresh eyes found 12, 11, 8, 7, 4, 2 and 2 things for this goal; an eighth read only the last change to taking in, and found a wrong deletion in it (fixed, `test/vault/held_test.dart`); what he'd notice is fixed, with tests (`test/modest_test.dart`,
`test/idle_test.dart`, `test/sound_test.dart`, `test/many_pictures_test.dart`, `test/clouds_test.dart`, `test/app_test.dart`).
Left: the first taking in on a new device holds the screen for about a quarter of a second here, once; the battery itself can only be
seen on his devices. What older Arks remembered of each JW Library (2 MB a time) stays where it is: only new ones are cleared up.
## The two deep dives of 2027-01-01, in short (0.15.2)
**Years of use, and nothing lost or moved.** Goal: every note, highlight, tag, bookmark and answer ends up once, newest, in place.
A simulator with an outside record (`test/years.dart`) found faults in most early runs; now 218 of 220 runs of 60 days are
clean (about 13,000 days, 4,300 files for JW Library; the two are a known limit), four whole years too, and 190 of 190 mixed-up runs. Two readers
with fresh eyes; the second found faults in the mending itself. About 40 faults fixed, each with a test (`test/safe_test.dart`, `test/safe_again_test.dart`, `test/vault/sync_test.dart`, `test/jw/backup_test.dart`).
Left: one JW Library through two Arks that haven't met (`docs/SYNC.md`, "Limits"); a tag deleted in the very moment another device
mends it comes back with a question; an Ark still on 0.15.1 can split a note in two that the new one wouldn't.
**What Ark does when something goes wrong.** A save that failed was shown but lost on closing; now it's tried until it's there, and said.
A device that won't give or keep the key no longer shuts Ark for good. Plain words everywhere (`docs/SYNC.md`, "When it can't be saved").

Waits for him:
0. On the phone: is scrolling in the box of that older Watchtower smooth now (77)?
1. Settings, JW Library, "Test it" on the Surface: does the folder reading work?
2. Settings, Appearance on the phone: how many pictures a second. Tell the hub.
3. A new highlight made in Ark, restored in JW Library: on the same words?
4. A fresh backup from the Surface too (the Android one of 2027-01-01 is checked), and one restore of Ark's file into the new JW Library.
5. A restore file through the share menu: is JW Library in the list?
6. A real playlist from one device to another: does it arrive whole?
7. A coloured note on a whole article, restored in JW Library: does it show the
   colour there?
8. A highlight made in Ark in a Watchtower of the 1990s or before, restored in JW Library: is it there?
9. A recording put in the cloud on one device, played on another.

Still open from the outset: a note on a whole book;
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
- JW Library's overhaul of 2027-01-01: Android checked (`docs/FORMAT.md`); Windows and a restore still to see.

## Not in the repo, on purpose
- Luca's backup (`UserdataBackup_2026-12-28_<device>.jwlibrary`): it was
  only ever in the old session's scratchpad. To study it again, he attaches
  it in this session; keep it out of the repo.
