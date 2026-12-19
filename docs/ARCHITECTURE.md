# Skiddo — Mobile Technical Architecture

> **Status:** Revised Architecture Specification (Issue #3 — Post-Audit Revision)  
> **Scope:** Documentation and technical research only. No application code, project scaffolding, or dependencies exist yet.  
> **Verification Date:** `2026-12-19` (toolchain versions provisional until real compatibility builds succeed; unverified performance targets marked `PROVISIONAL`)  
> **Platform Strategy:** Android first, iOS-ready from day one.  
> **Companion Documents:** [DECISIONS.md](./DECISIONS.md) · [ROADMAP.md](./ROADMAP.md)

---

## 1. Executive Summary & Product Context

Skiddo is a **local-first mobile music player and intelligent DJ application**. It transforms a user's personal local music library into a continuous, DJ-style listening experience by discovering local audio files, analyzing tracks on-device for musical features and highlight segments ("hooks"), grouping songs into vibe-based playlists, playing **complete songs**, and blending smoothly between tracks.

### MVP Constraints & Targets

| Dimension | Initial Target |
| :--- | :--- |
| Primary platform | Android (`minSdk 26` / Android 8.0; `compileSdk` / `targetSdk 36` / Android 16 — mandatory for new Google Play phone/tablet apps since Aug 31, 2026) |
| Future platform | iOS (minimum iOS 15.0+, implemented when macOS/Xcode access is available) |
| Library scale | 100–500 local tracks (architecture designed to scale gracefully to 5,000+ tracks) |
| Audio source | User's DRM-free local files: **MP3, M4A/AAC, FLAC, WAV** (plus **OGG/Opus on Android**; **OGG/Opus deferred on iOS**; ALAC on iOS) — no DRM streams |
| Playback unit | Complete songs primary (with visual hook markers and one-tap jump-to-hook; never forced clip-only playback) |
| Initial DJ scope | Equal-power crossfade, loudness leveling (LUFS), intelligent track ordering (**beat matching, advanced EQ & ML hooks deferred**) |
| Initial vibe profiles | **5 distinct vibes:** Chill / Unwind, Late Night, Driving / Groove, Party / Upbeat, Workout / High Energy |
| Processing model | On-device deterministic DSP; offline-capable core |
| Cloud / payments | None required; **payments/billing explicitly out of MVP scope** |
| Dev workstation | Windows 11 (Android SDK, emulator, physical Android devices) |

### Key Architectural Conclusions

1. **Framework:** **Flutter / Dart** is retained for its strong Windows 11 Android workflow, shared UI/domain/DSP/database codebase, mature audio playback ecosystem (`just_audio` + `audio_service` + `audio_session`), permissive MIT/BSD/Apache-2.0 licensing (avoiding `@rntp/player` v5 commercial licensing), and clean future iOS port via Pigeon platform contracts.
2. **Toolchain (Provisional):** Target Flutter `3.47.x` / Dart `3.13.x`, **AGP `8.13.2`**, **Gradle `8.13`**, **Kotlin `2.3.10`**, **JDK `17`**, **Build Tools `35.0.0`**, and **NDK `r28+`** — **provisional until real compatibility builds succeed** in Phase 0.5a/0.5b (see [§10.1 Toolchain Compatibility Matrix](#101-provisional-android--flutter-toolchain-matrix)).
3. **Platform Isolation:** Zero Android-only imports in shared Dart modules (`lib/core/`, `lib/domain/`, `lib/features/`). All OS-specific file access, permissions, and audio decoding sit behind typed interfaces generated with **Pigeon**.
4. **Playback:** `just_audio` (`setAudioSources`, explicit offload disabled, centralized `audio_session`) + `audio_service` + `audio_session` for full-song playback, lock-screen/Bluetooth controls, gapless queuing, and a **dual-player equal-power crossfade engine** — validated in **Phase 0.5a** before Phase 1 feature buildout.
5. **Audio Intelligence:** Native OS decoding (`MediaExtractor`/`MediaCodec` on Android; future `AVAssetReader`/`AVAudioFile` on iOS) feeding a **shared pure-Dart deterministic DSP pipeline** (`fftea` + LUFS loudness + hook detection) in background Dart isolates. No FFmpeg binary bloat or LGPL/GPL licensing risk in MVP.
6. **Storage:** **Drift** + `sqlite3` 3.x (via Dart Native Assets; avoiding deprecated `sqlite3_flutter_libs`) with stable internal UUID track IDs, platform-agnostic `file_references` storage, structural queue/feedback/artist fixes, and **unmeasured storage/hashing/job-queue choices kept provisional** pending Phase 0.5b/0.5c measurements.

---

## 2. Platform Strategy: Android First, iOS Ready

Skiddo will be built, tested, and validated on Android first on Windows 11. iOS compilation and App Store delivery are deferred until macOS/Xcode access is available, but **every architectural boundary is designed for iOS compatibility from day one**.

### Day-One Portability Rules

1. **Pure-Dart Core:** All domain models, database schema, library reconciliation logic, DSP algorithms, hook scoring, playlist generation, queue logic, and transition planning live in platform-agnostic Dart.
2. **Typed Platform Ports:** OS-specific operations (library discovery, permission handling, artwork URI resolution, PCM audio decoding, security-scoped bookmark resolution) are declared as abstract Dart interfaces and implemented per platform via Pigeon or platform-scoped adapters.
3. **No Raw File-Path Assumptions:** Shared logic never assumes POSIX filesystem paths (`/storage/emulated/0/...`) remain valid across launches or platforms. Tracks reference an opaque platform descriptor (`content://` URI on Android; sandbox-relative path or security-scoped bookmark on iOS).
4. **iOS-Compatible Dependencies Only:** Every shared dependency in `pubspec.yaml` must declare iOS support and permissive licensing (MIT, BSD, Apache-2.0, Zlib, or public domain).
5. **UI Adaptability:** Use adaptive layout and safe-area conventions without assuming Android-only system navigation gestures or hardware back buttons.

### Shared vs. Platform-Specific Responsibility Matrix

| Capability | Shared Dart Layer | Android Adapter (MVP) | iOS Adapter (Phase 6) |
| :--- | :--- | :--- | :--- |
| UI, Navigation & State | Flutter widgets, Riverpod, GoRouter | Edge-to-edge / Predictive back | Safe areas, Cupertino gestures |
| Domain Models & Logic | Entities, value objects, use cases | — | — |
| Local Database | Drift schema, DAOs, migrations | `sqlite3` 3.x Native Assets | `sqlite3` 3.x Native Assets |
| Library Indexing & Reconciliation | Diffing, hashing, dedupe, missing-file state | `MediaStore` query + `ContentObserver` | Files / `UIDocumentPicker` + container import |
| Permissions | Abstract permission state machine | `READ_MEDIA_AUDIO`, legacy `READ_EXTERNAL_STORAGE` *(no upfront `POST_NOTIFICATIONS` for media notifications)* | Document access / optional `MPMediaLibrary` prompt |
| Metadata & Artwork Parsing | Artwork LRU cache; `audio_metadata_reader` *(file paths only)* | `MediaStore` columns + `MediaMetadataRetriever` / `loadThumbnail()` (`ALBUM_ID`, `Dispatchers.IO`) | `audio_metadata_reader` + `AVAsset` common metadata |
| Playback & Queue | Queue manager, crossfade controller, state persistence | `just_audio` (Media3 ExoPlayer) + `audio_service` FGS (`mediaPlayback`) | `just_audio` (`AVPlayer`) + `audio_service` (`AVAudioSession`, Now Playing) |
| Interruptions & Routes | Policy engine (pause/relative-duck/resume) | `audio_session` (`AudioFocus` — Android 15+ FGS/top-app rule) | `audio_session` (`AVAudioSession` notifications — no `.mixWithOthers`) |
| PCM Decoding for Analysis | Analysis coordinator & DSP *(transport pending 0.5c)* | `MediaExtractor` + `MediaCodec` (Kotlin) | `AVAssetReader` / `AVAudioFile` (Swift; **OGG/Opus deferred**) |
| DSP, LUFS, BPM, Hook Detection | `fftea`, RMS, LUFS, spectral flux, novelty, scoring | Runs in Dart isolate | Runs in Dart isolate |
| Vibe Playlist Engine | Rule-based scoring & sequencing (**5 distinct vibes**) | — | — |
| Background Scheduling | Resumable in-app isolate queue *(no `workmanager` in MVP)* | In-app queue (`workmanager` / `mediaProcessing` deferred) | Deferred (`BGProcessingTask` post-MVP) |

---

## 3. Framework Evaluation

Three primary approaches were evaluated against all 12 project criteria (plus a brief note on Kotlin Multiplatform / Compose Multiplatform).

### 12-Criteria Comparison Matrix

| # | Criterion | Flutter / Dart | React Native (New Arch) | Native (Kotlin + Swift) |
| :--- | :--- | :--- | :--- | :--- |
| 1 | **Android dev experience** | Excellent. Fast hot reload, strong Gradle/Kotlin plugin interop, mature tooling. | Good. Metro fast refresh; native module wiring requires extra care on upgrades. | Best-in-class for Android alone (Jetpack Compose, Media3 directly). |
| 2 | **Future iOS compatibility** | Very high (~85–90% shared code: UI, domain, DB, DSP). Same Dart codebase compiles AOT to ARM64 on iOS. | High (~80–85% shared UI/JS), though native audio bridges diverge on iOS. | Zero shared UI or runtime code; requires rewriting app in Swift/SwiftUI. |
| 3 | **Local music file access** | Strong via thin Pigeon bridges to `MediaStore` / `UIDocumentPicker` + `file_picker`. | Possible via community packages or TurboModules; fragmented local-library plugins. | Best direct access to `MediaStore` and `UIDocumentPicker` / `AVFoundation`. |
| 4 | **Audio playback reliability** | High via `just_audio` (Media3 ExoPlayer / `AVPlayer`). Verified, widely used in production music apps. **Risk:** single-maintainer bus factor across `ryanheise` packages. | **Licensing/fragmentation concern:** `react-native-track-player` v5 (`@rntp/player`) requires a **paid commercial license** (for-profit, non-profit, and government entities; Personal/Educational free only); v4 (Apache-2.0) lacks New Architecture support. Note: `react-native-audio-api` (Software Mansion, open-source C++ Web Audio graph) is strong for low-level crossfade mixing but lacks turnkey lock-screen/media-session integration. | Highest native reliability with direct Media3 and `AVPlayer` control. |
| 5 | **Background playback** | Mature via `audio_service` + `audio_session` handling Android foreground service and iOS Now Playing. | Good with `@rntp/player`, weaker or DIY with alternatives (`expo-audio` less mature for full DJ queues). | Highest control over Android `MediaSessionService` and iOS `MPRemoteCommandCenter`. |
| 6 | **Native audio integration** | Excellent via Pigeon (typed Kotlin/Swift) and `dart:ffi` for C/C++ DSP libraries if needed later. | Good via JSI/TurboModules, but C++ JSI setup is heavier and more brittle across RN versions. | Direct, zero-bridge overhead. |
| 7 | **Audio DSP & signal processing** | Strong: **Dart isolates** run CPU-bound typed `Float32List` FFT/STFT without blocking UI; optional `dart:ffi` to C/C++ later (`flutter_soloud` / Aubio / Essentia). | Weaker in JS thread (requires native C++/JSI or Worklets for serious PCM DSP). | Best native SIMD/Accelerate/Oboe DSP, but must be written twice (or in shared C++). |
| 8 | **Performance (100–500 tracks)** | Excellent. AOT-compiled Dart, Drift/SQLite indexing in milliseconds, smooth 60/120 fps lists. | Good for 100–500 tracks, but JS/bridge serialization of waveforms or large metadata sets adds friction. | Excellent. |
| 9 | **Long-term maintainability** | High. Single language, cohesive ecosystem, strict static typing, strong codegen (`drift`, `pigeon`). | Moderate. Faster ecosystem churn (Expo vs bare RN, New Arch transitions, RNTP license shift). | Low for a solo/small team maintaining two full native codebases. |
| 10 | **Testing & debugging** | Strong. Fast `dart test` for DSP/DB/playlists, widget tests, integration tests, Dart DevTools profiler. | Good (Jest + RNTL), harder to unit-test native DSP paths alongside JS. | Strong individually (JUnit/Espresso, XCTest), doubled effort. |
| 11 | **Ecosystem & licensing** | Permissive (BSD-3-Clause, MIT, Apache-2.0 across entire recommended stack). | Mixed (`@rntp/player` v5 commercial license risk for monetized/commercial release). | Permissive platform SDKs; fewer cross-platform abstractions needed. |
| 12 | **Windows 11 dev workflow** | Excellent. First-class Windows 11 CLI, VS Code / Android Studio support, emulator & ADB debugging. | Good on Windows for Android, though native C++/Gradle path quirks occur more frequently. | Excellent for Android Studio on Windows; zero progress toward iOS until Mac access. |

*Note on Kotlin Multiplatform (KMP) + Compose Multiplatform (CMP):* KMP/CMP is an emerging alternative with strong Android/Windows ergonomics and shared Kotlin logic, but its iOS background-audio, media-session, and local-library ecosystem is significantly younger than Flutter's `just_audio`/`audio_service` stack, requiring substantially more custom native `expect/actual` playback code on iOS.

### Recommendation: **Flutter / Dart**

Flutter/Dart is the best fit for Skiddo because:
- It delivers **maximum shared code** (UI, state, Drift database, DSP analysis, hook detection, playlist engine, transition planner) with **no commercial licensing traps**.
- **Dart isolates** execute `Float32List`-based DSP cleanly off the UI thread with predictable AOT performance.
- **Pigeon** gives strongly typed, minimal Kotlin/Swift bridges for `MediaStore`, `MediaExtractor`/`MediaCodec`, and future iOS `UIDocumentPicker`/`AVAssetReader`.
- It supports a frictionless **Windows 11 Android-first** workflow today and a straightforward **iOS enablement** in Phase 6 without rewriting core logic.

---

## 4. Application & Modular Architecture

Skiddo uses a **feature-first layered Clean Architecture** within a single Dart package initially (structured so core domain/DSP modules can be split into local workspace packages if the codebase grows large).

### Architectural Diagram

```mermaid
flowchart TB
    subgraph UI["Presentation / UI Layer (Flutter + Riverpod + GoRouter)"]
        Screens["Library / Now Playing / Vibes / Analysis / Settings"]
        Controllers["AsyncNotifiers & View State"]
    end

    subgraph App["Application Layer (Shared Dart)"]
        SyncUC["Library Sync Use Case"]
        PlayUC["Playback & Queue Controller"]
        CrossfadeUC["DJ Transition Planner & Crossfade Engine"]
        AnalyzeUC["Analysis Orchestrator (Isolate Pool)"]
        VibeUC["Vibe Playlist Generator"]
    end

    subgraph Domain["Domain Layer (Pure Dart — Zero OS Imports)"]
        Models["Track, Artist, Album, Playlist, HookSegment, AudioAnalysis"]
        Ports["Abstract Interfaces: MediaLibraryPort, AudioDecoderPort, ArtworkPort, PlaybackPort, PermissionPort"]
        DSP["Deterministic DSP: RMS, STFT (fftea), Onsets, BPM, Novelty, Hook Scorer"]
        Rules["Vibe Rules & Sequencing Engine"]
    end

    subgraph Data["Data & Persistence Layer (Shared Dart)"]
        Repos["Repositories (Track, Playlist, Analysis, Preferences, History)"]
        DB["Drift + sqlite3 3.x (Local SQLite)"]
        Cache["App Cache (Extracted Artwork, Waveforms)"]
    end

    subgraph Platform["Platform Integration Layer (Pigeon + Plugins)"]
        AudioStack["just_audio + audio_service + audio_session"]
        AndroidImpl["Android (Kotlin): MediaStore, ContentObserver, MediaExtractor/MediaCodec, FGS mediaPlayback"]
        iOSImpl["Future iOS (Swift): UIDocumentPicker, Security Bookmarks, AVAssetReader, AVAudioSession"]
    end

    UI --> App
    App --> Domain
    App --> Data
    Data --> Domain
    Data --> DB
    Data --> Cache
    App --> Ports
    Platform -.implements.-> Ports
    AudioStack -.implements.-> Ports
    AndroidImpl --> Platform
    iOSImpl -.Phase 6.-> Platform
```

### Recommended Folder Structure

```text
skiddo/
├── docs/                          # Architecture, ADRs, roadmap (this task)
├── pigeons/                       # Pigeon contract definitions (Dart -> Kotlin / Swift)
│   ├── media_library_api.dart
│   └── audio_decoder_api.dart
├── lib/
│   ├── main.dart                  # Composition root & Riverpod ProviderScope
│   ├── app/
│   │   ├── router.dart            # GoRouter routes & navigation shell
│   │   └── theme/                 # Design tokens & adaptive Material 3 / future Cupertino hints
│   ├── core/
│   │   ├── errors/                # Sealed Failure / AppException hierarchy
│   │   ├── logging/               # Structured logger wrapper & ring-buffer export
│   │   ├── constants/             # Analysis version IDs, defaults
│   │   └── utils/                 # Hashing, duration formatting, clamping
│   ├── domain/                    # PURE DART — NO Flutter or platform imports
│   │   ├── models/                # Track, Artist, Album, Playlist, HookSegment, AudioAnalysis, Vibe
│   │   ├── ports/                 # Abstract platform & repository interfaces
│   │   ├── audio_analysis/        # RMS, STFT, onset detection, BPM, SSM novelty, hook scorer
│   │   └── playlists/             # Vibe scoring rules, sequencing, diversity constraints
│   ├── data/
│   │   ├── database/              # Drift schema, tables, DAOs, migrations
│   │   ├── repositories/          # Drift-backed repository implementations
│   │   └── cache/                 # Artwork & compact waveform disk cache
│   ├── services/
│   │   ├── library/               # Scanner, reconciler, duplicate detector
│   │   ├── playback/              # just_audio dual-deck manager, audio_service handler, crossfade engine
│   │   ├── analysis/              # Background isolate runner, throttling, retry queue
│   │   └── permissions/           # Cross-platform permission state facade
│   ├── features/
│   │   ├── library/               # Track/album/artist lists, search, missing-file badge, rescan
│   │   ├── player/                # Full Now Playing, mini-player, queue, seek/waveform + hook markers
│   │   ├── vibes/                 # Vibe cards, generated playlists, filters, tweak controls
│   │   ├── analysis/              # Indexing & analysis progress dashboard, re-analyze controls
│   │   └── settings/              # Crossfade duration, folder filters, storage/diagnostics
│   └── platform/                  # Pigeon-generated Dart bindings & platform adapters
│       ├── generated/
│       ├── android/               # Android-only URI/permission glue (conditional/registered)
│       └── ios/                   # Future iOS adapter (Phase 6 stub/implementation)
├── android/                       # Kotlin MediaStore & MediaExtractor/MediaCodec implementations
├── ios/                           # Future Swift implementations (Phase 6)
└── test/                          # Unit, DSP, DB, widget, and contract tests
```

### Dependency Rules (Enforced by Code Review & Future Lint Rules)

- `domain/` MUST have zero imports from `flutter`, `dart:io` (where avoidable), `drift`, `just_audio`, `audio_service`, or `platform/`.
- `data/` may import `domain/`, `core/`, `drift`, `path_provider`. Never imports `features/`.
- `services/` coordinates `domain/` ports and `data/` repositories.
- `features/` depends on `services/` and `domain/` models via Riverpod providers. Never calls Pigeon APIs directly.
- `platform/` implements `domain/ports/` only and contains no business logic.

### Error-Handling & Logging Strategy

- **Typed Failures:** Use Dart 3 sealed classes (`AppFailure`: `PermissionDeniedFailure`, `FileUnavailableFailure`, `DecodeUnsupportedFailure`, `PlaybackFailure`, `DatabaseFailure`, `AnalysisCancelledFailure`) returned via explicit `Result<T, AppFailure>` types for expected operational failures (missing files, corrupt MP3s, revoked permissions) rather than uncaught exceptions.
- **Per-Track Fault Isolation:** A single corrupt audio file or permission hiccup must **never** abort a full library scan or analysis batch. Record the failure status and error reason on the track/index record and continue.
- **Structured Logging:** Wrap `logger` behind an `AppLogger` interface with levels (`debug`, `info`, `warning`, `error`), scoped tags (`[Library]`, `[Playback]`, `[Analysis]`, `[Transition]`, `[DB]`), and an in-memory/local rolling diagnostic log file (strictly stripping PII, filenames, paths, and URIs; no network upload) exportable from Settings for field debugging on real Android devices.
- **Automated Boundary Enforcement:** Add a lightweight CI import-graph check verifying zero `package:flutter`, `dart:io`, `drift`, `just_audio`, `audio_service`, or `platform/` imports inside `lib/domain/`.
- **Future Monetization Boundary:** Payments/billing are out of MVP scope; isolate future premium gating behind an optional post-MVP `EntitlementPort` only when needed.

---

## 5. Local Music Library Architecture

Android and iOS enforce fundamentally different models for accessing user audio files. Skiddo models this explicitly rather than assuming identical filesystem semantics.

### Android Library Access (MVP)

- **Discovery:** Query `MediaStore.Audio.Media.EXTERNAL_CONTENT_URI` via a thin Kotlin Pigeon bridge (`MediaLibraryApi`). Filter with `IS_MUSIC != 0` and minimum duration threshold (configurable, default `>= 15 s` to skip ringtones/UI clips), plus optional user-excluded folders (`RELATIVE_PATH` / `BUCKET_DISPLAY_NAME`).
- **Permissions by API Level:**
  - **Android 13+ (API 33+):** Request `READ_MEDIA_AUDIO`. **Do NOT request `POST_NOTIFICATIONS` upfront solely for playback** — Android 13+ explicitly exempts media-session notifications from `POST_NOTIFICATIONS` (request only if non-media alerts are added later).
  - **Android 8–12 (API 26–32):** Request `READ_EXTERNAL_STORAGE`.
  - **Permanent Denial:** Guide user to system App Settings via `permission_handler`.
- **File URI Handling:** Persist canonical `content://media/external/audio/media/<mediaStoreId>` URIs — **never** rely solely on deprecated `_DATA` absolute paths (Scoped Storage compliant). For user-selected extra folders outside MediaStore, support Android SAF (`ACTION_OPEN_DOCUMENT_TREE` with `takePersistableUriPermission`).
- **Metadata & Artwork:** Read title, artist, album, duration, MIME type, size, `DATE_MODIFIED`, `ALBUM_ID`, track number, and year from `MediaStore`, supplemented by Kotlin `MediaMetadataRetriever` when columns are missing. **Do not** copy `content://` files to temp dirs to feed `audio_metadata_reader` during bulk scans (`audio_metadata_reader` requires a `dart:io File`). Load album art via `contentResolver.loadThumbnail()` using **`MediaStore.Audio.Albums.EXTERNAL_CONTENT_URI` + `ALBUM_ID`** on `Dispatchers.IO` (blocking I/O call), deduplicate cache by album/art hash, downscale to max 512×512 WebP/JPEG, and fall back to track-level URI / embedded extraction when `album == "Unknown Album"` to prevent cover-art collisions.
- **Permission Revocation, Moves & Deletions:**
  - Re-check permission on app resume. If revoked, pause scanning, preserve user playlists and analysis history in SQLite, and surface a clear re-grant banner (do **not** wipe DB).
  - Detect deletions/moves by diffing `MediaStore` snapshot IDs and checking `openFileDescriptor` lazily on playback/analysis failure. Mark tracks as `missing` rather than hard-deleting immediately, enabling relinking when verified content identity matches (or user-confirmed relink for heuristic matches).
- **Incremental Updates:** Track `last_scan_timestamp` and per-file `DATE_MODIFIED` (**in seconds**, not milliseconds) + `SIZE`. Use a `ContentObserver` while foregrounded *plus* a cheap delta reconciliation on app resume.

### Future iOS Library Access (Phase 6)

iOS does **not** expose a general filesystem music index equivalent to Android's `MediaStore`.

- **Primary Strategy — Files App / Document Picker + Container Copy (Recommended):**
  - Use `UIDocumentPickerViewController` (via Pigeon or `file_picker`) allowing users to select audio files or folders from On My iPhone, iCloud Drive, or synced drives.
  - Because picked URLs are **security-scoped**, iOS requires calling `startAccessingSecurityScopedResource()` before reading and `stopAccessingSecurityScopedResource()` after copying/closing.
  - **Recommended default:** Copy imported files into the app's `Documents/Music/` container (with user-visible storage usage and duplicate checking by content hash). This eliminates brittle bookmark expiration, iCloud eviction surprises, and POSIX permission errors during background playback and crossfading.
- **Alternative Option — Security-Scoped Bookmarks (Opt-in):**
  - For users unwilling to duplicate storage, persist `URL.bookmarkData(options: .minimalBookmark)` in `file_references.platform_bookmark` and resolve via `URL(resolvingBookmarkData:...)` while keeping the security scope active throughout playback/decoding. Flag stale bookmarks for re-selection.
- **Apple Music / `MPMediaLibrary` Caveat:**
  - `MPMediaQuery` can enumerate Apple Music library items, but **DRM-protected Apple Music / subscription tracks cannot be decoded into raw PCM** for hook detection or fed into custom dual-player crossfading/DSP. iOS MVP should therefore clearly target **user-owned DRM-free local files** imported via Files app.
- **Expected iOS UX:** Explicit "Import Music" / "Add Folder" flow on first launch and in Settings, plus clear iCloud-download-pending indicators when referenced files aren't materialized locally.
- **Metadata Extraction:** Read ID3/MP4/FLAC tags using shared `audio_metadata_reader` with `AVAsset.load(.commonMetadata)` fallback in Swift.

### Common Indexing & Reconciliation Workflow

```mermaid
sequenceDiagram
    participant App as LibrarySyncService
    participant Port as MediaLibraryPort
    participant DB as Drift SQLite
    participant Meta as Metadata/Art Extractor

    App->>Port: listAudioEntries(sinceTimestamp)
    Port-->>App: List<PlatformAudioEntry>
    App->>DB: Load existing active & missing file_references
    App->>App: Diff by (platform_uri, size, modified_at)
    loop New or modified entries
        App->>Meta: Read tags + partial SHA-256 fingerprint
        Meta-->>App: TrackMetadata + contentHash
        App->>App: Check duplicate/relocated match by contentHash + duration
        App->>DB: Upsert Track, Artist, Album, FileReference
        App->>DB: Enqueue AudioAnalysisJob if new or modified
    end
    loop Entries absent from snapshot (full scan only)
        App->>DB: Mark file_reference status = 'missing' (preserve track & history)
    end
    App->>DB: Update library_index_state
```

### Duplicate Detection & Missing-File Recovery

1. **Content Fingerprint *(Proposal — Pending Phase 0.5b Measurement)*:** The earlier partial SHA-256 proposal (`head 64 KB + middle 64 KB + tail 64 KB + file size`) is **unreliable for audio files** because embedded album artwork and ID3 headers commonly sit in the first 64 KB–2 MB, causing retagged copies of the exact same song to fail matching. Benchmark **streaming full-file SHA-256** (synchronous vs backgrounded for large FLACs) and optional **audio-payload-only hashing** (skipping tag/art blocks) on 300–500 real tracks in **Phase 0.5b** before locking the final strategy.
2. **Identity Rule (Critical):** **Normalized metadata (`title + artist + duration`) must NEVER be treated as proof that two audio files are identical** — remasters, radio edits, live versions, and covers can share title, artist, and duration. Metadata matches are strictly **weak heuristic candidates** for flagging possible duplicates or user-confirmed relinking.
3. **Duplicate Policy:** Never auto-delete user files. Flag verified exact duplicates in the library UI (keeping one primary copy active for generated vibe playlists).
4. **Missing-File Recovery:** When a track moves or changes `MediaStore` ID, matching its **verified** `content_hash` automatically attaches the new `file_reference` to the existing `track_id`, preserving playlists, play counts, and computed hook analysis. Heuristic metadata-only matches require user confirmation.

---

## 6. Audio Playback & DJ Transition Architecture

### Playback Engine Core

Skiddo pairs three actively maintained MIT-licensed packages:

- **`just_audio` (`^0.10.6`):** Uses AndroidX Media3 ExoPlayer (since `0.9.43`) on Android and `AVPlayer` on iOS. Handles MP3, AAC/M4A, FLAC, WAV (plus OGG/Opus on Android; **OGG/Opus deferred on iOS**; ALAC on iOS), seeking, duration/position streams, `player.errorStream`, and gapless playlists via **`AudioPlayer.setAudioSources(...)`** (**note:** `ConcatenatingAudioSource` and `LoopingAudioSource` are deprecated in `just_audio` `0.10.0+`).
- **`audio_service` (`^0.18.19`):** Manages the Android **Foreground Service** (`mediaPlayback`), media notification, lock-screen controls, Bluetooth/headset media buttons, Android Auto media browser basics, and iOS `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter`. Extends legacy `androidx.media.MediaBrowserServiceCompat` (not Media3 `MediaSessionService`).
- **`audio_session` (`^0.2.4`):** Manages Android `AudioFocus` and iOS `AVAudioSession` category (`.playback`), call/alarm interruptions, ducking, and noisy/route-change events (e.g., headphone unplug pauses playback immediately).

### Playback Reliability Requirements

| Requirement | Architectural Solution |
| :--- | :--- |
| Full-song playback + jump-to-hook | Standard track sources (visual hook markers + one-tap jump-to-hook seek; never forced clip-only playback) |
| Play / Pause / Resume / Seek | Single source of truth in `SkiddoAudioHandler` extending `BaseAudioHandler`, guarded by monotonic `commandGeneration` counter |
| Queue, Next, Previous | Persistent `playback_queue` + `playback_state` tables in SQLite; insert, reorder, remove, jump-to-index |
| Shuffle & Repeat | Fisher-Yates shuffled index order (keeping current track anchored) + Repeat None / All / One |
| Background playback | Android FGS `mediaPlayback`; iOS Background Mode `audio` + `AVAudioSessionCategoryPlayback` |
| Lock-screen & BT controls | `audio_service` media actions mapped to play/pause/next/prev/seek; `MediaItem` swaps once at `t >= 0.5` |
| Dual-deck focus & interruptions | Both decks set **`handleInterruptions: false`** & **`handleAudioSessionActivation: false`** (verify `androidApplyAudioAttributes` in Phase 0.5a). One `audio_session` coordinator pauses **both** decks on transient loss and scales active gains relatively during ducking (`deckGain * duckFactor`) |
| Explicit audio offload config | Both decks set `AndroidAudioOffloadPreferences(audioOffloadMode: AndroidAudioOffloadMode.disabled, isGaplessSupportRequired: false, isSpeedChangeSupportRequired: false)` *(controlled config choice to prevent DSP bypassing `setVolume()`, **NOT proof** of smooth crossfading — verify empirically in Phase 0.5a)* |
| Output-device changes | Listen to `becomingNoisyEventStream` → pause **both** decks promptly (`PROVISIONAL`: `< 500 ms`); BT reconnect never restarts retired deck |
| State persistence | Persist current queue index, `position_ms`, queue IDs, shuffle/repeat flags, and crossfade settings on pause, track change, and app backgrounding (throttled every 5 s while playing) |

### Critical Platform Compliance Notes (Android 14–16 & iOS)

- **Android 14+ (API 34+):** Declare `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_MEDIA_PLAYBACK` permissions and `android:foregroundServiceType="mediaPlayback"` on the `audio_service` `<service>`. Required for Google Play FGS declaration.
- **Android 15+ (API 35+) Audio Focus & `audio_service` FGS Risk *(Unresolved — Phase 0.5a)*:** Apps targeting API 35+ **cannot** successfully call `requestAudioFocus()` unless they are top/visible or already running an active foreground service (`AUDIOFOCUS_REQUEST_FAILED`). In `audio_service`'s `AudioService.java`, `enterPlayingState()` promotes the service to foreground **only when `setState()` transitions `!wasPlaying && playing`** — `AudioProcessingState.buffering` with `playing: false` does **not** call `startForeground()`. **Do NOT publish a fake `playing: true` state merely to trigger FGS promotion.** Phase 0.5a must empirically test foreground cold start AND background/lock-screen/BT resume across `androidStopForegroundOnPause: true` vs `false` (watching for `ForegroundServiceStartNotAllowedException` / `AUDIOFOCUS_REQUEST_FAILED`) while logging exact lifecycle and native FGS state.
- **Android 16 (API 36):** Mandatory Google Play `targetSdk` for new phone/tablet apps since Aug 31, 2026. Keep `AudioService` initialization lightweight/lazy to avoid external binder (Android Auto/BT) create/destroy probe loops reported on Android 14–16.
- **R8 / ProGuard (Release Builds):** Preserve Media3/ExoPlayer reflection targets in `proguard-rules.pro` (`androidx.media3.**`, `android.media.AudioTrack`). Avoid AGP `8.6.x`/`8.7.x` due to a documented `just_audio` release-mode ExoPlayer bug.
- **iOS (Phase 6):** Enable `Audio, AirPlay, and Picture in Picture` in Xcode Background Modes; activate `AVAudioSession` with `.playback` **without `.mixWithOthers`** (`.mixWithOthers` signals secondary audio and can forfeit Lock Screen / `MPRemoteCommandCenter` ownership). Verify dual `AVPlayer` instances sharing `.playback` on physical iPhone hardware.

### DJ Transition Engine: MVP vs. Future

`just_audio` does **not** include built-in automated crossfading on a single player instance. Skiddo implements a **dual-deck controller** (`Deck A` and `Deck B`, two `AudioPlayer` instances) behind `PlaybackEngine`:

```mermaid
stateDiagram-v2
    [*] --> DeckAPlaying: Play Track N
    DeckAPlaying --> DeckBCuing: Remaining <= crossfadeDuration + 2s pre-buffer
    DeckBCuing --> Crossfading: Remaining <= crossfadeDuration (or outro cue)
    Crossfading --> DeckBPlaying: Volume envelope done (Deck A paused & reset)
    DeckBPlaying --> DeckACuing: Remaining <= crossfadeDuration + 2s pre-buffer
    DeckACuing --> CrossfadingAB: Remaining <= crossfadeDuration
    CrossfadingAB --> DeckAPlaying: Swap complete
```

| Capability | Phase / Tier | Implementation Approach |
| :--- | :--- | :--- |
| Gapless playback (crossfade = 0 s) | **Phase 0.5a / 2** | `AudioPlayer.setAudioSources(...)` with `useLazyPreparation: true` on primary deck *(replaces deprecated `ConcatenatingAudioSource`)* |
| Configurable crossfade (0–12 s) | **Phase 0.5a / 2 / 5** | Dual `AudioPlayer` decks; pre-load next track ~2–2.5 s before fade point; equal-power curve (`cos`/`sin` × `duckFactor`) with degraded fallback if standby deck isn't ready |
| Loudness leveling (LUFS) | **MVP (Phase 3 / 5)** | Simplified ITU-R BS.1770 `loudness_lufs` + `sample_peak_db` applied as peak-safe gain trim across crossfades |
| Volume envelope management | **Phase 0.5a / 5** | Test `30 ms` vs `50 ms` tick cadence; log timer jitter as **diagnostic telemetry** (add native Kotlin ExoPlayer ramp helper only if jitter causes audible defects) |
| Silence-aware start/end trim | **MVP (Phase 5)** | Use analyzed intro/outro RMS threshold (e.g., `-45 dBFS`) to trim dead silence on both outgoing and incoming tracks |
| Manual DJ skip with fade | **MVP (Phase 5)** | Clicking Next triggers short 1–2 s crossfade instead of abrupt cut; rapid Next spam guarded by `commandGeneration` |
| Intelligent track ordering (BPM/energy) | **MVP (Phase 4 / 5)** | Order queues toward close BPMs or harmonic halves/doubles (e.g., 120 ↔ 60 / 128 BPM) and smooth energy deltas |
| Beat alignment & tempo matching | **Post-MVP (Deferred)** | Requires time-stretching / pitch-preserving DSP and sample-accurate clock (only evaluate `flutter_soloud` or native C++ if scope expands or Phase 0.5a fails) |
| Advanced multi-band EQ & key-matching | **Post-MVP (Deferred)** | Real-time 3-band EQ, filter sweeps, chroma/Camelot wheel key compatibility |
| Hook markers & jump-to-hook | **MVP (Phase 3)** | Visual waveform markers + one-tap jump-to-hook seek (full-song playback remains primary; cancels active fade cleanly) |

*Dual-player trade-off:* Two active native decoders increase RAM (*`PROVISIONAL` estimate: ~10–25 MB; verify in Phase 0.5a*) and complicate seeking during a fade. During crossfade, the UI displays the **incoming** track as active once `t >= 0.5`, and manual seek / jump-to-hook cancels the active fade cleanly.

*Degraded-transition fallback:* If the standby deck errors or is not `ready` when the fade point arrives, cancel the cue, log the reason, let the outgoing track finish cleanly (or skip to the next track) with a non-blocking notice — never block `Play/Pause/Next/Seek` on a stuck `setAudioSource()` call.

---

## 7. Intelligent Hook Detection Architecture

Skiddo's differentiator is discovering the most engaging highlight segment ("hook" / chorus / drop) of each song **on-device**, with **no cloud APIs and no copyrighted ML training datasets**.

### Design Principles

1. **Deterministic DSP First:** All MVP analysis uses explainable, reproducible signal processing (`fftea` + custom math).
2. **ML-Ready Interface:** `HookDetector` returns standardized `HookCandidate` objects with confidence scores and `analysis_version`. An optional TFLite/CoreML refinement model can plug into the same stage later without changing database schemas or UI.
3. **Incremental & Versioned:** Track analysis is keyed by `(track_id, analysis_version, source_content_hash)`. Unchanged tracks are never re-analyzed unless the user explicitly triggers it or `analysis_version` bumps.
4. **Budget-Conscious:** Decode straight to **mono, 22,050 Hz (or 11,025 Hz for structural pass), 32-bit float PCM** in streaming chunks — never hold an entire song's decoded PCM in RAM at once.

### On-Device Analysis Pipeline

```mermaid
flowchart LR
    File["Local Audio File\n(URI / Container)"] --> Decode["Native AudioDecoderPort\n(Android: MediaExtractor+MediaCodec\nFuture iOS: AVAssetReader)"]
    Decode --> Chunk["Streaming Mono PCM\n22,050 Hz float32 chunks"]
    Chunk --> Feat["Feature Extractor\n(Dart Isolate + fftea)"]
    Feat --> RMS["RMS / Loudness Curve\n(dBFS, dynamic range)"]
    Feat --> Spec["STFT & Spectral Features\n(centroid, rolloff, flux)"]
    Feat --> Onset["Onset Strength\n& Tempogram BPM"]
    Feat --> Chroma["Chroma / MFCC-like\nBand Energies (1-2 s frames)"]
    Chroma --> SSM["Self-Similarity Matrix\n& Novelty / Repetition"]
    RMS --> Score["Hook Candidate Scorer\n(Weighted Multi-Signal)"]
    Spec --> Score
    Onset --> Score
    SSM --> Score
    Score --> Out["Persist: audio_analysis\n+ top 1–3 hook_segments\n+ compact waveform peaks"]
```

### Signal Processing Details (MVP Algorithm v1)

1. **Audio Decoding & Transport *(Proposal — Pending Phase 0.5c Measurement)*:** Native `MediaExtractor` + `MediaCodec` (Kotlin) / `AVAssetReader` (Swift) decodes compressed files to mono 22,050 Hz `float32` PCM. Proposed transport: write to a **bounded temporary cache file** (deleted immediately post-analysis) and pass path/progress over Pigeon to avoid platform-channel serialization churn — compare against chunk streaming in Phase 0.5c before finalizing.
2. **Waveform, RMS & Loudness (LUFS):** Frame size 2,048 samples (~93 ms), hop 512 samples (~23 ms) for energy/onsets; aggregate into ~200–300 normalized peak buckets for Now Playing rendering. Compute mean dBFS, peak dBFS (`sample_peak_db`), **simplified ITU-R BS.1770 integrated loudness (`loudness_lufs`)** for crossfade leveling, dynamic range / crest factor, and intro/outro silence boundaries.
3. **Spectral Analysis (`fftea`):** Windowed (Hann) FFT to extract:
   - **Spectral flux** (positive half-wave rectified magnitude delta) for onset strength.
   - **Spectral centroid** (brightness/timbral intensity) and **spectral flatness** (tonal vs noisy texture for vibe discrimination).
   - **Band energy ratios** (sub-bass/bass 20–250 Hz, mid/vocal 250 Hz–4 kHz, high 4–10 kHz).
4. **Onset Detection & BPM Estimation:**
   - Compute autocorrelation / comb-filter tempogram over the onset strength envelope in `[60, 180] BPM` (with gentle perceptual prior around 95–135 BPM to reduce octave errors like 70 vs. 140 BPM).
   - Output `bpm_estimate`, `bpm_confidence`, and `onset_density` (onsets/sec).
5. **Repetition & Structural Analysis:**
   - **Chroma resolution note:** At 22,050 Hz, a 2,048-sample linear FFT yields ~10.77 Hz bins — too coarse to separate adjacent bass semitones. Use longer FFT windows (`4,096–8,192` samples) or log-frequency/CQT band mapping for chroma-lite vectors.
   - Pool into coarser 1-second frames (or beat-synchronous frames where `bpm_confidence` is high). For a 4-minute song, ~240 frames → compact 240×240 cosine self-similarity matrix (~230 KB).
   - Compute **structural novelty** via a checkerboard kernel along the SSM diagonal and locate **high-repetition off-diagonal stripes** representing recurring musical sections.
6. **Hook Candidate Scoring:**
   - Slide candidate windows of **15–30 s** (aligned to detected section/onset boundaries) across the song, penalizing extreme intro/outro regions unless the track is very short (< 60 s).
   - Score each window:
     ```text
     hook_score =
       0.35 * normalized_repetition_score
     + 0.25 * normalized_rms_energy
     + 0.15 * normalized_onset_activity
     + 0.15 * vocal_mid_and_spectral_richness
     + 0.10 * structural_boundary_alignment
     ```
   - Apply non-maximum suppression to return up to **3 non-overlapping candidates**, storing rank-1 as primary along with a calibrated `confidence_score ∈ [0.0, 1.0]`.

### Analysis Versioning & Output Schema *(Split Versioning Proposed — Pending Phase 0.5c)*

- Proposed split: **`feature_version`** (expensive decode + compact frame features + `loudness_lufs` / `sample_peak_db` / silence boundaries / waveform peaks) and **`scorer_version`** (cheap BPM/hook/energy scoring rerun from cached features without re-decoding). Whether intermediate features live in a SQLite `BLOB` (`track_features.frames_blob`) or compressed cache files is **pending Phase 0.5c size/performance measurement**.
- Per-track output: `track_id` (UUID), `bpm` (nullable if low confidence) + `bpm_confidence`, `energy_score`, `loudness_lufs`, `sample_peak_db`, `dynamic_range_db`, `brightness_score`, `spectral_flatness`, `onset_density`, band ratios, `intro_trim_ms`, `outro_trim_ms`, 1–3 `hook_segments` (`start_ms`, `end_ms`, `confidence_score`, `energy_score`, `repetition_score`, `reason_tags`), and compact waveform peaks.

### Resource Budgets & Scheduling *(All Targets `PROVISIONAL` Until Phase 0.5c Measured)*

| Metric | `PROVISIONAL` Target (Mid-range Android Device) |
| :--- | :--- |
| Decode + DSP time per 3.5-min track | ~1.5–5.0 s (CPU-bound isolate, single worker by default) |
| 100-track library total analysis | ~3–8 minutes (incremental, resumable) |
| 500-track library total analysis | ~15–40 minutes (chunked, resumable, battery-aware) |
| Peak RAM overhead (analysis isolate) | < 40 MB |
| SQLite footprint (500 tracks + features + peaks) | ~5–30 MB *(depends on `track_features.frames_blob` vs flat cache file)* |
| Thermal / battery policy | Pause automatically if battery < 15% & not charging (configurable); yield CPU during active crossfades |

*Android 15+ note:* `mediaProcessing` FGS is capped at **6 hours per 24 hours** cumulatively in background. For MVP, analyze inside an in-app cancellable isolate queue (resuming cleanly across sessions). **`workmanager` is deferred from MVP.**

### Objective Testing & Evaluation Protocol

1. **Synthetic Signal Unit Tests:** Verify RMS/LUFS on reference tones, FFT peak bins, log-freq chroma semitone separation, BPM accuracy (±1%) on synthetic click tracks (80, 120, 140 BPM), and repetition/hook recall on synthetic `A-B-A-B-C-B` patterns.
2. **Local Non-Committed Benchmark Set:** Maintain a local validation manifest (**never commit copyrighted audio to Git**) of 30–50 user-owned songs spanning genres (pop, rock, hip-hop, EDM, acoustic, ambient) with human-labeled reference BPM and chorus/hook timestamps.
3. **Metrics (`PROVISIONAL` Expectations):**
   - **BPM Accuracy:** % within ±4% (octave-corrected) of reference BPM.
   - **Hook Overlap (IoU / Hit Rate):** Honest un-tuned pure-DSP expectation across mixed genres is **`PROVISIONAL`: ~45–55% top-1 IoU ≥ 0.5** (higher on pop/EDM, lower on ambient/classical/hip-hop); calibrate real baseline in Phase 0.5c before setting release targets.
   - **Regression Safety:** Golden feature snapshot tests ensure scoring changes measurably improve metrics before bumping versions.

---

## 8. Vibe-Based Playlist Engine

Skiddo generates vibe playlists **100% locally** using extracted audio features, track metadata, and user listening signals — zero external APIs or paid services.

### Input Signals

| Signal | Source | Notes |
| :--- | :--- | :--- |
| BPM | `audio_analysis.bpm` | Weighted down if `bpm_confidence < 0.4` |
| Energy | `audio_analysis.energy_score` | Composite of normalized RMS + onset density |
| Rhythm / Percussiveness | `onset_density`, `bass_ratio` | Distinguishes driving beats from ambient pads |
| Loudness & Dynamic Range | `loudness_dbfs`, `dynamic_range_db` | Compressed/loud tracks vs. dynamic acoustic tracks |
| Brightness / Timbre | `spectral_centroid`, `high_ratio` | Bright/crisp vs. warm/dark Late Night sound |
| Genre & Metadata | ID3/MP4 `genre`, `year`, `title` | Soft boost only (local ID3 tags are often missing or messy) |
| User Feedback | Explicit likes, thumbs-up/down in vibe, "wrong vibe" | Strongest override weight |
| Listening History | Completion rate, skip-within-30s, play count, recency | Suppresses frequently skipped tracks; boosts replay favorites |

### MVP Vibe Profiles (5 Distinct Initial Vibes)

The earlier 7-vibe draft suffered from heavy feature overlap (Chill / Relaxed / Late Night and Workout / Party / High Energy). MVP launches with **5 sharply distinct vibes**, combining loudness-normalized features, **per-library percentile/z-score normalization** (preventing skewed libraries from breaking hardcoded bounds), and extra discriminating features (`crest factor`, `spectral_flatness`, `bass_ratio`, `brightness`):

| Vibe | Target BPM | Energy (Relative) | Distinguishing Acoustic Signature | Sequencing Arc |
| :--- | :--- | :--- | :--- | :--- |
| **Chill / Unwind** | 65–102 | 0.15–0.45 | Smooth transients, wider dynamic range (crest factor), warm mid-low centroid, low onset density | Gentle wave; minimal BPM/energy jumps |
| **Late Night** | 70–115 | 0.10–0.48 | **Darkest timbre** (low spectral centroid / high-band ratio), subdued brightness, steady atmospheric dynamics | Smooth descent or steady nocturnal flow |
| **Driving / Groove** | 95–132 | 0.45–0.78 | Steady forward rhythmic pulse, balanced bass/mid, moderate onset density, low silence ratio | Steady momentum with gentle energy rises |
| **Party / Upbeat** | 108–136 | 0.62–0.92 | **Bright timbre** (high spectral centroid / high-band ratio), strong groove, vocal/mid richness | Build → peak → upbeat sustain |
| **Workout / High Energy** | 125–175 | 0.75–1.00 | **Densest onsets + strongest bass ratio + highest loudness/compression**, aggressive transients | Warm-up → sustained peak → slight cool-down |

### Initial Generation Algorithm

1. **Eligibility Filter:** Include only `available` (non-missing), primary-copy tracks with duration ≥ 45 s. Fall back gracefully to metadata-only scoring for unanalyzed tracks (labeled "Estimated").
2. **Affinity Scoring:** Normalize track features relative to library distribution alongside absolute anchors; apply triangular/Gaussian target fit + soft genre hint + canonical **`vibe_feedback`** override − damped early-skip penalty.
3. **Threshold & Diversity:** Select top candidates (`final_score >= threshold`, adaptive on small libraries). Enforce **artist spacing** (avoid same artist within 2 consecutive tracks), **same-album spacing**, and **recent-play / cross-vibe freshness penalty**. Use controlled stochastic sampling on Regenerate so repeated regenerations yield fresh mixes.
4. **DJ-Friendly Sequencing:** *Warm-up → Peak → Sustain* for Workout/Party; *Gentle wave / minimal BPM & energy jumps* for Chill/Late Night/Driving.
5. **Personalization Loop:** Explicit "Fits / Doesn't fit" toggles persist in **`vibe_feedback`** (independent of playback history). Early skips (< 30 s, repeated) apply damped decay without hiding songs from the main library.

### Quality Evaluation & Improvement

- **Automated Metrics:** Feature separation (intra-vibe variance vs. inter-vibe distance), artist diversity ratio, mean adjacent BPM/energy jump across generated queues, cold-start coverage on unanalyzed tracks.
- **User-Facing Signals:** Track completion rate inside vibe playlists, early-skip rate (< 30 s), manual playlist save/keep rate, explicit "fits vibe / doesn't fit" feedback.
- **Evolution Path:** Collect anonymous *local-only* feedback records to tune per-user vibe centroids (lightweight k-NN / centroid shift in SQLite) without ever needing a server.

---

## 9. Data & Storage Architecture

### Engine Choice

**Drift** (`^2.35.4`, MIT; requires **Dart `>=3.10.0`** on `2.33+`; defaults to `BEGIN IMMEDIATE` on `2.34+`; native FTS5 API on `2.35+`) over **`sqlite3` 3.x** (Dart Native Assets, MIT; SQLite public domain), configured via `drift_flutter` (`^0.3.1`, MIT). Note: **`sqlite3_flutter_libs` is EOL (`0.6.0+eol`) and MUST NOT be used.** 16 KB alignment of `libsqlite3.so` and Windows 11 Native Assets packaging are verified in **Phase 0.5b** *(not Phase 0.5a)*.

### Entity-Relationship Diagram *(Structural Fixes + Unmeasured Proposals Labeled)*

```mermaid
erDiagram
    artists ||--o{ track_artists : "credited on"
    tracks ||--o{ track_artists : "has credits"
    albums ||--o{ tracks : "contains"
    artists ||--o{ albums : "album artist"
    tracks ||--o{ file_references : "located at"
    tracks ||--o{ track_features : "PROPOSAL: cached features"
    tracks ||--o{ audio_analysis : "analyzed as"
    tracks ||--o{ hook_segments : "has candidates"
    tracks ||--o{ playlist_tracks : "included in"
    playlists ||--o{ playlist_tracks : "orders"
    tracks ||--o{ playback_queue : "queued in"
    tracks ||--o{ vibe_feedback : "rated for vibe"
    tracks ||--o{ playback_history : "played in"
    tracks ||--o| library_index_state : "tracks scan state"
    tracks ||--o| analysis_jobs : "PROPOSAL: job queue"

    artists {
        text id PK
        text name
        text sort_name
    }
    track_artists {
        text track_id PK,FK
        text artist_id PK,FK
        text role PK
        int position
    }
    albums {
        text id PK
        text album_artist_id FK
        text title
        int year
        text artwork_cache_key
    }
    tracks {
        text id PK
        text album_id FK
        text title
        text artist_display
        text normalized_key
        int duration_ms
        int track_number
        text genre
        int year
        text content_hash
        text duplicate_group_id
        bool is_primary_copy
        text availability_status
        int created_at
        int updated_at
    }
    file_references {
        text id PK
        text track_id FK
        text platform
        text uri_or_path
        text storage_mode
        blob platform_bookmark
        text mime_type
        int file_size_bytes
        int file_modified_at
        bool is_active
    }
    track_features {
        text id PK
        text track_id FK
        text feature_version
        text source_content_hash
        int sample_rate_hz
        real frame_hop_s
        blob frames_blob
        real loudness_lufs
        real sample_peak_db
        int intro_trim_ms
        int outro_trim_ms
        blob waveform_peaks
        int analyzed_at
    }
    audio_analysis {
        text id PK
        text track_id FK
        text feature_version
        text scorer_version
        real bpm
        real bpm_confidence
        real energy_score
        real dynamic_range_db
        real brightness_score
        real spectral_flatness
        real onset_density
        real bass_ratio
        real mid_ratio
        real high_ratio
        text status
        text error_message
        int analyzed_at
    }
    hook_segments {
        text id PK
        text track_id FK
        text analysis_id FK
        int rank
        int start_ms
        int end_ms
        real confidence_score
        real energy_score
        real repetition_score
        text reason_tags_json
    }
    playlists {
        text id PK
        text name
        text type
        text vibe_key
        bool is_pinned
        text description
        int created_at
        int updated_at
    }
    playlist_tracks {
        text id PK
        text playlist_id FK
        text track_id FK
        int position
        real vibe_score
        int added_at
    }
    playback_queue {
        int position PK
        text track_id FK
        text source_playlist_id FK
        int added_at
    }
    playback_state {
        int id PK
        int current_queue_position
        int position_ms
        text shuffle_mode
        text repeat_mode
        int updated_at
    }
    vibe_feedback {
        text track_id PK,FK
        text vibe_key PK
        text feedback
        int updated_at
    }
    playback_history {
        text id PK
        text track_id FK
        text playlist_id FK
        text vibe_key
        int started_at
        int played_ms
        bool completed
        bool skipped_early
    }
    user_preferences {
        text key PK
        text value_json
        int updated_at
    }
    library_index_state {
        text track_id PK,FK
        text last_scan_id
        int last_seen_at
        int updated_at
    }
    analysis_jobs {
        text track_id PK,FK
        text target_feature_version
        text status
        int attempts
        text last_error
        int next_retry_at
        int updated_at
    }
```

### Core Storage Design Decisions & Open Proposals

1. **Stable Track Identifiers:** `tracks.id` is an immutable UUID v4 generated at first discovery — **never** an Android `MediaStore._ID` or filesystem path.
2. **Structural Integrity Fixes (Planned for Phase 1):** `track_artists` join table (multi-artist/featuring support), `UNIQUE(platform, uri_or_path)` on `file_references`, surrogate `id PK` on `playlist_tracks` (allows intentional duplicate entries in manual playlists), dedicated `playback_queue` + singleton `playback_state`, canonical `vibe_feedback` table, narrowed `library_index_state`, and explicit indexes (`file_references(track_id)`, `tracks(content_hash)`, `tracks(duplicate_group_id)`, `playlist_tracks(playlist_id, position)`, `playback_history(track_id, started_at)`).
3. **Proposals Requiring Measurement *(Do NOT Lock Final Schema Prematurely)*:**
   - **`track_features.frames_blob`:** Storing compressed intermediate DSP vectors in SQLite `BLOB` vs flat cache files pending Phase 0.5c per-track size & read-latency measurements.
   - **Full-file SHA-256 hashing strategy:** Measure in Phase 0.5b before locking synchronous vs background vs audio-payload-only hashing. **`tracks.normalized_key` is strictly a weak heuristic candidate — never proof of identical audio.**
   - **Persistent `analysis_jobs` table:** Separate queue table vs lightweight status columns on `audio_analysis`, finalized after Phase 0.5c decode/retry testing.
4. **Concurrency & Data Recovery:** Enable SQLite **WAL mode** and foreign keys (`PRAGMA foreign_keys=ON`), run Drift on a dedicated background isolate (single-writer safety with `BEGIN IMMEDIATE`), create an atomic DB backup copy before `onUpgrade` migrations, and provide JSON export of playlists, preferences, and `vibe_feedback`.

---

## 10. Dependencies & Technology Stack

Versions and maintenance statuses reflect pub.dev / upstream documentation verified on **`2026-12-19`** (re-verify exact patch versions at Phase 0.5a / Phase 1 scaffolding time).

### 10.1 Provisional Android & Flutter Toolchain Matrix

> **All versions below are `PROVISIONAL` until a real compatibility build succeeds in Phase 0.5a / 0.5b.**

| Component | Provisional Target | Compatibility Notes & Official Source (`2026-12-19`) |
| :--- | :--- | :--- |
| **Flutter SDK** | **`3.47.x`** *(Aug 2026)* | Alternates: `3.44.x` (May 2026), `3.41.x` (Feb 2026). All exceed `just_audio 0.10.x`'s `>=3.27.0`. (`3.44+` introduced AGP 9 + transitional `android.builtInKotlin=false` / `android.newDsl=false` flags.) Source: `docs.flutter.dev/release/release-notes` |
| **Dart SDK** | **`3.13.x`** *(bundled w/ 3.47)* | (`3.12.x` w/ `3.44`; `3.11.x` w/ `3.41`). Exceeds `drift 2.33–2.35`'s `>=3.10.0`. Source: `pub.dev/packages/drift/versions` |
| **Android `compileSdk` / `targetSdk`** | **`36` (Android 16)** | Mandatory for new Google Play phone/tablet apps since Aug 31, 2026 (`minSdk = 26`). Source: `developer.android.com` |
| **AGP (Android Gradle Plugin)** | **`8.13.2`** *(preferred provisional)* | AGP `8.13.x` supports up to **API `36.1`**; `8.13.2` bundles R8 `8.13.19` adding **Kotlin 2.3** support. **Do NOT use AGP `8.9.0`/`8.9.1` for API 36** (max official API is `35`; `8.9.1` only backported `VERSION_CODES_FULL` for preview). Avoid AGP `8.6.x`/`8.7.x` (`just_audio` release-mode ExoPlayer bug). Defer AGP `9.0` until all plugins confirm built-in Kotlin support. Source: `developer.android.com/build/releases/agp-8-13-0-release-notes` |
| **Gradle Wrapper** | **`8.13`** | Verified minimum & default for AGP `8.13`. (**Gradle `8.7` is insufficient**; even AGP `8.9` requires Gradle `8.11.1`.) |
| **JDK** | **`17`** | Minimum & default for AGP `8.9–8.13` and Gradle `8.13`. |
| **Android SDK Build Tools** | **`35.0.0`** | Minimum & default for AGP `8.13`. |
| **Kotlin Gradle Plugin (KGP)** | **`2.3.10`** *(preferred provisional)* | **Exact range distinction (`kotlinlang.org`):** `2.3.0` supports Gradle `7.6.3–9.0.0` and **AGP `8.2.2–8.13.0`** *(does NOT officially list `8.13.2`)*; **`2.3.10–2.3.21`** supports Gradle `7.6.3–9.0.0` and **AGP `8.2.2–9.0.0`** *(covers `8.13.2`)*. Verify plugin compatibility during Phase 0.5a. |
| **Android NDK** | **`r28+`** *(preferred)* | Compiles **16 KB-aligned by default** and undefines `PAGE_SIZE` on 64-bit ABIs (overrides AGP `8.13` default `27.0.12077973`). **If forced onto NDK `r27`:** pass `-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384` (CMake `target_link_options` / ndk-build `LOCAL_LDFLAGS`) **plus** `-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON` / `APP_SUPPORT_FLEXIBLE_PAGE_SIZES := true` (or `-D__BIONIC_NO_PAGE_SIZE_MACRO`). Source: `developer.android.com/guide/practices/page-sizes` |

### 10.2 Commercial Readiness, Licensing & Store Requirements

- **OSS Attribution & SBOM:** Flutter's BSD-3-Clause covers only the SDK. Commercial releases must ship an accessible Open Source Licenses screen covering Dart packages **plus native dependencies** (AndroidX Media3 Apache-2.0, `fftea` `NOTICE`, SQLite, etc.), backed by a CI license-inventory/SBOM check.
- **Disallowed Licenses:** Zero GPL/AGPL/LGPL copyleft packages or paid commercial SDKs (`@rntp/player` v5, `enable_vst3: true` on `flutter_soloud`, FFmpegKit forks).
- **16 KB Memory Page Size:** Mandatory for Google Play API 35+ updates by **February 1, 2027**. Verify `libsqlite3.so` and all `.so` files in **Phase 0.5b** *(not Phase 0.5a)* and before Phase 5 beta using APK Analyzer + a 16 KB emulator image.
- **Google Play Disclosures:** `targetSdk = 36`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK` declaration video/text (never misuse for offline analysis), and accurate Data Safety form.
- **Apple Privacy Manifest (Phase 6):** Include `PrivacyInfo.xcprivacy` declaring required-reason APIs and third-party SDK manifests.
- **Privacy & Diagnostics:** Zero cloud audio/metadata upload. Rolling diagnostic logs exclude PII, filenames, paths, and URIs. Opt-in crash reporting policy remains an open pre-beta product decision.
- **Copyright & Patent Hygiene:** On-device analysis of user-owned DRM-free files only; never commit copyrighted audio to Git; never upload/export raw audio excerpts or fingerprints; prefer OS-provided decoders over bundled software codecs.
- **Monetization:** **Payments / billing (Play Billing, StoreKit, RevenueCat) are out of MVP scope.**

### 10.3 Recommended Dependencies

| Package | Purpose | Why Needed | Android | iOS | Maintenance Status | License | Known Limitations | Alternatives |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `flutter_riverpod` (`^3.5.0`) | State management & DI | Testable, compile-safe reactive state & repository injection | Yes | Yes | Active | MIT | Major version migrations require careful review | `bloc` / `provider` |
| `go_router` (`^18.2.1`) | Navigation & deep links | Declarative shell routing for Library/Vibes/Player/Settings | Yes | Yes | Active (flutter.dev) | BSD-3-Clause | Complex stateful modals need careful config | `auto_route` |
| `just_audio` (`^0.10.6`) | Core audio playback | Mature Media3 ExoPlayer + `AVPlayer` wrapper; `setAudioSources` gapless | Yes | Yes | Active (`ryanheise.com`) | MIT (+ Media3 Apache-2.0) | No built-in crossfade; `ConcatenatingAudioSource` deprecated; single-maintainer risk; avoid AGP 8.6/8.7 | `flutter_soloud`, custom native |
| `audio_service` (`^0.18.19`) | Background playback & media controls | Android FGS, lock screen, BT, iOS Now Playing/Remote | Yes | Yes | Active (`ryanheise.com`) | MIT | Uses legacy `MediaBrowserServiceCompat`; FGS promotes only on `!wasPlaying && playing`; AGP 9 `.kts` update (verify on AGP `8.13.2`) | Custom Kotlin `MediaSessionService` |
| `audio_session` (`^0.2.4`) | Audio focus & route changes | Interruptions, relative ducking, headphone unplug handling | Yes | Yes | Active (`ryanheise.com`) | MIT | Android 15+ background-resume risk (Phase 0.5a) | Native platform channel |
| `drift` (`^2.35.4`) + `drift_flutter` (`^0.3.1`) + `drift_dev` (`^2.35.x`) | Local relational database | Type-safe SQL, reactive streams, migrations, `BEGIN IMMEDIATE` | Yes | Yes | Active | MIT | Requires Dart `>=3.10.0` (`2.33+`); codegen build step | `sqflite`, `isar` |
| `sqlite3` (`^3.x`) | Native SQLite binding | Bundles modern SQLite via Dart Native Assets | Yes | Yes | Active | MIT (core PD) | Verify Windows packaging & **16 KB `libsqlite3.so` alignment** in Phase 0.5b | Platform system SQLite |
| `pigeon` (`^30.0.5`) | Typed platform contracts | Safe Dart ↔ Kotlin / Swift bridges for library & PCM decode | Yes | Yes | Active (flutter.dev) | BSD-3-Clause | Codegen step on contract edits | Raw `MethodChannel` |
| `permission_handler` (`^13.1.0`) | Runtime permissions | Unified `READ_MEDIA_AUDIO`, settings redirect | Yes | Yes | Active | MIT | Verify AGP `8.13.2` / Kotlin `2.3.10` build | Native Kotlin/Swift calls |
| `file_picker` (`^13.6.3`) | File/folder picking | Android SAF fallback & iOS Files picker baseline | Yes | Yes | Active | MIT | `12.0+` API returns `List<PlatformFile>`; bookmark glue needs Swift | Native `UIDocumentPicker` |
| `audio_metadata_reader` (`^1.8.1`) | Audio tag parsing | Pure-Dart ID3/MP4/FLAC/Vorbis & embedded art (**file paths only**) | Path only | Yes | Active | MIT | Requires `dart:io File` — unusable directly on Android `content://` URIs | `MediaMetadataRetriever` / `AVAsset` |
| `path_provider` (`^2.1.6`) | App sandbox directories | Locate DB, artwork cache, temp decode, iOS `Documents/Music` | Yes | Yes | Active (flutter.dev) | BSD-3-Clause | — | — |
| `fftea` (`^1.5.0+1`) | FFT / STFT DSP | Fast pure-Dart spectral analysis for onset/BPM/hook detection | Yes | Yes | Active | Apache-2.0 | Preserve Apache-2.0 `NOTICE`; pure Dart | Native Accelerate/FFTW via FFI |
| `crypto` (`^3.2.0`) | SHA-256 hashing | Track fingerprinting & duplicate detection *(strategy pending 0.5b)* | Yes | Yes | Active (dart.dev) | BSD-3-Clause | Measure full-file FLAC hash time in Phase 0.5b | xxHash / audio-payload hash |
| `logger` (`^2.8.0`) | Structured logging | Tagged zero-PII diagnostic logging | Yes | Yes | Active | MIT | Pair with rolling local file sink | `talker` (`^5.3.0`, MIT) |
| `mocktail` (`^1.0.5`) | Test mocking (dev) | Null-safe mocks without extra codegen | Yes | Yes | Active | MIT | — | `mockito` |

### Explicitly Rejected or Deferred Packages

| Package | Status | Reason |
| :--- | :--- | :--- |
| `on_audio_query` | **Rejected (archived)** | Repo (`LucJosin/on_audio_query`, last release `2.9.0` May 2023) was **archived August 16, 2025**. A thin Pigeon `MediaStore` bridge gives full control over URIs, Android 13–16 changes, and `ContentObserver`. |
| `sqlite3_flutter_libs` | **Rejected (EOL)** | Marked `0.6.0+eol` and obsolete with `sqlite3` 3.x Native Assets hooks. |
| `workmanager` (`^0.10.10`) | **Deferred (Post-MVP)** | MIT, active, but OEM Android battery killers throttle background jobs; in-app resumable isolate queue suffices for MVP. |
| `ffmpeg_kit_flutter` | **Rejected for MVP** | Upstream `arthenica/ffmpeg-kit` is retired/archived (binaries removed). Forks add large binary size and **LGPL-3.0 / GPL-3.0** compliance overhead. |
| `flutter_soloud` (`5.6.0`) | **Deferred (Post-MVP)** | **MIT / Zlib** by default (AAC/M4A supported via `MediaCodec`/`AudioToolbox`; **never** set `enable_vst3: true` — Steinberg/GPLv3, desktop-only). Only evaluate if Phase 0.5a fails or beat-sync/EQ enter scope. |

---

## 11. Testing & Quality Strategy

### Testing Pyramid

1. **Unit Tests (Fast, Windows/CI, no device needed)**
   - **DSP & Hook Detection:** Synthetic waveforms (sine, noise, click tracks at 80/120/140 BPM, synthetic `A-B-A-B-C-B` structure), edge cases (silence, < 15 s clips, mono/stereo, clipping).
   - **Vibe Playlist Engine:** Rule scoring bounds, cold-start unanalyzed fallback, artist diversity spacing, BPM/energy sequencing continuity, feedback/skip adjustments.
   - **Library Reconciliation:** Diffing new/modified/deleted/relocated tracks, partial-hash duplicate grouping, permission-revoked preservation.
   - **Data & Database:** Drift in-memory SQLite CRUD, foreign key constraints, `analysis_version` coexistence, and migration upgrade tests from v1 → vN.
   - **Crossfade Math:** Equal-power envelope conservation (`cos² + sin² == 1`), trigger timing, cancellation on manual seek/pause.

2. **Integration Tests (Android Emulator & Physical Devices)**
   - End-to-end `MediaStore` scan → DB persistence → artwork cache creation.
   - Full playback lifecycle: load → play → pause → seek → queue advance → app kill/restore.
   - Dual-player crossfade stability over 20+ consecutive track transitions with no memory leaks or dropped audio.
   - Native PCM decode contract test across MP3, M4A/AAC, FLAC, WAV, and OGG fixtures plus 1 intentionally corrupted file.

3. **Android Device & OEM Matrix Testing**
   - **OS versions:** Android 10/11 (legacy storage), Android 12/13 (`READ_MEDIA_AUDIO`), Android 14 (`mediaPlayback` FGS), Android 15/16 (strict audio focus & intent rules).
   - **OEM skins:** Test at least 1 stock/Pixel-like device plus 1–2 aggressive battery-management OEMs (e.g., Samsung One UI, Xiaomi HyperOS/MIUI, OnePlus) for background playback survival.
   - **Scenarios:** Screen-off 30-min playback, lock-screen scrub/skip, Bluetooth headset disconnect & reconnect, incoming phone call / navigation ducking, runtime permission revocation mid-session, 500-track stress library scan + incremental analysis.

4. **Future iOS Testing Matrix (Phase 6 — No Mac Required Now)**
   - Same pure-Dart unit/DSP/DB/playlist suite runs unchanged on macOS CI.
   - `UIDocumentPickerViewController` import, container copy, duplicate skip, and security-scoped bookmark resolution (including stale bookmark & iCloud-evicted file recovery).
   - `AVAudioSession` background playback, screen-off dual-`AVPlayer` crossfade, Control Center / AirPods controls, call interruption & resume.
   - `AVAssetReader` PCM decode parity check against Android reference output on identical test fixtures (verify RMS/BPM/hook consistency within small floating-point tolerance).
   - TestFlight device testing across at least two iOS versions.

---

## 12. Technical Risks, Assumptions & Open Questions

### Technical Risks & Mitigations

| Risk | Severity | Likelihood | Mitigation |
| :--- | :--- | :--- | :--- |
| Dual-`AudioPlayer` crossfade glitches / deck leaks / offload bypass | **Critical** | Medium–High | Validate first in **Phase 0.5a** (standalone Android spike, R8 release, Screen ON/OFF, primary audible/behavioral gates + jitter diagnostic telemetry); keep `PlaybackPort` escape hatch. |
| **Android 15+ background-resume audio-focus / `audio_service` FGS promotion** | **High** | Medium | Unresolved **Phase 0.5a** risk (`enterPlayingState()` promotes FGS only on `!wasPlaying && playing`; never fake `playing: true`). Test `androidStopForegroundOnPause: true` vs `false` on real Android 15/16 hardware. |
| Single-maintainer bus factor (`ryanheise`) + legacy `MediaBrowserServiceCompat` | **High** | Medium | Isolate behind `PlaybackPort`; lazy service init for Android 14–16 probes. |
| **16 KB page-size failure (`libsqlite3.so` / future `.so`)** | **High** | Medium | Prefer **NDK `r28+`**; verify `libsqlite3.so` in **Phase 0.5b** (APK Analyzer + 16 KB emulator) and before Phase 5 beta (Google Play deadline **Feb 1, 2027**). |
| Hook detection falls short on non-pop/flat-dynamic genres | **High** | High | Honest confidence UI (hide low-confidence markers), log-freq/longer-window chroma, calibrate real baseline in **Phase 0.5c**. |
| Vibe playlists feel repetitive on skewed small libraries | **Medium–High** | High | 5 distinct vibes + library-relative normalization + album/freshness diversity + canonical `vibe_feedback`. |
| Loudness jumps across mastered vs dynamic tracks during crossfades | **Medium** | High | Simplified LUFS + `sample_peak_db` leveling in Phase 3 / Phase 5. |
| Embedded artwork breaks partial hashing / false metadata merges | **Medium** | High | Benchmark full-file/payload hashing in **Phase 0.5b**; never treat normalized metadata as proof of identical audio. |
| Native `MediaCodec` variance / **OGG/Opus unsupported natively on iOS** | **Medium** | Medium | Per-track timeout (20 s), `decode_unsupported` fallback; OGG/Opus explicitly deferred on iOS. |
| OEM background killers stop playback or analysis | **Medium** | High | `mediaPlayback` FGS protects playback; resumable in-app queue for analysis (no `workmanager` in MVP). |
| AGP `8.13.2` / Kotlin `2.3.10` / Flutter `3.47.x` plugin friction | **Medium** | Medium | All toolchain versions remain **provisional** until Phase 0.5a/0.5b compatibility builds succeed. |

### Assumptions & Unverified Items

- **Assumption:** Target users own DRM-free local files. DRM-protected streaming downloads cannot be analyzed or crossfaded on either platform.
- **Unverified on hardware (Phase 0.5a):** Dual-`AudioPlayer` audible quality, volume ramp smoothness with offload disabled, Android 15+ background-resume focus/FGS behavior, `androidApplyAudioAttributes` setting, and R8/memory stability on physical Android devices.
- **Unverified on hardware (Phase 0.5b):** `sqlite3` `3.x` Windows 11 Native Assets build, `libsqlite3.so` 16 KB alignment, `MediaStore` / `MediaMetadataRetriever` / `loadThumbnail()` throughput, and full-file SHA-256 timing.
- **Unverified on hardware (Phase 0.5c):** `MediaCodec` temp-file PCM throughput/RAM, `track_features` compressed blob size, and honest multi-genre hook/BPM baseline accuracy.
- **Unverified until Mac access (Phase 6):** Dual-`AVPlayer` sharing `.playback` without `.mixWithOthers`, `AVAssetReader` throughput, and iOS Privacy Manifest validation.

### Open Questions

1. Should Skiddo's Android library scan default to **all `MediaStore` music** (`IS_MUSIC != 0`, `>= 15 s`) with easy folder exclusion, or prompt for **included/excluded folders** on first run?
2. Should commercial beta allow **opt-in crash-only reporting** (zero song names, paths, or URIs), or ship with **zero network permissions**?
3. What is the preferred **backup format** (local JSON export vs. Android Auto Backup)?
4. Which **physical Android device model(s) and OS versions** will be used for Phase 0.5a (ideally including an Android 15/16 device)?
5. What exact **Flutter/Dart/AGP/Kotlin/NDK versions** pass the first real Phase 0.5a/0.5b compatibility builds?
