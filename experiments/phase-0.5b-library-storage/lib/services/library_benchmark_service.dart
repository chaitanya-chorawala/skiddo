import 'dart:async';

import 'package:drift/drift.dart';

import '../db/poc_database.dart';
import '../platform/mediastore_client.dart';

/// Explicit reconciliation policy derived from a scan's discovery scope.
enum ScanReconciliationScope {
  /// Complete scan with no folder or duration filter: reconcile all active tracks.
  fullUnfiltered,

  /// Complete scan scoped to a folder prefix with no duration filter.
  fullFolderScoped,

  /// Scan excluded tracks via minDurationMs > 0: do not mark absent tracks missing.
  durationFiltered,

  /// Incremental scan (DATE_MODIFIED >= watermark): do not mark absent tracks missing.
  incremental,
}

/// Benchmark & reconciliation logic shared between device PoC and unit tests.
class LibraryBenchmarkService {
  LibraryBenchmarkService({required this.db, required this.client});

  final PocDatabase db;
  final MediaStoreClient client;

  /// Runs a full or incremental paginated MediaStore scan into Drift.
  Future<Map<String, Object?>> scanMediaStore({
    required bool incremental,
    int pageSize = 100,
    int minDurationMs = 0,
    String? relativePathPrefix,
  }) async {
    final perm = await client.getPermissionStatus();
    if (!perm.granted) {
      throw StateError(
        'PERMISSION_DENIED: ${perm.requiredPermission} is ${perm.status}',
      );
    }

    final totalSw = Stopwatch()..start();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final scanId = 'scan_$nowMs';

    final state = await (db.select(
      db.scanState,
    )..where((s) => s.id.equals(1))).getSingleOrNull();
    final sinceSec = incremental ? (state?.lastMaxDateModifiedSec ?? 0) : 0;
    final trimmedPrefix = relativePathPrefix?.trim();
    final hasFolderScope = trimmedPrefix != null && trimmedPrefix.isNotEmpty;
    final hasDurationFilter = minDurationMs > 0;

    final ScanReconciliationScope reconciliationScope;
    if (incremental) {
      reconciliationScope = ScanReconciliationScope.incremental;
    } else if (hasDurationFilter) {
      reconciliationScope = ScanReconciliationScope.durationFiltered;
    } else if (hasFolderScope) {
      reconciliationScope = ScanReconciliationScope.fullFolderScoped;
    } else {
      reconciliationScope = ScanReconciliationScope.fullUnfiltered;
    }

    final allItems = <MediaStoreAudioItem>[];
    var offset = 0;
    var queryMs = 0.0;
    var queryMode = 'unknown';
    var scanComplete = false;

    while (true) {
      final page = await client.queryAudioPage(
        offset: offset,
        limit: pageSize,
        sinceDateModifiedSec: sinceSec,
        minDurationMs: minDurationMs,
        relativePathPrefix: hasFolderScope ? trimmedPrefix : null,
      );
      queryMs += page.elapsedMs;
      queryMode = page.queryMode;
      if (page.items.isEmpty && page.hasMore) {
        throw StateError(
          'INCOMPLETE_SCAN: pagination returned an empty page while hasMore=true',
        );
      }
      allItems.addAll(page.items);
      if (!page.hasMore) {
        scanComplete = true;
        break;
      }
      offset += page.items.length;
    }

    final dbSw = Stopwatch()..start();
    var added = 0;
    var updated = 0;
    var unchanged = 0;
    var missingMarked = 0;
    final previousWatermarkSec = state?.lastMaxDateModifiedSec ?? 0;
    final canAdvanceWatermark =
        scanComplete &&
        reconciliationScope == ScanReconciliationScope.fullUnfiltered &&
        allItems.isNotEmpty;
    var maxModSec = previousWatermarkSec;

    await db.transaction(() async {
      final existingRefs = await db.select(db.fileReferences).get();
      final activeRefCount = existingRefs.where((r) => r.isActive).length;
      if (reconciliationScope == ScanReconciliationScope.fullUnfiltered &&
          allItems.isEmpty &&
          activeRefCount > 0) {
        throw StateError(
          'EMPTY_SCAN_SAFETY_ABORT: full unfiltered scan returned 0 items '
          'while $activeRefCount active file reference(s) exist',
        );
      }
      final byUri = {for (final r in existingRefs) r.uri: r};
      final seenUris = <String>{};

      for (final item in allItems) {
        seenUris.add(item.uri);
        if (canAdvanceWatermark && item.dateModifiedSec > maxModSec) {
          maxModSec = item.dateModifiedSec;
        }
        final title = (item.title?.trim().isNotEmpty ?? false)
            ? item.title!.trim()
            : (item.displayName ?? 'Untitled');
        final existing = byUri[item.uri];
        if (existing == null) {
          final trackId = 'trk_${item.mediaStoreId}_${nowMs}_$added';
          await db
              .into(db.tracks)
              .insert(
                TracksCompanion.insert(
                  id: trackId,
                  title: title,
                  artist: Value(item.artist),
                  album: Value(item.album),
                  durationMs: Value(item.durationMs),
                  trackNumber: Value(item.trackNumber),
                  year: Value(item.year),
                  normalizedCandidateKey: buildCandidateKey(title, item.artist),
                  availabilityStatus: const Value('available'),
                  hashStatus: const Value('pending'),
                  createdAtMs: nowMs,
                  updatedAtMs: nowMs,
                ),
              );
          await db
              .into(db.fileReferences)
              .insert(
                FileReferencesCompanion.insert(
                  id: 'ref_${item.mediaStoreId}',
                  trackId: trackId,
                  uri: item.uri,
                  mediaStoreId: Value(item.mediaStoreId),
                  mimeType: Value(item.mimeType),
                  fileSizeBytes: Value(item.sizeBytes),
                  dateModifiedSec: Value(item.dateModifiedSec),
                  relativePath: Value(item.relativePath),
                  lastSeenScanId: Value(scanId),
                  isActive: const Value(true),
                ),
              );
          added++;
        } else if (existing.fileSizeBytes != item.sizeBytes ||
            existing.dateModifiedSec != item.dateModifiedSec) {
          await (db.update(
            db.tracks,
          )..where((t) => t.id.equals(existing.trackId))).write(
            TracksCompanion(
              title: Value(title),
              artist: Value(item.artist),
              album: Value(item.album),
              durationMs: Value(item.durationMs),
              normalizedCandidateKey: Value(
                buildCandidateKey(title, item.artist),
              ),
              availabilityStatus: const Value('available'),
              hashStatus: const Value('pending'),
              updatedAtMs: Value(nowMs),
            ),
          );
          await (db.update(
            db.fileReferences,
          )..where((r) => r.id.equals(existing.id))).write(
            FileReferencesCompanion(
              fileSizeBytes: Value(item.sizeBytes),
              dateModifiedSec: Value(item.dateModifiedSec),
              lastSeenScanId: Value(scanId),
              isActive: const Value(true),
            ),
          );
          updated++;
        } else {
          await (db.update(db.fileReferences)
                ..where((r) => r.id.equals(existing.id)))
              .write(FileReferencesCompanion(lastSeenScanId: Value(scanId)));
          unchanged++;
        }
      }

      final canReconcileMissing =
          scanComplete &&
          (reconciliationScope == ScanReconciliationScope.fullUnfiltered ||
              reconciliationScope == ScanReconciliationScope.fullFolderScoped);

      if (canReconcileMissing) {
        for (final ref in existingRefs) {
          final inScope =
              reconciliationScope == ScanReconciliationScope.fullUnfiltered ||
              (ref.relativePath?.startsWith(trimmedPrefix!) ?? false);
          if (inScope && ref.isActive && !seenUris.contains(ref.uri)) {
            await (db.update(db.fileReferences)
                  ..where((r) => r.id.equals(ref.id)))
                .write(const FileReferencesCompanion(isActive: Value(false)));
            await (db.update(
              db.tracks,
            )..where((t) => t.id.equals(ref.trackId))).write(
              TracksCompanion(
                availabilityStatus: const Value('missing'),
                updatedAtMs: Value(nowMs),
              ),
            );
            missingMarked++;
          }
        }
      }

      final totalCount = await db.tracks.count().getSingle();
      await db
          .into(db.scanState)
          .insertOnConflictUpdate(
            ScanStateCompanion.insert(
              id: const Value(1),
              lastScanId: Value(scanId),
              lastScanStartedAtMs: Value(nowMs),
              lastScanCompletedAtMs: Value(
                DateTime.now().millisecondsSinceEpoch,
              ),
              lastMaxDateModifiedSec: Value(
                canAdvanceWatermark ? maxModSec : previousWatermarkSec,
              ),
              totalTracksIndexed: Value(totalCount),
            ),
          );
    });
    dbSw.stop();
    totalSw.stop();

    final persistedWatermarkSec = canAdvanceWatermark
        ? maxModSec
        : previousWatermarkSec;

    return {
      'mode': incremental ? 'incremental' : 'full',
      'reconciliation_scope': reconciliationScope.name,
      'query_mode': queryMode,
      'discovered': allItems.length,
      'added': added,
      'updated': updated,
      'unchanged': unchanged,
      'missing_marked': missingMarked,
      'mediastore_query_ms': double.parse(queryMs.toStringAsFixed(2)),
      'db_write_ms': dbSw.elapsedMilliseconds,
      'total_ms': totalSw.elapsedMilliseconds,
      'since_date_modified_sec': sinceSec,
      'last_max_date_modified_sec': persistedWatermarkSec,
      'watermark_advanced': persistedWatermarkSec > previousWatermarkSec,
    };
  }

  /// Streams full-file SHA-256 across all indexed active file references.
  Future<Map<String, Object?>> hashAllIndexedTracks() async {
    final refs = await (db.select(
      db.fileReferences,
    )..where((r) => r.isActive.equals(true))).get();
    final perm = await client.getPermissionStatus();
    if (!perm.granted) {
      throw StateError(
        'PERMISSION_DENIED: ${perm.requiredPermission} is ${perm.status}',
      );
    }

    final totalSw = Stopwatch()..start();
    var hashed = 0;
    var failed = 0;
    var totalBytes = 0;
    final perMime = <String, Map<String, num>>{};

    for (final ref in refs) {
      final res = await client.computeSha256(ref.uri);
      final mime = ref.mimeType ?? 'unknown';
      final bucket = perMime.putIfAbsent(
        mime,
        () => {'count': 0, 'bytes': 0, 'ms': 0.0},
      );
      if (res.sha256 != null) {
        hashed++;
        totalBytes += res.bytesRead;
        bucket['count'] = (bucket['count'] ?? 0) + 1;
        bucket['bytes'] = (bucket['bytes'] ?? 0) + res.bytesRead;
        bucket['ms'] = (bucket['ms'] ?? 0.0) + res.elapsedMs;

        await (db.update(
          db.tracks,
        )..where((t) => t.id.equals(ref.trackId))).write(
          TracksCompanion(
            hashStatus: const Value('verified'),
            contentSha256: Value(res.sha256),
            hashError: const Value(null),
            updatedAtMs: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );
      } else {
        failed++;
        await (db.update(
          db.tracks,
        )..where((t) => t.id.equals(ref.trackId))).write(
          TracksCompanion(
            hashStatus: const Value('error'),
            hashError: Value(res.error),
            availabilityStatus: const Value('inaccessible'),
            updatedAtMs: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );
      }
    }
    totalSw.stop();

    // Count verified exact SHA-256 duplicate groups vs weak metadata-only collisions.
    final tracks = await db.select(db.tracks).get();
    final bySha = <String, int>{};
    final byCandidate = <String, Set<String?>>{};
    for (final t in tracks) {
      if (t.contentSha256 != null) {
        bySha[t.contentSha256!] = (bySha[t.contentSha256!] ?? 0) + 1;
      }
      byCandidate
          .putIfAbsent(t.normalizedCandidateKey, () => <String?>{})
          .add(t.contentSha256);
    }
    final exactDupGroups = bySha.values.where((c) => c > 1).length;
    final falseMetaCollisions = byCandidate.values
        .where((shas) => shas.whereType<String>().toSet().length > 1)
        .length;

    final mb = totalBytes / (1024 * 1024);
    final sec = totalSw.elapsedMilliseconds / 1000.0;
    return {
      'hashed': hashed,
      'failed': failed,
      'total_bytes': totalBytes,
      'total_mb': double.parse(mb.toStringAsFixed(2)),
      'elapsed_ms': totalSw.elapsedMilliseconds,
      'throughput_mb_s': sec > 0
          ? double.parse((mb / sec).toStringAsFixed(2))
          : 0.0,
      'exact_sha256_duplicate_groups': exactDupGroups,
      'metadata_collision_different_audio_groups': falseMetaCollisions,
      'by_mime': perMime,
    };
  }

  /// Synthetic DB scale benchmark for 100, 500, and 1,000 tracks.
  Future<Map<String, Object?>> runSyntheticDbBenchmark(int count) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prefix = 'bench_${count}_$nowMs';

    final insertSw = Stopwatch()..start();
    await db.batch((b) {
      final trackRows = <TracksCompanion>[];
      final refRows = <FileReferencesCompanion>[];
      for (var i = 0; i < count; i++) {
        final tid = '${prefix}_t_$i';
        trackRows.add(
          TracksCompanion.insert(
            id: tid,
            title: 'Track $i',
            artist: Value('Artist ${i % 40}'),
            album: Value('Album ${i % 15}'),
            durationMs: Value(180000 + (i % 60) * 1000),
            normalizedCandidateKey: 'track $i|artist ${i % 40}',
            contentSha256: Value(
              'sha_${i % (count ~/ 2 + 1)}'.padRight(64, '0'),
            ),
            hashStatus: const Value('verified'),
            createdAtMs: nowMs,
            updatedAtMs: nowMs,
          ),
        );
        refRows.add(
          FileReferencesCompanion.insert(
            id: '${prefix}_r_$i',
            trackId: tid,
            uri:
                'content://media/external/audio/media/${100000 + nowMs % 10000 + i}',
            mimeType: const Value('audio/mpeg'),
            fileSizeBytes: Value(4500000 + i * 1024),
            dateModifiedSec: Value((nowMs ~/ 1000) - i),
          ),
        );
      }
      b.insertAll(db.tracks, trackRows);
      b.insertAll(db.fileReferences, refRows);
    });
    insertSw.stop();

    final queryAllSw = Stopwatch()..start();
    final rows = await db.select(db.tracks).get();
    queryAllSw.stop();

    final idxLookupSw = Stopwatch()..start();
    final dupMatches = await (db.select(
      db.tracks,
    )..where((t) => t.contentSha256.equals('sha_1'.padRight(64, '0')))).get();
    idxLookupSw.stop();

    final updateSw = Stopwatch()..start();
    await (db.update(db.tracks)..where((t) => t.id.like('$prefix%'))).write(
      const TracksCompanion(availabilityStatus: Value('available')),
    );
    updateSw.stop();

    final deleteSw = Stopwatch()..start();
    await (db.delete(db.tracks)..where((t) => t.id.like('$prefix%'))).go();
    deleteSw.stop();

    return {
      'count': count,
      'batch_insert_ms': insertSw.elapsedMilliseconds,
      'select_all_ms': queryAllSw.elapsedMilliseconds,
      'select_all_rows': rows.length,
      'indexed_sha256_lookup_ms': idxLookupSw.elapsedMilliseconds,
      'indexed_sha256_matches': dupMatches.length,
      'bulk_update_ms': updateSw.elapsedMilliseconds,
      'cascade_delete_ms': deleteSw.elapsedMilliseconds,
    };
  }
}
