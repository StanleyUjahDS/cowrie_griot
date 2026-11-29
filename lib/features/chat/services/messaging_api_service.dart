import 'package:griot_cowrie/core/network/api_client.dart';
import 'package:griot_cowrie/core/network/api_config.dart';
import 'package:griot_cowrie/core/network/api_exception.dart';
import '../models/chat_message.dart';
import '../models/chat_user.dart';
import '../models/conversation_model.dart';
import '../models/message_request.dart';
import '../models/space_model.dart';
import '../../users/models/user_model.dart';

class MessagingApiService {
  final ApiClient _apiClient;

  MessagingApiService({required ApiClient apiClient}) : _apiClient = apiClient;

  Future<List<Map<String, dynamic>>> getActivityEvents({
    int limit = 30,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.notificationActivity(limit: limit, offset: offset),
    );
    final data = _getData(response);
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  // ==========================================================
  // CONVERSATIONS
  // ==========================================================

  Future<List<Conversation>> getConversations() async {
    final response = await _apiClient.get(ApiConfig.messagingConversations);
    final data = _getData(response);
    if (data is List) {
      return data
          .map((c) => Conversation.fromJson(Map<String, dynamic>.from(c)))
          .toList();
    }
    return [];
  }

  Future<Conversation> findDirectConversation(String otherUserId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingDirectFind(otherUserId),
    );
    final data = _getData(response);
    return Conversation.fromJson(Map<String, dynamic>.from(data));
  }

  Future<Conversation> getConversationDetails(String conversationId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingDirectById(conversationId),
    );
    final data = _getData(response);
    return Conversation.fromJson(Map<String, dynamic>.from(data));
  }

  Future<Conversation> getConversation(String conversationId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingDirectById(conversationId),
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<Map<String, dynamic>> getConversationNotificationSettings(
    String conversationId,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingConversationNotifications(conversationId),
      forceRefresh: true,
    );
    return Map<String, dynamic>.from(_getData(response) as Map);
  }

  Future<Map<String, dynamic>> updateConversationNotificationSettings(
    String conversationId, {
    required bool muted,
    DateTime? mutedUntil,
  }) async {
    final response = await _apiClient.patch(
      ApiConfig.messagingConversationNotifications(conversationId),
      body: {
        'muted': muted,
        'mutedUntil': mutedUntil?.toUtc().toIso8601String(),
      },
    );
    return Map<String, dynamic>.from(_getData(response) as Map);
  }

  Future<ChatUser> getOtherDirectUser(String conversationId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingDirectOtherUser(conversationId),
    );
    return ChatUser.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<List<Conversation>> getGroups() async {
    final response = await _apiClient.get(ApiConfig.messagingGroups);
    return _conversationList(_getData(response), fallbackType: 'group');
  }

  Future<Map<String, dynamic>> getActiveCampfires({
    int limit = 20,
    int offset = 0,
    String region = 'GLOBAL',
    bool forceRefresh = false,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampfires(
        limit: limit,
        offset: offset,
        region: region,
      ),
      forceRefresh: forceRefresh,
    );
    var data = _getData(response);
    for (var depth = 0; depth < 3 && data is Map; depth++) {
      final map = Map<String, dynamic>.from(data);
      if (map['items'] is List ||
          map['spaces'] is List ||
          map['campfires'] is List) {
        return {
          ...map,
          'items': map['items'] ?? map['spaces'] ?? map['campfires'],
        };
      }
      data = map['data'];
    }
    if (data is List) return {'items': data, 'hasMore': false};
    if (response is Map && response['items'] is List) {
      return Map<String, dynamic>.from(response);
    }
    return {'items': <dynamic>[], 'hasMore': false};
  }

  Future<Map<String, dynamic>> getUpcomingCampfires({
    int limit = 10,
    int offset = 0,
    String region = 'GLOBAL',
    bool forceRefresh = false,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampfiresUpcoming(
        limit: limit,
        offset: offset,
        region: region,
      ),
      forceRefresh: forceRefresh,
    );
    var data = _getData(response);
    for (var depth = 0; depth < 3 && data is Map; depth++) {
      final map = Map<String, dynamic>.from(data);
      if (map['items'] is List ||
          map['spaces'] is List ||
          map['campfires'] is List) {
        return {
          ...map,
          'items': map['items'] ?? map['spaces'] ?? map['campfires'],
        };
      }
      data = map['data'];
    }
    if (data is List) return {'items': data, 'hasMore': false};
    return {'items': <dynamic>[], 'hasMore': false};
  }

  Future<Map<String, dynamic>> getCampProfile(String userId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampProfile(userId),
      forceRefresh: true,
    );
    final data = _getData(response);
    if (data is List) {
      return {'items': List<dynamic>.from(data)};
    }
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      // Accept the response names used by the public feed across deployments.
      final items = map['items'] ?? map['tales'] ?? map['results'];
      if (items is List && !map.containsKey('items')) {
        map['items'] = items;
      }
      return map;
    }
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getCampProfileTales(
    String userId, {
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      '${ApiConfig.messagingCampProfileTales(userId)}?limit=$limit&offset=$offset',
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getCampProfileCampfires(
    String userId, {
    String status = 'all',
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampProfileCampfires(
        userId,
        status: status,
        limit: limit,
        offset: offset,
      ),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getCampfireRecordings({
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampfireRecordings(limit: limit, offset: offset),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<List<dynamic>> getCampfireRecordingComments(String recordingId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampfireRecordingComments(recordingId),
      forceRefresh: true,
    );
    final data = _getData(response);
    if (data is Map && data['items'] is List) {
      return List<dynamic>.from(data['items']);
    }
    return const <dynamic>[];
  }

  Future<Map<String, dynamic>> addCampfireRecordingComment({
    required String recordingId,
    required String content,
    String? parentCommentId,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingCampfireRecordingComments(recordingId),
      body: {
        'content': content,
        ...?parentCommentId == null
            ? null
            : {'parentCommentId': parentCommentId},
      },
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<void> deleteCampfireRecordingComment({
    required String recordingId,
    required String commentId,
  }) async {
    await _apiClient.delete(
      ApiConfig.messagingCampfireRecordingComment(recordingId, commentId),
    );
  }

  Future<Map<String, dynamic>> getCampProfileActivity(
    String userId, {
    String filter = 'all',
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampProfileActivity(
        userId,
        filter: filter,
        limit: limit,
        offset: offset,
      ),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> searchCampside(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      Uri.parse(ApiConfig.messagingCampProfileSearch)
          .replace(
            queryParameters: {
              'q': query,
              'limit': '$limit',
              'offset': '$offset',
            },
          )
          .toString(),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getSuggestedCampProfiles({
    int limit = 12,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampProfileSuggestions(limit: limit, offset: offset),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<void> followCampProfile(String userId) async {
    await _apiClient.post(ApiConfig.messagingCampProfileFollow(userId));
  }

  Future<void> unfollowCampProfile(String userId) async {
    await _apiClient.delete(ApiConfig.messagingCampProfileFollow(userId));
  }

  Future<bool> getAuthorTaleNotifications(String userId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingAuthorTaleNotifications(userId),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map && data['enabled'] == true;
  }

  Future<void> enableAuthorTaleNotifications(String userId) async {
    await _apiClient.post(ApiConfig.messagingAuthorTaleNotifications(userId));
  }

  Future<void> disableAuthorTaleNotifications(String userId) async {
    await _apiClient.delete(ApiConfig.messagingAuthorTaleNotifications(userId));
  }

  Future<Map<String, dynamic>> updateCampProfile({
    String? bio,
    String? bannerMediaId,
  }) async {
    final response = await _apiClient.patch(
      ApiConfig.messagingCampProfileMe,
      body: {
        ...?bio == null ? null : {'bio': bio},
        ...?bannerMediaId == null ? null : {'bannerMediaId': bannerMediaId},
      },
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getCampProfileFollowers(String userId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampProfileFollowers(userId),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getCampProfileFollowing(String userId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampProfileFollowing(userId),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> giveCampProfileKudos(String userId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingCampProfileKudos(userId),
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<void> saveCampContent({
    required String targetType,
    required String targetId,
  }) async {
    await _apiClient.post(
      ApiConfig.messagingCampProfileSaves,
      body: {'targetType': targetType, 'targetId': targetId},
    );
  }

  Future<void> unsaveCampContent({
    required String targetType,
    required String targetId,
  }) async {
    await _apiClient.delete(
      ApiConfig.messagingCampProfileSaves,
      body: {'targetType': targetType, 'targetId': targetId},
    );
  }

  Future<List<Map<String, dynamic>>> getTaleBookmarks() async {
    final response = await _apiClient.get(
      ApiConfig.messagingTaleBookmarks,
      forceRefresh: true,
    );
    final data = _getData(response);
    if (data is Map && data['items'] is List) {
      return (data['items'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return const [];
  }

  Future<void> bookmarkTale(String taleId) async {
    await _apiClient.post(ApiConfig.messagingTaleBookmark(taleId));
  }

  Future<void> removeTaleBookmark(String taleId) async {
    await _apiClient.delete(ApiConfig.messagingTaleBookmark(taleId));
  }

  Future<List<Map<String, dynamic>>> getTaleInteractionActors(
    String taleId,
    String kind,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingTaleInteractions(taleId, kind),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is List
        ? data
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : const [];
  }

  Future<Map<String, dynamic>> getTales({
    String feed = 'public',
    String? category,
    String? cursor,
    int limit = 20,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingTalesFeed(
        feed: feed,
        category: category,
        cursor: cursor,
        limit: limit,
      ),
      forceRefresh: true,
    );
    final data = _getData(response);
    if (data is List) {
      return {'items': List<dynamic>.from(data)};
    }
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      List<dynamic>? findItems(dynamic value, {int depth = 0}) {
        if (value is List) return List<dynamic>.from(value);
        if (value is! Map || depth > 4) return null;
        for (final key in const [
          'items',
          'tales',
          'results',
          'parts',
          'rows',
          'records',
        ]) {
          final found = findItems(value[key], depth: depth + 1);
          if (found != null) return found;
        }
        return findItems(value['data'], depth: depth + 1);
      }

      final items = findItems(map);
      if (items != null) map['items'] = items;
      // A few API versions return a single Tale under `tale`/`result`.
      if (map['items'] is! List) {
        final single = map['tale'] ?? map['result'];
        if (single is Map) map['items'] = [single];
      }
      return map;
    }
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> publishTale({
    required String category,
    required String content,
    String visibility = 'public',
    String? threadId,
    String? mediaUrl,
    String? mediaType,
    List<String>? mediaUrls,
    String? linkUrl,
    String? linkTitle,
    String? linkDescription,
    String? linkThumbnailUrl,
    String? retellOfTaleId,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingTales,
      body: {
        'category': category,
        'content': content,
        'visibility': visibility,
        ...?(threadId == null ? null : {'threadId': threadId}),
        ...?(mediaUrl == null ? null : {'mediaUrl': mediaUrl}),
        ...?(mediaType == null ? null : {'mediaType': mediaType}),
        ...?(mediaUrls == null ? null : {'mediaUrls': mediaUrls}),
        ...?(linkUrl == null ? null : {'linkUrl': linkUrl}),
        ...?(linkTitle == null ? null : {'linkTitle': linkTitle}),
        ...?(linkDescription == null
            ? null
            : {'linkDescription': linkDescription}),
        ...?(linkThumbnailUrl == null
            ? null
            : {'linkThumbnailUrl': linkThumbnailUrl}),
        ...?(retellOfTaleId == null
            ? null
            : {'retellOfTaleId': retellOfTaleId}),
      },
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getTaleThread(String taleId) async {
    final response = await _apiClient.get(
      '${ApiConfig.messagingTales}/$taleId/thread',
      forceRefresh: true,
    );
    final data = _getData(response);
    // Some deployments return the parts array directly while newer ones wrap
    // it in `{items: [...]}` (occasionally under `data`/`thread`). Keep the
    // reader contract stable so the dedicated Tale view never loses linked
    // parts simply because the response envelope differs.
    if (data is List) {
      return <String, dynamic>{'items': data};
    }
    if (data is! Map) return <String, dynamic>{};
    final map = Map<String, dynamic>.from(data);
    // Older deployments wrap the thread in `data` or `thread`; normalise it
    // here so every reader receives the same `{items: [...]}` contract.
    final nested = map['thread'] ?? map['data'];
    if (nested is Map) {
      final nestedMap = Map<String, dynamic>.from(nested);
      if (nestedMap['items'] is List || nestedMap['parts'] is List) {
        return {...map, 'items': nestedMap['items'] ?? nestedMap['parts']};
      }
    }
    if (map['items'] is List) return map;
    if (map['parts'] is List) return {...map, 'items': map['parts']};
    return map;
  }

  Future<Map<String, dynamic>> getTale(String taleId) async {
    Map<String, dynamic> unwrapTale(dynamic value) {
      if (value is! Map) return <String, dynamic>{};
      final map = Map<String, dynamic>.from(value);
      // Keep this tolerant of both the current API envelope and older
      // deployments that wrapped a public Tale under data/tale/result/item.
      if (map['id'] != null ||
          map['content'] != null ||
          map['author'] != null) {
        return map;
      }
      for (final key in const ['tale', 'result', 'item', 'data']) {
        final nested = unwrapTale(map[key]);
        if (nested.isNotEmpty) return nested;
      }
      return map;
    }

    dynamic response;
    try {
      response = await _apiClient.get(
        ApiConfig.messagingTale(taleId),
        forceRefresh: true,
      );
      final authenticatedData = _getData(response);
      if (authenticatedData is Map && authenticatedData.isNotEmpty) {
        final map = unwrapTale(authenticatedData);
        if (map.isNotEmpty) return map;
      }
    } catch (_) {
      // Fall through to the public endpoint. Shared Tale links and public
      // feed items must remain readable even when the authenticated endpoint
      // rejects an expired session or a following-only visibility check.
    }
    response = await _apiClient.get(
      ApiConfig.publicTale(taleId),
      forceRefresh: true,
    );
    final data = _getData(response);
    return unwrapTale(data);
  }

  Future<void> deleteTale(String taleId) async {
    final response = await _apiClient.delete(ApiConfig.messagingTale(taleId));
    _checkSuccess(response);
  }

  Future<void> markTaleViewed(String taleId) async {
    await _apiClient.post(ApiConfig.messagingTaleView(taleId));
  }

  Future<Map<String, dynamic>> voteOnTale(
    String taleId, {
    required String? vote,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingTaleVote(taleId),
      body: {'vote': vote ?? 'remove'},
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> boostTale(
    String taleId, {
    int durationHours = 24,
    Map<String, dynamic>? targeting,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingTaleBoost(taleId),
      body: {
        'durationHours': durationHours,
        ...?targeting == null
            ? null
            : <String, dynamic>{'targeting': targeting},
      },
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getTaleComments(String taleId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingTaleComments(taleId),
      forceRefresh: true,
    );
    final data = _getData(response);
    final raw = data is Map ? data['items'] : data;
    return raw is List
        ? raw
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> createTaleComment(
    String taleId, {
    String? content,
    String? parentCommentId,
    String? mediaUrl,
    String? mediaType,
    String? linkUrl,
    String? linkTitle,
    String? linkThumbnailUrl,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingTaleComments(taleId),
      body: {
        if (content != null && content.trim().isNotEmpty) 'content': content,
        if (parentCommentId != null && parentCommentId.isNotEmpty)
          'parentCommentId': parentCommentId,
        if (mediaUrl != null && mediaUrl.isNotEmpty) 'mediaUrl': mediaUrl,
        if (mediaType != null && mediaType.isNotEmpty) 'mediaType': mediaType,
        if (linkUrl != null && linkUrl.isNotEmpty) 'linkUrl': linkUrl,
        if (linkTitle != null && linkTitle.isNotEmpty) 'linkTitle': linkTitle,
        if (linkThumbnailUrl != null && linkThumbnailUrl.isNotEmpty)
          'linkThumbnailUrl': linkThumbnailUrl,
      },
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<void> deleteTaleComment(String taleId, String commentId) async {
    await _apiClient.delete(ApiConfig.messagingTaleComment(taleId, commentId));
  }

  Future<Map<String, dynamic>> voteOnTaleComment(
    String taleId,
    String commentId, {
    String? vote,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingTaleCommentVote(taleId, commentId),
      body: {'vote': vote ?? 'remove'},
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> createCampfire({
    required String title,
    String? description,
    String mode = 'voice',
    String regionCode = 'GLOBAL',
    DateTime? scheduledAt,
    String? conversationId,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingCampfiresCreate,
      body: {
        'title': title,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'mode': mode,
        'regionCode': regionCode,
        if (conversationId != null && conversationId.trim().isNotEmpty)
          'conversationId': conversationId.trim(),
        if (scheduledAt != null)
          'scheduledAt': scheduledAt.toUtc().toIso8601String(),
      },
    );
    // Different deployed API revisions have returned the created Campfire as
    // the response data itself or under `campfire`/`space`. Normalize those
    // shapes here so the create screen always receives an id and schedule.
    dynamic data = _getData(response);
    for (var depth = 0; depth < 3 && data is Map; depth++) {
      final map = Map<String, dynamic>.from(data);
      final nested = map['campfire'] ?? map['space'] ?? map['item'];
      if (nested is Map) {
        data = nested;
        continue;
      }
      final nestedData = map['data'];
      if (nestedData is Map) {
        data = nestedData;
        continue;
      }
      return map;
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    throw StateError(
      'The Campfire was created but no Campfire data was returned.',
    );
  }

  Future<List<Map<String, dynamic>>> getConversationCampfires(
    String conversationId,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampfiresConversation(conversationId),
      forceRefresh: true,
    );
    final data = _getData(response);
    final raw = data is Map
        ? (data['items'] ?? data['spaces'] ?? data['campfires'])
        : data;
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<String?> joinCampfire(String id) async {
    try {
      final response = await _apiClient.post(
        ApiConfig.messagingCampfireJoin(id),
      );
      if (response is Map) {
        final data = response['data'];
        if (data is Map) {
          final resolved = data['spaceId'] ?? data['space_id'];
          final value = resolved?.toString().trim();
          if (value != null && value.isNotEmpty) return value;
        }
      }
      return id;
    } on ApiException catch (error) {
      // Creation may already insert the host as a participant. Treat that
      // duplicate membership response as success so the creator can still
      // enter the newly created Campfire across backend revisions.
      final message = error.message.toLowerCase();
      final alreadyJoined =
          message.contains('already joined') ||
          message.contains('already a participant') ||
          message.contains('already in');
      if (!alreadyJoined) rethrow;
      return id;
    }
  }

  Future<void> leaveCampfire(String id) async {
    await _apiClient.post(ApiConfig.messagingCampfireLeave(id));
  }

  Future<void> heartbeatCampfire(String id) async {
    await _apiClient.post(ApiConfig.messagingCampfireHeartbeat(id));
  }

  Future<List<SpaceParticipant>> getCampfireParticipants(String id) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampfireParticipants(id),
      forceRefresh: true,
    );
    final data = _getData(response);
    final raw = data is Map
        ? (data['items'] ?? data['participants'] ?? [])
        : data;
    return raw is List
        ? raw
              .whereType<Map>()
              .map(
                (item) =>
                    SpaceParticipant.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList()
        : <SpaceParticipant>[];
  }

  Future<List<Map<String, dynamic>>> getCampfireComments(String id) async {
    final response = await _apiClient.get(
      ApiConfig.messagingCampfireComments(id),
      forceRefresh: true,
    );
    final data = _getData(response);
    final raw = data is Map ? (data['items'] ?? data['comments'] ?? []) : data;
    return raw is List
        ? raw
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> createCampfireComment(
    String id,
    String content, {
    String? parentCommentId,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingCampfireComments(id),
      body: {
        'content': content,
        'parentCommentId': parentCommentId,
        'parent_comment_id': parentCommentId,
      },
    );
    final data = _getData(response);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<void> deleteCampfireComment(String id, String commentId) async {
    await _apiClient.delete(ApiConfig.messagingCampfireComment(id, commentId));
  }

  Future<void> requestCampfireSpeaker(String id, {bool raised = true}) async {
    await _apiClient.post(
      ApiConfig.messagingCampfireRequestSpeaker(id),
      body: {'raised': raised},
    );
  }

  Future<void> moderateCampfireParticipant({
    required String campfireId,
    required String userId,
    required String action,
  }) async {
    await _apiClient.patch(
      ApiConfig.messagingCampfireModerateParticipant(campfireId, userId),
      body: {'action': action},
    );
  }

  Future<void> endCampfire(String id) async {
    await _apiClient.post(ApiConfig.messagingCampfireEnd(id));
  }

  Future<void> addCampfireReminder(String id) async {
    await _apiClient.post(ApiConfig.messagingCampfireReminder(id));
  }

  Future<void> removeCampfireReminder(String id) async {
    await _apiClient.delete(ApiConfig.messagingCampfireReminder(id));
  }

  Future<Conversation> getGroup(String conversationId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingGroupById(conversationId),
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<Conversation> getGroupByUsername(String username) async {
    final response = await _apiClient.get(
      ApiConfig.messagingGroupByUsername(username),
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<void> joinPublicGroup(String conversationId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingGroupJoin(conversationId),
    );
    _checkSuccess(response);
  }

  Future<List<Map<String, dynamic>>> getGroupJoinRequests(
    String conversationId,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingGroupJoinRequests(conversationId),
      forceRefresh: true,
    );
    final data = _getData(response);
    return data is List
        ? data
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : const [];
  }

  Future<List<Conversation>> discoverGroups(
    String query, {
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingGroupsDiscover(query, page: page, limit: limit),
    );
    return _conversationList(_getData(response), fallbackType: 'group');
  }

  Future<Conversation> createGroup({
    required String name,
    List<String> memberIds = const [],
    String visibility = 'public',
    bool messagesLocked = false,
    String? username,
    String? description,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingGroups,
      body: {
        'name': name,
        'memberIds': memberIds,
        'member_ids': memberIds,
        'visibility': visibility,
        'messagesLocked': messagesLocked,
        'messages_locked': messagesLocked,
        if (username != null && username.trim().isNotEmpty)
          'username': username.trim().toLowerCase(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
      },
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<List<Conversation>> getChannels() async {
    final response = await _apiClient.get(ApiConfig.messagingChannelsMe);
    return _conversationList(_getData(response), fallbackType: 'channel');
  }

  Future<Conversation> getChannel(String conversationId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingChannelById(conversationId),
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<Conversation> getChannelByUsername(String username) async {
    final response = await _apiClient.get(
      '${ApiConfig.messagingChannels}/username/${Uri.encodeComponent(username)}',
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<List<Conversation>> discoverChannels(
    String query, {
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingChannelsDiscover(query, page: page, limit: limit),
    );
    return _conversationList(_getData(response), fallbackType: 'channel');
  }

  Future<Conversation> createChannel({
    required String name,
    required String username,
    String? description,
    String visibility = 'public',
    String? imageUrl,
    bool commentsLocked = false,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingChannels,
      body: {
        'name': name,
        'username': username,
        ...?description == null ? null : {'description': description},
        'visibility': visibility,
        ...?imageUrl == null ? null : {'imageUrl': imageUrl},
        'commentsLocked': commentsLocked,
      },
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<void> subscribeToChannel(String conversationId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingChannelSubscribe(conversationId),
    );
    _checkSuccess(response);
  }

  Future<void> unsubscribeFromChannel(String conversationId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingChannelSubscribe(conversationId),
    );
    _checkSuccess(response);
  }

  Future<void> addGroupMember(String conversationId, String userId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingGroupMembers(conversationId),
      body: {'memberId': userId},
    );
    _checkSuccess(response);
  }

  Future<void> removeGroupMember(String conversationId, String userId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingGroupMemberById(conversationId, userId),
    );
    _checkSuccess(response);
  }

  Future<void> updateGroupMemberRole(
    String conversationId,
    String userId,
    String role,
  ) async {
    final response = await _apiClient.patch(
      ApiConfig.messagingGroupMemberById(conversationId, userId),
      body: {'role': role},
    );
    _checkSuccess(response);
  }

  Future<void> leaveGroup(String conversationId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingGroupLeave(conversationId),
    );
    _checkSuccess(response);
  }

  Future<void> deleteGroup(String conversationId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingGroupDelete(conversationId),
    );
    _checkSuccess(response);
  }

  Future<void> deleteConversation(String conversationId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingConversationById(conversationId),
    );
    _checkSuccess(response);
  }

  Future<void> clearDirectMessages(String conversationId) async {
    final response = await _apiClient.delete(
      '${ApiConfig.messagingDirectById(conversationId)}/messages',
    );
    _checkSuccess(response);
  }

  Future<Conversation> updateGroup(
    String conversationId, {
    String? name,
    String? description,
    String? imageUrl,
    String? visibility,
    bool? messagesLocked,
    String? username,
  }) async {
    final response = await _apiClient.patch(
      ApiConfig.messagingGroupById(conversationId),
      body: {
        ...?name == null ? null : {'name': name},
        ...?description == null ? null : {'description': description},
        ...?imageUrl == null ? null : {'imageUrl': imageUrl},
        ...?visibility == null ? null : {'visibility': visibility},
        ...?messagesLocked == null ? null : {'messagesLocked': messagesLocked},
        ...?username == null
            ? null
            : {'username': username.trim().toLowerCase()},
      },
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<Conversation> updateChannel(
    String conversationId, {
    String? name,
    String? description,
    String? imageUrl,
    String? visibility,
    String? username,
    bool? commentsLocked,
  }) async {
    final response = await _apiClient.patch(
      ApiConfig.messagingChannelById(conversationId),
      body: {
        ...?name == null ? null : {'name': name},
        ...?description == null ? null : {'description': description},
        ...?imageUrl == null ? null : {'imageUrl': imageUrl},
        ...?visibility == null ? null : {'visibility': visibility},
        ...?username == null
            ? null
            : {'username': username.trim().toLowerCase()},
        ...?commentsLocked == null ? null : {'commentsLocked': commentsLocked},
      },
    );
    return Conversation.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<void> deleteChannel(String conversationId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingChannelById(conversationId),
    );
    _checkSuccess(response);
  }

  Future<void> addChannelAdmin(String conversationId, String userId) async {
    final response = await _apiClient.post(
      '${ApiConfig.messagingChannelById(conversationId)}/admins',
      body: {'memberId': userId},
    );
    _checkSuccess(response);
  }

  Future<void> removeChannelAdmin(String conversationId, String userId) async {
    final response = await _apiClient.delete(
      '${ApiConfig.messagingChannelById(conversationId)}/admins',
      body: {'memberId': userId},
    );
    _checkSuccess(response);
  }

  Future<void> removeChannelMember(
    String conversationId,
    String memberId,
  ) async {
    final response = await _apiClient.delete(
      '${ApiConfig.messagingChannelById(conversationId)}/members/$memberId',
    );
    _checkSuccess(response);
  }

  Future<List<ChatUser>> getConversationMembers(
    String conversationId, {
    bool isGroup = false,
  }) async {
    final url = isGroup
        ? ApiConfig.messagingGroupMembers(conversationId)
        : ApiConfig.messagingDirectMembers(conversationId);
    final response = await _apiClient.get(url);
    final data = _getData(response);
    if (data is List) {
      return data
          .map((c) => ChatUser.fromJson(Map<String, dynamic>.from(c)))
          .toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getGroupMembers(
    String conversationId,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingGroupMembers(conversationId),
    );
    final data = _getData(response);
    if (data is List) {
      return data.map((c) => Map<String, dynamic>.from(c)).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> getGroupMember(
    String conversationId,
    String userId,
  ) async {
    final response = await _apiClient.get(
      '${ApiConfig.messagingGroupMembers(conversationId)}/$userId',
    );
    return Map<String, dynamic>.from(_getData(response));
  }

  Future<List<Map<String, dynamic>>> getChannelMembers(
    String conversationId,
  ) async {
    final response = await _apiClient.get(
      '${ApiConfig.messagingChannelById(conversationId)}/members',
    );
    final data = _getData(response);
    if (data is List) {
      return data.map((c) => Map<String, dynamic>.from(c)).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> getChannelMember(
    String conversationId,
    String memberId,
  ) async {
    final response = await _apiClient.get(
      '${ApiConfig.messagingChannelById(conversationId)}/members/$memberId',
    );
    return Map<String, dynamic>.from(_getData(response));
  }

  // ==========================================================
  // MESSAGES
  // ==========================================================

  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String content,
    String messageType = 'text',
    String? replyToMessageId,
    String? mediaId,
    String? clientMessageId,
    Map<String, dynamic>? tipData,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingMessages,
      body: {
        'conversationId': conversationId,
        'conversation_id': conversationId,
        'content': content,
        'messageType': messageType,
        'message_type': messageType,
        if (clientMessageId != null) ...{
          'clientMessageId': clientMessageId,
          'client_message_id': clientMessageId,
        },
        if (replyToMessageId != null) ...{
          'replyToMessageId': replyToMessageId,
          'reply_to_message_id': replyToMessageId,
        },
        if (mediaId != null) ...{'mediaId': mediaId, 'media_id': mediaId},
        if (tipData != null) ...{'tipData': tipData, 'tip_data': tipData},
      },
    );
    final data = _getData(response);
    return ChatMessage.fromJson(Map<String, dynamic>.from(data));
  }

  Future<void> deleteMessage(String messageId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingMessageById(messageId),
      body: {'scope': 'everyone'},
    );
    _checkSuccess(response);
  }

  Future<ChatMessage> editMessage({
    required String messageId,
    required String content,
  }) async {
    final response = await _apiClient.patch(
      ApiConfig.messagingMessageById(messageId),
      body: {'content': content},
    );
    return ChatMessage.fromJson(Map<String, dynamic>.from(_getData(response)));
  }

  Future<void> deleteMessageForMe(String messageId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingMessageById(messageId),
      body: {'scope': 'me'},
    );
    _checkSuccess(response);
  }

  Future<void> pinMessage({
    required String conversationId,
    required String messageId,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingConversationMessagePin(conversationId, messageId),
    );
    _checkSuccess(response);
  }

  Future<List<Map<String, dynamic>>> getPinnedMessages(
    String conversationId,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingConversationPinned(conversationId),
    );
    final data = _getData(response);
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> unpinMessage({
    required String conversationId,
    required String messageId,
  }) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingConversationMessagePin(conversationId, messageId),
    );
    _checkSuccess(response);
  }

  Future<int> clearGroupMessages(String conversationId) async {
    final response = await _apiClient.delete(
      '${ApiConfig.messagingGroupById(conversationId)}/messages',
    );
    final data = Map<String, dynamic>.from(_getData(response));
    return (data['deletedCount'] as num?)?.toInt() ?? 0;
  }

  Future<List<ChatMessage>> getMessages(
    String conversationId, {
    int limit = 50,
    String? before,
  }) async {
    // Cap limit at 100 as per spec
    final effectiveLimit = limit.clamp(1, 100);

    final response = await _apiClient.get(
      '${ApiConfig.messagingMessages}/conversation/$conversationId?limit=$effectiveLimit${before != null ? '&before=$before' : ''}',
      forceRefresh: true,
    );
    final data = _getData(response);
    if (data is List) {
      return data
          .map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    return [];
  }

  // ==========================================================
  // RECEIPTS & REACTIONS
  // ==========================================================

  Future<void> markMessageReceipt(String messageId, String status) async {
    final response = await _apiClient.post(
      ApiConfig.messagingReceipts(messageId),
      body: {'status': status},
    );
    _checkSuccess(response);
  }

  Future<void> markConversationRead(String conversationId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingConversationRead(conversationId),
    );
    _checkSuccess(response);
  }

  Future<List<Map<String, dynamic>>> getMessageReceipts(
    String messageId,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingReceipts(messageId),
      forceRefresh: true,
    );
    final data = _getData(response);
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<void> toggleReaction(String messageId, String emoji) async {
    // Reference: POST /api/messaging/messages/:messageId/reactions { "reaction": "❤️" }
    final response = await _apiClient.post(
      ApiConfig.messagingReactions(messageId),
      body: {'reaction': emoji},
    );
    _checkSuccess(response);
  }

  Future<void> removeReaction(String messageId, String emoji) async {
    // Reference: DELETE /api/messaging/messages/:messageId/reactions { "reaction": "❤️" }
    final response = await _apiClient.delete(
      ApiConfig.messagingReactions(messageId),
      body: {'reaction': emoji},
    );
    _checkSuccess(response);
  }

  // ==========================================================
  // REQUESTS
  // ==========================================================

  Future<List<MessageRequest>> getReceivedRequests() async {
    final response = await _apiClient.get(ApiConfig.messagingRequestsReceived);
    final data = _getData(response);
    if (data is List) {
      return data
          .map((r) => MessageRequest.fromJson(Map<String, dynamic>.from(r)))
          .toList();
    }
    return [];
  }

  Future<List<MessageRequest>> getSentRequests() async {
    final response = await _apiClient.get(ApiConfig.messagingRequestsSent);
    final data = _getData(response);
    if (data is List) {
      return data
          .map((r) => MessageRequest.fromJson(Map<String, dynamic>.from(r)))
          .toList();
    }
    return [];
  }

  Future<MessageRequest> sendDirectMessageRequest(
    String recipientId, {
    String? message,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingRequests,
      body: {
        'recipientId': recipientId,
        'recipient_id': recipientId,
        ...?message == null ? null : {'message': message},
        'requestType': 'dm',
        'request_type': 'dm',
      },
    );
    final data = _getData(response);
    return MessageRequest.fromJson(Map<String, dynamic>.from(data));
  }

  Future<MessageRequest> sendFriendRequest(
    String recipientId, {
    String? message,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingRequests,
      body: {
        'recipientId': recipientId,
        'recipient_id': recipientId,
        ...?message == null ? null : {'message': message},
        'requestType': 'friend',
        'request_type': 'friend',
      },
    );
    final data = _getData(response);
    return MessageRequest.fromJson(Map<String, dynamic>.from(data));
  }

  Future<MessageRequest> sendConversationInvitation({
    required String recipientId,
    required String conversationId,
    required String requestType,
  }) async {
    if (requestType != 'group' && requestType != 'channel') {
      throw ArgumentError('requestType must be group or channel');
    }
    final response = await _apiClient.post(
      ApiConfig.messagingRequests,
      body: {
        'recipientId': recipientId,
        'recipient_id': recipientId,
        'conversationId': conversationId,
        'conversation_id': conversationId,
        'requestType': requestType,
        'request_type': requestType,
      },
    );
    final data = _getData(response);
    return MessageRequest.fromJson(Map<String, dynamic>.from(data));
  }

  Future<MessageRequest> requestToJoinConversation({
    required String ownerId,
    required String conversationId,
    required String requestType,
  }) async {
    if (requestType != 'group' && requestType != 'channel') {
      throw ArgumentError('requestType must be group or channel');
    }
    final response = await _apiClient.post(
      ApiConfig.messagingRequests,
      body: {
        'recipientId': ownerId,
        'recipient_id': ownerId,
        'conversationId': conversationId,
        'conversation_id': conversationId,
        'requestType': requestType,
        'request_type': requestType,
      },
    );
    return MessageRequest.fromJson(
      Map<String, dynamic>.from(_getData(response)),
    );
  }

  Future<Map<String, dynamic>> acceptRequest(String requestId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingRequestAccept(requestId),
    );
    final data = _getData(response);
    return Map<String, dynamic>.from(data);
  }

  Future<void> declineRequest(String requestId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingRequestDecline(requestId),
    );
    _checkSuccess(response);
  }

  Future<void> withdrawRequest(String requestId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingRequestCancel(requestId),
    );
    _checkSuccess(response);
  }

  // ==========================================================
  // BLOCKING
  // ==========================================================

  Future<List<String>> getBlockedUserIds() async {
    final response = await _apiClient.get(ApiConfig.messagingBlocks);
    final data = _getData(response);
    if (data is List) {
      return data.map((u) => (u['id'] ?? u['userId']).toString()).toList();
    }
    return [];
  }

  Future<void> blockUser(String userId) async {
    final response = await _apiClient.post(
      ApiConfig.messagingBlockUser(userId),
    );
    _checkSuccess(response);
  }

  Future<void> unblockUser(String userId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingBlockUser(userId),
    );
    _checkSuccess(response);
  }

  Future<List<String>> getMutedUserIds() async {
    final response = await _apiClient.get(ApiConfig.messagingMutes);
    final data = _getData(response);
    if (data is List) {
      return data
          .map((user) => (user['id'] ?? user['userId']).toString())
          .toList();
    }
    return [];
  }

  Future<void> muteUser(String userId) async {
    final response = await _apiClient.post(ApiConfig.messagingMuteUser(userId));
    _checkSuccess(response);
  }

  Future<void> unmuteUser(String userId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingMuteUser(userId),
    );
    _checkSuccess(response);
  }

  Future<int> deleteUnrecordedCampfires(String userId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingUnrecordedCampfires(userId),
    );
    final data = _getData(response);
    return data is Map ? int.tryParse('${data['deletedCount']}') ?? 0 : 0;
  }

  Future<void> reportContent({
    required String targetType,
    required String targetId,
    required String reason,
    String? details,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingReports,
      body: {
        'targetType': targetType,
        'targetId': targetId,
        'reason': reason,
        if (details != null && details.trim().isNotEmpty)
          'details': details.trim(),
      },
    );
    _checkSuccess(response);
  }

  // ==========================================================
  // FRIENDS
  // ==========================================================

  Future<List<UserModel>> getFriends() async {
    final response = await _apiClient.get(ApiConfig.messagingFriends);
    final data = _getData(response);
    if (data is List) {
      return data
          .map((u) => UserModel.fromJson(Map<String, dynamic>.from(u)))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> getFriendsPage({
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingFriendsPaged(limit: limit, offset: offset),
    );
    final data = _getData(response);
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> searchFriends({
    required String query,
    int limit = 20,
    int offset = 0,
  }) async {
    final response = await _apiClient.get(
      ApiConfig.messagingFriendsSearch(query, limit: limit, offset: offset),
    );
    final data = _getData(response);
    return Map<String, dynamic>.from(data);
  }

  Future<int> getFriendsCount() async {
    final response = await _apiClient.get(ApiConfig.messagingFriendsCount);
    final data = _getData(response);
    final count = data['count'] ?? data['total'] ?? 0;
    return count is num ? count.toInt() : int.tryParse('$count') ?? 0;
  }

  Future<void> removeFriend(String friendId) async {
    final response = await _apiClient.delete(
      ApiConfig.messagingFriendById(friendId),
    );
    _checkSuccess(response);
  }

  // ==========================================================
  // CHANNELS - POSTS & COMMENTS
  // ==========================================================

  Future<List<ChatMessage>> getChannelPosts(String conversationId) async {
    final response = await _apiClient.get(
      ApiConfig.messagingChannelPosts(conversationId),
    );
    final data = _getData(response);
    if (data is List) {
      return data
          .map((p) => ChatMessage.fromJson(Map<String, dynamic>.from(p)))
          .toList();
    }
    return [];
  }

  Future<ChatMessage> createChannelPost(
    String conversationId,
    String content, {
    String? mediaId,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingChannelPosts(conversationId),
      body: {
        'content': content,
        ...?mediaId == null ? null : {'mediaId': mediaId},
      },
    );
    final data = _getData(response);
    return ChatMessage.fromJson(Map<String, dynamic>.from(data));
  }

  Future<Map<String, List<String>>> toggleChannelPostReaction({
    required String conversationId,
    required String postId,
    required String reaction,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingChannelPostReactions(conversationId, postId),
      body: {'reaction': reaction},
    );
    final data = _getData(response);
    final raw = data is Map ? data['reactions'] : null;
    if (raw is! Map) return {};
    return raw.map(
      (key, value) => MapEntry(
        key.toString(),
        value is List ? value.map((id) => id.toString()).toList() : <String>[],
      ),
    );
  }

  Future<List<Map<String, dynamic>>> getChannelComments(
    String conversationId,
    String postId,
  ) async {
    final response = await _apiClient.get(
      ApiConfig.messagingChannelComments(conversationId, postId),
    );
    final data = _getData(response);
    if (data is List) {
      return data.map((c) => Map<String, dynamic>.from(c)).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> createChannelComment({
    required String conversationId,
    required String postId,
    required String content,
    String? replyToCommentId,
  }) async {
    final response = await _apiClient.post(
      ApiConfig.messagingChannelComments(conversationId, postId),
      body: {
        'content': content,
        // Keep both spellings while older channel deployments are still in
        // rotation. The current API reads camelCase, while older clients and
        // socket payloads used snake_case.
        'replyToCommentId': replyToCommentId,
        'reply_to_comment_id': replyToCommentId,
      },
    );
    final data = _getData(response);
    return Map<String, dynamic>.from(data);
  }

  Future<void> deleteChannelComment(
    String conversationId,
    String postId,
    String commentId,
  ) async {
    final response = await _apiClient.delete(
      '${ApiConfig.messagingChannelComments(conversationId, postId)}/$commentId',
    );
    _checkSuccess(response);
  }

  // ==========================================================
  // HELPERS
  // ==========================================================

  dynamic _getData(dynamic response) {
    if (response is Map<String, dynamic>) {
      if (response.containsKey('success')) {
        if (response['success'] == true) {
          return response['data'];
        }
        throw ApiException(
          message: response['message'] ?? 'Request failed',
          data: response['data'],
        );
      }
    }
    return response;
  }

  void _checkSuccess(dynamic response) {
    if (response is Map<String, dynamic> && response['success'] != true) {
      throw ApiException(
        message: response['message'] ?? 'Request failed',
        data: response['data'],
      );
    }
  }

  List<Conversation> _conversationList(
    dynamic data, {
    required String fallbackType,
  }) {
    // Accept the current array response and all list wrappers used by older
    // backend deployments. Some deployments return {data: {items: [...]}}
    // while others return {data: [...]} after the API client's unwrapping.
    for (var depth = 0; depth < 3 && data is Map; depth++) {
      final map = Map<String, dynamic>.from(data);
      final next =
          map['groups'] ??
          map['channels'] ??
          map['conversations'] ??
          map['items'] ??
          map['results'] ??
          map['data'];
      if (next == null || identical(next, data)) break;
      data = next;
    }
    if (data is! List) return [];
    return data.map((item) {
      final json = Map<String, dynamic>.from(item);
      // The endpoint itself is authoritative. This also protects the UI from
      // older values such as `group_chat`/`broadcast` being treated as DMs.
      final rawType = json['type']?.toString().trim().toLowerCase();
      final isExpectedType = fallbackType == 'group'
          ? rawType == 'group' || rawType == 'group_chat'
          : rawType == 'channel' || rawType == 'broadcast';
      if (!isExpectedType) json['type'] = fallbackType;
      json['title'] ??= json['name'];
      json['avatarUrl'] ??= json['image_url'] ?? json['imageUrl'];
      json['memberIds'] ??= <String>[];
      return Conversation.fromJson(json);
    }).toList();
  }
}
