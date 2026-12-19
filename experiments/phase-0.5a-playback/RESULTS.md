# Skiddo — Phase 0.5a Android Playback PoC Results

> **Status:** Follow-up #1 (`playbackState` throttling) and Follow-up #2 (`androidApplyAudioAttributes: false` vs `true` controlled comparison) completed on **Pixel 6a (Android 17, API 37)**. Manual human-observed checks remain pending (marked `NOT PERFORMED`).  
> **Device:** Google Pixel 6a (`bluejay`, `android-arm64`) · Android **17** (API **37**) · `google/bluejay/bluejay:17/CP4A.261205.008.B2/16937301:user/release-keys`  
> **Build Mode:** R8-minified, resource-shrunk `--release` APK (`26.81 MB`, `isMinifyEnabled = true`, `isShrinkResources = true`)

## Toolchain & Dependency Versions (Verified in Real Release Build)

| Component | Version |
| :--- | :--- |
| Flutter / Dart | `3.50.3` (stable, `2026-12-10`, rev `493b58a7f9`) / `3.14.3` |
| JDK | OpenJDK `21.0.8+9-LTS` |
| Gradle / AGP / Kotlin | `9.5.0` / `9.3.1` / `2.4.20` (built-in Kotlin) |
| `compileSdk` / `targetSdk` | `36` / `36` (`minSdk = 26`) |
| NDK / CMake | `28.2.13676358` / `3.22.1` |
| `just_audio` | `0.10.6` *(transitively pulls `flutter_cache_manager` → `sqflite 2.4.8` / `sqflite_android 2.4.8`)* |
| `audio_service` | `0.18.19` |
| `audio_session` | `0.2.4` |
| `path_provider` | `2.1.7` |

*(No path-space error occurred despite `flutter doctor` warning on `C:\Program Files (x86)\Android\android-sdk`.)*

---

## Follow-Up #1: `audio_service` `playbackState` Publishing Fix

**Change:** Added pure-Dart `PlaybackStatePublishGate` (`lib/playback/playback_state_gate.dart`) in `PocAudioHandler`:
- Local Flutter UI (`snapshotStream`) continues updating smoothly on the same isolate.
- Cross-process `playbackState.add(...)` publishes **only** on meaningful transitions: `initial`, `playing_changed`, `processing_changed`, `queue_index_changed`, `speed_changed`, `position_discontinuity` (`>= 750 ms` drift from interpolated position), `media_item_changed` (atomic swap at `t >= 0.5`), or `explicit_seek`.
- Publishes `speed: 1.0` while playing and `speed: 0.0` while paused so Android interpolates/freezes position accurately without IPC spam.
- Never emits fake `playing: true` to promote FGS.

**Verified Logcat Reduction (`MediaSessionService: onSessionPlaybackStateChanged` for `skiddo_playback_poc`):**

| Build | Window | Activity Covered | Exact Logcat Count | Reduction |
| :--- | :--- | :--- | ---: | :--- |
| **BEFORE (unthrottled)** | `20 s` | Play `01 · MP3 CBR` (paused at `15.1 s`, no fade completed) | **`825`** (~`41.3 / s`) | baseline |
| **AFTER — Build A (`false`)** | `25 s` | Cold launch (`4` init states) → Play → `4 s` fade → `02 · MP3 VBR` (`active item id=1`) | **`10`** (`6` from Play→Track 02) | **>98.8%** |
| **AFTER — Build B (`true`)** | `25 s` | Play → `4 s` fade → `02 · MP3 VBR` (`active item id=1`) | **`6`** (`CONNECTING`, `PAUSED`, `PAUSED`, `PLAYING`, `media_item_swap` `16.068 s` → `1.855 s`) | **>99.2%** |

**Position & Media Control Verification (After Fix):**
- Playing: `state=PLAYING(3), position=1855, speed=1.0, active item id=1`
- Paused (`KEYCODE_MEDIA_PAUSE`): `state=PAUSED(2), position=10173, speed=0.0`
- Resumed (`KEYCODE_MEDIA_PLAY`): `state=PLAYING(3), position=10168, speed=1.0`
- Next (`KEYCODE_MEDIA_NEXT`): `03 · AAC-LC M4A (48 kHz)`
- Prev (`KEYCODE_MEDIA_PREVIOUS`): `02 · MP3 VBR q2 (44.1 kHz)`

---

## Follow-Up #2: Controlled Comparison — `androidApplyAudioAttributes: false` vs `true`

Both variants were built from identical code with `--release --target-platform android-arm64` (R8 enabled), only toggling `--dart-define=ANDROID_APPLY_AUDIO_ATTRIBUTES`:

| Dimension | `false` (Build A, PID `12250`) | `true` (Build B, PID `12724`) |
| :--- | :--- | :--- |
| **`AudioTrack` `AudioAttributes`** (`dumpsys audio`) | `usage=USAGE_MEDIA` **`content=CONTENT_TYPE_UNKNOWN`** `flags=0xA00(FLAG_DEEP_BUFFER+FLAG_MUTE_HAPTIC)` | `usage=USAGE_MEDIA` **`content=CONTENT_TYPE_MUSIC`** `flags=0xA00(FLAG_DEEP_BUFFER+FLAG_MUTE_HAPTIC)` |
| **`requestAudioFocus()` calls** (`dumpsys audio`) | **1** (`audio_session`, `AA=USAGE_MEDIA/CONTENT_TYPE_MUSIC`) | **1** (`audio_session`, `AA=USAGE_MEDIA/CONTENT_TYPE_MUSIC`) — **zero duplicate focus requests from ExoPlayer** |
| **Dual simultaneous `AudioTrack`s** | YES (`piid:10143` + `piid:10159`) | YES (`piid:10215` + `piid:10223`) |
| **`4 s` crossfade & `MediaItem` swap (`01`→`02`)** | Clean (`16.075 s` → `1.843 s`, `02 · MP3 VBR`) | Clean (`16.068 s` → `1.855 s`, `02 · MP3 VBR`) |
| **Foreground service** | `isForeground=true`, `types=0x00000002` | `isForeground=true`, `types=0x00000002` |
| **Media keys (`PAUSE`/`PLAY`/`NEXT`/`PREV`)** | **PASS** | **PASS** |
| **Short Screen-OFF resume** | Tested in original run (**PASS**) | **PASS** (`PLAYING(3)`, `isForeground=true`, `NO_ERRORS`) |
| **Crashes / FGS / Focus exceptions** | `NO_CRASHES` | `NO_ERRORS` |
| **`dumpsys meminfo`** | `TOTAL PSS: 160.6 MB`, `Native Heap: 29.0 MB` | `TOTAL PSS: 178.5 MB` (after fade) / `145.9 MB` (after screen-off resume), `Native Heap: 34.1–54.7 MB` |
| **Real incoming call / ducking / BT** | **NOT PERFORMED** | **NOT PERFORMED** |

**Selected Configuration:** **`androidApplyAudioAttributes: true`** (now set as the default in `lib/main.dart` and `lib/playback/dual_deck_engine.dart`; `--dart-define=ANDROID_APPLY_AUDIO_ATTRIBUTES=false` remains available for repeatability).
- **Rationale:** Aligns ExoPlayer's `AudioTrack` classification (`CONTENT_TYPE_MUSIC`) with `audio_session`'s focus request (`CONTENT_TYPE_MUSIC`), with **zero** duplicate focus requests, identical crossfade behavior, and clean R8 execution. Note that real phone-call/ducking/Bluetooth tests remain pending manual confirmation.

---

## Static Checks & Unit Tests

- `flutter test`: **PASS** (`13/13` passed — `9` in `crossfade_math_test.dart` + `4` in `playback_state_gate_test.dart`).
- `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings** (`2 info` deprecation hints for `package:flutter/material.dart` → `package:material_ui/material_ui.dart` in Flutter `3.50`).
- R8 release builds (`app-false.apk`, `app-true.apk`, final default-`true` APK): **PASS** (`26.81 MB`).

---

## Consolidated Pixel 6a Test Matrix (Android 17, API 37)

| Test | Status | Evidence / Notes |
| :--- | :--- | :--- |
| R8 release build & cold launch | **PASS** | Both `false` and `true` builds (`26.81 MB`, cold launch `701 ms` original run, zero crashes) |
| Two independent `AudioTrack` players | **PASS** | Verified in `dumpsys audio` on both `false` (`piid:10143/10159`) and `true` (`piid:10215/10223`) |
| `playbackState` IPC throttling | **PASS** | Reduced from **`825` (20 s)** → **`10` (`false`, 25 s)** / **`6` (`true`, 25 s)** |
| `androidApplyAudioAttributes` comparison | **PASS (`AudioTrack`/Focus)** | `true` produces `CONTENT_TYPE_MUSIC` with 1 focus request; real call/ducking/BT still `NOT PERFORMED` |
| Mixed formats (`MP3 CBR/VBR`, `AAC 48k`, `FLAC 16b/44.1k`, `FLAC 24b/96k`, `WAV 44.1k`, `Short 10s`, `Long 4m`) | **PASS (Original Run)** | 7 consecutive `4 s` transitions (`0` errors) verified in original `false` run; `01`→`02` verified on both new builds |
| Equal-power curve & atomic `MediaItem` swap | **PASS (Telemetry)** | `t=0.503` → `gain_out=0.704`, `gain_in=0.710`, single swap; *human audible check pending* |
| `0 s` gapless mode (`setAudioSources`) | **PASS (Original Run)** | Loaded 8 sources cleanly (`gapless_sources_loaded`); not re-tapped on Build B |
| `4 s` fade transitions | **PASS (Telemetry)** | 7 consecutive (original run) + `01`→`02` on both Build A (`false`) and Build B (`true`) |
| `8 s` fade transitions | **NOT PERFORMED (Full Fade)** | Mode switched cleanly in original run; full `8 s` fade completion not yet run |
| 20+ consecutive transitions | **NOT PERFORMED** | Max 7 consecutive transitions completed in automated session |
| ≥ 30 min unplugged Screen-OFF playback | **NOT PERFORMED** | Phone remained USB-connected |
| Short Screen-OFF pause/resume (`KEYCODE_MEDIA_PLAY`) | **PASS** | Verified on both original `false` and new `true` builds (`isForeground=true`, `types=0x00000002`, zero FGS/focus errors) |
| Screen-ON `KEYCODE_MEDIA_PAUSE`/`PLAY`/`NEXT`/`PREV` | **PASS** | Verified on **both** Build A (`false`) and Build B (`true`) |
| `KEYCODE_MEDIA_NEXT` while screen off | **NOT VERIFIED** | Metadata stayed on `07 · Short MP3` in original single check; re-verify manually |
| Notification without `POST_NOTIFICATIONS` | **PASS** | `NotificationRecord id=1124 category=transport template=MediaStyle` posted with 3 actions |
| `Rapid Next ×10` stress test (~1.6 s) | **PASS (Original Run)** | `both_playing: false`, zero crashes (UI-button tap not re-verified via screenshot on Build B) |
| Corrupt MP3 & Missing file recovery | **PASS (Original Run)** | Recovered in `340 ms` / `298 ms` on original run (UI-button taps not re-verified via screenshot on Build B) |
| Mid-track seek (`120000 ms` on 4m AAC) | **PASS (Original Run)** | Verified `position=121811 ms` on original run (Build B ran automated script while scrolled past button; not re-verified via screenshot on Build B) |
| Mid-fade seek (`t < 0.5` and `t >= 0.5`) | **NOT PERFORMED** | Requires interactive tap during a live fade |
| Incoming phone call & real ducking interruption | **NOT PERFORMED** | Requires real call / second audio app |
| Physical Bluetooth disconnect / reconnect / route change | **NOT PERFORMED** | Requires paired Bluetooth audio device |
| Diagnostic timer jitter (Screen ON, 30 ms tick, 5 fades) | **Telemetry** | `p50 = 1.03 ms`, `p95 = 4.72 ms`, `max = 14.94 ms` *(diagnostic only)* |

---

## Recommendation

**PROVISIONAL `GO` on `just_audio` + `audio_service` + `audio_session` (`androidApplyAudioAttributes: true`, throttled `playbackState`, `AndroidAudioOffloadMode.disabled`) — Pending Manual Physical Tests**

Both follow-up engineering items are cleanly resolved and verified on Pixel 6a (Android 17, API 37). Before declaring final `GO` or starting Phase 0.5b, manually verify: audible smoothness (`4 s` & `8 s`), 20+ consecutive transitions, ≥ 30 min unplugged screen-off playback, mid-fade seek, real phone call/ducking, Bluetooth disconnect/reconnect, and screen-off `KEYCODE_MEDIA_NEXT`.
