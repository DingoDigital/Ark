# Ark: notes for Claude

A private home for your study notes: gathers JW Library backups from every device, merges them, and adds rich notes. Built with Flutter 3.47.8, for Android and Windows first (iPhone later; no website).
How we work: the Development Method. At the start run `docs/method/catch_up.sh`, commit what
it brought, read `docs/method/METHOD.md`. `LESSONS.md` beside it says what to read before
which work. This page wins where they differ.

## This project
- Planner: https://claude.ai/artifact/UAS6RSEJW2h8yzpzdEoeKq (slug
  dbf7e6f3-5434-4e99-9097-8fa88ceb38b8). Do a round at the start
  (`docs/method/planner/README.md`).
- Tests on: Android phone, Surface (Windows).
- On dingodigital.app with download buttons (Luca, 2026-12-30); the hub makes
  that page. No site of its own: `"site": ""` in `project.json`.
- `project.json`: name, app id, address, colour; `"public": false` asks search
  engines to stay away; `"apps": true` starts the phone builds.
- **"push"** = what's ready goes to `main` (CI checks and, once `"apps": true`,
  builds). No website. Only when Luca says it.
- Apps are on (`"apps": true`): every push to `main` puts `Ark-Android.apk`,
  `Ark-Windows.exe` and `Ark-Windows-Portable.zip` on the repo's Releases page (the site and Ark's own updates
  use these names: never change them). No store (Luca,
  2026-12-29); the Play job does nothing without its secret. iPhone only
  with `[ios]` in the commit message.
- Versions (Luca, 2026-12-30): each release raises the **third** number (0.13.1,
  0.13.2). The **middle** one only goes up when an older Ark couldn't live with
  what this one keeps or sends; it's `arkFormat` in `lib/version.dart`. Rules and
  steps: `docs/SYNC.md`, "Versions". `test/vault/versions_test.dart` guards it: never
  change its sample file or its list of rules to get green, raise the number.
- Version in `pubspec.yaml` and `lib/version.dart`. What's new: `whatsnew.txt`.
- Checks: `flutter analyze`, `flutter test`.

## Privacy (this repo is public)
- Never commit a backup, a database, note text, device names or anything read
  from Luca's data. Tests use made-up backups only. `.gitignore` guards
  `*.jwlibrary`, `*.db`, `private/`.
- A real backup to study goes in the session's scratchpad, never the repo.
- Every file handed to JW Library is checked after it's written
  (`docs/FORMAT.md`), and the round-trip test must pass.
- His own files (`lib/reader/own.dart`) never leave the device: no mailbox, no
  file name either. Their highlights and notes sync.

## Never
- Commit a key, a password or a signing file (`tool/test-key.bin` is a public test
  key, on purpose).
- Change the app id `com.dingo.ark` once a store has it.
- Remove the "App: first frame" line: the build's launch check waits for it.
- Commit `android/`, `ios/` or `windows/`: made fresh for each build (Android and iPhone
  then `tool/native.mjs`; Windows in its build job).
- Say something looks right without having looked at a screenshot.
- Take the `FIRST-FRAME` marks out of the page, or put a script or an outside picture
  between them: dingodigital.app's way in shows what's there.
- Change or move a JW Library highlight or a note's place unless Luca does.

## Map
- `docs/STATE.md`: where things stand (read first).
- `docs/VISION.md`: what it's for. `docs/NOTES.md`: how each area works.
- `docs/SYNC.md`: the vault, changes and sync. `docs/READER.md`: the Bible text.
- `docs/IPHONE.md`: iPhone, iPad and TestFlight.
- `docs/FORMAT.md`: the .jwlibrary format. `docs/ROADBLOCKS.md`: what's in
  the way and what to find out.
- `packages/flutter_quill`: the editor, with words that flow added (its `ARK.md`).
- `tool/inspect_backup.py`: summary of a backup's structure, no content.
- `docs/CHANGELOG.md`: every request, numbered.
