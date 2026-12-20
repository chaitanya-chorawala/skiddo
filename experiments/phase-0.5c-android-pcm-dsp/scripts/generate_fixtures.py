#!/usr/bin/env python3
"""Generate synthetic non-copyrighted audio fixtures for Phase 0.5c benchmarking.

Outputs audio files under `experiments/phase-0.5c-android-pcm-dsp/fixtures/`
(gitignored; never committed) plus `fixtures/manifest.json`.

Uses only Python stdlib (`wave`, `math`, `struct`, `json`, `subprocess`) and
FFmpeg for compressed formats (MP3, AAC/M4A, FLAC, OGG/Vorbis).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import wave
from pathlib import Path
from typing import Callable

DEFAULT_FFMPEG = r"C:\Users\DELL\tools\ffmpeg\ffmpeg-9.1-essentials_build\bin\ffmpeg.exe"


def find_ffmpeg(explicit: str | None) -> str:
    if explicit and Path(explicit).is_file():
        return explicit
    found = shutil.which("ffmpeg")
    if found:
        return found
    if Path(DEFAULT_FFMPEG).is_file():
        return DEFAULT_FFMPEG
    raise FileNotFoundError(
        "ffmpeg not found. Pass --ffmpeg <path> or add ffmpeg to PATH."
    )


def write_wav_pcm16(
    path: Path,
    sample_rate: int,
    channels: int,
    duration_sec: float,
    sample_fn: Callable[[int, int, int], float],
) -> None:
    """Write a 16-bit PCM WAV file using bounded streaming frame batches."""
    total_frames = max(0, int(round(sample_rate * duration_sec)))
    path.parent.mkdir(parents=True, exist_ok=True)
    batch_frames = 4096
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(channels)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        idx = 0
        while idx < total_frames:
            n = min(batch_frames, total_frames - idx)
            buf = bytearray(n * channels * 2)
            pos = 0
            for i in range(n):
                frame_idx = idx + i
                for ch in range(channels):
                    val = sample_fn(frame_idx, ch, sample_rate)
                    if not math.isfinite(val):
                        val = 0.0
                    val = max(-1.0, min(1.0, val))
                    sample_i16 = int(round(val * 32767.0))
                    struct.pack_into("<h", buf, pos, sample_i16)
                    pos += 2
            wf.writeframesraw(buf)
            idx += n


def db_to_amp(db: float) -> float:
    return 10.0 ** (db / 20.0)


def sine_fn(freq_hz: float, amp: float) -> Callable[[int, int, int], float]:
    two_pi_f = 2.0 * math.pi * freq_hz

    def fn(i: int, ch: int, sr: int) -> float:
        return amp * math.sin(two_pi_f * i / sr)

    return fn


def click_track_fn(bpm: float, amp: float = 0.85) -> Callable[[int, int, int], float]:
    beat_sec = 60.0 / bpm
    click_dur_sec = 0.025

    def fn(i: int, ch: int, sr: int) -> float:
        t = i / sr
        pos = t % beat_sec
        if pos < click_dur_sec:
            env = math.exp(-pos / 0.005)
            freq = 1200.0 if (int(t / beat_sec) % 4 == 0) else 800.0
            return amp * env * math.sin(2.0 * math.pi * freq * pos)
        # Subtle tonal bed so spectral features are non-zero between clicks
        return 0.015 * math.sin(2.0 * math.pi * 110.0 * t)

    return fn


def music_like_fn(
    bpm: float,
    base_freq: float,
    energy: float = 0.5,
    stereo_spread: bool = True,
) -> Callable[[int, int, int], float]:
    """Deterministic multi-harmonic synth groove (no copyrighted material)."""
    beat_sec = 60.0 / bpm
    chords = [
        (base_freq, base_freq * 1.25, base_freq * 1.5),
        (base_freq * 1.12246, base_freq * 1.33484, base_freq * 1.68179),
        (base_freq * 1.25992, base_freq * 1.49831, base_freq * 1.88775),
        (base_freq * 0.89090, base_freq * 1.12246, base_freq * 1.33484),
    ]

    def fn(i: int, ch: int, sr: int) -> float:
        t = i / sr
        beat_idx = int(t / beat_sec)
        beat_pos = t - beat_idx * beat_sec
        chord = chords[(beat_idx // 4) % len(chords)]

        # Kick-like low transient on beats
        kick_env = math.exp(-beat_pos / 0.06)
        kick_freq = 55.0 + 95.0 * math.exp(-beat_pos / 0.02)
        kick = 0.45 * kick_env * math.sin(2.0 * math.pi * kick_freq * beat_pos)

        # Harmonic pad/synth
        detune = 1.003 if (stereo_spread and ch == 1) else (0.997 if (stereo_spread and ch == 0) else 1.0)
        pad = 0.0
        for h_idx, f in enumerate(chord):
            pad += (0.14 / (h_idx + 1)) * math.sin(2.0 * math.pi * f * detune * t)

        # Subtle upper-mid hi-hat pulse on 8th notes
        half_pos = (t % (beat_sec * 0.5))
        hat_env = math.exp(-half_pos / 0.012)
        hat = 0.08 * hat_env * math.sin(2.0 * math.pi * (4200.0 + 137.0 * (i % 13)) * half_pos)

        return energy * (kick + pad + hat)

    return fn


def ababcb_fn(section_sec: float = 20.0, bpm: float = 120.0) -> Callable[[int, int, int], float]:
    """Synthetic A-B-A-B-C-B song (6 x 20s = 120s).

    Sections:
      0: A (0-20s)    quiet verse, A2/C#3/E3
      1: B (20-40s)   LOUD Chorus / Hook! C4/E4/G4 + rich harmonics + strong transients
      2: A (40-60s)   quiet verse
      3: B (60-80s)   LOUD Chorus / Hook!
      4: C (80-100s)  bridge, medium energy, D3/F#3/A3
      5: B (100-120s) LOUD Chorus / Hook!
    """
    beat_sec = 60.0 / bpm
    half_sec = beat_sec * 0.5

    def fn(i: int, ch: int, sr: int) -> float:
        t = i / sr
        sec_idx = int(t // section_sec)
        if sec_idx > 5:
            sec_idx = 5
        local_t = t - sec_idx * section_sec
        fade_in = min(1.0, local_t / 0.05)
        fade_out = min(1.0, (section_sec - local_t) / 0.05)
        env = fade_in * fade_out

        beat_pos = t % beat_sec
        half_pos = t % half_sec

        if sec_idx in (0, 2):  # Verse A (quiet, lower, sparse)
            pad = (
                0.10 * math.sin(2.0 * math.pi * 110.0 * t)
                + 0.08 * math.sin(2.0 * math.pi * 164.81 * t)
                + 0.06 * math.sin(2.0 * math.pi * 220.0 * t)
            )
            kick = 0.08 * math.exp(-beat_pos / 0.06) * math.sin(2.0 * math.pi * 70.0 * beat_pos)
            return env * (pad + kick)
        if sec_idx in (1, 3, 5):  # Hook B (loud, bright, repetitive, rhythmic)
            pan_det = 1.002 if ch == 1 else 0.998
            chord = (
                0.22 * math.sin(2.0 * math.pi * 261.63 * pan_det * t)
                + 0.20 * math.sin(2.0 * math.pi * 329.63 * t)
                + 0.20 * math.sin(2.0 * math.pi * 392.00 * pan_det * t)
                + 0.14 * math.sin(2.0 * math.pi * 523.25 * t)
                + 0.10 * math.sin(2.0 * math.pi * 783.99 * t)
            )
            kick = 0.28 * math.exp(-beat_pos / 0.05) * math.sin(2.0 * math.pi * 90.0 * beat_pos)
            hat = 0.16 * math.exp(-half_pos / 0.015) * math.sin(2.0 * math.pi * 3200.0 * half_pos)
            return env * max(-0.98, min(0.98, chord + kick + hat))
        # Bridge C (different harmony, medium energy)
        bridge = (
            0.16 * math.sin(2.0 * math.pi * 146.83 * t)
            + 0.14 * math.sin(2.0 * math.pi * 185.00 * t)
            + 0.12 * math.sin(2.0 * math.pi * 293.66 * t)
            + 0.06 * math.sin(2.0 * math.pi * 587.33 * t)
        )
        pulse = 0.10 * math.exp(-beat_pos / 0.08) * math.sin(2.0 * math.pi * 110.0 * beat_pos)
        return env * (bridge + pulse)

    return fn


def run_ffmpeg_encode(ffmpeg: str, src_wav: Path, dst: Path, extra_args: list[str]) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    cmd = [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-i", str(src_wav)] + extra_args + [str(dst)]
    subprocess.run(cmd, check=True)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Phase 0.5c synthetic audio fixtures.")
    parser.add_argument(
        "--out-dir",
        default=str(Path(__file__).resolve().parent.parent / "fixtures"),
        help="Output directory for generated fixtures.",
    )
    parser.add_argument("--ffmpeg", default=None, help="Path to ffmpeg executable.")
    args = parser.parse_args()

    out_dir = Path(args.out_dir).resolve()
    ffmpeg = find_ffmpeg(args.ffmpeg)
    tmp_dir = out_dir / "_tmp"
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_dir.mkdir(parents=True, exist_ok=True)

    manifest_items: list[dict] = []

    def record(name: str, category: str, fmt: str, sr: int | None, ch: int | None, dur: float | None, bit_depth: int | None = None, expect_error: bool = False, notes: str = "") -> None:
        p = out_dir / name
        manifest_items.append(
            {
                "name": name,
                "category": category,
                "format": fmt,
                "sample_rate_hz": sr,
                "channels": ch,
                "duration_sec": dur,
                "expected_bit_depth": bit_depth,
                "expect_error": expect_error,
                "size_bytes": p.stat().st_size,
                "sha256": sha256_file(p),
                "notes": notes,
            }
        )
        print(f"  created {name} ({p.stat().st_size:,} bytes)")

    print(f"Generating Phase 0.5c fixtures in {out_dir}")
    print(f"Using ffmpeg: {ffmpeg}")

    # 1. DSP ground-truth reference fixtures (WAV PCM 16-bit)
    amp_m20 = db_to_amp(-20.0)
    write_wav_pcm16(out_dir / "ref_1khz_m20_mono_48k.wav", 48000, 1, 5.0, sine_fn(1000.0, amp_m20))
    record("ref_1khz_m20_mono_48k.wav", "reference", "wav", 48000, 1, 5.0, 16, notes="1 kHz sine @ -20 dBFS peak (mono); expected ~ -23.01 LKFS")

    write_wav_pcm16(out_dir / "ref_1khz_m20_stereo_48k.wav", 48000, 2, 5.0, sine_fn(1000.0, amp_m20))
    record("ref_1khz_m20_stereo_48k.wav", "reference", "wav", 48000, 2, 5.0, 16, notes="1 kHz sine @ -20 dBFS peak (stereo dual-mono); expected ~ -20.00 LKFS")

    write_wav_pcm16(out_dir / "silence_10s_44k.wav", 44100, 2, 10.0, lambda i, c, sr: 0.0)
    record("silence_10s_44k.wav", "edge_case", "wav", 44100, 2, 10.0, 16, notes="Pure silence; LUFS gated out / sample peak 0")

    write_wav_pcm16(out_dir / "short_250ms_44k.wav", 44100, 1, 0.25, sine_fn(440.0, 0.5))
    record("short_250ms_44k.wav", "edge_case", "wav", 44100, 1, 0.25, 16, notes="Shorter than 400 ms BS.1770 gating block")

    # 2. Tempo / click tracks
    for bpm in (90, 120, 140):
        name = f"clicks_{bpm}bpm_30s.wav"
        write_wav_pcm16(out_dir / name, 22050, 1, 30.0, click_track_fn(float(bpm)))
        record(name, "dsp_truth", "wav", 22050, 1, 30.0, 16, notes=f"Synthetic {bpm} BPM click track")

    # 3. Synthetic song structure (A-B-A-B-C-B, 120 s)
    write_wav_pcm16(out_dir / "structure_ababcb_120s.wav", 22050, 2, 120.0, ababcb_fn(20.0, 120.0))
    record("structure_ababcb_120s.wav", "dsp_truth", "wav", 22050, 2, 120.0, 16, notes="A(0-20) B(20-40) A(40-60) B(60-80) C(80-100) B(100-120); B is hook")

    # 4. Short / medium / long music-like source masters for multi-codec benchmark
    src_short_44 = tmp_dir / "src_short_15s_44k_st.wav"
    write_wav_pcm16(src_short_44, 44100, 2, 15.0, music_like_fn(118.0, 130.81, 0.65))

    src_short_22_mono = out_dir / "short_15s_22k_mono.wav"
    write_wav_pcm16(src_short_22_mono, 22050, 1, 15.0, music_like_fn(100.0, 110.0, 0.6, stereo_spread=False))
    record("short_15s_22k_mono.wav", "bench_short", "wav", 22050, 1, 15.0, 16, notes="Short WAV mono 22.05 kHz")

    src_med_44 = out_dir / "medium_60s_44k_stereo.wav"
    write_wav_pcm16(src_med_44, 44100, 2, 60.0, music_like_fn(124.0, 146.83, 0.7))
    record("medium_60s_44k_stereo.wav", "bench_medium", "wav", 44100, 2, 60.0, 16, notes="Medium WAV stereo 44.1 kHz")

    src_med_48 = tmp_dir / "src_med_60s_48k_st.wav"
    write_wav_pcm16(src_med_48, 48000, 2, 60.0, music_like_fn(128.0, 164.81, 0.72))

    src_long_44 = tmp_dir / "src_long_240s_44k_st.wav"
    write_wav_pcm16(src_long_44, 44100, 2, 240.0, music_like_fn(122.0, 130.81, 0.68))

    # Encode compressed variants with FFmpeg
    run_ffmpeg_encode(ffmpeg, src_short_44, out_dir / "short_15s_44k_stereo.mp3", ["-c:a", "libmp3lame", "-b:a", "192k"])
    record("short_15s_44k_stereo.mp3", "bench_short", "mp3", 44100, 2, 15.0, None, notes="Short MP3 CBR 192 kbps")

    run_ffmpeg_encode(ffmpeg, src_short_44, out_dir / "short_15s_44k_stereo.m4a", ["-c:a", "aac", "-b:a", "192k"])
    record("short_15s_44k_stereo.m4a", "bench_short", "m4a", 44100, 2, 15.0, None, notes="Short AAC-LC M4A 192 kbps")

    run_ffmpeg_encode(ffmpeg, src_short_44, out_dir / "short_15s_44k_stereo.flac", ["-c:a", "flac", "-sample_fmt", "s16"])
    record("short_15s_44k_stereo.flac", "bench_short", "flac", 44100, 2, 15.0, 16, notes="Short FLAC 16-bit 44.1 kHz")

    run_ffmpeg_encode(ffmpeg, src_short_44, out_dir / "short_15s_44k_stereo.ogg", ["-c:a", "libvorbis", "-q:a", "5"])
    record("short_15s_44k_stereo.ogg", "bench_short", "ogg", 44100, 2, 15.0, None, notes="Short OGG Vorbis (Android support check)")

    # Medium 60s variants (used for chunk sweep, cold/warm, Dart vs Kotlin compare)
    run_ffmpeg_encode(ffmpeg, src_med_44, out_dir / "medium_60s_44k_stereo.mp3", ["-c:a", "libmp3lame", "-b:a", "192k"])
    record("medium_60s_44k_stereo.mp3", "bench_medium", "mp3", 44100, 2, 60.0, None, notes="Medium MP3 CBR 192 kbps")

    run_ffmpeg_encode(ffmpeg, src_med_48, out_dir / "medium_60s_48k_stereo.m4a", ["-c:a", "aac", "-b:a", "192k"])
    record("medium_60s_48k_stereo.m4a", "bench_medium", "m4a", 48000, 2, 60.0, None, notes="Medium AAC-LC M4A 48 kHz 192 kbps")

    run_ffmpeg_encode(ffmpeg, src_med_44, out_dir / "medium_60s_44k_stereo.flac", ["-c:a", "flac", "-sample_fmt", "s16"])
    record("medium_60s_44k_stereo.flac", "bench_medium", "flac", 44100, 2, 60.0, 16, notes="Medium FLAC 16-bit 44.1 kHz")

    # High-res 96 kHz 24-bit FLAC (short 15s to check high sample-rate & 24-bit/float PCM handling)
    run_ffmpeg_encode(
        ffmpeg,
        src_short_44,
        out_dir / "short_15s_96k_stereo_24bit.flac",
        ["-ar", "96000", "-c:a", "flac", "-sample_fmt", "s32"],
    )
    record("short_15s_96k_stereo_24bit.flac", "bench_hires", "flac", 96000, 2, 15.0, 24, notes="High-res 96 kHz FLAC (resampled from 44.1 kHz synthetic source)")

    # Long 240s (4-minute) variants for throughput, memory, and cancellation benchmarks
    run_ffmpeg_encode(ffmpeg, src_long_44, out_dir / "long_240s_44k_stereo.mp3", ["-c:a", "libmp3lame", "-b:a", "192k"])
    record("long_240s_44k_stereo.mp3", "bench_long", "mp3", 44100, 2, 240.0, None, notes="Long 4-min MP3 CBR 192 kbps")

    run_ffmpeg_encode(ffmpeg, src_long_44, out_dir / "long_240s_44k_stereo.m4a", ["-c:a", "aac", "-b:a", "192k"])
    record("long_240s_44k_stereo.m4a", "bench_long", "m4a", 44100, 2, 240.0, None, notes="Long 4-min AAC-LC M4A 192 kbps")

    run_ffmpeg_encode(ffmpeg, src_long_44, out_dir / "long_240s_44k_stereo.flac", ["-c:a", "flac", "-sample_fmt", "s16"])
    record("long_240s_44k_stereo.flac", "bench_long", "flac", 44100, 2, 240.0, 16, notes="Long 4-min FLAC 16-bit 44.1 kHz")

    # 5. Malformed & unsupported edge-case fixtures
    valid_mp3_bytes = (out_dir / "short_15s_44k_stereo.mp3").read_bytes()
    (out_dir / "corrupt_truncated.mp3").write_bytes(valid_mp3_bytes[: max(1024, len(valid_mp3_bytes) // 10)])
    record("corrupt_truncated.mp3", "error_case", "mp3", None, None, None, expect_error=False, notes="Truncated MP3 (~10% of valid file); verifies graceful EOS/error handling")

    (out_dir / "corrupt_garbage.mp3").write_bytes(bytes((i * 73 + 19) & 0xFF for i in range(4096)))
    record("corrupt_garbage.mp3", "error_case", "mp3", None, None, None, expect_error=True, notes="Deterministic non-audio garbage bytes with .mp3 extension")

    (out_dir / "empty_zero.wav").write_bytes(b"")
    record("empty_zero.wav", "error_case", "wav", None, None, None, expect_error=True, notes="Zero-byte file")

    (out_dir / "unsupported_fake.xyz").write_bytes(b"NOT_A_REAL_AUDIO_CONTAINER_SKIDDO_05C" * 32)
    record("unsupported_fake.xyz", "error_case", "xyz", None, None, None, expect_error=True, notes="Unsupported container extension and payload")

    # Clean temp masters
    shutil.rmtree(tmp_dir, ignore_errors=True)

    manifest = {
        "schema_version": 1,
        "generator": "scripts/generate_fixtures.py",
        "ffmpeg": ffmpeg,
        "total_files": len(manifest_items),
        "total_bytes": sum(item["size_bytes"] for item in manifest_items),
        "files": manifest_items,
    }
    (out_dir / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Done: {manifest['total_files']} files, {manifest['total_bytes'] / (1024*1024):.2f} MiB total.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
