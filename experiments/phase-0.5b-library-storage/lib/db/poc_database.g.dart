// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'poc_database.dart';

// ignore_for_file: type=lint
class $TracksTable extends Tracks with TableInfo<$TracksTable, Track> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TracksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _artistMeta = const VerificationMeta('artist');
  @override
  late final GeneratedColumn<String> artist = GeneratedColumn<String>(
    'artist',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _albumMeta = const VerificationMeta('album');
  @override
  late final GeneratedColumn<String> album = GeneratedColumn<String>(
    'album',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _trackNumberMeta = const VerificationMeta(
    'trackNumber',
  );
  @override
  late final GeneratedColumn<int> trackNumber = GeneratedColumn<int>(
    'track_number',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _yearMeta = const VerificationMeta('year');
  @override
  late final GeneratedColumn<int> year = GeneratedColumn<int>(
    'year',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _normalizedCandidateKeyMeta =
      const VerificationMeta('normalizedCandidateKey');
  @override
  late final GeneratedColumn<String> normalizedCandidateKey =
      GeneratedColumn<String>(
        'normalized_candidate_key',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _availabilityStatusMeta =
      const VerificationMeta('availabilityStatus');
  @override
  late final GeneratedColumn<String> availabilityStatus =
      GeneratedColumn<String>(
        'availability_status',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('available'),
      );
  static const VerificationMeta _hashStatusMeta = const VerificationMeta(
    'hashStatus',
  );
  @override
  late final GeneratedColumn<String> hashStatus = GeneratedColumn<String>(
    'hash_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _contentSha256Meta = const VerificationMeta(
    'contentSha256',
  );
  @override
  late final GeneratedColumn<String> contentSha256 = GeneratedColumn<String>(
    'content_sha256',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hashErrorMeta = const VerificationMeta(
    'hashError',
  );
  @override
  late final GeneratedColumn<String> hashError = GeneratedColumn<String>(
    'hash_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    artist,
    album,
    durationMs,
    trackNumber,
    year,
    normalizedCandidateKey,
    availabilityStatus,
    hashStatus,
    contentSha256,
    hashError,
    createdAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tracks';
  @override
  VerificationContext validateIntegrity(
    Insertable<Track> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('artist')) {
      context.handle(
        _artistMeta,
        artist.isAcceptableOrUnknown(data['artist']!, _artistMeta),
      );
    }
    if (data.containsKey('album')) {
      context.handle(
        _albumMeta,
        album.isAcceptableOrUnknown(data['album']!, _albumMeta),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('track_number')) {
      context.handle(
        _trackNumberMeta,
        trackNumber.isAcceptableOrUnknown(
          data['track_number']!,
          _trackNumberMeta,
        ),
      );
    }
    if (data.containsKey('year')) {
      context.handle(
        _yearMeta,
        year.isAcceptableOrUnknown(data['year']!, _yearMeta),
      );
    }
    if (data.containsKey('normalized_candidate_key')) {
      context.handle(
        _normalizedCandidateKeyMeta,
        normalizedCandidateKey.isAcceptableOrUnknown(
          data['normalized_candidate_key']!,
          _normalizedCandidateKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_normalizedCandidateKeyMeta);
    }
    if (data.containsKey('availability_status')) {
      context.handle(
        _availabilityStatusMeta,
        availabilityStatus.isAcceptableOrUnknown(
          data['availability_status']!,
          _availabilityStatusMeta,
        ),
      );
    }
    if (data.containsKey('hash_status')) {
      context.handle(
        _hashStatusMeta,
        hashStatus.isAcceptableOrUnknown(data['hash_status']!, _hashStatusMeta),
      );
    }
    if (data.containsKey('content_sha256')) {
      context.handle(
        _contentSha256Meta,
        contentSha256.isAcceptableOrUnknown(
          data['content_sha256']!,
          _contentSha256Meta,
        ),
      );
    }
    if (data.containsKey('hash_error')) {
      context.handle(
        _hashErrorMeta,
        hashError.isAcceptableOrUnknown(data['hash_error']!, _hashErrorMeta),
      );
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Track map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Track(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      artist: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}artist'],
      ),
      album: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album'],
      ),
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      trackNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}track_number'],
      ),
      year: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}year'],
      ),
      normalizedCandidateKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}normalized_candidate_key'],
      )!,
      availabilityStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}availability_status'],
      )!,
      hashStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hash_status'],
      )!,
      contentSha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_sha256'],
      ),
      hashError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hash_error'],
      ),
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $TracksTable createAlias(String alias) {
    return $TracksTable(attachedDatabase, alias);
  }
}

class Track extends DataClass implements Insertable<Track> {
  final String id;
  final String title;
  final String? artist;
  final String? album;
  final int durationMs;
  final int? trackNumber;
  final int? year;

  /// Weak heuristic key ONLY (`normalized(title)|normalized(artist)`).
  /// Never treated as proof that two files contain identical audio.
  final String normalizedCandidateKey;

  /// `available` | `missing` | `inaccessible`
  final String availabilityStatus;

  /// `pending` | `verified` | `error`
  final String hashStatus;
  final String? contentSha256;

  /// Added in schema v2 (migration test).
  final String? hashError;
  final int createdAtMs;
  final int updatedAtMs;
  const Track({
    required this.id,
    required this.title,
    this.artist,
    this.album,
    required this.durationMs,
    this.trackNumber,
    this.year,
    required this.normalizedCandidateKey,
    required this.availabilityStatus,
    required this.hashStatus,
    this.contentSha256,
    this.hashError,
    required this.createdAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || artist != null) {
      map['artist'] = Variable<String>(artist);
    }
    if (!nullToAbsent || album != null) {
      map['album'] = Variable<String>(album);
    }
    map['duration_ms'] = Variable<int>(durationMs);
    if (!nullToAbsent || trackNumber != null) {
      map['track_number'] = Variable<int>(trackNumber);
    }
    if (!nullToAbsent || year != null) {
      map['year'] = Variable<int>(year);
    }
    map['normalized_candidate_key'] = Variable<String>(normalizedCandidateKey);
    map['availability_status'] = Variable<String>(availabilityStatus);
    map['hash_status'] = Variable<String>(hashStatus);
    if (!nullToAbsent || contentSha256 != null) {
      map['content_sha256'] = Variable<String>(contentSha256);
    }
    if (!nullToAbsent || hashError != null) {
      map['hash_error'] = Variable<String>(hashError);
    }
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  TracksCompanion toCompanion(bool nullToAbsent) {
    return TracksCompanion(
      id: Value(id),
      title: Value(title),
      artist: artist == null && nullToAbsent
          ? const Value.absent()
          : Value(artist),
      album: album == null && nullToAbsent
          ? const Value.absent()
          : Value(album),
      durationMs: Value(durationMs),
      trackNumber: trackNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(trackNumber),
      year: year == null && nullToAbsent ? const Value.absent() : Value(year),
      normalizedCandidateKey: Value(normalizedCandidateKey),
      availabilityStatus: Value(availabilityStatus),
      hashStatus: Value(hashStatus),
      contentSha256: contentSha256 == null && nullToAbsent
          ? const Value.absent()
          : Value(contentSha256),
      hashError: hashError == null && nullToAbsent
          ? const Value.absent()
          : Value(hashError),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory Track.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Track(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      artist: serializer.fromJson<String?>(json['artist']),
      album: serializer.fromJson<String?>(json['album']),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      trackNumber: serializer.fromJson<int?>(json['trackNumber']),
      year: serializer.fromJson<int?>(json['year']),
      normalizedCandidateKey: serializer.fromJson<String>(
        json['normalizedCandidateKey'],
      ),
      availabilityStatus: serializer.fromJson<String>(
        json['availabilityStatus'],
      ),
      hashStatus: serializer.fromJson<String>(json['hashStatus']),
      contentSha256: serializer.fromJson<String?>(json['contentSha256']),
      hashError: serializer.fromJson<String?>(json['hashError']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'artist': serializer.toJson<String?>(artist),
      'album': serializer.toJson<String?>(album),
      'durationMs': serializer.toJson<int>(durationMs),
      'trackNumber': serializer.toJson<int?>(trackNumber),
      'year': serializer.toJson<int?>(year),
      'normalizedCandidateKey': serializer.toJson<String>(
        normalizedCandidateKey,
      ),
      'availabilityStatus': serializer.toJson<String>(availabilityStatus),
      'hashStatus': serializer.toJson<String>(hashStatus),
      'contentSha256': serializer.toJson<String?>(contentSha256),
      'hashError': serializer.toJson<String?>(hashError),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  Track copyWith({
    String? id,
    String? title,
    Value<String?> artist = const Value.absent(),
    Value<String?> album = const Value.absent(),
    int? durationMs,
    Value<int?> trackNumber = const Value.absent(),
    Value<int?> year = const Value.absent(),
    String? normalizedCandidateKey,
    String? availabilityStatus,
    String? hashStatus,
    Value<String?> contentSha256 = const Value.absent(),
    Value<String?> hashError = const Value.absent(),
    int? createdAtMs,
    int? updatedAtMs,
  }) => Track(
    id: id ?? this.id,
    title: title ?? this.title,
    artist: artist.present ? artist.value : this.artist,
    album: album.present ? album.value : this.album,
    durationMs: durationMs ?? this.durationMs,
    trackNumber: trackNumber.present ? trackNumber.value : this.trackNumber,
    year: year.present ? year.value : this.year,
    normalizedCandidateKey:
        normalizedCandidateKey ?? this.normalizedCandidateKey,
    availabilityStatus: availabilityStatus ?? this.availabilityStatus,
    hashStatus: hashStatus ?? this.hashStatus,
    contentSha256: contentSha256.present
        ? contentSha256.value
        : this.contentSha256,
    hashError: hashError.present ? hashError.value : this.hashError,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  Track copyWithCompanion(TracksCompanion data) {
    return Track(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      artist: data.artist.present ? data.artist.value : this.artist,
      album: data.album.present ? data.album.value : this.album,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      trackNumber: data.trackNumber.present
          ? data.trackNumber.value
          : this.trackNumber,
      year: data.year.present ? data.year.value : this.year,
      normalizedCandidateKey: data.normalizedCandidateKey.present
          ? data.normalizedCandidateKey.value
          : this.normalizedCandidateKey,
      availabilityStatus: data.availabilityStatus.present
          ? data.availabilityStatus.value
          : this.availabilityStatus,
      hashStatus: data.hashStatus.present
          ? data.hashStatus.value
          : this.hashStatus,
      contentSha256: data.contentSha256.present
          ? data.contentSha256.value
          : this.contentSha256,
      hashError: data.hashError.present ? data.hashError.value : this.hashError,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Track(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('durationMs: $durationMs, ')
          ..write('trackNumber: $trackNumber, ')
          ..write('year: $year, ')
          ..write('normalizedCandidateKey: $normalizedCandidateKey, ')
          ..write('availabilityStatus: $availabilityStatus, ')
          ..write('hashStatus: $hashStatus, ')
          ..write('contentSha256: $contentSha256, ')
          ..write('hashError: $hashError, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    artist,
    album,
    durationMs,
    trackNumber,
    year,
    normalizedCandidateKey,
    availabilityStatus,
    hashStatus,
    contentSha256,
    hashError,
    createdAtMs,
    updatedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Track &&
          other.id == this.id &&
          other.title == this.title &&
          other.artist == this.artist &&
          other.album == this.album &&
          other.durationMs == this.durationMs &&
          other.trackNumber == this.trackNumber &&
          other.year == this.year &&
          other.normalizedCandidateKey == this.normalizedCandidateKey &&
          other.availabilityStatus == this.availabilityStatus &&
          other.hashStatus == this.hashStatus &&
          other.contentSha256 == this.contentSha256 &&
          other.hashError == this.hashError &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class TracksCompanion extends UpdateCompanion<Track> {
  final Value<String> id;
  final Value<String> title;
  final Value<String?> artist;
  final Value<String?> album;
  final Value<int> durationMs;
  final Value<int?> trackNumber;
  final Value<int?> year;
  final Value<String> normalizedCandidateKey;
  final Value<String> availabilityStatus;
  final Value<String> hashStatus;
  final Value<String?> contentSha256;
  final Value<String?> hashError;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  final Value<int> rowid;
  const TracksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.artist = const Value.absent(),
    this.album = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.trackNumber = const Value.absent(),
    this.year = const Value.absent(),
    this.normalizedCandidateKey = const Value.absent(),
    this.availabilityStatus = const Value.absent(),
    this.hashStatus = const Value.absent(),
    this.contentSha256 = const Value.absent(),
    this.hashError = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TracksCompanion.insert({
    required String id,
    required String title,
    this.artist = const Value.absent(),
    this.album = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.trackNumber = const Value.absent(),
    this.year = const Value.absent(),
    required String normalizedCandidateKey,
    this.availabilityStatus = const Value.absent(),
    this.hashStatus = const Value.absent(),
    this.contentSha256 = const Value.absent(),
    this.hashError = const Value.absent(),
    required int createdAtMs,
    required int updatedAtMs,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       normalizedCandidateKey = Value(normalizedCandidateKey),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<Track> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? artist,
    Expression<String>? album,
    Expression<int>? durationMs,
    Expression<int>? trackNumber,
    Expression<int>? year,
    Expression<String>? normalizedCandidateKey,
    Expression<String>? availabilityStatus,
    Expression<String>? hashStatus,
    Expression<String>? contentSha256,
    Expression<String>? hashError,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (artist != null) 'artist': artist,
      if (album != null) 'album': album,
      if (durationMs != null) 'duration_ms': durationMs,
      if (trackNumber != null) 'track_number': trackNumber,
      if (year != null) 'year': year,
      if (normalizedCandidateKey != null)
        'normalized_candidate_key': normalizedCandidateKey,
      if (availabilityStatus != null) 'availability_status': availabilityStatus,
      if (hashStatus != null) 'hash_status': hashStatus,
      if (contentSha256 != null) 'content_sha256': contentSha256,
      if (hashError != null) 'hash_error': hashError,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TracksCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String?>? artist,
    Value<String?>? album,
    Value<int>? durationMs,
    Value<int?>? trackNumber,
    Value<int?>? year,
    Value<String>? normalizedCandidateKey,
    Value<String>? availabilityStatus,
    Value<String>? hashStatus,
    Value<String?>? contentSha256,
    Value<String?>? hashError,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
    Value<int>? rowid,
  }) {
    return TracksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      trackNumber: trackNumber ?? this.trackNumber,
      year: year ?? this.year,
      normalizedCandidateKey:
          normalizedCandidateKey ?? this.normalizedCandidateKey,
      availabilityStatus: availabilityStatus ?? this.availabilityStatus,
      hashStatus: hashStatus ?? this.hashStatus,
      contentSha256: contentSha256 ?? this.contentSha256,
      hashError: hashError ?? this.hashError,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (artist.present) {
      map['artist'] = Variable<String>(artist.value);
    }
    if (album.present) {
      map['album'] = Variable<String>(album.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (trackNumber.present) {
      map['track_number'] = Variable<int>(trackNumber.value);
    }
    if (year.present) {
      map['year'] = Variable<int>(year.value);
    }
    if (normalizedCandidateKey.present) {
      map['normalized_candidate_key'] = Variable<String>(
        normalizedCandidateKey.value,
      );
    }
    if (availabilityStatus.present) {
      map['availability_status'] = Variable<String>(availabilityStatus.value);
    }
    if (hashStatus.present) {
      map['hash_status'] = Variable<String>(hashStatus.value);
    }
    if (contentSha256.present) {
      map['content_sha256'] = Variable<String>(contentSha256.value);
    }
    if (hashError.present) {
      map['hash_error'] = Variable<String>(hashError.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TracksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('album: $album, ')
          ..write('durationMs: $durationMs, ')
          ..write('trackNumber: $trackNumber, ')
          ..write('year: $year, ')
          ..write('normalizedCandidateKey: $normalizedCandidateKey, ')
          ..write('availabilityStatus: $availabilityStatus, ')
          ..write('hashStatus: $hashStatus, ')
          ..write('contentSha256: $contentSha256, ')
          ..write('hashError: $hashError, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $FileReferencesTable extends FileReferences
    with TableInfo<$FileReferencesTable, FileReference> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FileReferencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _trackIdMeta = const VerificationMeta(
    'trackId',
  );
  @override
  late final GeneratedColumn<String> trackId = GeneratedColumn<String>(
    'track_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tracks (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _uriMeta = const VerificationMeta('uri');
  @override
  late final GeneratedColumn<String> uri = GeneratedColumn<String>(
    'uri',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _mediaStoreIdMeta = const VerificationMeta(
    'mediaStoreId',
  );
  @override
  late final GeneratedColumn<int> mediaStoreId = GeneratedColumn<int>(
    'media_store_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mimeTypeMeta = const VerificationMeta(
    'mimeType',
  );
  @override
  late final GeneratedColumn<String> mimeType = GeneratedColumn<String>(
    'mime_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fileSizeBytesMeta = const VerificationMeta(
    'fileSizeBytes',
  );
  @override
  late final GeneratedColumn<int> fileSizeBytes = GeneratedColumn<int>(
    'file_size_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _dateModifiedSecMeta = const VerificationMeta(
    'dateModifiedSec',
  );
  @override
  late final GeneratedColumn<int> dateModifiedSec = GeneratedColumn<int>(
    'date_modified_sec',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _relativePathMeta = const VerificationMeta(
    'relativePath',
  );
  @override
  late final GeneratedColumn<String> relativePath = GeneratedColumn<String>(
    'relative_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeenScanIdMeta = const VerificationMeta(
    'lastSeenScanId',
  );
  @override
  late final GeneratedColumn<String> lastSeenScanId = GeneratedColumn<String>(
    'last_seen_scan_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    trackId,
    uri,
    mediaStoreId,
    mimeType,
    fileSizeBytes,
    dateModifiedSec,
    relativePath,
    lastSeenScanId,
    isActive,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'file_references';
  @override
  VerificationContext validateIntegrity(
    Insertable<FileReference> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('track_id')) {
      context.handle(
        _trackIdMeta,
        trackId.isAcceptableOrUnknown(data['track_id']!, _trackIdMeta),
      );
    } else if (isInserting) {
      context.missing(_trackIdMeta);
    }
    if (data.containsKey('uri')) {
      context.handle(
        _uriMeta,
        uri.isAcceptableOrUnknown(data['uri']!, _uriMeta),
      );
    } else if (isInserting) {
      context.missing(_uriMeta);
    }
    if (data.containsKey('media_store_id')) {
      context.handle(
        _mediaStoreIdMeta,
        mediaStoreId.isAcceptableOrUnknown(
          data['media_store_id']!,
          _mediaStoreIdMeta,
        ),
      );
    }
    if (data.containsKey('mime_type')) {
      context.handle(
        _mimeTypeMeta,
        mimeType.isAcceptableOrUnknown(data['mime_type']!, _mimeTypeMeta),
      );
    }
    if (data.containsKey('file_size_bytes')) {
      context.handle(
        _fileSizeBytesMeta,
        fileSizeBytes.isAcceptableOrUnknown(
          data['file_size_bytes']!,
          _fileSizeBytesMeta,
        ),
      );
    }
    if (data.containsKey('date_modified_sec')) {
      context.handle(
        _dateModifiedSecMeta,
        dateModifiedSec.isAcceptableOrUnknown(
          data['date_modified_sec']!,
          _dateModifiedSecMeta,
        ),
      );
    }
    if (data.containsKey('relative_path')) {
      context.handle(
        _relativePathMeta,
        relativePath.isAcceptableOrUnknown(
          data['relative_path']!,
          _relativePathMeta,
        ),
      );
    }
    if (data.containsKey('last_seen_scan_id')) {
      context.handle(
        _lastSeenScanIdMeta,
        lastSeenScanId.isAcceptableOrUnknown(
          data['last_seen_scan_id']!,
          _lastSeenScanIdMeta,
        ),
      );
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FileReference map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FileReference(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      trackId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}track_id'],
      )!,
      uri: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uri'],
      )!,
      mediaStoreId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_store_id'],
      ),
      mimeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime_type'],
      ),
      fileSizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}file_size_bytes'],
      )!,
      dateModifiedSec: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}date_modified_sec'],
      )!,
      relativePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}relative_path'],
      ),
      lastSeenScanId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seen_scan_id'],
      ),
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
    );
  }

  @override
  $FileReferencesTable createAlias(String alias) {
    return $FileReferencesTable(attachedDatabase, alias);
  }
}

class FileReference extends DataClass implements Insertable<FileReference> {
  final String id;
  final String trackId;
  final String uri;
  final int? mediaStoreId;
  final String? mimeType;
  final int fileSizeBytes;

  /// Android MediaStore DATE_MODIFIED is stored in seconds (not ms).
  final int dateModifiedSec;
  final String? relativePath;
  final String? lastSeenScanId;
  final bool isActive;
  const FileReference({
    required this.id,
    required this.trackId,
    required this.uri,
    this.mediaStoreId,
    this.mimeType,
    required this.fileSizeBytes,
    required this.dateModifiedSec,
    this.relativePath,
    this.lastSeenScanId,
    required this.isActive,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['track_id'] = Variable<String>(trackId);
    map['uri'] = Variable<String>(uri);
    if (!nullToAbsent || mediaStoreId != null) {
      map['media_store_id'] = Variable<int>(mediaStoreId);
    }
    if (!nullToAbsent || mimeType != null) {
      map['mime_type'] = Variable<String>(mimeType);
    }
    map['file_size_bytes'] = Variable<int>(fileSizeBytes);
    map['date_modified_sec'] = Variable<int>(dateModifiedSec);
    if (!nullToAbsent || relativePath != null) {
      map['relative_path'] = Variable<String>(relativePath);
    }
    if (!nullToAbsent || lastSeenScanId != null) {
      map['last_seen_scan_id'] = Variable<String>(lastSeenScanId);
    }
    map['is_active'] = Variable<bool>(isActive);
    return map;
  }

  FileReferencesCompanion toCompanion(bool nullToAbsent) {
    return FileReferencesCompanion(
      id: Value(id),
      trackId: Value(trackId),
      uri: Value(uri),
      mediaStoreId: mediaStoreId == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaStoreId),
      mimeType: mimeType == null && nullToAbsent
          ? const Value.absent()
          : Value(mimeType),
      fileSizeBytes: Value(fileSizeBytes),
      dateModifiedSec: Value(dateModifiedSec),
      relativePath: relativePath == null && nullToAbsent
          ? const Value.absent()
          : Value(relativePath),
      lastSeenScanId: lastSeenScanId == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSeenScanId),
      isActive: Value(isActive),
    );
  }

  factory FileReference.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FileReference(
      id: serializer.fromJson<String>(json['id']),
      trackId: serializer.fromJson<String>(json['trackId']),
      uri: serializer.fromJson<String>(json['uri']),
      mediaStoreId: serializer.fromJson<int?>(json['mediaStoreId']),
      mimeType: serializer.fromJson<String?>(json['mimeType']),
      fileSizeBytes: serializer.fromJson<int>(json['fileSizeBytes']),
      dateModifiedSec: serializer.fromJson<int>(json['dateModifiedSec']),
      relativePath: serializer.fromJson<String?>(json['relativePath']),
      lastSeenScanId: serializer.fromJson<String?>(json['lastSeenScanId']),
      isActive: serializer.fromJson<bool>(json['isActive']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'trackId': serializer.toJson<String>(trackId),
      'uri': serializer.toJson<String>(uri),
      'mediaStoreId': serializer.toJson<int?>(mediaStoreId),
      'mimeType': serializer.toJson<String?>(mimeType),
      'fileSizeBytes': serializer.toJson<int>(fileSizeBytes),
      'dateModifiedSec': serializer.toJson<int>(dateModifiedSec),
      'relativePath': serializer.toJson<String?>(relativePath),
      'lastSeenScanId': serializer.toJson<String?>(lastSeenScanId),
      'isActive': serializer.toJson<bool>(isActive),
    };
  }

  FileReference copyWith({
    String? id,
    String? trackId,
    String? uri,
    Value<int?> mediaStoreId = const Value.absent(),
    Value<String?> mimeType = const Value.absent(),
    int? fileSizeBytes,
    int? dateModifiedSec,
    Value<String?> relativePath = const Value.absent(),
    Value<String?> lastSeenScanId = const Value.absent(),
    bool? isActive,
  }) => FileReference(
    id: id ?? this.id,
    trackId: trackId ?? this.trackId,
    uri: uri ?? this.uri,
    mediaStoreId: mediaStoreId.present ? mediaStoreId.value : this.mediaStoreId,
    mimeType: mimeType.present ? mimeType.value : this.mimeType,
    fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
    dateModifiedSec: dateModifiedSec ?? this.dateModifiedSec,
    relativePath: relativePath.present ? relativePath.value : this.relativePath,
    lastSeenScanId: lastSeenScanId.present
        ? lastSeenScanId.value
        : this.lastSeenScanId,
    isActive: isActive ?? this.isActive,
  );
  FileReference copyWithCompanion(FileReferencesCompanion data) {
    return FileReference(
      id: data.id.present ? data.id.value : this.id,
      trackId: data.trackId.present ? data.trackId.value : this.trackId,
      uri: data.uri.present ? data.uri.value : this.uri,
      mediaStoreId: data.mediaStoreId.present
          ? data.mediaStoreId.value
          : this.mediaStoreId,
      mimeType: data.mimeType.present ? data.mimeType.value : this.mimeType,
      fileSizeBytes: data.fileSizeBytes.present
          ? data.fileSizeBytes.value
          : this.fileSizeBytes,
      dateModifiedSec: data.dateModifiedSec.present
          ? data.dateModifiedSec.value
          : this.dateModifiedSec,
      relativePath: data.relativePath.present
          ? data.relativePath.value
          : this.relativePath,
      lastSeenScanId: data.lastSeenScanId.present
          ? data.lastSeenScanId.value
          : this.lastSeenScanId,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FileReference(')
          ..write('id: $id, ')
          ..write('trackId: $trackId, ')
          ..write('uri: $uri, ')
          ..write('mediaStoreId: $mediaStoreId, ')
          ..write('mimeType: $mimeType, ')
          ..write('fileSizeBytes: $fileSizeBytes, ')
          ..write('dateModifiedSec: $dateModifiedSec, ')
          ..write('relativePath: $relativePath, ')
          ..write('lastSeenScanId: $lastSeenScanId, ')
          ..write('isActive: $isActive')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    trackId,
    uri,
    mediaStoreId,
    mimeType,
    fileSizeBytes,
    dateModifiedSec,
    relativePath,
    lastSeenScanId,
    isActive,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FileReference &&
          other.id == this.id &&
          other.trackId == this.trackId &&
          other.uri == this.uri &&
          other.mediaStoreId == this.mediaStoreId &&
          other.mimeType == this.mimeType &&
          other.fileSizeBytes == this.fileSizeBytes &&
          other.dateModifiedSec == this.dateModifiedSec &&
          other.relativePath == this.relativePath &&
          other.lastSeenScanId == this.lastSeenScanId &&
          other.isActive == this.isActive);
}

class FileReferencesCompanion extends UpdateCompanion<FileReference> {
  final Value<String> id;
  final Value<String> trackId;
  final Value<String> uri;
  final Value<int?> mediaStoreId;
  final Value<String?> mimeType;
  final Value<int> fileSizeBytes;
  final Value<int> dateModifiedSec;
  final Value<String?> relativePath;
  final Value<String?> lastSeenScanId;
  final Value<bool> isActive;
  final Value<int> rowid;
  const FileReferencesCompanion({
    this.id = const Value.absent(),
    this.trackId = const Value.absent(),
    this.uri = const Value.absent(),
    this.mediaStoreId = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.fileSizeBytes = const Value.absent(),
    this.dateModifiedSec = const Value.absent(),
    this.relativePath = const Value.absent(),
    this.lastSeenScanId = const Value.absent(),
    this.isActive = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FileReferencesCompanion.insert({
    required String id,
    required String trackId,
    required String uri,
    this.mediaStoreId = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.fileSizeBytes = const Value.absent(),
    this.dateModifiedSec = const Value.absent(),
    this.relativePath = const Value.absent(),
    this.lastSeenScanId = const Value.absent(),
    this.isActive = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       trackId = Value(trackId),
       uri = Value(uri);
  static Insertable<FileReference> custom({
    Expression<String>? id,
    Expression<String>? trackId,
    Expression<String>? uri,
    Expression<int>? mediaStoreId,
    Expression<String>? mimeType,
    Expression<int>? fileSizeBytes,
    Expression<int>? dateModifiedSec,
    Expression<String>? relativePath,
    Expression<String>? lastSeenScanId,
    Expression<bool>? isActive,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (trackId != null) 'track_id': trackId,
      if (uri != null) 'uri': uri,
      if (mediaStoreId != null) 'media_store_id': mediaStoreId,
      if (mimeType != null) 'mime_type': mimeType,
      if (fileSizeBytes != null) 'file_size_bytes': fileSizeBytes,
      if (dateModifiedSec != null) 'date_modified_sec': dateModifiedSec,
      if (relativePath != null) 'relative_path': relativePath,
      if (lastSeenScanId != null) 'last_seen_scan_id': lastSeenScanId,
      if (isActive != null) 'is_active': isActive,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FileReferencesCompanion copyWith({
    Value<String>? id,
    Value<String>? trackId,
    Value<String>? uri,
    Value<int?>? mediaStoreId,
    Value<String?>? mimeType,
    Value<int>? fileSizeBytes,
    Value<int>? dateModifiedSec,
    Value<String?>? relativePath,
    Value<String?>? lastSeenScanId,
    Value<bool>? isActive,
    Value<int>? rowid,
  }) {
    return FileReferencesCompanion(
      id: id ?? this.id,
      trackId: trackId ?? this.trackId,
      uri: uri ?? this.uri,
      mediaStoreId: mediaStoreId ?? this.mediaStoreId,
      mimeType: mimeType ?? this.mimeType,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      dateModifiedSec: dateModifiedSec ?? this.dateModifiedSec,
      relativePath: relativePath ?? this.relativePath,
      lastSeenScanId: lastSeenScanId ?? this.lastSeenScanId,
      isActive: isActive ?? this.isActive,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (trackId.present) {
      map['track_id'] = Variable<String>(trackId.value);
    }
    if (uri.present) {
      map['uri'] = Variable<String>(uri.value);
    }
    if (mediaStoreId.present) {
      map['media_store_id'] = Variable<int>(mediaStoreId.value);
    }
    if (mimeType.present) {
      map['mime_type'] = Variable<String>(mimeType.value);
    }
    if (fileSizeBytes.present) {
      map['file_size_bytes'] = Variable<int>(fileSizeBytes.value);
    }
    if (dateModifiedSec.present) {
      map['date_modified_sec'] = Variable<int>(dateModifiedSec.value);
    }
    if (relativePath.present) {
      map['relative_path'] = Variable<String>(relativePath.value);
    }
    if (lastSeenScanId.present) {
      map['last_seen_scan_id'] = Variable<String>(lastSeenScanId.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FileReferencesCompanion(')
          ..write('id: $id, ')
          ..write('trackId: $trackId, ')
          ..write('uri: $uri, ')
          ..write('mediaStoreId: $mediaStoreId, ')
          ..write('mimeType: $mimeType, ')
          ..write('fileSizeBytes: $fileSizeBytes, ')
          ..write('dateModifiedSec: $dateModifiedSec, ')
          ..write('relativePath: $relativePath, ')
          ..write('lastSeenScanId: $lastSeenScanId, ')
          ..write('isActive: $isActive, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ScanStateTable extends ScanState
    with TableInfo<$ScanStateTable, ScanStateData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScanStateTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastScanIdMeta = const VerificationMeta(
    'lastScanId',
  );
  @override
  late final GeneratedColumn<String> lastScanId = GeneratedColumn<String>(
    'last_scan_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastScanStartedAtMsMeta =
      const VerificationMeta('lastScanStartedAtMs');
  @override
  late final GeneratedColumn<int> lastScanStartedAtMs = GeneratedColumn<int>(
    'last_scan_started_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastScanCompletedAtMsMeta =
      const VerificationMeta('lastScanCompletedAtMs');
  @override
  late final GeneratedColumn<int> lastScanCompletedAtMs = GeneratedColumn<int>(
    'last_scan_completed_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastMaxDateModifiedSecMeta =
      const VerificationMeta('lastMaxDateModifiedSec');
  @override
  late final GeneratedColumn<int> lastMaxDateModifiedSec = GeneratedColumn<int>(
    'last_max_date_modified_sec',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _totalTracksIndexedMeta =
      const VerificationMeta('totalTracksIndexed');
  @override
  late final GeneratedColumn<int> totalTracksIndexed = GeneratedColumn<int>(
    'total_tracks_indexed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    lastScanId,
    lastScanStartedAtMs,
    lastScanCompletedAtMs,
    lastMaxDateModifiedSec,
    totalTracksIndexed,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scan_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScanStateData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_scan_id')) {
      context.handle(
        _lastScanIdMeta,
        lastScanId.isAcceptableOrUnknown(
          data['last_scan_id']!,
          _lastScanIdMeta,
        ),
      );
    }
    if (data.containsKey('last_scan_started_at_ms')) {
      context.handle(
        _lastScanStartedAtMsMeta,
        lastScanStartedAtMs.isAcceptableOrUnknown(
          data['last_scan_started_at_ms']!,
          _lastScanStartedAtMsMeta,
        ),
      );
    }
    if (data.containsKey('last_scan_completed_at_ms')) {
      context.handle(
        _lastScanCompletedAtMsMeta,
        lastScanCompletedAtMs.isAcceptableOrUnknown(
          data['last_scan_completed_at_ms']!,
          _lastScanCompletedAtMsMeta,
        ),
      );
    }
    if (data.containsKey('last_max_date_modified_sec')) {
      context.handle(
        _lastMaxDateModifiedSecMeta,
        lastMaxDateModifiedSec.isAcceptableOrUnknown(
          data['last_max_date_modified_sec']!,
          _lastMaxDateModifiedSecMeta,
        ),
      );
    }
    if (data.containsKey('total_tracks_indexed')) {
      context.handle(
        _totalTracksIndexedMeta,
        totalTracksIndexed.isAcceptableOrUnknown(
          data['total_tracks_indexed']!,
          _totalTracksIndexedMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ScanStateData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScanStateData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      lastScanId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_scan_id'],
      ),
      lastScanStartedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_scan_started_at_ms'],
      ),
      lastScanCompletedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_scan_completed_at_ms'],
      ),
      lastMaxDateModifiedSec: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_max_date_modified_sec'],
      )!,
      totalTracksIndexed: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_tracks_indexed'],
      )!,
    );
  }

  @override
  $ScanStateTable createAlias(String alias) {
    return $ScanStateTable(attachedDatabase, alias);
  }
}

class ScanStateData extends DataClass implements Insertable<ScanStateData> {
  final int id;
  final String? lastScanId;
  final int? lastScanStartedAtMs;
  final int? lastScanCompletedAtMs;
  final int lastMaxDateModifiedSec;
  final int totalTracksIndexed;
  const ScanStateData({
    required this.id,
    this.lastScanId,
    this.lastScanStartedAtMs,
    this.lastScanCompletedAtMs,
    required this.lastMaxDateModifiedSec,
    required this.totalTracksIndexed,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || lastScanId != null) {
      map['last_scan_id'] = Variable<String>(lastScanId);
    }
    if (!nullToAbsent || lastScanStartedAtMs != null) {
      map['last_scan_started_at_ms'] = Variable<int>(lastScanStartedAtMs);
    }
    if (!nullToAbsent || lastScanCompletedAtMs != null) {
      map['last_scan_completed_at_ms'] = Variable<int>(lastScanCompletedAtMs);
    }
    map['last_max_date_modified_sec'] = Variable<int>(lastMaxDateModifiedSec);
    map['total_tracks_indexed'] = Variable<int>(totalTracksIndexed);
    return map;
  }

  ScanStateCompanion toCompanion(bool nullToAbsent) {
    return ScanStateCompanion(
      id: Value(id),
      lastScanId: lastScanId == null && nullToAbsent
          ? const Value.absent()
          : Value(lastScanId),
      lastScanStartedAtMs: lastScanStartedAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(lastScanStartedAtMs),
      lastScanCompletedAtMs: lastScanCompletedAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(lastScanCompletedAtMs),
      lastMaxDateModifiedSec: Value(lastMaxDateModifiedSec),
      totalTracksIndexed: Value(totalTracksIndexed),
    );
  }

  factory ScanStateData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScanStateData(
      id: serializer.fromJson<int>(json['id']),
      lastScanId: serializer.fromJson<String?>(json['lastScanId']),
      lastScanStartedAtMs: serializer.fromJson<int?>(
        json['lastScanStartedAtMs'],
      ),
      lastScanCompletedAtMs: serializer.fromJson<int?>(
        json['lastScanCompletedAtMs'],
      ),
      lastMaxDateModifiedSec: serializer.fromJson<int>(
        json['lastMaxDateModifiedSec'],
      ),
      totalTracksIndexed: serializer.fromJson<int>(json['totalTracksIndexed']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastScanId': serializer.toJson<String?>(lastScanId),
      'lastScanStartedAtMs': serializer.toJson<int?>(lastScanStartedAtMs),
      'lastScanCompletedAtMs': serializer.toJson<int?>(lastScanCompletedAtMs),
      'lastMaxDateModifiedSec': serializer.toJson<int>(lastMaxDateModifiedSec),
      'totalTracksIndexed': serializer.toJson<int>(totalTracksIndexed),
    };
  }

  ScanStateData copyWith({
    int? id,
    Value<String?> lastScanId = const Value.absent(),
    Value<int?> lastScanStartedAtMs = const Value.absent(),
    Value<int?> lastScanCompletedAtMs = const Value.absent(),
    int? lastMaxDateModifiedSec,
    int? totalTracksIndexed,
  }) => ScanStateData(
    id: id ?? this.id,
    lastScanId: lastScanId.present ? lastScanId.value : this.lastScanId,
    lastScanStartedAtMs: lastScanStartedAtMs.present
        ? lastScanStartedAtMs.value
        : this.lastScanStartedAtMs,
    lastScanCompletedAtMs: lastScanCompletedAtMs.present
        ? lastScanCompletedAtMs.value
        : this.lastScanCompletedAtMs,
    lastMaxDateModifiedSec:
        lastMaxDateModifiedSec ?? this.lastMaxDateModifiedSec,
    totalTracksIndexed: totalTracksIndexed ?? this.totalTracksIndexed,
  );
  ScanStateData copyWithCompanion(ScanStateCompanion data) {
    return ScanStateData(
      id: data.id.present ? data.id.value : this.id,
      lastScanId: data.lastScanId.present
          ? data.lastScanId.value
          : this.lastScanId,
      lastScanStartedAtMs: data.lastScanStartedAtMs.present
          ? data.lastScanStartedAtMs.value
          : this.lastScanStartedAtMs,
      lastScanCompletedAtMs: data.lastScanCompletedAtMs.present
          ? data.lastScanCompletedAtMs.value
          : this.lastScanCompletedAtMs,
      lastMaxDateModifiedSec: data.lastMaxDateModifiedSec.present
          ? data.lastMaxDateModifiedSec.value
          : this.lastMaxDateModifiedSec,
      totalTracksIndexed: data.totalTracksIndexed.present
          ? data.totalTracksIndexed.value
          : this.totalTracksIndexed,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScanStateData(')
          ..write('id: $id, ')
          ..write('lastScanId: $lastScanId, ')
          ..write('lastScanStartedAtMs: $lastScanStartedAtMs, ')
          ..write('lastScanCompletedAtMs: $lastScanCompletedAtMs, ')
          ..write('lastMaxDateModifiedSec: $lastMaxDateModifiedSec, ')
          ..write('totalTracksIndexed: $totalTracksIndexed')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    lastScanId,
    lastScanStartedAtMs,
    lastScanCompletedAtMs,
    lastMaxDateModifiedSec,
    totalTracksIndexed,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScanStateData &&
          other.id == this.id &&
          other.lastScanId == this.lastScanId &&
          other.lastScanStartedAtMs == this.lastScanStartedAtMs &&
          other.lastScanCompletedAtMs == this.lastScanCompletedAtMs &&
          other.lastMaxDateModifiedSec == this.lastMaxDateModifiedSec &&
          other.totalTracksIndexed == this.totalTracksIndexed);
}

class ScanStateCompanion extends UpdateCompanion<ScanStateData> {
  final Value<int> id;
  final Value<String?> lastScanId;
  final Value<int?> lastScanStartedAtMs;
  final Value<int?> lastScanCompletedAtMs;
  final Value<int> lastMaxDateModifiedSec;
  final Value<int> totalTracksIndexed;
  const ScanStateCompanion({
    this.id = const Value.absent(),
    this.lastScanId = const Value.absent(),
    this.lastScanStartedAtMs = const Value.absent(),
    this.lastScanCompletedAtMs = const Value.absent(),
    this.lastMaxDateModifiedSec = const Value.absent(),
    this.totalTracksIndexed = const Value.absent(),
  });
  ScanStateCompanion.insert({
    this.id = const Value.absent(),
    this.lastScanId = const Value.absent(),
    this.lastScanStartedAtMs = const Value.absent(),
    this.lastScanCompletedAtMs = const Value.absent(),
    this.lastMaxDateModifiedSec = const Value.absent(),
    this.totalTracksIndexed = const Value.absent(),
  });
  static Insertable<ScanStateData> custom({
    Expression<int>? id,
    Expression<String>? lastScanId,
    Expression<int>? lastScanStartedAtMs,
    Expression<int>? lastScanCompletedAtMs,
    Expression<int>? lastMaxDateModifiedSec,
    Expression<int>? totalTracksIndexed,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastScanId != null) 'last_scan_id': lastScanId,
      if (lastScanStartedAtMs != null)
        'last_scan_started_at_ms': lastScanStartedAtMs,
      if (lastScanCompletedAtMs != null)
        'last_scan_completed_at_ms': lastScanCompletedAtMs,
      if (lastMaxDateModifiedSec != null)
        'last_max_date_modified_sec': lastMaxDateModifiedSec,
      if (totalTracksIndexed != null)
        'total_tracks_indexed': totalTracksIndexed,
    });
  }

  ScanStateCompanion copyWith({
    Value<int>? id,
    Value<String?>? lastScanId,
    Value<int?>? lastScanStartedAtMs,
    Value<int?>? lastScanCompletedAtMs,
    Value<int>? lastMaxDateModifiedSec,
    Value<int>? totalTracksIndexed,
  }) {
    return ScanStateCompanion(
      id: id ?? this.id,
      lastScanId: lastScanId ?? this.lastScanId,
      lastScanStartedAtMs: lastScanStartedAtMs ?? this.lastScanStartedAtMs,
      lastScanCompletedAtMs:
          lastScanCompletedAtMs ?? this.lastScanCompletedAtMs,
      lastMaxDateModifiedSec:
          lastMaxDateModifiedSec ?? this.lastMaxDateModifiedSec,
      totalTracksIndexed: totalTracksIndexed ?? this.totalTracksIndexed,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastScanId.present) {
      map['last_scan_id'] = Variable<String>(lastScanId.value);
    }
    if (lastScanStartedAtMs.present) {
      map['last_scan_started_at_ms'] = Variable<int>(lastScanStartedAtMs.value);
    }
    if (lastScanCompletedAtMs.present) {
      map['last_scan_completed_at_ms'] = Variable<int>(
        lastScanCompletedAtMs.value,
      );
    }
    if (lastMaxDateModifiedSec.present) {
      map['last_max_date_modified_sec'] = Variable<int>(
        lastMaxDateModifiedSec.value,
      );
    }
    if (totalTracksIndexed.present) {
      map['total_tracks_indexed'] = Variable<int>(totalTracksIndexed.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScanStateCompanion(')
          ..write('id: $id, ')
          ..write('lastScanId: $lastScanId, ')
          ..write('lastScanStartedAtMs: $lastScanStartedAtMs, ')
          ..write('lastScanCompletedAtMs: $lastScanCompletedAtMs, ')
          ..write('lastMaxDateModifiedSec: $lastMaxDateModifiedSec, ')
          ..write('totalTracksIndexed: $totalTracksIndexed')
          ..write(')'))
        .toString();
  }
}

abstract class _$PocDatabase extends GeneratedDatabase {
  _$PocDatabase(QueryExecutor e) : super(e);
  $PocDatabaseManager get managers => $PocDatabaseManager(this);
  late final $TracksTable tracks = $TracksTable(this);
  late final $FileReferencesTable fileReferences = $FileReferencesTable(this);
  late final $ScanStateTable scanState = $ScanStateTable(this);
  late final Index idxTracksSha256 = Index(
    'idx_tracks_sha256',
    'CREATE INDEX idx_tracks_sha256 ON tracks (content_sha256)',
  );
  late final Index idxTracksCandidateKey = Index(
    'idx_tracks_candidate_key',
    'CREATE INDEX idx_tracks_candidate_key ON tracks (normalized_candidate_key)',
  );
  late final Index idxTracksAvailability = Index(
    'idx_tracks_availability',
    'CREATE INDEX idx_tracks_availability ON tracks (availability_status)',
  );
  late final Index idxFileRefsTrackId = Index(
    'idx_file_refs_track_id',
    'CREATE INDEX idx_file_refs_track_id ON file_references (track_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    tracks,
    fileReferences,
    scanState,
    idxTracksSha256,
    idxTracksCandidateKey,
    idxTracksAvailability,
    idxFileRefsTrackId,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'tracks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('file_references', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$TracksTableCreateCompanionBuilder =
    TracksCompanion Function({
      required String id,
      required String title,
      Value<String?> artist,
      Value<String?> album,
      Value<int> durationMs,
      Value<int?> trackNumber,
      Value<int?> year,
      required String normalizedCandidateKey,
      Value<String> availabilityStatus,
      Value<String> hashStatus,
      Value<String?> contentSha256,
      Value<String?> hashError,
      required int createdAtMs,
      required int updatedAtMs,
      Value<int> rowid,
    });
typedef $$TracksTableUpdateCompanionBuilder =
    TracksCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String?> artist,
      Value<String?> album,
      Value<int> durationMs,
      Value<int?> trackNumber,
      Value<int?> year,
      Value<String> normalizedCandidateKey,
      Value<String> availabilityStatus,
      Value<String> hashStatus,
      Value<String?> contentSha256,
      Value<String?> hashError,
      Value<int> createdAtMs,
      Value<int> updatedAtMs,
      Value<int> rowid,
    });

final class $$TracksTableReferences
    extends BaseReferences<_$PocDatabase, $TracksTable, Track> {
  $$TracksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$FileReferencesTable, List<FileReference>>
  _fileReferencesRefsTable(_$PocDatabase db) => MultiTypedResultKey.fromTable(
    db.fileReferences,
    aliasName: 'tracks__id__file_references__track_id',
  );

  $$FileReferencesTableProcessedTableManager get fileReferencesRefs {
    final manager = $$FileReferencesTableTableManager(
      $_db,
      $_db.fileReferences,
    ).filter((f) => f.trackId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_fileReferencesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TracksTableFilterComposer
    extends Composer<_$PocDatabase, $TracksTable> {
  $$TracksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get trackNumber => $composableBuilder(
    column: $table.trackNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get normalizedCandidateKey => $composableBuilder(
    column: $table.normalizedCandidateKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get availabilityStatus => $composableBuilder(
    column: $table.availabilityStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hashStatus => $composableBuilder(
    column: $table.hashStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentSha256 => $composableBuilder(
    column: $table.contentSha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hashError => $composableBuilder(
    column: $table.hashError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> fileReferencesRefs(
    Expression<bool> Function($$FileReferencesTableFilterComposer f) f,
  ) {
    final $$FileReferencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.fileReferences,
      getReferencedColumn: (t) => t.trackId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$FileReferencesTableFilterComposer(
            $db: $db,
            $table: $db.fileReferences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TracksTableOrderingComposer
    extends Composer<_$PocDatabase, $TracksTable> {
  $$TracksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get trackNumber => $composableBuilder(
    column: $table.trackNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get normalizedCandidateKey => $composableBuilder(
    column: $table.normalizedCandidateKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get availabilityStatus => $composableBuilder(
    column: $table.availabilityStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hashStatus => $composableBuilder(
    column: $table.hashStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentSha256 => $composableBuilder(
    column: $table.contentSha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hashError => $composableBuilder(
    column: $table.hashError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TracksTableAnnotationComposer
    extends Composer<_$PocDatabase, $TracksTable> {
  $$TracksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get artist =>
      $composableBuilder(column: $table.artist, builder: (column) => column);

  GeneratedColumn<String> get album =>
      $composableBuilder(column: $table.album, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get trackNumber => $composableBuilder(
    column: $table.trackNumber,
    builder: (column) => column,
  );

  GeneratedColumn<int> get year =>
      $composableBuilder(column: $table.year, builder: (column) => column);

  GeneratedColumn<String> get normalizedCandidateKey => $composableBuilder(
    column: $table.normalizedCandidateKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get availabilityStatus => $composableBuilder(
    column: $table.availabilityStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get hashStatus => $composableBuilder(
    column: $table.hashStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contentSha256 => $composableBuilder(
    column: $table.contentSha256,
    builder: (column) => column,
  );

  GeneratedColumn<String> get hashError =>
      $composableBuilder(column: $table.hashError, builder: (column) => column);

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  Expression<T> fileReferencesRefs<T extends Object>(
    Expression<T> Function($$FileReferencesTableAnnotationComposer a) f,
  ) {
    final $$FileReferencesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.fileReferences,
      getReferencedColumn: (t) => t.trackId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$FileReferencesTableAnnotationComposer(
            $db: $db,
            $table: $db.fileReferences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TracksTableTableManager
    extends
        RootTableManager<
          _$PocDatabase,
          $TracksTable,
          Track,
          $$TracksTableFilterComposer,
          $$TracksTableOrderingComposer,
          $$TracksTableAnnotationComposer,
          $$TracksTableCreateCompanionBuilder,
          $$TracksTableUpdateCompanionBuilder,
          (Track, $$TracksTableReferences),
          Track,
          PrefetchHooks Function({bool fileReferencesRefs})
        > {
  $$TracksTableTableManager(_$PocDatabase db, $TracksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TracksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TracksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TracksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> artist = const Value.absent(),
                Value<String?> album = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<int?> trackNumber = const Value.absent(),
                Value<int?> year = const Value.absent(),
                Value<String> normalizedCandidateKey = const Value.absent(),
                Value<String> availabilityStatus = const Value.absent(),
                Value<String> hashStatus = const Value.absent(),
                Value<String?> contentSha256 = const Value.absent(),
                Value<String?> hashError = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TracksCompanion(
                id: id,
                title: title,
                artist: artist,
                album: album,
                durationMs: durationMs,
                trackNumber: trackNumber,
                year: year,
                normalizedCandidateKey: normalizedCandidateKey,
                availabilityStatus: availabilityStatus,
                hashStatus: hashStatus,
                contentSha256: contentSha256,
                hashError: hashError,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                Value<String?> artist = const Value.absent(),
                Value<String?> album = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<int?> trackNumber = const Value.absent(),
                Value<int?> year = const Value.absent(),
                required String normalizedCandidateKey,
                Value<String> availabilityStatus = const Value.absent(),
                Value<String> hashStatus = const Value.absent(),
                Value<String?> contentSha256 = const Value.absent(),
                Value<String?> hashError = const Value.absent(),
                required int createdAtMs,
                required int updatedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => TracksCompanion.insert(
                id: id,
                title: title,
                artist: artist,
                album: album,
                durationMs: durationMs,
                trackNumber: trackNumber,
                year: year,
                normalizedCandidateKey: normalizedCandidateKey,
                availabilityStatus: availabilityStatus,
                hashStatus: hashStatus,
                contentSha256: contentSha256,
                hashError: hashError,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TracksTable, Track>(table),
                  $$TracksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({fileReferencesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (fileReferencesRefs) db.fileReferences,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (fileReferencesRefs)
                    await $_getPrefetchedDataByColumns<
                      Track,
                      $TracksTable,
                      FileReference,
                      $FileReferencesTable
                    >(
                      currentTable: table,
                      referencedTable: $$TracksTableReferences
                          ._fileReferencesRefsTable(db),
                      managerFromTypedResult: (p0) => $$TracksTableReferences(
                        db,
                        table,
                        p0,
                      ).fileReferencesRefs,
                      currentColumn: 'id',
                      referencedColumn: 'track_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$TracksTableProcessedTableManager =
    ProcessedTableManager<
      _$PocDatabase,
      $TracksTable,
      Track,
      $$TracksTableFilterComposer,
      $$TracksTableOrderingComposer,
      $$TracksTableAnnotationComposer,
      $$TracksTableCreateCompanionBuilder,
      $$TracksTableUpdateCompanionBuilder,
      (Track, $$TracksTableReferences),
      Track,
      PrefetchHooks Function({bool fileReferencesRefs})
    >;
typedef $$FileReferencesTableCreateCompanionBuilder =
    FileReferencesCompanion Function({
      required String id,
      required String trackId,
      required String uri,
      Value<int?> mediaStoreId,
      Value<String?> mimeType,
      Value<int> fileSizeBytes,
      Value<int> dateModifiedSec,
      Value<String?> relativePath,
      Value<String?> lastSeenScanId,
      Value<bool> isActive,
      Value<int> rowid,
    });
typedef $$FileReferencesTableUpdateCompanionBuilder =
    FileReferencesCompanion Function({
      Value<String> id,
      Value<String> trackId,
      Value<String> uri,
      Value<int?> mediaStoreId,
      Value<String?> mimeType,
      Value<int> fileSizeBytes,
      Value<int> dateModifiedSec,
      Value<String?> relativePath,
      Value<String?> lastSeenScanId,
      Value<bool> isActive,
      Value<int> rowid,
    });

final class $$FileReferencesTableReferences
    extends BaseReferences<_$PocDatabase, $FileReferencesTable, FileReference> {
  $$FileReferencesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TracksTable _trackIdTable(_$PocDatabase db) =>
      db.tracks.createAlias('file_references__track_id__tracks__id');

  $$TracksTableProcessedTableManager get trackId {
    final $_column = $_itemColumn<String>('track_id')!;

    final manager = $$TracksTableTableManager(
      $_db,
      $_db.tracks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_trackIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$FileReferencesTableFilterComposer
    extends Composer<_$PocDatabase, $FileReferencesTable> {
  $$FileReferencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uri => $composableBuilder(
    column: $table.uri,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get mediaStoreId => $composableBuilder(
    column: $table.mediaStoreId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fileSizeBytes => $composableBuilder(
    column: $table.fileSizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dateModifiedSec => $composableBuilder(
    column: $table.dateModifiedSec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeenScanId => $composableBuilder(
    column: $table.lastSeenScanId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  $$TracksTableFilterComposer get trackId {
    final $$TracksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TracksTableFilterComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FileReferencesTableOrderingComposer
    extends Composer<_$PocDatabase, $FileReferencesTable> {
  $$FileReferencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uri => $composableBuilder(
    column: $table.uri,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mediaStoreId => $composableBuilder(
    column: $table.mediaStoreId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fileSizeBytes => $composableBuilder(
    column: $table.fileSizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dateModifiedSec => $composableBuilder(
    column: $table.dateModifiedSec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeenScanId => $composableBuilder(
    column: $table.lastSeenScanId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  $$TracksTableOrderingComposer get trackId {
    final $$TracksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TracksTableOrderingComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FileReferencesTableAnnotationComposer
    extends Composer<_$PocDatabase, $FileReferencesTable> {
  $$FileReferencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get uri =>
      $composableBuilder(column: $table.uri, builder: (column) => column);

  GeneratedColumn<int> get mediaStoreId => $composableBuilder(
    column: $table.mediaStoreId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mimeType =>
      $composableBuilder(column: $table.mimeType, builder: (column) => column);

  GeneratedColumn<int> get fileSizeBytes => $composableBuilder(
    column: $table.fileSizeBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dateModifiedSec => $composableBuilder(
    column: $table.dateModifiedSec,
    builder: (column) => column,
  );

  GeneratedColumn<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastSeenScanId => $composableBuilder(
    column: $table.lastSeenScanId,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  $$TracksTableAnnotationComposer get trackId {
    final $$TracksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.trackId,
      referencedTable: $db.tracks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TracksTableAnnotationComposer(
            $db: $db,
            $table: $db.tracks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FileReferencesTableTableManager
    extends
        RootTableManager<
          _$PocDatabase,
          $FileReferencesTable,
          FileReference,
          $$FileReferencesTableFilterComposer,
          $$FileReferencesTableOrderingComposer,
          $$FileReferencesTableAnnotationComposer,
          $$FileReferencesTableCreateCompanionBuilder,
          $$FileReferencesTableUpdateCompanionBuilder,
          (FileReference, $$FileReferencesTableReferences),
          FileReference,
          PrefetchHooks Function({bool trackId})
        > {
  $$FileReferencesTableTableManager(
    _$PocDatabase db,
    $FileReferencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FileReferencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FileReferencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FileReferencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> trackId = const Value.absent(),
                Value<String> uri = const Value.absent(),
                Value<int?> mediaStoreId = const Value.absent(),
                Value<String?> mimeType = const Value.absent(),
                Value<int> fileSizeBytes = const Value.absent(),
                Value<int> dateModifiedSec = const Value.absent(),
                Value<String?> relativePath = const Value.absent(),
                Value<String?> lastSeenScanId = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FileReferencesCompanion(
                id: id,
                trackId: trackId,
                uri: uri,
                mediaStoreId: mediaStoreId,
                mimeType: mimeType,
                fileSizeBytes: fileSizeBytes,
                dateModifiedSec: dateModifiedSec,
                relativePath: relativePath,
                lastSeenScanId: lastSeenScanId,
                isActive: isActive,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String trackId,
                required String uri,
                Value<int?> mediaStoreId = const Value.absent(),
                Value<String?> mimeType = const Value.absent(),
                Value<int> fileSizeBytes = const Value.absent(),
                Value<int> dateModifiedSec = const Value.absent(),
                Value<String?> relativePath = const Value.absent(),
                Value<String?> lastSeenScanId = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FileReferencesCompanion.insert(
                id: id,
                trackId: trackId,
                uri: uri,
                mediaStoreId: mediaStoreId,
                mimeType: mimeType,
                fileSizeBytes: fileSizeBytes,
                dateModifiedSec: dateModifiedSec,
                relativePath: relativePath,
                lastSeenScanId: lastSeenScanId,
                isActive: isActive,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FileReferencesTable, FileReference>(table),
                  $$FileReferencesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({trackId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (trackId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.trackId,
                                referencedTable: $$FileReferencesTableReferences
                                    ._trackIdTable(db),
                                referencedColumn:
                                    $$FileReferencesTableReferences
                                        ._trackIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$FileReferencesTableProcessedTableManager =
    ProcessedTableManager<
      _$PocDatabase,
      $FileReferencesTable,
      FileReference,
      $$FileReferencesTableFilterComposer,
      $$FileReferencesTableOrderingComposer,
      $$FileReferencesTableAnnotationComposer,
      $$FileReferencesTableCreateCompanionBuilder,
      $$FileReferencesTableUpdateCompanionBuilder,
      (FileReference, $$FileReferencesTableReferences),
      FileReference,
      PrefetchHooks Function({bool trackId})
    >;
typedef $$ScanStateTableCreateCompanionBuilder =
    ScanStateCompanion Function({
      Value<int> id,
      Value<String?> lastScanId,
      Value<int?> lastScanStartedAtMs,
      Value<int?> lastScanCompletedAtMs,
      Value<int> lastMaxDateModifiedSec,
      Value<int> totalTracksIndexed,
    });
typedef $$ScanStateTableUpdateCompanionBuilder =
    ScanStateCompanion Function({
      Value<int> id,
      Value<String?> lastScanId,
      Value<int?> lastScanStartedAtMs,
      Value<int?> lastScanCompletedAtMs,
      Value<int> lastMaxDateModifiedSec,
      Value<int> totalTracksIndexed,
    });

class $$ScanStateTableFilterComposer
    extends Composer<_$PocDatabase, $ScanStateTable> {
  $$ScanStateTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastScanId => $composableBuilder(
    column: $table.lastScanId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastScanStartedAtMs => $composableBuilder(
    column: $table.lastScanStartedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastScanCompletedAtMs => $composableBuilder(
    column: $table.lastScanCompletedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastMaxDateModifiedSec => $composableBuilder(
    column: $table.lastMaxDateModifiedSec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalTracksIndexed => $composableBuilder(
    column: $table.totalTracksIndexed,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ScanStateTableOrderingComposer
    extends Composer<_$PocDatabase, $ScanStateTable> {
  $$ScanStateTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastScanId => $composableBuilder(
    column: $table.lastScanId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastScanStartedAtMs => $composableBuilder(
    column: $table.lastScanStartedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastScanCompletedAtMs => $composableBuilder(
    column: $table.lastScanCompletedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastMaxDateModifiedSec => $composableBuilder(
    column: $table.lastMaxDateModifiedSec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalTracksIndexed => $composableBuilder(
    column: $table.totalTracksIndexed,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ScanStateTableAnnotationComposer
    extends Composer<_$PocDatabase, $ScanStateTable> {
  $$ScanStateTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get lastScanId => $composableBuilder(
    column: $table.lastScanId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastScanStartedAtMs => $composableBuilder(
    column: $table.lastScanStartedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastScanCompletedAtMs => $composableBuilder(
    column: $table.lastScanCompletedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastMaxDateModifiedSec => $composableBuilder(
    column: $table.lastMaxDateModifiedSec,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalTracksIndexed => $composableBuilder(
    column: $table.totalTracksIndexed,
    builder: (column) => column,
  );
}

class $$ScanStateTableTableManager
    extends
        RootTableManager<
          _$PocDatabase,
          $ScanStateTable,
          ScanStateData,
          $$ScanStateTableFilterComposer,
          $$ScanStateTableOrderingComposer,
          $$ScanStateTableAnnotationComposer,
          $$ScanStateTableCreateCompanionBuilder,
          $$ScanStateTableUpdateCompanionBuilder,
          (
            ScanStateData,
            BaseReferences<_$PocDatabase, $ScanStateTable, ScanStateData>,
          ),
          ScanStateData,
          PrefetchHooks Function()
        > {
  $$ScanStateTableTableManager(_$PocDatabase db, $ScanStateTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScanStateTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScanStateTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ScanStateTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> lastScanId = const Value.absent(),
                Value<int?> lastScanStartedAtMs = const Value.absent(),
                Value<int?> lastScanCompletedAtMs = const Value.absent(),
                Value<int> lastMaxDateModifiedSec = const Value.absent(),
                Value<int> totalTracksIndexed = const Value.absent(),
              }) => ScanStateCompanion(
                id: id,
                lastScanId: lastScanId,
                lastScanStartedAtMs: lastScanStartedAtMs,
                lastScanCompletedAtMs: lastScanCompletedAtMs,
                lastMaxDateModifiedSec: lastMaxDateModifiedSec,
                totalTracksIndexed: totalTracksIndexed,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String?> lastScanId = const Value.absent(),
                Value<int?> lastScanStartedAtMs = const Value.absent(),
                Value<int?> lastScanCompletedAtMs = const Value.absent(),
                Value<int> lastMaxDateModifiedSec = const Value.absent(),
                Value<int> totalTracksIndexed = const Value.absent(),
              }) => ScanStateCompanion.insert(
                id: id,
                lastScanId: lastScanId,
                lastScanStartedAtMs: lastScanStartedAtMs,
                lastScanCompletedAtMs: lastScanCompletedAtMs,
                lastMaxDateModifiedSec: lastMaxDateModifiedSec,
                totalTracksIndexed: totalTracksIndexed,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ScanStateTable, ScanStateData>(table),
                  BaseReferences<_$PocDatabase, $ScanStateTable, ScanStateData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ScanStateTableProcessedTableManager =
    ProcessedTableManager<
      _$PocDatabase,
      $ScanStateTable,
      ScanStateData,
      $$ScanStateTableFilterComposer,
      $$ScanStateTableOrderingComposer,
      $$ScanStateTableAnnotationComposer,
      $$ScanStateTableCreateCompanionBuilder,
      $$ScanStateTableUpdateCompanionBuilder,
      (
        ScanStateData,
        BaseReferences<_$PocDatabase, $ScanStateTable, ScanStateData>,
      ),
      ScanStateData,
      PrefetchHooks Function()
    >;

class $PocDatabaseManager {
  final _$PocDatabase _db;
  $PocDatabaseManager(this._db);
  $$TracksTableTableManager get tracks =>
      $$TracksTableTableManager(_db, _db.tracks);
  $$FileReferencesTableTableManager get fileReferences =>
      $$FileReferencesTableTableManager(_db, _db.fileReferences);
  $$ScanStateTableTableManager get scanState =>
      $$ScanStateTableTableManager(_db, _db.scanState);
}
