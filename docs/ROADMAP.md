# Skiddo — MVP & Platform Development Roadmap

> **Status:** Revised Roadmap (Issue #3 — Post-Audit Revision)  
> **Scope:** Documentation and planning only. Phase 0.5a spike begins only after documentation review and explicit approval.  
> **Verification Date:** `2026-12-19` (all unverified performance/accuracy targets labeled `PROVISIONAL`)  
> **Companion Documents:** [ARCHITECTURE.md](./ARCHITECTURE.md) · [DECISIONS.md](./DECISIONS.md)

---

## Roadmap Overview

Skiddo follows an **Android-first, iOS-ready** phased delivery plan, with **Phase 0.5 risk-retirement spikes** gating full application implementation.

```mermaid
flowchart LR
    P0["Phase 0\nTechnical Foundation"] --> P05A["Phase 0.5a\nPlayback & Crossfade PoC\n(Standalone Android)"]
    P05A --> P05B["Phase 0.5b\nSQLite 16KB, MediaStore\n& Hash Spike"]
    P05B --> P1["Phase 1\nAndroid App & Library"]
    P1 --> P2["Phase 2\nPlayback & Dual-Deck"]
    P1 --> P05C["Phase 0.5c\nMediaCodec & DSP/LUFS\nBenchmark Spike"]
    P05C --> P3["Phase 3\nAudio Intelligence\n& Hook Markers"]
    P2 --> P4["Phase 4\n5 Vibe Playlists"]
    P3 --> P4
    P2 --> P5["Phase 5\nDJ Polish &\nBeta Readiness"]
    P4 --> P5
    P5 --> P6["Phase 6\niOS Parity\n(Requires macOS/Xcode)"]
```

*Note: Phase 0.5c (pure-Dart DSP/LUFS CLI + decode benchmark) can run in parallel with Phase 2 once Phase 0.5b validates local file access.*

### Key MVP Targets (Phases 0–5)
- **Target devices:** Android `minSdk 26`, **`compileSdk` / `targetSdk 36` (Android 16)** — physical devices and emulators (developed on Windows 11).
- **Target library size:** 100–500 local DRM-free audio files.
- **Core promise:** Local offline discovery → reliable full-song background playback → on-device hook markers & jump-to-hook + BPM/energy/LUFS analysis → **5 distinct vibe playlists** → equal-power crossfades, loudness leveling & intelligent track ordering.
- **Out of MVP scope:** Payments/billing, beat matching, advanced EQ, ML hook detection, `workmanager` scheduling, and iOS OGG/Opus support.

---

## Phase 0 — Technical Foundation

**Status:** Complete upon approval of revised Issue #3 documentation (toolchain versions remain **provisional** until Phase 0.5a/0.5b compatibility builds succeed).

### Deliverables
- Approved revised [ARCHITECTURE.md](./ARCHITECTURE.md), [DECISIONS.md](./DECISIONS.md), and [ROADMAP.md](./ROADMAP.md).
- Provisional toolchain target baseline (lock only after real build succeeds):
  - Flutter `3.47.x` / Dart `3.13.x` (`drift 2.33+` requires Dart `>=3.10.0`; `just_audio 0.10.x` requires Flutter `>=3.27.0`).
  - `compileSdk` / `targetSdk` **36** (Android 16), `minSdk` **26**.
  - **AGP `8.13.2`** + **Gradle `8.13`** (min & default; Gradle `8.7` is insufficient) + **JDK `17`** + **Build Tools `35.0.0`** + **Kotlin `2.3.10`** *(note: Kotlin `2.3.0` caps at AGP `8.13.0`; `2.3.10` supports AGP `8.2.2–9.0.0`)* + **NDK `r28+`** (default 16 KB ELF alignment).
- Coding standards (`analysis_options.yaml`), import-boundary enforcement plan (`lib/domain/` free of Flutter/OS imports), and CI checks (`dart format`, `dart analyze`, `flutter test`, future license/SBOM check).

### Dependencies
- Approval of this revised architecture documentation.
- Windows 11 workstation with Android Studio / SDK / ADB and at least one physical Android device (ideally Android 15/16 for Phase 0.5a focus/FGS testing).

### Acceptance Criteria
- Architecture, ADRs, and roadmap are internally consistent and approved.
- Initial dependency licenses verified (`2026-12-19`); zero deprecated/EOL/GPL/commercial-restricted packages in core stack.
- `domain/` ↔ `platform/` boundary rules documented and agreed.

### Technical Risks
- AGP `8.13.2` / Kotlin `2.3.10` / Flutter `3.47.x` plugin interaction (e.g., `audio_service 0.18.19` which added AGP 9 `.kts` support) → mitigate by testing actual build immediately in Phase 0.5a.

### Test Requirements
- Documentation consistency review and clean `flutter doctor` check on Windows 11.

### Definition of Done
- Revised docs approved; explicit go-ahead granted to begin Phase 0.5a.

---

## Phase 0.5 — Risk-Retirement Spikes (Gate Before Phase 1)

**Goal:** Prove or falsify the highest-risk technical unknowns on physical Android hardware *before* building full app UI, library, or playlist features.

### Phase 0.5a — Standalone Android Playback & Crossfade PoC *(Starts First)*

**Strict Isolation:** Disposable single-screen Android-only Flutter app. **Zero** SQLite, Drift, `MediaStore` scanner, DSP/LUFS/hooks, Riverpod/GoRouter, or `libsqlite3.so` 16 KB checks (those belong in Phase 0.5b).

#### Deliverables
- Two independent `just_audio` (`^0.10.6`) decks with:
  - `handleInterruptions: false`, `handleAudioSessionActivation: false` (centralized `audio_session ^0.2.4` coordinator).
  - Verify `androidApplyAudioAttributes` (`false` vs `true`).
  - Explicit `AndroidAudioOffloadPreferences(audioOffloadMode: AndroidAudioOffloadMode.disabled, isGaplessSupportRequired: false, isSpeedChangeSupportRequired: false)` *(controlled config choice, NOT proof of smooth crossfading)*.
- Background playback via `audio_service` (`^0.18.19`, `mediaPlayback` FGS; omit `POST_NOTIFICATIONS` to test Android 13+ exemption). **Do NOT publish a fake `playing: true` state** to force FGS promotion.
- Equal-power crossfade (`0 s` gapless via `setAudioSources(...)`, `4 s`, `8 s`; test `30 ms` vs `50 ms` ticks; test `stop()` vs `pause()+seek(0)` on retired deck).
- Command-generation guard preventing overlapping fades on rapid Next spam or mid-fade seek.
- Structured CSV/JSONL diagnostic logger (monotonic µs + UTC ms) covering lifecycle state, `user_command`, `audio_session_activate`, `audio_service_state`, native FGS status/`dumpsys activity services`, `deck_state`, `cue_event`, `fade_event` (incl. `tick_delta_ms` & jitter), `volume_apply_check`, `media_item_swap`, `interruption`, `becoming_noisy`, and `memory_sample`.
- Local non-copyrighted fixture set: MP3 (CBR/VBR 44.1 kHz), M4A/AAC (48 kHz), FLAC (16-bit 44.1 kHz & 24-bit 96 kHz), WAV (44.1 kHz), short 10 s MP3, corrupt MP3, and one 4–5 min track.

#### Test Matrix & Acceptance Criteria (Physical Hardware, R8 `--release` Build)
- **Primary GO / NO-GO Gates:**
  - **Audible quality:** ≥ 20 consecutive mixed-format transitions (4 s & 8 s, Screen ON & Screen OFF) with zero clicks, pops, abrupt jumps, or mid-fade dropouts; volume ramps visibly and audibly smoothly.
  - **Deck integrity:** Zero overlapping/double-playing decks after transitions, mid-fade seek (`t < 0.5` & `t >= 0.5`), or rapid Next spam (10× in 2 s); short/corrupt fixtures never freeze players.
  - **Screen-off reliability:** ≥ 30 min unplugged screen-off playback + transitions survive without OS termination or ANRs.
  - **Interruptions & BT:** Incoming calls (mid-track & mid-fade) pause both decks cleanly and recover predictably; ducking scales both active gains relatively; BT disconnect pauses both decks promptly (*provisional `< 500 ms`*); reconnect never restarts retired deck.
  - **Lock-screen & Android 15+ FGS/focus:** Controls stay synced (`MediaItem` swaps once at `t >= 0.5`) without `POST_NOTIFICATIONS`; test both foreground cold start AND background/lock-screen resume with `androidStopForegroundOnPause: true` vs `false` (no fake `playing: true`).
  - **Release & memory:** R8 release APK runs without shrinking/reflection crashes; `dumpsys meminfo` PSS stabilizes across 20 transitions (*provisional growth `< 20 MB` between transitions #5 and #20*).
- **Diagnostic Telemetry Only (NOT standalone GO/NO-GO):**
  - Fade timer jitter (`tick_delta_ms`, p50/p95/max) recorded Screen ON & Screen OFF to explain any audible defects and guide remediation (e.g., native Kotlin volume-ramp helper).
- **Decision Gate:** **GO** → proceed to Phase 0.5b · **REMEDIATE** → add native Kotlin ExoPlayer volume-ramp helper & re-test · **PIVOT** → run `flutter_soloud` + `audio_service` comparison spike before Phase 1.

---

### Phase 0.5b — SQLite 16 KB Alignment, `MediaStore` & Hashing Spike

#### Deliverables & Checks
- Build minimal API 36 app with `drift` (`^2.35.4`) + `sqlite3` (`3.x` Native Assets) on Windows 11 using **NDK `r28+`**.
- Inspect APK/AAB with Android Studio **APK Analyzer** confirming **all** native `.so` files (including `libsqlite3.so`) are **16 KB-aligned**; boot & run DB read/write smoke test on an **Android 15/16 16 KB emulator image**.
- Benchmark `MediaStore` query + `MediaMetadataRetriever` / `loadThumbnail()` (`ALBUM_ID`, `Dispatchers.IO`, `"Unknown Album"` edge case) on 300–500 real local tracks.
- Benchmark **full-file SHA-256** wall-clock time on real local tracks (including large FLACs) to inform final ADR-009 hashing choice (synchronous vs background vs audio-payload-only).
- Confirm whether `drift`/`sqlite3` + target plugins build cleanly together under pinned AGP `8.13.2` / Kotlin `2.3.10` / Flutter `3.47.x`.

#### Acceptance Criteria
- Clean Windows 11 build; `libsqlite3.so` passes 16 KB alignment & emulator test.
- Scan/thumbnail/hash timing data recorded to finalize Phase 1 schema & hashing strategy.

---

### Phase 0.5c — Native `MediaCodec` Decode & Pure-Dart DSP/LUFS Spike *(Before Phase 3)*

#### Deliverables & Checks
- Benchmark Kotlin `MediaExtractor`/`MediaCodec` decoding mixed MP3/M4A/FLAC/WAV/OGG + corrupt file to mono `22,050 Hz` `float32` PCM via **temp cache file** vs chunk streaming.
- Prototype pure-Dart (`fftea`) RMS, **LUFS + `sample_peak_db`**, onset/BPM, log-freq/long-window chroma, SSM novelty, and hook scoring on a **local, non-committed** 30–50 track multi-genre labeled set.
- Measure compressed per-track intermediate feature size (`frames_blob`) to decide SQLite `BLOB` vs cache file storage before locking Phase 3 schema.

#### Acceptance Criteria
- Empirical decode time, RAM, blob size, and honest baseline BPM/hook metrics documented to replace `PROVISIONAL` targets in Phase 3.

---

## Phase 1 — Android Application Foundation

**Goal:** Establish the Flutter app skeleton, navigation, Drift database v1 (incorporating Phase 0.5b findings), Android `MediaStore` discovery via Pigeon, and a fast local music library UI.

### Deliverables
- Flutter project scaffold matching folder structure in [ARCHITECTURE.md §4](./ARCHITECTURE.md#4-application--modular-architecture).
- `AppFailure` sealed hierarchy, `Result<T, AppFailure>`, and zero-PII `AppLogger` wrapper.
- GoRouter navigation shell (Library, Vibes, Player mini-bar placeholder, Settings) + Riverpod `ProviderScope`.
- Drift database v1 schema with structural fixes (`artists`, `track_artists`, `albums`, `tracks`, `file_references` w/ unique URI constraint, `playlists`, `playlist_tracks` w/ surrogate PK, `playback_queue`, `playback_state`, `vibe_feedback`, `audio_analysis`, `hook_segments`, `playback_history`, `user_preferences`, `library_index_state`, plus Phase 0.5b/0.5c-informed proposal tables) with WAL mode, foreign keys, dedicated background Drift isolate, and atomic pre-migration backup.
- Pigeon `MediaLibraryApi` + Kotlin `MediaStore` / `MediaMetadataRetriever` / `loadThumbnail()` implementation (`IS_MUSIC != 0`, duration filter, folder include/exclude, `content://` URIs, `DATE_MODIFIED` in seconds + app-resume delta sync, `ContentObserver`).
- Permission flow via `permission_handler` (`READ_MEDIA_AUDIO` on API 33+, `READ_EXTERNAL_STORAGE` on API 26–32, revocation banner & App Settings redirect). *(No upfront `POST_NOTIFICATIONS` request solely for playback.)*
- Library sync & reconciliation service using the hashing strategy finalized from Phase 0.5b (never treating normalized metadata alone as proof of identical audio).
- Library UI: Tracks / Albums / Artists tabs, search/filter, cached album-deduplicated thumbnails, manual rescan button, missing-file/duplicate indicators, relink confirmation UX.

### Dependencies
- Phase 0.5a and Phase 0.5b passed.

### Acceptance Criteria
- App builds and runs cleanly on Android emulator (API 34–36) and at least one physical Android device.
- Scans a 100–500 track local library in **`PROVISIONAL`: < 10 seconds** (initial metadata scan) and **`PROVISIONAL`: < 2 seconds** (incremental unchanged rescan).
- Revoking `READ_MEDIA_AUDIO` preserves all SQLite records and prompts gracefully to re-grant.
- Identical relocated files relink cleanly via verified content hash; metadata-only matches surface as heuristic suggestions rather than auto-merges.
- Corrupt/unreadable file during scan is logged and skipped without crashing or aborting the scan.
- Zero Android-only imports exist in `lib/domain/` (verified by CI check).

### Technical Risks
- OEM `MediaStore` missing genre/year, indexing voice notes, or colliding `"Unknown Album"` thumbnails → folder filters + track-level fallback.
- Large embedded album art OOMs → downscale thumbnails to max 512×512 on `Dispatchers.IO`.

### Test Requirements
- **Unit:** Library diffing, hash dedupe/relocation logic, heuristic-vs-verified matching rules, permission state machine.
- **Database:** Drift in-memory CRUD, foreign keys, unique constraints, surrogate PK duplicate playlist entry test, v1 schema sanity test.
- **Integration (Android):** Scan real fixture set (MP3/M4A/FLAC/WAV + duplicate + retagged-same-metadata + corrupt file), verify DB rows & artwork cache, test permission revoke/re-grant.
- **Static checks:** `dart analyze` clean, `flutter test` green, domain import-boundary check green.

### Definition of Done
- User can grant permission, scan local music, browse/search Tracks/Albums/Artists, see duplicates/missing badges, and rescan reliably with all Phase 1 tests passing.

---

## Phase 2 — Music Playback

**Goal:** Deliver reliable full-song playback, persistent queue management, background playback, lock-screen/Bluetooth controls, interruption handling, and the validated dual-deck playback core behind `PlaybackPort`.

### Deliverables
- `PlaybackPort` domain interface and `SkiddoAudioHandler` (`just_audio` + `audio_service` + `audio_session`, using exact flags & startup rules validated in Phase 0.5a).
- Full-song playback, play/pause/resume, seek, position/duration streams.
- Persistent queue (`playback_queue` + `playback_state`): play next, add to queue, reorder, remove, jump-to-index, clear.
- Shuffle (Fisher-Yates keeping current track anchored) and Repeat (Off / All / One).
- Gapless playback (`0 s` crossfade) via `AudioPlayer.setAudioSources(...)` (**not** deprecated `ConcatenatingAudioSource`), plus validated dual-deck crossfade core behind feature flag (`4 s` default once Phase 5 polish lands).
- Android 14–16 foreground service manifest (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `foregroundServiceType="mediaPlayback"`), R8/ProGuard keep rules for Media3, `MediaBrowserServiceCompat` lazy player init, and verified Android 15+ focus/FGS behavior (no fake `playing: true`).
- Audio focus interruption handling (pause both decks, relative ducking, resume) and `becomingNoisy` auto-pause on headphone unplug / BT disconnect.
- Playback state restoration on cold app launch and playback history logging (`started_at`, `played_ms`, `completed`, `skipped_early`).
- Mini-player bar and full Now Playing screen UI (controls, scrub bar, queue sheet).

### Dependencies
- Phase 0.5a (`GO` or remediated) and Phase 1.

### Acceptance Criteria
- Continuous background playback for **≥ 30 minutes** unplugged with screen off on physical Android device without drops or ANRs.
- Lock-screen, notification shade (without `POST_NOTIFICATIONS`), and Bluetooth headset play/pause/next/previous/seek controls work reliably.
- Headphone unplug / BT disconnect pauses immediately (**`PROVISIONAL`: < 500 ms**).
- Incoming phone call pauses both decks; notification sound ducks active gains relatively without jumps.
- Killing and reopening the app restores queue, current track, and position (within ±2 s).
- Release APK built with R8/ProGuard plays audio without reflection/shrinking crashes.
- Missing/deleted track in queue skips gracefully with user notice instead of freezing playback.

### Technical Risks
- Android 15+ background-resume `requestAudioFocus()` / `ForegroundServiceStartNotAllowedException` → apply exact verified Phase 0.5a configuration and keep `PlaybackPort` escape hatch.
- OEM battery savers killing background service → test across available OEM skins.

### Test Requirements
- **Unit:** Queue operations, shuffle/repeat transitions, state serialization, history completion/early-skip classification, command-generation cancellation guard.
- **Integration (Android):** Full playback lifecycle, gapless `setAudioSources` transition across 3 tracks, missing-track auto-skip, app restart state restoration.
- **Manual Device Tests:** Physical Android device(s), screen-off playback, BT disconnect/reconnect, call interruption, release build with R8.

### Definition of Done
- Reliable daily-driver Android music player with background controls, persistent queue, and passing playback tests (including release R8 smoke test).

---

## Phase 3 — Audio Intelligence

**Goal:** Build on-device audio decoding, deterministic DSP feature extraction, LUFS loudness measurement, BPM/energy estimation, and hook detection (with markers & jump-to-hook) running incrementally without disrupting UI or playback.

### Deliverables
- Pigeon `AudioDecoderApi` + Kotlin `MediaExtractor` / `MediaCodec` streaming decoder using the PCM transport validated in Phase 0.5c (proposed: bounded temp cache file deleted post-analysis).
- Pure-Dart DSP pipeline in `lib/domain/audio_analysis/` using `fftea`:
  - RMS / dBFS curve, **simplified ITU-R BS.1770 `loudness_lufs` + `sample_peak_db`**, dynamic range / crest factor, intro/outro silence boundaries, compact waveform peaks.
  - STFT spectral flux, spectral centroid, spectral flatness, bass/mid/high band energy ratios.
  - Onset strength & autocorrelation/comb-filter BPM estimation + `bpm_confidence`.
  - Higher-resolution chroma (`4,096–8,192` window or log-frequency mapping) + SSM novelty/repetition scoring (beat-aligned pooling where BPM confidence supports it).
  - Weighted multi-signal hook candidate scorer returning top 1–3 non-overlapping 15–30 s `HookSegment`s with `confidence_score` and `reason_tags`.
- Resumable background analysis orchestrator in a Dart isolate (cancellation, retry count, low-battery pause < 15% unplugged, per-track fault isolation). *(No `workmanager` in MVP; finalize persistent `analysis_jobs` table vs status columns from Phase 0.5c findings.)*
- Versioned persistence (finalize proposed `feature_version` / `scorer_version` split & `track_features` storage format from Phase 0.5c).
- Analysis Progress UI (queue status, processed/total/failed counts, pause/resume, re-analyze track/all) and **Now Playing waveform + highlighted hook markers + one-tap jump-to-hook** (full song remains primary playback).

### Dependencies
- Phase 1 and Phase 0.5c benchmark spike.

### Acceptance Criteria *(Metrics marked `PROVISIONAL` until calibrated in Phase 0.5c)*
- Decodes and analyzes standard 3.5-minute MP3/M4A/FLAC/WAV files in **`PROVISIONAL`: ≤ 5 seconds/track** median on mid-range Android device.
- Peak Dart isolate RAM overhead stays **`PROVISIONAL`: ≤ 40 MB** on 10-minute tracks.
- Already-analyzed unchanged tracks are **never** re-analyzed on restart or library rescan.
- Corrupt or unsupported audio files are recorded as `failed`/`decode_unsupported` without crashing the batch.
- **Objective benchmarks:**
  - Synthetic click-track BPM error `≤ ±1%`.
  - Synthetic `A-B-A-B-C-B` hook recall `100%`.
  - Local 30–50 track non-committed multi-genre validation manifest meets or exceeds calibrated **Phase 0.5c baseline** (`PROVISIONAL` un-tuned expectation: ~45–55% top-1 IoU ≥ 0.5 across mixed genres, higher on pop/EDM).
- Analysis runs smoothly while playback continues (no audible dropouts during active play).
- Tapping a hook marker seeks directly to hook start without breaking playback or queue state.

### Technical Risks
- OEM `MediaCodec` crashes or hangs on malformed files → per-track timeout (20 s) and strict `try/finally` codec release.
- Flat-dynamic genres produce low-confidence hooks → calibrate honest confidence floor and hide low-confidence markers.

### Test Requirements
- **Unit:** Pure-Dart DSP tests (RMS sine, FFT bin peak, LUFS reference check, click-track BPM, log-freq chroma semitone check, SSM/novelty on synthetic structures, silence/short-track edge cases).
- **Contract / Integration (Android):** Decode MP3, M4A, FLAC, WAV, OGG fixtures + corrupt file; verify cleanup of temp PCM file, timeout handling, DB persistence, incremental skip on rerun.
- **Performance Benchmark:** 100-track batch timing, RAM, battery drain measurement on physical Android device.

### Definition of Done
- Full 100–500 track local library can be analyzed incrementally on-device, persisting LUFS, BPM, energy, waveform peaks, and hook segments with visual markers and jump-to-hook in Now Playing.

---

## Phase 4 — Vibe Playlists (5 Distinct Vibes)

**Goal:** Automatically group local music into **5 sharply distinct, DJ-friendly vibe playlists** completely offline using extracted audio features, library-relative normalization, metadata hints, and canonical user feedback.

### Deliverables
- Deterministic vibe profiles for **Chill / Unwind, Late Night, Driving / Groove, Party / Upbeat, Workout / High Energy** in `lib/domain/playlists/`.
- Scoring engine combining loudness-normalized features (incl. crest factor, spectral flatness, bass dominance, brightness), per-library percentile/z-score normalization, soft metadata hints, canonical `vibe_feedback` overrides, and damped early-skip penalties.
- Graceful cold-start fallback for unanalyzed tracks (labeled "Estimated").
- DJ-friendly sequencing algorithm (smooth BPM/energy transitions; warm-up → peak arc for energetic vibes) + artist spacing, same-album spacing, recent-play/cross-vibe freshness penalty, and controlled variety on Regenerate.
- Playlist persistence (`playlists`, `playlist_tracks` w/ surrogate PK) + manual playlist CRUD (create, edit, pin, save generated vibe as static playlist).
- Vibe UI: 5 vibe cards showing track count, total duration, energy/BPM summary, regenerate button, and per-track "Fits / Doesn't fit" feedback controls.

### Dependencies
- Phase 2 (playback, queue, history logging) and Phase 3 (audio analysis features — cold-start fallback works even while Phase 3 runs).

### Acceptance Criteria
- Generates all 5 vibe playlists in **`PROVISIONAL`: < 100 ms** for a 500-track library.
- Duplicate non-primary tracks never appear twice in the same generated vibe playlist.
- When library has ≥ 5 distinct artists, no two consecutive tracks share the same artist (unless forced by small pool).
- Measurable inter-vibe feature separation (vibes do not collapse into near-identical track lists on multi-genre libraries).
- Mean adjacent BPM/energy jump is measurably lower than random-shuffled baseline of the same track set.
- Clicking "Doesn't fit" persists in `vibe_feedback` and removes/demotes the track for that vibe across regenerations.
- Works offline with zero external API calls.

### Technical Risks
- Small skewed libraries produce sparse vibes → adaptive threshold with clear "Not enough matching tracks yet" state.
- Subjective vibe mismatch → expose `vibe_feedback` controls early and log intra-vibe feature stats.

### Test Requirements
- **Unit:** Score bounds `[0, 1]`, cold-start fallback, dedupe exclusion, artist/album spacing, freshness & Regenerate variety, BPM/energy arc continuity, `vibe_feedback` persistence.
- **Database:** Playlist CRUD, manual duplicate entry allowed via surrogate PK, safe track removal.
- **Manual Evaluation:** Qualitative listening check across all 5 vibes on a real 100+ track library.

### Definition of Done
- Users can browse, play, regenerate, save, and give feedback on 5 distinct offline vibe playlists backed by real audio features and history.

---

## Phase 5 — DJ Experience Polish & Android Beta Readiness

**Goal:** Deliver a polished DJ-style listening experience (equal-power crossfade, LUFS loudness leveling, intelligent track ordering, silence trimming) and complete commercial/store readiness checks (**no payments/billing in MVP**).

### Deliverables
- Dual-deck `just_audio` transition polish behind `PlaybackPort`:
  - Configurable crossfade (`0 s` = gapless via `setAudioSources`, `1–12 s`, default `4 s`).
  - Equal-power gain curve × **LUFS loudness leveling** (with peak-headroom clamping).
  - Pre-loading incoming deck ahead of fade point + degraded-transition fallback state machine.
  - Safe cancellation/cleanup on manual seek, jump-to-hook, pause, stop, or rapid Next spam.
- Manual Skip crossfade (short 1–2 s fade when tapping Next).
- Intro/outro silence-aware transition trim using analyzed `intro_trim_ms` / `outro_trim_ms`.
- Queue-level transition hints & optional **BPM-aware smart ordering** toggle (close BPMs or 2×/0.5× compatible tempos).
- DJ Settings screen (crossfade duration, gapless mode, loudness leveling toggle, silence trim toggle, smart ordering toggle, zero-PII diagnostic log export, local JSON backup/export for playlists/preferences/`vibe_feedback`).
- UI polish: smooth artwork/title crossfade at `t = 0.5`, visual "Mixing..." transition indicator, **Open Source Licenses screen (incl. native Gradle/Media3/SQLite/Apache-2.0 `NOTICE` attributions)**.
- **Commercial / Store Readiness Checklist (no payments):**
  - Automated CI SBOM / license-inventory check (zero GPL/AGPL/LGPL or commercial-restricted packages).
  - Final **16 KB page-size audit** via Android Studio APK Analyzer + 16 KB emulator check.
  - Play Store **`FOREGROUND_SERVICE_MEDIA_PLAYBACK` declaration** & **Data Safety form** preparation.
  - Finalize opt-in crash reporting policy (if enabled for beta, zero song names/paths/PII).

*(Explicitly deferred post-MVP: beat matching / tempo sync, advanced multi-band EQ, ML hook detection, `flutter_soloud` evaluation, payments/billing.)*

### Dependencies
- Phase 2, Phase 3 (LUFS & silence boundaries), Phase 4 (5 vibe queues).

### Acceptance Criteria
- 20 consecutive loudness-leveled crossfades complete cleanly on physical Android hardware (Screen ON & Screen OFF) with **no audible clicks/pops, no abrupt loudness jumps, no overlapping/stuck decks, and stable memory**.
- Manual seek and jump-to-hook during an active crossfade cancel the fade cleanly without leaving two tracks playing.
- Setting crossfade to `0 s` falls back cleanly to gapless single-deck playback via `setAudioSources(...)`.
- JSON backup exports and re-imports user playlists, preferences, and `vibe_feedback` cleanly.
- APK Analyzer confirms 16 KB alignment across all native `.so` files; SBOM shows zero disallowed/unattributed licenses.

### Technical Risks
- Dual-decoder timing jitter under screen-off Doze → guided by Phase 0.5a diagnostic telemetry; keep native Kotlin ramp helper available if needed.
- Notification/lock-screen metadata desync → update `audio_service` `MediaItem` atomically once at `t >= 0.5`.

### Test Requirements
- **Unit:** Equal-power + LUFS clamping math, pre-load/fade triggers, seek/jump-to-hook cancellation, BPM-compatibility ordering.
- **Integration (Android):** 20-track soak test (Screen ON & OFF), seek mid-fade, jump-to-hook mid-fade, rapid Next spam, BT disconnect mid-fade, `0 s` ↔ `8 s` toggle, JSON backup round-trip.
- **Release Readiness:** Full Android MVP regression suite + R8 APK/AAB + 16 KB check + license audit.

### Definition of Done
- Polished, stable Android MVP delivering local library → analysis → hook markers & jump-to-hook → 5 distinct vibes → loudness-leveled DJ crossfades, ready for closed beta.

---

## Phase 6 — iOS Implementation

**Goal:** Deliver iOS parity reusing the shared Dart codebase, Drift schema, DSP engine, 5-vibe generator, and UI — executed when macOS/Xcode access becomes available.

### Deliverables
- Xcode workspace configuration: minimum iOS 15.0+, `Audio, AirPlay, and Picture in Picture` Background Mode, `Info.plist` descriptions, and **`PrivacyInfo.xcprivacy` Apple Privacy Manifest** (required-reason APIs + third-party SDK manifests).
- Swift Pigeon `MediaLibraryApi` implementation:
  - `UIDocumentPickerViewController` multi-file/folder audio import.
  - Default **copy-to-container** (`Documents/Music/`) with duplicate check, storage warning & usage meter.
  - Optional **security-scoped bookmark** persistence (`file_references.platform_bookmark`) with stale-bookmark recovery prompt.
  - **iCloud-evicted (`ubiquitous`) file** detection & clear user feedback.
  - `audio_metadata_reader` / `AVAsset` metadata fallback and artwork extraction.
- Swift Pigeon `AudioDecoderApi` implementation via `AVAssetReader` / `AVAudioFile` for **MP3, M4A/AAC, ALAC, FLAC, and WAV**. *(**OGG/Opus deferred on iOS** — explicitly labeled unsupported unless reassessed.)*
- `audio_service` / `audio_session` / dual-`AVPlayer` configuration on iOS (`AVAudioSessionCategoryPlayback` **without `.mixWithOthers`** to preserve Lock Screen / `MPRemoteCommandCenter` ownership; verify on physical iPhone).
- Adaptive iOS polish (safe areas, swipe-back navigation, Dynamic Type, share-sheet JSON backup).
- Apple Developer signing, TestFlight build, and App Store Connect privacy/review checklist.

### Dependencies
- Phase 5 completed and stable.
- Access to macOS + Xcode + physical iPhone for real-device audio/background testing.

### Acceptance Criteria
- Entire pure-Dart test suite (DSP, hook detection, 5 vibes, DB migrations) passes unchanged on macOS.
- Zero changes required to `lib/domain/` or Drift schema to compile and ship on iOS.
- Users can import 100–500 DRM-free audio files via Files app with clear duplicate, iCloud, and storage feedback (and clear messaging for deferred OGG/Opus & DRM streams).
- `AVAssetReader` + DSP outputs LUFS/BPM/energy/hook results matching Android within small floating-point tolerance on identical supported fixtures.
- Continuous **≥ 30-minute** screen-off background playback and 20 consecutive dual-`AVPlayer` crossfades succeed on physical iPhone.
- Lock screen, Control Center, AirPods disconnect, and phone-call interruption handling all pass.

### Technical Risks
- Dual-`AVPlayer` sharing `.playback` session without `.mixWithOthers` → validate early on physical iPhone in Phase 6.
- iCloud Drive files not downloaded locally → detect before failing copy/playback.
- Large FLAC container duplication → warn before copying; support opt-in bookmark mode.

### Test Requirements
- Shared Dart suite on macOS CI.
- iOS integration tests: import/copy, duplicate skip, iCloud check, stale bookmark handling, `AVAssetReader` codec suite (MP3/M4A/AAC/ALAC/FLAC/WAV), Android-vs-iOS DSP parity.
- Physical iPhone TestFlight tests: background playback, AirPods/BT, call interruptions, 20-track crossfade soak, low-storage warning.

### Definition of Done
- Feature-complete iOS build passes TestFlight validation with shared codebase intact and App Store submission package ready.

---

## Cross-Phase Quality Gates

Before closing any implementation phase (Phases 1–6), verify:
1. `dart format --output=none --set-exit-if-changed .` passes.
2. `dart analyze` reports zero errors/warnings.
3. All unit, DB, and applicable integration tests pass.
4. No Android-specific imports introduced into `lib/domain/` or shared `lib/features/` (automated check).
5. Any new dependency has verified Android + iOS support, active maintenance, and permissive licensing recorded in [ARCHITECTURE.md](./ARCHITECTURE.md) (plus an ADR in [DECISIONS.md](./DECISIONS.md) if architecturally significant, and zero GPL/AGPL/LGPL or commercial-restricted SDKs).
6. Database schema changes include a Drift migration and automated upgrade test.
7. Phase 5+ Android release builds pass APK Analyzer **16 KB page-size alignment** check.
