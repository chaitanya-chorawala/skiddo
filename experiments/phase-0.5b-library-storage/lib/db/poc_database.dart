import 'package:drift/drift.dart';

part 'poc_database.g.dart';

/// Minimal feasibility schema for Phase 0.5b:
/// - Tracks (logical identity, metadata, availability, SHA-256 identity status)
/// - FileReferences (content:// URIs, file metadata, unique URI constraint)
/// - ScanState (singleton row tracking last scan watermark)
///
/// NOTE: Artists/albums remain nullable text fields on `Tracks` in this PoC
/// (normalized `artists`, `track_artists`, `albums` tables are recommended for
/// production once multi-artist credits and album-art caching enter scope).
@TableIndex(name: 'idx_tracks_sha256', columns: {#contentSha256})
@TableIndex(name: 'idx_tracks_candidate_key', columns: {#normalizedCandidateKey})
@TableIndex(name: 'idx_tracks_availability', columns: {#availabilityStatus})
class Tracks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get artist => text().nullable()();
  TextColumn get album => text().nullable()();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  IntColumn get trackNumber => integer().nullable()();
  IntColumn get year => integer().nullable()();

  /// Weak heuristic key ONLY (`normalized(title)|normalized(artist)`).
  /// Never treated as proof that two files contain identical audio.
  TextColumn get normalizedCandidateKey => text()();

  /// `available` | `missing` | `inaccessible`
  TextColumn get availabilityStatus => text().withDefault(const Constant('available'))();

  /// `pending` | `verified` | `error`
  TextColumn get hashStatus => text().withDefault(const Constant('pending'))();
  TextColumn get contentSha256 => text().nullable()();

  /// Added in schema v2 (migration test).
  TextColumn get hashError => text().nullable()();

  IntColumn get createdAtMs => integer()();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_file_refs_track_id', columns: {#trackId})
class FileReferences extends Table {
  TextColumn get id => text()();
  TextColumn get trackId => text().references(Tracks, #id, onDelete: KeyAction.cascade)();
  TextColumn get uri => text().unique()();
  IntColumn get mediaStoreId => integer().nullable()();
  TextColumn get mimeType => text().nullable()();
  IntColumn get fileSizeBytes => integer().withDefault(const Constant(0))();

  /// Android MediaStore DATE_MODIFIED is stored in seconds (not ms).
  IntColumn get dateModifiedSec => integer().withDefault(const Constant(0))();
  TextColumn get relativePath => text().nullable()();
  TextColumn get lastSeenScanId => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class ScanState extends Table {
  IntColumn get id => integer()();
  TextColumn get lastScanId => text().nullable()();
  IntColumn get lastScanStartedAtMs => integer().nullable()();
  IntColumn get lastScanCompletedAtMs => integer().nullable()();
  IntColumn get lastMaxDateModifiedSec => integer().withDefault(const Constant(0))();
  IntColumn get totalTracksIndexed => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Tracks, FileReferences, ScanState])
class PocDatabase extends _$PocDatabase {
  PocDatabase(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(tracks, tracks.hashError);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          await customStatement('PRAGMA journal_mode = WAL;');
        },
      );

  Future<Map<String, Object?>> inspectPragmas() async {
    final integrity = await customSelect('PRAGMA integrity_check;').getSingle();
    final pageSize = await customSelect('PRAGMA page_size;').getSingle();
    final journal = await customSelect('PRAGMA journal_mode;').getSingle();
    final fk = await customSelect('PRAGMA foreign_keys;').getSingle();
    final sqliteVer = await customSelect('SELECT sqlite_version() AS v;').getSingle();
    return {
      'sqlite_version': sqliteVer.read<String>('v'),
      'integrity_check': integrity.data.values.first,
      'db_page_size_bytes': pageSize.data.values.first,
      'journal_mode': journal.data.values.first,
      'foreign_keys': fk.data.values.first,
    };
  }
}

/// Normalizes text strictly for weak candidate grouping (never identity proof).
String buildCandidateKey(String? title, String? artist) {
  String norm(String? s) =>
      (s ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return '${norm(title)}|${norm(artist)}';
}
