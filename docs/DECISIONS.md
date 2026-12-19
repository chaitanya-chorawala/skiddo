# Skiddo — Architectural Decision Records (ADRs)

> **Status:** Revised Architecture Decision Log (Issue #3 — Post-Audit Revision)  
> **Scope:** Documentation and technical research only. No application code, project scaffolding, or dependencies exist yet.  
> **Verification Date:** `2026-12-19` (toolchain versions provisional until real compatibility build succeeds)  
> **Companion Documents:** [ARCHITECTURE.md](./ARCHITECTURE.md) · [ROADMAP.md](./ROADMAP.md)

---

## ADR Index

| ID | Title | Status |
| :--- | :--- | :--- |
| [ADR-001](#adr-001-cross-platform-framework-selection--flutter--dart) | Cross-Platform Framework Selection — Flutter / Dart | Accepted |
| [ADR-002](#adr-002-android-first-ios-ready-modular-architecture) | Android-First, iOS-Ready Modular Architecture | Accepted |
| [ADR-003](#adr-003-playback-engine--just_audio--audio_service--audio_session-with-dual-player-crossfade) | Playback Engine — `just_audio` + `audio_service` + `audio_session` | Accepted *(Pending Phase 0.5a)* |
| [ADR-004](#adr-004-local-music-library-access-via-custom-pigeon-bridges) | Local Music Library Access via Custom Pigeon Bridges | Accepted |
| [ADR-005](#adr-005-on-device-audio-decoding--native-os-decoders-over-ffmpeg) | On-Device Audio Decoding — Native OS Decoders over FFmpeg | Accepted *(Transport Provisional)* |
| [ADR-006](#adr-006-hook-detection--deterministic-dsp-first-ml-ready-interface) | Hook Detection — Deterministic DSP First, ML-Ready Interface | Accepted *(Storage Provisional)* |
| [ADR-007](#adr-007-vibe-playlist-engine--local-rule-based-scoring-5-distinct-vibes) | Vibe Playlist Engine — Local Rule-Based Scoring (5 Distinct Vibes) | Accepted |
| [ADR-008](#adr-008-local-database--drift-with-sqlite3-3x-native-assets) | Local Database — Drift with `sqlite3` 3.x Native Assets | Accepted *(Pending Phase 0.5b)* |
| [ADR-009](#adr-009-stable-track-identity--duplicate-detection-strategy) | Stable Track Identity & Duplicate Detection Strategy | Accepted *(Hashing Provisional)* |
| [ADR-010](#adr-010-state-management-di-and-routing--riverpod--gorouter) | State Management, DI, and Routing — Riverpod + GoRouter | Accepted |
| [ADR-011](#adr-011-background-analysis-scheduling--android-1416-compliance) | Background Analysis Scheduling & Android 14–16 Compliance | Accepted |
| [ADR-012](#adr-012-loudness-leveling--proposed-featurescorer-version-split) | Loudness Leveling & Proposed Feature/Scorer Version Split | Proposed *(Pending Phase 0.5c)* |
| [ADR-013](#adr-013-commercial-readiness-licensing-privacy--store-compliance) | Commercial Readiness, Licensing, Privacy & Store Compliance | Accepted |

---

## ADR-001: Cross-Platform Framework Selection — Flutter / Dart

### Context
Skiddo must be built and tested on **Android** from a **Windows 11** workstation today, while remaining architected for future **iOS** delivery when macOS/Xcode access becomes available. The app combines responsive media UI, local database management, reliable background audio playback, and CPU-bound on-device audio DSP for 100–500 local tracks.

### Options Considered
1. **Flutter / Dart**
2. **React Native (New Architecture)**
3. **Native Android (Kotlin/Jetpack Compose) + Future Native iOS (Swift/SwiftUI)**
4. **Kotlin Multiplatform (KMP) + Compose Multiplatform (CMP)**

### Selected Option
**Flutter / Dart**

### Reasoning
- **Code sharing:** ~85–90% of the app (UI, state, Drift DB, DSP, hook detection, playlist rules, transition planner) is shared Dart compiling AOT to ARM64 on both Android and iOS.
- **Audio ecosystem & licensing:** `just_audio`, `audio_service`, and `audio_session` are mature, actively maintained, and **MIT-licensed** (with AndroidX Media3/ExoPlayer Apache-2.0). By contrast, React Native's leading playback library (`react-native-track-player` v5 / `@rntp/player`) requires a **paid commercial license** for any for-profit, non-profit, or government entity (Personal/Educational use free only), while v4 (Apache-2.0) lacks New Architecture support. Note: `react-native-audio-api` (Software Mansion, open-source C++ Web Audio engine) offers strong low-level graph/GainNode mixing, but lacks turnkey lock-screen/media-session controls and would require significant DIY native glue.
- **DSP performance:** Dart isolates run `Float32List` FFT/STFT math off the UI thread with predictable performance and no JS-bridge serialization penalty. If real-time C++ DSP is ever needed, `dart:ffi` integrates directly.
- **Windows 11 workflow:** First-class Android SDK, emulator, ADB, and VS Code / Android Studio ergonomics without macOS dependencies during MVP phases.
- **KMP/CMP comparison:** KMP/CMP has strong shared Kotlin ergonomics, but its iOS background-audio and local-media ecosystem is younger than Flutter's, requiring significantly more bespoke native Swift playback code later.

### Consequences
- **Positive:** Single language and repository; fast unit testing of DSP/DB/playlists without devices; permissive open-source license footprint with no commercial playback licensing fees.
- **Negative:** Requires writing small Kotlin (and later Swift) Pigeon bridges for `MediaStore`, `MediaExtractor`/`MediaCodec`, `UIDocumentPicker`, and `AVAssetReader`. Introduces **single-maintainer bus-factor risk** on `ryanheise` packages (`just_audio`, `audio_service`, `audio_session`), mitigated by isolating playback behind `PlaybackPort`.

### Deferred Decisions
- Final pinned Flutter/Dart/AGP/Gradle/Kotlin/NDK versions (**provisional targets:** Flutter `3.47.x` / Dart `3.13.x`, AGP `8.13.2`, Gradle `8.13`, Kotlin `2.3.10`, JDK `17`, NDK `r28+` — pending real compatibility build in Phase 0.5a/0.5b).
- Whether to split `lib/domain/` into a standalone Dart workspace package once the codebase grows beyond MVP.

---

## ADR-002: Android-First, iOS-Ready Modular Architecture

### Context
Developing on Windows 11 prevents compiling or testing iOS builds during Phases 0–5. Without strict architectural boundaries, Android assumptions (`content://` URIs, `MediaStore` IDs, `READ_MEDIA_AUDIO`, `_DATA` paths) easily leak into core logic and force a rewrite when iOS begins.

### Options Considered
1. **Android-coupled MVP, refactor for iOS later**
2. **Strict layered architecture with pure-Dart domain & typed platform ports from day one**

### Selected Option
**Strict layered architecture with pure-Dart domain & typed platform ports from day one**

### Reasoning
- Enforcing pure-Dart domain code and opaque `file_references` costs almost zero extra effort upfront while eliminating the primary cause of cross-platform rewrites.
- Every shared dependency is gated on iOS support and permissive licensing before adoption.
- Platform behaviors (Android `MediaStore` vs. iOS Files / `UIDocumentPicker` container copy) are explicitly modeled as different implementations of `MediaLibraryPort`.
- **OGG/Opus deferred on iOS:** iOS `AVFoundation` lacks native OGG Vorbis container/codec support and standalone `.ogg`/`.opus` demuxing. iOS v1 guarantees MP3, M4A/AAC, ALAC, FLAC, and WAV; OGG/Opus remains Android-only until reassessed in Phase 6.

### Consequences
- **Positive:** Phase 6 iOS implementation adds Swift adapters and Xcode configuration without rewriting database schemas, DSP, playback queues, or UI.
- **Negative:** Slightly more interface boilerplate and discipline during early Android feature work.

### Deferred Decisions
- iOS-specific visual polish (e.g., adaptive Cupertino sheets/transitions vs. Material 3 on iOS) deferred to Phase 6.

---

## ADR-003: Playback Engine — `just_audio` + `audio_service` + `audio_session` with Dual-Player Crossfade

### Context
Skiddo requires full-song playback, gapless queuing, background playback, lock-screen/Bluetooth controls, interruption/route handling, and smooth DJ crossfades on Android (and later iOS).

### Options Considered
1. **`just_audio` + `audio_service` + `audio_session` (dual `AudioPlayer` instances for crossfade)**
2. **`flutter_soloud` (C++/miniaudio real-time audio engine)**
3. **Custom native Android `Media3`/`MediaSessionService` + future native iOS `AVPlayer` plugin**

### Selected Option
**`just_audio` + `audio_service` + `audio_session` with dual `AudioPlayer` instances for MVP crossfading** *(Status: Accepted — Pending Phase 0.5a Hardware Validation)*

### Reasoning
- `just_audio` (`^0.10.6`, MIT; AndroidX Media3 ExoPlayer since `0.9.43`, Apache-2.0), `audio_service` (`^0.18.19`, MIT), and `audio_session` (`^0.2.4`, MIT) are the most battle-tested Flutter audio stack across Android and iOS (`AVPlayer` / `AVAudioSession`).
- Gapless playback (`0 s` crossfade) uses `AudioPlayer.setAudioSources(...)` (**not** `ConcatenatingAudioSource`, which is deprecated in `just_audio` `0.10.0+`; `LoopingAudioSource` is also deprecated, and errors come from `player.errorStream`).
- `just_audio` lacks a built-in crossfade, so Skiddo manages two decks (`Deck A` / `Deck B`) with an equal-power gain curve (`cos` / `sin`) and pre-loading:
  - Both decks **must** set `handleInterruptions: false` and `handleAudioSessionActivation: false` so a single `audio_session` coordinator owns focus, relative ducking, and `becomingNoisy` across both players (verify `androidApplyAudioAttributes: false` vs `true` in Phase 0.5a).
  - Both decks **must** explicitly pass `AndroidAudioOffloadPreferences(audioOffloadMode: AndroidAudioOffloadMode.disabled, isGaplessSupportRequired: false, isSpeedChangeSupportRequired: false)` (replacing deprecated `androidOffloadSchedulingEnabled`). **Important:** Disabling offload is a *controlled configuration choice* to prevent hardware DSP from bypassing software `setVolume()` — it is **not proof** of smooth crossfading; actual ramp behavior must be verified empirically on physical devices.
- Writing a custom native engine from scratch before validation would delay core product learning and double platform-specific maintenance.

### Consequences
- **Positive:** Fast path to testing reliable Android background audio, lock-screen controls, and MVP crossfades; clean future iOS support; preserves full-song playback, equal-power crossfade, loudness leveling, and jump-to-hook.
- **Negative:** Two active decoders add RAM overhead (*provisional estimate: ~10–25 MB; verify in Phase 0.5a*) during fades. `audio_service` `0.18.19` still extends legacy `androidx.media.MediaBrowserServiceCompat` (not Media3 `MediaSessionService`). Single-maintainer bus-factor risk across all three `ryanheise` packages. **Unresolved Phase 0.5a risk:** In `audio_service`'s `AudioService.java`, `enterPlayingState()` promotes the foreground service *only* when `setState()` transitions `!wasPlaying && playing` (buffering with `playing: false` does not call `startForeground()`). On Android 15+, background-resume audio focus (`requestAudioFocus()`) requires the app to be either top/visible or running an active FGS — Skiddo **must not publish a false `playing: true` state** just to force FGS promotion. Test `androidStopForegroundOnPause: true` vs `false` empirically in Phase 0.5a.
- **Mitigation:** All playback calls go through `PlaybackPort`, allowing remediation (native Kotlin ExoPlayer volume-ramp helper) or a future pivot to `flutter_soloud` / native `MediaSessionService` without touching UI or queue logic.

### Deferred Decisions
- Adopting **`flutter_soloud`** (`5.6.0`, MIT/Zlib default; **never** enable `enable_vst3` due to Steinberg/GPLv3 license, desktop-only) or native C++ DSP if Phase 0.5a fails on hardware or if post-MVP adds **beat-aligned tempo matching, time-stretching, or advanced real-time EQ**.
- Exact `androidStopForegroundOnPause` setting and `androidApplyAudioAttributes` value (resolved in Phase 0.5a).

---

## ADR-004: Local Music Library Access via Custom Pigeon Bridges

### Context
Android requires `MediaStore` integration (Scoped Storage, `READ_MEDIA_AUDIO`, `content://` URIs, `ContentObserver`), while iOS requires `UIDocumentPickerViewController`, security-scoped URLs/bookmarks, and optional container import.

### Options Considered
1. **`on_audio_query` (original pub.dev package)**
2. **`on_audio_query_pluse` (community fork)**
3. **Custom thin Pigeon bridges (`MediaLibraryApi`) per platform + `file_picker` helper**

### Selected Option
**Custom thin Pigeon bridges per platform + `file_picker` / `audio_metadata_reader`**

### Reasoning
- The original `on_audio_query` repository (`LucJosin/on_audio_query`, last release `2.9.0` in May 2023) was **archived on August 16, 2025** and breaks on modern Android SDKs.
- Even active community forks lag behind Android 14–16 policy shifts and hardcode assumptions that conflict with Skiddo's `file_references` model and iOS Files/container-import strategy.
- A small Kotlin `MediaStore` bridge (~200–300 lines) generated via **Pigeon** (`^30.0.5`, BSD-3-Clause) is strongly typed, trivial to test, has zero unvetted transitive dependencies, and maps cleanly to a future Swift `UIDocumentPicker` / `AVAsset` adapter.
- **Metadata/artwork note:** `audio_metadata_reader` (`^1.8.1`, MIT) requires a `dart:io File` and cannot read Android Scoped Storage `content://` URIs directly without copying files. Android metadata and artwork extraction therefore use `MediaStore` columns + Kotlin `MediaMetadataRetriever` / `ContentResolver.loadThumbnail()` (with `Albums.EXTERNAL_CONTENT_URI` + `ALBUM_ID`, run on `Dispatchers.IO`, with `"Unknown Album"` fallback). `audio_metadata_reader` is reserved for direct filesystem paths (e.g., iOS container-imported files).

### Consequences
- **Positive:** Full control over `IS_MUSIC`, folder exclusions, thumbnail loading, `ContentObserver`, and Android/iOS differences.
- **Negative:** Team owns a small amount of native Kotlin (Phase 1) and Swift (Phase 6) code.

### Deferred Decisions
- Supporting Android SAF extra-folder scanning (`ACTION_OPEN_DOCUMENT_TREE`) beyond `MediaStore` (can be added post-Phase 1 if users keep music in `.nomedia` folders).
- Optional iOS `MPMediaLibrary` read-only browsing for DRM-free synced tracks.

---

## ADR-005: On-Device Audio Decoding — Native OS Decoders over FFmpeg

### Context
Hook detection and BPM/energy analysis require decoding local MP3, M4A/AAC, FLAC, WAV, and OGG/Opus files into streaming mono PCM (`22,050 Hz`, `float32`).

### Options Considered
1. **`ffmpeg_kit_flutter` / `ffmpeg_kit_flutter_new`**
2. **Native OS decoders behind Pigeon `AudioDecoderPort`: Android `MediaExtractor` + `MediaCodec`, future iOS `AVAssetReader` / `AVAudioFile`**
3. **Pure-Dart audio decoders**

### Selected Option
**Native OS decoders behind Pigeon `AudioDecoderPort`**

### Reasoning
- Upstream `arthenica/ffmpeg-kit` is **retired/archived** with pre-built binaries removed. Community forks (`ffmpeg_kit_flutter_new`) add **~15–30 MB** binary size and **LGPL-3.0 / GPL-3.0** compliance obligations depending on codec flags.
- Android `MediaExtractor` + `MediaCodec` and iOS `AVAssetReader` / `AVAudioFile` are OS-maintained, add **zero binary bloat**, reduce bundled codec-patent exposure, and support MP3, M4A/AAC, FLAC, and WAV (plus ALAC on iOS). **Note:** OGG/Opus is **deferred on iOS** because `AVFoundation` lacks native OGG Vorbis and standalone `.ogg`/`.opus` container support.
- **Proposed PCM transport (pending Phase 0.5c measurement):** Write decoded mono `22,050 Hz` `float32` PCM to a bounded temporary cache file (deleted immediately after analysis) and pass path/progress over Pigeon to avoid platform-channel serialization churn — verify against chunk streaming alternatives in Phase 0.5c.
- Pure-Dart decoding lacks reliable fast coverage across AAC/M4A/Opus/FLAC.

### Consequences
- **Positive:** Small app binary, hardware-assisted OS decoding, permissive licensing.
- **Negative:** Platform-specific Kotlin and Swift decoder code required; OEM `MediaCodec` quirks on malformed files (mitigated by per-track timeout, e.g., 20 s, strict `try/finally` codec release, and `decode_unsupported` status). OGG/Opus deferred on iOS.

### Deferred Decisions
- Re-evaluating a minimal permissively licensed C decoder (e.g., `miniaudio` / `dr_libs`) via `dart:ffi` if OEM `MediaCodec` bugs affect common user formats (e.g., specific FLAC/OGG encodings).

---

## ADR-006: Hook Detection — Deterministic DSP First, ML-Ready Interface

### Context
Skiddo must identify the most engaging highlight segment ("hook"/chorus) of each local track **on-device**, offline, without access to copyrighted training datasets.

### Options Considered
1. **End-to-end deep learning audio-thumbnailing model in MVP**
2. **Deterministic signal processing pipeline (`fftea` + RMS + spectral flux + BPM tempogram + SSM novelty/repetition) behind an extensible `HookDetector` interface**

### Selected Option
**Deterministic DSP first, ML-ready interface**

### Reasoning
- Training or licensing a high-accuracy neural chorus detector requires curated, legally cleared datasets and adds multi-MB model weights and GPU/NPU runtime variance across Android OEMs.
- Deterministic DSP (`fftea` `^1.5.0+1`, Apache-2.0) is **explainable, fast, reproducible, unit-testable with synthetic signals, and free of dataset/licensing risk**.
- Preserves both **visual hook markers** and **jump-to-hook** controls while keeping full-song playback as the primary experience.
- Chroma extraction requires sufficient low-frequency resolution (`4,096–8,192` sample window or log-frequency/CQT band mapping rather than 2,048-sample linear bins at 22,050 Hz, which yield ~10.77 Hz spacing and cannot separate bass semitones).
- Keying stored outputs by version (proposed split into `feature_version` + `scorer_version` — see ADR-012) lets future DSP upgrades or optional TFLite/CoreML models iterate cleanly without losing library or playlist data.

### Consequences
- **Positive:** Credible, shippable MVP hook detection with calibrated `confidence_score`, jump-to-hook UX, and transparent failure modes.
- **Negative:** Lower chorus recall on flat-dynamic/non-repetitive genres (ambient, classical, minimal electronic) compared to large-scale supervised models. All initial accuracy targets are **provisional** until Phase 0.5c local multi-genre benchmarking completes.

### Deferred Decisions
- Optional on-device ML refinement model (e.g., vocal-presence or chorus-probability classifier) once a lawful evaluation/training path exists.
- Harmonic key detection (chroma-based Camelot wheel) deferred to Phase 5+.

---

## ADR-007: Vibe Playlist Engine — Local Rule-Based Scoring (5 Distinct Vibes)

### Context
Skiddo should automatically generate vibe playlists offline without external streaming APIs or paid mood-classification services. The initial draft's 7 vibes had substantial feature overlap (Chill / Relaxed / Late Night and Workout / Party / High Energy), risking nearly identical playlists on 100–500 track libraries.

### Options Considered
1. **External API / cloud LLM classification**
2. **7 overlapping hand-tuned vibes**
3. **5 sharply distinct initial vibes + rule-based feature scoring + library-relative normalization + DJ-friendly sequencing + local user-feedback overrides**

### Selected Option
**5 distinct initial vibes: Chill / Unwind, Late Night, Driving / Groove, Party / Upbeat, Workout / High Energy**

### Reasoning
- Matches the offline-first, no-backend MVP requirement and zero recurring API cost.
- Consolidating overlapping vibes produces noticeably distinct playlists on small-to-medium libraries while incorporating additional discriminating features (crest factor / dynamic range, spectral flatness, bass dominance, brightness) and per-library percentile/z-score normalization.
- Album spacing, recent-play / cross-vibe freshness penalties, and controlled variety on Regenerate reduce repetition.
- Canonical `vibe_feedback` overrides let users mark tracks "Fits / Doesn't fit" independently of early-skip heuristics.

### Consequences
- **Positive:** Predictable, fast (*provisional target: < 100 ms for 500 tracks*), privacy-preserving, testable via unit tests, clearer differentiation between vibes.
- **Negative:** Hand-tuned weights will still benefit from real-world listening feedback before optionally splitting out additional vibes post-MVP.

### Deferred Decisions
- Additional vibe splits (e.g., Acoustic / Relaxed) and lightweight on-device centroid adaptation after real-device feedback.
- Natural-language/custom vibe builder UI.

---

## ADR-008: Local Database — Drift with `sqlite3` 3.x Native Assets

### Context
Skiddo needs reliable relational storage for tracks, artists, albums, platform file references, playlists, versioned analysis, hook segments, playback history, user preferences, and indexing state, with safe migrations and reactive UI streams.

### Options Considered
1. **Drift (`^2.35.x`) + `drift_flutter` + `sqlite3` (`^3.9.x` Native Assets)**
2. **Drift + legacy `sqlite3_flutter_libs`**
3. **`sqflite` (raw SQL wrapper)**
4. **NoSQL embedded DB (Isar / ObjectBox / Hive)**

### Selected Option
**Drift + `drift_flutter` + `sqlite3` 3.x Native Assets** *(Status: Accepted — 16 KB Alignment & Windows Build Pending Phase 0.5b)*

### Reasoning
- Relational constraints, joins, foreign keys, and schema migrations are critical for tracks ↔ file_references ↔ versioned analysis ↔ playlists ↔ queue ↔ history.
- `drift` (`^2.35.4`, MIT) provides compile-time verified SQL, reactive Dart streams, migration test tooling, **`BEGIN IMMEDIATE` transactions by default (`2.34.0+`)**, and native Dart FTS5 APIs (`2.35.0+`). **Note:** `drift` `2.33.0+` requires **Dart SDK `>=3.10.0`**.
- **`sqlite3_flutter_libs` is officially EOL (`0.6.0+eol`)**; `sqlite3` 3.x bundles SQLite automatically via Dart Native Assets hooks (`drift` `2.32.0+`).
- Isar/Hive lack the mature relational query and migration guarantees needed for long-lived library data.

### Consequences
- **Positive:** Strong data integrity, WAL mode reliability, single-writer safety via dedicated Drift background isolate, easy in-memory unit tests.
- **Negative:** Adds `build_runner` codegen step; must verify Dart/Flutter Native Assets packaging and **16 KB ELF alignment of `libsqlite3.so`** (Google Play requirement for API 35+ updates by **Feb 1, 2027**) in **Phase 0.5b** *(not Phase 0.5a)*.
- **Schema status:** Structural fixes (`playback_queue`, `playback_state`, `vibe_feedback`, `track_artists`, `playlist_tracks` surrogate PK, `file_references` unique constraint) are planned for Phase 1; unmeasured additions (`track_features.frames_blob` vs cache file, persistent `analysis_jobs` table) remain **proposals pending Phase 0.5b/0.5c measurement**.

### Deferred Decisions
- Full-text search (`FTS5`) index activation if libraries exceed several thousand tracks and simple `LIKE` search slows down.

---

## ADR-009: Stable Track Identity & Duplicate Detection Strategy

### Context
Android `MediaStore._ID` values can change across factory restores, SD card swaps, or file moves. iOS imports generate new sandbox URLs. Playlists, hook analysis, and play history must survive these changes. Additionally, the earlier partial SHA-256 proposal (`head 64 KB + middle 64 KB + tail 64 KB + file size`) is **unreliable for audio files** because embedded album art and ID3 headers commonly occupy the first 64 KB–2 MB, causing retagged identical songs to produce different hashes and file sizes.

### Options Considered
1. **Use platform URI / `MediaStore._ID` as primary key**
2. **Immutable UUID v4 `track_id` + `file_references` + partial SHA-256** *(rejected — brittle with embedded art/tags)*
3. **Immutable UUID v4 `track_id` + `file_references` + measured hashing strategy (full-file SHA-256 or audio-payload hash) + heuristic relink candidates**

### Selected Option
**Immutable UUID v4 `track_id` + `file_references` + hashing strategy pending Phase 0.5b measurement**

### Reasoning
- Decouples logical songs from volatile OS locations.
- **Critical identity rule:** Normalized metadata (`title + artist + duration`) must **never** be treated as proof that two audio files are identical (remasters, radio edits, live versions, and covers can share title, artist, and duration). Normalized metadata is strictly a **weak heuristic candidate** for flagging possible matches or user-confirmed relinking.
- Only verified byte/audio identity (e.g., full-file SHA-256 for identical copies, or future audio-payload-only hashing stripping tag/art blocks) establishes sameness.

### Consequences
- **Positive:** Playlists, history, and analysis survive file moves without false-positive merges; clean data model for future iOS.
- **Negative:** Full-file SHA-256 wall-clock cost on large FLAC libraries must be measured in **Phase 0.5b** before locking synchronous vs background hashing (do not lock the final hashing strategy prematurely).

### Deferred Decisions
- Final choice between synchronous full-file SHA-256, background full-file SHA-256, or audio-payload-only hashing (resolved after Phase 0.5b benchmark on 300–500 real local tracks).
- Cross-device library/playlist export & import matching tracks by verified hash + metadata hints.

---

## ADR-010: State Management, DI, and Routing — Riverpod + GoRouter

### Context
Skiddo has asynchronous streams from Drift, playback state streams, analysis progress streams, and deep-linked player/library routes.

### Options Considered
1. **`flutter_riverpod` (`^3.5.0`, MIT) + `go_router` (`^18.2.1`, BSD-3-Clause)**
2. **`flutter_bloc` + `auto_route`**
3. **`provider` + Navigator 2.0**

### Selected Option
**`flutter_riverpod` + `go_router`**

### Reasoning
- Riverpod offers compile-safe dependency injection (crucial for swapping platform ports and injecting mocks in tests) and ergonomic stream composition across DB/player/analysis states with minimal boilerplate.
- `go_router` is maintained by `flutter.dev` under BSD-3-Clause and handles bottom-tab shells + mini-player overlays cleanly.

### Consequences
- **Positive:** Fast unit/widget testing via `ProviderContainer` overrides; zero global singletons.
- **Negative:** Team must align on Riverpod 3.x conventions from the start.

### Deferred Decisions
- None for MVP.

---

## ADR-011: Background Analysis Scheduling & Android 14–16 Compliance

### Context
Analyzing 100–500 tracks takes minutes on mid-range hardware (*provisional estimate: ~3–35 minutes total; measure in Phase 0.5c*). Modern Android (14/15/16) heavily restricts background execution and foreground service types.

### Options Considered
1. **Run analysis in foreground-service type `mediaPlayback`** (policy violation risk)
2. **Resumable in-app Dart isolate queue (default); defer `workmanager` and Android 15 `mediaProcessing` FGS until demonstrated need**

### Selected Option
**Resumable in-app Dart isolate queue (no `workmanager` in MVP)**

### Reasoning
- Android 15+ strictly separates `mediaPlayback` (continuous audio playback) from `mediaProcessing` (heavy offline conversion/analysis, capped at **6 hours per 24 hours** cumulatively in background). Misusing `mediaPlayback` risks Play Store rejection or crashes.
- OEM battery managers frequently throttle `workmanager` tasks, adding complexity for minimal guaranteed benefit in MVP.
- Keeping job status resumable across sessions lets analysis run whenever the app is open (yielding CPU during active crossfades) and pause cleanly when battery < 15% unplugged. Whether jobs live in a dedicated `analysis_jobs` table or status columns on `audio_analysis` remains a **proposal pending Phase 0.5c/Phase 3 measurement**.

### Consequences
- **Positive:** Fully compliant with Android 14–16 and Play Store rules; simple, predictable battery behavior; less MVP plugin surface.
- **Negative:** Very large initial imports finish fastest when the user keeps the app open or charging.

### Deferred Decisions
- `workmanager` scheduling and opt-in Android 15+ `mediaProcessing` foreground service if user feedback shows strong demand for screen-off initial batching.

---

## ADR-012: Loudness Leveling & Proposed Feature/Scorer Version Split

### Status
**Proposed** *(Loudness leveling direction approved; storage/versioning implementation pending Phase 0.5c measurement)*

### Context
Equal-power crossfading (`cos`/`sin`) preserves relative energy only when outgoing and incoming tracks share similar loudness. Fading a loud mastered pop track into a quiet dynamic acoustic track produces jarring volume jumps. Meanwhile, using a single `analysis_version` string forces full audio re-decoding whenever hook-scoring weights change.

### Proposed Approach
- Compute simplified **ITU-R BS.1770 integrated loudness (`loudness_lufs`)** and **`sample_peak_db`** during Phase 3 analysis to apply a peak-safe gain offset during playback and crossfades (keeping beat matching and advanced multi-band EQ deferred).
- Evaluate splitting analysis versioning into **`feature_version`** (expensive decode + DSP frames) and **`scorer_version`** (cheap hook/BPM/vibe scoring from intermediate features), comparing compact SQLite `BLOB` (`track_features.frames_blob`) vs flat cache files in **Phase 0.5c** before locking the final storage format.

### Consequences
- **Positive:** Significantly smoother real-world DJ transitions; potential order-of-magnitude faster algorithm iteration without re-decoding audio.
- **Negative:** Adds modest per-track storage (*provisional estimate: ~10–50 KB/track compressed; verify in Phase 0.5c*).

---

## ADR-013: Commercial Readiness, Licensing, Privacy & Store Compliance

### Status
**Accepted** *(Payments / billing explicitly out of MVP scope)*

### Context
Skiddo may pursue commercial release after MVP validation. Framework permissiveness alone does not cover transitive Dart/native licenses, store policies, native binary alignment, or privacy disclosures.

### Decision
- **OSS Attribution & SBOM:** Maintain an accessible Open Source Licenses screen covering Dart packages **plus native dependencies** (e.g., AndroidX Media3 Apache-2.0, `fftea` `NOTICE`, SQLite) and run an automated license-inventory check in CI before beta. Block GPL/AGPL/LGPL copyleft and commercial-restricted packages (`@rntp/player` v5, `enable_vst3: true`, FFmpegKit forks).
- **Google Play Requirements:** Target **API 36 (Android 16)** (mandatory for new phone/tablet apps since Aug 31, 2026); prepare `FOREGROUND_SERVICE_MEDIA_PLAYBACK` justification and Data Safety form before beta.
- **16 KB Memory Page Size:** Prefer **NDK `r28+`** (default 16 KB ELF alignment; `PAGE_SIZE` undefined by default on 64-bit ABIs). If ever forced onto NDK `r27`, apply `-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384` plus flexible-page-size flags. Mandatory verification for API 35+ updates by **February 1, 2027** (executed for `libsqlite3.so` in **Phase 0.5b**).
- **Privacy & Diagnostics:** Local-first with zero cloud audio/metadata upload. Rolling diagnostic logs must exclude PII/filenames/paths/URIs if exported. Opt-in crash reporting stance remains a pre-beta product decision.
- **Apple Privacy Manifest (Phase 6):** Include `PrivacyInfo.xcprivacy` declaring required-reason APIs and third-party SDK manifests.
- **Copyright & Patent Hygiene:** On-device analysis of user-owned DRM-free files only; never commit copyrighted audio to Git; never upload/export raw audio excerpts or fingerprints; prefer OS-provided decoders over bundled software codecs.
- **Monetization:** Payments, Google Play Billing, StoreKit, and RevenueCat are **explicitly excluded from MVP**. Leave clean module boundaries for an optional post-MVP `EntitlementPort`.

---

## Summary of Deferred Decisions & Open Questions

1. **Final toolchain pin:** Provisional Flutter `3.47.x` / Dart `3.13.x`, AGP `8.13.2`, Gradle `8.13`, Kotlin `2.3.10`, JDK `17`, NDK `r28+` — lock only after Phase 0.5a/0.5b compatibility builds succeed.
2. **Android 15+ background-resume focus/FGS behavior:** Unresolved Phase 0.5a risk (`androidStopForegroundOnPause: true` vs `false` without publishing a fake `playing: true` state).
3. **Database & DSP storage proposals:** `track_features.frames_blob` vs cache files, full-file SHA-256 vs audio-payload hashing, and `analysis_jobs` table — resolve after Phase 0.5b/0.5c measurements.
4. **Android default discovery scope:** Scan all `MediaStore` music (`duration >= 15 s`) vs. onboarding folder picker to exclude voice notes/podcasts.
5. **Opt-in crash reporting for beta:** Decide whether commercial beta allows privacy-minimal crash-only reporting (zero song names/paths) or requires zero network permissions.
6. **Real-time DJ DSP backend (post-MVP):** Evaluate `flutter_soloud` (MIT/Zlib default, VST3 disabled) vs. custom native C++ only if Phase 0.5a fails or beat-matching/advanced EQ enter scope.
7. **On-device ML hook refinement:** Contingent on lawful, non-copyrighted training/evaluation datasets.
8. **iOS `MPMediaLibrary` & OGG/Opus reassessment:** Deferred to Phase 6.
