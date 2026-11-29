import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/services/navigation_scroll_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/ui/scaffolds/gradient_scaffold.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/widgets/griot_avatar.dart';
import '../providers/messaging_provider.dart';
import '../models/message_request.dart';
import '../models/chat_user.dart';
import '../utils/tip_display.dart';

class NotificationsScreen extends StatefulWidget {
  final bool campOnly;

  const NotificationsScreen({super.key, this.campOnly = false});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const int _maxTipFractionDigits = 4;
  DateTime? _visitTime;
  final ScrollController _scrollController = ScrollController();
  final Set<String> _expandedTipIds = <String>{};

  String? _activityId(
    Map<String, dynamic> item,
    List<String> keys, {
    Map<String, dynamic>? metadata,
  }) {
    for (final key in keys) {
      final value = item[key] ?? metadata?[key];
      final text = value?.toString().trim();
      if (text != null && text.isNotEmpty && text != 'null') return text;
    }
    return null;
  }

  VoidCallback? _activityDestination(
    BuildContext context,
    Map<String, dynamic> item,
  ) {
    final type = item['type']?.toString().toLowerCase() ?? '';
    final metadata = item['metadata'] is Map
        ? Map<String, dynamic>.from(item['metadata'] as Map)
        : null;
    final actorId = _activityId(item, const [
      'actorUserId',
      'actor_user_id',
      'counterpartyUserId',
      'counterparty_user_id',
    ], metadata: metadata);
    if (type == 'camp_profile_follow' && actorId != null) {
      return () => context.push('/camp/profile/$actorId');
    }
    if (type.startsWith('campfire_') || type == 'campfire') {
      final campfireId = _activityId(item, const [
        'campfireId',
        'campfire_id',
        'spaceId',
        'space_id',
        'roomId',
        'room_id',
      ], metadata: metadata);
      if (campfireId != null) {
        return () => context.push(
          '/calls/$campfireId',
          extra: {
            'type': 'space',
            'mode': item['mode']?.toString() ?? 'voice',
            'roomId': item['roomId']?.toString() ?? 'griot-space-$campfireId',
          },
        );
      }
    }
    if (type.startsWith('tale_') || type == 'comment' || type == 'reply') {
      final taleId = _activityId(item, const [
        'taleId',
        'tale_id',
        'targetTaleId',
        'target_tale_id',
        'targetId',
        'target_id',
        'entityId',
        'entity_id',
        'postId',
        'post_id',
      ], metadata: metadata);
      if (taleId != null) return () => context.push('/tale/$taleId');
    }
    if (actorId != null &&
        (type.contains('follow') ||
            type.contains('mention') ||
            type.contains('reaction'))) {
      return () => context.push('/camp/profile/$actorId');
    }
    return null;
  }

  Future<void> _showInteractionActors(
    BuildContext context,
    Map<String, dynamic> item,
    String kind,
  ) async {
    final metadata = item['metadata'] is Map
        ? Map<String, dynamic>.from(item['metadata'] as Map)
        : null;
    final taleId = _activityId(item, const [
      'taleId',
      'tale_id',
      'targetTaleId',
      'target_tale_id',
      'entityId',
      'entity_id',
      'postId',
      'post_id',
    ], metadata: metadata);
    if (taleId == null) return;
    final labels = <String, String>{
      'upvotes': 'Upvoted by',
      'downvotes': 'Downvoted by',
      'comments': 'Comments',
      'retells': 'Retold by',
      'cotells': 'Co-told by',
      'bookmarks': 'Saved by',
    };
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * .62,
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: context
                  .read<MessagingProvider>()
                  .getTaleInteractionActors(taleId, kind),
              builder: (context, snapshot) {
                final actors = snapshot.data ?? const <Map<String, dynamic>>[];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: Text(
                        labels[kind] ?? 'Interactions',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Expanded(
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (snapshot.hasError)
                      const Expanded(
                        child: Center(
                          child: Text('Interactions could not be loaded.'),
                        ),
                      )
                    else if (actors.isEmpty)
                      Expanded(child: Center(child: Text('No $kind yet.')))
                    else
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                          itemCount: actors.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 4),
                          itemBuilder: (context, index) {
                            final actor = actors[index];
                            final name =
                                (actor['displayName'] ??
                                        actor['username'] ??
                                        'Griot user')
                                    .toString();
                            final username = actor['username']?.toString();
                            final content = actor['content']?.toString().trim();
                            return ListTile(
                              leading: GriotAvatar(
                                radius: 22,
                                avatarUrl: actor['avatarUrl']?.toString(),
                              ),
                              title: Text(
                                name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: content != null && content.isNotEmpty
                                  ? Text(
                                      content,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    )
                                  : (username == null || username.isEmpty
                                        ? null
                                        : Text(
                                            username.startsWith('@')
                                                ? username
                                                : '@$username',
                                          )),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  String _formatRawTokenAmount(dynamic rawAmount, dynamic rawDecimals) {
    final raw = rawAmount?.toString().trim() ?? '';
    final decimals = int.tryParse(rawDecimals?.toString() ?? '') ?? 0;
    if (raw.isEmpty) return '';

    // Activity metadata stores integer base units. Format them without using
    // double so small tips retain their meaningful decimal places.
    if (!RegExp(r'^-?\d+$').hasMatch(raw) || decimals <= 0) {
      return raw;
    }

    final negative = raw.startsWith('-');
    final digits = negative ? raw.substring(1) : raw;
    final padded = digits.padLeft(decimals + 1, '0');
    final split = padded.length - decimals;
    final whole = padded.substring(0, split);
    var fraction = padded.substring(split).replaceFirst(RegExp(r'0+$'), '');
    if (fraction.length > _maxTipFractionDigits) {
      fraction = fraction.substring(0, _maxTipFractionDigits);
      fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
    }
    final formatted = fraction.isEmpty ? whole : '$whole.$fraction';
    return negative ? '-$formatted' : formatted;
  }

  String _tipAssetLabel(Map<String, dynamic> metadata) {
    final symbol = metadata['tokenSymbol']?.toString().trim();
    final name = metadata['tokenName']?.toString().trim();
    final assetType = metadata['assetType']?.toString().toLowerCase();
    if (symbol != null && symbol.isNotEmpty) return symbol;
    if (name != null && name.isNotEmpty) return name;
    if (assetType == 'native') return 'Native token';
    return 'Token';
  }

  String _tipAmountText(Map<String, dynamic> metadata) {
    final displayAmount = metadata['amountDisplay']?.toString().trim();
    if (displayAmount != null && displayAmount.isNotEmpty) {
      return TipDisplay.amount(displayAmount);
    }

    final amount = metadata['amountRaw'];
    final decimals = metadata['tokenDecimals'];
    final asset = _tipAssetLabel(metadata);
    final displayAmounts = metadata['amountsDisplay'];
    if (displayAmounts is List && displayAmounts.isNotEmpty) {
      return displayAmounts
          .map((value) => '${TipDisplay.amount(value.toString())} $asset')
          .join(', ');
    }

    if (amount is List) {
      return amount
          .map(
            (value) =>
                '${TipDisplay.amount(_formatRawTokenAmount(value, decimals))} $asset',
          )
          .join(', ');
    }
    final formatted = _formatRawTokenAmount(amount, decimals);
    return formatted.isEmpty ? '' : '${TipDisplay.amount(formatted)} $asset';
  }

  ChatUser _requestUser(MessageRequest request, {required bool received}) {
    final userId = received ? request.senderId : request.receiverId;

    return ChatUser(
      id: userId ?? '',
      walletAddress: received
          ? request.senderWalletAddress
          : request.receiverWalletAddress,
      username: received ? request.senderUsername : request.receiverUsername,
      displayName: received
          ? request.senderDisplayName
          : request.receiverDisplayName,
      profileUrl: received
          ? request.senderProfileUrl
          : request.receiverProfileUrl,
      isOnline: received && request.senderIsOnline,
      timestamp: DateTime.now(),
    );
  }

  void _openRequestProfile(MessageRequest request, {required bool received}) {
    final user = _requestUser(request, received: received);
    if (user.id.isEmpty) return;
    context.push('/user/profile', extra: user);
  }

  void _openRequestChat(MessageRequest request, {required bool received}) {
    final user = _requestUser(request, received: received);
    if (user.id.isEmpty) return;
    context.push('/chat/user/${user.id}', extra: user);
  }

  @override
  void initState() {
    super.initState();
    NavigationScrollService.instance.addListener(_onNavTap);

    if (!mounted) return;
    final provider = Provider.of<MessagingProvider>(context, listen: false);
    _visitTime = widget.campOnly
        ? provider.lastSeenCampNotificationTime
        : provider.lastSeenNotificationTime;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          PushNotificationService.instance.clearDeliveredNotifications(),
        );
        provider.refreshNotifications();
        if (widget.campOnly) {
          provider.markCampNotificationsSeen();
        } else {
          provider.markNotificationsSeen();
        }
      }
    });
  }

  @override
  void dispose() {
    NavigationScrollService.instance.removeListener(_onNavTap);
    _scrollController.dispose();
    super.dispose();
  }

  void _onNavTap() {
    if (NavigationScrollService.instance.tappedIndex == 1) {
      // Activity index
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  bool _onScrollNotification(
    ScrollNotification notification,
    MessagingProvider provider,
  ) {
    if (notification.metrics.pixels >=
            notification.metrics.maxScrollExtent - 300 &&
        provider.hasMoreNotifications &&
        !provider.isLoadingMoreNotifications) {
      provider.loadMoreNotifications();
    }
    return false;
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/chat');
    }
  }

  List<Map<String, dynamic>> _groupCampActivity(
    List<Map<String, dynamic>> events,
  ) {
    final grouped = <String, Map<String, dynamic>>{};
    final passthrough = <Map<String, dynamic>>[];
    for (final event in events) {
      final type = event['type']?.toString().toLowerCase() ?? '';
      final metadata = event['metadata'] is Map
          ? Map<String, dynamic>.from(event['metadata'] as Map)
          : const <String, dynamic>{};
      final taleId =
          (metadata['taleId'] ??
                  metadata['tale_id'] ??
                  event['taleId'] ??
                  event['tale_id'])
              ?.toString();
      // Reactions on one Tale are more useful as one compact activity row;
      // comments, retells and follows remain individual conversation items.
      final isReaction = type == 'tale_upvote' || type == 'tale_downvote';
      if (!isReaction || taleId == null || taleId.isEmpty) {
        passthrough.add(event);
        continue;
      }
      final key = '$type:$taleId';
      final existing = grouped[key];
      if (existing == null) {
        grouped[key] = {
          ...event,
          '_activityCount': 1,
          '_activityActors': <String>[
            (event['displayName'] ?? event['username'] ?? 'Someone').toString(),
          ],
        };
      } else {
        final count = (existing['_activityCount'] as int? ?? 1) + 1;
        final actors = (existing['_activityActors'] as List<String>? ?? [])
          ..add(
            (event['displayName'] ?? event['username'] ?? 'Someone').toString(),
          );
        existing['_activityCount'] = count;
        existing['_activityActors'] = actors;
        final current = existing['timestamp'];
        final next = event['timestamp'];
        if (current is DateTime && next is DateTime && next.isAfter(current)) {
          existing['timestamp'] = next;
          existing['avatarUrl'] = event['avatarUrl'] ?? existing['avatarUrl'];
        }
      }
    }
    return [...passthrough, ...grouped.values];
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: GradientScaffold(
        useSafeArea: false,
        extendBodyBehindAppBar: false,
        appBar: AppBar(
          title: Text(widget.campOnly ? 'Camp updates' : 'Updates'),
          centerTitle: true,
          backgroundColor: colors.surface,
          elevation: 0,
          toolbarHeight: 56,
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _handleBack,
          ),
        ),
        child: Consumer<MessagingProvider>(
          builder: (context, provider, child) {
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 600),
              switchInCurve: Curves.easeOutQuart,
              child: _buildBody(context, provider),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, MessagingProvider provider) {
    final colors = Theme.of(context).colorScheme;

    // Combine all social activity sources
    final requestItems = widget.campOnly
        ? const <MessageRequest>[]
        : provider.requestNotifications;
    final genericItems = widget.campOnly
        ? _groupCampActivity(
            provider.notificationEvents
                .where((event) {
                  final type = event['type']?.toString().toLowerCase() ?? '';
                  return type.startsWith('campfire_') ||
                      type.startsWith('tale_') ||
                      type.startsWith('camp_');
                })
                .toList(growable: false),
          )
        : provider.notificationEvents;

    final List<dynamic> allItems = [...requestItems, ...genericItems];
    allItems.sort((a, b) {
      final timeA = a is MessageRequest
          ? (a.respondedAt ?? a.createdAt)
          : (a['timestamp'] as DateTime);
      final timeB = b is MessageRequest
          ? (b.respondedAt ?? b.createdAt)
          : (b['timestamp'] as DateTime);
      return timeB.compareTo(timeA);
    });

    if (allItems.isEmpty) {
      return RefreshIndicator(
        onRefresh: provider.refreshNotifications,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: _buildEmptyState(context, key: const ValueKey('empty')),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: provider.refreshNotifications,
      displacement: 100,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) =>
            _onScrollNotification(notification, provider),
        child: ListView.separated(
          key: const ValueKey('content'),
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          itemCount:
              allItems.length +
              (provider.isLoadingMoreNotifications ||
                      !provider.hasMoreNotifications
                  ? 1
                  : 0),
          separatorBuilder: (context, index) => const SizedBox(height: 2),
          itemBuilder: (context, index) {
            if (index >= allItems.length) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: provider.isLoadingMoreNotifications
                      ? const CircularProgressIndicator()
                      : const Text('No more updates'),
                ),
              );
            }
            final rawItem = allItems[index];

            String title = '';
            String subtitle = '';
            String? avatarUrl;
            IconData icon = Icons.info_outline_rounded;
            Widget? customIcon;
            Color color = colors.primary;
            DateTime timestamp;
            VoidCallback? onTap;
            Map<String, String>? details;

            if (rawItem is MessageRequest) {
              timestamp = rawItem.respondedAt ?? rawItem.createdAt;
              final isReceived = provider.receivedRequests.any(
                (r) => r.id == rawItem.id,
              );
              avatarUrl = rawItem.profileUrl;

              if (isReceived) {
                switch (rawItem.status) {
                  case RequestStatus.pending:
                    title = 'New Request';
                    subtitle =
                        '${rawItem.displayName} wants to connect with you.';
                    icon = Icons.person_add_rounded;
                    onTap = () => _openRequestProfile(rawItem, received: true);
                    break;
                  case RequestStatus.accepted:
                    title = 'Request Accepted';
                    subtitle =
                        'You are now connected with ${rawItem.displayName}.';
                    icon = Icons.person_add_alt_1_rounded;
                    color = AppColors.success;
                    onTap = () => _openRequestChat(rawItem, received: true);
                    break;
                  case RequestStatus.declined:
                    title = 'Request Declined';
                    subtitle =
                        'You declined a request from ${rawItem.displayName}.';
                    icon = Icons.person_remove_rounded;
                    color = colors.error;
                    break;
                  case RequestStatus.withdrawn:
                    title = 'Request Withdrawn';
                    subtitle = '${rawItem.displayName} withdrew their request.';
                    icon = Icons.undo_rounded;
                    color = colors.onSurfaceVariant;
                    break;
                }
              } else {
                switch (rawItem.status) {
                  case RequestStatus.accepted:
                    title = 'Connection Confirmed';
                    subtitle =
                        '${rawItem.receiverDisplayName ?? rawItem.receiverWalletAddress} accepted your request!';
                    icon = Icons.person_add_alt_1_rounded;
                    color = AppColors.success;
                    onTap = () => _openRequestChat(rawItem, received: false);
                    break;
                  case RequestStatus.declined:
                    title = 'Request Declined';
                    subtitle =
                        '${rawItem.receiverDisplayName ?? rawItem.receiverWalletAddress} declined your request.';
                    icon = Icons.person_remove_rounded;
                    color = colors.error;
                    break;
                  case RequestStatus.withdrawn:
                    title = 'Request Canceled';
                    subtitle =
                        'You withdrew your request to ${rawItem.receiverDisplayName ?? rawItem.receiverWalletAddress}.';
                    icon = Icons.undo_rounded;
                    color = colors.onSurfaceVariant;
                    break;
                  case RequestStatus.pending:
                    title = 'Request Sent';
                    subtitle =
                        'Your connection request is waiting for a response.';
                    icon = Icons.outgoing_mail;
                    color = colors.primary;
                    break;
                }
              }
            } else {
              // Generic Activity
              title = rawItem['title'];
              subtitle = rawItem['message'];
              // Camp activity rows carry the target and actor identifiers
              // returned by the API. Open that target instead of dropping the
              // user on a generic notification screen.
              onTap = _activityDestination(context, rawItem);
              final interactionKind = switch (rawItem['type']?.toString()) {
                'tale_upvote' => 'upvotes',
                'tale_downvote' => 'downvotes',
                'tale_comment' || 'tale_reply' => 'comments',
                'tale_retell' => 'retells',
                'tale_cotell' => 'cotells',
                _ => null,
              };
              if (interactionKind != null) {
                onTap = () =>
                    _showInteractionActors(context, rawItem, interactionKind);
              }
              final activityCount = rawItem['_activityCount'] as int? ?? 1;
              if (activityCount > 1) {
                final actors =
                    (rawItem['_activityActors'] as List<String>? ?? [])
                        .take(2)
                        .join(' and ');
                final extra = activityCount > 2
                    ? ' and ${activityCount - 2} others'
                    : '';
                title = '$actors$extra reacted to your Tale';
                subtitle = '$activityCount reactions on the same Tale';
              }
              timestamp = rawItem['timestamp'];
              icon = rawItem['icon'] ?? Icons.notifications_rounded;
              avatarUrl =
                  (rawItem['avatarUrl'] ??
                          rawItem['avatar_url'] ??
                          rawItem['actorAvatarUrl'] ??
                          rawItem['actor_avatar_url'])
                      ?.toString();

              final colorName = rawItem['color'];
              if (colorName == 'amber') color = colors.primary;
              if (colorName == 'indigo') color = colors.primary;
              if (colorName == 'green') color = AppColors.success;

              if (rawItem['type'] == 'tip_received' ||
                  rawItem['type'] == 'tip_sent') {
                final metadata = rawItem['metadata'] is Map
                    ? Map<String, dynamic>.from(rawItem['metadata'])
                    : <String, dynamic>{};
                final isRecipient =
                    rawItem['type'] != 'tip_sent' &&
                    rawItem['isRecipient'] != false;
                final transactionHash = metadata['hash']?.toString();
                final network = metadata['network']?.toString();
                final amountText = _tipAmountText(metadata);
                final counterpartyName = TipDisplay.person(
                  username: rawItem['username']?.toString(),
                  displayName: rawItem['displayName']?.toString(),
                );

                final groupedItems = rawItem['tipItems'] is List
                    ? (rawItem['tipItems'] as List).whereType<Map>().toList()
                    : const <Map>[];
                final isGrouped = groupedItems.length > 1;
                final people = groupedItems
                    .map(
                      (item) => TipDisplay.person(
                        username: item['username']?.toString(),
                        displayName: item['displayName']?.toString(),
                      ),
                    )
                    .where((name) => name != 'Griot user')
                    .toSet()
                    .toList();

                details = {
                  if (isGrouped)
                    'Summary':
                        '${groupedItems.length} tips in one blockchain transaction',
                  isRecipient ? 'Sent by' : 'Sent to': counterpartyName,
                  if (isGrouped && people.isNotEmpty)
                    'Participants': people.join(', '),
                  if (amountText.isNotEmpty) 'Amount': amountText,
                  if (_tipAssetLabel(metadata).isNotEmpty)
                    'Asset': _tipAssetLabel(metadata),
                  if (network != null && network.isNotEmpty) 'Network': network,
                  if (transactionHash != null && transactionHash.isNotEmpty)
                    'Transaction': _shortAddress(transactionHash),
                };

                if (isGrouped) {
                  for (var index = 0; index < groupedItems.length; index++) {
                    final item = groupedItems[index];
                    final itemMetadata = item['metadata'] is Map
                        ? Map<String, dynamic>.from(item['metadata'])
                        : <String, dynamic>{};
                    final itemAmount = _tipAmountText(itemMetadata);
                    final itemName = TipDisplay.person(
                      username: item['username']?.toString(),
                      displayName: item['displayName']?.toString(),
                    );
                    details['${index + 1}. $itemName'] = [
                      if (itemAmount.isNotEmpty) itemAmount,
                    ].join(' ');
                  }
                }
                customIcon = Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    rawItem['isRecipient'] == false
                        ? Icons.north_east_rounded
                        : Icons.volunteer_activism_outlined,
                    size: 20,
                    color: color,
                  ),
                );
              } else if (rawItem['type'] == 'mining') {
                onTap = () => context.push('/miner');
              } else if (rawItem['type'] == 'subscription') {
                onTap = () => context.push('/settings/griot-plus');
              } else if (rawItem['type'] == 'message_request') {
                final userId = rawItem['counterpartyUserId']?.toString();
                if (userId != null && userId.isNotEmpty) {
                  final user = ChatUser(
                    id: userId,
                    walletAddress:
                        rawItem['counterpartyWalletAddress']?.toString() ?? '',
                    username: rawItem['username']?.toString(),
                    displayName: rawItem['displayName']?.toString(),
                    profileUrl: avatarUrl,
                    timestamp: timestamp,
                  );
                  onTap = () => context.push('/user/profile', extra: user);
                }
              }
            }

            final isNew = timestamp.isAfter(
              _visitTime ?? DateTime.fromMillisecondsSinceEpoch(0),
            );

            return _buildActivityTile(
                  context,
                  icon: icon,
                  customIcon: customIcon,
                  color: color,
                  title: title,
                  subtitle: subtitle,
                  time: timestamp,
                  onTap: onTap,
                  isNew: isNew,
                  avatarUrl: avatarUrl,
                  details: details,
                  isExpanded:
                      details != null &&
                      _expandedTipIds.contains(rawItem['id']?.toString()),
                  onToggleDetails: details == null
                      ? null
                      : () {
                          final id = rawItem['id']?.toString();
                          if (id == null) return;
                          setState(() {
                            if (!_expandedTipIds.add(id)) {
                              _expandedTipIds.remove(id);
                            }
                          });
                        },
                )
                .animate()
                .fadeIn(duration: 400.ms, delay: (index * 50).ms)
                .slideY(begin: 0.05, end: 0, curve: Curves.easeOutQuad);
          },
        ),
      ),
    );
  }

  Widget _buildActivityTile(
    BuildContext context, {
    IconData? icon,
    Widget? customIcon,
    required Color color,
    required String title,
    required String subtitle,
    required DateTime time,
    required VoidCallback? onTap,
    bool isPlaceholder = false,
    bool isNew = false,
    String? avatarUrl,
    Map<String, String>? details,
    bool isExpanded = false,
    VoidCallback? onToggleDetails,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        elevation: isNew ? 5 : 3,
        shadowColor: (isNew ? color : colors.primary).withValues(
          alpha: Theme.of(context).brightness == Brightness.dark ? 0.34 : 0.18,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onToggleDetails ?? onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border(
                top: BorderSide(
                  color: (isNew ? color : colors.primary).withValues(
                    alpha: 0.15,
                  ),
                  width: 1.2,
                ),
                bottom: BorderSide(
                  color: (isNew ? color : colors.primary).withValues(
                    alpha: 0.15,
                  ),
                  width: 1.2,
                ),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Stack(
                      children: [
                        if (avatarUrl != null && avatarUrl.isNotEmpty)
                          GriotAvatar(
                            avatarUrl: avatarUrl,
                            radius: 22,
                            backgroundColor: color.withValues(alpha: 0.1),
                            iconColor: color,
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child:
                                customIcon ??
                                Icon(icon, color: color, size: 20),
                          ),
                        if (isNew)
                          Positioned(
                            right: 0,
                            top: 0,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colors.surface,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  style: TextStyle(
                                    fontWeight: isNew
                                        ? FontWeight.w900
                                        : FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              if (isNew)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'NEW',
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 8,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: colors.onSurfaceVariant.withValues(
                                alpha: isNew ? 0.9 : 0.7,
                              ),
                              fontSize: 13,
                              fontWeight: isNew
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          isPlaceholder ? '--' : _formatTime(time),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: colors.onSurfaceVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                        if (details != null) ...[
                          const SizedBox(height: 4),
                          Icon(
                            isExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                if (details != null && isExpanded) ...[
                  const SizedBox(height: 12),
                  Divider(color: colors.outline.withValues(alpha: 0.12)),
                  const SizedBox(height: 4),
                  ...details.entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 92,
                            child: Text(
                              entry.key,
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              entry.value,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _shortAddress(String value) {
    if (value.length <= 6) return value;
    return '${value.substring(0, 3)}…${value.substring(value.length - 3)}';
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    return DateFormat('MMM d').format(time);
  }

  Widget _buildEmptyState(BuildContext context, {Key? key}) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      key: key,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.05),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.notifications_none_rounded,
              size: 64,
              color: colors.primary.withValues(alpha: 0.2),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            widget.campOnly ? 'No Camp updates' : 'No Updates',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          Text(
            widget.campOnly
                ? 'Campfire and Tale activity will appear here.'
                : 'New requests, tips, and alerts will appear here.',
            style: TextStyle(
              color: colors.onSurfaceVariant.withValues(alpha: 0.6),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
// Restore from Unicode escapes
