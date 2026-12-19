import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skiddo_library_poc/db/poc_database.dart';
import 'package:skiddo_library_poc/platform/mediastore_client.dart';
import 'package:skiddo_library_poc/services/library_benchmark_service.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

class _FakeMediaStoreClient extends MediaStoreClient {
  List<MediaStoreAudioItem> items = [];
  Map<String, Sha256Result> hashes = {};
  bool permissionGranted = true;
  Object? queryError;
  int? failOnPageIndex;
  int? emptyIncompleteOnPageIndex;
  int _queryCallCount = 0;

  void resetQueryCounters() {
    _queryCallCount = 0;
  }

  @override
  Future<MediaPermissionStatus> getPermissionStatus() async {
    return MediaPermissionStatus(
      sdkInt: 37,
      requiredPermission: 'android.permission.READ_MEDIA_AUDIO',
      granted: permissionGranted,
      shouldShowRationale: false,
      status: permissionGranted ? 'granted' : 'denied',
    );
  }

  @override
  Future<MediaStorePageResult> queryAudioPage({
    int offset = 0,
    int limit = 100,
    int sinceDateModifiedSec = 0,
    int minDurationMs = 0,
    String? relativePathPrefix,
  }) async {
    final pageIndex = _queryCallCount++;
    if (queryError != null &&
        (failOnPageIndex == null || failOnPageIndex == pageIndex)) {
      throw queryError!;
    }
    if (emptyIncompleteOnPageIndex == pageIndex) {
      return const MediaStorePageResult(
        items: [],
        hasMore: true,
        elapsedMs: 1.0,
        queryMode: 'fake_in_memory',
      );
    }
    final filtered = items.where((i) {
      if (sinceDateModifiedSec > 0 &&
          i.dateModifiedSec < sinceDateModifiedSec) {
        return false;
      }
      if (minDurationMs > 0 && i.durationMs < minDurationMs) return false;
      if (relativePathPrefix != null &&
          relativePathPrefix.isNotEmpty &&
          !(i.relativePath?.startsWith(relativePathPrefix) ?? false)) {
        return false;
      }
      return true;
    }).toList();
    final slice = filtered.skip(offset).take(limit).toList();
    return MediaStorePageResult(
      items: slice,
      hasMore: offset + slice.length < filtered.length,
      elapsedMs: 1.0,
      queryMode: 'fake_in_memory',
    );
  }

  @override
  Future<Sha256Result> computeSha256(String uri) async {
    return hashes[uri] ??
        const Sha256Result(
          sha256: null,
          bytesRead: 0,
          elapsedMs: 0.1,
          error: 'FileNotFoundException: missing',
        );
  }
}

MediaStoreAudioItem _audioItem({
  required int id,
  required String title,
  String? artist = 'Test Artist',
  int size = 102400,
  int modifiedSec = 1000,
  int durationMs = 15000,
  String relativePath = 'Music/Test/',
}) => MediaStoreAudioItem(
  mediaStoreId: id,
  uri: 'content://media/external/audio/media/$id',
  title: title,
  artist: artist,
  album: 'Test Album',
  albumId: 1,
  durationMs: durationMs,
  mimeType: 'audio/mpeg',
  sizeBytes: size,
  dateModifiedSec: modifiedSec,
  trackNumber: id,
  year: 2026,
  isMusic: true,
  displayName: '$title.mp3',
  relativePath: relativePath,
);

void main() {
  group('PocDatabase integrity, constraints, and migration', () {
    test('creates v2 schema cleanly and reports pragmas on file DB', () async {
      final tmp = await Directory.systemTemp.createTemp('skiddo_05b_pragmas_');
      try {
        final dbFile = File(p.join(tmp.path, 'test.sqlite'));
        final db = PocDatabase(NativeDatabase(dbFile));
        final pragmas = await db.inspectPragmas();
        expect(pragmas['integrity_check'], 'ok');
        expect(pragmas['journal_mode'], 'wal');
        expect(pragmas['foreign_keys'], 1);
        expect(pragmas['db_page_size_bytes'], 4096);
        await db.close();
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('migrates schema v1 -> v2 preserving existing tracks', () async {
      final tmp = await Directory.systemTemp.createTemp('skiddo_05b_mig_');
      try {
        final dbFile = File(p.join(tmp.path, 'migrate.sqlite'));
        // Create raw v1 schema (without hash_error column).
        final raw = raw_sqlite.sqlite3.open(dbFile.path);
        raw.execute('''
          CREATE TABLE tracks (
            id TEXT NOT NULL PRIMARY KEY,
            title TEXT NOT NULL,
            artist TEXT,
            album TEXT,
            duration_ms INTEGER NOT NULL DEFAULT 0,
            track_number INTEGER,
            year INTEGER,
            normalized_candidate_key TEXT NOT NULL,
            availability_status TEXT NOT NULL DEFAULT 'available',
            hash_status TEXT NOT NULL DEFAULT 'pending',
            content_sha256 TEXT,
            created_at_ms INTEGER NOT NULL,
            updated_at_ms INTEGER NOT NULL
          );
          CREATE TABLE file_references (
            id TEXT NOT NULL PRIMARY KEY,
            track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
            uri TEXT NOT NULL UNIQUE,
            media_store_id INTEGER,
            mime_type TEXT,
            file_size_bytes INTEGER NOT NULL DEFAULT 0,
            date_modified_sec INTEGER NOT NULL DEFAULT 0,
            relative_path TEXT,
            last_seen_scan_id TEXT,
            is_active INTEGER NOT NULL DEFAULT 1
          );
          CREATE TABLE scan_state (
            id INTEGER NOT NULL PRIMARY KEY,
            last_scan_id TEXT,
            last_scan_started_at_ms INTEGER,
            last_scan_completed_at_ms INTEGER,
            last_max_date_modified_sec INTEGER NOT NULL DEFAULT 0,
            total_tracks_indexed INTEGER NOT NULL DEFAULT 0
          );
          INSERT INTO tracks (id, title, normalized_candidate_key, created_at_ms, updated_at_ms)
          VALUES ('trk_v1', 'Old Song', 'old song|', 100, 100);
          PRAGMA user_version = 1;
        ''');
        raw.close();

        final db = PocDatabase(NativeDatabase(dbFile));
        final migrated = await db.select(db.tracks).getSingle();
        expect(migrated.id, 'trk_v1');
        expect(migrated.title, 'Old Song');
        expect(migrated.hashError, isNull);

        await (db.update(db.tracks)..where((t) => t.id.equals('trk_v1'))).write(
          const TracksCompanion(hashError: Value('test_err')),
        );
        final updated = await db.select(db.tracks).getSingle();
        expect(updated.hashError, 'test_err');
        final pragmas = await db.inspectPragmas();
        expect(pragmas['integrity_check'], 'ok');
        await db.close();
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('enforces UNIQUE URI and cascades delete from tracks', () async {
      final db = PocDatabase(NativeDatabase.memory());
      await db
          .into(db.tracks)
          .insert(
            TracksCompanion.insert(
              id: 't1',
              title: 'Song 1',
              normalizedCandidateKey: 'song 1|',
              createdAtMs: 1,
              updatedAtMs: 1,
            ),
          );
      await db
          .into(db.fileReferences)
          .insert(
            FileReferencesCompanion.insert(
              id: 'r1',
              trackId: 't1',
              uri: 'content://media/external/audio/media/1',
            ),
          );
      expect(
        () => db
            .into(db.fileReferences)
            .insert(
              FileReferencesCompanion.insert(
                id: 'r2',
                trackId: 't1',
                uri: 'content://media/external/audio/media/1',
              ),
            ),
        throwsA(anything),
      );
      await (db.delete(db.tracks)..where((t) => t.id.equals('t1'))).go();
      expect(await db.select(db.fileReferences).get(), isEmpty);
      await db.close();
    });

    test(
      'rolls back interrupted transaction and preserves integrity after reopen',
      () async {
        final tmp = await Directory.systemTemp.createTemp('skiddo_05b_tx_');
        try {
          final dbFile = File(p.join(tmp.path, 'tx.sqlite'));
          final db1 = PocDatabase(NativeDatabase(dbFile));
          await db1
              .into(db1.tracks)
              .insert(
                TracksCompanion.insert(
                  id: 'committed_1',
                  title: 'Committed',
                  normalizedCandidateKey: 'committed|',
                  createdAtMs: 1,
                  updatedAtMs: 1,
                ),
              );

          try {
            await db1.transaction(() async {
              await db1
                  .into(db1.tracks)
                  .insert(
                    TracksCompanion.insert(
                      id: 'partial_2',
                      title: 'Should Roll Back',
                      normalizedCandidateKey: 'should roll back|',
                      createdAtMs: 2,
                      updatedAtMs: 2,
                    ),
                  );
              throw StateError('Simulated crash mid-write');
            });
          } catch (_) {}
          await db1.close();

          // Simulate app restart.
          final db2 = PocDatabase(NativeDatabase(dbFile));
          final rows = await db2.select(db2.tracks).get();
          expect(rows.map((r) => r.id).toList(), ['committed_1']);
          final pragmas = await db2.inspectPragmas();
          expect(pragmas['integrity_check'], 'ok');
          await db2.close();
        } finally {
          await tmp.delete(recursive: true);
        }
      },
    );
  });

  group('Reconciliation, duplicates, and false metadata collisions', () {
    test(
      'handles full scan, incremental scan, modify, delete, and SHA-256 identity',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(id: 1, title: 'Song A', modifiedSec: 100),
            _audioItem(
              id: 2,
              title: 'Song A',
              modifiedSec: 101,
            ), // same metadata, diff bytes!
            _audioItem(
              id: 3,
              title: 'Song A Copy',
              modifiedSec: 102,
            ), // diff name, same bytes as #1!
          ]
          ..hashes = {
            'content://media/external/audio/media/1': const Sha256Result(
              sha256: 'aaa111',
              bytesRead: 100,
              elapsedMs: 1,
            ),
            'content://media/external/audio/media/2': const Sha256Result(
              sha256: 'bbb222',
              bytesRead: 100,
              elapsedMs: 1,
            ),
            'content://media/external/audio/media/3': const Sha256Result(
              sha256: 'aaa111',
              bytesRead: 100,
              elapsedMs: 1,
            ),
          };
        final svc = LibraryBenchmarkService(db: db, client: fake);

        final full = await svc.scanMediaStore(incremental: false);
        expect(full['added'], 3);

        final hashRes = await svc.hashAllIndexedTracks();
        expect(hashRes['hashed'], 3);
        expect(hashRes['exact_sha256_duplicate_groups'], 1); // #1 and #3
        expect(
          hashRes['metadata_collision_different_audio_groups'],
          1,
        ); // #1 and #2

        // Incremental unchanged -> 0 added, 0 updated.
        final incr = await svc.scanMediaStore(incremental: true);
        expect(incr['added'], 0);
        expect(incr['updated'], 0);

        // Modify #1 and delete #3 -> full scan detects 1 updated, 1 missing.
        fake.items = [
          _audioItem(
            id: 1,
            title: 'Song A (Edited)',
            size: 204800,
            modifiedSec: 200,
          ),
          _audioItem(id: 2, title: 'Song A', modifiedSec: 101),
        ];
        final rescan = await svc.scanMediaStore(incremental: false);
        expect(rescan['updated'], 1);
        expect(rescan['missing_marked'], 1);

        await db.close();
      },
    );

    test(
      'aborts full scan without marking tracks missing when permission is denied',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(
              id: 1,
              title: 'Keep Me',
              artist: 'Artist A',
              modifiedSec: 100,
            ),
            _audioItem(
              id: 2,
              title: 'Keep Me Too',
              artist: 'Artist B',
              modifiedSec: 101,
            ),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);

        final initial = await svc.scanMediaStore(incremental: false);
        expect(initial['added'], 2);

        // Simulate Android 13+ silent empty cursor after permission revocation.
        fake.permissionGranted = false;
        fake.items = [];

        await expectLater(
          svc.scanMediaStore(incremental: false),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('PERMISSION_DENIED'),
            ),
          ),
        );

        final tracksAfter = await db.select(db.tracks).get();
        expect(tracksAfter, hasLength(2));
        expect(
          tracksAfter.every((t) => t.availabilityStatus == 'available'),
          isTrue,
        );

        final stateAfter = await (db.select(
          db.scanState,
        )..where((s) => s.id.equals(1))).getSingle();
        expect(stateAfter.lastMaxDateModifiedSec, 101);
        expect(stateAfter.totalTracksIndexed, 2);

        await db.close();
      },
    );

    test(
      'duration-filtered full scan does not mark excluded short tracks missing',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(
              id: 1,
              title: 'Short Track',
              durationMs: 15000,
              modifiedSec: 100,
            ),
            _audioItem(
              id: 2,
              title: 'Long Track',
              durationMs: 45000,
              modifiedSec: 101,
            ),
            _audioItem(
              id: 3,
              title: 'Full Track',
              durationMs: 180000,
              modifiedSec: 102,
            ),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);

        final initial = await svc.scanMediaStore(incremental: false);
        expect(initial['added'], 3);
        expect(initial['reconciliation_scope'], 'fullUnfiltered');

        // Update Long Track metadata to verify returned items are still reconciled.
        fake.items = [
          _audioItem(
            id: 1,
            title: 'Short Track',
            durationMs: 15000,
            modifiedSec: 100,
          ),
          _audioItem(
            id: 2,
            title: 'Long Track (Updated)',
            durationMs: 45000,
            size: 204800,
            modifiedSec: 200,
          ),
          _audioItem(
            id: 3,
            title: 'Full Track',
            durationMs: 180000,
            modifiedSec: 102,
          ),
        ];

        final filtered = await svc.scanMediaStore(
          incremental: false,
          minDurationMs: 30000,
        );
        expect(filtered['reconciliation_scope'], 'durationFiltered');
        expect(filtered['discovered'], 2);
        expect(filtered['updated'], 1);
        expect(filtered['unchanged'], 1);
        expect(filtered['missing_marked'], 0);

        final tracks = await db.select(db.tracks).get();
        final byTitle = {for (final t in tracks) t.title: t};
        expect(byTitle['Short Track']?.availabilityStatus, 'available');
        expect(
          byTitle['Long Track (Updated)']?.availabilityStatus,
          'available',
        );
        expect(byTitle['Full Track']?.availabilityStatus, 'available');

        final refs = await db.select(db.fileReferences).get();
        expect(refs.every((r) => r.isActive), isTrue);

        await db.close();
      },
    );

    test('unfiltered full scan marks genuinely absent track missing', () async {
      final db = PocDatabase(NativeDatabase.memory());
      final fake = _FakeMediaStoreClient()
        ..items = [
          _audioItem(id: 1, title: 'Present', modifiedSec: 100),
          _audioItem(id: 2, title: 'Deleted', modifiedSec: 101),
        ];
      final svc = LibraryBenchmarkService(db: db, client: fake);

      await svc.scanMediaStore(incremental: false);

      fake.items = [_audioItem(id: 1, title: 'Present', modifiedSec: 100)];
      final rescan = await svc.scanMediaStore(incremental: false);
      expect(rescan['reconciliation_scope'], 'fullUnfiltered');
      expect(rescan['discovered'], 1);
      expect(rescan['missing_marked'], 1);

      final tracks = await db.select(db.tracks).get();
      final byTitle = {for (final t in tracks) t.title: t};
      expect(byTitle['Present']?.availabilityStatus, 'available');
      expect(byTitle['Deleted']?.availabilityStatus, 'missing');

      await db.close();
    });

    test(
      'folder-scoped full scan reconciles only within scanned folder',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(
              id: 1,
              title: 'FolderA Keep',
              relativePath: 'Music/FolderA/',
            ),
            _audioItem(
              id: 2,
              title: 'FolderA Gone',
              relativePath: 'Music/FolderA/',
            ),
            _audioItem(
              id: 3,
              title: 'FolderB Keep',
              relativePath: 'Music/FolderB/',
            ),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);

        await svc.scanMediaStore(incremental: false);

        fake.items = [
          _audioItem(
            id: 1,
            title: 'FolderA Keep',
            relativePath: 'Music/FolderA/',
          ),
          _audioItem(
            id: 3,
            title: 'FolderB Keep',
            relativePath: 'Music/FolderB/',
          ),
        ];
        final rescan = await svc.scanMediaStore(
          incremental: false,
          relativePathPrefix: 'Music/FolderA/',
        );
        expect(rescan['reconciliation_scope'], 'fullFolderScoped');
        expect(rescan['discovered'], 1);
        expect(rescan['missing_marked'], 1);

        final tracks = await db.select(db.tracks).get();
        final byTitle = {for (final t in tracks) t.title: t};
        expect(byTitle['FolderA Keep']?.availabilityStatus, 'available');
        expect(byTitle['FolderA Gone']?.availabilityStatus, 'missing');
        expect(byTitle['FolderB Keep']?.availabilityStatus, 'available');

        await db.close();
      },
    );

    test('incremental scan never marks absent tracks missing', () async {
      final db = PocDatabase(NativeDatabase.memory());
      final fake = _FakeMediaStoreClient()
        ..items = [
          _audioItem(id: 1, title: 'Older Track', modifiedSec: 100),
          _audioItem(id: 2, title: 'Latest Track', modifiedSec: 200),
        ];
      final svc = LibraryBenchmarkService(db: db, client: fake);

      await svc.scanMediaStore(incremental: false);

      final incr = await svc.scanMediaStore(incremental: true);
      expect(incr['reconciliation_scope'], 'incremental');
      expect(incr['discovered'], 1);
      expect(incr['missing_marked'], 0);

      final tracks = await db.select(db.tracks).get();
      expect(tracks.every((t) => t.availabilityStatus == 'available'), isTrue);

      await db.close();
    });

    test(
      'failed or incomplete paginated scan performs no destructive reconciliation',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(id: 1, title: 'Track 1', modifiedSec: 100),
            _audioItem(id: 2, title: 'Track 2', modifiedSec: 101),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);

        await svc.scanMediaStore(incremental: false);

        // Case A: query failure on page 2 (after page 1 succeeded).
        fake
          ..resetQueryCounters()
          ..queryError = StateError('Simulated MediaStore failure')
          ..failOnPageIndex = 1;
        await expectLater(
          svc.scanMediaStore(incremental: false, pageSize: 1),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('Simulated MediaStore failure'),
            ),
          ),
        );

        // Case B: incomplete pagination (empty page while hasMore == true).
        fake
          ..resetQueryCounters()
          ..queryError = null
          ..failOnPageIndex = null
          ..emptyIncompleteOnPageIndex = 1;
        await expectLater(
          svc.scanMediaStore(incremental: false, pageSize: 1),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('INCOMPLETE_SCAN'),
            ),
          ),
        );

        final tracksAfter = await db.select(db.tracks).get();
        expect(tracksAfter, hasLength(2));
        expect(
          tracksAfter.every((t) => t.availabilityStatus == 'available'),
          isTrue,
        );
        final refsAfter = await db.select(db.fileReferences).get();
        expect(refsAfter.every((r) => r.isActive), isTrue);

        await db.close();
      },
    );
  });

  group('Global scan watermark safety', () {
    Future<void> seedWatermark(PocDatabase db, int sec) async {
      await db
          .into(db.scanState)
          .insertOnConflictUpdate(
            ScanStateCompanion.insert(
              id: const Value(1),
              lastMaxDateModifiedSec: Value(sec),
              totalTracksIndexed: const Value(0),
            ),
          );
    }

    Future<int> readWatermark(PocDatabase db) async {
      final row = await (db.select(
        db.scanState,
      )..where((s) => s.id.equals(1))).getSingle();
      return row.lastMaxDateModifiedSec;
    }

    test('folder-scoped scan cannot advance global watermark', () async {
      final db = PocDatabase(NativeDatabase.memory());
      final fake = _FakeMediaStoreClient()
        ..items = [
          _audioItem(
            id: 1,
            title: 'Folder A New',
            modifiedSec: 500,
            relativePath: 'Music/FolderA/',
          ),
        ];
      final svc = LibraryBenchmarkService(db: db, client: fake);
      await seedWatermark(db, 100);

      final res = await svc.scanMediaStore(
        incremental: false,
        relativePathPrefix: 'Music/FolderA/',
      );
      expect(res['reconciliation_scope'], 'fullFolderScoped');
      expect(res['discovered'], 1);
      expect(res['watermark_advanced'], isFalse);
      expect(await readWatermark(db), 100);

      await db.close();
    });

    test('duration-filtered scan cannot advance global watermark', () async {
      final db = PocDatabase(NativeDatabase.memory());
      final fake = _FakeMediaStoreClient()
        ..items = [
          _audioItem(
            id: 1,
            title: 'Long Track',
            durationMs: 60000,
            modifiedSec: 500,
          ),
        ];
      final svc = LibraryBenchmarkService(db: db, client: fake);
      await seedWatermark(db, 100);

      final res = await svc.scanMediaStore(
        incremental: false,
        minDurationMs: 30000,
      );
      expect(res['reconciliation_scope'], 'durationFiltered');
      expect(res['discovered'], 1);
      expect(res['watermark_advanced'], isFalse);
      expect(await readWatermark(db), 100);

      await db.close();
    });

    test('incremental scan cannot advance global watermark', () async {
      final db = PocDatabase(NativeDatabase.memory());
      final fake = _FakeMediaStoreClient()
        ..items = [_audioItem(id: 1, title: 'Newer Track', modifiedSec: 500)];
      final svc = LibraryBenchmarkService(db: db, client: fake);
      await seedWatermark(db, 100);

      final res = await svc.scanMediaStore(incremental: true);
      expect(res['reconciliation_scope'], 'incremental');
      expect(res['discovered'], 1);
      expect(res['watermark_advanced'], isFalse);
      expect(await readWatermark(db), 100);

      await db.close();
    });

    test(
      'complete unfiltered multi-page scan advances watermark to max timestamp',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(id: 1, title: 'Track 200', modifiedSec: 200),
            _audioItem(id: 2, title: 'Track 350', modifiedSec: 350),
            _audioItem(id: 3, title: 'Track 500', modifiedSec: 500),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);
        await seedWatermark(db, 100);

        final res = await svc.scanMediaStore(incremental: false, pageSize: 1);
        expect(res['reconciliation_scope'], 'fullUnfiltered');
        expect(res['discovered'], 3);
        expect(res['watermark_advanced'], isTrue);
        expect(res['last_max_date_modified_sec'], 500);
        expect(await readWatermark(db), 500);

        await db.close();
      },
    );

    test('failed full scan does not advance watermark', () async {
      final db = PocDatabase(NativeDatabase.memory());
      final fake = _FakeMediaStoreClient()
        ..items = [
          _audioItem(id: 1, title: 'Page 1', modifiedSec: 500),
          _audioItem(id: 2, title: 'Page 2', modifiedSec: 600),
        ]
        ..queryError = StateError('Simulated page 2 failure')
        ..failOnPageIndex = 1;
      final svc = LibraryBenchmarkService(db: db, client: fake);
      await seedWatermark(db, 100);

      await expectLater(
        svc.scanMediaStore(incremental: false, pageSize: 1),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('Simulated page 2 failure'),
          ),
        ),
      );
      expect(await readWatermark(db), 100);
      expect(await db.select(db.tracks).get(), isEmpty);

      await db.close();
    });

    test('incomplete pagination does not advance watermark', () async {
      final db = PocDatabase(NativeDatabase.memory());
      final fake = _FakeMediaStoreClient()
        ..items = [
          _audioItem(id: 1, title: 'Page 1', modifiedSec: 500),
          _audioItem(id: 2, title: 'Page 2', modifiedSec: 600),
        ]
        ..emptyIncompleteOnPageIndex = 1;
      final svc = LibraryBenchmarkService(db: db, client: fake);
      await seedWatermark(db, 100);

      await expectLater(
        svc.scanMediaStore(incremental: false, pageSize: 1),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('INCOMPLETE_SCAN'),
          ),
        ),
      );
      expect(await readWatermark(db), 100);
      expect(await db.select(db.tracks).get(), isEmpty);

      await db.close();
    });

    test(
      'failed database operation rolls back transaction and preserves watermark',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(id: 1, title: 'First Track', modifiedSec: 300),
            _audioItem(id: 2, title: 'Failing Track', modifiedSec: 500),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);
        await seedWatermark(db, 100);

        // Force SQLite to abort inside the scan transaction after row 1 inserts.
        await db.customStatement('''
          CREATE TRIGGER fail_second_ref
          BEFORE INSERT ON file_references
          WHEN NEW.media_store_id = 2
          BEGIN
            SELECT RAISE(ABORT, 'Simulated DB write failure');
          END;
        ''');

        await expectLater(
          svc.scanMediaStore(incremental: false),
          throwsA(anything),
        );
        expect(await readWatermark(db), 100);
        expect(await db.select(db.tracks).get(), isEmpty);
        expect(await db.select(db.fileReferences).get(), isEmpty);
        final pragmas = await db.inspectPragmas();
        expect(pragmas['integrity_check'], 'ok');

        await db.close();
      },
    );

    test(
      'watermark never moves backwards or resets on empty library',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [_audioItem(id: 1, title: 'Older Track', modifiedSec: 350)];
        final svc = LibraryBenchmarkService(db: db, client: fake);
        await seedWatermark(db, 500);

        final res = await svc.scanMediaStore(incremental: false);
        expect(res['reconciliation_scope'], 'fullUnfiltered');
        expect(res['watermark_advanced'], isFalse);
        expect(await readWatermark(db), 500);

        fake.items = [];
        await expectLater(
          svc.scanMediaStore(incremental: false),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('EMPTY_SCAN_SAFETY_ABORT'),
            ),
          ),
        );
        expect(await readWatermark(db), 500);
        final remainingTracks = await db.select(db.tracks).get();
        expect(remainingTracks.single.availabilityStatus, 'available');

        await db.close();
      },
    );

    test(
      'unexpected empty full scan aborts with EMPTY_SCAN_SAFETY_ABORT and preserves state',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(id: 1, title: 'Keep 1', modifiedSec: 100),
            _audioItem(id: 2, title: 'Keep 2', modifiedSec: 200),
            _audioItem(id: 3, title: 'Keep 3', modifiedSec: 300),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);

        await svc.scanMediaStore(incremental: false);
        await db
            .into(db.scanState)
            .insertOnConflictUpdate(
              ScanStateCompanion.insert(
                id: const Value(1),
                lastScanId: const Value('scan_sentinel'),
                lastScanCompletedAtMs: const Value(123456),
                lastMaxDateModifiedSec: const Value(500),
                totalTracksIndexed: const Value(3),
              ),
            );

        // MediaStore returns an empty completed result unexpectedly.
        fake.items = [];
        await expectLater(
          svc.scanMediaStore(incremental: false),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('EMPTY_SCAN_SAFETY_ABORT'),
            ),
          ),
        );

        final tracks = await db.select(db.tracks).get();
        expect(tracks, hasLength(3));
        expect(
          tracks.every((t) => t.availabilityStatus == 'available'),
          isTrue,
        );
        final refs = await db.select(db.fileReferences).get();
        expect(refs, hasLength(3));
        expect(refs.every((r) => r.isActive), isTrue);

        final stateAfter = await (db.select(
          db.scanState,
        )..where((s) => s.id.equals(1))).getSingle();
        expect(stateAfter.lastMaxDateModifiedSec, 500);
        expect(stateAfter.lastScanId, 'scan_sentinel');
        expect(stateAfter.lastScanCompletedAtMs, 123456);

        await db.close();
      },
    );

    test(
      'legitimately empty library completes safely and preserves existing watermark',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()..items = [];
        final svc = LibraryBenchmarkService(db: db, client: fake);
        await seedWatermark(db, 250);

        final res = await svc.scanMediaStore(incremental: false);
        expect(res['reconciliation_scope'], 'fullUnfiltered');
        expect(res['discovered'], 0);
        expect(res['missing_marked'], 0);
        expect(res['watermark_advanced'], isFalse);
        expect(await readWatermark(db), 250);
        expect(await db.select(db.tracks).get(), isEmpty);
        expect(await db.select(db.fileReferences).get(), isEmpty);

        await db.close();
      },
    );

    test(
      'existing tracks survive simulated empty/null MediaStore cursor',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(id: 1, title: 'Track A', modifiedSec: 120),
            _audioItem(id: 2, title: 'Track B', modifiedSec: 240),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);
        await svc.scanMediaStore(incremental: false);

        // Native null cursor currently surfaces as an empty page with hasMore=false.
        fake.items = [];
        await expectLater(
          svc.scanMediaStore(incremental: false),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('EMPTY_SCAN_SAFETY_ABORT'),
            ),
          ),
        );

        final tracks = await db.select(db.tracks).get();
        expect(tracks, hasLength(2));
        expect(
          tracks.every((t) => t.availabilityStatus == 'available'),
          isTrue,
        );
        final refs = await db.select(db.fileReferences).get();
        expect(refs, hasLength(2));
        expect(refs.every((r) => r.isActive), isTrue);
        expect(await readWatermark(db), 240);

        await db.close();
      },
    );

    test(
      'cross-folder discovery regression: folder-scoped scan does not hide newer track in another folder',
      () async {
        final db = PocDatabase(NativeDatabase.memory());
        final fake = _FakeMediaStoreClient()
          ..items = [
            _audioItem(
              id: 1,
              title: 'Folder A Track',
              modifiedSec: 500,
              relativePath: 'Music/FolderA/',
            ),
          ];
        final svc = LibraryBenchmarkService(db: db, client: fake);
        await seedWatermark(db, 100);

        final folderScan = await svc.scanMediaStore(
          incremental: false,
          relativePathPrefix: 'Music/FolderA/',
        );
        expect(folderScan['reconciliation_scope'], 'fullFolderScoped');
        expect(folderScan['added'], 1);
        expect(await readWatermark(db), 100);

        // New track arrives in Folder B with timestamp between 100 and 500.
        fake.items = [
          _audioItem(
            id: 1,
            title: 'Folder A Track',
            modifiedSec: 500,
            relativePath: 'Music/FolderA/',
          ),
          _audioItem(
            id: 2,
            title: 'Folder B Track',
            modifiedSec: 300,
            relativePath: 'Music/FolderB/',
          ),
        ];

        final incr = await svc.scanMediaStore(incremental: true);
        expect(incr['reconciliation_scope'], 'incremental');
        expect(incr['since_date_modified_sec'], 100);
        expect(incr['added'], 1);
        expect(await readWatermark(db), 100);

        final tracks = await db.select(db.tracks).get();
        expect(tracks.map((t) => t.title).toSet(), {
          'Folder A Track',
          'Folder B Track',
        });

        await db.close();
      },
    );
  });

  group('Desktop Drift/SQLite benchmarks (100 / 500 / 1,000 tracks)', () {
    for (final n in [100, 500, 1000]) {
      test('benchmarks $n synthetic rows on file DB', () async {
        final tmp = await Directory.systemTemp.createTemp('skiddo_05b_bench_');
        try {
          final db = PocDatabase(
            NativeDatabase(File(p.join(tmp.path, 'bench.sqlite'))),
          );
          final svc = LibraryBenchmarkService(
            db: db,
            client: _FakeMediaStoreClient(),
          );
          final res = await svc.runSyntheticDbBenchmark(n);
          // ignore: avoid_print
          print('DESKTOP_DB_BENCH_$n: $res');
          expect(res['select_all_rows'], n);
          await db.close();
        } finally {
          await tmp.delete(recursive: true);
        }
      });
    }
  });
}
