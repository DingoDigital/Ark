import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/dart.dart';
import 'package:sqlite3/sqlite3.dart';

/// A made-up backup with the oddities real ones have. The tables follow
/// docs/FORMAT.md; every word in them is invented.
Uint8List madeUp({String device = 'Test phone', DateTime? made, int schema = 16, void Function(Database db)? also, Map<String, List<int>> files = const {}}) {
  final dir = Directory.systemTemp.createTempSync('made-up'), path = '${dir.path}/userData.db';
  final db = sqlite3.open(path);
  db.execute('''
pragma page_size = 1024; pragma journal_mode = wal; pragma user_version = $schema;
create table android_metadata (locale text); insert into android_metadata values ('en_US');
create table LastModified (LastModified text not null default (strftime('%Y-%m-%dT%H:%M:%SZ','now')));
create table Location (LocationId integer not null primary key, BookNumber integer, ChapterNumber integer, DocumentId integer, Track integer, IssueTagNumber integer not null default 0, KeySymbol text, MepsLanguage integer, Type integer not null, Title text,
  check ((Type = 0 and (DocumentId is not null and DocumentId != 0 or Track is not null or BookNumber is not null)) or Type in (1,2,3)));
create unique index loc1 on Location (KeySymbol, IssueTagNumber, MepsLanguage, BookNumber, ChapterNumber) where BookNumber is not null;
create table UserMark (UserMarkId integer not null primary key, ColorIndex integer not null, LocationId integer not null references Location, StyleIndex integer not null, UserMarkGuid text not null unique, Version integer not null);
create table BlockRange (BlockRangeId integer not null primary key, BlockType integer not null check (BlockType in (1,2)), Identifier integer not null, StartToken integer, EndToken integer, UserMarkId integer not null references UserMark);
create table Note (NoteId integer not null primary key, Guid text not null unique, UserMarkId integer references UserMark, LocationId integer references Location, Title text, Content text, LastModified text not null default (strftime('%Y-%m-%dT%H:%M:%SZ','now')), Created text not null default (strftime('%Y-%m-%dT%H:%M:%SZ','now')), BlockType integer not null default 0, BlockIdentifier integer,
  check ((BlockType = 0 and BlockIdentifier is null) or (BlockType in (1,2) and BlockIdentifier is not null)));
create table IndependentMedia (IndependentMediaId integer not null primary key, OriginalFilename text not null, FilePath text not null unique, MimeType text not null, Hash text not null);
create table PlaylistItemAccuracy (PlaylistItemAccuracyId integer not null primary key, Description text not null unique); insert into PlaylistItemAccuracy values (1,'Accurate'),(2,'NeedsUserVerification');
create table PlaylistItem (PlaylistItemId integer not null primary key, Label text not null, StartTrimOffsetTicks integer, EndTrimOffsetTicks integer, Accuracy integer not null references PlaylistItemAccuracy, EndAction integer not null, ThumbnailFilePath text references IndependentMedia (FilePath), check (length(Label) > 0), check (EndAction in (0,1,2,3)));
create table PlaylistItemIndependentMediaMap (PlaylistItemId integer not null references PlaylistItem, IndependentMediaId integer not null references IndependentMedia, DurationTicks integer not null, primary key (PlaylistItemId, IndependentMediaId)) without rowid;
create table PlaylistItemLocationMap (PlaylistItemId integer not null references PlaylistItem, LocationId integer not null references Location, MajorMultimediaType integer not null, BaseDurationTicks integer, primary key (PlaylistItemId, LocationId)) without rowid;
create table PlaylistItemMarker (PlaylistItemMarkerId integer not null primary key, PlaylistItemId integer not null references PlaylistItem, Label text not null, StartTimeTicks integer not null, DurationTicks integer not null, EndTransitionDurationTicks integer not null, unique (PlaylistItemId, StartTimeTicks));
create table PlaylistItemMarkerBibleVerseMap (PlaylistItemMarkerId integer not null references PlaylistItemMarker, VerseId integer not null, primary key (PlaylistItemMarkerId, VerseId)) without rowid;
create table PlaylistItemMarkerParagraphMap (PlaylistItemMarkerId integer not null references PlaylistItemMarker, MepsDocumentId integer not null, ParagraphIndex integer not null, MarkerIndexWithinParagraph integer not null, primary key (PlaylistItemMarkerId, MepsDocumentId, ParagraphIndex, MarkerIndexWithinParagraph)) without rowid;
create table Tag (TagId integer not null primary key, Type integer not null, Name text not null, unique (Type, Name), check (length(Name) > 0));
create table TagMap (TagMapId integer not null primary key, PlaylistItemId integer references PlaylistItem, LocationId integer references Location, NoteId integer references Note, TagId integer not null references Tag, Position integer not null, unique (TagId, Position), unique (TagId, NoteId),
  check ((NoteId is null and LocationId is null and PlaylistItemId is not null) or (NoteId is null and PlaylistItemId is null and LocationId is not null) or (PlaylistItemId is null and LocationId is null and NoteId is not null)));
create table Bookmark (BookmarkId integer not null primary key, LocationId integer not null references Location, PublicationLocationId integer not null references Location, Slot integer not null, Title text not null, Snippet text, BlockType integer not null default 0, BlockIdentifier integer, unique (PublicationLocationId, Slot));
create table InputField (LocationId integer not null references Location, TextTag text not null, Value text not null, primary key (LocationId, TextTag)) without rowid;
insert into LastModified values ('2026-12-01T10:00:00Z');
insert into Location values (1,45,12,null,null,0,'nwtsty',0,0,'Romans 12'),(2,null,null,2026242,null,20260100,'w',0,0,'A made-up article'),(3,null,null,null,null,0,'nwtsty',0,1,'Bible'),(4,19,1,null,null,0,'nwt',0,0,null);
insert into UserMark values (1,1,1,0,'M-1',1),(2,4,1,0,'M-2',1),(3,2,2,0,'M-3',0);
insert into BlockRange values (1,2,2,0,9,1),(2,2,3,0,4,1),(3,2,2,5,12,2),(4,1,7,0,20,3);
insert into Note values (1,'N-1',1,1,'On two verses','Line one
Line two','2026-11-02T08:00:00+00:00','2026-11-01T08:00:00+00:00',2,2),(2,'N-2',3,2,'','No title here','2026-11-02T08:00:00Z','2026-11-02T08:00:00Z',1,7),(3,'N-3',null,null,'On its own','','2026-11-03T08:00:00Z','2026-11-03T08:00:00Z',0,null),(4,'N-4',1,1,'Shares a highlight','x','2026-11-03T08:00:00Z','2026-11-03T08:00:00Z',2,2);
insert into IndependentMedia values (1,'a.jpg','6A1B.jpg','image/jpeg','abc');
insert into PlaylistItem values (1,'A made-up item',null,null,1,0,'6A1B.jpg');
insert into Tag values (1,0,'Favorite'),(2,1,'Talks'),(3,2,'My list'),(4,1,'Empty');
insert into TagMap values (1,null,3,null,1,0),(2,null,null,1,2,0),(3,null,null,2,2,1),(4,1,null,null,3,0);
insert into Bookmark values (1,1,3,0,'Romans 12','Made-up words',2,2);
insert into InputField values (2,'tt14','A typed answer');
''');
  also?.call(db);
  for (final t in ['Location', 'UserMark', 'BlockRange', 'Note', 'Tag', 'TagMap', 'Bookmark', 'InputField']) {
    for (final on in ['insert', 'update', 'delete']) {
      db.execute("create trigger Mod_${t}_$on after $on on $t begin update LastModified set LastModified = strftime('%Y-%m-%dT%H:%M:%SZ','now'); end");
    }
  }
  db.execute("create trigger NoInsert before insert on LastModified begin select raise(fail, 'no'); end; create trigger NoDelete before delete on LastModified begin select raise(fail, 'no'); end; pragma wal_checkpoint(truncate)");
  db.close();
  final bytes = File(path).readAsBytesSync();
  dir.deleteSync(recursive: true);
  return zipUp(bytes, device: device, made: made, schema: schema, files: files);
}

Uint8List zipUp(Uint8List db, {String device = 'Test phone', DateTime? made, int schema = 16, String? hash, Map<String, List<int>> files = const {}}) => ZipEncoder().encodeBytes([for (final e in files.entries) ArchiveFile.bytes(e.key, e.value)].fold(Archive(), (a, f) => a..addFile(f))
  ..addFile(ArchiveFile.string(
      'manifest.json',
      jsonEncode({
        'name': 'UserdataBackup_2026-12-01_Test.jwlibrary', 'creationDate': (made ?? DateTime.utc(2026, 12)).toIso8601String(), 'version': 1, 'type': 0, //
        'userDataBackup': {'lastModifiedDate': '2026-12-01T10:00:00Z', 'deviceName': device, 'databaseName': 'userData.db', 'hash': hash ?? [for (final b in const DartSha256().hashSync(db).bytes) b.toRadixString(16).padLeft(2, '0')].join(), 'schemaVersion': schema},
      })))
  ..addFile(ArchiveFile.bytes('userData.db', db))
  ..addFile(ArchiveFile.bytes('default_thumbnail.png', [1, 2, 3]))
  ..addFile(ArchiveFile.bytes('6A1B.jpg', [4, 5, 6])));
