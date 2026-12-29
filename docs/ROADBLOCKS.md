# Roadblocks and open questions

What stands in the way, what we do about it, and what's still to find out.
Newest at the top of each list. Choices for Luca are also on the planner.

## Roadblocks

0. **JW Library's big overhaul, 2027-01-01.** It may change the backup
   format, the share options or how restore works. Format code stays in one
   module; nothing format-specific is built until a post-update backup has
   been checked (planner: "Check JW Library's big update").
1. **JW Library can't be written to from outside (Android).** Its data is
   private to it. Ark can't put the merged data back silently: JW Library
   has to restore a file, one tap ("Restore") each time. Getting data out
   is the same: Backup > Share > Ark on each device. *Way round (Luca:
   the easiest path on each device):* those two taps on Android; on
   Windows, read JW Library's folder directly (to check) so the Surface
   needs none.
2. **A restore replaces everything on that device.** If a device restores
   before Ark has its latest backup, its newest changes are lost. *Way
   round (Luca: yes, with protections):* Ark only offers the export right
   after taking in that device's backup, checks the export holds everything
   that device had, keeps the device's own backup for a one-tap undo, and
   compares the next backup with what it sent (planner: "Safe restore").
3. **JW Library notes are plain text.** Rich formatting can't show inside
   JW Library. *Way round (Luca's direction):* an Ark layer on each
   note, tied by its GUID, holds formatting, pictures and links; JW Library
   keeps getting a plain version made from it, and edits made there are
   folded back in (planner: "Ark layer on top of JW Library notes").
4. **Highlights are word positions.** A highlight is "words 3 to 9 of verse
   12" in JW Library's own counting. Ark can keep and move existing ones
   safely, but making new highlights, or showing the highlighted words,
   needs the text and the exact same counting. *Way round:* show and keep
   first; read the text later (Reader item), test the counting against
   real highlights before writing any.
5. **Publication text is scrambled in .jwpub files**, and on Android those
   files are private to JW Library. Reading them inside Ark means our own
   downloads and a decoding step that a JW Library update can break.
   Personal use only, as agreed. Luca wants to explore it: a short study
   first (planner: "Find out: how far can Ark read the publications?").
6. **Deletions.** A plain merge brings back what was deleted on one device.
   *Way round (Luca: detailed, proper conflict handling; deleted stays
   deleted):* a base per device, tombstones that never expire, side-by-side
   choices, a 30-day Bin. Luca (2026-12-29): a deletion counts anywhere.
   Ark knows a real one by comparing a device's backup with the same
   device's earlier backup, by date: there before and gone now = deleted.
   Exception: an older backup restored on the device, or lots gone at once,
   looks the same, so Ark asks first.
6b. **Some things can't be merged** (bookmarks: 10 slots per publication;
   Favourites and tag order; playlists). *Way round (Luca):* one Ark device
   is primary and its version wins for these; other devices' changes come
   in as suggestions on the primary.
7. **Schema changes.** JW Library is at schema 16; a new version can add or
   change tables. Ark refuses an unknown version rather than guess, and
   exports to the version the device last sent.
8. **This repo is public.** Fine for code, never for data. The
   `.gitignore` blocks backups and databases; tests use made-up data only.
   Luca (2026-12-29): it stays public, code only.
9. **Sync needs a meeting place** (server, Google Drive or local Wi-Fi):
   Luca chose Dingo's Cloudflare, if it's encrypted well and reliable:
   end-to-end encrypted entries, the server is only a mailbox (every device
   holds everything), numbered and acknowledged entries, daily agreement
   check.
10. **Windows isn't in the starter.** The Dingo starter builds web, Android
    and iPhone; a Windows build (and its CI job) is added here.
11. **No Flutter in this cloud session yet**, so `pubspec.lock` wasn't made;
    CI makes it on the first run. Next session: install Flutter first.

## To find out (needs Luca's devices)

- What the Jan 1 overhaul changed (a fresh backup from each device).
- How bookmarks behave across devices (slot clashes) once merged.
- Where JW Library for Windows keeps `userData.db` (Store app LocalState?).
- Whether JW Library on Android offers Ark in its backup share sheet.
- Whether `jwlibrary:///finder?bible=BBCCCVVV` links open a verse on both.
- The six highlight colours as JW Library shows them (for Ark's palette).
- Whether JW Library accepts a backup Ark wrote (first real round trip).
