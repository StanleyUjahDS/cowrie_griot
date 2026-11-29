import 'package:flutter/material.dart';
import '../../../core/network/api_config.dart';

class StoryStyle {
  final String key;
  final Color background;
  final Color foreground;

  const StoryStyle(this.key, this.background, this.foreground);

  static const values = <StoryStyle>[
    StoryStyle('midnight', Color(0xFF171A2B), Colors.white),
    StoryStyle('sunset', Color(0xFF8E3B5A), Colors.white),
    StoryStyle('ocean', Color(0xFF0A6174), Colors.white),
    StoryStyle('forest', Color(0xFF285943), Colors.white),
    StoryStyle('violet', Color(0xFF5D3A8E), Colors.white),
    // Saturated enough to remain visible on dark Tale/status cards.
    StoryStyle('gold', Color(0xFFB87900), Colors.white),
  ];

  /// Resolve the named style through the active app theme. The style key is
  /// persisted for compatibility, but the actual colours follow light/dark
  /// mode and the user's current colour scheme.
  static StoryStyle forTheme(BuildContext context, String? key) {
    return forColors(Theme.of(context).colorScheme, key);
  }

  static StoryStyle forColors(ColorScheme colors, String? key) {
    final palette = <String, StoryStyle>{
      'midnight': StoryStyle(
        'midnight',
        colors.surfaceContainerHighest,
        colors.onSurface,
      ),
      'sunset': StoryStyle(
        'sunset',
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      'ocean': StoryStyle(
        'ocean',
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      'forest': StoryStyle(
        'forest',
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      'violet': StoryStyle(
        'violet',
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      'gold': StoryStyle(
        'gold',
        colors.brightness == Brightness.dark
            ? const Color(0xFFB87900)
            : const Color(0xFFFFD166),
        colors.brightness == Brightness.dark
            ? Colors.white
            : const Color(0xFF4A3200),
      ),
    };
    if (key == 'random') {
      final index = DateTime.now().millisecond % palette.length;
      return palette.values.elementAt(index);
    }
    return palette[key] ?? palette['midnight']!;
  }

  static StoryStyle forKey(String? key) {
    if (key == 'random') {
      // The backend resolves random styles for future clients; this fallback
      // keeps older statuses attractive while they are being migrated.
      return values[0];
    }
    return values.firstWhere(
      (style) => style.key == key,
      orElse: () => values.first,
    );
  }
}

class Story {
  static const maxTextLength = 280;
  static const maxCaptionLength = 120;
  final String id;
  final String userId;
  final String displayName;
  final String? username;
  final String? avatarUrl;
  final String? text;
  final String? mediaUrl;
  final String? contentType;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool viewed;
  final bool isOwn;
  final String styleKey;
  final String scope;

  const Story({
    required this.id,
    required this.userId,
    required this.displayName,
    this.username,
    this.avatarUrl,
    this.text,
    this.mediaUrl,
    this.contentType,
    required this.createdAt,
    required this.expiresAt,
    this.viewed = false,
    this.isOwn = false,
    this.styleKey = 'midnight',
    this.scope = 'friends',
  });

  Story copyWith({bool? viewed}) => Story(
    id: id,
    userId: userId,
    displayName: displayName,
    username: username,
    avatarUrl: avatarUrl,
    text: text,
    mediaUrl: mediaUrl,
    contentType: contentType,
    createdAt: createdAt,
    expiresAt: expiresAt,
    viewed: viewed ?? this.viewed,
    isOwn: isOwn,
    styleKey: styleKey,
    scope: scope,
  );

  factory Story.fromJson(Map<String, dynamic> json, {String? fallbackScope}) {
    final author = json['author'] is Map
        ? Map<String, dynamic>.from(json['author'] as Map)
        : json['user'] is Map
        ? Map<String, dynamic>.from(json['user'] as Map)
        : json['profile'] is Map
        ? Map<String, dynamic>.from(json['profile'] as Map)
        : <String, dynamic>{};
    final media = json['media'] is Map
        ? Map<String, dynamic>.from(json['media'] as Map)
        : <String, dynamic>{};
    final mediaId =
        json['mediaId']?.toString() ??
        json['media_id']?.toString() ??
        media['id']?.toString();
    final mediaUrl = _resolveUrl(
      _firstNonEmpty([
        json['mediaUrl'],
        json['media_url'],
        media['url'],
        media['mediaUrl'],
        media['media_url'],
        mediaId == null || mediaId.isEmpty || mediaId == 'null'
            ? null
            : '/api/media/$mediaId',
      ]),
    );
    final declaredType =
        json['contentType']?.toString() ??
        json['content_type']?.toString() ??
        json['mediaType']?.toString() ??
        json['media_type']?.toString() ??
        json['mimeType']?.toString() ??
        json['mime_type']?.toString() ??
        media['contentType']?.toString() ??
        media['content_type']?.toString() ??
        media['mimeType']?.toString() ??
        media['mime_type']?.toString();
    final contentType = declaredType == null || declaredType.isEmpty
        ? _inferContentType(mediaUrl)
        : declaredType;
    return Story(
      id: '${json['id']}',
      userId:
          '${json['userId'] ?? json['user_id'] ?? author['id'] ?? author['userId'] ?? author['user_id']}',
      displayName:
          '${json['displayName'] ?? json['display_name'] ?? author['displayName'] ?? author['display_name'] ?? author['name'] ?? 'Griot user'}',
      username: (json['username'] ?? author['username'])?.toString(),
      avatarUrl: _resolveUrl(
        json['avatarUrl']?.toString() ??
            json['avatar_url']?.toString() ??
            author['avatarUrl']?.toString() ??
            author['avatar_url']?.toString(),
      ),
      text: (json['text'] ?? json['text_content'])?.toString(),
      mediaUrl: mediaUrl,
      contentType: contentType,
      createdAt:
          _parseDate(json['createdAt'] ?? json['created_at']) ?? DateTime.now(),
      expiresAt:
          _parseDate(json['expiresAt'] ?? json['expires_at']) ??
          DateTime.now().add(const Duration(hours: 24)),
      viewed: json['viewed'] == true,
      isOwn:
          json['isOwn'] == true ||
          '${json['isOwn'] ?? json['is_own']}'.toLowerCase() == 'true',
      styleKey:
          json['styleKey']?.toString() ??
          json['style_key']?.toString() ??
          'midnight',
      scope: _normalizeScope(
        json['scope'] ??
            json['status_scope'] ??
            json['statusScope'] ??
            json['story_scope'] ??
            json['audience'] ??
            fallbackScope ??
            'friends',
      ),
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    return parsed?.toLocal();
  }

  static String? _inferContentType(String? mediaUrl) {
    if (mediaUrl == null || mediaUrl.isEmpty) return null;
    final path =
        Uri.tryParse(mediaUrl)?.path.toLowerCase() ?? mediaUrl.toLowerCase();
    if (RegExp(r'\.(mp4|mov|m4v|webm)(\?|$)').hasMatch(path)) {
      return 'video/mp4';
    }
    if (RegExp(r'\.(mp3|m4a|wav|aac|ogg)(\?|$)').hasMatch(path)) {
      return 'audio/mpeg';
    }
    if (RegExp(r'\.(jpg|jpeg|png|gif|webp)(\?|$)').hasMatch(path)) {
      return 'image/*';
    }
    return null;
  }

  static String _normalizeScope(dynamic value) {
    final normalized = value?.toString().trim().toLowerCase().replaceAll(
      '-',
      '_',
    );
    if (normalized == 'camp' ||
        normalized == 'camp_status' ||
        normalized == 'campstatus') {
      return 'camp';
    }
    return 'friends';
  }

  static String? _resolveUrl(String? value) {
    if (value == null || value.isEmpty) return null;
    final parsed = Uri.tryParse(value);
    if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
      return value;
    }
    final base = Uri.tryParse(ApiConfig.baseUrl);
    if (base == null || base.host.isEmpty) return value;
    final path = value.startsWith('/') ? value : '/$value';
    return '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}$path';
  }

  static String? _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim();
      if (text != null && text.isNotEmpty && text.toLowerCase() != 'null') {
        return text;
      }
    }
    return null;
  }
}

class StoryViewer {
  final String userId;
  final String displayName;
  final String? username;
  final String? avatarUrl;
  final int storyCount;
  final DateTime? lastViewedAt;
  final DateTime? viewedAt;

  const StoryViewer({
    required this.userId,
    required this.displayName,
    this.username,
    this.avatarUrl,
    this.storyCount = 0,
    this.lastViewedAt,
    this.viewedAt,
  });

  factory StoryViewer.fromJson(Map<String, dynamic> json) => StoryViewer(
    userId: '${json['userId'] ?? json['user_id']}',
    displayName:
        '${json['displayName'] ?? json['display_name'] ?? 'Griot user'}',
    username: json['username']?.toString(),
    avatarUrl: Story._resolveUrl(
      json['avatarUrl']?.toString() ?? json['avatar_url']?.toString(),
    ),
    storyCount: (json['storyCount'] ?? json['story_count'] ?? 0) as int,
    lastViewedAt: DateTime.tryParse(
      '${json['lastViewedAt'] ?? json['last_viewed_at']}',
    )?.toLocal(),
    viewedAt: DateTime.tryParse(
      '${json['viewedAt'] ?? json['viewed_at']}',
    )?.toLocal(),
  );
}
