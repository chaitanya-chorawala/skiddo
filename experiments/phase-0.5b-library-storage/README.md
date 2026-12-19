# Skiddo — Phase 0.5b: Android Music Library & Storage Feasibility PoC

Standalone, disposable Android/Flutter proof of concept validating:

1. Android `MediaStore` + `ContentResolver` discovery using `content://` URIs (no `_DATA` assumption, no archived `on_audio_query`).
2. Permission handling across API 33+ (`READ_MEDIA_AUDIO`) and API 26–32 (`READ_EXTERNAL_STORAGE`), including Android 13+/17 silent empty-cursor behavior on revocation.
3. Drift (`2.36.0`) / `sqlite3` (`3.9.3`, Dart Native Assets) feasibility, schema migrations, WAL integrity, and 100 / 500 / 1,000-track benchmarks.
4. Full-file streaming SHA-256 content identity hashing vs weak metadata candidate matching.
5. Android **16 KB native ELF memory-page alignment** in an R8 release APK (distinct from SQLite `PRAGMA page_size`).

> **Scope:** Experiment only. Not the production Skiddo application. See [`RESULTS.md`](./RESULTS.md) for measured data and the `GO` / `REMEDIATE` / `PIVOT` recommendation.

## Prerequisites

- Flutter `3.50.3` / Dart `3.14.3`
- JDK 21 (`JAVA_HOME`)
- Android SDK (`compileSdk 36`, `targetSdk 36`, `minSdk 26`, Build-Tools `36.0.0`, NDK `28.2.13676358`)
- Optional: FFmpeg (for generating synthetic audio fixtures) and a physical Android device

## Reproduce Tests & Builds

Run from `experiments/phase-0.5b-library-storage/`:

```powershell
# 1. Code generation (Drift)
dart run build_runner build

# 2. Static analysis & unit/DB tests (incl. v1->v2 migration, crash rollback, permission guard, desktop DB benches)
flutter analyze --no-fatal-infos
flutter test

# 3. Debug & R8 release APK builds (arm64)
flutter build apk --debug --target-platform android-arm64
flutter build apk --release --target-platform android-arm64
```

## Verify 16 KB Native Library Alignment

```powershell
# Check ZIP 16 KB alignment of uncompressed .so entries
& "$env:ANDROID_SDK_ROOT\build-tools\36.0.0\zipalign.exe" -c -P 16 -v 4 build\app\outputs\flutter-apk\app-release.apk

# Extract each lib/**/*.so from app-release.apk and check PT_LOAD Alignment >= 16384 (0x4000)
& "$env:ANDROID_SDK_ROOT\ndk\28.2.13676358\toolchains\llvm\prebuilt\windows-x86_64\bin\llvm-readobj.exe" --program-headers <extracted.so>
```

## Reproduce Device Benchmarks

1. Push synthetic MP3, M4A, FLAC, and WAV fixtures (never copyrighted tracks) to `/sdcard/Music/skiddo_poc_05b/`.
   - Include one byte-identical duplicate pair (e.g., `t001.mp3` and `t099_exact_dup.mp3`).
   - Include one metadata collision pair with **different** audio bytes (e.g., `t002.mp3` sharing `title`/`artist`/`album`/`track`/size/duration with `t001.mp3`).
   - Include one corrupt fixture (e.g., garbage bytes named `t100_corrupt.mp3`).
2. Install the release APK:
   ```powershell
   adb install -r build\app\outputs\flutter-apk\app-release.apk
   ```
3. Launch the app and monitor logs:
   ```powershell
   adb logcat -s flutter:I POC05B:I AndroidRuntime:E
   ```
4. Exercise the UI buttons in order:
   - `Full Scan (PoC Dir)` while denied (verifies `PERMISSION_DENIED` guard).
   - `Request Permission` → allow `READ_MEDIA_AUDIO`.
   - `Full Scan (PoC Dir)` → `Incremental Scan` → `Hash Indexed Tracks` → `Inspect DB & PSS` → `DB Bench 100/500/1k`.
   - Force-stop and relaunch, then `Incremental Scan` to verify persistence.
   - Delete one fixture and modify another, broadcast `MEDIA_SCANNER_SCAN_FILE`, then run `Full Scan (PoC Dir)` to verify `updated` and `missing_marked`.
   - Revoke `READ_MEDIA_AUDIO` (`adb shell pm revoke dev.skiddo.poc.skiddo_library_poc android.permission.READ_MEDIA_AUDIO`), relaunch, and tap `Full Scan (PoC Dir)` to verify existing DB rows stay intact.
5. Clean up synthetic fixtures from `/sdcard/Music/skiddo_poc_05b/` when finished.
