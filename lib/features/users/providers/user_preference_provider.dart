import 'package:flutter/foundation.dart';
import '../services/user_api_service.dart';

class UserPreferenceProvider extends ChangeNotifier {
  final UserApiService _apiService;

  UserPreferenceProvider({required UserApiService apiService})
    : _apiService = apiService;

  Map<String, bool> _preferences = {
    'push_notifications': true,
    'chat_notifications': true,
    'message_requests': true,
    'message_reactions': true,
    'call_notifications': true,
    'campfire_notifications': true,
    'social_notifications': true,
    'crypto_notifications': true,
    'message_preview': true,
    'read_receipts': true,
    'typing_indicators': true,
    'online_status_visibility': true,
    'profile_discoverability': true,
    // Griot Camp / Tales notification controls.
    'tale_upvotes': true,
    'tale_downvotes': true,
    'tale_comments': true,
    'tale_retells': true,
    'tale_cotells': true,
    'tale_mentions': true,
    'campfire_invites': true,
    'campfire_speaker_requests': true,
    'campfire_reminders': true,
    'campfire_live_activity': true,
    'camp_profile_follows': true,
    'camp_tips': true,
    'status_replies': true,
    'status_reactions': true,
  };

  bool _isLoading = false;
  String? _error;

  Map<String, bool> get preferences => _preferences;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> loadPreferences() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final remote = await _apiService.getPreferences();
      if (remote.isNotEmpty) {
        _preferences = {..._preferences, ...remote};
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updatePreference(String key, bool value) async {
    final originalValue = _preferences[key];

    // Optimistic UI
    _preferences[key] = value;
    notifyListeners();

    try {
      final updated = await _apiService.updatePreferences({key: value});
      _preferences = {..._preferences, ...updated};
    } catch (e) {
      // Revert on failure
      if (originalValue != null) {
        _preferences[key] = originalValue;
      }
      _error = e.toString();
      rethrow;
    } finally {
      notifyListeners();
    }
  }
}
