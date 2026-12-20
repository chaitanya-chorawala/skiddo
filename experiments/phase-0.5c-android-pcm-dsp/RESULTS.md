# Skiddo — Phase 0.5c Results: Android PCM Decoding, DSP & Loudness-Analysis Benchmark

**Branch:** `antigravity/issue-4-phase-0-5c-android-pcm-dsp-and-loudness-`  
**Baseline commit:** `45c06033529a079ed393dd6a03b53f09b3e9902f`  
**Date:** `2026-12-20`  
**Raw evidence:** [phase_05c_raw.jsonl](./results/phase_05c_raw.jsonl) (`250,081` B) · [phase_05c_summary.csv](./results/phase_05c_summary.csv) (`25,265` B)

> **Important scope note:** This is a disposable synthetic-fixture benchmark, not production implementation. Synthetic microbenchmarks are **not** claims about real-world music playback quality, multi-genre chorus accuracy, or unplugged battery drain.

---

## 1. Environment, Device, Toolchain & Build Details

### Physical Test Device
- **Model:** Google Pixel 6a (`bluejay`), `arm64-v8a` (supported ABIs: `arm64-v8a`, `armeabi-v7a`, `armeabi`)
- **Android / API:** Android `17` (API `37`)
- **Build fingerprint:** `google/bluejay/bluejay:17/CP4A.261205.008.B2/16937301:user/release-keys`
- **Power / thermal state during full suite (USB-connected):**
  - Start: `USB powered: true`, battery `38%`, `35.1°C`
  - Mid-suite (`~20:59` local): **`Thermal Status: 1`**, `battery 39.8°C`, `skin_therm2 54.0°C`, `charger_skin_therm 57.7°C`, `neutral_therm 41.09°C`
  - End (`~21:11` local): `USB powered: true`, battery `50%`, `37.1°C`, `skin_therm2 44.5°C`

### Build Toolchain & Dependencies
- **Host OS:** Windows 11 Home Single Language 64-bit (`22H2`, `10.0.22621.4317`)
- **Flutter / Dart:** Flutter `3.50.3` (stable, rev `493b58a7f9`), Dart `3.14.3`
- **JDK:** OpenJDK `21.0.8+9-LTS` (`C:\Program Files\Android\openjdk\jdk-21.0.8`)
- **Gradle / AGP / Kotlin:** Gradle `9.5.0`, AGP `9.3.1`, Kotlin `2.4.20`
- **Android SDK / NDK:** `compileSdk = 36`, `targetSdk = 36`, `minSdk = 26`, Build-Tools `36.0.0`, NDK `28.2.13676358`
- **Fixture generator:** Python `3.11` + FFmpeg `9.1-essentials_build` (`25` synthetic files, `57.99 MiB`; **zero copyrighted audio**; not committed to Git)
- **Dart dependencies:** `flutter`, `material_ui: ^1.1.0`, `fftea: ^1.5.0+1` (Apache-2.0, pure Dart — zero native `.so` libraries)
- **Permissions requested:** **None** (zero storage, zero network permissions; fixtures/results live under `getExternalFilesDir(null)`)

### Build Variants & APK Sizes
| Variant | Target ABI | Size | Notes |
|---|---|---:|---|
| Debug APK | `android-arm64` | `86,584,633` B (`82.57 MiB`) | Built cleanly pre-`FLAG_KEEP_SCREEN_ON` edit (32.5 s incremental) |
| **R8 Release APK** | `android-arm64` | **`15,520,365` B (`14.80 MiB`)** | `isMinifyEnabled = true`, `isShrinkResources = true`, `FLAG_KEEP_SCREEN_ON` enabled (used for Pixel 6a benchmark) |

*(Note: Debug APK was not rebuilt after adding the benchmark-only `FLAG_KEEP_SCREEN_ON` window flag to `MainActivity.kt`; the R8 Release APK was rebuilt and executed on device.)*

### 16 KB Native Page-Size Alignment (R8 Release APK)
- **`zipalign -c -P 16 -v 4 app-release.apk`** → `Verification successful` (exit `0`)
  - `lib/arm64-v8a/libapp.so` (offset `262144` — multiple of `16384`, `3,736,536` B)
  - `lib/arm64-v8a/libflutter.so` (offset `4014080` — multiple of `16384`, `11,346,624` B)
- **NDK `llvm-readobj --program-headers`** (checked on pre-`FLAG_KEEP_SCREEN_ON` release APK containing the same two native libraries; zero third-party `.so` files added):
  - `lib/arm64-v8a/libapp.so`: 3× `PT_LOAD`, `Alignment: 65536` (`0x10000`)
  - `lib/arm64-v8a/libflutter.so`: 3× `PT_LOAD`, `Alignment: 65536` (`0x10000`)
- Zero FFmpeg, zero `libdartjni.so`, zero extra third-party native dependencies.

---

## 2. Methodology

Two pipeline modes were benchmarked using pure Android framework APIs (`MediaExtractor` + `MediaCodec`) with **bounded PCM chunks** (never loading an entire decoded track into memory):

- **Mode A (`native_stream`):** Kotlin decodes bounded PCM chunks (`4096`, `16384`, or `65536` frames) and feeds `NativeLufsMeter` (ITU-R BS.1770-4 K-weighting + dual-stage gating + sample peak + mono RMS) **inline at native sample rate and channel count**. Zero temp-file I/O, zero sample IPC.
- **Mode B (`temp_pcm_file`):** Kotlin decodes bounded PCM chunks, runs `NativeLufsMeter` inline, **and** streams a linearly downsampled mono `22,050 Hz` `float32` LE temp PCM file to `cacheDir`. A **top-level pure-Dart `Isolate.run()`** reads the temp file in bounded chunks, computes RMS/energy, sample peak, crest factor, waveform peaks, BS.1770-4 LUFS, STFT spectral flux/onsets/centroid/flatness/bands (`fftea`, `2048`-pt FFT / `512` hop), **4096-pt bass-resolution chroma** (`~5.38 Hz` bin spacing), autocorrelation tempogram BPM, and SSM + checkerboard novelty hook candidates, then immediately deletes the temp file.

Key metrics & distinctions:
- **Sample peak** (`max(|x|)`) is **not** oversampled true peak (`4×` inter-sample peak is **NOT PERFORMED**).
- **Windowed RMS** is **not** ITU-R BS.1770 integrated loudness (`LUFS`/`LKFS`).
- **`cpuApproxRatio`** is `Process.getElapsedCpuTime()` delta divided by wall time (multi-core cumulative process CPU time, not single-core `%`).
- **RTF** = `decodedDurationMs / elapsedWallMs` (higher is faster than real time).

---

## 3. Validation Matrix & NOT PERFORMED Items

| Check / Test | Environment | Status | Result |
|---|---|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | Windows 11 | **PASS** | 11 files checked, 0 changed |
| `flutter analyze` | Windows 11 | **PASS** | `No issues found!` |
| `flutter test -r expanded` (17 DSP/edge-case tests) | Windows 11 | **PASS** | `17/17` passed (BS.1770 mono/stereo/K-weighting/SR/gating, E2/F2 4096-pt chroma, 90/120/140 BPM clicks, A-B-A-B-C-B hook recall, chunk invariance, silence/short/NaN/Inf/cancel/empty/truncated) |
| Debug APK build (`android-arm64`) | Windows 11 | **PASS** | `86,584,633` B (note: built before `FLAG_KEEP_SCREEN_ON`) |
| R8 Release APK build (`android-arm64`) | Windows 11 | **PASS** | `15,520,365` B (`14.80 MiB`), minified + resource-shrunk |
| 16 KB `zipalign -P 16` + ELF `PT_LOAD` check | R8 Release APK | **PASS** | `zipalign` exit `0`; `PT_LOAD` = `65536` (`0x10000`) |
| 25-fixture synthetic corpus (Mode A + Mode B) | Pixel 6a (API 37) | **PASS** | `22` decoded cleanly, `3` malformed/unsupported rejected gracefully, `0` leaked temp files |
| Cold vs warm (`n=1` cold, `n=5` warm) | Pixel 6a (API 37) | **PASS** | Median & p95 computed across 4 targets |
| Chunk-size sweep (`4096`, `16384`, `65536`, `n=3`) | Pixel 6a (API 37) | **PASS** | Completed on `long_240s` MP3 & FLAC |
| Kotlin vs Dart core LUFS/RMS/peak (`n=5`, identical PCM) | Pixel 6a (API 37) | **PASS** | `78.85 ms` vs `87.71 ms` median; identical to 6 decimals |
| Mid-decode cancellation & recovery | Pixel 6a (API 37) | **PASS** | `cancelled=true`, `tempFileCleanedUp=true`, recovery `ok=true` |
| Unplugged battery drain measurement | Physical device | **NOT PERFORMED** | Pixel 6a was USB-powered (`38% → 50%`); no battery drain claimed |
| Real 30–50 track copyrighted multi-genre hook/BPM evaluation | Physical device | **NOT PERFORMED** | Only synthetic/generated fixtures used per scope |
| True-peak (`4×` oversampled ITU-R BS.1770 Annex 2) | Both | **NOT PERFORMED** | Sample peak reported separately |
| High-order polyphase/sinc anti-alias resampler | Kotlin | **NOT PERFORMED** | PoC uses linear interpolation downsampler to `22,050 Hz` |
| Multi-channel (`> 2ch` / 5.1 surround) fixture decode | Pixel 6a | **NOT PERFORMED** | Only 1ch and 2ch fixtures tested (channel weight table exists in code) |
| Older Android API levels (API 26–35) & 16 KB kernel boot | Device/emulator | **NOT PERFORMED** | Only Pixel 6a (Android 17, API 37) was connected |
| `content://` MediaStore URI decode path | Pixel 6a | **NOT PERFORMED** | PoC decoded app-private local file paths |
| Concurrent playback + analysis dropout test | Pixel 6a | **NOT PERFORMED** | Phase 0.5c runs analysis standalone (no `just_audio` player) |

---

## 4. Pixel 6a Results (R8 Release APK, Full Suite `1,721.1 s`)

### 4.1 Codec Support & Sequential Corpus Sweep (Mode A, `chunk = 16,384`)

| Fixture | OK | MIME / Codec | Format | Duration | Decode (ms) | Native DSP (ms) | RTF | Native LUFS | Sample Peak (dBFS) | RMS (dBFS) | Error |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `ref_1khz_m20_mono_48k.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 48k 1ch 16b | 5,000 ms | 1,151.8 | 195.7 | 4.3× | **`-23.00`** | `-20.00` | `-23.01` | — |
| `ref_1khz_m20_stereo_48k.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 48k 2ch 16b | 5,000 ms | 689.3 | 51.2 | 7.3× | **`-19.99`** | `-20.00` | `-23.01` | — |
| `silence_10s_44k.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 44.1k 2ch 16b | 10,000 ms | 880.0 | 97.2 | 11.4× | `gated_silence` | `-120.00` | `-120.00` | — |
| `short_250ms_44k.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 44.1k 1ch 16b | 250 ms | 532.1 | 1.2 | 0.5× | `insufficient_duration` | `-6.02` | `-9.03` | — |
| `clicks_90bpm_30s.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 22.05k 1ch 16b | 30,000 ms | 1,770.8 | 96.8 | 16.9× | `-26.42` | `-1.89` | `-28.35` | — |
| `clicks_120bpm_30s.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 22.05k 1ch 16b | 30,000 ms | 1,993.6 | 126.7 | 15.0× | `-26.43` | `-1.89` | `-27.19` | — |
| `clicks_140bpm_30s.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 22.05k 1ch 16b | 30,000 ms | 1,956.2 | 124.0 | 15.3× | `-26.43` | `-1.89` | `-26.56` | — |
| `structure_ababcb_120s.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 22.05k 2ch 16b | 120,000 ms | 6,688.0 | 888.7 | 17.9× | `-10.81` | `-0.18` | `-14.18` | — |
| `short_15s_22k_mono.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 22.05k 1ch 16b | 15,000 ms | 1,294.2 | 62.7 | 11.6× | `-23.56` | `-6.92` | `-21.70` | — |
| `medium_60s_44k_stereo.wav` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 44.1k 2ch 16b | 60,000 ms | 4,395.5 | 850.4 | 13.7× | `-18.85` | `-5.63` | `-21.91` | — |
| `short_15s_44k_stereo.mp3` | ✅ | `audio/mpeg` (`c2.android.mp3.decoder`) | 44.1k 2ch 16b | 15,000 ms | 2,924.3 | 265.3 | 5.1× | `-19.91` | `-6.23` | `-23.01` | — |
| `short_15s_44k_stereo.m4a` | ✅ | `audio/mp4a-latm` (`c2.android.aac.decoder`) | 44.1k 2ch 16b | 15,000 ms | 3,104.9 | 274.1 | 4.8× | `-19.64` | `-6.19` | `-22.75` | — |
| `short_15s_44k_stereo.flac` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 44.1k 2ch 16b | 15,000 ms | 1,838.2 | 227.3 | 8.2× | `-19.64` | `-6.22` | `-22.74` | — |
| `short_15s_44k_stereo.ogg` | ✅ | `audio/vorbis` (`c2.android.vorbis.decoder`) | 44.1k 2ch 16b | 15,000 ms | 4,296.8 | 206.7 | 3.5× | `-19.61` | `-6.10` | `-22.71` | — |
| `medium_60s_44k_stereo.mp3` | ✅ | `audio/mpeg` (`c2.android.mp3.decoder`) | 44.1k 2ch 16b | 60,000 ms | 9,827.3 | 1,077.1 | 6.1× | `-19.13` | `-5.79` | `-22.18` | — |
| `medium_60s_48k_stereo.m4a` | ✅ | `audio/mp4a-latm` (`c2.android.aac.decoder`) | 48k 2ch 16b | 60,000 ms | 11,054.7 | 1,138.1 | 5.4× | `-18.52` | `-5.35` | `-21.65` | — |
| `medium_60s_44k_stereo.flac` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 44.1k 2ch 16b | 60,000 ms | 5,459.3 | 824.7 | 11.0× | `-18.85` | `-5.63` | `-21.91` | — |
| `short_15s_96k_stereo_24bit.flac` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | **96k** 2ch **16b** | 15,000 ms | 1,830.1 | 337.9 | 8.2× | `-19.67` | `-6.09` | `-22.75` | — |
| `long_240s_44k_stereo.mp3` | ✅ | `audio/mpeg` (`c2.android.mp3.decoder`) | 44.1k 2ch 16b | 240,000 ms | 37,934.6 | 4,292.1 | 6.3× | `-19.48` | `-5.77` | `-22.50` | — |
| `long_240s_44k_stereo.m4a` | ✅ | `audio/mp4a-latm` (`c2.android.aac.decoder`) | 44.1k 2ch 16b | 240,000 ms | 40,097.7 | 4,162.6 | 6.0× | `-19.21` | `-5.73` | `-22.24` | — |
| `long_240s_44k_stereo.flac` | ✅ | `audio/raw` (`c2.android.raw.decoder`) | 44.1k 2ch 16b | 240,000 ms | 23,937.7 | 2,877.1 | 10.0× | `-19.21` | `-5.72` | `-22.24` | — |
| `corrupt_truncated.mp3` | ✅ | `audio/mpeg` (`c2.android.mp3.decoder`) | 44.1k 2ch 16b | 1,416.3 ms | 803.2 | 20.7 | 1.8× | `-19.96` | `-6.58` | `-22.60` | — |
| `corrupt_garbage.mp3` | ❌ | `None` | — | 0 ms | 228.2 | 0.0 | — | `None` | — | — | `IOException: Failed to instantiate extractor.` |
| `empty_zero.wav` | ❌ | `None` | — | 0 ms | 9.0 | 0.0 | — | `None` | — | — | `IllegalStateException: File is empty (0 bytes)` |
| `unsupported_fake.xyz` | ❌ | `None` | — | 0 ms | 221.4 | 0.0 | — | `None` | — | — | `IOException: Failed to instantiate extractor.` |

**Notable Android 17 `MediaExtractor` behaviors:**
- **FLAC** is demuxed internally by Android's extractor as `audio/raw` (`c2.android.raw.decoder`) and outputs `PCM_16BIT` even for the 24-bit `96 kHz` source (preserving the `96 kHz` sample rate).
- **`corrupt_truncated.mp3`** decodes cleanly up to the truncation point (`1,416 ms`) without crashing or hanging.

### 4.2 Mode B DSP Breakdown, Ground-Truth Checks & Feature Blob Sizes

Key Mode B findings (temp mono `22,050 Hz` `float32` PCM file → Dart isolate full DSP; **all 22 temp files deleted cleanly**, `leakedTempFilesCleaned = 0`):

- **Critical BS.1770 stereo-downmix finding:**
  - `ref_1khz_m20_mono_48k.wav`: Kotlin `-23.00 LKFS`, Dart `-22.99 LKFS` (`0.01 LU` diff from resampling).
  - `ref_1khz_m20_stereo_48k.wav` (dual-mono stereo): Kotlin **`-19.99 LKFS`** (matches BS.1770-4 theoretical `-20.00 LKFS`), Dart **`-22.99 LKFS`** (**`-3.00 LU` error** caused by averaging `(L+R)/2` to mono before K-weighting!).
  - Uncorrelated/detuned stereo tracks (`medium_60s`, `long_240s`) differed by `~5.0–5.2 LU` between native per-channel BS.1770 and post-downmix mono BS.1770.
  - **Consequence:** Integrated loudness **must** be calculated per-channel **before** mono downmixing (inline in Kotlin during decode).
- **Synthetic BPM accuracy (real decoded audio):**
  - `clicks_90bpm_30s.wav`: `89.76` (`0.27%` err, conf `1.000`)
  - `clicks_120bpm_30s.wav`: `119.82` (`0.15%` err, conf `1.000`)
  - `clicks_140bpm_30s.wav`: `140.29` (`0.21%` err, conf `1.000`)
  - `structure_ababcb_120s.wav` (120 BPM): `119.83` (`0.14%` err, conf `1.000`)
  - `short_15s_44k_stereo.*` (118 BPM across MP3/M4A/FLAC/OGG/96k FLAC): `117.80` (`0.17%` err)
  - `medium_60s_44k_stereo.*` (124 BPM): `123.66` (`0.27%` err); `medium_60s_48k_stereo.m4a` (128 BPM): `128.39` (`0.30%` err)
  - `long_240s_44k_stereo.*` (122 BPM): `122.36` (`0.30%` err)
  - False-positive check: steady `1 kHz` sine returned `103.63 BPM` with **confidence `0.066`** — Phase 3 needs a minimum confidence floor (e.g., `>= 0.25–0.35`).
- **Synthetic `A-B-A-B-C-B` hook detection:**
  - `structure_ababcb_120s.wav` (`B` = 20–40 s, 60–80 s, 100–120 s): top-1 candidate landed at **`60,000–80,000 ms` (score `0.970`)** — exact chorus B.
- **Where Dart DSP time goes (throttled `long_240s_44k_stereo.mp3`):**
  - `spectralAndChroma`: `18,343.5 ms` (**`88.7%`** of `20,671.4 ms` total)
  - `lufs`: `1,315.9 ms` (`6.4%`)
  - `rmsPeak`: `612.5 ms` (`3.0%`)
  - `hookHeuristic`: `22.5 ms` (`0.1%`)
  - `tempo`: `11.2 ms` (`0.05%`)
- **Temp PCM & intermediate feature blob sizes (`frames_blob`):**

| Duration | Temp Mono `22.05k f32` PCM | Feature Blob (Raw) | Feature Blob (Gzip) |
|---:|---:|---:|---:|
| `15 s` | `1,323,000` B (`1.26 MiB`) | `9,384` B | `8,850` B |
| `60 s` | `5,292,000` B (`5.05 MiB`) | `34,800` B | `32,362` B |
| `120 s` | `10,584,000` B (`10.09 MiB`) | `68,688` B | `61,225` B |
| `240 s` | `21,168,000` B (`20.19 MiB`) | `136,464` B | `125,017` B |

At `~31 KB/min` gzipped (`float32`), **500 tracks × 3.5 min ≈ `54 MB`**, exceeding the provisional `5–30 MB` SQLite footprint estimate in `ARCHITECTURE.md`.

### 4.3 Cold vs. Warm Runs (n=1 cold, n=5 warm — *Under Active Thermal Throttling*)

| Fixture | Mode | Cold (ms) | Warm Median (ms) | Warm p95 (ms) | Dart DSP Med (ms) | Warm RTF Med | Peak PSS Max |
|---|---|---:|---:|---:|---:|---:|---:|
| `medium_60s_44k_stereo.mp3` | A (stream) | 10,326.6 | 10,648.8 | 10,925.5 | — | 5.6× | `62,440 KB` |
| `medium_60s_44k_stereo.mp3` | B (temp+Dart) | 15,618.1 | 16,623.1 | 17,529.3 | 5,007.1 | 3.6× | `62,916 KB` |
| `medium_60s_48k_stereo.m4a` | A (stream) | 13,254.3 | 13,655.9 | 14,084.4 | — | 4.4× | `66,099 KB` |
| `medium_60s_48k_stereo.m4a` | B (temp+Dart) | 17,343.0 | 18,384.0 | 20,015.5 | 5,063.2 | 3.3× | `66,275 KB` |
| `medium_60s_44k_stereo.flac` | A (stream) | 6,465.0 | 6,993.1 | 7,463.8 | — | 8.6× | `66,731 KB` |
| `medium_60s_44k_stereo.flac` | B (temp+Dart) | 11,675.4 | 11,709.8 | 12,366.8 | 5,046.9 | 5.1× | `66,984 KB` |
| `long_240s_44k_stereo.mp3` | A (stream) | 42,028.2 | 41,769.1 | 44,088.6 | — | 5.7× | `63,261 KB` |
| `long_240s_44k_stereo.mp3` | B (temp+Dart) | 64,148.0 | 59,976.3 | 66,032.2 | 19,540.7 | 4.0× | `174,284 KB` |

**Unthrottled vs. thermally throttled contrast (crucial real-device evidence):**  
In an earlier partial run (before `FLAG_KEEP_SCREEN_ON`, while the device was cooler), `medium_60s_44k_stereo.flac` warm runs ran at **`modeA = 1,051–1,214 ms` (`~52×` RTF)**, **`dartDSP = 280–289 ms`**, and **`modeB e2e = 1,400–1,588 ms` (`~40×` RTF)** — and when the screen slept mid-run, MP3 spiked to `11.4 s` (even hitting one `60 s` decoder timeout). During the full sustained 28.7-minute suite above, Pixel 6a hit **`Thermal Status: 1`**, slowing `medium_60s_44k_stereo.flac` Dart DSP **~18×** (`282 ms → 5,047 ms`). Once temperature eased in Section 3, throughput snapped right back to **`31–46×` RTF**.

### 4.4 Chunk-Size Sweep (`native_stream`, `n = 3` per chunk, 240 s tracks)

| Fixture | Chunk Frames | Total Median (ms) | Range (ms) | Decode Med | Native DSP Med | RTF Med | CPU Med | Peak PSS Max |
|---|---:|---:|---|---:|---:|---:|---:|---:|
| `long_240s_44k_stereo.mp3` | `4,096` | 11,277.8 | 10,476.6–13,481.6 | 10,584.6 | 693.2 | 21.3× | 11,529 ms | `175,105 KB` |
| `long_240s_44k_stereo.mp3` | **`16,384`** | **7,642.9** | 7,505.3–7,922.0 | 7,245.0 | 397.9 | **31.4×** | 8,383 ms | `164,671 KB` |
| `long_240s_44k_stereo.mp3` | `65,536` | 17,913.7 | 17,166.8–21,271.5 | 16,250.9 | 1,662.8 | 13.4× | 18,487 ms | `147,716 KB` |
| `long_240s_44k_stereo.flac` | `4,096` | 6,922.9 | 6,400.8–8,910.3 | 6,405.3 | 517.6 | 34.7× | 6,358 ms | `146,278 KB` |
| `long_240s_44k_stereo.flac` | `16,384` | 7,224.4 | 4,641.5–7,573.0 | 6,670.1 | 554.3 | 33.2× | 6,638 ms | `144,492 KB` |
| `long_240s_44k_stereo.flac` | **`65,536`** | **5,177.8** | 4,595.1–9,761.5 | 4,773.6 | 404.2 | **46.4×** | 4,740 ms | `144,956 KB` |

*(Interpretation caveat: chunk-size sweep variance was visibly influenced by thermal recovery across Section 3 — e.g., MP3 `65,536` ran slower than `16,384` while cooling, before FLAC hit `46.4×` RTF. `16,384` frames (~`128 KB` stereo float32) is a balanced, low-memory default.)*

### 4.5 Apples-to-Apples Kotlin vs. Dart Core DSP (240 s mono `22.05 kHz` float32 PCM, `n = 5`)

| Runtime | Median (ms) | p95 (ms) | Min–Max (ms) | Integrated LUFS | Sample Peak (dBFS) | RMS (dBFS) |
|---|---:|---:|---|---:|---:|---:|
| **Kotlin (`NativeLufsMeter`)** | **`78.85`** | 106.63 | 76.93–113.22 | `-24.586248` | `-6.2157` | `-22.5040` |
| **Pure Dart AOT (`LufsMeter`)** | **`87.71`** | 88.14 | 82.07–88.21 | `-24.586248` | `-6.2157` | `-22.5040` |

Exact numerical parity to **6 decimal places**, and Dart AOT is within **`1.11×`** of Kotlin JVM (with tighter variance).

### 4.6 Cancellation, Recovery & Memory
- **Mid-decode cancel (`long_240s_44k_stereo.flac`, `simulateCancelAfterMs = 40`):** `cancelled = true`, `timedOut = false`, stopped at `4,096` frames (`92.9 ms` audio) in **`89.0 ms`**, `tempFileCleanedUp = true`, `error = null`.
- **Immediate recovery (`short_15s_44k_stereo.mp3`):** `ok = true`, decoded full `15,000 ms` in `610.3 ms`, `error = null`.
- **Stale cache hygiene:** `cleanupTempCache()` caught and deleted **`1`** leftover temp PCM file from an earlier force-stopped run at suite start.
- **Process memory (PSS):**
  - Baseline idle: `54,432 KB` total PSS (`7,826 KB` native, `1,011 KB` dalvik)
  - During sequential corpus sweep (incl. 4-min tracks): `52–82 MB` total PSS
  - End snapshot after repeated 240 s Mode B runs: `150,570 KB` total PSS (`26,851 KB` native, `5,077 KB` dalvik); peak during `long_240s` Mode B warm runs reached `174–175 MB` total PSS (reflecting retained Dart/native heap under back-to-back 20 MiB temp-file passes — **not** proof of a leak, but warrants explicit GC/buffer profiling in Phase 3).

---

## 5. Issues Discovered During PoC Execution (Fixed or Noted)

1. **`Isolate.run()` closure capture trap (fixed in PoC):** Calling `Isolate.run()` inside an instance method's local async function captured an unsendable `_AsyncCompleter` on Android AOT. Extracting top-level functions (`_runFullDspIsolate`, `_runCoreLufsIsolate`) fixed it immediately.
2. **Android 17 `ext_data_rw` directory ownership (fixed in PoC):** `adb shell mkdir -p` created `fixtures/` owned by `shell:ext_data_rw`, which denied the app (`uid=10425 gids=[]`). Fixed with `fixturesDir.mkdirs()` in Kotlin and `chmod 755` in `README.md`.
3. **Stereo-to-mono downmix error for BS.1770 LUFS (open production requirement):** Confirmed `-3.00 LU` to `-5.2 LU` error when BS.1770 runs on averaged mono PCM rather than per-channel native PCM.
4. **Tensor G1 sustained thermal throttling (open production requirement):** Back-to-back decoding + FFT while USB-charging pushed Pixel 6a to `Thermal Status: 1` and caused `6–18×` slowdowns.
5. **Linear resampling aliasing risk:** Downsampling `96 kHz → 22.05 kHz` via linear interpolation is fast for benchmarking but lacks a proper anti-aliasing filter; evaluate low-pass / polyphase resampling in Phase 3.

---

## 6. Final Engineering Decision (Evidence-Based)

| # | Decision Area | Verdict | Evidence & Required Action |
|---|---|---|---|
| 1 | **Android PCM decoding approach** | **`GO`** | `MediaExtractor` + `MediaCodec` decoded MP3, AAC/M4A, FLAC (incl. 96 kHz), WAV, and OGG/Vorbis cleanly with zero extra native dependencies (`14.8 MB` R8 APK, 64 KB `PT_LOAD` alignment), clean error reporting on corrupt/empty/unsupported files, and `89 ms` cancellation with full cleanup. Keep bounded `16,384`-frame chunks, per-track timeout, and startup cleanup of stale temp files. *(Note: OGG/Opus remains Android-only; 24-bit FLAC is delivered as 16-bit PCM by `audio/raw`.)* |
| 2 | **Dart vs. native feature extraction** | **`GO`** *(hybrid split)* | Pure-Dart AOT (`LufsMeter`) matched Kotlin within `1.11×` (`87.7 ms` vs `78.9 ms` for 240 s mono) with 6-decimal parity. Keep **FFT/chroma/BPM/hook scoring in pure Dart** (shared with future iOS, single codebase, zero duplicate DSP). Keep **per-channel BS.1770 loudness + sample peak in native Kotlin** inline during decode so multi-channel temp PCM never needs to be written or serialized. |
| 3 | **Integrated loudness feasibility** | **`REMEDIATE`** *(move pre-downmix)* | BS.1770-4 K-weighting + dual-stage gating is accurate (`-19.99 LKFS` stereo, `-23.00 LKFS` mono) and cheap (`~79 ms` for 4 min), **but** computing it after mono downmix introduces a `3–5 LU` error. Production must run BS.1770 **per-channel before downmix** (in Kotlin `AudioPcmDecoder` / future Swift `AVAssetReader`). Add `4×` oversampled true-peak only if clipping protection beyond sample-peak headroom is required. |
| 4 | **Hook-region heuristic feasibility** | **`REMEDIATE`** *(validate on real music)* | Deterministic SSM + energy + onset + novelty pipeline runs in **`~23 ms`** (even throttled) and hits `100%` on synthetic `A-B-A-B-C-B` (score `0.97`). However, synthetic success does **not** prove real-world chorus quality, and steady tones produced low-confidence false BPM (`103.6 BPM`, conf `0.066`). Phase 3 must add a minimum confidence floor and benchmark against a local non-committed 30–50 track multi-genre labeled set. |
| 5 | **Foreground, background or batched analysis strategy** | **`REMEDIATE`** *(add thermal/pacing guards)* | Unthrottled sustained runs triggered Pixel 6a `Thermal Status: 1` (`~6–18×` slowdown, `57.7°C` charger skin temp). Do **not** run multi-worker parallel batches or `mediaPlayback` FGS abuse. Use a **single resumable, cancellable in-app isolate queue**, check `PowerManager.getCurrentThermalStatus()` (pause/yield at `>= THROTTLE_LIGHT` or active crossfades), and pace inter-track analysis cleanly. |
| 6 | **Memory and throughput constraints** | **`REMEDIATE`** *(re-baseline budgets & storage)* | Unthrottled cool throughput (`~31–46×` RTF; `~1.4–2.6 s` per 60 s track) meets Phase 3 goals; throttled throughput drops to `~4–6×` RTF (`~12–18 s` per 60 s track). **Two provisional targets must be updated before Phase 3:** (a) gzipped `float32` `frames_blob` (`~31 KB/min` ≈ `54 MB` for 500×3.5 min) exceeds `5–30 MB` — store quantized `int8`/`float16` or per-track flat cache files rather than bloating SQLite; (b) `long_240s` Mode B pushed total PSS to `174 MB` (`+120 MB` above baseline) — profile/bound Dart heap growth and prefer direct streaming or smaller buffers over repeated 20 MiB temp files. |

---

## 7. Independent Review Remediation (Post-`5ee9c5a`)

All original raw benchmark evidence in [phase_05c_raw.jsonl](./results/phase_05c_raw.jsonl) and [phase_05c_summary.csv](./results/phase_05c_summary.csv) is preserved unchanged. The findings below document the targeted remediation of the two issues raised during independent review.

### 7.1 Issue 1 — Dart BS.1770 Stereo Loudness Handling

- **Original finding:** On `ref_1khz_m20_stereo_48k.wav` (dual-mono stereo 1 kHz @ `-20 dBFS` peak), Kotlin `NativeLufsMeter` reported **`-19.993206 LKFS`**, while Mode B Dart DSP reported **`-22.986693 LKFS`** (`-3.00 LU` error; `~5.0–5.2 LU` error on uncorrelated/detuned stereo fixtures).
- **Root cause:** `LufsMeter` already implemented independent per-channel ITU-R BS.1770-4 K-weighting and weighted mean-square summation (`sum(G_i * z_i)`), but:
  1. `DspPipeline.analyzeChunks()` hardcoded `channels: 1`, and `DspPipeline.analyzeMonoFloat32File()` only supported mono PCM.
  2. `AudioPcmDecoder.kt` (`writeDownsampledMono`) averaged stereo `(L + R) / 2` to mono **before** writing the Mode B temp PCM file passed to Dart.
- **Code changes:**
  - `lib/dsp/dsp_pipeline.dart`: Added `channels` parameter (default `1`) and frame-splitting carryover buffer to `analyzeChunks()`; passed interleaved multi-channel chunks directly to `LufsMeter` before downmixing into a separate reusable mono buffer strictly for RMS/STFT/chroma; added `analyzePcmFloat32File()` and `benchmarkCoreLufsOnFloat32File()` (keeping existing mono wrappers for backwards compatibility).
  - `android/.../AudioPcmDecoder.kt`, `MainActivity.kt`, `lib/services/benchmark_runner.dart`: Updated Mode B temp PCM export to preserve interleaved channels (`preserveChannels = true` default), returned `tempPcmChannels`, and updated `benchmarkNativeLufsOnPcmFile` to accept `channels`.
- **Before / After Numerical Verification (Desktop Dart, 48 kHz float32, compared against Pixel 6a Kotlin reference from `phase_05c_raw.jsonl`):**

| Signal (5 s, 1 kHz sine @ 48 kHz) | Before (Mode B / Mono Downmix) | Kotlin Ref (`phase_05c_raw.jsonl`) | After (Dart `DspPipeline`) | Tolerance / Note |
|---|---:|---:|---:|---|
| Mono `-20 dBFS` peak | `-22.986693 LKFS` (22.05 kHz resampled) | `-23.003506 LKFS` | **`-23.003602 LKFS`** | Δ = `0.000096 LU` vs Kotlin (16-bit WAV vs f32) |
| Dual-mono stereo `-20 dBFS` peak | **`-22.986693 LKFS`** (`-3.00 LU` err) | `-19.993206 LKFS` | **`-19.993302 LKFS`** | `+3.0103 LU` over mono; Δ = `0.000096 LU` vs Kotlin |
| Anti-phase stereo (`L=+s, R=-s`, `-20 dBFS`) | *(would cancel to silence)* | — | **`-19.993302 LKFS`** | Identical to dual-mono (`Δ < 1e-6`) |
| Left-only (`L=-20 dBFS, R=0`) | — | — | **`-23.003602 LKFS`** | Matches mono (`Δ < 1e-6`) |
| Right-only (`L=0, R=-20 dBFS`) | — | — | **`-23.003602 LKFS`** | Matches mono (`Δ < 1e-6`) |
| Asymmetric (`L=-20 dBFS, R=-26 dBFS`) | — | — | **`-22.030374 LKFS`** | Matches theory (`-23.0036 + 0.9732 = -22.0304`) |
| Stereo digital silence (10 s) | `gated_silence` | `gated_silence` | **`gated_silence` (`null`)** | Peak `0.0` |

### 7.2 Issue 2 — Zero-Score Hook Candidates for Silent Audio

- **Original finding:** On `silence_10s_44k.wav` in `phase_05c_raw.jsonl`, `HookHeuristic.detect()` returned a bogus zero-score candidate (`startMs: 0, endMs: 4000, score: 0.0`).
- **Root cause:** `HookHeuristic.detect()` never checked signal audibility or feature validity before sliding windows and running non-maximum suppression. Even when `_minMaxNormalize()` returned all zeros, every window was still emitted with `score = 0.0` and the first window was returned.
- **Code changes (`lib/dsp/hook_heuristic.dart`):**
  - Added an ITU-R BS.1770-4-aligned absolute silence floor (`_absSilenceGateRms = 10^(-70 / 20) ≈ 3.162e-4`) — rejecting pure silence and near-silence below `-70 dBFS` without rejecting genuinely quiet music (e.g., `-40 dBFS` acoustic tracks).
  - Required non-degenerate chroma or spectral/onset feature activity before building the SSM.
  - Excluded silent or featureless seconds from SSM off-diagonal repetition matching and skipped candidate windows whose mean RMS is below `_absSilenceGateRms`.
  - Rejected non-finite or zero/near-zero candidate scores (`< 1e-4`) and applied `minRange` guards in `_minMaxNormalize()` (`1e-5` for RMS, `1e-6` otherwise) so numerical/dither noise is not amplified to `[0, 1]`.
- **Before / After Verification (Desktop Dart):**

| Input | Before | After |
|---|---|---|
| 10 s digital silence (`44.1 kHz`) | 1 candidate (`0–4000 ms`, `score = 0.0`) | **`0` candidates (`[]`)** |
| 15 s `-80 dBFS` white noise (`22.05 kHz`) | — | **`0` candidates (`[]`)** |
| 15 s `-74 dBFS` faint 440 Hz tone | — | **`0` candidates (`[]`)** |
| 120 s quiet `A-B-A-B-C-B` (`-40 dBFS` gain) | — | **`3` candidates, top `60,000–80,000 ms` (`score = 0.9855`, chorus B)** |
| 120 s full-scale `A-B-A-B-C-B` | top `60,000–80,000 ms` | **`3` candidates, top `60,000–80,000 ms` (`score = 0.9885`, chorus B)** |
| Short (2 s) and empty (0 frames) inputs | `0` candidates | **`0` candidates (`[]`)** |

### 7.3 Remediation Verification Status

- `dart format --output=none --set-exit-if-changed lib test` — **PASS** (`11 files, 0 changed`).
- `flutter analyze` — **PASS** (`No issues found!`).
- `flutter test -r expanded` — **PASS** (`22/22` passed; +5 new regression tests covering stereo BS.1770 parity/anti-phase/L-only/R-only/asymmetric/odd-chunk-split and silent/near-silent/quiet-music/empty hooks).
- Android Kotlin compilation check — verified via Gradle/Flutter build task (see completion report).
- **Re-running full 28.7-min Pixel 6a benchmark suite post-remediation:** **NOT PERFORMED** (original `phase_05c_raw.jsonl` evidence preserved unchanged; desktop unit/numerical checks verified parity with the existing Pixel 6a Kotlin reference values).

### 7.4 Remaining Limitations

- Preserving stereo channels in Mode B temp float32 PCM doubles the temp file size for stereo tracks (e.g., `~40.38 MiB` for a 4-minute stereo track at `22,050 Hz`). This reinforces Recommendation #2: in production Phase 3, compute per-channel BS.1770 loudness + sample peak inline in Kotlin during decode so the Dart DSP isolate only needs mono PCM.
- Near-silent broadband noise *above* `-70 dBFS` (e.g., `-60 dBFS` steady room hiss) is intentionally not rejected purely by an arbitrary dBFS cutoff so quiet real music is preserved; Phase 3 should calibrate a confidence floor on a local non-committed multi-genre corpus.
- All prior `NOT PERFORMED` items in Section 3 (unplugged battery drain, real-music hook/BPM evaluation, true peak, polyphase resampling, `> 2ch` hardware decode, API 26–35, `content://` URIs, concurrent playback) remain open.
