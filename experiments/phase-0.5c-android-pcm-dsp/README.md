# Phase 0.5c — Android PCM, DSP & Loudness-Analysis Benchmark PoC

Disposable, Android-only Flutter PoC isolating:

- Bounded-chunk `MediaExtractor` + `MediaCodec` PCM decoding (`MP3`, `AAC/M4A`, `FLAC`, `WAV/PCM`, `OGG/Vorbis`, malformed & unsupported inputs).
- Streaming ITU-R BS.1770-4 compatible K-weighting + dual-stage gating loudness measurement (sample peak reported separately — **not** true peak).
- Pure-Dart DSP pipeline (`fftea`, Apache-2.0): windowed RMS/energy, sample peak, crest factor, waveform peaks, STFT spectral flux/onsets, centroid/flatness/bands, 4096-pt bass-capable chroma, autocorrelation tempogram BPM, and SSM + novelty hook heuristic.
- Kotlin vs. Dart core LUFS/RMS/peak comparison on identical decoded 22,050 Hz mono float32 PCM.
- Cold vs. warm runs, chunk-size sweep (`4096` / `16384` / `65536`), cancellation + recovery, memory/PSS, and compressed intermediate feature blob sizing.

No storage or network permissions are requested. Fixtures and results live under app-private external files (`getExternalFilesDir(null)`).

## Reproduce

1. **Generate synthetic non-copyrighted fixtures** (not committed to Git):
   ```powershell
   py -3.11 scripts\generate_fixtures.py
   ```
   *(Pass `--ffmpeg <path>` if `ffmpeg` is not on `PATH` or at the default path.)*

2. **Format, analyze, and run pure-Dart DSP unit tests**:
   ```powershell
   dart format --output=none --set-exit-if-changed lib test
   flutter analyze
   flutter test -r expanded
   ```

3. **Build Debug and R8 Release APKs** (Windows PowerShell 5.1):
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Android\openjdk\jdk-21.0.8"
   $env:ANDROID_HOME = "C:\Program Files (x86)\Android\android-sdk"
   $env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
   flutter build apk --debug --target-platform android-arm64
   flutter build apk --release --target-platform android-arm64
   ```

4. **Install & run on a connected Android device** (e.g. Pixel 6a):
   ```powershell
   adb install -r build\app\outputs\flutter-apk\app-release.apk
   adb shell mkdir -p /sdcard/Android/data/dev.skiddo.poc.skiddo_pcm_dsp_poc/files/fixtures
   adb push fixtures\. /sdcard/Android/data/dev.skiddo.poc.skiddo_pcm_dsp_poc/files/fixtures/
   adb shell chmod 755 /sdcard/Android/data/dev.skiddo.poc.skiddo_pcm_dsp_poc/files/fixtures
   adb shell am start -S -n dev.skiddo.poc.skiddo_pcm_dsp_poc/.MainActivity --ez autoRun true
   ```

5. **Pull raw benchmark results**:
   ```powershell
   adb pull /sdcard/Android/data/dev.skiddo.poc.skiddo_pcm_dsp_poc/files/results/phase_05c_raw.jsonl results\
   adb pull /sdcard/Android/data/dev.skiddo.poc.skiddo_pcm_dsp_poc/files/results/phase_05c_summary.csv results\
   ```

See [RESULTS.md](./RESULTS.md) for measured data, limitations, **NOT PERFORMED** items, and engineering decisions.
