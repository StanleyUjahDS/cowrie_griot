import 'package:griot_cowrie/features/users/models/user_model.dart';

class ChatUser {
  final String id;
  final String walletAddress;
  final String? username;
  final String? displayName;
  final String? profileUrl;
  final String? bio;
  final bool isOnline;
  final String lastMessage;
  final DateTime timestamp;
  final int unreadCount;
  final String? relationshipStatus;
  final bool isDiscoverableByPhone;
  final String? phoneNumber;
  final bool phoneDiscoveryEnabled;
  final UserReputationBadge? reputation;
  final bool isPlus;
  final bool isPioneer;

  const ChatUser({
    required this.id,
    required this.walletAddress,
    this.username,
    this.displayName,
    this.profileUrl,
    this.bio,
    this.isOnline = false,
    this.lastMessage = '',
    required this.timestamp,
    this.unreadCount = 0,
    this.relationshipStatus,
    this.isDiscoverableByPhone = false,
    this.phoneNumber,
    this.phoneDiscoveryEnabled = false,
    this.reputation,
    this.isPlus = false,
    this.isPioneer = false,
  });

  static String? _normaliseAvatarUrl(dynamic value) {
    final url = value?.toString().trim();
    if (url == null || url.isEmpty || url == 'null') return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return url;
  }

  String get effectiveDisplayName {
    bool usable(String? value) {
      final normalized = value?.trim() ?? '';
      return normalized.isNotEmpty &&
          !{
            'griot user',
            'griot contact',
            'participant',
            'caller',
            'user',
          }.contains(normalized.toLowerCase());
    }

    if (usable(displayName)) return displayName!.trim();
    if (usable(username)) {
      final value = username!.trim();
      return value.startsWith('@') ? value : '@$value';
    }
    return shortWalletAddress.isEmpty ? 'Griot User' : shortWalletAddress;
  }

  String? get formattedUsername => username != null ? '@$username' : null;

  String get shortWalletAddress {
    final value = walletAddress.trim();
    if (value.length <= 6) return value;
    return '${value.substring(0, 3)}…${value.substring(value.length - 3)}';
  }

  UserModel toUserModel() {
    return UserModel(
      id: id,
      walletAddress: walletAddress,
      username: username,
      displayName: displayName,
      avatarUrl: profileUrl,
      bio: bio,
      reputation: reputation,
      relationshipStatus: relationshipStatus,
      isPlus: isPlus,
      isPioneer: isPioneer,
    );
  }

  factory ChatUser.fromUserModel(UserModel user) {
    return ChatUser(
      id: user.id,
      walletAddress: user.walletAddress,
      username: user.username,
      displayName: user.displayName,
      profileUrl: user.avatarUrl,
      bio: user.bio,
      reputation: user.reputation,
      relationshipStatus: user.relationshipStatus,
      timestamp: DateTime.now(),
      isPlus: user.isPlus,
      isPioneer: user.isPioneer,
    );
  }

  factory ChatUser.fromJson(Map<String, dynamic> json) {
    final rawReputation =
        json['reputation'] ??
        json['other_reputation'] ??
        json['reputationBadge'] ??
        json['reputation_badge'];
    final reputationMap = rawReputation is Map
        ? Map<String, dynamic>.from(rawReputation)
        : ((json['reputation_tier_name'] ??
                      json['reputationTierName'] ??
                      json['other_reputation_tier_name'] ??
                      json['otherReputationTierName']) !=
                  null
              ? <String, dynamic>{
                  'tierName':
                      json['reputation_tier_name'] ??
                      json['reputationTierName'] ??
                      json['other_reputation_tier_name'] ??
                      json['otherReputationTierName'],
                  'badgeColor':
                      json['reputation_badge_color'] ??
                      json['reputationBadgeColor'] ??
                      json['reputation_color'] ??
                      json['reputationColor'] ??
                      json['other_reputation_badge_color'] ??
                      json['otherReputationBadgeColor'],
                }
              : null);

    return ChatUser(
      // Conversation member responses contain both the membership row id and
      // the actual user id. Tipping must use the user id, not the membership
      // id, when deduplicating and preserving selected recipients.
      id: (json['userId'] ?? json['user_id'] ?? json['id'])?.toString() ?? '',
      walletAddress:
          (json['walletAddress'] ??
                  json['wallet_address'] ??
                  json['other_wallet_address'] ??
                  json['otherWalletAddress'] ??
                  json['other_user_wallet_address'] ??
                  '')
              .toString(),
      username: (json['username'] ?? json['other_username'])?.toString(),
      displayName:
          (json['displayName'] ??
                  json['display_name'] ??
                  json['other_display_name'])
              ?.toString(),
      profileUrl: _normaliseAvatarUrl(
        json['profileUrl'] ??
            json['avatarUrl'] ??
            json['profile_url'] ??
            json['profileImageUrl'] ??
            json['profile_image_url'] ??
            json['avatar_url'] ??
            json['other_avatar_url'] ??
            json['otherAvatarUrl'] ??
            json['other_profile_url'] ??
            json['otherProfileUrl'] ??
            json['author_avatar_url'] ??
            json['authorAvatarUrl'] ??
            json['author_profile_image_url'] ??
            json['authorProfileImageUrl'] ??
            json['senderAvatarUrl'] ??
            json['sender_avatar_url'] ??
            json['senderProfileUrl'] ??
            json['senderProfileImageUrl'] ??
            json['sender_profile_image_url'] ??
            json['receiver_avatar_url'] ??
            json['receiverProfileUrl'] ??
            json['receiverAvatarUrl'] ??
            json['receiverProfileImageUrl'],
      ),
      bio:
          (json['bio'] ??
                  json['userBio'] ??
                  json['user_bio'] ??
                  json['other_bio'])
              ?.toString(),
      isOnline: json['isOnline'] == true || json['is_online'] == true,
      lastMessage:
          (json['lastMessage'] ?? json['last_message'] ?? '')?.toString() ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'].toString()).toLocal()
          : (json['last_message_at'] != null
                ? DateTime.parse(json['last_message_at'].toString()).toLocal()
                : DateTime.now()),
      unreadCount: (json['unreadCount'] ?? json['unread_count'] ?? 0) as int,
      relationshipStatus:
          (json['relationshipStatus'] ?? json['relationship_status'])
              ?.toString(),
      isDiscoverableByPhone:
          json['isDiscoverableByPhone'] == true ||
          json['is_discoverable_by_phone'] == true,
      phoneNumber: (json['phoneNumber'] ?? json['phone_number'])?.toString(),
      phoneDiscoveryEnabled:
          json['phoneDiscoveryEnabled'] == true ||
          json['phone_discovery_enabled'] == true,
      reputation: reputationMap != null
          ? UserReputationBadge.fromJson(reputationMap)
          : null,
      isPlus:
          json['isPlus'] == true ||
          json['is_plus'] == true ||
          json['other_is_plus'] == true ||
          json['author_is_plus'] == true ||
          json['sender_is_plus'] == true ||
          json['receiver_is_plus'] == true,
      isPioneer:
          json['isPioneer'] == true ||
          json['is_pioneer'] == true ||
          json['pioneer'] == true ||
          json['is_pioneer_user'] == true ||
          json['other_is_pioneer'] == true ||
          json['author_is_pioneer'] == true ||
          json['sender_is_pioneer'] == true ||
          json['receiver_is_pioneer'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'walletAddress': walletAddress,
      'username': username,
      'displayName': displayName,
      'profileUrl': profileUrl,
      'bio': bio,
      'isOnline': isOnline,
      'lastMessage': lastMessage,
      'timestamp': timestamp.toIso8601String(),
      'unreadCount': unreadCount,
      'relationshipStatus': relationshipStatus,
      'isDiscoverableByPhone': isDiscoverableByPhone,
      'phoneNumber': phoneNumber,
      'phoneDiscoveryEnabled': phoneDiscoveryEnabled,
      'reputation': reputation?.toJson(),
      'isPlus': isPlus,
      'isPioneer': isPioneer,
    };
  }

  ChatUser copyWith({
    String? id,
    String? walletAddress,
    String? username,
    String? displayName,
    String? profileUrl,
    String? bio,
    bool? isOnline,
    String? lastMessage,
    DateTime? timestamp,
    int? unreadCount,
    String? relationshipStatus,
    bool? isDiscoverableByPhone,
    String? phoneNumber,
    bool? phoneDiscoveryEnabled,
    UserReputationBadge? reputation,
    bool? isPlus,
    bool? isPioneer,
  }) {
    return ChatUser(
      id: id ?? this.id,
      walletAddress: walletAddress ?? this.walletAddress,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      profileUrl: profileUrl ?? this.profileUrl,
      bio: bio ?? this.bio,
      isOnline: isOnline ?? this.isOnline,
      lastMessage: lastMessage ?? this.lastMessage,
      timestamp: timestamp ?? this.timestamp,
      unreadCount: unreadCount ?? this.unreadCount,
      relationshipStatus: relationshipStatus ?? this.relationshipStatus,
      isDiscoverableByPhone:
          isDiscoverableByPhone ?? this.isDiscoverableByPhone,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      phoneDiscoveryEnabled:
          phoneDiscoveryEnabled ?? this.phoneDiscoveryEnabled,
      reputation: reputation ?? this.reputation,
      isPlus: isPlus ?? this.isPlus,
      isPioneer: isPioneer ?? this.isPioneer,
    );
  }
}
