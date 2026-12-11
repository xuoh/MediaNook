// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $MediaSourcesTableTable extends MediaSourcesTable
    with TableInfo<$MediaSourcesTableTable, MediaSourcesTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaSourcesTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rootPathMeta = const VerificationMeta(
    'rootPath',
  );
  @override
  late final GeneratedColumn<String> rootPath = GeneratedColumn<String>(
    'root_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerTypeMeta = const VerificationMeta(
    'providerType',
  );
  @override
  late final GeneratedColumn<String> providerType = GeneratedColumn<String>(
    'provider_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _lastScannedAtMeta = const VerificationMeta(
    'lastScannedAt',
  );
  @override
  late final GeneratedColumn<int> lastScannedAt = GeneratedColumn<int>(
    'last_scanned_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastScanErrorMeta = const VerificationMeta(
    'lastScanError',
  );
  @override
  late final GeneratedColumn<String> lastScanError = GeneratedColumn<String>(
    'last_scan_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _excludedSubdirsMeta = const VerificationMeta(
    'excludedSubdirs',
  );
  @override
  late final GeneratedColumn<String> excludedSubdirs = GeneratedColumn<String>(
    'excluded_subdirs',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _excludedItemsMeta = const VerificationMeta(
    'excludedItems',
  );
  @override
  late final GeneratedColumn<String> excludedItems = GeneratedColumn<String>(
    'excluded_items',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _includedFilesMeta = const VerificationMeta(
    'includedFiles',
  );
  @override
  late final GeneratedColumn<String> includedFiles = GeneratedColumn<String>(
    'included_files',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    name,
    rootPath,
    mediaType,
    providerType,
    lastScannedAt,
    lastScanError,
    excludedSubdirs,
    excludedItems,
    includedFiles,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media_sources';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaSourcesTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('root_path')) {
      context.handle(
        _rootPathMeta,
        rootPath.isAcceptableOrUnknown(data['root_path']!, _rootPathMeta),
      );
    } else if (isInserting) {
      context.missing(_rootPathMeta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaTypeMeta);
    }
    if (data.containsKey('provider_type')) {
      context.handle(
        _providerTypeMeta,
        providerType.isAcceptableOrUnknown(
          data['provider_type']!,
          _providerTypeMeta,
        ),
      );
    }
    if (data.containsKey('last_scanned_at')) {
      context.handle(
        _lastScannedAtMeta,
        lastScannedAt.isAcceptableOrUnknown(
          data['last_scanned_at']!,
          _lastScannedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_scan_error')) {
      context.handle(
        _lastScanErrorMeta,
        lastScanError.isAcceptableOrUnknown(
          data['last_scan_error']!,
          _lastScanErrorMeta,
        ),
      );
    }
    if (data.containsKey('excluded_subdirs')) {
      context.handle(
        _excludedSubdirsMeta,
        excludedSubdirs.isAcceptableOrUnknown(
          data['excluded_subdirs']!,
          _excludedSubdirsMeta,
        ),
      );
    }
    if (data.containsKey('excluded_items')) {
      context.handle(
        _excludedItemsMeta,
        excludedItems.isAcceptableOrUnknown(
          data['excluded_items']!,
          _excludedItemsMeta,
        ),
      );
    }
    if (data.containsKey('included_files')) {
      context.handle(
        _includedFilesMeta,
        includedFiles.isAcceptableOrUnknown(
          data['included_files']!,
          _includedFilesMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  MediaSourcesTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaSourcesTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      rootPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}root_path'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      providerType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_type'],
      )!,
      lastScannedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_scanned_at'],
      ),
      lastScanError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_scan_error'],
      ),
      excludedSubdirs: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}excluded_subdirs'],
      )!,
      excludedItems: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}excluded_items'],
      )!,
      includedFiles: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}included_files'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $MediaSourcesTableTable createAlias(String alias) {
    return $MediaSourcesTableTable(attachedDatabase, alias);
  }
}

class MediaSourcesTableData extends DataClass
    implements Insertable<MediaSourcesTableData> {
  final String uuid;
  final String name;
  final String rootPath;
  final String mediaType;
  final String providerType;
  final int? lastScannedAt;
  final String? lastScanError;
  final String excludedSubdirs;
  final String excludedItems;
  final String includedFiles;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const MediaSourcesTableData({
    required this.uuid,
    required this.name,
    required this.rootPath,
    required this.mediaType,
    required this.providerType,
    this.lastScannedAt,
    this.lastScanError,
    required this.excludedSubdirs,
    required this.excludedItems,
    required this.includedFiles,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['name'] = Variable<String>(name);
    map['root_path'] = Variable<String>(rootPath);
    map['media_type'] = Variable<String>(mediaType);
    map['provider_type'] = Variable<String>(providerType);
    if (!nullToAbsent || lastScannedAt != null) {
      map['last_scanned_at'] = Variable<int>(lastScannedAt);
    }
    if (!nullToAbsent || lastScanError != null) {
      map['last_scan_error'] = Variable<String>(lastScanError);
    }
    map['excluded_subdirs'] = Variable<String>(excludedSubdirs);
    map['excluded_items'] = Variable<String>(excludedItems);
    map['included_files'] = Variable<String>(includedFiles);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  MediaSourcesTableCompanion toCompanion(bool nullToAbsent) {
    return MediaSourcesTableCompanion(
      uuid: Value(uuid),
      name: Value(name),
      rootPath: Value(rootPath),
      mediaType: Value(mediaType),
      providerType: Value(providerType),
      lastScannedAt: lastScannedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastScannedAt),
      lastScanError: lastScanError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastScanError),
      excludedSubdirs: Value(excludedSubdirs),
      excludedItems: Value(excludedItems),
      includedFiles: Value(includedFiles),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory MediaSourcesTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaSourcesTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      name: serializer.fromJson<String>(json['name']),
      rootPath: serializer.fromJson<String>(json['rootPath']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      providerType: serializer.fromJson<String>(json['providerType']),
      lastScannedAt: serializer.fromJson<int?>(json['lastScannedAt']),
      lastScanError: serializer.fromJson<String?>(json['lastScanError']),
      excludedSubdirs: serializer.fromJson<String>(json['excludedSubdirs']),
      excludedItems: serializer.fromJson<String>(json['excludedItems']),
      includedFiles: serializer.fromJson<String>(json['includedFiles']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'name': serializer.toJson<String>(name),
      'rootPath': serializer.toJson<String>(rootPath),
      'mediaType': serializer.toJson<String>(mediaType),
      'providerType': serializer.toJson<String>(providerType),
      'lastScannedAt': serializer.toJson<int?>(lastScannedAt),
      'lastScanError': serializer.toJson<String?>(lastScanError),
      'excludedSubdirs': serializer.toJson<String>(excludedSubdirs),
      'excludedItems': serializer.toJson<String>(excludedItems),
      'includedFiles': serializer.toJson<String>(includedFiles),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  MediaSourcesTableData copyWith({
    String? uuid,
    String? name,
    String? rootPath,
    String? mediaType,
    String? providerType,
    Value<int?> lastScannedAt = const Value.absent(),
    Value<String?> lastScanError = const Value.absent(),
    String? excludedSubdirs,
    String? excludedItems,
    String? includedFiles,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => MediaSourcesTableData(
    uuid: uuid ?? this.uuid,
    name: name ?? this.name,
    rootPath: rootPath ?? this.rootPath,
    mediaType: mediaType ?? this.mediaType,
    providerType: providerType ?? this.providerType,
    lastScannedAt: lastScannedAt.present
        ? lastScannedAt.value
        : this.lastScannedAt,
    lastScanError: lastScanError.present
        ? lastScanError.value
        : this.lastScanError,
    excludedSubdirs: excludedSubdirs ?? this.excludedSubdirs,
    excludedItems: excludedItems ?? this.excludedItems,
    includedFiles: includedFiles ?? this.includedFiles,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  MediaSourcesTableData copyWithCompanion(MediaSourcesTableCompanion data) {
    return MediaSourcesTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      name: data.name.present ? data.name.value : this.name,
      rootPath: data.rootPath.present ? data.rootPath.value : this.rootPath,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      providerType: data.providerType.present
          ? data.providerType.value
          : this.providerType,
      lastScannedAt: data.lastScannedAt.present
          ? data.lastScannedAt.value
          : this.lastScannedAt,
      lastScanError: data.lastScanError.present
          ? data.lastScanError.value
          : this.lastScanError,
      excludedSubdirs: data.excludedSubdirs.present
          ? data.excludedSubdirs.value
          : this.excludedSubdirs,
      excludedItems: data.excludedItems.present
          ? data.excludedItems.value
          : this.excludedItems,
      includedFiles: data.includedFiles.present
          ? data.includedFiles.value
          : this.includedFiles,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaSourcesTableData(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('rootPath: $rootPath, ')
          ..write('mediaType: $mediaType, ')
          ..write('providerType: $providerType, ')
          ..write('lastScannedAt: $lastScannedAt, ')
          ..write('lastScanError: $lastScanError, ')
          ..write('excludedSubdirs: $excludedSubdirs, ')
          ..write('excludedItems: $excludedItems, ')
          ..write('includedFiles: $includedFiles, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    name,
    rootPath,
    mediaType,
    providerType,
    lastScannedAt,
    lastScanError,
    excludedSubdirs,
    excludedItems,
    includedFiles,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaSourcesTableData &&
          other.uuid == this.uuid &&
          other.name == this.name &&
          other.rootPath == this.rootPath &&
          other.mediaType == this.mediaType &&
          other.providerType == this.providerType &&
          other.lastScannedAt == this.lastScannedAt &&
          other.lastScanError == this.lastScanError &&
          other.excludedSubdirs == this.excludedSubdirs &&
          other.excludedItems == this.excludedItems &&
          other.includedFiles == this.includedFiles &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class MediaSourcesTableCompanion
    extends UpdateCompanion<MediaSourcesTableData> {
  final Value<String> uuid;
  final Value<String> name;
  final Value<String> rootPath;
  final Value<String> mediaType;
  final Value<String> providerType;
  final Value<int?> lastScannedAt;
  final Value<String?> lastScanError;
  final Value<String> excludedSubdirs;
  final Value<String> excludedItems;
  final Value<String> includedFiles;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const MediaSourcesTableCompanion({
    this.uuid = const Value.absent(),
    this.name = const Value.absent(),
    this.rootPath = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.providerType = const Value.absent(),
    this.lastScannedAt = const Value.absent(),
    this.lastScanError = const Value.absent(),
    this.excludedSubdirs = const Value.absent(),
    this.excludedItems = const Value.absent(),
    this.includedFiles = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MediaSourcesTableCompanion.insert({
    required String uuid,
    required String name,
    required String rootPath,
    required String mediaType,
    this.providerType = const Value.absent(),
    this.lastScannedAt = const Value.absent(),
    this.lastScanError = const Value.absent(),
    this.excludedSubdirs = const Value.absent(),
    this.excludedItems = const Value.absent(),
    this.includedFiles = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       name = Value(name),
       rootPath = Value(rootPath),
       mediaType = Value(mediaType),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MediaSourcesTableData> custom({
    Expression<String>? uuid,
    Expression<String>? name,
    Expression<String>? rootPath,
    Expression<String>? mediaType,
    Expression<String>? providerType,
    Expression<int>? lastScannedAt,
    Expression<String>? lastScanError,
    Expression<String>? excludedSubdirs,
    Expression<String>? excludedItems,
    Expression<String>? includedFiles,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (name != null) 'name': name,
      if (rootPath != null) 'root_path': rootPath,
      if (mediaType != null) 'media_type': mediaType,
      if (providerType != null) 'provider_type': providerType,
      if (lastScannedAt != null) 'last_scanned_at': lastScannedAt,
      if (lastScanError != null) 'last_scan_error': lastScanError,
      if (excludedSubdirs != null) 'excluded_subdirs': excludedSubdirs,
      if (excludedItems != null) 'excluded_items': excludedItems,
      if (includedFiles != null) 'included_files': includedFiles,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MediaSourcesTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? name,
    Value<String>? rootPath,
    Value<String>? mediaType,
    Value<String>? providerType,
    Value<int?>? lastScannedAt,
    Value<String?>? lastScanError,
    Value<String>? excludedSubdirs,
    Value<String>? excludedItems,
    Value<String>? includedFiles,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return MediaSourcesTableCompanion(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      rootPath: rootPath ?? this.rootPath,
      mediaType: mediaType ?? this.mediaType,
      providerType: providerType ?? this.providerType,
      lastScannedAt: lastScannedAt ?? this.lastScannedAt,
      lastScanError: lastScanError ?? this.lastScanError,
      excludedSubdirs: excludedSubdirs ?? this.excludedSubdirs,
      excludedItems: excludedItems ?? this.excludedItems,
      includedFiles: includedFiles ?? this.includedFiles,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (rootPath.present) {
      map['root_path'] = Variable<String>(rootPath.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (providerType.present) {
      map['provider_type'] = Variable<String>(providerType.value);
    }
    if (lastScannedAt.present) {
      map['last_scanned_at'] = Variable<int>(lastScannedAt.value);
    }
    if (lastScanError.present) {
      map['last_scan_error'] = Variable<String>(lastScanError.value);
    }
    if (excludedSubdirs.present) {
      map['excluded_subdirs'] = Variable<String>(excludedSubdirs.value);
    }
    if (excludedItems.present) {
      map['excluded_items'] = Variable<String>(excludedItems.value);
    }
    if (includedFiles.present) {
      map['included_files'] = Variable<String>(includedFiles.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaSourcesTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('rootPath: $rootPath, ')
          ..write('mediaType: $mediaType, ')
          ..write('providerType: $providerType, ')
          ..write('lastScannedAt: $lastScannedAt, ')
          ..write('lastScanError: $lastScanError, ')
          ..write('excludedSubdirs: $excludedSubdirs, ')
          ..write('excludedItems: $excludedItems, ')
          ..write('includedFiles: $includedFiles, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MediaItemsTableTable extends MediaItemsTable
    with TableInfo<$MediaItemsTableTable, MediaItemsTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaItemsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceUuidMeta = const VerificationMeta(
    'sourceUuid',
  );
  @override
  late final GeneratedColumn<String> sourceUuid = GeneratedColumn<String>(
    'source_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subTypeMeta = const VerificationMeta(
    'subType',
  );
  @override
  late final GeneratedColumn<String> subType = GeneratedColumn<String>(
    'sub_type',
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
  static const VerificationMeta _relativePathMeta = const VerificationMeta(
    'relativePath',
  );
  @override
  late final GeneratedColumn<String> relativePath = GeneratedColumn<String>(
    'relative_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileSizeMeta = const VerificationMeta(
    'fileSize',
  );
  @override
  late final GeneratedColumn<int> fileSize = GeneratedColumn<int>(
    'file_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fileModifiedAtMeta = const VerificationMeta(
    'fileModifiedAt',
  );
  @override
  late final GeneratedColumn<int> fileModifiedAt = GeneratedColumn<int>(
    'file_modified_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverCacheKeyMeta = const VerificationMeta(
    'coverCacheKey',
  );
  @override
  late final GeneratedColumn<String> coverCacheKey = GeneratedColumn<String>(
    'cover_cache_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _unitCountMeta = const VerificationMeta(
    'unitCount',
  );
  @override
  late final GeneratedColumn<int> unitCount = GeneratedColumn<int>(
    'unit_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastOpenedAtMeta = const VerificationMeta(
    'lastOpenedAt',
  );
  @override
  late final GeneratedColumn<int> lastOpenedAt = GeneratedColumn<int>(
    'last_opened_at',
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
  static const VerificationMeta _ratingMeta = const VerificationMeta('rating');
  @override
  late final GeneratedColumn<double> rating = GeneratedColumn<double>(
    'rating',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _originalTitleMeta = const VerificationMeta(
    'originalTitle',
  );
  @override
  late final GeneratedColumn<String> originalTitle = GeneratedColumn<String>(
    'original_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _publisherMeta = const VerificationMeta(
    'publisher',
  );
  @override
  late final GeneratedColumn<String> publisher = GeneratedColumn<String>(
    'publisher',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _userEditedFieldsMeta = const VerificationMeta(
    'userEditedFields',
  );
  @override
  late final GeneratedColumn<String> userEditedFields = GeneratedColumn<String>(
    'user_edited_fields',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _videoSeriesPathMeta = const VerificationMeta(
    'videoSeriesPath',
  );
  @override
  late final GeneratedColumn<String> videoSeriesPath = GeneratedColumn<String>(
    'video_series_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _videoSeriesRoleMeta = const VerificationMeta(
    'videoSeriesRole',
  );
  @override
  late final GeneratedColumn<String> videoSeriesRole = GeneratedColumn<String>(
    'video_series_role',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _shelfStatusMeta = const VerificationMeta(
    'shelfStatus',
  );
  @override
  late final GeneratedColumn<String> shelfStatus = GeneratedColumn<String>(
    'shelf_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('unread'),
  );
  static const VerificationMeta _userRatingMeta = const VerificationMeta(
    'userRating',
  );
  @override
  late final GeneratedColumn<int> userRating = GeneratedColumn<int>(
    'user_rating',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _audioCategoryMeta = const VerificationMeta(
    'audioCategory',
  );
  @override
  late final GeneratedColumn<String> audioCategory = GeneratedColumn<String>(
    'audio_category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('auto'),
  );
  static const VerificationMeta _tagsJsonMeta = const VerificationMeta(
    'tagsJson',
  );
  @override
  late final GeneratedColumn<String> tagsJson = GeneratedColumn<String>(
    'tags_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    sourceUuid,
    mediaType,
    subType,
    title,
    relativePath,
    fileSize,
    fileModifiedAt,
    coverCacheKey,
    unitCount,
    lastOpenedAt,
    year,
    rating,
    summary,
    originalTitle,
    author,
    publisher,
    userEditedFields,
    videoSeriesPath,
    videoSeriesRole,
    shelfStatus,
    userRating,
    audioCategory,
    tagsJson,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaItemsTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('source_uuid')) {
      context.handle(
        _sourceUuidMeta,
        sourceUuid.isAcceptableOrUnknown(data['source_uuid']!, _sourceUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceUuidMeta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaTypeMeta);
    }
    if (data.containsKey('sub_type')) {
      context.handle(
        _subTypeMeta,
        subType.isAcceptableOrUnknown(data['sub_type']!, _subTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_subTypeMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('relative_path')) {
      context.handle(
        _relativePathMeta,
        relativePath.isAcceptableOrUnknown(
          data['relative_path']!,
          _relativePathMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_relativePathMeta);
    }
    if (data.containsKey('file_size')) {
      context.handle(
        _fileSizeMeta,
        fileSize.isAcceptableOrUnknown(data['file_size']!, _fileSizeMeta),
      );
    }
    if (data.containsKey('file_modified_at')) {
      context.handle(
        _fileModifiedAtMeta,
        fileModifiedAt.isAcceptableOrUnknown(
          data['file_modified_at']!,
          _fileModifiedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_fileModifiedAtMeta);
    }
    if (data.containsKey('cover_cache_key')) {
      context.handle(
        _coverCacheKeyMeta,
        coverCacheKey.isAcceptableOrUnknown(
          data['cover_cache_key']!,
          _coverCacheKeyMeta,
        ),
      );
    }
    if (data.containsKey('unit_count')) {
      context.handle(
        _unitCountMeta,
        unitCount.isAcceptableOrUnknown(data['unit_count']!, _unitCountMeta),
      );
    }
    if (data.containsKey('last_opened_at')) {
      context.handle(
        _lastOpenedAtMeta,
        lastOpenedAt.isAcceptableOrUnknown(
          data['last_opened_at']!,
          _lastOpenedAtMeta,
        ),
      );
    }
    if (data.containsKey('year')) {
      context.handle(
        _yearMeta,
        year.isAcceptableOrUnknown(data['year']!, _yearMeta),
      );
    }
    if (data.containsKey('rating')) {
      context.handle(
        _ratingMeta,
        rating.isAcceptableOrUnknown(data['rating']!, _ratingMeta),
      );
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('original_title')) {
      context.handle(
        _originalTitleMeta,
        originalTitle.isAcceptableOrUnknown(
          data['original_title']!,
          _originalTitleMeta,
        ),
      );
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('publisher')) {
      context.handle(
        _publisherMeta,
        publisher.isAcceptableOrUnknown(data['publisher']!, _publisherMeta),
      );
    }
    if (data.containsKey('user_edited_fields')) {
      context.handle(
        _userEditedFieldsMeta,
        userEditedFields.isAcceptableOrUnknown(
          data['user_edited_fields']!,
          _userEditedFieldsMeta,
        ),
      );
    }
    if (data.containsKey('video_series_path')) {
      context.handle(
        _videoSeriesPathMeta,
        videoSeriesPath.isAcceptableOrUnknown(
          data['video_series_path']!,
          _videoSeriesPathMeta,
        ),
      );
    }
    if (data.containsKey('video_series_role')) {
      context.handle(
        _videoSeriesRoleMeta,
        videoSeriesRole.isAcceptableOrUnknown(
          data['video_series_role']!,
          _videoSeriesRoleMeta,
        ),
      );
    }
    if (data.containsKey('shelf_status')) {
      context.handle(
        _shelfStatusMeta,
        shelfStatus.isAcceptableOrUnknown(
          data['shelf_status']!,
          _shelfStatusMeta,
        ),
      );
    }
    if (data.containsKey('user_rating')) {
      context.handle(
        _userRatingMeta,
        userRating.isAcceptableOrUnknown(data['user_rating']!, _userRatingMeta),
      );
    }
    if (data.containsKey('audio_category')) {
      context.handle(
        _audioCategoryMeta,
        audioCategory.isAcceptableOrUnknown(
          data['audio_category']!,
          _audioCategoryMeta,
        ),
      );
    }
    if (data.containsKey('tags_json')) {
      context.handle(
        _tagsJsonMeta,
        tagsJson.isAcceptableOrUnknown(data['tags_json']!, _tagsJsonMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  MediaItemsTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaItemsTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      sourceUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_uuid'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      subType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sub_type'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      relativePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}relative_path'],
      )!,
      fileSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}file_size'],
      )!,
      fileModifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}file_modified_at'],
      )!,
      coverCacheKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_cache_key'],
      ),
      unitCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unit_count'],
      )!,
      lastOpenedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_opened_at'],
      ),
      year: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}year'],
      ),
      rating: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}rating'],
      ),
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      ),
      originalTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_title'],
      ),
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      publisher: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}publisher'],
      ),
      userEditedFields: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_edited_fields'],
      )!,
      videoSeriesPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}video_series_path'],
      ),
      videoSeriesRole: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}video_series_role'],
      ),
      shelfStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}shelf_status'],
      )!,
      userRating: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}user_rating'],
      )!,
      audioCategory: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}audio_category'],
      )!,
      tagsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $MediaItemsTableTable createAlias(String alias) {
    return $MediaItemsTableTable(attachedDatabase, alias);
  }
}

class MediaItemsTableData extends DataClass
    implements Insertable<MediaItemsTableData> {
  final String uuid;
  final String sourceUuid;
  final String mediaType;
  final String subType;
  final String title;
  final String relativePath;
  final int fileSize;
  final int fileModifiedAt;
  final String? coverCacheKey;
  final int unitCount;
  final int? lastOpenedAt;
  final int? year;
  final double? rating;
  final String? summary;
  final String? originalTitle;
  final String? author;
  final String? publisher;
  final String userEditedFields;
  final String? videoSeriesPath;
  final String? videoSeriesRole;
  final String shelfStatus;
  final int userRating;
  final String audioCategory;
  final String tagsJson;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const MediaItemsTableData({
    required this.uuid,
    required this.sourceUuid,
    required this.mediaType,
    required this.subType,
    required this.title,
    required this.relativePath,
    required this.fileSize,
    required this.fileModifiedAt,
    this.coverCacheKey,
    required this.unitCount,
    this.lastOpenedAt,
    this.year,
    this.rating,
    this.summary,
    this.originalTitle,
    this.author,
    this.publisher,
    required this.userEditedFields,
    this.videoSeriesPath,
    this.videoSeriesRole,
    required this.shelfStatus,
    required this.userRating,
    required this.audioCategory,
    required this.tagsJson,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['source_uuid'] = Variable<String>(sourceUuid);
    map['media_type'] = Variable<String>(mediaType);
    map['sub_type'] = Variable<String>(subType);
    map['title'] = Variable<String>(title);
    map['relative_path'] = Variable<String>(relativePath);
    map['file_size'] = Variable<int>(fileSize);
    map['file_modified_at'] = Variable<int>(fileModifiedAt);
    if (!nullToAbsent || coverCacheKey != null) {
      map['cover_cache_key'] = Variable<String>(coverCacheKey);
    }
    map['unit_count'] = Variable<int>(unitCount);
    if (!nullToAbsent || lastOpenedAt != null) {
      map['last_opened_at'] = Variable<int>(lastOpenedAt);
    }
    if (!nullToAbsent || year != null) {
      map['year'] = Variable<int>(year);
    }
    if (!nullToAbsent || rating != null) {
      map['rating'] = Variable<double>(rating);
    }
    if (!nullToAbsent || summary != null) {
      map['summary'] = Variable<String>(summary);
    }
    if (!nullToAbsent || originalTitle != null) {
      map['original_title'] = Variable<String>(originalTitle);
    }
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    if (!nullToAbsent || publisher != null) {
      map['publisher'] = Variable<String>(publisher);
    }
    map['user_edited_fields'] = Variable<String>(userEditedFields);
    if (!nullToAbsent || videoSeriesPath != null) {
      map['video_series_path'] = Variable<String>(videoSeriesPath);
    }
    if (!nullToAbsent || videoSeriesRole != null) {
      map['video_series_role'] = Variable<String>(videoSeriesRole);
    }
    map['shelf_status'] = Variable<String>(shelfStatus);
    map['user_rating'] = Variable<int>(userRating);
    map['audio_category'] = Variable<String>(audioCategory);
    map['tags_json'] = Variable<String>(tagsJson);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  MediaItemsTableCompanion toCompanion(bool nullToAbsent) {
    return MediaItemsTableCompanion(
      uuid: Value(uuid),
      sourceUuid: Value(sourceUuid),
      mediaType: Value(mediaType),
      subType: Value(subType),
      title: Value(title),
      relativePath: Value(relativePath),
      fileSize: Value(fileSize),
      fileModifiedAt: Value(fileModifiedAt),
      coverCacheKey: coverCacheKey == null && nullToAbsent
          ? const Value.absent()
          : Value(coverCacheKey),
      unitCount: Value(unitCount),
      lastOpenedAt: lastOpenedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastOpenedAt),
      year: year == null && nullToAbsent ? const Value.absent() : Value(year),
      rating: rating == null && nullToAbsent
          ? const Value.absent()
          : Value(rating),
      summary: summary == null && nullToAbsent
          ? const Value.absent()
          : Value(summary),
      originalTitle: originalTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(originalTitle),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
      publisher: publisher == null && nullToAbsent
          ? const Value.absent()
          : Value(publisher),
      userEditedFields: Value(userEditedFields),
      videoSeriesPath: videoSeriesPath == null && nullToAbsent
          ? const Value.absent()
          : Value(videoSeriesPath),
      videoSeriesRole: videoSeriesRole == null && nullToAbsent
          ? const Value.absent()
          : Value(videoSeriesRole),
      shelfStatus: Value(shelfStatus),
      userRating: Value(userRating),
      audioCategory: Value(audioCategory),
      tagsJson: Value(tagsJson),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory MediaItemsTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaItemsTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      sourceUuid: serializer.fromJson<String>(json['sourceUuid']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      subType: serializer.fromJson<String>(json['subType']),
      title: serializer.fromJson<String>(json['title']),
      relativePath: serializer.fromJson<String>(json['relativePath']),
      fileSize: serializer.fromJson<int>(json['fileSize']),
      fileModifiedAt: serializer.fromJson<int>(json['fileModifiedAt']),
      coverCacheKey: serializer.fromJson<String?>(json['coverCacheKey']),
      unitCount: serializer.fromJson<int>(json['unitCount']),
      lastOpenedAt: serializer.fromJson<int?>(json['lastOpenedAt']),
      year: serializer.fromJson<int?>(json['year']),
      rating: serializer.fromJson<double?>(json['rating']),
      summary: serializer.fromJson<String?>(json['summary']),
      originalTitle: serializer.fromJson<String?>(json['originalTitle']),
      author: serializer.fromJson<String?>(json['author']),
      publisher: serializer.fromJson<String?>(json['publisher']),
      userEditedFields: serializer.fromJson<String>(json['userEditedFields']),
      videoSeriesPath: serializer.fromJson<String?>(json['videoSeriesPath']),
      videoSeriesRole: serializer.fromJson<String?>(json['videoSeriesRole']),
      shelfStatus: serializer.fromJson<String>(json['shelfStatus']),
      userRating: serializer.fromJson<int>(json['userRating']),
      audioCategory: serializer.fromJson<String>(json['audioCategory']),
      tagsJson: serializer.fromJson<String>(json['tagsJson']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'sourceUuid': serializer.toJson<String>(sourceUuid),
      'mediaType': serializer.toJson<String>(mediaType),
      'subType': serializer.toJson<String>(subType),
      'title': serializer.toJson<String>(title),
      'relativePath': serializer.toJson<String>(relativePath),
      'fileSize': serializer.toJson<int>(fileSize),
      'fileModifiedAt': serializer.toJson<int>(fileModifiedAt),
      'coverCacheKey': serializer.toJson<String?>(coverCacheKey),
      'unitCount': serializer.toJson<int>(unitCount),
      'lastOpenedAt': serializer.toJson<int?>(lastOpenedAt),
      'year': serializer.toJson<int?>(year),
      'rating': serializer.toJson<double?>(rating),
      'summary': serializer.toJson<String?>(summary),
      'originalTitle': serializer.toJson<String?>(originalTitle),
      'author': serializer.toJson<String?>(author),
      'publisher': serializer.toJson<String?>(publisher),
      'userEditedFields': serializer.toJson<String>(userEditedFields),
      'videoSeriesPath': serializer.toJson<String?>(videoSeriesPath),
      'videoSeriesRole': serializer.toJson<String?>(videoSeriesRole),
      'shelfStatus': serializer.toJson<String>(shelfStatus),
      'userRating': serializer.toJson<int>(userRating),
      'audioCategory': serializer.toJson<String>(audioCategory),
      'tagsJson': serializer.toJson<String>(tagsJson),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  MediaItemsTableData copyWith({
    String? uuid,
    String? sourceUuid,
    String? mediaType,
    String? subType,
    String? title,
    String? relativePath,
    int? fileSize,
    int? fileModifiedAt,
    Value<String?> coverCacheKey = const Value.absent(),
    int? unitCount,
    Value<int?> lastOpenedAt = const Value.absent(),
    Value<int?> year = const Value.absent(),
    Value<double?> rating = const Value.absent(),
    Value<String?> summary = const Value.absent(),
    Value<String?> originalTitle = const Value.absent(),
    Value<String?> author = const Value.absent(),
    Value<String?> publisher = const Value.absent(),
    String? userEditedFields,
    Value<String?> videoSeriesPath = const Value.absent(),
    Value<String?> videoSeriesRole = const Value.absent(),
    String? shelfStatus,
    int? userRating,
    String? audioCategory,
    String? tagsJson,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => MediaItemsTableData(
    uuid: uuid ?? this.uuid,
    sourceUuid: sourceUuid ?? this.sourceUuid,
    mediaType: mediaType ?? this.mediaType,
    subType: subType ?? this.subType,
    title: title ?? this.title,
    relativePath: relativePath ?? this.relativePath,
    fileSize: fileSize ?? this.fileSize,
    fileModifiedAt: fileModifiedAt ?? this.fileModifiedAt,
    coverCacheKey: coverCacheKey.present
        ? coverCacheKey.value
        : this.coverCacheKey,
    unitCount: unitCount ?? this.unitCount,
    lastOpenedAt: lastOpenedAt.present ? lastOpenedAt.value : this.lastOpenedAt,
    year: year.present ? year.value : this.year,
    rating: rating.present ? rating.value : this.rating,
    summary: summary.present ? summary.value : this.summary,
    originalTitle: originalTitle.present
        ? originalTitle.value
        : this.originalTitle,
    author: author.present ? author.value : this.author,
    publisher: publisher.present ? publisher.value : this.publisher,
    userEditedFields: userEditedFields ?? this.userEditedFields,
    videoSeriesPath: videoSeriesPath.present
        ? videoSeriesPath.value
        : this.videoSeriesPath,
    videoSeriesRole: videoSeriesRole.present
        ? videoSeriesRole.value
        : this.videoSeriesRole,
    shelfStatus: shelfStatus ?? this.shelfStatus,
    userRating: userRating ?? this.userRating,
    audioCategory: audioCategory ?? this.audioCategory,
    tagsJson: tagsJson ?? this.tagsJson,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  MediaItemsTableData copyWithCompanion(MediaItemsTableCompanion data) {
    return MediaItemsTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      sourceUuid: data.sourceUuid.present
          ? data.sourceUuid.value
          : this.sourceUuid,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      subType: data.subType.present ? data.subType.value : this.subType,
      title: data.title.present ? data.title.value : this.title,
      relativePath: data.relativePath.present
          ? data.relativePath.value
          : this.relativePath,
      fileSize: data.fileSize.present ? data.fileSize.value : this.fileSize,
      fileModifiedAt: data.fileModifiedAt.present
          ? data.fileModifiedAt.value
          : this.fileModifiedAt,
      coverCacheKey: data.coverCacheKey.present
          ? data.coverCacheKey.value
          : this.coverCacheKey,
      unitCount: data.unitCount.present ? data.unitCount.value : this.unitCount,
      lastOpenedAt: data.lastOpenedAt.present
          ? data.lastOpenedAt.value
          : this.lastOpenedAt,
      year: data.year.present ? data.year.value : this.year,
      rating: data.rating.present ? data.rating.value : this.rating,
      summary: data.summary.present ? data.summary.value : this.summary,
      originalTitle: data.originalTitle.present
          ? data.originalTitle.value
          : this.originalTitle,
      author: data.author.present ? data.author.value : this.author,
      publisher: data.publisher.present ? data.publisher.value : this.publisher,
      userEditedFields: data.userEditedFields.present
          ? data.userEditedFields.value
          : this.userEditedFields,
      videoSeriesPath: data.videoSeriesPath.present
          ? data.videoSeriesPath.value
          : this.videoSeriesPath,
      videoSeriesRole: data.videoSeriesRole.present
          ? data.videoSeriesRole.value
          : this.videoSeriesRole,
      shelfStatus: data.shelfStatus.present
          ? data.shelfStatus.value
          : this.shelfStatus,
      userRating: data.userRating.present
          ? data.userRating.value
          : this.userRating,
      audioCategory: data.audioCategory.present
          ? data.audioCategory.value
          : this.audioCategory,
      tagsJson: data.tagsJson.present ? data.tagsJson.value : this.tagsJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaItemsTableData(')
          ..write('uuid: $uuid, ')
          ..write('sourceUuid: $sourceUuid, ')
          ..write('mediaType: $mediaType, ')
          ..write('subType: $subType, ')
          ..write('title: $title, ')
          ..write('relativePath: $relativePath, ')
          ..write('fileSize: $fileSize, ')
          ..write('fileModifiedAt: $fileModifiedAt, ')
          ..write('coverCacheKey: $coverCacheKey, ')
          ..write('unitCount: $unitCount, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('year: $year, ')
          ..write('rating: $rating, ')
          ..write('summary: $summary, ')
          ..write('originalTitle: $originalTitle, ')
          ..write('author: $author, ')
          ..write('publisher: $publisher, ')
          ..write('userEditedFields: $userEditedFields, ')
          ..write('videoSeriesPath: $videoSeriesPath, ')
          ..write('videoSeriesRole: $videoSeriesRole, ')
          ..write('shelfStatus: $shelfStatus, ')
          ..write('userRating: $userRating, ')
          ..write('audioCategory: $audioCategory, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    uuid,
    sourceUuid,
    mediaType,
    subType,
    title,
    relativePath,
    fileSize,
    fileModifiedAt,
    coverCacheKey,
    unitCount,
    lastOpenedAt,
    year,
    rating,
    summary,
    originalTitle,
    author,
    publisher,
    userEditedFields,
    videoSeriesPath,
    videoSeriesRole,
    shelfStatus,
    userRating,
    audioCategory,
    tagsJson,
    createdAt,
    updatedAt,
    isDeleted,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaItemsTableData &&
          other.uuid == this.uuid &&
          other.sourceUuid == this.sourceUuid &&
          other.mediaType == this.mediaType &&
          other.subType == this.subType &&
          other.title == this.title &&
          other.relativePath == this.relativePath &&
          other.fileSize == this.fileSize &&
          other.fileModifiedAt == this.fileModifiedAt &&
          other.coverCacheKey == this.coverCacheKey &&
          other.unitCount == this.unitCount &&
          other.lastOpenedAt == this.lastOpenedAt &&
          other.year == this.year &&
          other.rating == this.rating &&
          other.summary == this.summary &&
          other.originalTitle == this.originalTitle &&
          other.author == this.author &&
          other.publisher == this.publisher &&
          other.userEditedFields == this.userEditedFields &&
          other.videoSeriesPath == this.videoSeriesPath &&
          other.videoSeriesRole == this.videoSeriesRole &&
          other.shelfStatus == this.shelfStatus &&
          other.userRating == this.userRating &&
          other.audioCategory == this.audioCategory &&
          other.tagsJson == this.tagsJson &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class MediaItemsTableCompanion extends UpdateCompanion<MediaItemsTableData> {
  final Value<String> uuid;
  final Value<String> sourceUuid;
  final Value<String> mediaType;
  final Value<String> subType;
  final Value<String> title;
  final Value<String> relativePath;
  final Value<int> fileSize;
  final Value<int> fileModifiedAt;
  final Value<String?> coverCacheKey;
  final Value<int> unitCount;
  final Value<int?> lastOpenedAt;
  final Value<int?> year;
  final Value<double?> rating;
  final Value<String?> summary;
  final Value<String?> originalTitle;
  final Value<String?> author;
  final Value<String?> publisher;
  final Value<String> userEditedFields;
  final Value<String?> videoSeriesPath;
  final Value<String?> videoSeriesRole;
  final Value<String> shelfStatus;
  final Value<int> userRating;
  final Value<String> audioCategory;
  final Value<String> tagsJson;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const MediaItemsTableCompanion({
    this.uuid = const Value.absent(),
    this.sourceUuid = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.subType = const Value.absent(),
    this.title = const Value.absent(),
    this.relativePath = const Value.absent(),
    this.fileSize = const Value.absent(),
    this.fileModifiedAt = const Value.absent(),
    this.coverCacheKey = const Value.absent(),
    this.unitCount = const Value.absent(),
    this.lastOpenedAt = const Value.absent(),
    this.year = const Value.absent(),
    this.rating = const Value.absent(),
    this.summary = const Value.absent(),
    this.originalTitle = const Value.absent(),
    this.author = const Value.absent(),
    this.publisher = const Value.absent(),
    this.userEditedFields = const Value.absent(),
    this.videoSeriesPath = const Value.absent(),
    this.videoSeriesRole = const Value.absent(),
    this.shelfStatus = const Value.absent(),
    this.userRating = const Value.absent(),
    this.audioCategory = const Value.absent(),
    this.tagsJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MediaItemsTableCompanion.insert({
    required String uuid,
    required String sourceUuid,
    required String mediaType,
    required String subType,
    required String title,
    required String relativePath,
    this.fileSize = const Value.absent(),
    required int fileModifiedAt,
    this.coverCacheKey = const Value.absent(),
    this.unitCount = const Value.absent(),
    this.lastOpenedAt = const Value.absent(),
    this.year = const Value.absent(),
    this.rating = const Value.absent(),
    this.summary = const Value.absent(),
    this.originalTitle = const Value.absent(),
    this.author = const Value.absent(),
    this.publisher = const Value.absent(),
    this.userEditedFields = const Value.absent(),
    this.videoSeriesPath = const Value.absent(),
    this.videoSeriesRole = const Value.absent(),
    this.shelfStatus = const Value.absent(),
    this.userRating = const Value.absent(),
    this.audioCategory = const Value.absent(),
    this.tagsJson = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       sourceUuid = Value(sourceUuid),
       mediaType = Value(mediaType),
       subType = Value(subType),
       title = Value(title),
       relativePath = Value(relativePath),
       fileModifiedAt = Value(fileModifiedAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MediaItemsTableData> custom({
    Expression<String>? uuid,
    Expression<String>? sourceUuid,
    Expression<String>? mediaType,
    Expression<String>? subType,
    Expression<String>? title,
    Expression<String>? relativePath,
    Expression<int>? fileSize,
    Expression<int>? fileModifiedAt,
    Expression<String>? coverCacheKey,
    Expression<int>? unitCount,
    Expression<int>? lastOpenedAt,
    Expression<int>? year,
    Expression<double>? rating,
    Expression<String>? summary,
    Expression<String>? originalTitle,
    Expression<String>? author,
    Expression<String>? publisher,
    Expression<String>? userEditedFields,
    Expression<String>? videoSeriesPath,
    Expression<String>? videoSeriesRole,
    Expression<String>? shelfStatus,
    Expression<int>? userRating,
    Expression<String>? audioCategory,
    Expression<String>? tagsJson,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (sourceUuid != null) 'source_uuid': sourceUuid,
      if (mediaType != null) 'media_type': mediaType,
      if (subType != null) 'sub_type': subType,
      if (title != null) 'title': title,
      if (relativePath != null) 'relative_path': relativePath,
      if (fileSize != null) 'file_size': fileSize,
      if (fileModifiedAt != null) 'file_modified_at': fileModifiedAt,
      if (coverCacheKey != null) 'cover_cache_key': coverCacheKey,
      if (unitCount != null) 'unit_count': unitCount,
      if (lastOpenedAt != null) 'last_opened_at': lastOpenedAt,
      if (year != null) 'year': year,
      if (rating != null) 'rating': rating,
      if (summary != null) 'summary': summary,
      if (originalTitle != null) 'original_title': originalTitle,
      if (author != null) 'author': author,
      if (publisher != null) 'publisher': publisher,
      if (userEditedFields != null) 'user_edited_fields': userEditedFields,
      if (videoSeriesPath != null) 'video_series_path': videoSeriesPath,
      if (videoSeriesRole != null) 'video_series_role': videoSeriesRole,
      if (shelfStatus != null) 'shelf_status': shelfStatus,
      if (userRating != null) 'user_rating': userRating,
      if (audioCategory != null) 'audio_category': audioCategory,
      if (tagsJson != null) 'tags_json': tagsJson,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MediaItemsTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? sourceUuid,
    Value<String>? mediaType,
    Value<String>? subType,
    Value<String>? title,
    Value<String>? relativePath,
    Value<int>? fileSize,
    Value<int>? fileModifiedAt,
    Value<String?>? coverCacheKey,
    Value<int>? unitCount,
    Value<int?>? lastOpenedAt,
    Value<int?>? year,
    Value<double?>? rating,
    Value<String?>? summary,
    Value<String?>? originalTitle,
    Value<String?>? author,
    Value<String?>? publisher,
    Value<String>? userEditedFields,
    Value<String?>? videoSeriesPath,
    Value<String?>? videoSeriesRole,
    Value<String>? shelfStatus,
    Value<int>? userRating,
    Value<String>? audioCategory,
    Value<String>? tagsJson,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return MediaItemsTableCompanion(
      uuid: uuid ?? this.uuid,
      sourceUuid: sourceUuid ?? this.sourceUuid,
      mediaType: mediaType ?? this.mediaType,
      subType: subType ?? this.subType,
      title: title ?? this.title,
      relativePath: relativePath ?? this.relativePath,
      fileSize: fileSize ?? this.fileSize,
      fileModifiedAt: fileModifiedAt ?? this.fileModifiedAt,
      coverCacheKey: coverCacheKey ?? this.coverCacheKey,
      unitCount: unitCount ?? this.unitCount,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      year: year ?? this.year,
      rating: rating ?? this.rating,
      summary: summary ?? this.summary,
      originalTitle: originalTitle ?? this.originalTitle,
      author: author ?? this.author,
      publisher: publisher ?? this.publisher,
      userEditedFields: userEditedFields ?? this.userEditedFields,
      videoSeriesPath: videoSeriesPath ?? this.videoSeriesPath,
      videoSeriesRole: videoSeriesRole ?? this.videoSeriesRole,
      shelfStatus: shelfStatus ?? this.shelfStatus,
      userRating: userRating ?? this.userRating,
      audioCategory: audioCategory ?? this.audioCategory,
      tagsJson: tagsJson ?? this.tagsJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (sourceUuid.present) {
      map['source_uuid'] = Variable<String>(sourceUuid.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (subType.present) {
      map['sub_type'] = Variable<String>(subType.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (relativePath.present) {
      map['relative_path'] = Variable<String>(relativePath.value);
    }
    if (fileSize.present) {
      map['file_size'] = Variable<int>(fileSize.value);
    }
    if (fileModifiedAt.present) {
      map['file_modified_at'] = Variable<int>(fileModifiedAt.value);
    }
    if (coverCacheKey.present) {
      map['cover_cache_key'] = Variable<String>(coverCacheKey.value);
    }
    if (unitCount.present) {
      map['unit_count'] = Variable<int>(unitCount.value);
    }
    if (lastOpenedAt.present) {
      map['last_opened_at'] = Variable<int>(lastOpenedAt.value);
    }
    if (year.present) {
      map['year'] = Variable<int>(year.value);
    }
    if (rating.present) {
      map['rating'] = Variable<double>(rating.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (originalTitle.present) {
      map['original_title'] = Variable<String>(originalTitle.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (publisher.present) {
      map['publisher'] = Variable<String>(publisher.value);
    }
    if (userEditedFields.present) {
      map['user_edited_fields'] = Variable<String>(userEditedFields.value);
    }
    if (videoSeriesPath.present) {
      map['video_series_path'] = Variable<String>(videoSeriesPath.value);
    }
    if (videoSeriesRole.present) {
      map['video_series_role'] = Variable<String>(videoSeriesRole.value);
    }
    if (shelfStatus.present) {
      map['shelf_status'] = Variable<String>(shelfStatus.value);
    }
    if (userRating.present) {
      map['user_rating'] = Variable<int>(userRating.value);
    }
    if (audioCategory.present) {
      map['audio_category'] = Variable<String>(audioCategory.value);
    }
    if (tagsJson.present) {
      map['tags_json'] = Variable<String>(tagsJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaItemsTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('sourceUuid: $sourceUuid, ')
          ..write('mediaType: $mediaType, ')
          ..write('subType: $subType, ')
          ..write('title: $title, ')
          ..write('relativePath: $relativePath, ')
          ..write('fileSize: $fileSize, ')
          ..write('fileModifiedAt: $fileModifiedAt, ')
          ..write('coverCacheKey: $coverCacheKey, ')
          ..write('unitCount: $unitCount, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('year: $year, ')
          ..write('rating: $rating, ')
          ..write('summary: $summary, ')
          ..write('originalTitle: $originalTitle, ')
          ..write('author: $author, ')
          ..write('publisher: $publisher, ')
          ..write('userEditedFields: $userEditedFields, ')
          ..write('videoSeriesPath: $videoSeriesPath, ')
          ..write('videoSeriesRole: $videoSeriesRole, ')
          ..write('shelfStatus: $shelfStatus, ')
          ..write('userRating: $userRating, ')
          ..write('audioCategory: $audioCategory, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MediaChaptersTableTable extends MediaChaptersTable
    with TableInfo<$MediaChaptersTableTable, MediaChaptersTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaChaptersTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaItemUuidMeta = const VerificationMeta(
    'mediaItemUuid',
  );
  @override
  late final GeneratedColumn<String> mediaItemUuid = GeneratedColumn<String>(
    'media_item_uuid',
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
  static const VerificationMeta _relativePathMeta = const VerificationMeta(
    'relativePath',
  );
  @override
  late final GeneratedColumn<String> relativePath = GeneratedColumn<String>(
    'relative_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _containerTypeMeta = const VerificationMeta(
    'containerType',
  );
  @override
  late final GeneratedColumn<String> containerType = GeneratedColumn<String>(
    'container_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortIndexMeta = const VerificationMeta(
    'sortIndex',
  );
  @override
  late final GeneratedColumn<int> sortIndex = GeneratedColumn<int>(
    'sort_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fileSizeMeta = const VerificationMeta(
    'fileSize',
  );
  @override
  late final GeneratedColumn<int> fileSize = GeneratedColumn<int>(
    'file_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fileModifiedAtMeta = const VerificationMeta(
    'fileModifiedAt',
  );
  @override
  late final GeneratedColumn<int> fileModifiedAt = GeneratedColumn<int>(
    'file_modified_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pageCountMeta = const VerificationMeta(
    'pageCount',
  );
  @override
  late final GeneratedColumn<int> pageCount = GeneratedColumn<int>(
    'page_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _coverCacheKeyMeta = const VerificationMeta(
    'coverCacheKey',
  );
  @override
  late final GeneratedColumn<String> coverCacheKey = GeneratedColumn<String>(
    'cover_cache_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _seasonNumberMeta = const VerificationMeta(
    'seasonNumber',
  );
  @override
  late final GeneratedColumn<int> seasonNumber = GeneratedColumn<int>(
    'season_number',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _episodeNumberMeta = const VerificationMeta(
    'episodeNumber',
  );
  @override
  late final GeneratedColumn<int> episodeNumber = GeneratedColumn<int>(
    'episode_number',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _seasonNameMeta = const VerificationMeta(
    'seasonName',
  );
  @override
  late final GeneratedColumn<String> seasonName = GeneratedColumn<String>(
    'season_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    mediaItemUuid,
    title,
    relativePath,
    containerType,
    sortIndex,
    fileSize,
    fileModifiedAt,
    pageCount,
    coverCacheKey,
    summary,
    seasonNumber,
    episodeNumber,
    seasonName,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media_chapters';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaChaptersTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('media_item_uuid')) {
      context.handle(
        _mediaItemUuidMeta,
        mediaItemUuid.isAcceptableOrUnknown(
          data['media_item_uuid']!,
          _mediaItemUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaItemUuidMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('relative_path')) {
      context.handle(
        _relativePathMeta,
        relativePath.isAcceptableOrUnknown(
          data['relative_path']!,
          _relativePathMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_relativePathMeta);
    }
    if (data.containsKey('container_type')) {
      context.handle(
        _containerTypeMeta,
        containerType.isAcceptableOrUnknown(
          data['container_type']!,
          _containerTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_containerTypeMeta);
    }
    if (data.containsKey('sort_index')) {
      context.handle(
        _sortIndexMeta,
        sortIndex.isAcceptableOrUnknown(data['sort_index']!, _sortIndexMeta),
      );
    }
    if (data.containsKey('file_size')) {
      context.handle(
        _fileSizeMeta,
        fileSize.isAcceptableOrUnknown(data['file_size']!, _fileSizeMeta),
      );
    }
    if (data.containsKey('file_modified_at')) {
      context.handle(
        _fileModifiedAtMeta,
        fileModifiedAt.isAcceptableOrUnknown(
          data['file_modified_at']!,
          _fileModifiedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_fileModifiedAtMeta);
    }
    if (data.containsKey('page_count')) {
      context.handle(
        _pageCountMeta,
        pageCount.isAcceptableOrUnknown(data['page_count']!, _pageCountMeta),
      );
    }
    if (data.containsKey('cover_cache_key')) {
      context.handle(
        _coverCacheKeyMeta,
        coverCacheKey.isAcceptableOrUnknown(
          data['cover_cache_key']!,
          _coverCacheKeyMeta,
        ),
      );
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('season_number')) {
      context.handle(
        _seasonNumberMeta,
        seasonNumber.isAcceptableOrUnknown(
          data['season_number']!,
          _seasonNumberMeta,
        ),
      );
    }
    if (data.containsKey('episode_number')) {
      context.handle(
        _episodeNumberMeta,
        episodeNumber.isAcceptableOrUnknown(
          data['episode_number']!,
          _episodeNumberMeta,
        ),
      );
    }
    if (data.containsKey('season_name')) {
      context.handle(
        _seasonNameMeta,
        seasonName.isAcceptableOrUnknown(data['season_name']!, _seasonNameMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  MediaChaptersTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaChaptersTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      mediaItemUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_item_uuid'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      relativePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}relative_path'],
      )!,
      containerType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}container_type'],
      )!,
      sortIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_index'],
      )!,
      fileSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}file_size'],
      )!,
      fileModifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}file_modified_at'],
      )!,
      pageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_count'],
      )!,
      coverCacheKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_cache_key'],
      ),
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      ),
      seasonNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}season_number'],
      ),
      episodeNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}episode_number'],
      ),
      seasonName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}season_name'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $MediaChaptersTableTable createAlias(String alias) {
    return $MediaChaptersTableTable(attachedDatabase, alias);
  }
}

class MediaChaptersTableData extends DataClass
    implements Insertable<MediaChaptersTableData> {
  final String uuid;
  final String mediaItemUuid;
  final String title;
  final String relativePath;
  final String containerType;
  final int sortIndex;
  final int fileSize;
  final int fileModifiedAt;
  final int pageCount;
  final String? coverCacheKey;
  final String? summary;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? seasonName;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const MediaChaptersTableData({
    required this.uuid,
    required this.mediaItemUuid,
    required this.title,
    required this.relativePath,
    required this.containerType,
    required this.sortIndex,
    required this.fileSize,
    required this.fileModifiedAt,
    required this.pageCount,
    this.coverCacheKey,
    this.summary,
    this.seasonNumber,
    this.episodeNumber,
    this.seasonName,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['media_item_uuid'] = Variable<String>(mediaItemUuid);
    map['title'] = Variable<String>(title);
    map['relative_path'] = Variable<String>(relativePath);
    map['container_type'] = Variable<String>(containerType);
    map['sort_index'] = Variable<int>(sortIndex);
    map['file_size'] = Variable<int>(fileSize);
    map['file_modified_at'] = Variable<int>(fileModifiedAt);
    map['page_count'] = Variable<int>(pageCount);
    if (!nullToAbsent || coverCacheKey != null) {
      map['cover_cache_key'] = Variable<String>(coverCacheKey);
    }
    if (!nullToAbsent || summary != null) {
      map['summary'] = Variable<String>(summary);
    }
    if (!nullToAbsent || seasonNumber != null) {
      map['season_number'] = Variable<int>(seasonNumber);
    }
    if (!nullToAbsent || episodeNumber != null) {
      map['episode_number'] = Variable<int>(episodeNumber);
    }
    if (!nullToAbsent || seasonName != null) {
      map['season_name'] = Variable<String>(seasonName);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  MediaChaptersTableCompanion toCompanion(bool nullToAbsent) {
    return MediaChaptersTableCompanion(
      uuid: Value(uuid),
      mediaItemUuid: Value(mediaItemUuid),
      title: Value(title),
      relativePath: Value(relativePath),
      containerType: Value(containerType),
      sortIndex: Value(sortIndex),
      fileSize: Value(fileSize),
      fileModifiedAt: Value(fileModifiedAt),
      pageCount: Value(pageCount),
      coverCacheKey: coverCacheKey == null && nullToAbsent
          ? const Value.absent()
          : Value(coverCacheKey),
      summary: summary == null && nullToAbsent
          ? const Value.absent()
          : Value(summary),
      seasonNumber: seasonNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(seasonNumber),
      episodeNumber: episodeNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(episodeNumber),
      seasonName: seasonName == null && nullToAbsent
          ? const Value.absent()
          : Value(seasonName),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory MediaChaptersTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaChaptersTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      mediaItemUuid: serializer.fromJson<String>(json['mediaItemUuid']),
      title: serializer.fromJson<String>(json['title']),
      relativePath: serializer.fromJson<String>(json['relativePath']),
      containerType: serializer.fromJson<String>(json['containerType']),
      sortIndex: serializer.fromJson<int>(json['sortIndex']),
      fileSize: serializer.fromJson<int>(json['fileSize']),
      fileModifiedAt: serializer.fromJson<int>(json['fileModifiedAt']),
      pageCount: serializer.fromJson<int>(json['pageCount']),
      coverCacheKey: serializer.fromJson<String?>(json['coverCacheKey']),
      summary: serializer.fromJson<String?>(json['summary']),
      seasonNumber: serializer.fromJson<int?>(json['seasonNumber']),
      episodeNumber: serializer.fromJson<int?>(json['episodeNumber']),
      seasonName: serializer.fromJson<String?>(json['seasonName']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'mediaItemUuid': serializer.toJson<String>(mediaItemUuid),
      'title': serializer.toJson<String>(title),
      'relativePath': serializer.toJson<String>(relativePath),
      'containerType': serializer.toJson<String>(containerType),
      'sortIndex': serializer.toJson<int>(sortIndex),
      'fileSize': serializer.toJson<int>(fileSize),
      'fileModifiedAt': serializer.toJson<int>(fileModifiedAt),
      'pageCount': serializer.toJson<int>(pageCount),
      'coverCacheKey': serializer.toJson<String?>(coverCacheKey),
      'summary': serializer.toJson<String?>(summary),
      'seasonNumber': serializer.toJson<int?>(seasonNumber),
      'episodeNumber': serializer.toJson<int?>(episodeNumber),
      'seasonName': serializer.toJson<String?>(seasonName),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  MediaChaptersTableData copyWith({
    String? uuid,
    String? mediaItemUuid,
    String? title,
    String? relativePath,
    String? containerType,
    int? sortIndex,
    int? fileSize,
    int? fileModifiedAt,
    int? pageCount,
    Value<String?> coverCacheKey = const Value.absent(),
    Value<String?> summary = const Value.absent(),
    Value<int?> seasonNumber = const Value.absent(),
    Value<int?> episodeNumber = const Value.absent(),
    Value<String?> seasonName = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => MediaChaptersTableData(
    uuid: uuid ?? this.uuid,
    mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
    title: title ?? this.title,
    relativePath: relativePath ?? this.relativePath,
    containerType: containerType ?? this.containerType,
    sortIndex: sortIndex ?? this.sortIndex,
    fileSize: fileSize ?? this.fileSize,
    fileModifiedAt: fileModifiedAt ?? this.fileModifiedAt,
    pageCount: pageCount ?? this.pageCount,
    coverCacheKey: coverCacheKey.present
        ? coverCacheKey.value
        : this.coverCacheKey,
    summary: summary.present ? summary.value : this.summary,
    seasonNumber: seasonNumber.present ? seasonNumber.value : this.seasonNumber,
    episodeNumber: episodeNumber.present
        ? episodeNumber.value
        : this.episodeNumber,
    seasonName: seasonName.present ? seasonName.value : this.seasonName,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  MediaChaptersTableData copyWithCompanion(MediaChaptersTableCompanion data) {
    return MediaChaptersTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      mediaItemUuid: data.mediaItemUuid.present
          ? data.mediaItemUuid.value
          : this.mediaItemUuid,
      title: data.title.present ? data.title.value : this.title,
      relativePath: data.relativePath.present
          ? data.relativePath.value
          : this.relativePath,
      containerType: data.containerType.present
          ? data.containerType.value
          : this.containerType,
      sortIndex: data.sortIndex.present ? data.sortIndex.value : this.sortIndex,
      fileSize: data.fileSize.present ? data.fileSize.value : this.fileSize,
      fileModifiedAt: data.fileModifiedAt.present
          ? data.fileModifiedAt.value
          : this.fileModifiedAt,
      pageCount: data.pageCount.present ? data.pageCount.value : this.pageCount,
      coverCacheKey: data.coverCacheKey.present
          ? data.coverCacheKey.value
          : this.coverCacheKey,
      summary: data.summary.present ? data.summary.value : this.summary,
      seasonNumber: data.seasonNumber.present
          ? data.seasonNumber.value
          : this.seasonNumber,
      episodeNumber: data.episodeNumber.present
          ? data.episodeNumber.value
          : this.episodeNumber,
      seasonName: data.seasonName.present
          ? data.seasonName.value
          : this.seasonName,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaChaptersTableData(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('title: $title, ')
          ..write('relativePath: $relativePath, ')
          ..write('containerType: $containerType, ')
          ..write('sortIndex: $sortIndex, ')
          ..write('fileSize: $fileSize, ')
          ..write('fileModifiedAt: $fileModifiedAt, ')
          ..write('pageCount: $pageCount, ')
          ..write('coverCacheKey: $coverCacheKey, ')
          ..write('summary: $summary, ')
          ..write('seasonNumber: $seasonNumber, ')
          ..write('episodeNumber: $episodeNumber, ')
          ..write('seasonName: $seasonName, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    mediaItemUuid,
    title,
    relativePath,
    containerType,
    sortIndex,
    fileSize,
    fileModifiedAt,
    pageCount,
    coverCacheKey,
    summary,
    seasonNumber,
    episodeNumber,
    seasonName,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaChaptersTableData &&
          other.uuid == this.uuid &&
          other.mediaItemUuid == this.mediaItemUuid &&
          other.title == this.title &&
          other.relativePath == this.relativePath &&
          other.containerType == this.containerType &&
          other.sortIndex == this.sortIndex &&
          other.fileSize == this.fileSize &&
          other.fileModifiedAt == this.fileModifiedAt &&
          other.pageCount == this.pageCount &&
          other.coverCacheKey == this.coverCacheKey &&
          other.summary == this.summary &&
          other.seasonNumber == this.seasonNumber &&
          other.episodeNumber == this.episodeNumber &&
          other.seasonName == this.seasonName &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class MediaChaptersTableCompanion
    extends UpdateCompanion<MediaChaptersTableData> {
  final Value<String> uuid;
  final Value<String> mediaItemUuid;
  final Value<String> title;
  final Value<String> relativePath;
  final Value<String> containerType;
  final Value<int> sortIndex;
  final Value<int> fileSize;
  final Value<int> fileModifiedAt;
  final Value<int> pageCount;
  final Value<String?> coverCacheKey;
  final Value<String?> summary;
  final Value<int?> seasonNumber;
  final Value<int?> episodeNumber;
  final Value<String?> seasonName;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const MediaChaptersTableCompanion({
    this.uuid = const Value.absent(),
    this.mediaItemUuid = const Value.absent(),
    this.title = const Value.absent(),
    this.relativePath = const Value.absent(),
    this.containerType = const Value.absent(),
    this.sortIndex = const Value.absent(),
    this.fileSize = const Value.absent(),
    this.fileModifiedAt = const Value.absent(),
    this.pageCount = const Value.absent(),
    this.coverCacheKey = const Value.absent(),
    this.summary = const Value.absent(),
    this.seasonNumber = const Value.absent(),
    this.episodeNumber = const Value.absent(),
    this.seasonName = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MediaChaptersTableCompanion.insert({
    required String uuid,
    required String mediaItemUuid,
    required String title,
    required String relativePath,
    required String containerType,
    this.sortIndex = const Value.absent(),
    this.fileSize = const Value.absent(),
    required int fileModifiedAt,
    this.pageCount = const Value.absent(),
    this.coverCacheKey = const Value.absent(),
    this.summary = const Value.absent(),
    this.seasonNumber = const Value.absent(),
    this.episodeNumber = const Value.absent(),
    this.seasonName = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       mediaItemUuid = Value(mediaItemUuid),
       title = Value(title),
       relativePath = Value(relativePath),
       containerType = Value(containerType),
       fileModifiedAt = Value(fileModifiedAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MediaChaptersTableData> custom({
    Expression<String>? uuid,
    Expression<String>? mediaItemUuid,
    Expression<String>? title,
    Expression<String>? relativePath,
    Expression<String>? containerType,
    Expression<int>? sortIndex,
    Expression<int>? fileSize,
    Expression<int>? fileModifiedAt,
    Expression<int>? pageCount,
    Expression<String>? coverCacheKey,
    Expression<String>? summary,
    Expression<int>? seasonNumber,
    Expression<int>? episodeNumber,
    Expression<String>? seasonName,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (mediaItemUuid != null) 'media_item_uuid': mediaItemUuid,
      if (title != null) 'title': title,
      if (relativePath != null) 'relative_path': relativePath,
      if (containerType != null) 'container_type': containerType,
      if (sortIndex != null) 'sort_index': sortIndex,
      if (fileSize != null) 'file_size': fileSize,
      if (fileModifiedAt != null) 'file_modified_at': fileModifiedAt,
      if (pageCount != null) 'page_count': pageCount,
      if (coverCacheKey != null) 'cover_cache_key': coverCacheKey,
      if (summary != null) 'summary': summary,
      if (seasonNumber != null) 'season_number': seasonNumber,
      if (episodeNumber != null) 'episode_number': episodeNumber,
      if (seasonName != null) 'season_name': seasonName,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MediaChaptersTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? mediaItemUuid,
    Value<String>? title,
    Value<String>? relativePath,
    Value<String>? containerType,
    Value<int>? sortIndex,
    Value<int>? fileSize,
    Value<int>? fileModifiedAt,
    Value<int>? pageCount,
    Value<String?>? coverCacheKey,
    Value<String?>? summary,
    Value<int?>? seasonNumber,
    Value<int?>? episodeNumber,
    Value<String?>? seasonName,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return MediaChaptersTableCompanion(
      uuid: uuid ?? this.uuid,
      mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
      title: title ?? this.title,
      relativePath: relativePath ?? this.relativePath,
      containerType: containerType ?? this.containerType,
      sortIndex: sortIndex ?? this.sortIndex,
      fileSize: fileSize ?? this.fileSize,
      fileModifiedAt: fileModifiedAt ?? this.fileModifiedAt,
      pageCount: pageCount ?? this.pageCount,
      coverCacheKey: coverCacheKey ?? this.coverCacheKey,
      summary: summary ?? this.summary,
      seasonNumber: seasonNumber ?? this.seasonNumber,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      seasonName: seasonName ?? this.seasonName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (mediaItemUuid.present) {
      map['media_item_uuid'] = Variable<String>(mediaItemUuid.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (relativePath.present) {
      map['relative_path'] = Variable<String>(relativePath.value);
    }
    if (containerType.present) {
      map['container_type'] = Variable<String>(containerType.value);
    }
    if (sortIndex.present) {
      map['sort_index'] = Variable<int>(sortIndex.value);
    }
    if (fileSize.present) {
      map['file_size'] = Variable<int>(fileSize.value);
    }
    if (fileModifiedAt.present) {
      map['file_modified_at'] = Variable<int>(fileModifiedAt.value);
    }
    if (pageCount.present) {
      map['page_count'] = Variable<int>(pageCount.value);
    }
    if (coverCacheKey.present) {
      map['cover_cache_key'] = Variable<String>(coverCacheKey.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (seasonNumber.present) {
      map['season_number'] = Variable<int>(seasonNumber.value);
    }
    if (episodeNumber.present) {
      map['episode_number'] = Variable<int>(episodeNumber.value);
    }
    if (seasonName.present) {
      map['season_name'] = Variable<String>(seasonName.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaChaptersTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('title: $title, ')
          ..write('relativePath: $relativePath, ')
          ..write('containerType: $containerType, ')
          ..write('sortIndex: $sortIndex, ')
          ..write('fileSize: $fileSize, ')
          ..write('fileModifiedAt: $fileModifiedAt, ')
          ..write('pageCount: $pageCount, ')
          ..write('coverCacheKey: $coverCacheKey, ')
          ..write('summary: $summary, ')
          ..write('seasonNumber: $seasonNumber, ')
          ..write('episodeNumber: $episodeNumber, ')
          ..write('seasonName: $seasonName, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingProgressTableTable extends ReadingProgressTable
    with TableInfo<$ReadingProgressTableTable, ReadingProgressTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingProgressTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaItemUuidMeta = const VerificationMeta(
    'mediaItemUuid',
  );
  @override
  late final GeneratedColumn<String> mediaItemUuid = GeneratedColumn<String>(
    'media_item_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _chapterUuidMeta = const VerificationMeta(
    'chapterUuid',
  );
  @override
  late final GeneratedColumn<String> chapterUuid = GeneratedColumn<String>(
    'chapter_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pageIndexMeta = const VerificationMeta(
    'pageIndex',
  );
  @override
  late final GeneratedColumn<int> pageIndex = GeneratedColumn<int>(
    'page_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _totalPagesMeta = const VerificationMeta(
    'totalPages',
  );
  @override
  late final GeneratedColumn<int> totalPages = GeneratedColumn<int>(
    'total_pages',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _scrollFractionMeta = const VerificationMeta(
    'scrollFraction',
  );
  @override
  late final GeneratedColumn<double> scrollFraction = GeneratedColumn<double>(
    'scroll_fraction',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _progressRatioMeta = const VerificationMeta(
    'progressRatio',
  );
  @override
  late final GeneratedColumn<double> progressRatio = GeneratedColumn<double>(
    'progress_ratio',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _locatorJsonMeta = const VerificationMeta(
    'locatorJson',
  );
  @override
  late final GeneratedColumn<String> locatorJson = GeneratedColumn<String>(
    'locator_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastReadAtMeta = const VerificationMeta(
    'lastReadAt',
  );
  @override
  late final GeneratedColumn<int> lastReadAt = GeneratedColumn<int>(
    'last_read_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    mediaItemUuid,
    chapterUuid,
    pageIndex,
    totalPages,
    scrollFraction,
    progressRatio,
    locatorJson,
    lastReadAt,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_progress';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingProgressTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('media_item_uuid')) {
      context.handle(
        _mediaItemUuidMeta,
        mediaItemUuid.isAcceptableOrUnknown(
          data['media_item_uuid']!,
          _mediaItemUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaItemUuidMeta);
    }
    if (data.containsKey('chapter_uuid')) {
      context.handle(
        _chapterUuidMeta,
        chapterUuid.isAcceptableOrUnknown(
          data['chapter_uuid']!,
          _chapterUuidMeta,
        ),
      );
    }
    if (data.containsKey('page_index')) {
      context.handle(
        _pageIndexMeta,
        pageIndex.isAcceptableOrUnknown(data['page_index']!, _pageIndexMeta),
      );
    }
    if (data.containsKey('total_pages')) {
      context.handle(
        _totalPagesMeta,
        totalPages.isAcceptableOrUnknown(data['total_pages']!, _totalPagesMeta),
      );
    }
    if (data.containsKey('scroll_fraction')) {
      context.handle(
        _scrollFractionMeta,
        scrollFraction.isAcceptableOrUnknown(
          data['scroll_fraction']!,
          _scrollFractionMeta,
        ),
      );
    }
    if (data.containsKey('progress_ratio')) {
      context.handle(
        _progressRatioMeta,
        progressRatio.isAcceptableOrUnknown(
          data['progress_ratio']!,
          _progressRatioMeta,
        ),
      );
    }
    if (data.containsKey('locator_json')) {
      context.handle(
        _locatorJsonMeta,
        locatorJson.isAcceptableOrUnknown(
          data['locator_json']!,
          _locatorJsonMeta,
        ),
      );
    }
    if (data.containsKey('last_read_at')) {
      context.handle(
        _lastReadAtMeta,
        lastReadAt.isAcceptableOrUnknown(
          data['last_read_at']!,
          _lastReadAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastReadAtMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ReadingProgressTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingProgressTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      mediaItemUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_item_uuid'],
      )!,
      chapterUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_uuid'],
      ),
      pageIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_index'],
      )!,
      totalPages: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_pages'],
      )!,
      scrollFraction: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}scroll_fraction'],
      )!,
      progressRatio: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}progress_ratio'],
      )!,
      locatorJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}locator_json'],
      ),
      lastReadAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_read_at'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $ReadingProgressTableTable createAlias(String alias) {
    return $ReadingProgressTableTable(attachedDatabase, alias);
  }
}

class ReadingProgressTableData extends DataClass
    implements Insertable<ReadingProgressTableData> {
  final String uuid;
  final String mediaItemUuid;
  final String? chapterUuid;
  final int pageIndex;
  final int totalPages;
  final double scrollFraction;
  final double progressRatio;
  final String? locatorJson;
  final int lastReadAt;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const ReadingProgressTableData({
    required this.uuid,
    required this.mediaItemUuid,
    this.chapterUuid,
    required this.pageIndex,
    required this.totalPages,
    required this.scrollFraction,
    required this.progressRatio,
    this.locatorJson,
    required this.lastReadAt,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['media_item_uuid'] = Variable<String>(mediaItemUuid);
    if (!nullToAbsent || chapterUuid != null) {
      map['chapter_uuid'] = Variable<String>(chapterUuid);
    }
    map['page_index'] = Variable<int>(pageIndex);
    map['total_pages'] = Variable<int>(totalPages);
    map['scroll_fraction'] = Variable<double>(scrollFraction);
    map['progress_ratio'] = Variable<double>(progressRatio);
    if (!nullToAbsent || locatorJson != null) {
      map['locator_json'] = Variable<String>(locatorJson);
    }
    map['last_read_at'] = Variable<int>(lastReadAt);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  ReadingProgressTableCompanion toCompanion(bool nullToAbsent) {
    return ReadingProgressTableCompanion(
      uuid: Value(uuid),
      mediaItemUuid: Value(mediaItemUuid),
      chapterUuid: chapterUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(chapterUuid),
      pageIndex: Value(pageIndex),
      totalPages: Value(totalPages),
      scrollFraction: Value(scrollFraction),
      progressRatio: Value(progressRatio),
      locatorJson: locatorJson == null && nullToAbsent
          ? const Value.absent()
          : Value(locatorJson),
      lastReadAt: Value(lastReadAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory ReadingProgressTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingProgressTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      mediaItemUuid: serializer.fromJson<String>(json['mediaItemUuid']),
      chapterUuid: serializer.fromJson<String?>(json['chapterUuid']),
      pageIndex: serializer.fromJson<int>(json['pageIndex']),
      totalPages: serializer.fromJson<int>(json['totalPages']),
      scrollFraction: serializer.fromJson<double>(json['scrollFraction']),
      progressRatio: serializer.fromJson<double>(json['progressRatio']),
      locatorJson: serializer.fromJson<String?>(json['locatorJson']),
      lastReadAt: serializer.fromJson<int>(json['lastReadAt']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'mediaItemUuid': serializer.toJson<String>(mediaItemUuid),
      'chapterUuid': serializer.toJson<String?>(chapterUuid),
      'pageIndex': serializer.toJson<int>(pageIndex),
      'totalPages': serializer.toJson<int>(totalPages),
      'scrollFraction': serializer.toJson<double>(scrollFraction),
      'progressRatio': serializer.toJson<double>(progressRatio),
      'locatorJson': serializer.toJson<String?>(locatorJson),
      'lastReadAt': serializer.toJson<int>(lastReadAt),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  ReadingProgressTableData copyWith({
    String? uuid,
    String? mediaItemUuid,
    Value<String?> chapterUuid = const Value.absent(),
    int? pageIndex,
    int? totalPages,
    double? scrollFraction,
    double? progressRatio,
    Value<String?> locatorJson = const Value.absent(),
    int? lastReadAt,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => ReadingProgressTableData(
    uuid: uuid ?? this.uuid,
    mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
    chapterUuid: chapterUuid.present ? chapterUuid.value : this.chapterUuid,
    pageIndex: pageIndex ?? this.pageIndex,
    totalPages: totalPages ?? this.totalPages,
    scrollFraction: scrollFraction ?? this.scrollFraction,
    progressRatio: progressRatio ?? this.progressRatio,
    locatorJson: locatorJson.present ? locatorJson.value : this.locatorJson,
    lastReadAt: lastReadAt ?? this.lastReadAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  ReadingProgressTableData copyWithCompanion(
    ReadingProgressTableCompanion data,
  ) {
    return ReadingProgressTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      mediaItemUuid: data.mediaItemUuid.present
          ? data.mediaItemUuid.value
          : this.mediaItemUuid,
      chapterUuid: data.chapterUuid.present
          ? data.chapterUuid.value
          : this.chapterUuid,
      pageIndex: data.pageIndex.present ? data.pageIndex.value : this.pageIndex,
      totalPages: data.totalPages.present
          ? data.totalPages.value
          : this.totalPages,
      scrollFraction: data.scrollFraction.present
          ? data.scrollFraction.value
          : this.scrollFraction,
      progressRatio: data.progressRatio.present
          ? data.progressRatio.value
          : this.progressRatio,
      locatorJson: data.locatorJson.present
          ? data.locatorJson.value
          : this.locatorJson,
      lastReadAt: data.lastReadAt.present
          ? data.lastReadAt.value
          : this.lastReadAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingProgressTableData(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('chapterUuid: $chapterUuid, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('totalPages: $totalPages, ')
          ..write('scrollFraction: $scrollFraction, ')
          ..write('progressRatio: $progressRatio, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    mediaItemUuid,
    chapterUuid,
    pageIndex,
    totalPages,
    scrollFraction,
    progressRatio,
    locatorJson,
    lastReadAt,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingProgressTableData &&
          other.uuid == this.uuid &&
          other.mediaItemUuid == this.mediaItemUuid &&
          other.chapterUuid == this.chapterUuid &&
          other.pageIndex == this.pageIndex &&
          other.totalPages == this.totalPages &&
          other.scrollFraction == this.scrollFraction &&
          other.progressRatio == this.progressRatio &&
          other.locatorJson == this.locatorJson &&
          other.lastReadAt == this.lastReadAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class ReadingProgressTableCompanion
    extends UpdateCompanion<ReadingProgressTableData> {
  final Value<String> uuid;
  final Value<String> mediaItemUuid;
  final Value<String?> chapterUuid;
  final Value<int> pageIndex;
  final Value<int> totalPages;
  final Value<double> scrollFraction;
  final Value<double> progressRatio;
  final Value<String?> locatorJson;
  final Value<int> lastReadAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const ReadingProgressTableCompanion({
    this.uuid = const Value.absent(),
    this.mediaItemUuid = const Value.absent(),
    this.chapterUuid = const Value.absent(),
    this.pageIndex = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.scrollFraction = const Value.absent(),
    this.progressRatio = const Value.absent(),
    this.locatorJson = const Value.absent(),
    this.lastReadAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingProgressTableCompanion.insert({
    required String uuid,
    required String mediaItemUuid,
    this.chapterUuid = const Value.absent(),
    this.pageIndex = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.scrollFraction = const Value.absent(),
    this.progressRatio = const Value.absent(),
    this.locatorJson = const Value.absent(),
    required int lastReadAt,
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       mediaItemUuid = Value(mediaItemUuid),
       lastReadAt = Value(lastReadAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingProgressTableData> custom({
    Expression<String>? uuid,
    Expression<String>? mediaItemUuid,
    Expression<String>? chapterUuid,
    Expression<int>? pageIndex,
    Expression<int>? totalPages,
    Expression<double>? scrollFraction,
    Expression<double>? progressRatio,
    Expression<String>? locatorJson,
    Expression<int>? lastReadAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (mediaItemUuid != null) 'media_item_uuid': mediaItemUuid,
      if (chapterUuid != null) 'chapter_uuid': chapterUuid,
      if (pageIndex != null) 'page_index': pageIndex,
      if (totalPages != null) 'total_pages': totalPages,
      if (scrollFraction != null) 'scroll_fraction': scrollFraction,
      if (progressRatio != null) 'progress_ratio': progressRatio,
      if (locatorJson != null) 'locator_json': locatorJson,
      if (lastReadAt != null) 'last_read_at': lastReadAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingProgressTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? mediaItemUuid,
    Value<String?>? chapterUuid,
    Value<int>? pageIndex,
    Value<int>? totalPages,
    Value<double>? scrollFraction,
    Value<double>? progressRatio,
    Value<String?>? locatorJson,
    Value<int>? lastReadAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return ReadingProgressTableCompanion(
      uuid: uuid ?? this.uuid,
      mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
      chapterUuid: chapterUuid ?? this.chapterUuid,
      pageIndex: pageIndex ?? this.pageIndex,
      totalPages: totalPages ?? this.totalPages,
      scrollFraction: scrollFraction ?? this.scrollFraction,
      progressRatio: progressRatio ?? this.progressRatio,
      locatorJson: locatorJson ?? this.locatorJson,
      lastReadAt: lastReadAt ?? this.lastReadAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (mediaItemUuid.present) {
      map['media_item_uuid'] = Variable<String>(mediaItemUuid.value);
    }
    if (chapterUuid.present) {
      map['chapter_uuid'] = Variable<String>(chapterUuid.value);
    }
    if (pageIndex.present) {
      map['page_index'] = Variable<int>(pageIndex.value);
    }
    if (totalPages.present) {
      map['total_pages'] = Variable<int>(totalPages.value);
    }
    if (scrollFraction.present) {
      map['scroll_fraction'] = Variable<double>(scrollFraction.value);
    }
    if (progressRatio.present) {
      map['progress_ratio'] = Variable<double>(progressRatio.value);
    }
    if (locatorJson.present) {
      map['locator_json'] = Variable<String>(locatorJson.value);
    }
    if (lastReadAt.present) {
      map['last_read_at'] = Variable<int>(lastReadAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingProgressTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('chapterUuid: $chapterUuid, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('totalPages: $totalPages, ')
          ..write('scrollFraction: $scrollFraction, ')
          ..write('progressRatio: $progressRatio, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChapterReadingProgressTableTable extends ChapterReadingProgressTable
    with
        TableInfo<
          $ChapterReadingProgressTableTable,
          ChapterReadingProgressTableData
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChapterReadingProgressTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaItemUuidMeta = const VerificationMeta(
    'mediaItemUuid',
  );
  @override
  late final GeneratedColumn<String> mediaItemUuid = GeneratedColumn<String>(
    'media_item_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chapterUuidMeta = const VerificationMeta(
    'chapterUuid',
  );
  @override
  late final GeneratedColumn<String> chapterUuid = GeneratedColumn<String>(
    'chapter_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pageIndexMeta = const VerificationMeta(
    'pageIndex',
  );
  @override
  late final GeneratedColumn<int> pageIndex = GeneratedColumn<int>(
    'page_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _totalPagesMeta = const VerificationMeta(
    'totalPages',
  );
  @override
  late final GeneratedColumn<int> totalPages = GeneratedColumn<int>(
    'total_pages',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _scrollFractionMeta = const VerificationMeta(
    'scrollFraction',
  );
  @override
  late final GeneratedColumn<double> scrollFraction = GeneratedColumn<double>(
    'scroll_fraction',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _progressRatioMeta = const VerificationMeta(
    'progressRatio',
  );
  @override
  late final GeneratedColumn<double> progressRatio = GeneratedColumn<double>(
    'progress_ratio',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _locatorJsonMeta = const VerificationMeta(
    'locatorJson',
  );
  @override
  late final GeneratedColumn<String> locatorJson = GeneratedColumn<String>(
    'locator_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastReadAtMeta = const VerificationMeta(
    'lastReadAt',
  );
  @override
  late final GeneratedColumn<int> lastReadAt = GeneratedColumn<int>(
    'last_read_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    mediaItemUuid,
    chapterUuid,
    pageIndex,
    totalPages,
    scrollFraction,
    progressRatio,
    locatorJson,
    lastReadAt,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapter_reading_progress';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChapterReadingProgressTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('media_item_uuid')) {
      context.handle(
        _mediaItemUuidMeta,
        mediaItemUuid.isAcceptableOrUnknown(
          data['media_item_uuid']!,
          _mediaItemUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaItemUuidMeta);
    }
    if (data.containsKey('chapter_uuid')) {
      context.handle(
        _chapterUuidMeta,
        chapterUuid.isAcceptableOrUnknown(
          data['chapter_uuid']!,
          _chapterUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_chapterUuidMeta);
    }
    if (data.containsKey('page_index')) {
      context.handle(
        _pageIndexMeta,
        pageIndex.isAcceptableOrUnknown(data['page_index']!, _pageIndexMeta),
      );
    }
    if (data.containsKey('total_pages')) {
      context.handle(
        _totalPagesMeta,
        totalPages.isAcceptableOrUnknown(data['total_pages']!, _totalPagesMeta),
      );
    }
    if (data.containsKey('scroll_fraction')) {
      context.handle(
        _scrollFractionMeta,
        scrollFraction.isAcceptableOrUnknown(
          data['scroll_fraction']!,
          _scrollFractionMeta,
        ),
      );
    }
    if (data.containsKey('progress_ratio')) {
      context.handle(
        _progressRatioMeta,
        progressRatio.isAcceptableOrUnknown(
          data['progress_ratio']!,
          _progressRatioMeta,
        ),
      );
    }
    if (data.containsKey('locator_json')) {
      context.handle(
        _locatorJsonMeta,
        locatorJson.isAcceptableOrUnknown(
          data['locator_json']!,
          _locatorJsonMeta,
        ),
      );
    }
    if (data.containsKey('last_read_at')) {
      context.handle(
        _lastReadAtMeta,
        lastReadAt.isAcceptableOrUnknown(
          data['last_read_at']!,
          _lastReadAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastReadAtMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {mediaItemUuid, chapterUuid},
  ];
  @override
  ChapterReadingProgressTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChapterReadingProgressTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      mediaItemUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_item_uuid'],
      )!,
      chapterUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_uuid'],
      )!,
      pageIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_index'],
      )!,
      totalPages: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_pages'],
      )!,
      scrollFraction: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}scroll_fraction'],
      )!,
      progressRatio: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}progress_ratio'],
      )!,
      locatorJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}locator_json'],
      ),
      lastReadAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_read_at'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $ChapterReadingProgressTableTable createAlias(String alias) {
    return $ChapterReadingProgressTableTable(attachedDatabase, alias);
  }
}

class ChapterReadingProgressTableData extends DataClass
    implements Insertable<ChapterReadingProgressTableData> {
  final String uuid;
  final String mediaItemUuid;
  final String chapterUuid;
  final int pageIndex;
  final int totalPages;
  final double scrollFraction;
  final double progressRatio;
  final String? locatorJson;
  final int lastReadAt;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const ChapterReadingProgressTableData({
    required this.uuid,
    required this.mediaItemUuid,
    required this.chapterUuid,
    required this.pageIndex,
    required this.totalPages,
    required this.scrollFraction,
    required this.progressRatio,
    this.locatorJson,
    required this.lastReadAt,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['media_item_uuid'] = Variable<String>(mediaItemUuid);
    map['chapter_uuid'] = Variable<String>(chapterUuid);
    map['page_index'] = Variable<int>(pageIndex);
    map['total_pages'] = Variable<int>(totalPages);
    map['scroll_fraction'] = Variable<double>(scrollFraction);
    map['progress_ratio'] = Variable<double>(progressRatio);
    if (!nullToAbsent || locatorJson != null) {
      map['locator_json'] = Variable<String>(locatorJson);
    }
    map['last_read_at'] = Variable<int>(lastReadAt);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  ChapterReadingProgressTableCompanion toCompanion(bool nullToAbsent) {
    return ChapterReadingProgressTableCompanion(
      uuid: Value(uuid),
      mediaItemUuid: Value(mediaItemUuid),
      chapterUuid: Value(chapterUuid),
      pageIndex: Value(pageIndex),
      totalPages: Value(totalPages),
      scrollFraction: Value(scrollFraction),
      progressRatio: Value(progressRatio),
      locatorJson: locatorJson == null && nullToAbsent
          ? const Value.absent()
          : Value(locatorJson),
      lastReadAt: Value(lastReadAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory ChapterReadingProgressTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChapterReadingProgressTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      mediaItemUuid: serializer.fromJson<String>(json['mediaItemUuid']),
      chapterUuid: serializer.fromJson<String>(json['chapterUuid']),
      pageIndex: serializer.fromJson<int>(json['pageIndex']),
      totalPages: serializer.fromJson<int>(json['totalPages']),
      scrollFraction: serializer.fromJson<double>(json['scrollFraction']),
      progressRatio: serializer.fromJson<double>(json['progressRatio']),
      locatorJson: serializer.fromJson<String?>(json['locatorJson']),
      lastReadAt: serializer.fromJson<int>(json['lastReadAt']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'mediaItemUuid': serializer.toJson<String>(mediaItemUuid),
      'chapterUuid': serializer.toJson<String>(chapterUuid),
      'pageIndex': serializer.toJson<int>(pageIndex),
      'totalPages': serializer.toJson<int>(totalPages),
      'scrollFraction': serializer.toJson<double>(scrollFraction),
      'progressRatio': serializer.toJson<double>(progressRatio),
      'locatorJson': serializer.toJson<String?>(locatorJson),
      'lastReadAt': serializer.toJson<int>(lastReadAt),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  ChapterReadingProgressTableData copyWith({
    String? uuid,
    String? mediaItemUuid,
    String? chapterUuid,
    int? pageIndex,
    int? totalPages,
    double? scrollFraction,
    double? progressRatio,
    Value<String?> locatorJson = const Value.absent(),
    int? lastReadAt,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => ChapterReadingProgressTableData(
    uuid: uuid ?? this.uuid,
    mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
    chapterUuid: chapterUuid ?? this.chapterUuid,
    pageIndex: pageIndex ?? this.pageIndex,
    totalPages: totalPages ?? this.totalPages,
    scrollFraction: scrollFraction ?? this.scrollFraction,
    progressRatio: progressRatio ?? this.progressRatio,
    locatorJson: locatorJson.present ? locatorJson.value : this.locatorJson,
    lastReadAt: lastReadAt ?? this.lastReadAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  ChapterReadingProgressTableData copyWithCompanion(
    ChapterReadingProgressTableCompanion data,
  ) {
    return ChapterReadingProgressTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      mediaItemUuid: data.mediaItemUuid.present
          ? data.mediaItemUuid.value
          : this.mediaItemUuid,
      chapterUuid: data.chapterUuid.present
          ? data.chapterUuid.value
          : this.chapterUuid,
      pageIndex: data.pageIndex.present ? data.pageIndex.value : this.pageIndex,
      totalPages: data.totalPages.present
          ? data.totalPages.value
          : this.totalPages,
      scrollFraction: data.scrollFraction.present
          ? data.scrollFraction.value
          : this.scrollFraction,
      progressRatio: data.progressRatio.present
          ? data.progressRatio.value
          : this.progressRatio,
      locatorJson: data.locatorJson.present
          ? data.locatorJson.value
          : this.locatorJson,
      lastReadAt: data.lastReadAt.present
          ? data.lastReadAt.value
          : this.lastReadAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChapterReadingProgressTableData(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('chapterUuid: $chapterUuid, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('totalPages: $totalPages, ')
          ..write('scrollFraction: $scrollFraction, ')
          ..write('progressRatio: $progressRatio, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    mediaItemUuid,
    chapterUuid,
    pageIndex,
    totalPages,
    scrollFraction,
    progressRatio,
    locatorJson,
    lastReadAt,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChapterReadingProgressTableData &&
          other.uuid == this.uuid &&
          other.mediaItemUuid == this.mediaItemUuid &&
          other.chapterUuid == this.chapterUuid &&
          other.pageIndex == this.pageIndex &&
          other.totalPages == this.totalPages &&
          other.scrollFraction == this.scrollFraction &&
          other.progressRatio == this.progressRatio &&
          other.locatorJson == this.locatorJson &&
          other.lastReadAt == this.lastReadAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class ChapterReadingProgressTableCompanion
    extends UpdateCompanion<ChapterReadingProgressTableData> {
  final Value<String> uuid;
  final Value<String> mediaItemUuid;
  final Value<String> chapterUuid;
  final Value<int> pageIndex;
  final Value<int> totalPages;
  final Value<double> scrollFraction;
  final Value<double> progressRatio;
  final Value<String?> locatorJson;
  final Value<int> lastReadAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const ChapterReadingProgressTableCompanion({
    this.uuid = const Value.absent(),
    this.mediaItemUuid = const Value.absent(),
    this.chapterUuid = const Value.absent(),
    this.pageIndex = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.scrollFraction = const Value.absent(),
    this.progressRatio = const Value.absent(),
    this.locatorJson = const Value.absent(),
    this.lastReadAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChapterReadingProgressTableCompanion.insert({
    required String uuid,
    required String mediaItemUuid,
    required String chapterUuid,
    this.pageIndex = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.scrollFraction = const Value.absent(),
    this.progressRatio = const Value.absent(),
    this.locatorJson = const Value.absent(),
    required int lastReadAt,
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       mediaItemUuid = Value(mediaItemUuid),
       chapterUuid = Value(chapterUuid),
       lastReadAt = Value(lastReadAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ChapterReadingProgressTableData> custom({
    Expression<String>? uuid,
    Expression<String>? mediaItemUuid,
    Expression<String>? chapterUuid,
    Expression<int>? pageIndex,
    Expression<int>? totalPages,
    Expression<double>? scrollFraction,
    Expression<double>? progressRatio,
    Expression<String>? locatorJson,
    Expression<int>? lastReadAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (mediaItemUuid != null) 'media_item_uuid': mediaItemUuid,
      if (chapterUuid != null) 'chapter_uuid': chapterUuid,
      if (pageIndex != null) 'page_index': pageIndex,
      if (totalPages != null) 'total_pages': totalPages,
      if (scrollFraction != null) 'scroll_fraction': scrollFraction,
      if (progressRatio != null) 'progress_ratio': progressRatio,
      if (locatorJson != null) 'locator_json': locatorJson,
      if (lastReadAt != null) 'last_read_at': lastReadAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChapterReadingProgressTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? mediaItemUuid,
    Value<String>? chapterUuid,
    Value<int>? pageIndex,
    Value<int>? totalPages,
    Value<double>? scrollFraction,
    Value<double>? progressRatio,
    Value<String?>? locatorJson,
    Value<int>? lastReadAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return ChapterReadingProgressTableCompanion(
      uuid: uuid ?? this.uuid,
      mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
      chapterUuid: chapterUuid ?? this.chapterUuid,
      pageIndex: pageIndex ?? this.pageIndex,
      totalPages: totalPages ?? this.totalPages,
      scrollFraction: scrollFraction ?? this.scrollFraction,
      progressRatio: progressRatio ?? this.progressRatio,
      locatorJson: locatorJson ?? this.locatorJson,
      lastReadAt: lastReadAt ?? this.lastReadAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (mediaItemUuid.present) {
      map['media_item_uuid'] = Variable<String>(mediaItemUuid.value);
    }
    if (chapterUuid.present) {
      map['chapter_uuid'] = Variable<String>(chapterUuid.value);
    }
    if (pageIndex.present) {
      map['page_index'] = Variable<int>(pageIndex.value);
    }
    if (totalPages.present) {
      map['total_pages'] = Variable<int>(totalPages.value);
    }
    if (scrollFraction.present) {
      map['scroll_fraction'] = Variable<double>(scrollFraction.value);
    }
    if (progressRatio.present) {
      map['progress_ratio'] = Variable<double>(progressRatio.value);
    }
    if (locatorJson.present) {
      map['locator_json'] = Variable<String>(locatorJson.value);
    }
    if (lastReadAt.present) {
      map['last_read_at'] = Variable<int>(lastReadAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChapterReadingProgressTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('chapterUuid: $chapterUuid, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('totalPages: $totalPages, ')
          ..write('scrollFraction: $scrollFraction, ')
          ..write('progressRatio: $progressRatio, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BookmarksTableTable extends BookmarksTable
    with TableInfo<$BookmarksTableTable, BookmarksTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarksTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaItemUuidMeta = const VerificationMeta(
    'mediaItemUuid',
  );
  @override
  late final GeneratedColumn<String> mediaItemUuid = GeneratedColumn<String>(
    'media_item_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chapterUuidMeta = const VerificationMeta(
    'chapterUuid',
  );
  @override
  late final GeneratedColumn<String> chapterUuid = GeneratedColumn<String>(
    'chapter_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
  static const VerificationMeta _excerptMeta = const VerificationMeta(
    'excerpt',
  );
  @override
  late final GeneratedColumn<String> excerpt = GeneratedColumn<String>(
    'excerpt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _pageIndexMeta = const VerificationMeta(
    'pageIndex',
  );
  @override
  late final GeneratedColumn<int> pageIndex = GeneratedColumn<int>(
    'page_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _locatorJsonMeta = const VerificationMeta(
    'locatorJson',
  );
  @override
  late final GeneratedColumn<String> locatorJson = GeneratedColumn<String>(
    'locator_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    mediaItemUuid,
    chapterUuid,
    title,
    excerpt,
    pageIndex,
    locatorJson,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmarks';
  @override
  VerificationContext validateIntegrity(
    Insertable<BookmarksTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('media_item_uuid')) {
      context.handle(
        _mediaItemUuidMeta,
        mediaItemUuid.isAcceptableOrUnknown(
          data['media_item_uuid']!,
          _mediaItemUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaItemUuidMeta);
    }
    if (data.containsKey('chapter_uuid')) {
      context.handle(
        _chapterUuidMeta,
        chapterUuid.isAcceptableOrUnknown(
          data['chapter_uuid']!,
          _chapterUuidMeta,
        ),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('excerpt')) {
      context.handle(
        _excerptMeta,
        excerpt.isAcceptableOrUnknown(data['excerpt']!, _excerptMeta),
      );
    }
    if (data.containsKey('page_index')) {
      context.handle(
        _pageIndexMeta,
        pageIndex.isAcceptableOrUnknown(data['page_index']!, _pageIndexMeta),
      );
    }
    if (data.containsKey('locator_json')) {
      context.handle(
        _locatorJsonMeta,
        locatorJson.isAcceptableOrUnknown(
          data['locator_json']!,
          _locatorJsonMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  BookmarksTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookmarksTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      mediaItemUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_item_uuid'],
      )!,
      chapterUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_uuid'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      excerpt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}excerpt'],
      )!,
      pageIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_index'],
      )!,
      locatorJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}locator_json'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $BookmarksTableTable createAlias(String alias) {
    return $BookmarksTableTable(attachedDatabase, alias);
  }
}

class BookmarksTableData extends DataClass
    implements Insertable<BookmarksTableData> {
  final String uuid;
  final String mediaItemUuid;
  final String? chapterUuid;
  final String title;
  final String excerpt;
  final int pageIndex;
  final String? locatorJson;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const BookmarksTableData({
    required this.uuid,
    required this.mediaItemUuid,
    this.chapterUuid,
    required this.title,
    required this.excerpt,
    required this.pageIndex,
    this.locatorJson,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['media_item_uuid'] = Variable<String>(mediaItemUuid);
    if (!nullToAbsent || chapterUuid != null) {
      map['chapter_uuid'] = Variable<String>(chapterUuid);
    }
    map['title'] = Variable<String>(title);
    map['excerpt'] = Variable<String>(excerpt);
    map['page_index'] = Variable<int>(pageIndex);
    if (!nullToAbsent || locatorJson != null) {
      map['locator_json'] = Variable<String>(locatorJson);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  BookmarksTableCompanion toCompanion(bool nullToAbsent) {
    return BookmarksTableCompanion(
      uuid: Value(uuid),
      mediaItemUuid: Value(mediaItemUuid),
      chapterUuid: chapterUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(chapterUuid),
      title: Value(title),
      excerpt: Value(excerpt),
      pageIndex: Value(pageIndex),
      locatorJson: locatorJson == null && nullToAbsent
          ? const Value.absent()
          : Value(locatorJson),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory BookmarksTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookmarksTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      mediaItemUuid: serializer.fromJson<String>(json['mediaItemUuid']),
      chapterUuid: serializer.fromJson<String?>(json['chapterUuid']),
      title: serializer.fromJson<String>(json['title']),
      excerpt: serializer.fromJson<String>(json['excerpt']),
      pageIndex: serializer.fromJson<int>(json['pageIndex']),
      locatorJson: serializer.fromJson<String?>(json['locatorJson']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'mediaItemUuid': serializer.toJson<String>(mediaItemUuid),
      'chapterUuid': serializer.toJson<String?>(chapterUuid),
      'title': serializer.toJson<String>(title),
      'excerpt': serializer.toJson<String>(excerpt),
      'pageIndex': serializer.toJson<int>(pageIndex),
      'locatorJson': serializer.toJson<String?>(locatorJson),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  BookmarksTableData copyWith({
    String? uuid,
    String? mediaItemUuid,
    Value<String?> chapterUuid = const Value.absent(),
    String? title,
    String? excerpt,
    int? pageIndex,
    Value<String?> locatorJson = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => BookmarksTableData(
    uuid: uuid ?? this.uuid,
    mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
    chapterUuid: chapterUuid.present ? chapterUuid.value : this.chapterUuid,
    title: title ?? this.title,
    excerpt: excerpt ?? this.excerpt,
    pageIndex: pageIndex ?? this.pageIndex,
    locatorJson: locatorJson.present ? locatorJson.value : this.locatorJson,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  BookmarksTableData copyWithCompanion(BookmarksTableCompanion data) {
    return BookmarksTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      mediaItemUuid: data.mediaItemUuid.present
          ? data.mediaItemUuid.value
          : this.mediaItemUuid,
      chapterUuid: data.chapterUuid.present
          ? data.chapterUuid.value
          : this.chapterUuid,
      title: data.title.present ? data.title.value : this.title,
      excerpt: data.excerpt.present ? data.excerpt.value : this.excerpt,
      pageIndex: data.pageIndex.present ? data.pageIndex.value : this.pageIndex,
      locatorJson: data.locatorJson.present
          ? data.locatorJson.value
          : this.locatorJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookmarksTableData(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('chapterUuid: $chapterUuid, ')
          ..write('title: $title, ')
          ..write('excerpt: $excerpt, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    mediaItemUuid,
    chapterUuid,
    title,
    excerpt,
    pageIndex,
    locatorJson,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookmarksTableData &&
          other.uuid == this.uuid &&
          other.mediaItemUuid == this.mediaItemUuid &&
          other.chapterUuid == this.chapterUuid &&
          other.title == this.title &&
          other.excerpt == this.excerpt &&
          other.pageIndex == this.pageIndex &&
          other.locatorJson == this.locatorJson &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class BookmarksTableCompanion extends UpdateCompanion<BookmarksTableData> {
  final Value<String> uuid;
  final Value<String> mediaItemUuid;
  final Value<String?> chapterUuid;
  final Value<String> title;
  final Value<String> excerpt;
  final Value<int> pageIndex;
  final Value<String?> locatorJson;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const BookmarksTableCompanion({
    this.uuid = const Value.absent(),
    this.mediaItemUuid = const Value.absent(),
    this.chapterUuid = const Value.absent(),
    this.title = const Value.absent(),
    this.excerpt = const Value.absent(),
    this.pageIndex = const Value.absent(),
    this.locatorJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BookmarksTableCompanion.insert({
    required String uuid,
    required String mediaItemUuid,
    this.chapterUuid = const Value.absent(),
    required String title,
    this.excerpt = const Value.absent(),
    this.pageIndex = const Value.absent(),
    this.locatorJson = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       mediaItemUuid = Value(mediaItemUuid),
       title = Value(title),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<BookmarksTableData> custom({
    Expression<String>? uuid,
    Expression<String>? mediaItemUuid,
    Expression<String>? chapterUuid,
    Expression<String>? title,
    Expression<String>? excerpt,
    Expression<int>? pageIndex,
    Expression<String>? locatorJson,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (mediaItemUuid != null) 'media_item_uuid': mediaItemUuid,
      if (chapterUuid != null) 'chapter_uuid': chapterUuid,
      if (title != null) 'title': title,
      if (excerpt != null) 'excerpt': excerpt,
      if (pageIndex != null) 'page_index': pageIndex,
      if (locatorJson != null) 'locator_json': locatorJson,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BookmarksTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? mediaItemUuid,
    Value<String?>? chapterUuid,
    Value<String>? title,
    Value<String>? excerpt,
    Value<int>? pageIndex,
    Value<String?>? locatorJson,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return BookmarksTableCompanion(
      uuid: uuid ?? this.uuid,
      mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
      chapterUuid: chapterUuid ?? this.chapterUuid,
      title: title ?? this.title,
      excerpt: excerpt ?? this.excerpt,
      pageIndex: pageIndex ?? this.pageIndex,
      locatorJson: locatorJson ?? this.locatorJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (mediaItemUuid.present) {
      map['media_item_uuid'] = Variable<String>(mediaItemUuid.value);
    }
    if (chapterUuid.present) {
      map['chapter_uuid'] = Variable<String>(chapterUuid.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (excerpt.present) {
      map['excerpt'] = Variable<String>(excerpt.value);
    }
    if (pageIndex.present) {
      map['page_index'] = Variable<int>(pageIndex.value);
    }
    if (locatorJson.present) {
      map['locator_json'] = Variable<String>(locatorJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarksTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('chapterUuid: $chapterUuid, ')
          ..write('title: $title, ')
          ..write('excerpt: $excerpt, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppPreferencesTableTable extends AppPreferencesTable
    with TableInfo<$AppPreferencesTableTable, AppPreferencesTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppPreferencesTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueJsonMeta = const VerificationMeta(
    'valueJson',
  );
  @override
  late final GeneratedColumn<String> valueJson = GeneratedColumn<String>(
    'value_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, valueJson, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_preferences';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppPreferencesTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value_json')) {
      context.handle(
        _valueJsonMeta,
        valueJson.isAcceptableOrUnknown(data['value_json']!, _valueJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_valueJsonMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AppPreferencesTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppPreferencesTableData(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      valueJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value_json'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AppPreferencesTableTable createAlias(String alias) {
    return $AppPreferencesTableTable(attachedDatabase, alias);
  }
}

class AppPreferencesTableData extends DataClass
    implements Insertable<AppPreferencesTableData> {
  final String key;
  final String valueJson;
  final int updatedAt;
  const AppPreferencesTableData({
    required this.key,
    required this.valueJson,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value_json'] = Variable<String>(valueJson);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  AppPreferencesTableCompanion toCompanion(bool nullToAbsent) {
    return AppPreferencesTableCompanion(
      key: Value(key),
      valueJson: Value(valueJson),
      updatedAt: Value(updatedAt),
    );
  }

  factory AppPreferencesTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppPreferencesTableData(
      key: serializer.fromJson<String>(json['key']),
      valueJson: serializer.fromJson<String>(json['valueJson']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'valueJson': serializer.toJson<String>(valueJson),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  AppPreferencesTableData copyWith({
    String? key,
    String? valueJson,
    int? updatedAt,
  }) => AppPreferencesTableData(
    key: key ?? this.key,
    valueJson: valueJson ?? this.valueJson,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AppPreferencesTableData copyWithCompanion(AppPreferencesTableCompanion data) {
    return AppPreferencesTableData(
      key: data.key.present ? data.key.value : this.key,
      valueJson: data.valueJson.present ? data.valueJson.value : this.valueJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppPreferencesTableData(')
          ..write('key: $key, ')
          ..write('valueJson: $valueJson, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, valueJson, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppPreferencesTableData &&
          other.key == this.key &&
          other.valueJson == this.valueJson &&
          other.updatedAt == this.updatedAt);
}

class AppPreferencesTableCompanion
    extends UpdateCompanion<AppPreferencesTableData> {
  final Value<String> key;
  final Value<String> valueJson;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const AppPreferencesTableCompanion({
    this.key = const Value.absent(),
    this.valueJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppPreferencesTableCompanion.insert({
    required String key,
    required String valueJson,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       valueJson = Value(valueJson),
       updatedAt = Value(updatedAt);
  static Insertable<AppPreferencesTableData> custom({
    Expression<String>? key,
    Expression<String>? valueJson,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (valueJson != null) 'value_json': valueJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppPreferencesTableCompanion copyWith({
    Value<String>? key,
    Value<String>? valueJson,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return AppPreferencesTableCompanion(
      key: key ?? this.key,
      valueJson: valueJson ?? this.valueJson,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (valueJson.present) {
      map['value_json'] = Variable<String>(valueJson.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppPreferencesTableCompanion(')
          ..write('key: $key, ')
          ..write('valueJson: $valueJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BookCollectionsTableTable extends BookCollectionsTable
    with TableInfo<$BookCollectionsTableTable, BookCollectionsTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookCollectionsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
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
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('book'),
  );
  static const VerificationMeta _coverCacheKeyMeta = const VerificationMeta(
    'coverCacheKey',
  );
  @override
  late final GeneratedColumn<String> coverCacheKey = GeneratedColumn<String>(
    'cover_cache_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    title,
    mediaType,
    coverCacheKey,
    sortOrder,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'book_collections';
  @override
  VerificationContext validateIntegrity(
    Insertable<BookCollectionsTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    }
    if (data.containsKey('cover_cache_key')) {
      context.handle(
        _coverCacheKeyMeta,
        coverCacheKey.isAcceptableOrUnknown(
          data['cover_cache_key']!,
          _coverCacheKeyMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  BookCollectionsTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookCollectionsTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      coverCacheKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_cache_key'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $BookCollectionsTableTable createAlias(String alias) {
    return $BookCollectionsTableTable(attachedDatabase, alias);
  }
}

class BookCollectionsTableData extends DataClass
    implements Insertable<BookCollectionsTableData> {
  final String uuid;
  final String title;
  final String mediaType;
  final String? coverCacheKey;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const BookCollectionsTableData({
    required this.uuid,
    required this.title,
    required this.mediaType,
    this.coverCacheKey,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['title'] = Variable<String>(title);
    map['media_type'] = Variable<String>(mediaType);
    if (!nullToAbsent || coverCacheKey != null) {
      map['cover_cache_key'] = Variable<String>(coverCacheKey);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  BookCollectionsTableCompanion toCompanion(bool nullToAbsent) {
    return BookCollectionsTableCompanion(
      uuid: Value(uuid),
      title: Value(title),
      mediaType: Value(mediaType),
      coverCacheKey: coverCacheKey == null && nullToAbsent
          ? const Value.absent()
          : Value(coverCacheKey),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory BookCollectionsTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookCollectionsTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      title: serializer.fromJson<String>(json['title']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      coverCacheKey: serializer.fromJson<String?>(json['coverCacheKey']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'title': serializer.toJson<String>(title),
      'mediaType': serializer.toJson<String>(mediaType),
      'coverCacheKey': serializer.toJson<String?>(coverCacheKey),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  BookCollectionsTableData copyWith({
    String? uuid,
    String? title,
    String? mediaType,
    Value<String?> coverCacheKey = const Value.absent(),
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => BookCollectionsTableData(
    uuid: uuid ?? this.uuid,
    title: title ?? this.title,
    mediaType: mediaType ?? this.mediaType,
    coverCacheKey: coverCacheKey.present
        ? coverCacheKey.value
        : this.coverCacheKey,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  BookCollectionsTableData copyWithCompanion(
    BookCollectionsTableCompanion data,
  ) {
    return BookCollectionsTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      title: data.title.present ? data.title.value : this.title,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      coverCacheKey: data.coverCacheKey.present
          ? data.coverCacheKey.value
          : this.coverCacheKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookCollectionsTableData(')
          ..write('uuid: $uuid, ')
          ..write('title: $title, ')
          ..write('mediaType: $mediaType, ')
          ..write('coverCacheKey: $coverCacheKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    title,
    mediaType,
    coverCacheKey,
    sortOrder,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookCollectionsTableData &&
          other.uuid == this.uuid &&
          other.title == this.title &&
          other.mediaType == this.mediaType &&
          other.coverCacheKey == this.coverCacheKey &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class BookCollectionsTableCompanion
    extends UpdateCompanion<BookCollectionsTableData> {
  final Value<String> uuid;
  final Value<String> title;
  final Value<String> mediaType;
  final Value<String?> coverCacheKey;
  final Value<int> sortOrder;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const BookCollectionsTableCompanion({
    this.uuid = const Value.absent(),
    this.title = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.coverCacheKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BookCollectionsTableCompanion.insert({
    required String uuid,
    required String title,
    this.mediaType = const Value.absent(),
    this.coverCacheKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       title = Value(title),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<BookCollectionsTableData> custom({
    Expression<String>? uuid,
    Expression<String>? title,
    Expression<String>? mediaType,
    Expression<String>? coverCacheKey,
    Expression<int>? sortOrder,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (title != null) 'title': title,
      if (mediaType != null) 'media_type': mediaType,
      if (coverCacheKey != null) 'cover_cache_key': coverCacheKey,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BookCollectionsTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? title,
    Value<String>? mediaType,
    Value<String?>? coverCacheKey,
    Value<int>? sortOrder,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return BookCollectionsTableCompanion(
      uuid: uuid ?? this.uuid,
      title: title ?? this.title,
      mediaType: mediaType ?? this.mediaType,
      coverCacheKey: coverCacheKey ?? this.coverCacheKey,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (coverCacheKey.present) {
      map['cover_cache_key'] = Variable<String>(coverCacheKey.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookCollectionsTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('title: $title, ')
          ..write('mediaType: $mediaType, ')
          ..write('coverCacheKey: $coverCacheKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BookCollectionItemsTableTable extends BookCollectionItemsTable
    with
        TableInfo<
          $BookCollectionItemsTableTable,
          BookCollectionItemsTableData
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookCollectionItemsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _collectionUuidMeta = const VerificationMeta(
    'collectionUuid',
  );
  @override
  late final GeneratedColumn<String> collectionUuid = GeneratedColumn<String>(
    'collection_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaItemUuidMeta = const VerificationMeta(
    'mediaItemUuid',
  );
  @override
  late final GeneratedColumn<String> mediaItemUuid = GeneratedColumn<String>(
    'media_item_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortIndexMeta = const VerificationMeta(
    'sortIndex',
  );
  @override
  late final GeneratedColumn<int> sortIndex = GeneratedColumn<int>(
    'sort_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    collectionUuid,
    mediaItemUuid,
    sortIndex,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'book_collection_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<BookCollectionItemsTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('collection_uuid')) {
      context.handle(
        _collectionUuidMeta,
        collectionUuid.isAcceptableOrUnknown(
          data['collection_uuid']!,
          _collectionUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_collectionUuidMeta);
    }
    if (data.containsKey('media_item_uuid')) {
      context.handle(
        _mediaItemUuidMeta,
        mediaItemUuid.isAcceptableOrUnknown(
          data['media_item_uuid']!,
          _mediaItemUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaItemUuidMeta);
    }
    if (data.containsKey('sort_index')) {
      context.handle(
        _sortIndexMeta,
        sortIndex.isAcceptableOrUnknown(data['sort_index']!, _sortIndexMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  BookCollectionItemsTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookCollectionItemsTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      collectionUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}collection_uuid'],
      )!,
      mediaItemUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_item_uuid'],
      )!,
      sortIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_index'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $BookCollectionItemsTableTable createAlias(String alias) {
    return $BookCollectionItemsTableTable(attachedDatabase, alias);
  }
}

class BookCollectionItemsTableData extends DataClass
    implements Insertable<BookCollectionItemsTableData> {
  final String uuid;
  final String collectionUuid;
  final String mediaItemUuid;
  final int sortIndex;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const BookCollectionItemsTableData({
    required this.uuid,
    required this.collectionUuid,
    required this.mediaItemUuid,
    required this.sortIndex,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['collection_uuid'] = Variable<String>(collectionUuid);
    map['media_item_uuid'] = Variable<String>(mediaItemUuid);
    map['sort_index'] = Variable<int>(sortIndex);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  BookCollectionItemsTableCompanion toCompanion(bool nullToAbsent) {
    return BookCollectionItemsTableCompanion(
      uuid: Value(uuid),
      collectionUuid: Value(collectionUuid),
      mediaItemUuid: Value(mediaItemUuid),
      sortIndex: Value(sortIndex),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory BookCollectionItemsTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookCollectionItemsTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      collectionUuid: serializer.fromJson<String>(json['collectionUuid']),
      mediaItemUuid: serializer.fromJson<String>(json['mediaItemUuid']),
      sortIndex: serializer.fromJson<int>(json['sortIndex']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'collectionUuid': serializer.toJson<String>(collectionUuid),
      'mediaItemUuid': serializer.toJson<String>(mediaItemUuid),
      'sortIndex': serializer.toJson<int>(sortIndex),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  BookCollectionItemsTableData copyWith({
    String? uuid,
    String? collectionUuid,
    String? mediaItemUuid,
    int? sortIndex,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => BookCollectionItemsTableData(
    uuid: uuid ?? this.uuid,
    collectionUuid: collectionUuid ?? this.collectionUuid,
    mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
    sortIndex: sortIndex ?? this.sortIndex,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  BookCollectionItemsTableData copyWithCompanion(
    BookCollectionItemsTableCompanion data,
  ) {
    return BookCollectionItemsTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      collectionUuid: data.collectionUuid.present
          ? data.collectionUuid.value
          : this.collectionUuid,
      mediaItemUuid: data.mediaItemUuid.present
          ? data.mediaItemUuid.value
          : this.mediaItemUuid,
      sortIndex: data.sortIndex.present ? data.sortIndex.value : this.sortIndex,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookCollectionItemsTableData(')
          ..write('uuid: $uuid, ')
          ..write('collectionUuid: $collectionUuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('sortIndex: $sortIndex, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    collectionUuid,
    mediaItemUuid,
    sortIndex,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookCollectionItemsTableData &&
          other.uuid == this.uuid &&
          other.collectionUuid == this.collectionUuid &&
          other.mediaItemUuid == this.mediaItemUuid &&
          other.sortIndex == this.sortIndex &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class BookCollectionItemsTableCompanion
    extends UpdateCompanion<BookCollectionItemsTableData> {
  final Value<String> uuid;
  final Value<String> collectionUuid;
  final Value<String> mediaItemUuid;
  final Value<int> sortIndex;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const BookCollectionItemsTableCompanion({
    this.uuid = const Value.absent(),
    this.collectionUuid = const Value.absent(),
    this.mediaItemUuid = const Value.absent(),
    this.sortIndex = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BookCollectionItemsTableCompanion.insert({
    required String uuid,
    required String collectionUuid,
    required String mediaItemUuid,
    this.sortIndex = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       collectionUuid = Value(collectionUuid),
       mediaItemUuid = Value(mediaItemUuid),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<BookCollectionItemsTableData> custom({
    Expression<String>? uuid,
    Expression<String>? collectionUuid,
    Expression<String>? mediaItemUuid,
    Expression<int>? sortIndex,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (collectionUuid != null) 'collection_uuid': collectionUuid,
      if (mediaItemUuid != null) 'media_item_uuid': mediaItemUuid,
      if (sortIndex != null) 'sort_index': sortIndex,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BookCollectionItemsTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? collectionUuid,
    Value<String>? mediaItemUuid,
    Value<int>? sortIndex,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return BookCollectionItemsTableCompanion(
      uuid: uuid ?? this.uuid,
      collectionUuid: collectionUuid ?? this.collectionUuid,
      mediaItemUuid: mediaItemUuid ?? this.mediaItemUuid,
      sortIndex: sortIndex ?? this.sortIndex,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (collectionUuid.present) {
      map['collection_uuid'] = Variable<String>(collectionUuid.value);
    }
    if (mediaItemUuid.present) {
      map['media_item_uuid'] = Variable<String>(mediaItemUuid.value);
    }
    if (sortIndex.present) {
      map['sort_index'] = Variable<int>(sortIndex.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookCollectionItemsTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('collectionUuid: $collectionUuid, ')
          ..write('mediaItemUuid: $mediaItemUuid, ')
          ..write('sortIndex: $sortIndex, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OnlineSourcesTableTable extends OnlineSourcesTable
    with TableInfo<$OnlineSourcesTableTable, OnlineSourcesTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OnlineSourcesTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _groupNameMeta = const VerificationMeta(
    'groupName',
  );
  @override
  late final GeneratedColumn<String> groupName = GeneratedColumn<String>(
    'group_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseUrlMeta = const VerificationMeta(
    'baseUrl',
  );
  @override
  late final GeneratedColumn<String> baseUrl = GeneratedColumn<String>(
    'base_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ruleJsonMeta = const VerificationMeta(
    'ruleJson',
  );
  @override
  late final GeneratedColumn<String> ruleJson = GeneratedColumn<String>(
    'rule_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    name,
    groupName,
    mediaType,
    baseUrl,
    ruleJson,
    enabled,
    sortOrder,
    lastError,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'online_sources';
  @override
  VerificationContext validateIntegrity(
    Insertable<OnlineSourcesTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('group_name')) {
      context.handle(
        _groupNameMeta,
        groupName.isAcceptableOrUnknown(data['group_name']!, _groupNameMeta),
      );
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaTypeMeta);
    }
    if (data.containsKey('base_url')) {
      context.handle(
        _baseUrlMeta,
        baseUrl.isAcceptableOrUnknown(data['base_url']!, _baseUrlMeta),
      );
    } else if (isInserting) {
      context.missing(_baseUrlMeta);
    }
    if (data.containsKey('rule_json')) {
      context.handle(
        _ruleJsonMeta,
        ruleJson.isAcceptableOrUnknown(data['rule_json']!, _ruleJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_ruleJsonMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  OnlineSourcesTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OnlineSourcesTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      groupName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_name'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      baseUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_url'],
      )!,
      ruleJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rule_json'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $OnlineSourcesTableTable createAlias(String alias) {
    return $OnlineSourcesTableTable(attachedDatabase, alias);
  }
}

class OnlineSourcesTableData extends DataClass
    implements Insertable<OnlineSourcesTableData> {
  final String uuid;
  final String name;
  final String groupName;
  final String mediaType;
  final String baseUrl;
  final String ruleJson;
  final bool enabled;
  final int sortOrder;
  final String? lastError;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const OnlineSourcesTableData({
    required this.uuid,
    required this.name,
    required this.groupName,
    required this.mediaType,
    required this.baseUrl,
    required this.ruleJson,
    required this.enabled,
    required this.sortOrder,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['name'] = Variable<String>(name);
    map['group_name'] = Variable<String>(groupName);
    map['media_type'] = Variable<String>(mediaType);
    map['base_url'] = Variable<String>(baseUrl);
    map['rule_json'] = Variable<String>(ruleJson);
    map['enabled'] = Variable<bool>(enabled);
    map['sort_order'] = Variable<int>(sortOrder);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  OnlineSourcesTableCompanion toCompanion(bool nullToAbsent) {
    return OnlineSourcesTableCompanion(
      uuid: Value(uuid),
      name: Value(name),
      groupName: Value(groupName),
      mediaType: Value(mediaType),
      baseUrl: Value(baseUrl),
      ruleJson: Value(ruleJson),
      enabled: Value(enabled),
      sortOrder: Value(sortOrder),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory OnlineSourcesTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OnlineSourcesTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      name: serializer.fromJson<String>(json['name']),
      groupName: serializer.fromJson<String>(json['groupName']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      baseUrl: serializer.fromJson<String>(json['baseUrl']),
      ruleJson: serializer.fromJson<String>(json['ruleJson']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      lastError: serializer.fromJson<String?>(json['lastError']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'name': serializer.toJson<String>(name),
      'groupName': serializer.toJson<String>(groupName),
      'mediaType': serializer.toJson<String>(mediaType),
      'baseUrl': serializer.toJson<String>(baseUrl),
      'ruleJson': serializer.toJson<String>(ruleJson),
      'enabled': serializer.toJson<bool>(enabled),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'lastError': serializer.toJson<String?>(lastError),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  OnlineSourcesTableData copyWith({
    String? uuid,
    String? name,
    String? groupName,
    String? mediaType,
    String? baseUrl,
    String? ruleJson,
    bool? enabled,
    int? sortOrder,
    Value<String?> lastError = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => OnlineSourcesTableData(
    uuid: uuid ?? this.uuid,
    name: name ?? this.name,
    groupName: groupName ?? this.groupName,
    mediaType: mediaType ?? this.mediaType,
    baseUrl: baseUrl ?? this.baseUrl,
    ruleJson: ruleJson ?? this.ruleJson,
    enabled: enabled ?? this.enabled,
    sortOrder: sortOrder ?? this.sortOrder,
    lastError: lastError.present ? lastError.value : this.lastError,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  OnlineSourcesTableData copyWithCompanion(OnlineSourcesTableCompanion data) {
    return OnlineSourcesTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      name: data.name.present ? data.name.value : this.name,
      groupName: data.groupName.present ? data.groupName.value : this.groupName,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      baseUrl: data.baseUrl.present ? data.baseUrl.value : this.baseUrl,
      ruleJson: data.ruleJson.present ? data.ruleJson.value : this.ruleJson,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OnlineSourcesTableData(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('groupName: $groupName, ')
          ..write('mediaType: $mediaType, ')
          ..write('baseUrl: $baseUrl, ')
          ..write('ruleJson: $ruleJson, ')
          ..write('enabled: $enabled, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    name,
    groupName,
    mediaType,
    baseUrl,
    ruleJson,
    enabled,
    sortOrder,
    lastError,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OnlineSourcesTableData &&
          other.uuid == this.uuid &&
          other.name == this.name &&
          other.groupName == this.groupName &&
          other.mediaType == this.mediaType &&
          other.baseUrl == this.baseUrl &&
          other.ruleJson == this.ruleJson &&
          other.enabled == this.enabled &&
          other.sortOrder == this.sortOrder &&
          other.lastError == this.lastError &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class OnlineSourcesTableCompanion
    extends UpdateCompanion<OnlineSourcesTableData> {
  final Value<String> uuid;
  final Value<String> name;
  final Value<String> groupName;
  final Value<String> mediaType;
  final Value<String> baseUrl;
  final Value<String> ruleJson;
  final Value<bool> enabled;
  final Value<int> sortOrder;
  final Value<String?> lastError;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const OnlineSourcesTableCompanion({
    this.uuid = const Value.absent(),
    this.name = const Value.absent(),
    this.groupName = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.baseUrl = const Value.absent(),
    this.ruleJson = const Value.absent(),
    this.enabled = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.lastError = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OnlineSourcesTableCompanion.insert({
    required String uuid,
    required String name,
    this.groupName = const Value.absent(),
    required String mediaType,
    required String baseUrl,
    required String ruleJson,
    this.enabled = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.lastError = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       name = Value(name),
       mediaType = Value(mediaType),
       baseUrl = Value(baseUrl),
       ruleJson = Value(ruleJson),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<OnlineSourcesTableData> custom({
    Expression<String>? uuid,
    Expression<String>? name,
    Expression<String>? groupName,
    Expression<String>? mediaType,
    Expression<String>? baseUrl,
    Expression<String>? ruleJson,
    Expression<bool>? enabled,
    Expression<int>? sortOrder,
    Expression<String>? lastError,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (name != null) 'name': name,
      if (groupName != null) 'group_name': groupName,
      if (mediaType != null) 'media_type': mediaType,
      if (baseUrl != null) 'base_url': baseUrl,
      if (ruleJson != null) 'rule_json': ruleJson,
      if (enabled != null) 'enabled': enabled,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (lastError != null) 'last_error': lastError,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OnlineSourcesTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? name,
    Value<String>? groupName,
    Value<String>? mediaType,
    Value<String>? baseUrl,
    Value<String>? ruleJson,
    Value<bool>? enabled,
    Value<int>? sortOrder,
    Value<String?>? lastError,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return OnlineSourcesTableCompanion(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      groupName: groupName ?? this.groupName,
      mediaType: mediaType ?? this.mediaType,
      baseUrl: baseUrl ?? this.baseUrl,
      ruleJson: ruleJson ?? this.ruleJson,
      enabled: enabled ?? this.enabled,
      sortOrder: sortOrder ?? this.sortOrder,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (groupName.present) {
      map['group_name'] = Variable<String>(groupName.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (baseUrl.present) {
      map['base_url'] = Variable<String>(baseUrl.value);
    }
    if (ruleJson.present) {
      map['rule_json'] = Variable<String>(ruleJson.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OnlineSourcesTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('groupName: $groupName, ')
          ..write('mediaType: $mediaType, ')
          ..write('baseUrl: $baseUrl, ')
          ..write('ruleJson: $ruleJson, ')
          ..write('enabled: $enabled, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OnlineReadingProgressTableTable extends OnlineReadingProgressTable
    with
        TableInfo<
          $OnlineReadingProgressTableTable,
          OnlineReadingProgressTableData
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OnlineReadingProgressTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceUuidMeta = const VerificationMeta(
    'sourceUuid',
  );
  @override
  late final GeneratedColumn<String> sourceUuid = GeneratedColumn<String>(
    'source_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workKeyMeta = const VerificationMeta(
    'workKey',
  );
  @override
  late final GeneratedColumn<String> workKey = GeneratedColumn<String>(
    'work_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workTitleMeta = const VerificationMeta(
    'workTitle',
  );
  @override
  late final GeneratedColumn<String> workTitle = GeneratedColumn<String>(
    'work_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _chapterKeyMeta = const VerificationMeta(
    'chapterKey',
  );
  @override
  late final GeneratedColumn<String> chapterKey = GeneratedColumn<String>(
    'chapter_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _chapterTitleMeta = const VerificationMeta(
    'chapterTitle',
  );
  @override
  late final GeneratedColumn<String> chapterTitle = GeneratedColumn<String>(
    'chapter_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _chapterIndexMeta = const VerificationMeta(
    'chapterIndex',
  );
  @override
  late final GeneratedColumn<int> chapterIndex = GeneratedColumn<int>(
    'chapter_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _pageIndexMeta = const VerificationMeta(
    'pageIndex',
  );
  @override
  late final GeneratedColumn<int> pageIndex = GeneratedColumn<int>(
    'page_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _totalPagesMeta = const VerificationMeta(
    'totalPages',
  );
  @override
  late final GeneratedColumn<int> totalPages = GeneratedColumn<int>(
    'total_pages',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _scrollFractionMeta = const VerificationMeta(
    'scrollFraction',
  );
  @override
  late final GeneratedColumn<double> scrollFraction = GeneratedColumn<double>(
    'scroll_fraction',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _progressRatioMeta = const VerificationMeta(
    'progressRatio',
  );
  @override
  late final GeneratedColumn<double> progressRatio = GeneratedColumn<double>(
    'progress_ratio',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _positionMsMeta = const VerificationMeta(
    'positionMs',
  );
  @override
  late final GeneratedColumn<int> positionMs = GeneratedColumn<int>(
    'position_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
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
  static const VerificationMeta _locatorJsonMeta = const VerificationMeta(
    'locatorJson',
  );
  @override
  late final GeneratedColumn<String> locatorJson = GeneratedColumn<String>(
    'locator_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastReadAtMeta = const VerificationMeta(
    'lastReadAt',
  );
  @override
  late final GeneratedColumn<int> lastReadAt = GeneratedColumn<int>(
    'last_read_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    sourceUuid,
    workKey,
    mediaType,
    workTitle,
    coverUrl,
    author,
    chapterKey,
    chapterTitle,
    chapterIndex,
    pageIndex,
    totalPages,
    scrollFraction,
    progressRatio,
    positionMs,
    durationMs,
    locatorJson,
    lastReadAt,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'online_reading_progress';
  @override
  VerificationContext validateIntegrity(
    Insertable<OnlineReadingProgressTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('source_uuid')) {
      context.handle(
        _sourceUuidMeta,
        sourceUuid.isAcceptableOrUnknown(data['source_uuid']!, _sourceUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceUuidMeta);
    }
    if (data.containsKey('work_key')) {
      context.handle(
        _workKeyMeta,
        workKey.isAcceptableOrUnknown(data['work_key']!, _workKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_workKeyMeta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaTypeMeta);
    }
    if (data.containsKey('work_title')) {
      context.handle(
        _workTitleMeta,
        workTitle.isAcceptableOrUnknown(data['work_title']!, _workTitleMeta),
      );
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('chapter_key')) {
      context.handle(
        _chapterKeyMeta,
        chapterKey.isAcceptableOrUnknown(data['chapter_key']!, _chapterKeyMeta),
      );
    }
    if (data.containsKey('chapter_title')) {
      context.handle(
        _chapterTitleMeta,
        chapterTitle.isAcceptableOrUnknown(
          data['chapter_title']!,
          _chapterTitleMeta,
        ),
      );
    }
    if (data.containsKey('chapter_index')) {
      context.handle(
        _chapterIndexMeta,
        chapterIndex.isAcceptableOrUnknown(
          data['chapter_index']!,
          _chapterIndexMeta,
        ),
      );
    }
    if (data.containsKey('page_index')) {
      context.handle(
        _pageIndexMeta,
        pageIndex.isAcceptableOrUnknown(data['page_index']!, _pageIndexMeta),
      );
    }
    if (data.containsKey('total_pages')) {
      context.handle(
        _totalPagesMeta,
        totalPages.isAcceptableOrUnknown(data['total_pages']!, _totalPagesMeta),
      );
    }
    if (data.containsKey('scroll_fraction')) {
      context.handle(
        _scrollFractionMeta,
        scrollFraction.isAcceptableOrUnknown(
          data['scroll_fraction']!,
          _scrollFractionMeta,
        ),
      );
    }
    if (data.containsKey('progress_ratio')) {
      context.handle(
        _progressRatioMeta,
        progressRatio.isAcceptableOrUnknown(
          data['progress_ratio']!,
          _progressRatioMeta,
        ),
      );
    }
    if (data.containsKey('position_ms')) {
      context.handle(
        _positionMsMeta,
        positionMs.isAcceptableOrUnknown(data['position_ms']!, _positionMsMeta),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('locator_json')) {
      context.handle(
        _locatorJsonMeta,
        locatorJson.isAcceptableOrUnknown(
          data['locator_json']!,
          _locatorJsonMeta,
        ),
      );
    }
    if (data.containsKey('last_read_at')) {
      context.handle(
        _lastReadAtMeta,
        lastReadAt.isAcceptableOrUnknown(
          data['last_read_at']!,
          _lastReadAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastReadAtMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceUuid, workKey},
  ];
  @override
  OnlineReadingProgressTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OnlineReadingProgressTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      sourceUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_uuid'],
      )!,
      workKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}work_key'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      workTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}work_title'],
      )!,
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      chapterKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_key'],
      )!,
      chapterTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_title'],
      )!,
      chapterIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chapter_index'],
      )!,
      pageIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_index'],
      )!,
      totalPages: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_pages'],
      )!,
      scrollFraction: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}scroll_fraction'],
      )!,
      progressRatio: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}progress_ratio'],
      )!,
      positionMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position_ms'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      locatorJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}locator_json'],
      ),
      lastReadAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_read_at'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $OnlineReadingProgressTableTable createAlias(String alias) {
    return $OnlineReadingProgressTableTable(attachedDatabase, alias);
  }
}

class OnlineReadingProgressTableData extends DataClass
    implements Insertable<OnlineReadingProgressTableData> {
  final String uuid;
  final String sourceUuid;
  final String workKey;
  final String mediaType;
  final String workTitle;
  final String? coverUrl;
  final String? author;
  final String chapterKey;
  final String chapterTitle;
  final int chapterIndex;
  final int pageIndex;
  final int totalPages;
  final double scrollFraction;
  final double progressRatio;
  final int positionMs;
  final int durationMs;
  final String? locatorJson;
  final int lastReadAt;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const OnlineReadingProgressTableData({
    required this.uuid,
    required this.sourceUuid,
    required this.workKey,
    required this.mediaType,
    required this.workTitle,
    this.coverUrl,
    this.author,
    required this.chapterKey,
    required this.chapterTitle,
    required this.chapterIndex,
    required this.pageIndex,
    required this.totalPages,
    required this.scrollFraction,
    required this.progressRatio,
    required this.positionMs,
    required this.durationMs,
    this.locatorJson,
    required this.lastReadAt,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['source_uuid'] = Variable<String>(sourceUuid);
    map['work_key'] = Variable<String>(workKey);
    map['media_type'] = Variable<String>(mediaType);
    map['work_title'] = Variable<String>(workTitle);
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    map['chapter_key'] = Variable<String>(chapterKey);
    map['chapter_title'] = Variable<String>(chapterTitle);
    map['chapter_index'] = Variable<int>(chapterIndex);
    map['page_index'] = Variable<int>(pageIndex);
    map['total_pages'] = Variable<int>(totalPages);
    map['scroll_fraction'] = Variable<double>(scrollFraction);
    map['progress_ratio'] = Variable<double>(progressRatio);
    map['position_ms'] = Variable<int>(positionMs);
    map['duration_ms'] = Variable<int>(durationMs);
    if (!nullToAbsent || locatorJson != null) {
      map['locator_json'] = Variable<String>(locatorJson);
    }
    map['last_read_at'] = Variable<int>(lastReadAt);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  OnlineReadingProgressTableCompanion toCompanion(bool nullToAbsent) {
    return OnlineReadingProgressTableCompanion(
      uuid: Value(uuid),
      sourceUuid: Value(sourceUuid),
      workKey: Value(workKey),
      mediaType: Value(mediaType),
      workTitle: Value(workTitle),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
      chapterKey: Value(chapterKey),
      chapterTitle: Value(chapterTitle),
      chapterIndex: Value(chapterIndex),
      pageIndex: Value(pageIndex),
      totalPages: Value(totalPages),
      scrollFraction: Value(scrollFraction),
      progressRatio: Value(progressRatio),
      positionMs: Value(positionMs),
      durationMs: Value(durationMs),
      locatorJson: locatorJson == null && nullToAbsent
          ? const Value.absent()
          : Value(locatorJson),
      lastReadAt: Value(lastReadAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory OnlineReadingProgressTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OnlineReadingProgressTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      sourceUuid: serializer.fromJson<String>(json['sourceUuid']),
      workKey: serializer.fromJson<String>(json['workKey']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      workTitle: serializer.fromJson<String>(json['workTitle']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      author: serializer.fromJson<String?>(json['author']),
      chapterKey: serializer.fromJson<String>(json['chapterKey']),
      chapterTitle: serializer.fromJson<String>(json['chapterTitle']),
      chapterIndex: serializer.fromJson<int>(json['chapterIndex']),
      pageIndex: serializer.fromJson<int>(json['pageIndex']),
      totalPages: serializer.fromJson<int>(json['totalPages']),
      scrollFraction: serializer.fromJson<double>(json['scrollFraction']),
      progressRatio: serializer.fromJson<double>(json['progressRatio']),
      positionMs: serializer.fromJson<int>(json['positionMs']),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      locatorJson: serializer.fromJson<String?>(json['locatorJson']),
      lastReadAt: serializer.fromJson<int>(json['lastReadAt']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'sourceUuid': serializer.toJson<String>(sourceUuid),
      'workKey': serializer.toJson<String>(workKey),
      'mediaType': serializer.toJson<String>(mediaType),
      'workTitle': serializer.toJson<String>(workTitle),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'author': serializer.toJson<String?>(author),
      'chapterKey': serializer.toJson<String>(chapterKey),
      'chapterTitle': serializer.toJson<String>(chapterTitle),
      'chapterIndex': serializer.toJson<int>(chapterIndex),
      'pageIndex': serializer.toJson<int>(pageIndex),
      'totalPages': serializer.toJson<int>(totalPages),
      'scrollFraction': serializer.toJson<double>(scrollFraction),
      'progressRatio': serializer.toJson<double>(progressRatio),
      'positionMs': serializer.toJson<int>(positionMs),
      'durationMs': serializer.toJson<int>(durationMs),
      'locatorJson': serializer.toJson<String?>(locatorJson),
      'lastReadAt': serializer.toJson<int>(lastReadAt),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  OnlineReadingProgressTableData copyWith({
    String? uuid,
    String? sourceUuid,
    String? workKey,
    String? mediaType,
    String? workTitle,
    Value<String?> coverUrl = const Value.absent(),
    Value<String?> author = const Value.absent(),
    String? chapterKey,
    String? chapterTitle,
    int? chapterIndex,
    int? pageIndex,
    int? totalPages,
    double? scrollFraction,
    double? progressRatio,
    int? positionMs,
    int? durationMs,
    Value<String?> locatorJson = const Value.absent(),
    int? lastReadAt,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => OnlineReadingProgressTableData(
    uuid: uuid ?? this.uuid,
    sourceUuid: sourceUuid ?? this.sourceUuid,
    workKey: workKey ?? this.workKey,
    mediaType: mediaType ?? this.mediaType,
    workTitle: workTitle ?? this.workTitle,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    author: author.present ? author.value : this.author,
    chapterKey: chapterKey ?? this.chapterKey,
    chapterTitle: chapterTitle ?? this.chapterTitle,
    chapterIndex: chapterIndex ?? this.chapterIndex,
    pageIndex: pageIndex ?? this.pageIndex,
    totalPages: totalPages ?? this.totalPages,
    scrollFraction: scrollFraction ?? this.scrollFraction,
    progressRatio: progressRatio ?? this.progressRatio,
    positionMs: positionMs ?? this.positionMs,
    durationMs: durationMs ?? this.durationMs,
    locatorJson: locatorJson.present ? locatorJson.value : this.locatorJson,
    lastReadAt: lastReadAt ?? this.lastReadAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  OnlineReadingProgressTableData copyWithCompanion(
    OnlineReadingProgressTableCompanion data,
  ) {
    return OnlineReadingProgressTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      sourceUuid: data.sourceUuid.present
          ? data.sourceUuid.value
          : this.sourceUuid,
      workKey: data.workKey.present ? data.workKey.value : this.workKey,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      workTitle: data.workTitle.present ? data.workTitle.value : this.workTitle,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      author: data.author.present ? data.author.value : this.author,
      chapterKey: data.chapterKey.present
          ? data.chapterKey.value
          : this.chapterKey,
      chapterTitle: data.chapterTitle.present
          ? data.chapterTitle.value
          : this.chapterTitle,
      chapterIndex: data.chapterIndex.present
          ? data.chapterIndex.value
          : this.chapterIndex,
      pageIndex: data.pageIndex.present ? data.pageIndex.value : this.pageIndex,
      totalPages: data.totalPages.present
          ? data.totalPages.value
          : this.totalPages,
      scrollFraction: data.scrollFraction.present
          ? data.scrollFraction.value
          : this.scrollFraction,
      progressRatio: data.progressRatio.present
          ? data.progressRatio.value
          : this.progressRatio,
      positionMs: data.positionMs.present
          ? data.positionMs.value
          : this.positionMs,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      locatorJson: data.locatorJson.present
          ? data.locatorJson.value
          : this.locatorJson,
      lastReadAt: data.lastReadAt.present
          ? data.lastReadAt.value
          : this.lastReadAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OnlineReadingProgressTableData(')
          ..write('uuid: $uuid, ')
          ..write('sourceUuid: $sourceUuid, ')
          ..write('workKey: $workKey, ')
          ..write('mediaType: $mediaType, ')
          ..write('workTitle: $workTitle, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('author: $author, ')
          ..write('chapterKey: $chapterKey, ')
          ..write('chapterTitle: $chapterTitle, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('totalPages: $totalPages, ')
          ..write('scrollFraction: $scrollFraction, ')
          ..write('progressRatio: $progressRatio, ')
          ..write('positionMs: $positionMs, ')
          ..write('durationMs: $durationMs, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    uuid,
    sourceUuid,
    workKey,
    mediaType,
    workTitle,
    coverUrl,
    author,
    chapterKey,
    chapterTitle,
    chapterIndex,
    pageIndex,
    totalPages,
    scrollFraction,
    progressRatio,
    positionMs,
    durationMs,
    locatorJson,
    lastReadAt,
    createdAt,
    updatedAt,
    isDeleted,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OnlineReadingProgressTableData &&
          other.uuid == this.uuid &&
          other.sourceUuid == this.sourceUuid &&
          other.workKey == this.workKey &&
          other.mediaType == this.mediaType &&
          other.workTitle == this.workTitle &&
          other.coverUrl == this.coverUrl &&
          other.author == this.author &&
          other.chapterKey == this.chapterKey &&
          other.chapterTitle == this.chapterTitle &&
          other.chapterIndex == this.chapterIndex &&
          other.pageIndex == this.pageIndex &&
          other.totalPages == this.totalPages &&
          other.scrollFraction == this.scrollFraction &&
          other.progressRatio == this.progressRatio &&
          other.positionMs == this.positionMs &&
          other.durationMs == this.durationMs &&
          other.locatorJson == this.locatorJson &&
          other.lastReadAt == this.lastReadAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class OnlineReadingProgressTableCompanion
    extends UpdateCompanion<OnlineReadingProgressTableData> {
  final Value<String> uuid;
  final Value<String> sourceUuid;
  final Value<String> workKey;
  final Value<String> mediaType;
  final Value<String> workTitle;
  final Value<String?> coverUrl;
  final Value<String?> author;
  final Value<String> chapterKey;
  final Value<String> chapterTitle;
  final Value<int> chapterIndex;
  final Value<int> pageIndex;
  final Value<int> totalPages;
  final Value<double> scrollFraction;
  final Value<double> progressRatio;
  final Value<int> positionMs;
  final Value<int> durationMs;
  final Value<String?> locatorJson;
  final Value<int> lastReadAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const OnlineReadingProgressTableCompanion({
    this.uuid = const Value.absent(),
    this.sourceUuid = const Value.absent(),
    this.workKey = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.workTitle = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.author = const Value.absent(),
    this.chapterKey = const Value.absent(),
    this.chapterTitle = const Value.absent(),
    this.chapterIndex = const Value.absent(),
    this.pageIndex = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.scrollFraction = const Value.absent(),
    this.progressRatio = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.locatorJson = const Value.absent(),
    this.lastReadAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OnlineReadingProgressTableCompanion.insert({
    required String uuid,
    required String sourceUuid,
    required String workKey,
    required String mediaType,
    this.workTitle = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.author = const Value.absent(),
    this.chapterKey = const Value.absent(),
    this.chapterTitle = const Value.absent(),
    this.chapterIndex = const Value.absent(),
    this.pageIndex = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.scrollFraction = const Value.absent(),
    this.progressRatio = const Value.absent(),
    this.positionMs = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.locatorJson = const Value.absent(),
    required int lastReadAt,
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       sourceUuid = Value(sourceUuid),
       workKey = Value(workKey),
       mediaType = Value(mediaType),
       lastReadAt = Value(lastReadAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<OnlineReadingProgressTableData> custom({
    Expression<String>? uuid,
    Expression<String>? sourceUuid,
    Expression<String>? workKey,
    Expression<String>? mediaType,
    Expression<String>? workTitle,
    Expression<String>? coverUrl,
    Expression<String>? author,
    Expression<String>? chapterKey,
    Expression<String>? chapterTitle,
    Expression<int>? chapterIndex,
    Expression<int>? pageIndex,
    Expression<int>? totalPages,
    Expression<double>? scrollFraction,
    Expression<double>? progressRatio,
    Expression<int>? positionMs,
    Expression<int>? durationMs,
    Expression<String>? locatorJson,
    Expression<int>? lastReadAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (sourceUuid != null) 'source_uuid': sourceUuid,
      if (workKey != null) 'work_key': workKey,
      if (mediaType != null) 'media_type': mediaType,
      if (workTitle != null) 'work_title': workTitle,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (author != null) 'author': author,
      if (chapterKey != null) 'chapter_key': chapterKey,
      if (chapterTitle != null) 'chapter_title': chapterTitle,
      if (chapterIndex != null) 'chapter_index': chapterIndex,
      if (pageIndex != null) 'page_index': pageIndex,
      if (totalPages != null) 'total_pages': totalPages,
      if (scrollFraction != null) 'scroll_fraction': scrollFraction,
      if (progressRatio != null) 'progress_ratio': progressRatio,
      if (positionMs != null) 'position_ms': positionMs,
      if (durationMs != null) 'duration_ms': durationMs,
      if (locatorJson != null) 'locator_json': locatorJson,
      if (lastReadAt != null) 'last_read_at': lastReadAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OnlineReadingProgressTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? sourceUuid,
    Value<String>? workKey,
    Value<String>? mediaType,
    Value<String>? workTitle,
    Value<String?>? coverUrl,
    Value<String?>? author,
    Value<String>? chapterKey,
    Value<String>? chapterTitle,
    Value<int>? chapterIndex,
    Value<int>? pageIndex,
    Value<int>? totalPages,
    Value<double>? scrollFraction,
    Value<double>? progressRatio,
    Value<int>? positionMs,
    Value<int>? durationMs,
    Value<String?>? locatorJson,
    Value<int>? lastReadAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return OnlineReadingProgressTableCompanion(
      uuid: uuid ?? this.uuid,
      sourceUuid: sourceUuid ?? this.sourceUuid,
      workKey: workKey ?? this.workKey,
      mediaType: mediaType ?? this.mediaType,
      workTitle: workTitle ?? this.workTitle,
      coverUrl: coverUrl ?? this.coverUrl,
      author: author ?? this.author,
      chapterKey: chapterKey ?? this.chapterKey,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      pageIndex: pageIndex ?? this.pageIndex,
      totalPages: totalPages ?? this.totalPages,
      scrollFraction: scrollFraction ?? this.scrollFraction,
      progressRatio: progressRatio ?? this.progressRatio,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      locatorJson: locatorJson ?? this.locatorJson,
      lastReadAt: lastReadAt ?? this.lastReadAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (sourceUuid.present) {
      map['source_uuid'] = Variable<String>(sourceUuid.value);
    }
    if (workKey.present) {
      map['work_key'] = Variable<String>(workKey.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (workTitle.present) {
      map['work_title'] = Variable<String>(workTitle.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (chapterKey.present) {
      map['chapter_key'] = Variable<String>(chapterKey.value);
    }
    if (chapterTitle.present) {
      map['chapter_title'] = Variable<String>(chapterTitle.value);
    }
    if (chapterIndex.present) {
      map['chapter_index'] = Variable<int>(chapterIndex.value);
    }
    if (pageIndex.present) {
      map['page_index'] = Variable<int>(pageIndex.value);
    }
    if (totalPages.present) {
      map['total_pages'] = Variable<int>(totalPages.value);
    }
    if (scrollFraction.present) {
      map['scroll_fraction'] = Variable<double>(scrollFraction.value);
    }
    if (progressRatio.present) {
      map['progress_ratio'] = Variable<double>(progressRatio.value);
    }
    if (positionMs.present) {
      map['position_ms'] = Variable<int>(positionMs.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (locatorJson.present) {
      map['locator_json'] = Variable<String>(locatorJson.value);
    }
    if (lastReadAt.present) {
      map['last_read_at'] = Variable<int>(lastReadAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OnlineReadingProgressTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('sourceUuid: $sourceUuid, ')
          ..write('workKey: $workKey, ')
          ..write('mediaType: $mediaType, ')
          ..write('workTitle: $workTitle, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('author: $author, ')
          ..write('chapterKey: $chapterKey, ')
          ..write('chapterTitle: $chapterTitle, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('pageIndex: $pageIndex, ')
          ..write('totalPages: $totalPages, ')
          ..write('scrollFraction: $scrollFraction, ')
          ..write('progressRatio: $progressRatio, ')
          ..write('positionMs: $positionMs, ')
          ..write('durationMs: $durationMs, ')
          ..write('locatorJson: $locatorJson, ')
          ..write('lastReadAt: $lastReadAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OnlineFavoritesTableTable extends OnlineFavoritesTable
    with TableInfo<$OnlineFavoritesTableTable, OnlineFavoritesTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OnlineFavoritesTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceUuidMeta = const VerificationMeta(
    'sourceUuid',
  );
  @override
  late final GeneratedColumn<String> sourceUuid = GeneratedColumn<String>(
    'source_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workKeyMeta = const VerificationMeta(
    'workKey',
  );
  @override
  late final GeneratedColumn<String> workKey = GeneratedColumn<String>(
    'work_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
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
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _latestChapterMeta = const VerificationMeta(
    'latestChapter',
  );
  @override
  late final GeneratedColumn<String> latestChapter = GeneratedColumn<String>(
    'latest_chapter',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _savedAtMeta = const VerificationMeta(
    'savedAt',
  );
  @override
  late final GeneratedColumn<int> savedAt = GeneratedColumn<int>(
    'saved_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    sourceUuid,
    workKey,
    mediaType,
    title,
    author,
    coverUrl,
    summary,
    latestChapter,
    category,
    savedAt,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'online_favorites';
  @override
  VerificationContext validateIntegrity(
    Insertable<OnlineFavoritesTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('source_uuid')) {
      context.handle(
        _sourceUuidMeta,
        sourceUuid.isAcceptableOrUnknown(data['source_uuid']!, _sourceUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceUuidMeta);
    }
    if (data.containsKey('work_key')) {
      context.handle(
        _workKeyMeta,
        workKey.isAcceptableOrUnknown(data['work_key']!, _workKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_workKeyMeta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaTypeMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('latest_chapter')) {
      context.handle(
        _latestChapterMeta,
        latestChapter.isAcceptableOrUnknown(
          data['latest_chapter']!,
          _latestChapterMeta,
        ),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('saved_at')) {
      context.handle(
        _savedAtMeta,
        savedAt.isAcceptableOrUnknown(data['saved_at']!, _savedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_savedAtMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceUuid, workKey},
  ];
  @override
  OnlineFavoritesTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OnlineFavoritesTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      sourceUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_uuid'],
      )!,
      workKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}work_key'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      ),
      latestChapter: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}latest_chapter'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      ),
      savedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}saved_at'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $OnlineFavoritesTableTable createAlias(String alias) {
    return $OnlineFavoritesTableTable(attachedDatabase, alias);
  }
}

class OnlineFavoritesTableData extends DataClass
    implements Insertable<OnlineFavoritesTableData> {
  final String uuid;
  final String sourceUuid;
  final String workKey;
  final String mediaType;
  final String title;
  final String? author;
  final String? coverUrl;
  final String? summary;
  final String? latestChapter;
  final String? category;
  final int savedAt;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const OnlineFavoritesTableData({
    required this.uuid,
    required this.sourceUuid,
    required this.workKey,
    required this.mediaType,
    required this.title,
    this.author,
    this.coverUrl,
    this.summary,
    this.latestChapter,
    this.category,
    required this.savedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['source_uuid'] = Variable<String>(sourceUuid);
    map['work_key'] = Variable<String>(workKey);
    map['media_type'] = Variable<String>(mediaType);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    if (!nullToAbsent || summary != null) {
      map['summary'] = Variable<String>(summary);
    }
    if (!nullToAbsent || latestChapter != null) {
      map['latest_chapter'] = Variable<String>(latestChapter);
    }
    if (!nullToAbsent || category != null) {
      map['category'] = Variable<String>(category);
    }
    map['saved_at'] = Variable<int>(savedAt);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  OnlineFavoritesTableCompanion toCompanion(bool nullToAbsent) {
    return OnlineFavoritesTableCompanion(
      uuid: Value(uuid),
      sourceUuid: Value(sourceUuid),
      workKey: Value(workKey),
      mediaType: Value(mediaType),
      title: Value(title),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      summary: summary == null && nullToAbsent
          ? const Value.absent()
          : Value(summary),
      latestChapter: latestChapter == null && nullToAbsent
          ? const Value.absent()
          : Value(latestChapter),
      category: category == null && nullToAbsent
          ? const Value.absent()
          : Value(category),
      savedAt: Value(savedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory OnlineFavoritesTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OnlineFavoritesTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      sourceUuid: serializer.fromJson<String>(json['sourceUuid']),
      workKey: serializer.fromJson<String>(json['workKey']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      title: serializer.fromJson<String>(json['title']),
      author: serializer.fromJson<String?>(json['author']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      summary: serializer.fromJson<String?>(json['summary']),
      latestChapter: serializer.fromJson<String?>(json['latestChapter']),
      category: serializer.fromJson<String?>(json['category']),
      savedAt: serializer.fromJson<int>(json['savedAt']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'sourceUuid': serializer.toJson<String>(sourceUuid),
      'workKey': serializer.toJson<String>(workKey),
      'mediaType': serializer.toJson<String>(mediaType),
      'title': serializer.toJson<String>(title),
      'author': serializer.toJson<String?>(author),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'summary': serializer.toJson<String?>(summary),
      'latestChapter': serializer.toJson<String?>(latestChapter),
      'category': serializer.toJson<String?>(category),
      'savedAt': serializer.toJson<int>(savedAt),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  OnlineFavoritesTableData copyWith({
    String? uuid,
    String? sourceUuid,
    String? workKey,
    String? mediaType,
    String? title,
    Value<String?> author = const Value.absent(),
    Value<String?> coverUrl = const Value.absent(),
    Value<String?> summary = const Value.absent(),
    Value<String?> latestChapter = const Value.absent(),
    Value<String?> category = const Value.absent(),
    int? savedAt,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => OnlineFavoritesTableData(
    uuid: uuid ?? this.uuid,
    sourceUuid: sourceUuid ?? this.sourceUuid,
    workKey: workKey ?? this.workKey,
    mediaType: mediaType ?? this.mediaType,
    title: title ?? this.title,
    author: author.present ? author.value : this.author,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    summary: summary.present ? summary.value : this.summary,
    latestChapter: latestChapter.present
        ? latestChapter.value
        : this.latestChapter,
    category: category.present ? category.value : this.category,
    savedAt: savedAt ?? this.savedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  OnlineFavoritesTableData copyWithCompanion(
    OnlineFavoritesTableCompanion data,
  ) {
    return OnlineFavoritesTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      sourceUuid: data.sourceUuid.present
          ? data.sourceUuid.value
          : this.sourceUuid,
      workKey: data.workKey.present ? data.workKey.value : this.workKey,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      title: data.title.present ? data.title.value : this.title,
      author: data.author.present ? data.author.value : this.author,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      summary: data.summary.present ? data.summary.value : this.summary,
      latestChapter: data.latestChapter.present
          ? data.latestChapter.value
          : this.latestChapter,
      category: data.category.present ? data.category.value : this.category,
      savedAt: data.savedAt.present ? data.savedAt.value : this.savedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OnlineFavoritesTableData(')
          ..write('uuid: $uuid, ')
          ..write('sourceUuid: $sourceUuid, ')
          ..write('workKey: $workKey, ')
          ..write('mediaType: $mediaType, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('summary: $summary, ')
          ..write('latestChapter: $latestChapter, ')
          ..write('category: $category, ')
          ..write('savedAt: $savedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    sourceUuid,
    workKey,
    mediaType,
    title,
    author,
    coverUrl,
    summary,
    latestChapter,
    category,
    savedAt,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OnlineFavoritesTableData &&
          other.uuid == this.uuid &&
          other.sourceUuid == this.sourceUuid &&
          other.workKey == this.workKey &&
          other.mediaType == this.mediaType &&
          other.title == this.title &&
          other.author == this.author &&
          other.coverUrl == this.coverUrl &&
          other.summary == this.summary &&
          other.latestChapter == this.latestChapter &&
          other.category == this.category &&
          other.savedAt == this.savedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class OnlineFavoritesTableCompanion
    extends UpdateCompanion<OnlineFavoritesTableData> {
  final Value<String> uuid;
  final Value<String> sourceUuid;
  final Value<String> workKey;
  final Value<String> mediaType;
  final Value<String> title;
  final Value<String?> author;
  final Value<String?> coverUrl;
  final Value<String?> summary;
  final Value<String?> latestChapter;
  final Value<String?> category;
  final Value<int> savedAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const OnlineFavoritesTableCompanion({
    this.uuid = const Value.absent(),
    this.sourceUuid = const Value.absent(),
    this.workKey = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.title = const Value.absent(),
    this.author = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.summary = const Value.absent(),
    this.latestChapter = const Value.absent(),
    this.category = const Value.absent(),
    this.savedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OnlineFavoritesTableCompanion.insert({
    required String uuid,
    required String sourceUuid,
    required String workKey,
    required String mediaType,
    required String title,
    this.author = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.summary = const Value.absent(),
    this.latestChapter = const Value.absent(),
    this.category = const Value.absent(),
    required int savedAt,
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       sourceUuid = Value(sourceUuid),
       workKey = Value(workKey),
       mediaType = Value(mediaType),
       title = Value(title),
       savedAt = Value(savedAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<OnlineFavoritesTableData> custom({
    Expression<String>? uuid,
    Expression<String>? sourceUuid,
    Expression<String>? workKey,
    Expression<String>? mediaType,
    Expression<String>? title,
    Expression<String>? author,
    Expression<String>? coverUrl,
    Expression<String>? summary,
    Expression<String>? latestChapter,
    Expression<String>? category,
    Expression<int>? savedAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (sourceUuid != null) 'source_uuid': sourceUuid,
      if (workKey != null) 'work_key': workKey,
      if (mediaType != null) 'media_type': mediaType,
      if (title != null) 'title': title,
      if (author != null) 'author': author,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (summary != null) 'summary': summary,
      if (latestChapter != null) 'latest_chapter': latestChapter,
      if (category != null) 'category': category,
      if (savedAt != null) 'saved_at': savedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OnlineFavoritesTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? sourceUuid,
    Value<String>? workKey,
    Value<String>? mediaType,
    Value<String>? title,
    Value<String?>? author,
    Value<String?>? coverUrl,
    Value<String?>? summary,
    Value<String?>? latestChapter,
    Value<String?>? category,
    Value<int>? savedAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return OnlineFavoritesTableCompanion(
      uuid: uuid ?? this.uuid,
      sourceUuid: sourceUuid ?? this.sourceUuid,
      workKey: workKey ?? this.workKey,
      mediaType: mediaType ?? this.mediaType,
      title: title ?? this.title,
      author: author ?? this.author,
      coverUrl: coverUrl ?? this.coverUrl,
      summary: summary ?? this.summary,
      latestChapter: latestChapter ?? this.latestChapter,
      category: category ?? this.category,
      savedAt: savedAt ?? this.savedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (sourceUuid.present) {
      map['source_uuid'] = Variable<String>(sourceUuid.value);
    }
    if (workKey.present) {
      map['work_key'] = Variable<String>(workKey.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (latestChapter.present) {
      map['latest_chapter'] = Variable<String>(latestChapter.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (savedAt.present) {
      map['saved_at'] = Variable<int>(savedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OnlineFavoritesTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('sourceUuid: $sourceUuid, ')
          ..write('workKey: $workKey, ')
          ..write('mediaType: $mediaType, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('summary: $summary, ')
          ..write('latestChapter: $latestChapter, ')
          ..write('category: $category, ')
          ..write('savedAt: $savedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MediaTagsTableTable extends MediaTagsTable
    with TableInfo<$MediaTagsTableTable, MediaTagsTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaTagsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('#3B82F6'),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    name,
    colorHex,
    sortOrder,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaTagsTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  MediaTagsTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaTagsTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $MediaTagsTableTable createAlias(String alias) {
    return $MediaTagsTableTable(attachedDatabase, alias);
  }
}

class MediaTagsTableData extends DataClass
    implements Insertable<MediaTagsTableData> {
  final String uuid;
  final String name;
  final String colorHex;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const MediaTagsTableData({
    required this.uuid,
    required this.name,
    required this.colorHex,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['name'] = Variable<String>(name);
    map['color_hex'] = Variable<String>(colorHex);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  MediaTagsTableCompanion toCompanion(bool nullToAbsent) {
    return MediaTagsTableCompanion(
      uuid: Value(uuid),
      name: Value(name),
      colorHex: Value(colorHex),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory MediaTagsTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaTagsTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      name: serializer.fromJson<String>(json['name']),
      colorHex: serializer.fromJson<String>(json['colorHex']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'name': serializer.toJson<String>(name),
      'colorHex': serializer.toJson<String>(colorHex),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  MediaTagsTableData copyWith({
    String? uuid,
    String? name,
    String? colorHex,
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => MediaTagsTableData(
    uuid: uuid ?? this.uuid,
    name: name ?? this.name,
    colorHex: colorHex ?? this.colorHex,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  MediaTagsTableData copyWithCompanion(MediaTagsTableCompanion data) {
    return MediaTagsTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      name: data.name.present ? data.name.value : this.name,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaTagsTableData(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('colorHex: $colorHex, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    name,
    colorHex,
    sortOrder,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaTagsTableData &&
          other.uuid == this.uuid &&
          other.name == this.name &&
          other.colorHex == this.colorHex &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class MediaTagsTableCompanion extends UpdateCompanion<MediaTagsTableData> {
  final Value<String> uuid;
  final Value<String> name;
  final Value<String> colorHex;
  final Value<int> sortOrder;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const MediaTagsTableCompanion({
    this.uuid = const Value.absent(),
    this.name = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MediaTagsTableCompanion.insert({
    required String uuid,
    required String name,
    this.colorHex = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<MediaTagsTableData> custom({
    Expression<String>? uuid,
    Expression<String>? name,
    Expression<String>? colorHex,
    Expression<int>? sortOrder,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (name != null) 'name': name,
      if (colorHex != null) 'color_hex': colorHex,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MediaTagsTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? name,
    Value<String>? colorHex,
    Value<int>? sortOrder,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return MediaTagsTableCompanion(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      colorHex: colorHex ?? this.colorHex,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaTagsTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('colorHex: $colorHex, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SmartViewsTableTable extends SmartViewsTable
    with TableInfo<$SmartViewsTableTable, SmartViewsTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SmartViewsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ruleJsonMeta = const VerificationMeta(
    'ruleJson',
  );
  @override
  late final GeneratedColumn<String> ruleJson = GeneratedColumn<String>(
    'rule_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('#3B82F6'),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    name,
    mediaType,
    ruleJson,
    colorHex,
    sortOrder,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'smart_views';
  @override
  VerificationContext validateIntegrity(
    Insertable<SmartViewsTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    }
    if (data.containsKey('rule_json')) {
      context.handle(
        _ruleJsonMeta,
        ruleJson.isAcceptableOrUnknown(data['rule_json']!, _ruleJsonMeta),
      );
    }
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  SmartViewsTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SmartViewsTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      ),
      ruleJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rule_json'],
      )!,
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $SmartViewsTableTable createAlias(String alias) {
    return $SmartViewsTableTable(attachedDatabase, alias);
  }
}

class SmartViewsTableData extends DataClass
    implements Insertable<SmartViewsTableData> {
  final String uuid;
  final String name;
  final String? mediaType;
  final String ruleJson;
  final String colorHex;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const SmartViewsTableData({
    required this.uuid,
    required this.name,
    this.mediaType,
    required this.ruleJson,
    required this.colorHex,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || mediaType != null) {
      map['media_type'] = Variable<String>(mediaType);
    }
    map['rule_json'] = Variable<String>(ruleJson);
    map['color_hex'] = Variable<String>(colorHex);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  SmartViewsTableCompanion toCompanion(bool nullToAbsent) {
    return SmartViewsTableCompanion(
      uuid: Value(uuid),
      name: Value(name),
      mediaType: mediaType == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaType),
      ruleJson: Value(ruleJson),
      colorHex: Value(colorHex),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory SmartViewsTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SmartViewsTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      name: serializer.fromJson<String>(json['name']),
      mediaType: serializer.fromJson<String?>(json['mediaType']),
      ruleJson: serializer.fromJson<String>(json['ruleJson']),
      colorHex: serializer.fromJson<String>(json['colorHex']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'name': serializer.toJson<String>(name),
      'mediaType': serializer.toJson<String?>(mediaType),
      'ruleJson': serializer.toJson<String>(ruleJson),
      'colorHex': serializer.toJson<String>(colorHex),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  SmartViewsTableData copyWith({
    String? uuid,
    String? name,
    Value<String?> mediaType = const Value.absent(),
    String? ruleJson,
    String? colorHex,
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => SmartViewsTableData(
    uuid: uuid ?? this.uuid,
    name: name ?? this.name,
    mediaType: mediaType.present ? mediaType.value : this.mediaType,
    ruleJson: ruleJson ?? this.ruleJson,
    colorHex: colorHex ?? this.colorHex,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  SmartViewsTableData copyWithCompanion(SmartViewsTableCompanion data) {
    return SmartViewsTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      name: data.name.present ? data.name.value : this.name,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      ruleJson: data.ruleJson.present ? data.ruleJson.value : this.ruleJson,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SmartViewsTableData(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('mediaType: $mediaType, ')
          ..write('ruleJson: $ruleJson, ')
          ..write('colorHex: $colorHex, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    name,
    mediaType,
    ruleJson,
    colorHex,
    sortOrder,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SmartViewsTableData &&
          other.uuid == this.uuid &&
          other.name == this.name &&
          other.mediaType == this.mediaType &&
          other.ruleJson == this.ruleJson &&
          other.colorHex == this.colorHex &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class SmartViewsTableCompanion extends UpdateCompanion<SmartViewsTableData> {
  final Value<String> uuid;
  final Value<String> name;
  final Value<String?> mediaType;
  final Value<String> ruleJson;
  final Value<String> colorHex;
  final Value<int> sortOrder;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const SmartViewsTableCompanion({
    this.uuid = const Value.absent(),
    this.name = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.ruleJson = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SmartViewsTableCompanion.insert({
    required String uuid,
    required String name,
    this.mediaType = const Value.absent(),
    this.ruleJson = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SmartViewsTableData> custom({
    Expression<String>? uuid,
    Expression<String>? name,
    Expression<String>? mediaType,
    Expression<String>? ruleJson,
    Expression<String>? colorHex,
    Expression<int>? sortOrder,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (name != null) 'name': name,
      if (mediaType != null) 'media_type': mediaType,
      if (ruleJson != null) 'rule_json': ruleJson,
      if (colorHex != null) 'color_hex': colorHex,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SmartViewsTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? name,
    Value<String?>? mediaType,
    Value<String>? ruleJson,
    Value<String>? colorHex,
    Value<int>? sortOrder,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return SmartViewsTableCompanion(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      mediaType: mediaType ?? this.mediaType,
      ruleJson: ruleJson ?? this.ruleJson,
      colorHex: colorHex ?? this.colorHex,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (ruleJson.present) {
      map['rule_json'] = Variable<String>(ruleJson.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SmartViewsTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('mediaType: $mediaType, ')
          ..write('ruleJson: $ruleJson, ')
          ..write('colorHex: $colorHex, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingActivityLogsTableTable extends ReadingActivityLogsTable
    with
        TableInfo<
          $ReadingActivityLogsTableTable,
          ReadingActivityLogsTableData
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingActivityLogsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateKeyMeta = const VerificationMeta(
    'dateKey',
  );
  @override
  late final GeneratedColumn<String> dateKey = GeneratedColumn<String>(
    'date_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _durationSecMeta = const VerificationMeta(
    'durationSec',
  );
  @override
  late final GeneratedColumn<int> durationSec = GeneratedColumn<int>(
    'duration_sec',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _unitsCompletedMeta = const VerificationMeta(
    'unitsCompleted',
  );
  @override
  late final GeneratedColumn<int> unitsCompleted = GeneratedColumn<int>(
    'units_completed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _charactersReadMeta = const VerificationMeta(
    'charactersRead',
  );
  @override
  late final GeneratedColumn<int> charactersRead = GeneratedColumn<int>(
    'characters_read',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _worksCompletedMeta = const VerificationMeta(
    'worksCompleted',
  );
  @override
  late final GeneratedColumn<int> worksCompleted = GeneratedColumn<int>(
    'works_completed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    dateKey,
    mediaType,
    durationSec,
    unitsCompleted,
    charactersRead,
    worksCompleted,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_activity_logs';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingActivityLogsTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('date_key')) {
      context.handle(
        _dateKeyMeta,
        dateKey.isAcceptableOrUnknown(data['date_key']!, _dateKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_dateKeyMeta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaTypeMeta);
    }
    if (data.containsKey('duration_sec')) {
      context.handle(
        _durationSecMeta,
        durationSec.isAcceptableOrUnknown(
          data['duration_sec']!,
          _durationSecMeta,
        ),
      );
    }
    if (data.containsKey('units_completed')) {
      context.handle(
        _unitsCompletedMeta,
        unitsCompleted.isAcceptableOrUnknown(
          data['units_completed']!,
          _unitsCompletedMeta,
        ),
      );
    }
    if (data.containsKey('characters_read')) {
      context.handle(
        _charactersReadMeta,
        charactersRead.isAcceptableOrUnknown(
          data['characters_read']!,
          _charactersReadMeta,
        ),
      );
    }
    if (data.containsKey('works_completed')) {
      context.handle(
        _worksCompletedMeta,
        worksCompleted.isAcceptableOrUnknown(
          data['works_completed']!,
          _worksCompletedMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {dateKey, mediaType},
  ];
  @override
  ReadingActivityLogsTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingActivityLogsTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      dateKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date_key'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      durationSec: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_sec'],
      )!,
      unitsCompleted: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}units_completed'],
      )!,
      charactersRead: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}characters_read'],
      )!,
      worksCompleted: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}works_completed'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $ReadingActivityLogsTableTable createAlias(String alias) {
    return $ReadingActivityLogsTableTable(attachedDatabase, alias);
  }
}

class ReadingActivityLogsTableData extends DataClass
    implements Insertable<ReadingActivityLogsTableData> {
  final String uuid;
  final String dateKey;
  final String mediaType;
  final int durationSec;
  final int unitsCompleted;
  final int charactersRead;
  final int worksCompleted;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const ReadingActivityLogsTableData({
    required this.uuid,
    required this.dateKey,
    required this.mediaType,
    required this.durationSec,
    required this.unitsCompleted,
    required this.charactersRead,
    required this.worksCompleted,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['date_key'] = Variable<String>(dateKey);
    map['media_type'] = Variable<String>(mediaType);
    map['duration_sec'] = Variable<int>(durationSec);
    map['units_completed'] = Variable<int>(unitsCompleted);
    map['characters_read'] = Variable<int>(charactersRead);
    map['works_completed'] = Variable<int>(worksCompleted);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  ReadingActivityLogsTableCompanion toCompanion(bool nullToAbsent) {
    return ReadingActivityLogsTableCompanion(
      uuid: Value(uuid),
      dateKey: Value(dateKey),
      mediaType: Value(mediaType),
      durationSec: Value(durationSec),
      unitsCompleted: Value(unitsCompleted),
      charactersRead: Value(charactersRead),
      worksCompleted: Value(worksCompleted),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory ReadingActivityLogsTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingActivityLogsTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      dateKey: serializer.fromJson<String>(json['dateKey']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      durationSec: serializer.fromJson<int>(json['durationSec']),
      unitsCompleted: serializer.fromJson<int>(json['unitsCompleted']),
      charactersRead: serializer.fromJson<int>(json['charactersRead']),
      worksCompleted: serializer.fromJson<int>(json['worksCompleted']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'dateKey': serializer.toJson<String>(dateKey),
      'mediaType': serializer.toJson<String>(mediaType),
      'durationSec': serializer.toJson<int>(durationSec),
      'unitsCompleted': serializer.toJson<int>(unitsCompleted),
      'charactersRead': serializer.toJson<int>(charactersRead),
      'worksCompleted': serializer.toJson<int>(worksCompleted),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  ReadingActivityLogsTableData copyWith({
    String? uuid,
    String? dateKey,
    String? mediaType,
    int? durationSec,
    int? unitsCompleted,
    int? charactersRead,
    int? worksCompleted,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => ReadingActivityLogsTableData(
    uuid: uuid ?? this.uuid,
    dateKey: dateKey ?? this.dateKey,
    mediaType: mediaType ?? this.mediaType,
    durationSec: durationSec ?? this.durationSec,
    unitsCompleted: unitsCompleted ?? this.unitsCompleted,
    charactersRead: charactersRead ?? this.charactersRead,
    worksCompleted: worksCompleted ?? this.worksCompleted,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  ReadingActivityLogsTableData copyWithCompanion(
    ReadingActivityLogsTableCompanion data,
  ) {
    return ReadingActivityLogsTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      dateKey: data.dateKey.present ? data.dateKey.value : this.dateKey,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      durationSec: data.durationSec.present
          ? data.durationSec.value
          : this.durationSec,
      unitsCompleted: data.unitsCompleted.present
          ? data.unitsCompleted.value
          : this.unitsCompleted,
      charactersRead: data.charactersRead.present
          ? data.charactersRead.value
          : this.charactersRead,
      worksCompleted: data.worksCompleted.present
          ? data.worksCompleted.value
          : this.worksCompleted,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingActivityLogsTableData(')
          ..write('uuid: $uuid, ')
          ..write('dateKey: $dateKey, ')
          ..write('mediaType: $mediaType, ')
          ..write('durationSec: $durationSec, ')
          ..write('unitsCompleted: $unitsCompleted, ')
          ..write('charactersRead: $charactersRead, ')
          ..write('worksCompleted: $worksCompleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    dateKey,
    mediaType,
    durationSec,
    unitsCompleted,
    charactersRead,
    worksCompleted,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingActivityLogsTableData &&
          other.uuid == this.uuid &&
          other.dateKey == this.dateKey &&
          other.mediaType == this.mediaType &&
          other.durationSec == this.durationSec &&
          other.unitsCompleted == this.unitsCompleted &&
          other.charactersRead == this.charactersRead &&
          other.worksCompleted == this.worksCompleted &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class ReadingActivityLogsTableCompanion
    extends UpdateCompanion<ReadingActivityLogsTableData> {
  final Value<String> uuid;
  final Value<String> dateKey;
  final Value<String> mediaType;
  final Value<int> durationSec;
  final Value<int> unitsCompleted;
  final Value<int> charactersRead;
  final Value<int> worksCompleted;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const ReadingActivityLogsTableCompanion({
    this.uuid = const Value.absent(),
    this.dateKey = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.durationSec = const Value.absent(),
    this.unitsCompleted = const Value.absent(),
    this.charactersRead = const Value.absent(),
    this.worksCompleted = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingActivityLogsTableCompanion.insert({
    required String uuid,
    required String dateKey,
    required String mediaType,
    this.durationSec = const Value.absent(),
    this.unitsCompleted = const Value.absent(),
    this.charactersRead = const Value.absent(),
    this.worksCompleted = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       dateKey = Value(dateKey),
       mediaType = Value(mediaType),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingActivityLogsTableData> custom({
    Expression<String>? uuid,
    Expression<String>? dateKey,
    Expression<String>? mediaType,
    Expression<int>? durationSec,
    Expression<int>? unitsCompleted,
    Expression<int>? charactersRead,
    Expression<int>? worksCompleted,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (dateKey != null) 'date_key': dateKey,
      if (mediaType != null) 'media_type': mediaType,
      if (durationSec != null) 'duration_sec': durationSec,
      if (unitsCompleted != null) 'units_completed': unitsCompleted,
      if (charactersRead != null) 'characters_read': charactersRead,
      if (worksCompleted != null) 'works_completed': worksCompleted,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingActivityLogsTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? dateKey,
    Value<String>? mediaType,
    Value<int>? durationSec,
    Value<int>? unitsCompleted,
    Value<int>? charactersRead,
    Value<int>? worksCompleted,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return ReadingActivityLogsTableCompanion(
      uuid: uuid ?? this.uuid,
      dateKey: dateKey ?? this.dateKey,
      mediaType: mediaType ?? this.mediaType,
      durationSec: durationSec ?? this.durationSec,
      unitsCompleted: unitsCompleted ?? this.unitsCompleted,
      charactersRead: charactersRead ?? this.charactersRead,
      worksCompleted: worksCompleted ?? this.worksCompleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (dateKey.present) {
      map['date_key'] = Variable<String>(dateKey.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (durationSec.present) {
      map['duration_sec'] = Variable<int>(durationSec.value);
    }
    if (unitsCompleted.present) {
      map['units_completed'] = Variable<int>(unitsCompleted.value);
    }
    if (charactersRead.present) {
      map['characters_read'] = Variable<int>(charactersRead.value);
    }
    if (worksCompleted.present) {
      map['works_completed'] = Variable<int>(worksCompleted.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingActivityLogsTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('dateKey: $dateKey, ')
          ..write('mediaType: $mediaType, ')
          ..write('durationSec: $durationSec, ')
          ..write('unitsCompleted: $unitsCompleted, ')
          ..write('charactersRead: $charactersRead, ')
          ..write('worksCompleted: $worksCompleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AiConversationsTableTable extends AiConversationsTable
    with TableInfo<$AiConversationsTableTable, AiConversationsTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiConversationsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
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
  static const VerificationMeta _profileIdMeta = const VerificationMeta(
    'profileId',
  );
  @override
  late final GeneratedColumn<String> profileId = GeneratedColumn<String>(
    'profile_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _systemPromptMeta = const VerificationMeta(
    'systemPrompt',
  );
  @override
  late final GeneratedColumn<String> systemPrompt = GeneratedColumn<String>(
    'system_prompt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    title,
    profileId,
    systemPrompt,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_conversations';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiConversationsTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('profile_id')) {
      context.handle(
        _profileIdMeta,
        profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta),
      );
    }
    if (data.containsKey('system_prompt')) {
      context.handle(
        _systemPromptMeta,
        systemPrompt.isAcceptableOrUnknown(
          data['system_prompt']!,
          _systemPromptMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  AiConversationsTableData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiConversationsTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      profileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}profile_id'],
      )!,
      systemPrompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}system_prompt'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $AiConversationsTableTable createAlias(String alias) {
    return $AiConversationsTableTable(attachedDatabase, alias);
  }
}

class AiConversationsTableData extends DataClass
    implements Insertable<AiConversationsTableData> {
  final String uuid;
  final String title;
  final String profileId;
  final String systemPrompt;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const AiConversationsTableData({
    required this.uuid,
    required this.title,
    required this.profileId,
    required this.systemPrompt,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['title'] = Variable<String>(title);
    map['profile_id'] = Variable<String>(profileId);
    map['system_prompt'] = Variable<String>(systemPrompt);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  AiConversationsTableCompanion toCompanion(bool nullToAbsent) {
    return AiConversationsTableCompanion(
      uuid: Value(uuid),
      title: Value(title),
      profileId: Value(profileId),
      systemPrompt: Value(systemPrompt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory AiConversationsTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiConversationsTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      title: serializer.fromJson<String>(json['title']),
      profileId: serializer.fromJson<String>(json['profileId']),
      systemPrompt: serializer.fromJson<String>(json['systemPrompt']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'title': serializer.toJson<String>(title),
      'profileId': serializer.toJson<String>(profileId),
      'systemPrompt': serializer.toJson<String>(systemPrompt),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  AiConversationsTableData copyWith({
    String? uuid,
    String? title,
    String? profileId,
    String? systemPrompt,
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => AiConversationsTableData(
    uuid: uuid ?? this.uuid,
    title: title ?? this.title,
    profileId: profileId ?? this.profileId,
    systemPrompt: systemPrompt ?? this.systemPrompt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  AiConversationsTableData copyWithCompanion(
    AiConversationsTableCompanion data,
  ) {
    return AiConversationsTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      title: data.title.present ? data.title.value : this.title,
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      systemPrompt: data.systemPrompt.present
          ? data.systemPrompt.value
          : this.systemPrompt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiConversationsTableData(')
          ..write('uuid: $uuid, ')
          ..write('title: $title, ')
          ..write('profileId: $profileId, ')
          ..write('systemPrompt: $systemPrompt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    title,
    profileId,
    systemPrompt,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiConversationsTableData &&
          other.uuid == this.uuid &&
          other.title == this.title &&
          other.profileId == this.profileId &&
          other.systemPrompt == this.systemPrompt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class AiConversationsTableCompanion
    extends UpdateCompanion<AiConversationsTableData> {
  final Value<String> uuid;
  final Value<String> title;
  final Value<String> profileId;
  final Value<String> systemPrompt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const AiConversationsTableCompanion({
    this.uuid = const Value.absent(),
    this.title = const Value.absent(),
    this.profileId = const Value.absent(),
    this.systemPrompt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AiConversationsTableCompanion.insert({
    required String uuid,
    required String title,
    this.profileId = const Value.absent(),
    this.systemPrompt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       title = Value(title),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AiConversationsTableData> custom({
    Expression<String>? uuid,
    Expression<String>? title,
    Expression<String>? profileId,
    Expression<String>? systemPrompt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (title != null) 'title': title,
      if (profileId != null) 'profile_id': profileId,
      if (systemPrompt != null) 'system_prompt': systemPrompt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AiConversationsTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? title,
    Value<String>? profileId,
    Value<String>? systemPrompt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return AiConversationsTableCompanion(
      uuid: uuid ?? this.uuid,
      title: title ?? this.title,
      profileId: profileId ?? this.profileId,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (profileId.present) {
      map['profile_id'] = Variable<String>(profileId.value);
    }
    if (systemPrompt.present) {
      map['system_prompt'] = Variable<String>(systemPrompt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiConversationsTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('title: $title, ')
          ..write('profileId: $profileId, ')
          ..write('systemPrompt: $systemPrompt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AiMessagesTableTable extends AiMessagesTable
    with TableInfo<$AiMessagesTableTable, AiMessagesTableData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiMessagesTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _conversationUuidMeta = const VerificationMeta(
    'conversationUuid',
  );
  @override
  late final GeneratedColumn<String> conversationUuid = GeneratedColumn<String>(
    'conversation_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _toolCallsJsonMeta = const VerificationMeta(
    'toolCallsJson',
  );
  @override
  late final GeneratedColumn<String> toolCallsJson = GeneratedColumn<String>(
    'tool_calls_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _toolCallIdMeta = const VerificationMeta(
    'toolCallId',
  );
  @override
  late final GeneratedColumn<String> toolCallId = GeneratedColumn<String>(
    'tool_call_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _toolNameMeta = const VerificationMeta(
    'toolName',
  );
  @override
  late final GeneratedColumn<String> toolName = GeneratedColumn<String>(
    'tool_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    conversationUuid,
    role,
    content,
    toolCallsJson,
    toolCallId,
    toolName,
    createdAt,
    updatedAt,
    isDeleted,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiMessagesTableData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('conversation_uuid')) {
      context.handle(
        _conversationUuidMeta,
        conversationUuid.isAcceptableOrUnknown(
          data['conversation_uuid']!,
          _conversationUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationUuidMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    }
    if (data.containsKey('tool_calls_json')) {
      context.handle(
        _toolCallsJsonMeta,
        toolCallsJson.isAcceptableOrUnknown(
          data['tool_calls_json']!,
          _toolCallsJsonMeta,
        ),
      );
    }
    if (data.containsKey('tool_call_id')) {
      context.handle(
        _toolCallIdMeta,
        toolCallId.isAcceptableOrUnknown(
          data['tool_call_id']!,
          _toolCallIdMeta,
        ),
      );
    }
    if (data.containsKey('tool_name')) {
      context.handle(
        _toolNameMeta,
        toolName.isAcceptableOrUnknown(data['tool_name']!, _toolNameMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  AiMessagesTableData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiMessagesTableData(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      conversationUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_uuid'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      toolCallsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tool_calls_json'],
      ),
      toolCallId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tool_call_id'],
      ),
      toolName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tool_name'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
    );
  }

  @override
  $AiMessagesTableTable createAlias(String alias) {
    return $AiMessagesTableTable(attachedDatabase, alias);
  }
}

class AiMessagesTableData extends DataClass
    implements Insertable<AiMessagesTableData> {
  final String uuid;
  final String conversationUuid;
  final String role;
  final String content;
  final String? toolCallsJson;
  final String? toolCallId;
  final String? toolName;
  final int createdAt;
  final int updatedAt;
  final bool isDeleted;
  const AiMessagesTableData({
    required this.uuid,
    required this.conversationUuid,
    required this.role,
    required this.content,
    this.toolCallsJson,
    this.toolCallId,
    this.toolName,
    required this.createdAt,
    required this.updatedAt,
    required this.isDeleted,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['conversation_uuid'] = Variable<String>(conversationUuid);
    map['role'] = Variable<String>(role);
    map['content'] = Variable<String>(content);
    if (!nullToAbsent || toolCallsJson != null) {
      map['tool_calls_json'] = Variable<String>(toolCallsJson);
    }
    if (!nullToAbsent || toolCallId != null) {
      map['tool_call_id'] = Variable<String>(toolCallId);
    }
    if (!nullToAbsent || toolName != null) {
      map['tool_name'] = Variable<String>(toolName);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['is_deleted'] = Variable<bool>(isDeleted);
    return map;
  }

  AiMessagesTableCompanion toCompanion(bool nullToAbsent) {
    return AiMessagesTableCompanion(
      uuid: Value(uuid),
      conversationUuid: Value(conversationUuid),
      role: Value(role),
      content: Value(content),
      toolCallsJson: toolCallsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(toolCallsJson),
      toolCallId: toolCallId == null && nullToAbsent
          ? const Value.absent()
          : Value(toolCallId),
      toolName: toolName == null && nullToAbsent
          ? const Value.absent()
          : Value(toolName),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      isDeleted: Value(isDeleted),
    );
  }

  factory AiMessagesTableData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiMessagesTableData(
      uuid: serializer.fromJson<String>(json['uuid']),
      conversationUuid: serializer.fromJson<String>(json['conversationUuid']),
      role: serializer.fromJson<String>(json['role']),
      content: serializer.fromJson<String>(json['content']),
      toolCallsJson: serializer.fromJson<String?>(json['toolCallsJson']),
      toolCallId: serializer.fromJson<String?>(json['toolCallId']),
      toolName: serializer.fromJson<String?>(json['toolName']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'conversationUuid': serializer.toJson<String>(conversationUuid),
      'role': serializer.toJson<String>(role),
      'content': serializer.toJson<String>(content),
      'toolCallsJson': serializer.toJson<String?>(toolCallsJson),
      'toolCallId': serializer.toJson<String?>(toolCallId),
      'toolName': serializer.toJson<String?>(toolName),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'isDeleted': serializer.toJson<bool>(isDeleted),
    };
  }

  AiMessagesTableData copyWith({
    String? uuid,
    String? conversationUuid,
    String? role,
    String? content,
    Value<String?> toolCallsJson = const Value.absent(),
    Value<String?> toolCallId = const Value.absent(),
    Value<String?> toolName = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    bool? isDeleted,
  }) => AiMessagesTableData(
    uuid: uuid ?? this.uuid,
    conversationUuid: conversationUuid ?? this.conversationUuid,
    role: role ?? this.role,
    content: content ?? this.content,
    toolCallsJson: toolCallsJson.present
        ? toolCallsJson.value
        : this.toolCallsJson,
    toolCallId: toolCallId.present ? toolCallId.value : this.toolCallId,
    toolName: toolName.present ? toolName.value : this.toolName,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isDeleted: isDeleted ?? this.isDeleted,
  );
  AiMessagesTableData copyWithCompanion(AiMessagesTableCompanion data) {
    return AiMessagesTableData(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      conversationUuid: data.conversationUuid.present
          ? data.conversationUuid.value
          : this.conversationUuid,
      role: data.role.present ? data.role.value : this.role,
      content: data.content.present ? data.content.value : this.content,
      toolCallsJson: data.toolCallsJson.present
          ? data.toolCallsJson.value
          : this.toolCallsJson,
      toolCallId: data.toolCallId.present
          ? data.toolCallId.value
          : this.toolCallId,
      toolName: data.toolName.present ? data.toolName.value : this.toolName,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiMessagesTableData(')
          ..write('uuid: $uuid, ')
          ..write('conversationUuid: $conversationUuid, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('toolCallsJson: $toolCallsJson, ')
          ..write('toolCallId: $toolCallId, ')
          ..write('toolName: $toolName, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    conversationUuid,
    role,
    content,
    toolCallsJson,
    toolCallId,
    toolName,
    createdAt,
    updatedAt,
    isDeleted,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiMessagesTableData &&
          other.uuid == this.uuid &&
          other.conversationUuid == this.conversationUuid &&
          other.role == this.role &&
          other.content == this.content &&
          other.toolCallsJson == this.toolCallsJson &&
          other.toolCallId == this.toolCallId &&
          other.toolName == this.toolName &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.isDeleted == this.isDeleted);
}

class AiMessagesTableCompanion extends UpdateCompanion<AiMessagesTableData> {
  final Value<String> uuid;
  final Value<String> conversationUuid;
  final Value<String> role;
  final Value<String> content;
  final Value<String?> toolCallsJson;
  final Value<String?> toolCallId;
  final Value<String?> toolName;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> isDeleted;
  final Value<int> rowid;
  const AiMessagesTableCompanion({
    this.uuid = const Value.absent(),
    this.conversationUuid = const Value.absent(),
    this.role = const Value.absent(),
    this.content = const Value.absent(),
    this.toolCallsJson = const Value.absent(),
    this.toolCallId = const Value.absent(),
    this.toolName = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AiMessagesTableCompanion.insert({
    required String uuid,
    required String conversationUuid,
    required String role,
    this.content = const Value.absent(),
    this.toolCallsJson = const Value.absent(),
    this.toolCallId = const Value.absent(),
    this.toolName = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.isDeleted = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       conversationUuid = Value(conversationUuid),
       role = Value(role),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AiMessagesTableData> custom({
    Expression<String>? uuid,
    Expression<String>? conversationUuid,
    Expression<String>? role,
    Expression<String>? content,
    Expression<String>? toolCallsJson,
    Expression<String>? toolCallId,
    Expression<String>? toolName,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? isDeleted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (conversationUuid != null) 'conversation_uuid': conversationUuid,
      if (role != null) 'role': role,
      if (content != null) 'content': content,
      if (toolCallsJson != null) 'tool_calls_json': toolCallsJson,
      if (toolCallId != null) 'tool_call_id': toolCallId,
      if (toolName != null) 'tool_name': toolName,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AiMessagesTableCompanion copyWith({
    Value<String>? uuid,
    Value<String>? conversationUuid,
    Value<String>? role,
    Value<String>? content,
    Value<String?>? toolCallsJson,
    Value<String?>? toolCallId,
    Value<String?>? toolName,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? isDeleted,
    Value<int>? rowid,
  }) {
    return AiMessagesTableCompanion(
      uuid: uuid ?? this.uuid,
      conversationUuid: conversationUuid ?? this.conversationUuid,
      role: role ?? this.role,
      content: content ?? this.content,
      toolCallsJson: toolCallsJson ?? this.toolCallsJson,
      toolCallId: toolCallId ?? this.toolCallId,
      toolName: toolName ?? this.toolName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (conversationUuid.present) {
      map['conversation_uuid'] = Variable<String>(conversationUuid.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (toolCallsJson.present) {
      map['tool_calls_json'] = Variable<String>(toolCallsJson.value);
    }
    if (toolCallId.present) {
      map['tool_call_id'] = Variable<String>(toolCallId.value);
    }
    if (toolName.present) {
      map['tool_name'] = Variable<String>(toolName.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiMessagesTableCompanion(')
          ..write('uuid: $uuid, ')
          ..write('conversationUuid: $conversationUuid, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('toolCallsJson: $toolCallsJson, ')
          ..write('toolCallId: $toolCallId, ')
          ..write('toolName: $toolName, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $MediaSourcesTableTable mediaSourcesTable =
      $MediaSourcesTableTable(this);
  late final $MediaItemsTableTable mediaItemsTable = $MediaItemsTableTable(
    this,
  );
  late final $MediaChaptersTableTable mediaChaptersTable =
      $MediaChaptersTableTable(this);
  late final $ReadingProgressTableTable readingProgressTable =
      $ReadingProgressTableTable(this);
  late final $ChapterReadingProgressTableTable chapterReadingProgressTable =
      $ChapterReadingProgressTableTable(this);
  late final $BookmarksTableTable bookmarksTable = $BookmarksTableTable(this);
  late final $AppPreferencesTableTable appPreferencesTable =
      $AppPreferencesTableTable(this);
  late final $BookCollectionsTableTable bookCollectionsTable =
      $BookCollectionsTableTable(this);
  late final $BookCollectionItemsTableTable bookCollectionItemsTable =
      $BookCollectionItemsTableTable(this);
  late final $OnlineSourcesTableTable onlineSourcesTable =
      $OnlineSourcesTableTable(this);
  late final $OnlineReadingProgressTableTable onlineReadingProgressTable =
      $OnlineReadingProgressTableTable(this);
  late final $OnlineFavoritesTableTable onlineFavoritesTable =
      $OnlineFavoritesTableTable(this);
  late final $MediaTagsTableTable mediaTagsTable = $MediaTagsTableTable(this);
  late final $SmartViewsTableTable smartViewsTable = $SmartViewsTableTable(
    this,
  );
  late final $ReadingActivityLogsTableTable readingActivityLogsTable =
      $ReadingActivityLogsTableTable(this);
  late final $AiConversationsTableTable aiConversationsTable =
      $AiConversationsTableTable(this);
  late final $AiMessagesTableTable aiMessagesTable = $AiMessagesTableTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    mediaSourcesTable,
    mediaItemsTable,
    mediaChaptersTable,
    readingProgressTable,
    chapterReadingProgressTable,
    bookmarksTable,
    appPreferencesTable,
    bookCollectionsTable,
    bookCollectionItemsTable,
    onlineSourcesTable,
    onlineReadingProgressTable,
    onlineFavoritesTable,
    mediaTagsTable,
    smartViewsTable,
    readingActivityLogsTable,
    aiConversationsTable,
    aiMessagesTable,
  ];
}

typedef $$MediaSourcesTableTableCreateCompanionBuilder =
    MediaSourcesTableCompanion Function({
      required String uuid,
      required String name,
      required String rootPath,
      required String mediaType,
      Value<String> providerType,
      Value<int?> lastScannedAt,
      Value<String?> lastScanError,
      Value<String> excludedSubdirs,
      Value<String> excludedItems,
      Value<String> includedFiles,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$MediaSourcesTableTableUpdateCompanionBuilder =
    MediaSourcesTableCompanion Function({
      Value<String> uuid,
      Value<String> name,
      Value<String> rootPath,
      Value<String> mediaType,
      Value<String> providerType,
      Value<int?> lastScannedAt,
      Value<String?> lastScanError,
      Value<String> excludedSubdirs,
      Value<String> excludedItems,
      Value<String> includedFiles,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$MediaSourcesTableTableFilterComposer
    extends Composer<_$AppDatabase, $MediaSourcesTableTable> {
  $$MediaSourcesTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rootPath => $composableBuilder(
    column: $table.rootPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerType => $composableBuilder(
    column: $table.providerType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastScannedAt => $composableBuilder(
    column: $table.lastScannedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastScanError => $composableBuilder(
    column: $table.lastScanError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get excludedSubdirs => $composableBuilder(
    column: $table.excludedSubdirs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get excludedItems => $composableBuilder(
    column: $table.excludedItems,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get includedFiles => $composableBuilder(
    column: $table.includedFiles,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MediaSourcesTableTableOrderingComposer
    extends Composer<_$AppDatabase, $MediaSourcesTableTable> {
  $$MediaSourcesTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rootPath => $composableBuilder(
    column: $table.rootPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerType => $composableBuilder(
    column: $table.providerType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastScannedAt => $composableBuilder(
    column: $table.lastScannedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastScanError => $composableBuilder(
    column: $table.lastScanError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get excludedSubdirs => $composableBuilder(
    column: $table.excludedSubdirs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get excludedItems => $composableBuilder(
    column: $table.excludedItems,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get includedFiles => $composableBuilder(
    column: $table.includedFiles,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaSourcesTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $MediaSourcesTableTable> {
  $$MediaSourcesTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get rootPath =>
      $composableBuilder(column: $table.rootPath, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<String> get providerType => $composableBuilder(
    column: $table.providerType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastScannedAt => $composableBuilder(
    column: $table.lastScannedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastScanError => $composableBuilder(
    column: $table.lastScanError,
    builder: (column) => column,
  );

  GeneratedColumn<String> get excludedSubdirs => $composableBuilder(
    column: $table.excludedSubdirs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get excludedItems => $composableBuilder(
    column: $table.excludedItems,
    builder: (column) => column,
  );

  GeneratedColumn<String> get includedFiles => $composableBuilder(
    column: $table.includedFiles,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$MediaSourcesTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MediaSourcesTableTable,
          MediaSourcesTableData,
          $$MediaSourcesTableTableFilterComposer,
          $$MediaSourcesTableTableOrderingComposer,
          $$MediaSourcesTableTableAnnotationComposer,
          $$MediaSourcesTableTableCreateCompanionBuilder,
          $$MediaSourcesTableTableUpdateCompanionBuilder,
          (
            MediaSourcesTableData,
            BaseReferences<
              _$AppDatabase,
              $MediaSourcesTableTable,
              MediaSourcesTableData
            >,
          ),
          MediaSourcesTableData,
          PrefetchHooks Function()
        > {
  $$MediaSourcesTableTableTableManager(
    _$AppDatabase db,
    $MediaSourcesTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaSourcesTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaSourcesTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaSourcesTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> rootPath = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<String> providerType = const Value.absent(),
                Value<int?> lastScannedAt = const Value.absent(),
                Value<String?> lastScanError = const Value.absent(),
                Value<String> excludedSubdirs = const Value.absent(),
                Value<String> excludedItems = const Value.absent(),
                Value<String> includedFiles = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaSourcesTableCompanion(
                uuid: uuid,
                name: name,
                rootPath: rootPath,
                mediaType: mediaType,
                providerType: providerType,
                lastScannedAt: lastScannedAt,
                lastScanError: lastScanError,
                excludedSubdirs: excludedSubdirs,
                excludedItems: excludedItems,
                includedFiles: includedFiles,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String name,
                required String rootPath,
                required String mediaType,
                Value<String> providerType = const Value.absent(),
                Value<int?> lastScannedAt = const Value.absent(),
                Value<String?> lastScanError = const Value.absent(),
                Value<String> excludedSubdirs = const Value.absent(),
                Value<String> excludedItems = const Value.absent(),
                Value<String> includedFiles = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaSourcesTableCompanion.insert(
                uuid: uuid,
                name: name,
                rootPath: rootPath,
                mediaType: mediaType,
                providerType: providerType,
                lastScannedAt: lastScannedAt,
                lastScanError: lastScanError,
                excludedSubdirs: excludedSubdirs,
                excludedItems: excludedItems,
                includedFiles: includedFiles,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaSourcesTableTable, MediaSourcesTableData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $MediaSourcesTableTable,
                    MediaSourcesTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MediaSourcesTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MediaSourcesTableTable,
      MediaSourcesTableData,
      $$MediaSourcesTableTableFilterComposer,
      $$MediaSourcesTableTableOrderingComposer,
      $$MediaSourcesTableTableAnnotationComposer,
      $$MediaSourcesTableTableCreateCompanionBuilder,
      $$MediaSourcesTableTableUpdateCompanionBuilder,
      (
        MediaSourcesTableData,
        BaseReferences<
          _$AppDatabase,
          $MediaSourcesTableTable,
          MediaSourcesTableData
        >,
      ),
      MediaSourcesTableData,
      PrefetchHooks Function()
    >;
typedef $$MediaItemsTableTableCreateCompanionBuilder =
    MediaItemsTableCompanion Function({
      required String uuid,
      required String sourceUuid,
      required String mediaType,
      required String subType,
      required String title,
      required String relativePath,
      Value<int> fileSize,
      required int fileModifiedAt,
      Value<String?> coverCacheKey,
      Value<int> unitCount,
      Value<int?> lastOpenedAt,
      Value<int?> year,
      Value<double?> rating,
      Value<String?> summary,
      Value<String?> originalTitle,
      Value<String?> author,
      Value<String?> publisher,
      Value<String> userEditedFields,
      Value<String?> videoSeriesPath,
      Value<String?> videoSeriesRole,
      Value<String> shelfStatus,
      Value<int> userRating,
      Value<String> audioCategory,
      Value<String> tagsJson,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$MediaItemsTableTableUpdateCompanionBuilder =
    MediaItemsTableCompanion Function({
      Value<String> uuid,
      Value<String> sourceUuid,
      Value<String> mediaType,
      Value<String> subType,
      Value<String> title,
      Value<String> relativePath,
      Value<int> fileSize,
      Value<int> fileModifiedAt,
      Value<String?> coverCacheKey,
      Value<int> unitCount,
      Value<int?> lastOpenedAt,
      Value<int?> year,
      Value<double?> rating,
      Value<String?> summary,
      Value<String?> originalTitle,
      Value<String?> author,
      Value<String?> publisher,
      Value<String> userEditedFields,
      Value<String?> videoSeriesPath,
      Value<String?> videoSeriesRole,
      Value<String> shelfStatus,
      Value<int> userRating,
      Value<String> audioCategory,
      Value<String> tagsJson,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$MediaItemsTableTableFilterComposer
    extends Composer<_$AppDatabase, $MediaItemsTableTable> {
  $$MediaItemsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subType => $composableBuilder(
    column: $table.subType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fileSize => $composableBuilder(
    column: $table.fileSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fileModifiedAt => $composableBuilder(
    column: $table.fileModifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unitCount => $composableBuilder(
    column: $table.unitCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalTitle => $composableBuilder(
    column: $table.originalTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get publisher => $composableBuilder(
    column: $table.publisher,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userEditedFields => $composableBuilder(
    column: $table.userEditedFields,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get videoSeriesPath => $composableBuilder(
    column: $table.videoSeriesPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get videoSeriesRole => $composableBuilder(
    column: $table.videoSeriesRole,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get shelfStatus => $composableBuilder(
    column: $table.shelfStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get userRating => $composableBuilder(
    column: $table.userRating,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get audioCategory => $composableBuilder(
    column: $table.audioCategory,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MediaItemsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $MediaItemsTableTable> {
  $$MediaItemsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subType => $composableBuilder(
    column: $table.subType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fileSize => $composableBuilder(
    column: $table.fileSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fileModifiedAt => $composableBuilder(
    column: $table.fileModifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unitCount => $composableBuilder(
    column: $table.unitCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalTitle => $composableBuilder(
    column: $table.originalTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get publisher => $composableBuilder(
    column: $table.publisher,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userEditedFields => $composableBuilder(
    column: $table.userEditedFields,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get videoSeriesPath => $composableBuilder(
    column: $table.videoSeriesPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get videoSeriesRole => $composableBuilder(
    column: $table.videoSeriesRole,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get shelfStatus => $composableBuilder(
    column: $table.shelfStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get userRating => $composableBuilder(
    column: $table.userRating,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get audioCategory => $composableBuilder(
    column: $table.audioCategory,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaItemsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $MediaItemsTableTable> {
  $$MediaItemsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<String> get subType =>
      $composableBuilder(column: $table.subType, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => column,
  );

  GeneratedColumn<int> get fileSize =>
      $composableBuilder(column: $table.fileSize, builder: (column) => column);

  GeneratedColumn<int> get fileModifiedAt => $composableBuilder(
    column: $table.fileModifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get unitCount =>
      $composableBuilder(column: $table.unitCount, builder: (column) => column);

  GeneratedColumn<int> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get year =>
      $composableBuilder(column: $table.year, builder: (column) => column);

  GeneratedColumn<double> get rating =>
      $composableBuilder(column: $table.rating, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get originalTitle => $composableBuilder(
    column: $table.originalTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get publisher =>
      $composableBuilder(column: $table.publisher, builder: (column) => column);

  GeneratedColumn<String> get userEditedFields => $composableBuilder(
    column: $table.userEditedFields,
    builder: (column) => column,
  );

  GeneratedColumn<String> get videoSeriesPath => $composableBuilder(
    column: $table.videoSeriesPath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get videoSeriesRole => $composableBuilder(
    column: $table.videoSeriesRole,
    builder: (column) => column,
  );

  GeneratedColumn<String> get shelfStatus => $composableBuilder(
    column: $table.shelfStatus,
    builder: (column) => column,
  );

  GeneratedColumn<int> get userRating => $composableBuilder(
    column: $table.userRating,
    builder: (column) => column,
  );

  GeneratedColumn<String> get audioCategory => $composableBuilder(
    column: $table.audioCategory,
    builder: (column) => column,
  );

  GeneratedColumn<String> get tagsJson =>
      $composableBuilder(column: $table.tagsJson, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$MediaItemsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MediaItemsTableTable,
          MediaItemsTableData,
          $$MediaItemsTableTableFilterComposer,
          $$MediaItemsTableTableOrderingComposer,
          $$MediaItemsTableTableAnnotationComposer,
          $$MediaItemsTableTableCreateCompanionBuilder,
          $$MediaItemsTableTableUpdateCompanionBuilder,
          (
            MediaItemsTableData,
            BaseReferences<
              _$AppDatabase,
              $MediaItemsTableTable,
              MediaItemsTableData
            >,
          ),
          MediaItemsTableData,
          PrefetchHooks Function()
        > {
  $$MediaItemsTableTableTableManager(
    _$AppDatabase db,
    $MediaItemsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaItemsTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaItemsTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaItemsTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> sourceUuid = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<String> subType = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> relativePath = const Value.absent(),
                Value<int> fileSize = const Value.absent(),
                Value<int> fileModifiedAt = const Value.absent(),
                Value<String?> coverCacheKey = const Value.absent(),
                Value<int> unitCount = const Value.absent(),
                Value<int?> lastOpenedAt = const Value.absent(),
                Value<int?> year = const Value.absent(),
                Value<double?> rating = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<String?> originalTitle = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> publisher = const Value.absent(),
                Value<String> userEditedFields = const Value.absent(),
                Value<String?> videoSeriesPath = const Value.absent(),
                Value<String?> videoSeriesRole = const Value.absent(),
                Value<String> shelfStatus = const Value.absent(),
                Value<int> userRating = const Value.absent(),
                Value<String> audioCategory = const Value.absent(),
                Value<String> tagsJson = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaItemsTableCompanion(
                uuid: uuid,
                sourceUuid: sourceUuid,
                mediaType: mediaType,
                subType: subType,
                title: title,
                relativePath: relativePath,
                fileSize: fileSize,
                fileModifiedAt: fileModifiedAt,
                coverCacheKey: coverCacheKey,
                unitCount: unitCount,
                lastOpenedAt: lastOpenedAt,
                year: year,
                rating: rating,
                summary: summary,
                originalTitle: originalTitle,
                author: author,
                publisher: publisher,
                userEditedFields: userEditedFields,
                videoSeriesPath: videoSeriesPath,
                videoSeriesRole: videoSeriesRole,
                shelfStatus: shelfStatus,
                userRating: userRating,
                audioCategory: audioCategory,
                tagsJson: tagsJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String sourceUuid,
                required String mediaType,
                required String subType,
                required String title,
                required String relativePath,
                Value<int> fileSize = const Value.absent(),
                required int fileModifiedAt,
                Value<String?> coverCacheKey = const Value.absent(),
                Value<int> unitCount = const Value.absent(),
                Value<int?> lastOpenedAt = const Value.absent(),
                Value<int?> year = const Value.absent(),
                Value<double?> rating = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<String?> originalTitle = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> publisher = const Value.absent(),
                Value<String> userEditedFields = const Value.absent(),
                Value<String?> videoSeriesPath = const Value.absent(),
                Value<String?> videoSeriesRole = const Value.absent(),
                Value<String> shelfStatus = const Value.absent(),
                Value<int> userRating = const Value.absent(),
                Value<String> audioCategory = const Value.absent(),
                Value<String> tagsJson = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaItemsTableCompanion.insert(
                uuid: uuid,
                sourceUuid: sourceUuid,
                mediaType: mediaType,
                subType: subType,
                title: title,
                relativePath: relativePath,
                fileSize: fileSize,
                fileModifiedAt: fileModifiedAt,
                coverCacheKey: coverCacheKey,
                unitCount: unitCount,
                lastOpenedAt: lastOpenedAt,
                year: year,
                rating: rating,
                summary: summary,
                originalTitle: originalTitle,
                author: author,
                publisher: publisher,
                userEditedFields: userEditedFields,
                videoSeriesPath: videoSeriesPath,
                videoSeriesRole: videoSeriesRole,
                shelfStatus: shelfStatus,
                userRating: userRating,
                audioCategory: audioCategory,
                tagsJson: tagsJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaItemsTableTable, MediaItemsTableData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $MediaItemsTableTable,
                    MediaItemsTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MediaItemsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MediaItemsTableTable,
      MediaItemsTableData,
      $$MediaItemsTableTableFilterComposer,
      $$MediaItemsTableTableOrderingComposer,
      $$MediaItemsTableTableAnnotationComposer,
      $$MediaItemsTableTableCreateCompanionBuilder,
      $$MediaItemsTableTableUpdateCompanionBuilder,
      (
        MediaItemsTableData,
        BaseReferences<
          _$AppDatabase,
          $MediaItemsTableTable,
          MediaItemsTableData
        >,
      ),
      MediaItemsTableData,
      PrefetchHooks Function()
    >;
typedef $$MediaChaptersTableTableCreateCompanionBuilder =
    MediaChaptersTableCompanion Function({
      required String uuid,
      required String mediaItemUuid,
      required String title,
      required String relativePath,
      required String containerType,
      Value<int> sortIndex,
      Value<int> fileSize,
      required int fileModifiedAt,
      Value<int> pageCount,
      Value<String?> coverCacheKey,
      Value<String?> summary,
      Value<int?> seasonNumber,
      Value<int?> episodeNumber,
      Value<String?> seasonName,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$MediaChaptersTableTableUpdateCompanionBuilder =
    MediaChaptersTableCompanion Function({
      Value<String> uuid,
      Value<String> mediaItemUuid,
      Value<String> title,
      Value<String> relativePath,
      Value<String> containerType,
      Value<int> sortIndex,
      Value<int> fileSize,
      Value<int> fileModifiedAt,
      Value<int> pageCount,
      Value<String?> coverCacheKey,
      Value<String?> summary,
      Value<int?> seasonNumber,
      Value<int?> episodeNumber,
      Value<String?> seasonName,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$MediaChaptersTableTableFilterComposer
    extends Composer<_$AppDatabase, $MediaChaptersTableTable> {
  $$MediaChaptersTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get containerType => $composableBuilder(
    column: $table.containerType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortIndex => $composableBuilder(
    column: $table.sortIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fileSize => $composableBuilder(
    column: $table.fileSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fileModifiedAt => $composableBuilder(
    column: $table.fileModifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seasonNumber => $composableBuilder(
    column: $table.seasonNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get episodeNumber => $composableBuilder(
    column: $table.episodeNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get seasonName => $composableBuilder(
    column: $table.seasonName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MediaChaptersTableTableOrderingComposer
    extends Composer<_$AppDatabase, $MediaChaptersTableTable> {
  $$MediaChaptersTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get containerType => $composableBuilder(
    column: $table.containerType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortIndex => $composableBuilder(
    column: $table.sortIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fileSize => $composableBuilder(
    column: $table.fileSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fileModifiedAt => $composableBuilder(
    column: $table.fileModifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seasonNumber => $composableBuilder(
    column: $table.seasonNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get episodeNumber => $composableBuilder(
    column: $table.episodeNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get seasonName => $composableBuilder(
    column: $table.seasonName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaChaptersTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $MediaChaptersTableTable> {
  $$MediaChaptersTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get containerType => $composableBuilder(
    column: $table.containerType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortIndex =>
      $composableBuilder(column: $table.sortIndex, builder: (column) => column);

  GeneratedColumn<int> get fileSize =>
      $composableBuilder(column: $table.fileSize, builder: (column) => column);

  GeneratedColumn<int> get fileModifiedAt => $composableBuilder(
    column: $table.fileModifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pageCount =>
      $composableBuilder(column: $table.pageCount, builder: (column) => column);

  GeneratedColumn<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<int> get seasonNumber => $composableBuilder(
    column: $table.seasonNumber,
    builder: (column) => column,
  );

  GeneratedColumn<int> get episodeNumber => $composableBuilder(
    column: $table.episodeNumber,
    builder: (column) => column,
  );

  GeneratedColumn<String> get seasonName => $composableBuilder(
    column: $table.seasonName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$MediaChaptersTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MediaChaptersTableTable,
          MediaChaptersTableData,
          $$MediaChaptersTableTableFilterComposer,
          $$MediaChaptersTableTableOrderingComposer,
          $$MediaChaptersTableTableAnnotationComposer,
          $$MediaChaptersTableTableCreateCompanionBuilder,
          $$MediaChaptersTableTableUpdateCompanionBuilder,
          (
            MediaChaptersTableData,
            BaseReferences<
              _$AppDatabase,
              $MediaChaptersTableTable,
              MediaChaptersTableData
            >,
          ),
          MediaChaptersTableData,
          PrefetchHooks Function()
        > {
  $$MediaChaptersTableTableTableManager(
    _$AppDatabase db,
    $MediaChaptersTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaChaptersTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaChaptersTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaChaptersTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> mediaItemUuid = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> relativePath = const Value.absent(),
                Value<String> containerType = const Value.absent(),
                Value<int> sortIndex = const Value.absent(),
                Value<int> fileSize = const Value.absent(),
                Value<int> fileModifiedAt = const Value.absent(),
                Value<int> pageCount = const Value.absent(),
                Value<String?> coverCacheKey = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<int?> seasonNumber = const Value.absent(),
                Value<int?> episodeNumber = const Value.absent(),
                Value<String?> seasonName = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaChaptersTableCompanion(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                title: title,
                relativePath: relativePath,
                containerType: containerType,
                sortIndex: sortIndex,
                fileSize: fileSize,
                fileModifiedAt: fileModifiedAt,
                pageCount: pageCount,
                coverCacheKey: coverCacheKey,
                summary: summary,
                seasonNumber: seasonNumber,
                episodeNumber: episodeNumber,
                seasonName: seasonName,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String mediaItemUuid,
                required String title,
                required String relativePath,
                required String containerType,
                Value<int> sortIndex = const Value.absent(),
                Value<int> fileSize = const Value.absent(),
                required int fileModifiedAt,
                Value<int> pageCount = const Value.absent(),
                Value<String?> coverCacheKey = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<int?> seasonNumber = const Value.absent(),
                Value<int?> episodeNumber = const Value.absent(),
                Value<String?> seasonName = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaChaptersTableCompanion.insert(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                title: title,
                relativePath: relativePath,
                containerType: containerType,
                sortIndex: sortIndex,
                fileSize: fileSize,
                fileModifiedAt: fileModifiedAt,
                pageCount: pageCount,
                coverCacheKey: coverCacheKey,
                summary: summary,
                seasonNumber: seasonNumber,
                episodeNumber: episodeNumber,
                seasonName: seasonName,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaChaptersTableTable, MediaChaptersTableData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $MediaChaptersTableTable,
                    MediaChaptersTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MediaChaptersTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MediaChaptersTableTable,
      MediaChaptersTableData,
      $$MediaChaptersTableTableFilterComposer,
      $$MediaChaptersTableTableOrderingComposer,
      $$MediaChaptersTableTableAnnotationComposer,
      $$MediaChaptersTableTableCreateCompanionBuilder,
      $$MediaChaptersTableTableUpdateCompanionBuilder,
      (
        MediaChaptersTableData,
        BaseReferences<
          _$AppDatabase,
          $MediaChaptersTableTable,
          MediaChaptersTableData
        >,
      ),
      MediaChaptersTableData,
      PrefetchHooks Function()
    >;
typedef $$ReadingProgressTableTableCreateCompanionBuilder =
    ReadingProgressTableCompanion Function({
      required String uuid,
      required String mediaItemUuid,
      Value<String?> chapterUuid,
      Value<int> pageIndex,
      Value<int> totalPages,
      Value<double> scrollFraction,
      Value<double> progressRatio,
      Value<String?> locatorJson,
      required int lastReadAt,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$ReadingProgressTableTableUpdateCompanionBuilder =
    ReadingProgressTableCompanion Function({
      Value<String> uuid,
      Value<String> mediaItemUuid,
      Value<String?> chapterUuid,
      Value<int> pageIndex,
      Value<int> totalPages,
      Value<double> scrollFraction,
      Value<double> progressRatio,
      Value<String?> locatorJson,
      Value<int> lastReadAt,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$ReadingProgressTableTableFilterComposer
    extends Composer<_$AppDatabase, $ReadingProgressTableTable> {
  $$ReadingProgressTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingProgressTableTableOrderingComposer
    extends Composer<_$AppDatabase, $ReadingProgressTableTable> {
  $$ReadingProgressTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingProgressTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReadingProgressTableTable> {
  $$ReadingProgressTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pageIndex =>
      $composableBuilder(column: $table.pageIndex, builder: (column) => column);

  GeneratedColumn<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => column,
  );

  GeneratedColumn<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => column,
  );

  GeneratedColumn<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => column,
  );

  GeneratedColumn<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$ReadingProgressTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReadingProgressTableTable,
          ReadingProgressTableData,
          $$ReadingProgressTableTableFilterComposer,
          $$ReadingProgressTableTableOrderingComposer,
          $$ReadingProgressTableTableAnnotationComposer,
          $$ReadingProgressTableTableCreateCompanionBuilder,
          $$ReadingProgressTableTableUpdateCompanionBuilder,
          (
            ReadingProgressTableData,
            BaseReferences<
              _$AppDatabase,
              $ReadingProgressTableTable,
              ReadingProgressTableData
            >,
          ),
          ReadingProgressTableData,
          PrefetchHooks Function()
        > {
  $$ReadingProgressTableTableTableManager(
    _$AppDatabase db,
    $ReadingProgressTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingProgressTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingProgressTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ReadingProgressTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> mediaItemUuid = const Value.absent(),
                Value<String?> chapterUuid = const Value.absent(),
                Value<int> pageIndex = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<double> scrollFraction = const Value.absent(),
                Value<double> progressRatio = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                Value<int> lastReadAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingProgressTableCompanion(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                chapterUuid: chapterUuid,
                pageIndex: pageIndex,
                totalPages: totalPages,
                scrollFraction: scrollFraction,
                progressRatio: progressRatio,
                locatorJson: locatorJson,
                lastReadAt: lastReadAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String mediaItemUuid,
                Value<String?> chapterUuid = const Value.absent(),
                Value<int> pageIndex = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<double> scrollFraction = const Value.absent(),
                Value<double> progressRatio = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                required int lastReadAt,
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingProgressTableCompanion.insert(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                chapterUuid: chapterUuid,
                pageIndex: pageIndex,
                totalPages: totalPages,
                scrollFraction: scrollFraction,
                progressRatio: progressRatio,
                locatorJson: locatorJson,
                lastReadAt: lastReadAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ReadingProgressTableTable,
                    ReadingProgressTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ReadingProgressTableTable,
                    ReadingProgressTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingProgressTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReadingProgressTableTable,
      ReadingProgressTableData,
      $$ReadingProgressTableTableFilterComposer,
      $$ReadingProgressTableTableOrderingComposer,
      $$ReadingProgressTableTableAnnotationComposer,
      $$ReadingProgressTableTableCreateCompanionBuilder,
      $$ReadingProgressTableTableUpdateCompanionBuilder,
      (
        ReadingProgressTableData,
        BaseReferences<
          _$AppDatabase,
          $ReadingProgressTableTable,
          ReadingProgressTableData
        >,
      ),
      ReadingProgressTableData,
      PrefetchHooks Function()
    >;
typedef $$ChapterReadingProgressTableTableCreateCompanionBuilder =
    ChapterReadingProgressTableCompanion Function({
      required String uuid,
      required String mediaItemUuid,
      required String chapterUuid,
      Value<int> pageIndex,
      Value<int> totalPages,
      Value<double> scrollFraction,
      Value<double> progressRatio,
      Value<String?> locatorJson,
      required int lastReadAt,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$ChapterReadingProgressTableTableUpdateCompanionBuilder =
    ChapterReadingProgressTableCompanion Function({
      Value<String> uuid,
      Value<String> mediaItemUuid,
      Value<String> chapterUuid,
      Value<int> pageIndex,
      Value<int> totalPages,
      Value<double> scrollFraction,
      Value<double> progressRatio,
      Value<String?> locatorJson,
      Value<int> lastReadAt,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$ChapterReadingProgressTableTableFilterComposer
    extends Composer<_$AppDatabase, $ChapterReadingProgressTableTable> {
  $$ChapterReadingProgressTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChapterReadingProgressTableTableOrderingComposer
    extends Composer<_$AppDatabase, $ChapterReadingProgressTableTable> {
  $$ChapterReadingProgressTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChapterReadingProgressTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $ChapterReadingProgressTableTable> {
  $$ChapterReadingProgressTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pageIndex =>
      $composableBuilder(column: $table.pageIndex, builder: (column) => column);

  GeneratedColumn<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => column,
  );

  GeneratedColumn<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => column,
  );

  GeneratedColumn<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => column,
  );

  GeneratedColumn<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$ChapterReadingProgressTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ChapterReadingProgressTableTable,
          ChapterReadingProgressTableData,
          $$ChapterReadingProgressTableTableFilterComposer,
          $$ChapterReadingProgressTableTableOrderingComposer,
          $$ChapterReadingProgressTableTableAnnotationComposer,
          $$ChapterReadingProgressTableTableCreateCompanionBuilder,
          $$ChapterReadingProgressTableTableUpdateCompanionBuilder,
          (
            ChapterReadingProgressTableData,
            BaseReferences<
              _$AppDatabase,
              $ChapterReadingProgressTableTable,
              ChapterReadingProgressTableData
            >,
          ),
          ChapterReadingProgressTableData,
          PrefetchHooks Function()
        > {
  $$ChapterReadingProgressTableTableTableManager(
    _$AppDatabase db,
    $ChapterReadingProgressTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChapterReadingProgressTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ChapterReadingProgressTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ChapterReadingProgressTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> mediaItemUuid = const Value.absent(),
                Value<String> chapterUuid = const Value.absent(),
                Value<int> pageIndex = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<double> scrollFraction = const Value.absent(),
                Value<double> progressRatio = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                Value<int> lastReadAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChapterReadingProgressTableCompanion(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                chapterUuid: chapterUuid,
                pageIndex: pageIndex,
                totalPages: totalPages,
                scrollFraction: scrollFraction,
                progressRatio: progressRatio,
                locatorJson: locatorJson,
                lastReadAt: lastReadAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String mediaItemUuid,
                required String chapterUuid,
                Value<int> pageIndex = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<double> scrollFraction = const Value.absent(),
                Value<double> progressRatio = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                required int lastReadAt,
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChapterReadingProgressTableCompanion.insert(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                chapterUuid: chapterUuid,
                pageIndex: pageIndex,
                totalPages: totalPages,
                scrollFraction: scrollFraction,
                progressRatio: progressRatio,
                locatorJson: locatorJson,
                lastReadAt: lastReadAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ChapterReadingProgressTableTable,
                    ChapterReadingProgressTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ChapterReadingProgressTableTable,
                    ChapterReadingProgressTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChapterReadingProgressTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ChapterReadingProgressTableTable,
      ChapterReadingProgressTableData,
      $$ChapterReadingProgressTableTableFilterComposer,
      $$ChapterReadingProgressTableTableOrderingComposer,
      $$ChapterReadingProgressTableTableAnnotationComposer,
      $$ChapterReadingProgressTableTableCreateCompanionBuilder,
      $$ChapterReadingProgressTableTableUpdateCompanionBuilder,
      (
        ChapterReadingProgressTableData,
        BaseReferences<
          _$AppDatabase,
          $ChapterReadingProgressTableTable,
          ChapterReadingProgressTableData
        >,
      ),
      ChapterReadingProgressTableData,
      PrefetchHooks Function()
    >;
typedef $$BookmarksTableTableCreateCompanionBuilder =
    BookmarksTableCompanion Function({
      required String uuid,
      required String mediaItemUuid,
      Value<String?> chapterUuid,
      required String title,
      Value<String> excerpt,
      Value<int> pageIndex,
      Value<String?> locatorJson,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$BookmarksTableTableUpdateCompanionBuilder =
    BookmarksTableCompanion Function({
      Value<String> uuid,
      Value<String> mediaItemUuid,
      Value<String?> chapterUuid,
      Value<String> title,
      Value<String> excerpt,
      Value<int> pageIndex,
      Value<String?> locatorJson,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$BookmarksTableTableFilterComposer
    extends Composer<_$AppDatabase, $BookmarksTableTable> {
  $$BookmarksTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get excerpt => $composableBuilder(
    column: $table.excerpt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$BookmarksTableTableOrderingComposer
    extends Composer<_$AppDatabase, $BookmarksTableTable> {
  $$BookmarksTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get excerpt => $composableBuilder(
    column: $table.excerpt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$BookmarksTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookmarksTableTable> {
  $$BookmarksTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chapterUuid => $composableBuilder(
    column: $table.chapterUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get excerpt =>
      $composableBuilder(column: $table.excerpt, builder: (column) => column);

  GeneratedColumn<int> get pageIndex =>
      $composableBuilder(column: $table.pageIndex, builder: (column) => column);

  GeneratedColumn<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$BookmarksTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BookmarksTableTable,
          BookmarksTableData,
          $$BookmarksTableTableFilterComposer,
          $$BookmarksTableTableOrderingComposer,
          $$BookmarksTableTableAnnotationComposer,
          $$BookmarksTableTableCreateCompanionBuilder,
          $$BookmarksTableTableUpdateCompanionBuilder,
          (
            BookmarksTableData,
            BaseReferences<
              _$AppDatabase,
              $BookmarksTableTable,
              BookmarksTableData
            >,
          ),
          BookmarksTableData,
          PrefetchHooks Function()
        > {
  $$BookmarksTableTableTableManager(
    _$AppDatabase db,
    $BookmarksTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarksTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarksTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarksTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> mediaItemUuid = const Value.absent(),
                Value<String?> chapterUuid = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> excerpt = const Value.absent(),
                Value<int> pageIndex = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookmarksTableCompanion(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                chapterUuid: chapterUuid,
                title: title,
                excerpt: excerpt,
                pageIndex: pageIndex,
                locatorJson: locatorJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String mediaItemUuid,
                Value<String?> chapterUuid = const Value.absent(),
                required String title,
                Value<String> excerpt = const Value.absent(),
                Value<int> pageIndex = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookmarksTableCompanion.insert(
                uuid: uuid,
                mediaItemUuid: mediaItemUuid,
                chapterUuid: chapterUuid,
                title: title,
                excerpt: excerpt,
                pageIndex: pageIndex,
                locatorJson: locatorJson,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BookmarksTableTable, BookmarksTableData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $BookmarksTableTable,
                    BookmarksTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BookmarksTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BookmarksTableTable,
      BookmarksTableData,
      $$BookmarksTableTableFilterComposer,
      $$BookmarksTableTableOrderingComposer,
      $$BookmarksTableTableAnnotationComposer,
      $$BookmarksTableTableCreateCompanionBuilder,
      $$BookmarksTableTableUpdateCompanionBuilder,
      (
        BookmarksTableData,
        BaseReferences<_$AppDatabase, $BookmarksTableTable, BookmarksTableData>,
      ),
      BookmarksTableData,
      PrefetchHooks Function()
    >;
typedef $$AppPreferencesTableTableCreateCompanionBuilder =
    AppPreferencesTableCompanion Function({
      required String key,
      required String valueJson,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$AppPreferencesTableTableUpdateCompanionBuilder =
    AppPreferencesTableCompanion Function({
      Value<String> key,
      Value<String> valueJson,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$AppPreferencesTableTableFilterComposer
    extends Composer<_$AppDatabase, $AppPreferencesTableTable> {
  $$AppPreferencesTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get valueJson => $composableBuilder(
    column: $table.valueJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppPreferencesTableTableOrderingComposer
    extends Composer<_$AppDatabase, $AppPreferencesTableTable> {
  $$AppPreferencesTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get valueJson => $composableBuilder(
    column: $table.valueJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppPreferencesTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppPreferencesTableTable> {
  $$AppPreferencesTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get valueJson =>
      $composableBuilder(column: $table.valueJson, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AppPreferencesTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppPreferencesTableTable,
          AppPreferencesTableData,
          $$AppPreferencesTableTableFilterComposer,
          $$AppPreferencesTableTableOrderingComposer,
          $$AppPreferencesTableTableAnnotationComposer,
          $$AppPreferencesTableTableCreateCompanionBuilder,
          $$AppPreferencesTableTableUpdateCompanionBuilder,
          (
            AppPreferencesTableData,
            BaseReferences<
              _$AppDatabase,
              $AppPreferencesTableTable,
              AppPreferencesTableData
            >,
          ),
          AppPreferencesTableData,
          PrefetchHooks Function()
        > {
  $$AppPreferencesTableTableTableManager(
    _$AppDatabase db,
    $AppPreferencesTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppPreferencesTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppPreferencesTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AppPreferencesTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> valueJson = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppPreferencesTableCompanion(
                key: key,
                valueJson: valueJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String valueJson,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AppPreferencesTableCompanion.insert(
                key: key,
                valueJson: valueJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $AppPreferencesTableTable,
                    AppPreferencesTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AppPreferencesTableTable,
                    AppPreferencesTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppPreferencesTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppPreferencesTableTable,
      AppPreferencesTableData,
      $$AppPreferencesTableTableFilterComposer,
      $$AppPreferencesTableTableOrderingComposer,
      $$AppPreferencesTableTableAnnotationComposer,
      $$AppPreferencesTableTableCreateCompanionBuilder,
      $$AppPreferencesTableTableUpdateCompanionBuilder,
      (
        AppPreferencesTableData,
        BaseReferences<
          _$AppDatabase,
          $AppPreferencesTableTable,
          AppPreferencesTableData
        >,
      ),
      AppPreferencesTableData,
      PrefetchHooks Function()
    >;
typedef $$BookCollectionsTableTableCreateCompanionBuilder =
    BookCollectionsTableCompanion Function({
      required String uuid,
      required String title,
      Value<String> mediaType,
      Value<String?> coverCacheKey,
      Value<int> sortOrder,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$BookCollectionsTableTableUpdateCompanionBuilder =
    BookCollectionsTableCompanion Function({
      Value<String> uuid,
      Value<String> title,
      Value<String> mediaType,
      Value<String?> coverCacheKey,
      Value<int> sortOrder,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$BookCollectionsTableTableFilterComposer
    extends Composer<_$AppDatabase, $BookCollectionsTableTable> {
  $$BookCollectionsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$BookCollectionsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $BookCollectionsTableTable> {
  $$BookCollectionsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$BookCollectionsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookCollectionsTableTable> {
  $$BookCollectionsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<String> get coverCacheKey => $composableBuilder(
    column: $table.coverCacheKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$BookCollectionsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BookCollectionsTableTable,
          BookCollectionsTableData,
          $$BookCollectionsTableTableFilterComposer,
          $$BookCollectionsTableTableOrderingComposer,
          $$BookCollectionsTableTableAnnotationComposer,
          $$BookCollectionsTableTableCreateCompanionBuilder,
          $$BookCollectionsTableTableUpdateCompanionBuilder,
          (
            BookCollectionsTableData,
            BaseReferences<
              _$AppDatabase,
              $BookCollectionsTableTable,
              BookCollectionsTableData
            >,
          ),
          BookCollectionsTableData,
          PrefetchHooks Function()
        > {
  $$BookCollectionsTableTableTableManager(
    _$AppDatabase db,
    $BookCollectionsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookCollectionsTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookCollectionsTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$BookCollectionsTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<String?> coverCacheKey = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookCollectionsTableCompanion(
                uuid: uuid,
                title: title,
                mediaType: mediaType,
                coverCacheKey: coverCacheKey,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String title,
                Value<String> mediaType = const Value.absent(),
                Value<String?> coverCacheKey = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookCollectionsTableCompanion.insert(
                uuid: uuid,
                title: title,
                mediaType: mediaType,
                coverCacheKey: coverCacheKey,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $BookCollectionsTableTable,
                    BookCollectionsTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $BookCollectionsTableTable,
                    BookCollectionsTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BookCollectionsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BookCollectionsTableTable,
      BookCollectionsTableData,
      $$BookCollectionsTableTableFilterComposer,
      $$BookCollectionsTableTableOrderingComposer,
      $$BookCollectionsTableTableAnnotationComposer,
      $$BookCollectionsTableTableCreateCompanionBuilder,
      $$BookCollectionsTableTableUpdateCompanionBuilder,
      (
        BookCollectionsTableData,
        BaseReferences<
          _$AppDatabase,
          $BookCollectionsTableTable,
          BookCollectionsTableData
        >,
      ),
      BookCollectionsTableData,
      PrefetchHooks Function()
    >;
typedef $$BookCollectionItemsTableTableCreateCompanionBuilder =
    BookCollectionItemsTableCompanion Function({
      required String uuid,
      required String collectionUuid,
      required String mediaItemUuid,
      Value<int> sortIndex,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$BookCollectionItemsTableTableUpdateCompanionBuilder =
    BookCollectionItemsTableCompanion Function({
      Value<String> uuid,
      Value<String> collectionUuid,
      Value<String> mediaItemUuid,
      Value<int> sortIndex,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$BookCollectionItemsTableTableFilterComposer
    extends Composer<_$AppDatabase, $BookCollectionItemsTableTable> {
  $$BookCollectionItemsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get collectionUuid => $composableBuilder(
    column: $table.collectionUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortIndex => $composableBuilder(
    column: $table.sortIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$BookCollectionItemsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $BookCollectionItemsTableTable> {
  $$BookCollectionItemsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get collectionUuid => $composableBuilder(
    column: $table.collectionUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortIndex => $composableBuilder(
    column: $table.sortIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$BookCollectionItemsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookCollectionItemsTableTable> {
  $$BookCollectionItemsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get collectionUuid => $composableBuilder(
    column: $table.collectionUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mediaItemUuid => $composableBuilder(
    column: $table.mediaItemUuid,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortIndex =>
      $composableBuilder(column: $table.sortIndex, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$BookCollectionItemsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BookCollectionItemsTableTable,
          BookCollectionItemsTableData,
          $$BookCollectionItemsTableTableFilterComposer,
          $$BookCollectionItemsTableTableOrderingComposer,
          $$BookCollectionItemsTableTableAnnotationComposer,
          $$BookCollectionItemsTableTableCreateCompanionBuilder,
          $$BookCollectionItemsTableTableUpdateCompanionBuilder,
          (
            BookCollectionItemsTableData,
            BaseReferences<
              _$AppDatabase,
              $BookCollectionItemsTableTable,
              BookCollectionItemsTableData
            >,
          ),
          BookCollectionItemsTableData,
          PrefetchHooks Function()
        > {
  $$BookCollectionItemsTableTableTableManager(
    _$AppDatabase db,
    $BookCollectionItemsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookCollectionItemsTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$BookCollectionItemsTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$BookCollectionItemsTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> collectionUuid = const Value.absent(),
                Value<String> mediaItemUuid = const Value.absent(),
                Value<int> sortIndex = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookCollectionItemsTableCompanion(
                uuid: uuid,
                collectionUuid: collectionUuid,
                mediaItemUuid: mediaItemUuid,
                sortIndex: sortIndex,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String collectionUuid,
                required String mediaItemUuid,
                Value<int> sortIndex = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BookCollectionItemsTableCompanion.insert(
                uuid: uuid,
                collectionUuid: collectionUuid,
                mediaItemUuid: mediaItemUuid,
                sortIndex: sortIndex,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $BookCollectionItemsTableTable,
                    BookCollectionItemsTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $BookCollectionItemsTableTable,
                    BookCollectionItemsTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BookCollectionItemsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BookCollectionItemsTableTable,
      BookCollectionItemsTableData,
      $$BookCollectionItemsTableTableFilterComposer,
      $$BookCollectionItemsTableTableOrderingComposer,
      $$BookCollectionItemsTableTableAnnotationComposer,
      $$BookCollectionItemsTableTableCreateCompanionBuilder,
      $$BookCollectionItemsTableTableUpdateCompanionBuilder,
      (
        BookCollectionItemsTableData,
        BaseReferences<
          _$AppDatabase,
          $BookCollectionItemsTableTable,
          BookCollectionItemsTableData
        >,
      ),
      BookCollectionItemsTableData,
      PrefetchHooks Function()
    >;
typedef $$OnlineSourcesTableTableCreateCompanionBuilder =
    OnlineSourcesTableCompanion Function({
      required String uuid,
      required String name,
      Value<String> groupName,
      required String mediaType,
      required String baseUrl,
      required String ruleJson,
      Value<bool> enabled,
      Value<int> sortOrder,
      Value<String?> lastError,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$OnlineSourcesTableTableUpdateCompanionBuilder =
    OnlineSourcesTableCompanion Function({
      Value<String> uuid,
      Value<String> name,
      Value<String> groupName,
      Value<String> mediaType,
      Value<String> baseUrl,
      Value<String> ruleJson,
      Value<bool> enabled,
      Value<int> sortOrder,
      Value<String?> lastError,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$OnlineSourcesTableTableFilterComposer
    extends Composer<_$AppDatabase, $OnlineSourcesTableTable> {
  $$OnlineSourcesTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get groupName => $composableBuilder(
    column: $table.groupName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseUrl => $composableBuilder(
    column: $table.baseUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ruleJson => $composableBuilder(
    column: $table.ruleJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OnlineSourcesTableTableOrderingComposer
    extends Composer<_$AppDatabase, $OnlineSourcesTableTable> {
  $$OnlineSourcesTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get groupName => $composableBuilder(
    column: $table.groupName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseUrl => $composableBuilder(
    column: $table.baseUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ruleJson => $composableBuilder(
    column: $table.ruleJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OnlineSourcesTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $OnlineSourcesTableTable> {
  $$OnlineSourcesTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get groupName =>
      $composableBuilder(column: $table.groupName, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<String> get baseUrl =>
      $composableBuilder(column: $table.baseUrl, builder: (column) => column);

  GeneratedColumn<String> get ruleJson =>
      $composableBuilder(column: $table.ruleJson, builder: (column) => column);

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$OnlineSourcesTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OnlineSourcesTableTable,
          OnlineSourcesTableData,
          $$OnlineSourcesTableTableFilterComposer,
          $$OnlineSourcesTableTableOrderingComposer,
          $$OnlineSourcesTableTableAnnotationComposer,
          $$OnlineSourcesTableTableCreateCompanionBuilder,
          $$OnlineSourcesTableTableUpdateCompanionBuilder,
          (
            OnlineSourcesTableData,
            BaseReferences<
              _$AppDatabase,
              $OnlineSourcesTableTable,
              OnlineSourcesTableData
            >,
          ),
          OnlineSourcesTableData,
          PrefetchHooks Function()
        > {
  $$OnlineSourcesTableTableTableManager(
    _$AppDatabase db,
    $OnlineSourcesTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OnlineSourcesTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OnlineSourcesTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OnlineSourcesTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> groupName = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<String> baseUrl = const Value.absent(),
                Value<String> ruleJson = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OnlineSourcesTableCompanion(
                uuid: uuid,
                name: name,
                groupName: groupName,
                mediaType: mediaType,
                baseUrl: baseUrl,
                ruleJson: ruleJson,
                enabled: enabled,
                sortOrder: sortOrder,
                lastError: lastError,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String name,
                Value<String> groupName = const Value.absent(),
                required String mediaType,
                required String baseUrl,
                required String ruleJson,
                Value<bool> enabled = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OnlineSourcesTableCompanion.insert(
                uuid: uuid,
                name: name,
                groupName: groupName,
                mediaType: mediaType,
                baseUrl: baseUrl,
                ruleJson: ruleJson,
                enabled: enabled,
                sortOrder: sortOrder,
                lastError: lastError,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OnlineSourcesTableTable, OnlineSourcesTableData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $OnlineSourcesTableTable,
                    OnlineSourcesTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OnlineSourcesTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OnlineSourcesTableTable,
      OnlineSourcesTableData,
      $$OnlineSourcesTableTableFilterComposer,
      $$OnlineSourcesTableTableOrderingComposer,
      $$OnlineSourcesTableTableAnnotationComposer,
      $$OnlineSourcesTableTableCreateCompanionBuilder,
      $$OnlineSourcesTableTableUpdateCompanionBuilder,
      (
        OnlineSourcesTableData,
        BaseReferences<
          _$AppDatabase,
          $OnlineSourcesTableTable,
          OnlineSourcesTableData
        >,
      ),
      OnlineSourcesTableData,
      PrefetchHooks Function()
    >;
typedef $$OnlineReadingProgressTableTableCreateCompanionBuilder =
    OnlineReadingProgressTableCompanion Function({
      required String uuid,
      required String sourceUuid,
      required String workKey,
      required String mediaType,
      Value<String> workTitle,
      Value<String?> coverUrl,
      Value<String?> author,
      Value<String> chapterKey,
      Value<String> chapterTitle,
      Value<int> chapterIndex,
      Value<int> pageIndex,
      Value<int> totalPages,
      Value<double> scrollFraction,
      Value<double> progressRatio,
      Value<int> positionMs,
      Value<int> durationMs,
      Value<String?> locatorJson,
      required int lastReadAt,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$OnlineReadingProgressTableTableUpdateCompanionBuilder =
    OnlineReadingProgressTableCompanion Function({
      Value<String> uuid,
      Value<String> sourceUuid,
      Value<String> workKey,
      Value<String> mediaType,
      Value<String> workTitle,
      Value<String?> coverUrl,
      Value<String?> author,
      Value<String> chapterKey,
      Value<String> chapterTitle,
      Value<int> chapterIndex,
      Value<int> pageIndex,
      Value<int> totalPages,
      Value<double> scrollFraction,
      Value<double> progressRatio,
      Value<int> positionMs,
      Value<int> durationMs,
      Value<String?> locatorJson,
      Value<int> lastReadAt,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$OnlineReadingProgressTableTableFilterComposer
    extends Composer<_$AppDatabase, $OnlineReadingProgressTableTable> {
  $$OnlineReadingProgressTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workKey => $composableBuilder(
    column: $table.workKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workTitle => $composableBuilder(
    column: $table.workTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterKey => $composableBuilder(
    column: $table.chapterKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterTitle => $composableBuilder(
    column: $table.chapterTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get chapterIndex => $composableBuilder(
    column: $table.chapterIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OnlineReadingProgressTableTableOrderingComposer
    extends Composer<_$AppDatabase, $OnlineReadingProgressTableTable> {
  $$OnlineReadingProgressTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workKey => $composableBuilder(
    column: $table.workKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workTitle => $composableBuilder(
    column: $table.workTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterKey => $composableBuilder(
    column: $table.chapterKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterTitle => $composableBuilder(
    column: $table.chapterTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get chapterIndex => $composableBuilder(
    column: $table.chapterIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageIndex => $composableBuilder(
    column: $table.pageIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OnlineReadingProgressTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $OnlineReadingProgressTableTable> {
  $$OnlineReadingProgressTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get workKey =>
      $composableBuilder(column: $table.workKey, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<String> get workTitle =>
      $composableBuilder(column: $table.workTitle, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get chapterKey => $composableBuilder(
    column: $table.chapterKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get chapterTitle => $composableBuilder(
    column: $table.chapterTitle,
    builder: (column) => column,
  );

  GeneratedColumn<int> get chapterIndex => $composableBuilder(
    column: $table.chapterIndex,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pageIndex =>
      $composableBuilder(column: $table.pageIndex, builder: (column) => column);

  GeneratedColumn<int> get totalPages => $composableBuilder(
    column: $table.totalPages,
    builder: (column) => column,
  );

  GeneratedColumn<double> get scrollFraction => $composableBuilder(
    column: $table.scrollFraction,
    builder: (column) => column,
  );

  GeneratedColumn<double> get progressRatio => $composableBuilder(
    column: $table.progressRatio,
    builder: (column) => column,
  );

  GeneratedColumn<int> get positionMs => $composableBuilder(
    column: $table.positionMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get locatorJson => $composableBuilder(
    column: $table.locatorJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastReadAt => $composableBuilder(
    column: $table.lastReadAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$OnlineReadingProgressTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OnlineReadingProgressTableTable,
          OnlineReadingProgressTableData,
          $$OnlineReadingProgressTableTableFilterComposer,
          $$OnlineReadingProgressTableTableOrderingComposer,
          $$OnlineReadingProgressTableTableAnnotationComposer,
          $$OnlineReadingProgressTableTableCreateCompanionBuilder,
          $$OnlineReadingProgressTableTableUpdateCompanionBuilder,
          (
            OnlineReadingProgressTableData,
            BaseReferences<
              _$AppDatabase,
              $OnlineReadingProgressTableTable,
              OnlineReadingProgressTableData
            >,
          ),
          OnlineReadingProgressTableData,
          PrefetchHooks Function()
        > {
  $$OnlineReadingProgressTableTableTableManager(
    _$AppDatabase db,
    $OnlineReadingProgressTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OnlineReadingProgressTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$OnlineReadingProgressTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$OnlineReadingProgressTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> sourceUuid = const Value.absent(),
                Value<String> workKey = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<String> workTitle = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String> chapterKey = const Value.absent(),
                Value<String> chapterTitle = const Value.absent(),
                Value<int> chapterIndex = const Value.absent(),
                Value<int> pageIndex = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<double> scrollFraction = const Value.absent(),
                Value<double> progressRatio = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                Value<int> lastReadAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OnlineReadingProgressTableCompanion(
                uuid: uuid,
                sourceUuid: sourceUuid,
                workKey: workKey,
                mediaType: mediaType,
                workTitle: workTitle,
                coverUrl: coverUrl,
                author: author,
                chapterKey: chapterKey,
                chapterTitle: chapterTitle,
                chapterIndex: chapterIndex,
                pageIndex: pageIndex,
                totalPages: totalPages,
                scrollFraction: scrollFraction,
                progressRatio: progressRatio,
                positionMs: positionMs,
                durationMs: durationMs,
                locatorJson: locatorJson,
                lastReadAt: lastReadAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String sourceUuid,
                required String workKey,
                required String mediaType,
                Value<String> workTitle = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String> chapterKey = const Value.absent(),
                Value<String> chapterTitle = const Value.absent(),
                Value<int> chapterIndex = const Value.absent(),
                Value<int> pageIndex = const Value.absent(),
                Value<int> totalPages = const Value.absent(),
                Value<double> scrollFraction = const Value.absent(),
                Value<double> progressRatio = const Value.absent(),
                Value<int> positionMs = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<String?> locatorJson = const Value.absent(),
                required int lastReadAt,
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OnlineReadingProgressTableCompanion.insert(
                uuid: uuid,
                sourceUuid: sourceUuid,
                workKey: workKey,
                mediaType: mediaType,
                workTitle: workTitle,
                coverUrl: coverUrl,
                author: author,
                chapterKey: chapterKey,
                chapterTitle: chapterTitle,
                chapterIndex: chapterIndex,
                pageIndex: pageIndex,
                totalPages: totalPages,
                scrollFraction: scrollFraction,
                progressRatio: progressRatio,
                positionMs: positionMs,
                durationMs: durationMs,
                locatorJson: locatorJson,
                lastReadAt: lastReadAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $OnlineReadingProgressTableTable,
                    OnlineReadingProgressTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $OnlineReadingProgressTableTable,
                    OnlineReadingProgressTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OnlineReadingProgressTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OnlineReadingProgressTableTable,
      OnlineReadingProgressTableData,
      $$OnlineReadingProgressTableTableFilterComposer,
      $$OnlineReadingProgressTableTableOrderingComposer,
      $$OnlineReadingProgressTableTableAnnotationComposer,
      $$OnlineReadingProgressTableTableCreateCompanionBuilder,
      $$OnlineReadingProgressTableTableUpdateCompanionBuilder,
      (
        OnlineReadingProgressTableData,
        BaseReferences<
          _$AppDatabase,
          $OnlineReadingProgressTableTable,
          OnlineReadingProgressTableData
        >,
      ),
      OnlineReadingProgressTableData,
      PrefetchHooks Function()
    >;
typedef $$OnlineFavoritesTableTableCreateCompanionBuilder =
    OnlineFavoritesTableCompanion Function({
      required String uuid,
      required String sourceUuid,
      required String workKey,
      required String mediaType,
      required String title,
      Value<String?> author,
      Value<String?> coverUrl,
      Value<String?> summary,
      Value<String?> latestChapter,
      Value<String?> category,
      required int savedAt,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$OnlineFavoritesTableTableUpdateCompanionBuilder =
    OnlineFavoritesTableCompanion Function({
      Value<String> uuid,
      Value<String> sourceUuid,
      Value<String> workKey,
      Value<String> mediaType,
      Value<String> title,
      Value<String?> author,
      Value<String?> coverUrl,
      Value<String?> summary,
      Value<String?> latestChapter,
      Value<String?> category,
      Value<int> savedAt,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$OnlineFavoritesTableTableFilterComposer
    extends Composer<_$AppDatabase, $OnlineFavoritesTableTable> {
  $$OnlineFavoritesTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workKey => $composableBuilder(
    column: $table.workKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get latestChapter => $composableBuilder(
    column: $table.latestChapter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get savedAt => $composableBuilder(
    column: $table.savedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OnlineFavoritesTableTableOrderingComposer
    extends Composer<_$AppDatabase, $OnlineFavoritesTableTable> {
  $$OnlineFavoritesTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workKey => $composableBuilder(
    column: $table.workKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get latestChapter => $composableBuilder(
    column: $table.latestChapter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get savedAt => $composableBuilder(
    column: $table.savedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OnlineFavoritesTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $OnlineFavoritesTableTable> {
  $$OnlineFavoritesTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get sourceUuid => $composableBuilder(
    column: $table.sourceUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get workKey =>
      $composableBuilder(column: $table.workKey, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get latestChapter => $composableBuilder(
    column: $table.latestChapter,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<int> get savedAt =>
      $composableBuilder(column: $table.savedAt, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$OnlineFavoritesTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OnlineFavoritesTableTable,
          OnlineFavoritesTableData,
          $$OnlineFavoritesTableTableFilterComposer,
          $$OnlineFavoritesTableTableOrderingComposer,
          $$OnlineFavoritesTableTableAnnotationComposer,
          $$OnlineFavoritesTableTableCreateCompanionBuilder,
          $$OnlineFavoritesTableTableUpdateCompanionBuilder,
          (
            OnlineFavoritesTableData,
            BaseReferences<
              _$AppDatabase,
              $OnlineFavoritesTableTable,
              OnlineFavoritesTableData
            >,
          ),
          OnlineFavoritesTableData,
          PrefetchHooks Function()
        > {
  $$OnlineFavoritesTableTableTableManager(
    _$AppDatabase db,
    $OnlineFavoritesTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OnlineFavoritesTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OnlineFavoritesTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$OnlineFavoritesTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> sourceUuid = const Value.absent(),
                Value<String> workKey = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<String?> latestChapter = const Value.absent(),
                Value<String?> category = const Value.absent(),
                Value<int> savedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OnlineFavoritesTableCompanion(
                uuid: uuid,
                sourceUuid: sourceUuid,
                workKey: workKey,
                mediaType: mediaType,
                title: title,
                author: author,
                coverUrl: coverUrl,
                summary: summary,
                latestChapter: latestChapter,
                category: category,
                savedAt: savedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String sourceUuid,
                required String workKey,
                required String mediaType,
                required String title,
                Value<String?> author = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<String?> latestChapter = const Value.absent(),
                Value<String?> category = const Value.absent(),
                required int savedAt,
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OnlineFavoritesTableCompanion.insert(
                uuid: uuid,
                sourceUuid: sourceUuid,
                workKey: workKey,
                mediaType: mediaType,
                title: title,
                author: author,
                coverUrl: coverUrl,
                summary: summary,
                latestChapter: latestChapter,
                category: category,
                savedAt: savedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $OnlineFavoritesTableTable,
                    OnlineFavoritesTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $OnlineFavoritesTableTable,
                    OnlineFavoritesTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OnlineFavoritesTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OnlineFavoritesTableTable,
      OnlineFavoritesTableData,
      $$OnlineFavoritesTableTableFilterComposer,
      $$OnlineFavoritesTableTableOrderingComposer,
      $$OnlineFavoritesTableTableAnnotationComposer,
      $$OnlineFavoritesTableTableCreateCompanionBuilder,
      $$OnlineFavoritesTableTableUpdateCompanionBuilder,
      (
        OnlineFavoritesTableData,
        BaseReferences<
          _$AppDatabase,
          $OnlineFavoritesTableTable,
          OnlineFavoritesTableData
        >,
      ),
      OnlineFavoritesTableData,
      PrefetchHooks Function()
    >;
typedef $$MediaTagsTableTableCreateCompanionBuilder =
    MediaTagsTableCompanion Function({
      required String uuid,
      required String name,
      Value<String> colorHex,
      Value<int> sortOrder,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$MediaTagsTableTableUpdateCompanionBuilder =
    MediaTagsTableCompanion Function({
      Value<String> uuid,
      Value<String> name,
      Value<String> colorHex,
      Value<int> sortOrder,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$MediaTagsTableTableFilterComposer
    extends Composer<_$AppDatabase, $MediaTagsTableTable> {
  $$MediaTagsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MediaTagsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $MediaTagsTableTable> {
  $$MediaTagsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaTagsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $MediaTagsTableTable> {
  $$MediaTagsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$MediaTagsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MediaTagsTableTable,
          MediaTagsTableData,
          $$MediaTagsTableTableFilterComposer,
          $$MediaTagsTableTableOrderingComposer,
          $$MediaTagsTableTableAnnotationComposer,
          $$MediaTagsTableTableCreateCompanionBuilder,
          $$MediaTagsTableTableUpdateCompanionBuilder,
          (
            MediaTagsTableData,
            BaseReferences<
              _$AppDatabase,
              $MediaTagsTableTable,
              MediaTagsTableData
            >,
          ),
          MediaTagsTableData,
          PrefetchHooks Function()
        > {
  $$MediaTagsTableTableTableManager(
    _$AppDatabase db,
    $MediaTagsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaTagsTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaTagsTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaTagsTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> colorHex = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaTagsTableCompanion(
                uuid: uuid,
                name: name,
                colorHex: colorHex,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String name,
                Value<String> colorHex = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaTagsTableCompanion.insert(
                uuid: uuid,
                name: name,
                colorHex: colorHex,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaTagsTableTable, MediaTagsTableData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $MediaTagsTableTable,
                    MediaTagsTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MediaTagsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MediaTagsTableTable,
      MediaTagsTableData,
      $$MediaTagsTableTableFilterComposer,
      $$MediaTagsTableTableOrderingComposer,
      $$MediaTagsTableTableAnnotationComposer,
      $$MediaTagsTableTableCreateCompanionBuilder,
      $$MediaTagsTableTableUpdateCompanionBuilder,
      (
        MediaTagsTableData,
        BaseReferences<_$AppDatabase, $MediaTagsTableTable, MediaTagsTableData>,
      ),
      MediaTagsTableData,
      PrefetchHooks Function()
    >;
typedef $$SmartViewsTableTableCreateCompanionBuilder =
    SmartViewsTableCompanion Function({
      required String uuid,
      required String name,
      Value<String?> mediaType,
      Value<String> ruleJson,
      Value<String> colorHex,
      Value<int> sortOrder,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$SmartViewsTableTableUpdateCompanionBuilder =
    SmartViewsTableCompanion Function({
      Value<String> uuid,
      Value<String> name,
      Value<String?> mediaType,
      Value<String> ruleJson,
      Value<String> colorHex,
      Value<int> sortOrder,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$SmartViewsTableTableFilterComposer
    extends Composer<_$AppDatabase, $SmartViewsTableTable> {
  $$SmartViewsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ruleJson => $composableBuilder(
    column: $table.ruleJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SmartViewsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $SmartViewsTableTable> {
  $$SmartViewsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ruleJson => $composableBuilder(
    column: $table.ruleJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SmartViewsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $SmartViewsTableTable> {
  $$SmartViewsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<String> get ruleJson =>
      $composableBuilder(column: $table.ruleJson, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$SmartViewsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SmartViewsTableTable,
          SmartViewsTableData,
          $$SmartViewsTableTableFilterComposer,
          $$SmartViewsTableTableOrderingComposer,
          $$SmartViewsTableTableAnnotationComposer,
          $$SmartViewsTableTableCreateCompanionBuilder,
          $$SmartViewsTableTableUpdateCompanionBuilder,
          (
            SmartViewsTableData,
            BaseReferences<
              _$AppDatabase,
              $SmartViewsTableTable,
              SmartViewsTableData
            >,
          ),
          SmartViewsTableData,
          PrefetchHooks Function()
        > {
  $$SmartViewsTableTableTableManager(
    _$AppDatabase db,
    $SmartViewsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SmartViewsTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SmartViewsTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SmartViewsTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> mediaType = const Value.absent(),
                Value<String> ruleJson = const Value.absent(),
                Value<String> colorHex = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SmartViewsTableCompanion(
                uuid: uuid,
                name: name,
                mediaType: mediaType,
                ruleJson: ruleJson,
                colorHex: colorHex,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String name,
                Value<String?> mediaType = const Value.absent(),
                Value<String> ruleJson = const Value.absent(),
                Value<String> colorHex = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SmartViewsTableCompanion.insert(
                uuid: uuid,
                name: name,
                mediaType: mediaType,
                ruleJson: ruleJson,
                colorHex: colorHex,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SmartViewsTableTable, SmartViewsTableData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $SmartViewsTableTable,
                    SmartViewsTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SmartViewsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SmartViewsTableTable,
      SmartViewsTableData,
      $$SmartViewsTableTableFilterComposer,
      $$SmartViewsTableTableOrderingComposer,
      $$SmartViewsTableTableAnnotationComposer,
      $$SmartViewsTableTableCreateCompanionBuilder,
      $$SmartViewsTableTableUpdateCompanionBuilder,
      (
        SmartViewsTableData,
        BaseReferences<
          _$AppDatabase,
          $SmartViewsTableTable,
          SmartViewsTableData
        >,
      ),
      SmartViewsTableData,
      PrefetchHooks Function()
    >;
typedef $$ReadingActivityLogsTableTableCreateCompanionBuilder =
    ReadingActivityLogsTableCompanion Function({
      required String uuid,
      required String dateKey,
      required String mediaType,
      Value<int> durationSec,
      Value<int> unitsCompleted,
      Value<int> charactersRead,
      Value<int> worksCompleted,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$ReadingActivityLogsTableTableUpdateCompanionBuilder =
    ReadingActivityLogsTableCompanion Function({
      Value<String> uuid,
      Value<String> dateKey,
      Value<String> mediaType,
      Value<int> durationSec,
      Value<int> unitsCompleted,
      Value<int> charactersRead,
      Value<int> worksCompleted,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$ReadingActivityLogsTableTableFilterComposer
    extends Composer<_$AppDatabase, $ReadingActivityLogsTableTable> {
  $$ReadingActivityLogsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dateKey => $composableBuilder(
    column: $table.dateKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unitsCompleted => $composableBuilder(
    column: $table.unitsCompleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get charactersRead => $composableBuilder(
    column: $table.charactersRead,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get worksCompleted => $composableBuilder(
    column: $table.worksCompleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingActivityLogsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $ReadingActivityLogsTableTable> {
  $$ReadingActivityLogsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dateKey => $composableBuilder(
    column: $table.dateKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unitsCompleted => $composableBuilder(
    column: $table.unitsCompleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get charactersRead => $composableBuilder(
    column: $table.charactersRead,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get worksCompleted => $composableBuilder(
    column: $table.worksCompleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingActivityLogsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReadingActivityLogsTableTable> {
  $$ReadingActivityLogsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get dateKey =>
      $composableBuilder(column: $table.dateKey, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<int> get durationSec => $composableBuilder(
    column: $table.durationSec,
    builder: (column) => column,
  );

  GeneratedColumn<int> get unitsCompleted => $composableBuilder(
    column: $table.unitsCompleted,
    builder: (column) => column,
  );

  GeneratedColumn<int> get charactersRead => $composableBuilder(
    column: $table.charactersRead,
    builder: (column) => column,
  );

  GeneratedColumn<int> get worksCompleted => $composableBuilder(
    column: $table.worksCompleted,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$ReadingActivityLogsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReadingActivityLogsTableTable,
          ReadingActivityLogsTableData,
          $$ReadingActivityLogsTableTableFilterComposer,
          $$ReadingActivityLogsTableTableOrderingComposer,
          $$ReadingActivityLogsTableTableAnnotationComposer,
          $$ReadingActivityLogsTableTableCreateCompanionBuilder,
          $$ReadingActivityLogsTableTableUpdateCompanionBuilder,
          (
            ReadingActivityLogsTableData,
            BaseReferences<
              _$AppDatabase,
              $ReadingActivityLogsTableTable,
              ReadingActivityLogsTableData
            >,
          ),
          ReadingActivityLogsTableData,
          PrefetchHooks Function()
        > {
  $$ReadingActivityLogsTableTableTableManager(
    _$AppDatabase db,
    $ReadingActivityLogsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingActivityLogsTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ReadingActivityLogsTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ReadingActivityLogsTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> dateKey = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<int> durationSec = const Value.absent(),
                Value<int> unitsCompleted = const Value.absent(),
                Value<int> charactersRead = const Value.absent(),
                Value<int> worksCompleted = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingActivityLogsTableCompanion(
                uuid: uuid,
                dateKey: dateKey,
                mediaType: mediaType,
                durationSec: durationSec,
                unitsCompleted: unitsCompleted,
                charactersRead: charactersRead,
                worksCompleted: worksCompleted,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String dateKey,
                required String mediaType,
                Value<int> durationSec = const Value.absent(),
                Value<int> unitsCompleted = const Value.absent(),
                Value<int> charactersRead = const Value.absent(),
                Value<int> worksCompleted = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingActivityLogsTableCompanion.insert(
                uuid: uuid,
                dateKey: dateKey,
                mediaType: mediaType,
                durationSec: durationSec,
                unitsCompleted: unitsCompleted,
                charactersRead: charactersRead,
                worksCompleted: worksCompleted,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ReadingActivityLogsTableTable,
                    ReadingActivityLogsTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ReadingActivityLogsTableTable,
                    ReadingActivityLogsTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingActivityLogsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReadingActivityLogsTableTable,
      ReadingActivityLogsTableData,
      $$ReadingActivityLogsTableTableFilterComposer,
      $$ReadingActivityLogsTableTableOrderingComposer,
      $$ReadingActivityLogsTableTableAnnotationComposer,
      $$ReadingActivityLogsTableTableCreateCompanionBuilder,
      $$ReadingActivityLogsTableTableUpdateCompanionBuilder,
      (
        ReadingActivityLogsTableData,
        BaseReferences<
          _$AppDatabase,
          $ReadingActivityLogsTableTable,
          ReadingActivityLogsTableData
        >,
      ),
      ReadingActivityLogsTableData,
      PrefetchHooks Function()
    >;
typedef $$AiConversationsTableTableCreateCompanionBuilder =
    AiConversationsTableCompanion Function({
      required String uuid,
      required String title,
      Value<String> profileId,
      Value<String> systemPrompt,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$AiConversationsTableTableUpdateCompanionBuilder =
    AiConversationsTableCompanion Function({
      Value<String> uuid,
      Value<String> title,
      Value<String> profileId,
      Value<String> systemPrompt,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$AiConversationsTableTableFilterComposer
    extends Composer<_$AppDatabase, $AiConversationsTableTable> {
  $$AiConversationsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get profileId => $composableBuilder(
    column: $table.profileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get systemPrompt => $composableBuilder(
    column: $table.systemPrompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiConversationsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $AiConversationsTableTable> {
  $$AiConversationsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get profileId => $composableBuilder(
    column: $table.profileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get systemPrompt => $composableBuilder(
    column: $table.systemPrompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiConversationsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiConversationsTableTable> {
  $$AiConversationsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get profileId =>
      $composableBuilder(column: $table.profileId, builder: (column) => column);

  GeneratedColumn<String> get systemPrompt => $composableBuilder(
    column: $table.systemPrompt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$AiConversationsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiConversationsTableTable,
          AiConversationsTableData,
          $$AiConversationsTableTableFilterComposer,
          $$AiConversationsTableTableOrderingComposer,
          $$AiConversationsTableTableAnnotationComposer,
          $$AiConversationsTableTableCreateCompanionBuilder,
          $$AiConversationsTableTableUpdateCompanionBuilder,
          (
            AiConversationsTableData,
            BaseReferences<
              _$AppDatabase,
              $AiConversationsTableTable,
              AiConversationsTableData
            >,
          ),
          AiConversationsTableData,
          PrefetchHooks Function()
        > {
  $$AiConversationsTableTableTableManager(
    _$AppDatabase db,
    $AiConversationsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiConversationsTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiConversationsTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AiConversationsTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> profileId = const Value.absent(),
                Value<String> systemPrompt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiConversationsTableCompanion(
                uuid: uuid,
                title: title,
                profileId: profileId,
                systemPrompt: systemPrompt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String title,
                Value<String> profileId = const Value.absent(),
                Value<String> systemPrompt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiConversationsTableCompanion.insert(
                uuid: uuid,
                title: title,
                profileId: profileId,
                systemPrompt: systemPrompt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $AiConversationsTableTable,
                    AiConversationsTableData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AiConversationsTableTable,
                    AiConversationsTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiConversationsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiConversationsTableTable,
      AiConversationsTableData,
      $$AiConversationsTableTableFilterComposer,
      $$AiConversationsTableTableOrderingComposer,
      $$AiConversationsTableTableAnnotationComposer,
      $$AiConversationsTableTableCreateCompanionBuilder,
      $$AiConversationsTableTableUpdateCompanionBuilder,
      (
        AiConversationsTableData,
        BaseReferences<
          _$AppDatabase,
          $AiConversationsTableTable,
          AiConversationsTableData
        >,
      ),
      AiConversationsTableData,
      PrefetchHooks Function()
    >;
typedef $$AiMessagesTableTableCreateCompanionBuilder =
    AiMessagesTableCompanion Function({
      required String uuid,
      required String conversationUuid,
      required String role,
      Value<String> content,
      Value<String?> toolCallsJson,
      Value<String?> toolCallId,
      Value<String?> toolName,
      required int createdAt,
      required int updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });
typedef $$AiMessagesTableTableUpdateCompanionBuilder =
    AiMessagesTableCompanion Function({
      Value<String> uuid,
      Value<String> conversationUuid,
      Value<String> role,
      Value<String> content,
      Value<String?> toolCallsJson,
      Value<String?> toolCallId,
      Value<String?> toolName,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<bool> isDeleted,
      Value<int> rowid,
    });

class $$AiMessagesTableTableFilterComposer
    extends Composer<_$AppDatabase, $AiMessagesTableTable> {
  $$AiMessagesTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conversationUuid => $composableBuilder(
    column: $table.conversationUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toolCallsJson => $composableBuilder(
    column: $table.toolCallsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toolCallId => $composableBuilder(
    column: $table.toolCallId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toolName => $composableBuilder(
    column: $table.toolName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiMessagesTableTableOrderingComposer
    extends Composer<_$AppDatabase, $AiMessagesTableTable> {
  $$AiMessagesTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conversationUuid => $composableBuilder(
    column: $table.conversationUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toolCallsJson => $composableBuilder(
    column: $table.toolCallsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toolCallId => $composableBuilder(
    column: $table.toolCallId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toolName => $composableBuilder(
    column: $table.toolName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiMessagesTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiMessagesTableTable> {
  $$AiMessagesTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get conversationUuid => $composableBuilder(
    column: $table.conversationUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get toolCallsJson => $composableBuilder(
    column: $table.toolCallsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get toolCallId => $composableBuilder(
    column: $table.toolCallId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get toolName =>
      $composableBuilder(column: $table.toolName, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);
}

class $$AiMessagesTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiMessagesTableTable,
          AiMessagesTableData,
          $$AiMessagesTableTableFilterComposer,
          $$AiMessagesTableTableOrderingComposer,
          $$AiMessagesTableTableAnnotationComposer,
          $$AiMessagesTableTableCreateCompanionBuilder,
          $$AiMessagesTableTableUpdateCompanionBuilder,
          (
            AiMessagesTableData,
            BaseReferences<
              _$AppDatabase,
              $AiMessagesTableTable,
              AiMessagesTableData
            >,
          ),
          AiMessagesTableData,
          PrefetchHooks Function()
        > {
  $$AiMessagesTableTableTableManager(
    _$AppDatabase db,
    $AiMessagesTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiMessagesTableTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiMessagesTableTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiMessagesTableTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> conversationUuid = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String?> toolCallsJson = const Value.absent(),
                Value<String?> toolCallId = const Value.absent(),
                Value<String?> toolName = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiMessagesTableCompanion(
                uuid: uuid,
                conversationUuid: conversationUuid,
                role: role,
                content: content,
                toolCallsJson: toolCallsJson,
                toolCallId: toolCallId,
                toolName: toolName,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required String conversationUuid,
                required String role,
                Value<String> content = const Value.absent(),
                Value<String?> toolCallsJson = const Value.absent(),
                Value<String?> toolCallId = const Value.absent(),
                Value<String?> toolName = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> isDeleted = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiMessagesTableCompanion.insert(
                uuid: uuid,
                conversationUuid: conversationUuid,
                role: role,
                content: content,
                toolCallsJson: toolCallsJson,
                toolCallId: toolCallId,
                toolName: toolName,
                createdAt: createdAt,
                updatedAt: updatedAt,
                isDeleted: isDeleted,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiMessagesTableTable, AiMessagesTableData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AiMessagesTableTable,
                    AiMessagesTableData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiMessagesTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiMessagesTableTable,
      AiMessagesTableData,
      $$AiMessagesTableTableFilterComposer,
      $$AiMessagesTableTableOrderingComposer,
      $$AiMessagesTableTableAnnotationComposer,
      $$AiMessagesTableTableCreateCompanionBuilder,
      $$AiMessagesTableTableUpdateCompanionBuilder,
      (
        AiMessagesTableData,
        BaseReferences<
          _$AppDatabase,
          $AiMessagesTableTable,
          AiMessagesTableData
        >,
      ),
      AiMessagesTableData,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$MediaSourcesTableTableTableManager get mediaSourcesTable =>
      $$MediaSourcesTableTableTableManager(_db, _db.mediaSourcesTable);
  $$MediaItemsTableTableTableManager get mediaItemsTable =>
      $$MediaItemsTableTableTableManager(_db, _db.mediaItemsTable);
  $$MediaChaptersTableTableTableManager get mediaChaptersTable =>
      $$MediaChaptersTableTableTableManager(_db, _db.mediaChaptersTable);
  $$ReadingProgressTableTableTableManager get readingProgressTable =>
      $$ReadingProgressTableTableTableManager(_db, _db.readingProgressTable);
  $$ChapterReadingProgressTableTableTableManager
  get chapterReadingProgressTable =>
      $$ChapterReadingProgressTableTableTableManager(
        _db,
        _db.chapterReadingProgressTable,
      );
  $$BookmarksTableTableTableManager get bookmarksTable =>
      $$BookmarksTableTableTableManager(_db, _db.bookmarksTable);
  $$AppPreferencesTableTableTableManager get appPreferencesTable =>
      $$AppPreferencesTableTableTableManager(_db, _db.appPreferencesTable);
  $$BookCollectionsTableTableTableManager get bookCollectionsTable =>
      $$BookCollectionsTableTableTableManager(_db, _db.bookCollectionsTable);
  $$BookCollectionItemsTableTableTableManager get bookCollectionItemsTable =>
      $$BookCollectionItemsTableTableTableManager(
        _db,
        _db.bookCollectionItemsTable,
      );
  $$OnlineSourcesTableTableTableManager get onlineSourcesTable =>
      $$OnlineSourcesTableTableTableManager(_db, _db.onlineSourcesTable);
  $$OnlineReadingProgressTableTableTableManager
  get onlineReadingProgressTable =>
      $$OnlineReadingProgressTableTableTableManager(
        _db,
        _db.onlineReadingProgressTable,
      );
  $$OnlineFavoritesTableTableTableManager get onlineFavoritesTable =>
      $$OnlineFavoritesTableTableTableManager(_db, _db.onlineFavoritesTable);
  $$MediaTagsTableTableTableManager get mediaTagsTable =>
      $$MediaTagsTableTableTableManager(_db, _db.mediaTagsTable);
  $$SmartViewsTableTableTableManager get smartViewsTable =>
      $$SmartViewsTableTableTableManager(_db, _db.smartViewsTable);
  $$ReadingActivityLogsTableTableTableManager get readingActivityLogsTable =>
      $$ReadingActivityLogsTableTableTableManager(
        _db,
        _db.readingActivityLogsTable,
      );
  $$AiConversationsTableTableTableManager get aiConversationsTable =>
      $$AiConversationsTableTableTableManager(_db, _db.aiConversationsTable);
  $$AiMessagesTableTableTableManager get aiMessagesTable =>
      $$AiMessagesTableTableTableManager(_db, _db.aiMessagesTable);
}
