// lib/features/users/services/user_api_service.dart

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';

class UserApiService {
  static const _campInterestsCacheKey = 'griot_camp_interests_cache_v1';
  static const Set<String> _preferenceKeys = {
    'push_notifications',
    'chat_notifications',
    'message_requests',
    'message_reactions',
    'call_notifications',
    'campfire_notifications',
    'social_notifications',
    'crypto_notifications',
    'message_preview',
    'read_receipts',
    'typing_indicators',
    'online_status_visibility',
    'profile_discoverability',
    'tale_upvotes',
    'tale_downvotes',
    'tale_comments',
    'tale_retells',
    'tale_cotells',
    'tale_mentions',
    'campfire_invites',
    'campfire_speaker_requests',
    'campfire_reminders',
    'campfire_live_activity',
    'camp_profile_follows',
    'camp_tips',
    'status_replies',
    'status_reactions',
  };

  final ApiClient _apiClient;

  UserApiService({required ApiClient apiClient}) : _apiClient = apiClient;

  // ============================================================
  // GET CURRENT USER
  // GET /api/users/me
  // ============================================================

  Future<UserModel> getCurrentUser() async {
    final response = await _apiClient.get(ApiConfig.usersMe);
    final data = _getData(response);
    return UserModel.fromJson(Map<String, dynamic>.from(data));
  }

  Future<UserModel> getUserById(String userId) async {
    final response = await _apiClient.get(ApiConfig.userById(userId));
    final data = _getData(response);
    return UserModel.fromJson(Map<String, dynamic>.from(data));
  }

  Future<UserModel> getUserByUsername(String username) async {
    final value = username.trim().replaceFirst(RegExp(r'^@'), '');
    if (value.isEmpty) throw Exception('Username is required.');

    final response = await _apiClient.get(ApiConfig.userByUsername(value));
    final data = _getData(response);
    return UserModel.fromJson(Map<String, dynamic>.from(data));
  }

  // ============================================================
  // CHECK USERNAME AVAILABILITY
  // GET /api/users/username/availability?username=
  // ============================================================

  Future<bool> checkUsernameAvailability(String username) async {
    final value = username.trim().toLowerCase();
    if (value.isEmpty) return false;

    final response = await _apiClient.get(
      ApiConfig.usernameAvailability(value),
    );
    final data = _getData(response);

    final available = data['available'];
    if (available is! bool) {
      throw Exception('Invalid username availability value.');
    }

    return available;
  }

  // ============================================================
  // UPDATE CURRENT USER
  // PATCH /api/users/me
  // ============================================================

  Future<UserModel> updateCurrentUser({
    String? username,
    String? displayName,
    String? avatarUrl,
    String? bio,
  }) async {
    final Map<String, dynamic> body = {
      'username': ?username,
      ...?displayName == null
          ? null
          : {'displayName': displayName, 'display_name': displayName},
      ...?avatarUrl == null
          ? null
          : {'avatarUrl': avatarUrl, 'avatar_url': avatarUrl},
      'bio': ?bio,
    };

    if (body.isEmpty) throw Exception('No profile changes provided.');

    final response = await _apiClient.patch(ApiConfig.usersUpdate, body: body);
    final data = _getData(response);

    return UserModel.fromJson(Map<String, dynamic>.from(data));
  }

  /// Permanently removes the current cloud account after an explicit user
  /// confirmation. Local wallet/session data is cleared by the caller only
  /// after this request succeeds.
  Future<void> deleteCurrentAccount() async {
    await _apiClient.delete(
      ApiConfig.usersMe,
      body: const {'confirmation': 'DELETE'},
    );
  }

  Future<void> acceptCurrentPolicies() async {
    await _apiClient.patch(
      ApiConfig.userPolicyAcceptance,
      body: const {'accepted': true},
    );
  }

  // ============================================================
  // SEARCH USERS
  // GET /api/users/search?q=
  // ============================================================

  Future<Map<String, dynamic>> searchUsers(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return {'users': <UserModel>[], 'total': 0};

    final response = await _apiClient.get(
      ApiConfig.usersSearch(trimmedQuery, limit: limit, offset: offset),
    );
    final data = _getData(response);

    final List usersJson = data is List ? data : (data['users'] ?? []);
    final total = (data is Map ? data['total'] : null) ?? usersJson.length;

    final users = usersJson
        .map((e) => UserModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return {'users': users, 'total': total};
  }

  // ============================================================
  // GET FRIENDS
  // GET /api/messaging/friends
  // ============================================================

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

  // ============================================================
  // PREFERENCES
  // GET /api/users/preferences
  // PATCH /api/users/preferences
  // ============================================================

  Future<Map<String, bool>> getPreferences() async {
    final response = await _apiClient.get(ApiConfig.userPreferences);
    final data = _getData(response);
    if (data is Map) {
      return _parsePreferences(data);
    }
    return {};
  }

  Future<Map<String, bool>> updatePreferences(
    Map<String, bool> preferences,
  ) async {
    final response = await _apiClient.patch(
      ApiConfig.userPreferences,
      body: preferences,
    );
    final data = _getData(response);
    if (data is Map) {
      return _parsePreferences(data);
    }
    return {};
  }

  Future<List<String>> getCampInterests() async {
    try {
      final response = await _apiClient.get(ApiConfig.campInterests);
      final data = _getData(response);
      final interests = data is Map ? data['interests'] : data;
      final values = interests is List
          ? interests.map((value) => value.toString()).toList(growable: false)
          : const <String>[];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_campInterestsCacheKey, values);
      return values;
    } on ApiException catch (error) {
      // Older deployments may not have the Camp interests route yet. Keep
      // personalisation usable from the local cache until the API is updated.
      if (error.statusCode != 404 && error.statusCode != 405) rethrow;
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_campInterestsCacheKey) ?? const [];
    }
  }

  Future<List<String>> updateCampInterests(List<String> interests) async {
    try {
      final response = await _apiClient.put(
        ApiConfig.campInterests,
        body: {'interests': interests},
      );
      final data = _getData(response);
      final values = data is Map ? data['interests'] : data;
      final result = values is List
          ? values.map((value) => value.toString()).toList(growable: false)
          : const <String>[];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_campInterestsCacheKey, result);
      return result;
    } on ApiException catch (error) {
      if (error.statusCode != 404 && error.statusCode != 405) rethrow;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_campInterestsCacheKey, interests);
      return List<String>.from(interests);
    }
  }

  // ==========================================================
  // HELPERS
  // ==========================================================

  dynamic _getData(dynamic response) {
    if (response is Map<String, dynamic>) {
      // Handle the { success: true, data: ... } wrapper
      if (response.containsKey('success')) {
        if (response['success'] == true) {
          return response['data'];
        }
        throw Exception(response['message'] ?? 'Request failed');
      }
    }
    // Return flat response as is
    return response;
  }

  Map<String, bool> _parsePreferences(Map<dynamic, dynamic> data) {
    return {
      for (final entry in data.entries)
        if (_preferenceKeys.contains(entry.key.toString()))
          entry.key.toString(): entry.value == true,
    };
  }
}
