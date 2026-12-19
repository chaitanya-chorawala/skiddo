# Skiddo — Phase 0.5b Results: Android Music Library & Storage Feasibility

**Branch:** `antigravity/phase-0-5b-android-library-storage-poc`  
**Base commit:** `259d70759ab1531b5bc8f5a5b7471238e8ff53c3`  
**Date:** 2026-12-19  
**Recommendation:** **`GO`** (with mandatory production guardrails noted below)

> Proceed with Android `MediaStore` + `ContentResolver` (`content://` URIs), **Drift `2.36.x` / `sqlite3` `3.9.x` via Dart Native Assets**, and **full-file streaming SHA-256** content identity. Do **not** use the archived `on_audio_query` package. No custom SQLite build or C++ wrapper is needed; all native libraries in the R8 release APK already satisfy Android 16 KB ELF alignment.

---

## 1. Environment, Toolchain & Dependencies

### Hardware & Workstation
- **Physical test device:** Google Pixel 6a (`bluejay`, `android-arm64`), **Android 17 (API 37)**  
  Build fingerprint: `google/bluejay/bluejay:17/CP4A.261205.008.B2/16937301:user/release-keys`
- **Development host:** Windows 11
- **Flutter / Dart:** Flutter `3.50.3` (stable, rev `493b58a7f9`), Dart `3.14.3`
- **Android build stack:** JDK `21.0.8+9-LTS`, Gradle `9.5.0`, AGP `9.3.1`, Kotlin `2.4.20` (built-in), `compileSdk = 36`, `targetSdk = 36`, `minSdk = 26`, Build-Tools `36.0.0`, NDK `28.2.13676358`, CMake `3.22.1`
- **Fixture generator:** FFmpeg `9.1-essentials_build` (100 synthetic audio files pushed to `/sdcard/Music/skiddo_poc_05b/`; **no copyrighted audio** and **no audio committed to Git**; fixtures deleted from device after testing)

### Direct & Notable Transitive Dependencies

| Package | Resolved Version | Role / Audit Finding |
|---|---|---|
| `drift` | `2.36.0` | Type-safe SQLite ORM / migrations |
| `drift_dev` | `2.36.0` | Code generator (`build_runner 2.17.2`) |
| `drift_flutter` | `0.3.1` | Pulls EOL empty stubs below transitively |
| `sqlite3` | `3.9.3` | Builds SQLite **`3.54.1`** via Dart Native Assets (`hooks 2.2.0`, `code_assets 2.2.0`, `native_toolchain_c 0.19.7`) |
| `sqlite3_flutter_libs` | `0.6.0+eol` | **Empty EOL stub** (zero `.so` files in APK) |
| `sqlcipher_flutter_libs` | `0.7.0+eol` | **Empty EOL stub** (zero `libsqlcipher.so` in APK) |
| `path_provider` / `path_provider_android` | `2.1.7` / `2.3.2` | Pulls `jni 1.3.0` + `jni_flutter 1.1.1` → `libdartjni.so` |
| `crypto` | `3.0.8` | Dart-side dependency |

**Dependency hygiene note:** `path_provider_android 2.3.2` → `jni 1.3.0` packages `libdartjni.so` for `armeabi-v7a` and `x86_64` even when `--target-platform android-arm64` is passed (~199 KB combined). Production should configure explicit ABI splits or `abiFilters` if desired.

---

## 2. Validation & Test Matrix

| Check / Test | Environment | Status | Key Result |
|---|---|---|---|
| `flutter analyze --no-fatal-infos` | Desktop (Windows 11) | **PASS** | 0 errors, 0 warnings, 1 info (`material.dart` deprecation on Flutter 3.50.3) |
| `flutter test` (26 unit/DB tests) | Desktop (Windows 11) | **PASS** | Original 8 tests + 6 reconciliation/permission/pagination tests + 9 global watermark safety tests + 3 empty full-scan safety tests; 100/500/1k desktop DB benchmarks |
| Debug APK build (`android-arm64`) | Desktop (Windows 11) | **PASS** | `96.69 MB` (post-empty-scan-guard rebuild, 59.5s; initial build was `78.81 MB`) |
| R8 Release APK build (`android-arm64`) | Desktop (Windows 11) | **PASS** | `17.31 MB` (post-empty-scan-guard rebuild, 55.5s) |
| Filtered-scan reconciliation re-test | Pixel 6a (API 37) | **NOT PERFORMED** | Post-fix Dart reconciliation rule verified via deterministic unit tests; synthetic device fixtures were already cleaned up |
| Global watermark safety re-test | Pixel 6a (API 37) | **NOT PERFORMED** | Post-fix Dart watermark rule verified via 9 deterministic unit tests; synthetic device fixtures were already cleaned up |
| Empty full-scan safety guard re-test | Pixel 6a (API 37) | **NOT PERFORMED** | Post-fix `EMPTY_SCAN_SAFETY_ABORT` rule verified via 3 deterministic unit tests (`26/26` total); synthetic device fixtures were already cleaned up |
| 16 KB ZIP & ELF `PT_LOAD` alignment | R8 Release APK | **PASS** | All 6 `.so` files ZIP-aligned (`-P 16`) and `PT_LOAD` `>= 16384` (0x4000) |
| Runtime permission grant (`READ_MEDIA_AUDIO`) | Pixel 6a (API 37) | **PASS** | Real Android dialog granted |
| Full MediaStore scan (100 synthetic files) | Pixel 6a (API 37) | **PASS** | `100` discovered/added, `16.79 ms` query, `88 ms` DB write, `189 ms` total |
| Incremental scan (unchanged library) | Pixel 6a (API 37) | **PASS** | `1` boundary row, `0` added/updated, `7.87 ms` query, `15 ms` total |
| Force-stop & cold relaunch persistence | Pixel 6a (API 37) | **PASS** | DB persisted; incremental scan returned `unchanged: 1` (`513 ms` launch) |
| Modified + deleted file detection | Pixel 6a (API 37) | **PASS** | Deleted `t098.wav`, appended 2 bytes to `t097.wav` → `updated: 1`, `missing_marked: 1` |
| Revoked permission handling (before fix) | Pixel 6a (API 37) | **FAIL → FIXED** | Android 17 returned `0` rows silently (no `SecurityException`), causing `missing_marked: 99` |
| Revoked permission handling (after fix) | Pixel 6a (API 37) | **PASS** | Pre-flight guard threw `PERMISSION_DENIED`; no crash, no bulk wipe |
| Streaming SHA-256 (100 files, 38.31 MB) | Pixel 6a (API 37) | **PASS** | `2,240 ms` (`17.1 MiB/s`), `2` true dup groups, `1` false metadata collision |
| On-device Drift/SQLite 100/500/1k bench | Pixel 6a (API 37) | **PASS** | `1,000` inserts `95 ms`, indexed SHA-256 lookup `0 ms`, `integrity_check: ok` |
| Real device full-library MediaStore scan (500 / 1,000 real files) | Physical device | **NOT PERFORMED** | Only 100 synthetic audio files were pushed; 500/1,000 scale was benchmarked synthetically in SQLite |
| API 26–32 (`READ_EXTERNAL_STORAGE` + pre-API-30 pagination) | Physical device / emulator | **NOT PERFORMED** | Only Pixel 6a (API 37) was connected; API 26–32 fallback code path is implemented but untested on hardware |
| 16 KB kernel page-size runtime boot | 16 KB emulator / device | **NOT PERFORMED** | No 16 KB system image installed locally; static ELF + `zipalign` verification passed |
| `openFileDescriptor` check on deleted URI after scan | Pixel 6a (API 37) | **NOT PERFORMED** | Tested via MediaStore rescan (`missing_marked: 1`); direct stale-URI FD probe not run separately |

---

## 3. Android 16 KB Native Page-Size Verification

> **Important distinction:** Android's **16 KB native memory-page requirement** applies to ELF `PT_LOAD` segment alignment (`>= 0x4000`) and uncompressed ZIP entry alignment (`zipalign -P 16`) for `.so` binaries loaded by `dlopen`. It is **unrelated** to SQLite's database file page size (`PRAGMA page_size`), which remains **`4096` bytes** on Pixel 6a and does not need to change for Android 16 KB compatibility.

### `zipalign -c -P 16 -v 4 app-release.apk`
```text
  262144 lib/arm64-v8a/libapp.so (OK)
 4538368 lib/arm64-v8a/libdartjni.so (OK)
 4685824 lib/arm64-v8a/libflutter.so (OK)
16039936 lib/arm64-v8a/libsqlite3.so (OK)
17776640 lib/armeabi-v7a/libdartjni.so (OK)
17874944 lib/x86_64/libdartjni.so (OK)
Verification successful
```
(Every offset is an exact multiple of `16,384` bytes; all `.so` files are stored uncompressed.)

### NDK `llvm-readobj --program-headers` (`PT_LOAD` Alignment)

| Library inside `app-release.apk` | Size (bytes) | `PT_LOAD` Segments | `Alignment` | Source |
|---|---:|---:|---:|---|
| `lib/arm64-v8a/libapp.so` | 4,260,824 | 3 | `65536` (`0x10000`) | Flutter AOT |
| `lib/arm64-v8a/libflutter.so` | 11,346,624 | 3 | `65536` (`0x10000`) | Flutter engine |
| `lib/arm64-v8a/libsqlite3.so` | 1,731,512 | 3 | `16384` (`0x4000`) | `sqlite3 3.9.3` (Native Assets) |
| `lib/arm64-v8a/libdartjni.so` | 131,944 | 3 | `16384` (`0x4000`) | `jni 1.3.0` (`path_provider_android`) |
| `lib/armeabi-v7a/libdartjni.so` | 82,048 | 3 | `16384` (`0x4000`) | `jni 1.3.0` (transitive leak) |
| `lib/x86_64/libdartjni.so` | 117,256 | 3 | `16384` (`0x4000`) | `jni 1.3.0` (transitive leak) |

Zero legacy `libsqlite3.so` / `libsqlcipher.so` binaries come from `sqlite3_flutter_libs` or `sqlcipher_flutter_libs`.

---

## 4. MediaStore Discovery & Permission Behavior

- **URI model:** Queries `MediaStore.Audio.Media.EXTERNAL_CONTENT_URI` and constructs `content://` URIs via `ContentUris.withAppendedId(...)`. Never reads or assumes deprecated `_DATA` filesystem paths.
- **Pagination:** Uses Android 11+ (`Build.VERSION_CODES.R`) `Bundle` args (`QUERY_ARG_LIMIT`, `QUERY_ARG_OFFSET`, `QUERY_ARG_SORT_COLUMNS`), logged as `bundle_args_r`. Includes a pre-API-30 cursor-slicing fallback (not tested on older hardware).
- **Incomplete metadata observed on real Android 17 MediaStore:**
  - `t086.wav`: `mime_type=audio/x-wav`, `title=t086` (filename fallback), `artist=<unknown>`, `album=skiddo_poc_05b` (folder fallback), `track=NULL`.
  - `t100_corrupt.mp3` (garbage bytes): **still indexed by MediaStore** with `mime_type=audio/mpeg`, `_size=2058`, `duration=NULL`, `artist=<unknown>`, `album=skiddo_poc_05b`.
- **Critical Android 13+/17 finding (silent empty cursor):**  
  Revoking `READ_MEDIA_AUDIO` (`pm revoke`) and querying `MediaStore.Audio.Media.EXTERNAL_CONTENT_URI` did **not** throw `SecurityException` on Pixel 6a (Android 17). Scoped Storage silently returned **`0` rows**, which initially caused the PoC's full-scan reconciliation to mark all **`99`** tracks `missing`.  
  **Fix applied & re-verified:**
  1. `MainActivity.kt` checks `ContextCompat.checkSelfPermission(...)` before executing `queryAudioPage` and immediately returns `PERMISSION_DENIED`.
  2. `LibraryBenchmarkService.scanMediaStore()` checks `getPermissionStatus()` before querying or reconciling and scopes missing-file detection to `relativePathPrefix` when provided.
  3. On re-test with Pixel 6a (`READ_MEDIA_AUDIO` revoked), `Full Scan (PoC Dir)` returned `ERROR: Bad state: PERMISSION_DENIED: android.permission.READ_MEDIA_AUDIO is denied` with zero rows wiped.
- **Additional subtle bug discovered during re-test:**  
  When the previously `missing`-marked 99 tracks were re-scanned with unchanged `fileSizeBytes` and `dateModifiedSec`, the `unchanged` branch only updated `lastSeenScanId` and did **not** reset `isActive = true` / `availabilityStatus = 'available'`. Production reconciliation **must** restore `isActive` and `availabilityStatus = 'available'` whenever a previously missing URI reappears in a scan (even if size/mtime match).

### MediaStore Scan Measurements (Pixel 6a, 100 Synthetic Files)

| Scenario | Query Mode | Discovered | Added / Updated / Unchanged / Missing | Query (ms) | DB Write (ms) | Total (ms) |
|---|---|---:|---|---:|---:|---:|
| Initial full scan (`PoC Dir`) | `bundle_args_r` | 100 | 100 / 0 / 0 / 0 | 16.79 | 88 | 189 |
| Incremental scan (unchanged) | `bundle_args_r` | 1 | 0 / 0 / 1 / 0 | 7.87 | 6 | 15 |
| Incremental scan after cold restart | `bundle_args_r` | 1 | 0 / 0 / 1 / 0 | 12.88 | 17 | 54 |
| Full scan after 1 delete + 1 modify | `bundle_args_r` | 99 | 0 / 1 / 98 / 1 | 16.33 | 41 | 71 |
| Full scan after permission fix (granted) | `bundle_args_r` | 99 | 0 / 0 / 99 / 0 | 17.26 | 50 | 71 |

*(Incremental scan uses `DATE_MODIFIED >= lastMaxDateModifiedSec` in **seconds** to avoid skipping same-second edits, which naturally returns boundary row(s) matching the watermark.)*

---

## 5. Drift / SQLite Benchmarks & Integrity

### Runtime PRAGMAs & Memory (Pixel 6a, R8 Release)
- `sqlite_version`: **`3.54.1`**
- `integrity_check`: **`ok`**
- `db_page_size_bytes`: **`4096`** *(SQLite DB page size — separate from Android 16 KB ELF page alignment)*
- `journal_mode`: **`wal`**
- `foreign_keys`: **`1`**
- Process PSS (after scan + hash): `131,383 KB` total (`23,893 KB` native, `733 KB` dalvik)  
  Process PSS (cold relaunch + inspect): `147,957 KB` total (`19,588 KB` native, `932 KB` dalvik)

### Synthetic Track DB Benchmark (100 / 500 / 1,000 Rows)

| Rows | Env | Batch Insert (ms) | Select All (ms) | Indexed SHA-256 Lookup (ms) | Bulk Update (ms) | Cascade Delete (ms) |
|---:|---|---:|---:|---:|---:|---:|
| 100 | Desktop (final run) | 92 | 4 | 0 | 2 | 2 |
| 100 | **Pixel 6a (release)** | **24** | **15** *(200 rows)* | **5** | **9** | **8** |
| 500 | Desktop (final run) | 138 | 11 | 1 | 2 | 8 |
| 500 | **Pixel 6a (release)** | **120** | **18** *(600 rows)* | **1** | **8** | **16** |
| 1,000 | Desktop (final run) | 152 | 12 | 1 | 4 | 15 |
| 1,000 | **Pixel 6a (release)** | **95** | **12** *(1,100 rows)* | **0** | **7** | **27** |

*(On Pixel 6a, the 100 indexed PoC tracks were still in `tracks` during the synthetic DB benchmark, so `select_all_rows` included those +100 rows. Desktop tests ran on an isolated temp file DB per row count.)*

---

## 6. Streaming SHA-256 Identity & Collision Benchmarks (Pixel 6a)

Method: `ContentResolver.openInputStream(uri)` with a **64 KB** buffer and Java `MessageDigest("SHA-256")` on a single-thread background executor.

- **Corpus:** `100` files, `40,169,722` bytes (**`38.31 MiB`**)
- **End-to-end (incl. 100 sequential `MethodChannel` calls + Drift DB row updates):** `2,240 ms` (**`17.10 MiB/s`**), `hashed = 100`, `failed = 0`
- **Native stream + SHA-256 sum:** `1,662.46 ms` (~`23.04 MiB/s`); ~`577 ms` spent on sequential IPC + per-row DB writes

| MIME Type | Files | Total Bytes | MiB | Native Hash Time (ms) | Native Throughput (MiB/s) |
|---|---:|---:|---:|---:|---:|
| `audio/mpeg` (MP3) | 42 | 14,838,513 | 14.15 | 463.73 | **30.52** |
| `audio/mp4` (M4A/AAC) | 25 | 9,084,975 | 8.66 | 494.82 | **17.51** |
| `audio/flac` (FLAC) | 20 | 4,779,220 | 4.56 | 410.80 | **11.10** |
| `audio/x-wav` (WAV) | 13 | 11,467,014 | 10.94 | 293.11 | **37.31** |

**Projection for 500 typical tracks (~3–5 GB):** At `17–23 MiB/s`, full-file SHA-256 hashing takes roughly **2–5 minutes** total once (incremental thereafter, re-hashing only when `fileSizeBytes` or `dateModifiedSec` changes) — completely viable as a background/idle task.

### Identity & Collision Verification
- **Exact SHA-256 duplicate groups detected:** **`2`** (verified independently via host `Get-FileHash -Algorithm SHA256`):
  1. `{t001.mp3, t099_exact_dup.mp3}` — intentional byte-identical MP3 copy.
  2. `{t086.wav .. t098.wav}` — 13 synthetic PCM WAV files generated without RIFF/ID3 metadata headers, which are genuinely byte-identical.
- **False metadata collision group detected:** **`1`**:
  - `{t001.mp3, t002.mp3}` — **identical** `title` (`Track 001`), `artist` (`Artist 1`), `album` (`Bench Album`), `track` (`1`), `mime_type` (`audio/mpeg`), `_size` (`361864`), and `duration` (`15047`), yet **different SHA-256 hashes** (different audio bytes).
- **Important nuance:** `t100_corrupt.mp3` hashed with `failed: 0`. Full-file SHA-256 validates **byte identity**, not audio decodability; corrupt audio detection belongs in playback/analysis error handling (Phase 0.5a / 0.5c).

Metadata keys and `(size, mtime)` checks are **fast change/candidate heuristics only** and must never be treated as proof that two files contain identical audio.

---

## 7. Recommended Minimal Production Schema

### Include Now (MVP)
- **`tracks`:** `id`, `title`, `artist` (nullable), `album` (nullable), `duration_ms`, `track_number` (nullable), `year` (nullable), `normalized_candidate_key` (weak heuristic index only), `availability_status` (`available` | `missing` | `inaccessible`), `hash_status` (`pending` | `verified` | `error`), `content_sha256` (nullable, indexed), `hash_error` (nullable), `created_at_ms`, `updated_at_ms`.
- **`file_references`:** `id`, `track_id` (FK → `tracks.id ON DELETE CASCADE`, indexed), `uri` (`UNIQUE`), `media_store_id` (nullable), `mime_type` (nullable), `file_size_bytes`, `date_modified_sec` (Android seconds), `relative_path` (nullable), `last_seen_scan_id`, `is_active`.
- **`scan_state`:** singleton (`id = 1`) with `last_scan_id`, `last_scan_started_at_ms`, `last_scan_completed_at_ms`, `last_max_date_modified_sec`, `total_tracks_indexed`.
- **Indexes:** `idx_tracks_sha256`, `idx_tracks_candidate_key`, `idx_tracks_availability`, `idx_file_refs_track_id`, plus `UNIQUE(uri)` on `file_references`.
- **PRAGMAs in `beforeOpen`:** `PRAGMA foreign_keys = ON;` and `PRAGMA journal_mode = WAL;`.
- **Migration strategy:** Explicit versioned `onUpgrade` steps in Drift (`schemaVersion` bump per change), tested against raw SQLite fixtures from prior schema versions (proven in `v1 → v2` test).

### Defer Until Justified
- Normalized `artists`, `track_artists`, `albums` tables (defer until multi-artist credits, album-art caching, or browse-by-album performance requires them).
- `analysis_jobs` queue and DSP/loudness/hook columns (Phase 0.5c / analysis milestones).
- Acoustic fingerprinting (not needed for exact duplicate detection; defer unless cross-encode duplicate matching becomes a product requirement).
- `content_sha256` `UNIQUE` constraint (keep non-unique indexed so multiple distinct `file_references`/rows can coexist cleanly before user-visible deduplication rules are designed).

---

## 8. Known Limitations & Production Requirements Before Shipping

1. **Permission pre-flight + empty-cursor circuit breaker (mandatory):** Never rely on `SecurityException` from `MediaStore`. Check `ContextCompat.checkSelfPermission` immediately before querying **and** before missing-file reconciliation. Add a safety circuit breaker in production if a full scan returns `0` rows when `activeTracks > 0`.
2. **Restore availability on unchanged re-appearance (bug noticed in PoC):** Production reconciliation must set `isActive = true` and `availabilityStatus = 'available'` in the `unchanged` branch as well as the `updated` branch.
3. **Batch hashing IPC & DB writes:** Batch SHA-256 progress updates (e.g., 10–25 files per DB transaction or Dart-side isolate/streamed batching) to eliminate the ~577 ms/100-file overhead observed in sequential `MethodChannel` calls.
4. **Filter `<unknown>` sentinel strings:** Android MediaStore returns the literal string `"<unknown>"` for missing artist/album tags on untagged WAV/corrupt files; production should normalize `"<unknown>"` to `null`.
5. **Untested environments:** API 26–32 hardware (`READ_EXTERNAL_STORAGE`, pre-API-30 pagination), real 500–1,000-file MediaStore libraries, and runtime boot on a 16 KB page-size kernel were not available in this session.
6. **Flutter 3.50.3 lint note:** `package:flutter/material.dart` emits a deprecation info pointing to `package:material_ui/material_ui.dart`; tracked as an informational lint only.
7. **Unrelated ABI binaries:** Add `abiFilters` / per-ABI splits for release publishing so `jni`'s `armeabi-v7a` and `x86_64` `libdartjni.so` binaries are not unnecessarily bundled in arm64 APKs.
8. **iOS note:** Out of scope for Phase 0.5b; iOS uses security-scoped bookmarks / sandboxed imports rather than MediaStore.
9. **Read-only `MainActivity.kt` observations (not changed in this task):**
   - Below API 29 (`Build.VERSION_CODES.Q`), `RELATIVE_PATH` does not exist, so `relativePathPrefix` is ignored by the native query on API 26–28.
   - `RELATIVE_PATH LIKE "$relativePathPrefix%"` does not escape SQL wildcard characters (`%`, `_`).
   - A `null` cursor returned by `contentResolver.query(...)` currently falls through as an empty page rather than throwing a query error.

*(Items 1–4 and 7 remain open production follow-ups — they were not silently resolved by the reconciliation bug fix below.)*

---

## 9. Follow-Up Fix: Filter-Aware Reconciliation & Incomplete Pagination Guard

### Original Defect (identified reviewing `ef3324a`)
In `lib/services/library_benchmark_service.dart` (`scanMediaStore()`):
1. A full scan with `minDurationMs > 0` still ran missing-track reconciliation across every previously indexed track in scope, so valid shorter tracks excluded by the duration filter could be falsely marked `missing`.
2. The pagination loop broke on `!page.hasMore || page.items.isEmpty`, allowing a truncated pagination sequence (`hasMore == true` with an empty page) to proceed into destructive missing-track reconciliation.

### Implemented Correction
Added explicit `ScanReconciliationScope` (`fullUnfiltered`, `fullFolderScoped`, `durationFiltered`, `incremental`) and a `scanComplete` guard:
- `incremental` scans never mark absent tracks `missing`.
- `durationFiltered` scans (`minDurationMs > 0`) never mark absent tracks `missing`.
- `fullFolderScoped` scans (non-empty trimmed `relativePathPrefix`, `minDurationMs <= 0`) reconcile only active tracks whose `relativePath` starts with that prefix.
- `fullUnfiltered` scans (no folder prefix, `minDurationMs <= 0`) reconcile all active tracks.
- If `page.items.isEmpty && page.hasMore`, `scanMediaStore()` throws `StateError('INCOMPLETE_SCAN: ...')` before the database transaction (no partial updates, watermark advance, or missing-track reconciliation).
- Permission-denied scans still abort before querying via both Dart and native Kotlin pre-flight checks.
- Returned result map now includes `'reconciliation_scope'`.

### Regression Tests Added / Verified (`test/database_and_scan_test.dart`)
All 14 tests passed deterministically without a physical device (including the 6 targeted cases below):
1. `duration-filtered full scan does not mark excluded short tracks missing` (`minDurationMs: 30000` leaves 15s track `available`, updates 45s track, `missing_marked: 0`).
2. `unfiltered full scan marks genuinely absent track missing` (`fullUnfiltered`, `missing_marked: 1`).
3. `folder-scoped full scan reconciles only within scanned folder` (`Music/FolderA/` absent track marked `missing`; `Music/FolderB/` stays `available`).
4. `incremental scan never marks absent tracks missing` (`incremental`, `missing_marked: 0`).
5. `aborts full scan without marking tracks missing when permission is denied` (verifies `PERMISSION_DENIED`, tracks stay `available`, `scanState` watermark/count unchanged).
6. `failed or incomplete paginated scan performs no destructive reconciliation` (Case A: page-2 query error; Case B: empty page with `hasMore: true` → `INCOMPLETE_SCAN`; all tracks/refs remain `available`/`isActive: true`).

### Updated Desktop Validation Benchmarks (distinct from original Pixel 6a runs above)
- `DESKTOP_DB_BENCH_100`: insert `121 ms`, select `5 ms`, indexed SHA-256 `1 ms`, update `4 ms`, cascade delete `4 ms`
- `DESKTOP_DB_BENCH_500`: insert `143 ms`, select `10 ms`, indexed SHA-256 `0 ms`, update `2 ms`, cascade delete `9 ms`
- `DESKTOP_DB_BENCH_1000`: insert `150 ms`, select `13 ms`, indexed SHA-256 `0 ms`, update `4 ms`, cascade delete `16 ms`

All original Pixel 6a (Android 17, API 37) benchmark numbers in Sections 3–6 remain unchanged and valid.

---

## 10. Follow-Up Fix: Global Scan Watermark Safety (`scanState.lastMaxDateModifiedSec`)

### Original Defect (identified reviewing `cf0feec`)
In `lib/services/library_benchmark_service.dart` (`scanMediaStore()`), `scanState.lastMaxDateModifiedSec` was advanced to the maximum `dateModifiedSec` seen in *any* scan, including folder-scoped, duration-filtered, and incremental scans.

**Cross-folder discovery impact:** If the global watermark was `100`, a folder-scoped scan of Folder A finding a track modified at `500` would advance the global watermark to `500`. A subsequent incremental scan (`DATE_MODIFIED >= 500`) could then silently miss a newly added track in Folder B modified at `300`.

### Implemented Policy
`canAdvanceWatermark = scanComplete && reconciliationScope == ScanReconciliationScope.fullUnfiltered && allItems.isNotEmpty`.
- **Only** a successful, complete, non-empty, unfiltered full-library scan may advance `scanState.lastMaxDateModifiedSec`.
- Folder-scoped, duration-filtered, and incremental scans **never** advance the global watermark.
- Failed queries, incomplete pagination (`hasMore && items.isEmpty`), and permission-denied scans abort before `db.transaction(...)` and leave the watermark unchanged.
- Failed database operations inside `db.transaction(...)` roll back atomically so the watermark remains unchanged.
- Empty unfiltered results (`allItems.isEmpty`) do **not** overwrite a valid existing watermark with `0`.
- The watermark **never moves backwards** (updates only when `item.dateModifiedSec > previousWatermarkSec`).
- **Null/unreliable timestamps:** When MediaStore returns `NULL` for `DATE_MODIFIED`, `MediaStoreAudioItem.dateModifiedSec` defaults to `0`, which cannot advance or reduce any watermark `>= 0`.
- Returned map now also includes `'last_max_date_modified_sec'` and `'watermark_advanced'`.

### Regression Tests Added (`test/database_and_scan_test.dart`, all 9 PASS)
1. `folder-scoped scan cannot advance global watermark`
2. `duration-filtered scan cannot advance global watermark`
3. `incremental scan cannot advance global watermark`
4. `complete unfiltered multi-page scan advances watermark to max timestamp`
5. `failed full scan does not advance watermark`
6. `incomplete pagination does not advance watermark`
7. `failed database operation rolls back transaction and preserves watermark`
8. `watermark never moves backwards or resets on empty library`
9. `cross-folder discovery regression: folder-scoped scan does not hide newer track in another folder`

### Updated Desktop Validation Benchmarks (distinct from original Pixel 6a runs)
- `DESKTOP_DB_BENCH_100`: insert `89 ms`, select `3 ms`, indexed SHA-256 `1 ms`, update `3 ms`, cascade delete `3 ms`
- `DESKTOP_DB_BENCH_500`: insert `156 ms`, select `13 ms`, indexed SHA-256 `1 ms`, update `2 ms`, cascade delete `10 ms`
- `DESKTOP_DB_BENCH_1000`: insert `155 ms`, select `9 ms`, indexed SHA-256 `0 ms`, update `4 ms`, cascade delete `15 ms`

### Open Production Follow-Ups (explicitly not solved in this task)
1. Restore `isActive = true` and `availabilityStatus = 'available'` when a previously missing track reappears unchanged.
2. Add a broader sudden-drop circuit breaker (e.g., partial-loss threshold beyond the 0-item `EMPTY_SCAN_SAFETY_ABORT` guard added in Section 11).
3. Normalize MediaStore `"<unknown>"` metadata values to `null`.
4. Batch SHA-256 database and IPC updates.
5. Consider ABI filters or per-ABI splits to omit unused native libraries.
6. Remember SHA-256 verifies byte identity, not audio decodability.
7. Handle API 26–32 pagination and `RELATIVE_PATH` limitations.
8. Escape SQL wildcard characters (`%`, `_`) in folder-prefix queries.
9. Investigate `null` MediaStore cursor behavior in native Kotlin (`MainActivity.kt`).

---

## 11. Follow-Up Fix: Empty Full-Scan Safety Guard (`EMPTY_SCAN_SAFETY_ABORT`)

### Original Defect (identified reviewing `6fd58a6`)
Although `6fd58a6` prevented an empty full-unfiltered scan from resetting `scanState.lastMaxDateModifiedSec`, `scanMediaStore()` still allowed `canReconcileMissing` to become `true` when `allItems.isEmpty`, which could mark every previously indexed active track `missing` if MediaStore unexpectedly returned an empty or `null` cursor.

### Implemented Rule
At the start of `db.transaction(...)` (before any inserts, updates, reconciliation, or `scanState` writes):
- If `reconciliationScope == ScanReconciliationScope.fullUnfiltered && allItems.isEmpty && activeRefCount > 0`, throw `StateError('EMPTY_SCAN_SAFETY_ABORT: ...')`.
  - No tracks marked `missing`, no file references deactivated, watermark unchanged, `lastScanId`/`lastScanCompletedAtMs` unchanged.
- If `activeRefCount == 0` (genuinely empty library), the scan completes safely and preserves the existing watermark without resetting or inventing one.
- Folder-scoped, duration-filtered, incremental, permission-denied, and incomplete-pagination rules remain unchanged.

### Regression Tests Added / Updated (`test/database_and_scan_test.dart`, all `26/26` PASS)
1. `unexpected empty full scan aborts with EMPTY_SCAN_SAFETY_ABORT and preserves state` — 3 active tracks, watermark `500`, sentinel `lastScanId`/`lastScanCompletedAtMs` all preserved unchanged.
2. `legitimately empty library completes safely and preserves existing watermark` — 0 active refs completes cleanly (`discovered: 0`, `missing_marked: 0`, `watermark_advanced: false`, watermark `250` preserved).
3. `existing tracks survive simulated empty/null MediaStore cursor` — 2 active tracks remain `available`/`isActive: true`, watermark `240` preserved.
4. Updated existing test `watermark never moves backwards or resets on empty library` so the empty rescan while 1 active reference exists asserts `EMPTY_SCAN_SAFETY_ABORT` and keeps watermark `500`.

### Updated Desktop Validation Benchmarks (distinct from original Pixel 6a runs)
- `DESKTOP_DB_BENCH_100`: insert `70 ms`, select `3 ms`, indexed SHA-256 `1 ms`, update `2 ms`, cascade delete `3 ms`
- `DESKTOP_DB_BENCH_500`: insert `139 ms`, select `11 ms`, indexed SHA-256 `2 ms`, update `2 ms`, cascade delete `8 ms`
- `DESKTOP_DB_BENCH_1000`: insert `151 ms`, select `10 ms`, indexed SHA-256 `0 ms`, update `4 ms`, cascade delete `15 ms`

*(Native `null` MediaStore cursor handling in `MainActivity.kt` remains an open follow-up; the Dart guard protects the reconciliation layer even before that native change.)*
