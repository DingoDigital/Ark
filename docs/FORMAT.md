# The .jwlibrary backup format

Worked out from a real backup made by JW Library for Windows on 2026-12-28
(schema version 16). Only the structure is recorded here, never content.
Confirm against each new JW Library version: `tool/inspect_backup.py`
prints this kind of summary for any backup without showing any text.

## The file

A zip holding:

- `manifest.json`
- `userData.db`: SQLite, `PRAGMA user_version` = 16, page size 1024, WAL
  header. `android_metadata` table (`locale`, e.g. `en_US`) even when made
  on Windows.
- `default_thumbnail.png`
- Any picture files the database points to (`IndependentMedia.FilePath`),
  named by GUID, with or without `.jpg`.

```json
{
  "name": "UserdataBackup_<yyyy-mm-dd>_<DEVICE>.jwlibrary",
  "creationDate": "2026-12-28T21:53:09.3134326-05:00",
  "version": 1,
  "type": 0,
  "userDataBackup": {
    "lastModifiedDate": "<same as the LastModified table>",
    "deviceName": "<device>",
    "databaseName": "userData.db",
    "hash": "<SHA-256 of userData.db, hex>",
    "schemaVersion": 16
  }
}
```

The hash is checked: it is the SHA-256 of the exact `userData.db` bytes
(confirmed). An export must write the database, then hash it.

## Tables (schema 16)

| Table | What it is | Key for merging |
|---|---|---|
| `Location` | A place: Bible chapter, publication document, publication, or media. Type 0 = document/Bible, 1 = publication, 2/3 = media | natural key: KeySymbol, IssueTagNumber, MepsLanguage, BookNumber, ChapterNumber, DocumentId, Track, Type (see its unique indexes) |
| `UserMark` | A highlight. `ColorIndex` 1–6, `StyleIndex` (0 seen), `Version` 0/1, `LocationId` | `UserMarkGuid` |
| `BlockRange` | The words a highlight covers: `BlockType` 1 = paragraph, 2 = verse; `Identifier` = paragraph or verse number; `StartToken`/`EndToken` word positions. Up to 4 per highlight seen | belongs to its UserMark |
| `Note` | `Guid`, `Title`, `Content` (plain text, newlines allowed, no markup), `Created`, `LastModified`, `UserMarkId` (the highlight that colours it), `LocationId`, `BlockType` 0/1/2 + `BlockIdentifier` (paragraph or verse) | `Guid` |
| `Tag` | Type 0 = Favourites, 1 = user tags, 2 = playlists; `Name` | Type + Name |
| `TagMap` | Tag on exactly one of a note, a location or a playlist item; `Position` = order within the tag, unique per tag | tag + target |
| `Bookmark` | Per publication, `Slot` 0–9 (unique per publication), `Title`, `Snippet`, block | publication + slot |
| `InputField` | Text typed into fill-in fields of publications (`TextTag` like `tt14`: the id of the box in the page, the same in the EPUB and the .jwpub). One text to a box. A tick is a box too: carried, not shown | location + TextTag |
| `IndependentMedia` | Files in the zip: `OriginalFilename`, `FilePath`, `MimeType`, `Hash` | `Hash` / `FilePath` |
| `PlaylistItem` + `PlaylistItemAccuracy`, `PlaylistItemIndependentMediaMap`, `PlaylistItemLocationMap`, `PlaylistItemMarker`, `…MarkerBibleVerseMap`, `…MarkerParagraphMap` | Playlists (a playlist is a Tag of type 2) | via their tag and media |
| `LastModified` | One row; triggers update it on every change; inserts and deletes are refused by triggers | — |

Things worth knowing:

- Integer ids are local to each device. Only GUIDs and natural keys travel.
- A note's colour is its highlight's `ColorIndex`; a note without
  `UserMarkId` shows plain. One without highlighted words gets its colour from
  a `UserMark` without any `BlockRange` (as JWLManager does): Ark writes that
  for a coloured note with a place, under a GUID made from the note's, and reads
  it back as only a colour. A note with no place at all stays plain there. Seen: notes with no place at all (standalone),
  notes on a whole document, on a paragraph (BlockType 1) and on a verse
  (BlockType 2). Two notes can share one highlight.
- A note on a Bible chapter with BlockType 0 isn't shown at the chapter in JW
  Library (Luca, 2026-12-30). One he put on a whole chapter in Ark goes into the
  file on verse 1 (`_onFirst`); in Ark it stays on the chapter. One JW Library
  made that way itself isn't touched. Notes on a whole document stay without a
  block: JW Library makes those itself.
- Bible locations: KeySymbol `nwtsty` / `nwt`, BookNumber 1–66,
  ChapterNumber, MepsLanguage 0 = English.
- Timestamps come in two styles in the same table (`…+00:00` and `…Z`):
  keep them exactly as found.
- Colour order in JW Library: 1 yellow, 2 green, 3 blue, 4 pink, 5 orange,
  6 purple (to confirm on screen).
- The schema's CHECK constraints and triggers must be reproduced exactly
  in an export; easiest is to copy the `sqlite_master` SQL of the version
  being written.

## Since January 2027

Seen in an Android backup of the new JW Library (2027-01-01):
- The manifest says `"version": 2` (was 1), and `creationDate` ends in `Z`. Schema and `user_version` stay 16.
- A table more, `_sqlx_migrations`, with one row ("initial schema"); `sqlite_stat1` and `4` as well.
- Every time in `Note` was written anew as `…:ss.000Z`. The same moment written another way is no
  change (`_times` in `lib/vault/intake.dart`).
- `deviceName` is only "Android", whatever the device. Ark asks which JW Library it's from when it
  isn't certain (`Ark.whose`), and remembers what it was told.
- Ark's file for it keeps all that as it came. Not yet tried: restoring one into the new app.

## Restoring

Opening a `.jwlibrary` in JW Library offers a restore, which **replaces all
of that device's data**. So Ark always exports the full merged set, and
takes in that device's newest backup first.

A note moved in Ark (`moved`) gets a new `LocationId` and block and leaves its
`UserMark`; the highlight stays. A highlight's words change only where
a new one made in Ark took some of them (`resized`). Nothing else may move. A bookmark
changes only where Luca picked another device's for its place. Everything on his
own files is left out: JW Library doesn't know those places. `_prove` checks all
of it.
