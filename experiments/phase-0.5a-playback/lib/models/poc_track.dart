/// Metadata for a synthetic, non-copyrighted Phase 0.5a test audio fixture.
class PocTrack {
  const PocTrack({
    required this.id,
    required this.title,
    required this.format,
    required this.sampleRateHz,
    required this.expectedDuration,
    required this.fileName,
    this.isCorrupt = false,
    this.isMissing = false,
  });

  final String id;
  final String title;
  final String format;
  final int sampleRateHz;
  final Duration expectedDuration;
  final String fileName;
  final bool isCorrupt;
  final bool isMissing;

  String get assetPath => 'assets/audio/$fileName';
  bool get isNormalPlayable => !isCorrupt && !isMissing;
}

/// Ordered synthetic fixture catalog covering mixed formats, sample rates,
/// short-track edge case, corrupt bytes, missing file, and 4-minute soak track.
const List<PocTrack> kPocFixtures = [
  PocTrack(
    id: 't01_mp3_cbr',
    title: '01 · MP3 CBR 192k (44.1 kHz)',
    format: 'MP3-CBR',
    sampleRateHz: 44100,
    expectedDuration: Duration(seconds: 18),
    fileName: '01_mp3_cbr_44k.mp3',
  ),
  PocTrack(
    id: 't02_mp3_vbr',
    title: '02 · MP3 VBR q2 (44.1 kHz)',
    format: 'MP3-VBR',
    sampleRateHz: 44100,
    expectedDuration: Duration(seconds: 18),
    fileName: '02_mp3_vbr_44k.mp3',
  ),
  PocTrack(
    id: 't03_aac_48k',
    title: '03 · AAC-LC M4A (48 kHz)',
    format: 'AAC-M4A',
    sampleRateHz: 48000,
    expectedDuration: Duration(seconds: 18),
    fileName: '03_aac_lc_48k.m4a',
  ),
  PocTrack(
    id: 't04_flac_16b',
    title: '04 · FLAC 16-bit (44.1 kHz)',
    format: 'FLAC-16',
    sampleRateHz: 44100,
    expectedDuration: Duration(seconds: 18),
    fileName: '04_flac_16b_44k.flac',
  ),
  PocTrack(
    id: 't05_flac_24b_96k',
    title: '05 · FLAC 24-bit (96 kHz)',
    format: 'FLAC-24/96k',
    sampleRateHz: 96000,
    expectedDuration: Duration(seconds: 16),
    fileName: '05_flac_24b_96k.flac',
  ),
  PocTrack(
    id: 't06_wav_44k',
    title: '06 · WAV PCM 16-bit (44.1 kHz)',
    format: 'WAV',
    sampleRateHz: 44100,
    expectedDuration: Duration(seconds: 14),
    fileName: '06_wav_16b_44k.wav',
  ),
  PocTrack(
    id: 't07_short_10s',
    title: '07 · Short MP3 Edge (10 s)',
    format: 'MP3-SHORT',
    sampleRateHz: 44100,
    expectedDuration: Duration(seconds: 10),
    fileName: '07_short_10s.mp3',
  ),
  PocTrack(
    id: 't08_corrupt',
    title: '08 · Corrupt MP3 (Error Test)',
    format: 'CORRUPT',
    sampleRateHz: 0,
    expectedDuration: Duration.zero,
    fileName: '08_corrupt.mp3',
    isCorrupt: true,
  ),
  PocTrack(
    id: 't09_missing',
    title: '09 · Missing File (Error Test)',
    format: 'MISSING',
    sampleRateHz: 0,
    expectedDuration: Duration.zero,
    fileName: '09_does_not_exist.mp3',
    isMissing: true,
  ),
  PocTrack(
    id: 't10_long_4m',
    title: '10 · Long AAC 4m (48 kHz)',
    format: 'AAC-LONG',
    sampleRateHz: 48000,
    expectedDuration: Duration(minutes: 4),
    fileName: '09_long_4m.m4a',
  ),
];
