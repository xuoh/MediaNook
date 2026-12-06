import 'dart:convert';

import 'media_enums.dart';
import 'media_item.dart';

/// User-defined colored tag shared across all four media libraries.
class MediaTag {
  const MediaTag({
    required this.uuid,
    required this.name,
    this.colorHex = '#3B82F6',
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String name;
  final String colorHex;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}

/// Curated Sky-Glass accent swatches offered when creating or coloring tags.
const List<String> kDefaultTagColorPalette = <String>[
  '#3B82F6', // Royal Blue
  '#8B5CF6', // Violet
  '#EC4899', // Rose
  '#F59E0B', // Amber
  '#10B981', // Emerald
  '#06B6D4', // Cyan
  '#EF4444', // Coral Red
  '#6366F1', // Indigo
];

/// Declarative filter criteria evaluated dynamically against library items
/// for Smart Collections / Smart Views.
class SmartViewRule {
  const SmartViewRule({
    this.mediaType,
    this.shelfStatuses = const <ShelfStatus>{},
    this.requiredTags = const <String>[],
    this.authorContains = '',
    this.seriesOrTitleContains = '',
    this.sourceUuid,
    this.yearFrom,
    this.yearTo,
    this.minUserRating = 0,
    this.audioCategory,
  });

  final MediaType? mediaType;
  final Set<ShelfStatus> shelfStatuses;
  final List<String> requiredTags;
  final String authorContains;
  final String seriesOrTitleContains;
  final String? sourceUuid;
  final int? yearFrom;
  final int? yearTo;
  final int minUserRating;
  final AudioCategory? audioCategory;

  bool get isEmpty =>
      mediaType == null &&
      shelfStatuses.isEmpty &&
      requiredTags.isEmpty &&
      authorContains.trim().isEmpty &&
      seriesOrTitleContains.trim().isEmpty &&
      (sourceUuid == null || sourceUuid!.trim().isEmpty) &&
      yearFrom == null &&
      yearTo == null &&
      minUserRating <= 0 &&
      (audioCategory == null || audioCategory == AudioCategory.auto);

  bool matches(MediaItemWithProgress entry) {
    final item = entry.item;
    if (mediaType != null && item.mediaType != mediaType) {
      return false;
    }
    if (shelfStatuses.isNotEmpty) {
      final status = resolveEffectiveShelfStatus(entry);
      if (!shelfStatuses.contains(status)) return false;
    }
    if (requiredTags.isNotEmpty) {
      final itemTagSet = item.tags.map((t) => t.toLowerCase()).toSet();
      for (final req in requiredTags) {
        if (!itemTagSet.contains(req.trim().toLowerCase())) {
          return false;
        }
      }
    }
    final authorQuery = authorContains.trim().toLowerCase();
    if (authorQuery.isNotEmpty) {
      final author = (item.author ?? '').toLowerCase();
      if (!author.contains(authorQuery)) return false;
    }
    final titleQuery = seriesOrTitleContains.trim().toLowerCase();
    if (titleQuery.isNotEmpty) {
      final hay = [
        item.title,
        item.originalTitle ?? '',
        item.relativePath,
      ].join(' ').toLowerCase();
      if (!hay.contains(titleQuery)) return false;
    }
    if (sourceUuid != null &&
        sourceUuid!.trim().isNotEmpty &&
        item.sourceUuid != sourceUuid!.trim()) {
      return false;
    }
    if (yearFrom != null) {
      if (item.year == null || item.year! < yearFrom!) return false;
    }
    if (yearTo != null) {
      if (item.year == null || item.year! > yearTo!) return false;
    }
    if (minUserRating > 0 && item.userRating < minUserRating) {
      return false;
    }
    if (audioCategory != null &&
        audioCategory != AudioCategory.auto &&
        item.mediaType == MediaType.audio) {
      if (resolveEffectiveAudioCategory(item) != audioCategory) {
        return false;
      }
    }
    return true;
  }

  Map<String, dynamic> toJson() => {
        if (mediaType != null) 'mediaType': mediaType!.value,
        if (shelfStatuses.isNotEmpty)
          'shelfStatuses': shelfStatuses.map((s) => s.value).toList(),
        if (requiredTags.isNotEmpty) 'requiredTags': requiredTags,
        if (authorContains.trim().isNotEmpty)
          'authorContains': authorContains.trim(),
        if (seriesOrTitleContains.trim().isNotEmpty)
          'seriesOrTitleContains': seriesOrTitleContains.trim(),
        if (sourceUuid != null && sourceUuid!.trim().isNotEmpty)
          'sourceUuid': sourceUuid!.trim(),
        if (yearFrom != null) 'yearFrom': yearFrom,
        if (yearTo != null) 'yearTo': yearTo,
        if (minUserRating > 0) 'minUserRating': minUserRating,
        if (audioCategory != null && audioCategory != AudioCategory.auto)
          'audioCategory': audioCategory!.value,
      };

  String encodeJson() => jsonEncode(toJson());

  factory SmartViewRule.fromJson(Map<String, dynamic> json) {
    final rawStatuses = json['shelfStatuses'];
    final statuses = <ShelfStatus>{};
    if (rawStatuses is List) {
      for (final s in rawStatuses) {
        statuses.add(ShelfStatus.fromValue(s?.toString()));
      }
    }
    final rawTags = json['requiredTags'];
    final tags = <String>[];
    if (rawTags is List) {
      for (final t in rawTags) {
        final clean = t?.toString().trim() ?? '';
        if (clean.isNotEmpty) tags.add(clean);
      }
    }
    final rawType = json['mediaType'] as String?;
    final rawAudio = json['audioCategory'] as String?;
    return SmartViewRule(
      mediaType: (rawType != null && rawType.isNotEmpty)
          ? MediaType.fromValue(rawType)
          : null,
      shelfStatuses: statuses,
      requiredTags: tags,
      authorContains: json['authorContains'] as String? ?? '',
      seriesOrTitleContains: json['seriesOrTitleContains'] as String? ?? '',
      sourceUuid: json['sourceUuid'] as String?,
      yearFrom: (json['yearFrom'] as num?)?.toInt(),
      yearTo: (json['yearTo'] as num?)?.toInt(),
      minUserRating: ((json['minUserRating'] as num?)?.toInt() ?? 0).clamp(0, 5),
      audioCategory: (rawAudio != null && rawAudio.isNotEmpty)
          ? AudioCategory.fromValue(rawAudio)
          : null,
    );
  }

  static SmartViewRule decodeJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return SmartViewRule.fromJson(decoded);
      }
    } catch (_) {}
    return const SmartViewRule();
  }
}

/// Named dynamic collection powered by [SmartViewRule].
class SmartView {
  const SmartView({
    required this.uuid,
    required this.name,
    required this.rule,
    this.mediaType,
    this.colorHex = '#3B82F6',
    this.sortOrder = 0,
    this.isBuiltIn = false,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String name;
  final SmartViewRule rule;
  final MediaType? mediaType;
  final String colorHex;
  final int sortOrder;
  final bool isBuiltIn;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  static const String builtInInProgressId = '__builtin_in_progress__';
  static const String builtInCompletedId = '__builtin_completed__';
  static const String builtInTopRatedId = '__builtin_top_rated__';
  static const String builtInOnHoldId = '__builtin_on_hold__';
  static const String builtInUnreadId = '__builtin_unread__';

  /// Built-in cross-media smart presets available out of the box.
  static List<SmartView> builtIns({
    required String unreadLabel,
    required String inProgressLabel,
    required String completedLabel,
    required String onHoldLabel,
    required String topRatedLabel,
  }) {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return [
      SmartView(
        uuid: builtInInProgressId,
        name: inProgressLabel,
        rule: const SmartViewRule(shelfStatuses: {ShelfStatus.reading}),
        colorHex: '#3B82F6',
        sortOrder: -50,
        isBuiltIn: true,
        createdAt: epoch,
        updatedAt: epoch,
      ),
      SmartView(
        uuid: builtInUnreadId,
        name: unreadLabel,
        rule: const SmartViewRule(shelfStatuses: {ShelfStatus.unread}),
        colorHex: '#06B6D4',
        sortOrder: -40,
        isBuiltIn: true,
        createdAt: epoch,
        updatedAt: epoch,
      ),
      SmartView(
        uuid: builtInCompletedId,
        name: completedLabel,
        rule: const SmartViewRule(shelfStatuses: {ShelfStatus.completed}),
        colorHex: '#10B981',
        sortOrder: -30,
        isBuiltIn: true,
        createdAt: epoch,
        updatedAt: epoch,
      ),
      SmartView(
        uuid: builtInOnHoldId,
        name: onHoldLabel,
        rule: const SmartViewRule(shelfStatuses: {ShelfStatus.onHold}),
        colorHex: '#F59E0B',
        sortOrder: -20,
        isBuiltIn: true,
        createdAt: epoch,
        updatedAt: epoch,
      ),
      SmartView(
        uuid: builtInTopRatedId,
        name: topRatedLabel,
        rule: const SmartViewRule(minUserRating: 4),
        colorHex: '#EC4899',
        sortOrder: -10,
        isBuiltIn: true,
        createdAt: epoch,
        updatedAt: epoch,
      ),
    ];
  }
}

/// Daily aggregated consumption activity log powering the Annual Report & heatmap.
class ReadingActivityEntry {
  const ReadingActivityEntry({
    required this.uuid,
    required this.dateKey,
    required this.mediaType,
    this.durationSec = 0,
    this.unitsCompleted = 0,
    this.charactersRead = 0,
    this.worksCompleted = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String uuid;

  /// Local calendar date formatted as `YYYY-MM-DD`.
  final String dateKey;
  final MediaType mediaType;
  final int durationSec;
  final int unitsCompleted;
  final int charactersRead;
  final int worksCompleted;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Persistent AI conversation header stored in SQLite (Schema v14).
class AiConversationRecord {
  const AiConversationRecord({
    required this.uuid,
    required this.title,
    this.profileId = '',
    this.systemPrompt = '',
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String title;
  final String profileId;
  final String systemPrompt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}

/// Persistent AI chat message (user / assistant / tool) stored in SQLite.
class AiMessageRecord {
  const AiMessageRecord({
    required this.uuid,
    required this.conversationUuid,
    required this.role,
    required this.content,
    this.toolCallsJson,
    this.toolCallId,
    this.toolName,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String uuid;
  final String conversationUuid;
  final String role;
  final String content;
  final String? toolCallsJson;
  final String? toolCallId;
  final String? toolName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
}

/// Formats a [DateTime] into a local `YYYY-MM-DD` date key.
String formatActivityDateKey(DateTime dt) {
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
