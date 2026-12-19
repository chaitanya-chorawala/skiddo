import 'package:flutter/services.dart';

class MediaPermissionStatus {
  const MediaPermissionStatus({
    required this.sdkInt,
    required this.requiredPermission,
    required this.granted,
    required this.shouldShowRationale,
    required this.status,
  });

  final int sdkInt;
  final String requiredPermission;
  final bool granted;
  final bool shouldShowRationale;
  final String status;

  factory MediaPermissionStatus.fromMap(Map<Object?, Object?> map) =>
      MediaPermissionStatus(
        sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
        requiredPermission: (map['requiredPermission'] as String?) ?? '',
        granted: (map['granted'] as bool?) ?? false,
        shouldShowRationale: (map['shouldShowRationale'] as bool?) ?? false,
        status: (map['status'] as String?) ?? 'unknown',
      );
}

class MediaStoreAudioItem {
  const MediaStoreAudioItem({
    required this.mediaStoreId,
    required this.uri,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.durationMs,
    required this.mimeType,
    required this.sizeBytes,
    required this.dateModifiedSec,
    required this.trackNumber,
    required this.year,
    required this.isMusic,
    required this.displayName,
    required this.relativePath,
  });

  final int mediaStoreId;
  final String uri;
  final String? title;
  final String? artist;
  final String? album;
  final int? albumId;
  final int durationMs;
  final String? mimeType;
  final int sizeBytes;
  final int dateModifiedSec;
  final int? trackNumber;
  final int? year;
  final bool isMusic;
  final String? displayName;
  final String? relativePath;

  factory MediaStoreAudioItem.fromMap(Map<Object?, Object?> map) =>
      MediaStoreAudioItem(
        mediaStoreId: (map['mediaStoreId'] as num).toInt(),
        uri: map['uri'] as String,
        title: map['title'] as String?,
        artist: map['artist'] as String?,
        album: map['album'] as String?,
        albumId: (map['albumId'] as num?)?.toInt(),
        durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
        mimeType: map['mimeType'] as String?,
        sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
        dateModifiedSec: (map['dateModifiedSec'] as num?)?.toInt() ?? 0,
        trackNumber: (map['trackNumber'] as num?)?.toInt(),
        year: (map['year'] as num?)?.toInt(),
        isMusic: (map['isMusic'] as bool?) ?? false,
        displayName: map['displayName'] as String?,
        relativePath: map['relativePath'] as String?,
      );
}

class MediaStorePageResult {
  const MediaStorePageResult({
    required this.items,
    required this.hasMore,
    required this.elapsedMs,
    required this.queryMode,
  });

  final List<MediaStoreAudioItem> items;
  final bool hasMore;
  final double elapsedMs;
  final String queryMode;
}

class Sha256Result {
  const Sha256Result({
    required this.sha256,
    required this.bytesRead,
    required this.elapsedMs,
    this.error,
  });

  final String? sha256;
  final int bytesRead;
  final double elapsedMs;
  final String? error;
}

class MediaStoreClient {
  static const MethodChannel _channel = MethodChannel('dev.skiddo.poc/mediastore');

  Future<MediaPermissionStatus> getPermissionStatus() async {
    final map = await _channel.invokeMapMethod<Object?, Object?>('getPermissionStatus');
    return MediaPermissionStatus.fromMap(map ?? const {});
  }

  Future<MediaPermissionStatus> requestPermission() async {
    final map = await _channel.invokeMapMethod<Object?, Object?>('requestPermission');
    return MediaPermissionStatus.fromMap(map ?? const {});
  }

  Future<MediaStorePageResult> queryAudioPage({
    int offset = 0,
    int limit = 100,
    int sinceDateModifiedSec = 0,
    int minDurationMs = 0,
    String? relativePathPrefix,
  }) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>('queryAudioPage', {
      'offset': offset,
      'limit': limit,
      'sinceDateModifiedSec': sinceDateModifiedSec,
      'minDurationMs': minDurationMs,
      'relativePathPrefix': relativePathPrefix,
    });
    final rawItems = (map?['items'] as List<Object?>?) ?? const [];
    final items = rawItems
        .cast<Map<Object?, Object?>>()
        .map(MediaStoreAudioItem.fromMap)
        .toList();
    return MediaStorePageResult(
      items: items,
      hasMore: (map?['hasMore'] as bool?) ?? false,
      elapsedMs: (map?['elapsedMs'] as num?)?.toDouble() ?? 0.0,
      queryMode: (map?['queryMode'] as String?) ?? 'unknown',
    );
  }

  Future<Map<String, Object?>> checkUriAccessible(String uri) async {
    final map = await _channel.invokeMapMethod<String, Object?>('checkUriAccessible', {
      'uri': uri,
    });
    return map ?? const {};
  }

  Future<Sha256Result> computeSha256(String uri) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>('computeSha256', {
      'uri': uri,
    });
    return Sha256Result(
      sha256: map?['sha256'] as String?,
      bytesRead: (map?['bytesRead'] as num?)?.toInt() ?? 0,
      elapsedMs: (map?['elapsedMs'] as num?)?.toDouble() ?? 0.0,
      error: map?['error'] as String?,
    );
  }

  Future<Map<String, Object?>> getRuntimeSnapshot() async {
    final map = await _channel.invokeMapMethod<String, Object?>('getRuntimeSnapshot');
    return map ?? const {};
  }
}
