# Roadblocks and open questions

What stands in the way, what we do about it, and what's still to find out.
Newest at the top of each list. Choices for Luca are also on the planner.

## Roadblocks

1. **JW Library can't be written to from outside (Android).** Its data is
   private to it. Ark can't put the merged data back silently: JW Library
   has to restore a file, one tap ("Restore") each time. Getting data out
   is the same: Backup > Share > Ark on each device. *Way round:* make
   those two taps the only ones; on Windows, read JW Library's folder
   directly (to check) so the Surface needs none.
2. **A restore replaces everything on that device.** If a device restores
   before Ark has its latest backup, its newest changes are lost. *Way
   round:* Ark only offers the export to a device whose latest backup it
   already has, and keeps every backup so anything can be put back.
3. **JW Library notes are plain text.** Rich formatting can't show inside
   JW Library. *Way round:* rich notes live in Ark; an optional plain copy
   goes to JW Library, marked as Ark's.
4. **Highlights are word positions.** A highlight is "words 3 to 9 of verse
   12" in JW Library's own counting. Ark can keep and move existing ones
   safely, but making new highlights, or showing the highlighted words,
   needs the text and the exact same counting. *Way round:* show and keep
   first; read the text later (Reader item), test the counting against
   real highlights before writing any.
5. **Publication text is scrambled in .jwpub files**, and on Android those
   files are private to JW Library. Reading them inside Ark means our own
   downloads and a decoding step that a JW Library update can break.
   Personal use only, as agreed.
6. **Deletions.** A plain merge brings back what was deleted on one device.
   *Way round:* keep each device's last merged set as a base (Conflicts
   item); until then deletions may come back.
7. **Schema changes.** JW Library is at schema 16; a new version can add or
   change tables. Ark refuses an unknown version rather than guess, and
   exports to the version the device last sent.
8. **This repo is public.** Fine for code, never for data. The
   `.gitignore` blocks backups and databases; tests use made-up data only.
   Recommended: make it private (question on the planner).
9. **Sync needs a meeting place** (server, Google Drive or local Wi-Fi):
   question on the planner. Whatever it is only sees encrypted data.
10. **Windows isn't in the starter.** The Dingo starter builds web, Android
    and iPhone; a Windows build (and its CI job) is added here.
11. **No Flutter in this cloud session yet**, so `pubspec.lock` wasn't made;
    CI makes it on the first run. Next session: install Flutter first.

## To find out (needs Luca's devices)

- Where JW Library for Windows keeps `userData.db` (Store app LocalState?).
- Whether JW Library on Android offers Ark in its backup share sheet.
- Whether `jwlibrary:///finder?bible=BBCCCVVV` links open a verse on both.
- The six highlight colours as JW Library shows them (for Ark's palette).
- Whether JW Library accepts a backup Ark wrote (first real round trip).
