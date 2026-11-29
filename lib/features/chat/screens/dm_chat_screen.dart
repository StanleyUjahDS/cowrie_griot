import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:griot_cowrie/features/users/providers/user_provider.dart';
import 'package:griot_cowrie/features/users/models/user_model.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../core/services/notification_service.dart';
import '../../../../core/services/push_notification_service.dart';
import '../../../core/ui/widgets/griot_loader.dart';
import '../../../core/ui/scaffolds/gradient_scaffold.dart';
import '../../../core/ui/widgets/griot_avatar.dart';
import '../../../core/ui/widgets/griot_plus_badge.dart';
import '../../../core/ui/widgets/griot_pioneer_badge.dart';
import '../models/chat_message.dart';
import '../models/chat_user.dart';
import '../models/conversation_model.dart';
import '../providers/messaging_provider.dart';
import '../services/messaging_api_service.dart';
import '../services/chat_draft_store.dart';
import '../widgets/chatting/attachment_sheet.dart';
import '../widgets/chatting/media_preview_sheet.dart';
import '../widgets/chatting/sticker_picker_sheet.dart';
import '../widgets/chatting/day_separator.dart';
import '../widgets/chatting/message_bubble.dart';
import '../widgets/chatting/reply_swipe.dart';
import '../widgets/chatting/message_input.dart';
import '../widgets/chatting/pinned_messages_banner.dart';
import '../widgets/chat_loading.dart';
import '../widgets/chatting/tip_sheet.dart';
import '../widgets/chatting/voice_recording_sheet.dart';
import '../widgets/conversation_call_button.dart';
import '../widgets/conversation_notification_settings_sheet.dart';
import '../widgets/chat_wallpaper.dart';

class DMChatScreen extends StatefulWidget {
  final String? userId;
  final String? conversationId;
  final Conversation? initialConversation;
  final ChatUser? initialUser;
  final String? initialMessageId;
  final Map<String, dynamic>? initialStoryReply;

  const DMChatScreen({
    super.key,
    this.userId,
    this.conversationId,
    this.initialConversation,
    this.initialUser,
    this.initialMessageId,
    this.initialStoryReply,
  });

  @override
  State<DMChatScreen> createState() => _DMChatScreenState();
}

class _MessageSearchEmptyState extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const _MessageSearchEmptyState({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: colors.primary.withValues(alpha: .7)),
            const SizedBox(height: 14),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _DMChatScreenState extends State<DMChatScreen> {
  final TextEditingController controller = TextEditingController();
  final ScrollController scrollController = ScrollController();
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};

  String? _conversationId;
  Conversation? _conversation;
  ChatMessage? _replyingTo;
  ChatMessage? _editingMessage;
  Timer? _typingTimer;
  Timer? _draftSaveTimer;
  Timer? _highlightTimer;
  String? _highlightedMessageId;
  bool _lastTypingState = false;
  bool _showScrollToBottom = false;
  DateTime? _visibleMessageDate;
  bool _dateUpdateScheduled = false;
  bool _showVisibleDateHeader = false;
  // Prevent reverse-list pagination from retriggering on every layout tick
  // while the viewport remains at the loading edge.
  bool _paginationEdgeArmed = true;
  Timer? _visibleDateHeaderTimer;
  Timer? _scrollToBottomTimer;
  bool _loading = false;
  int _initialUnreadCount = 0;
  bool _newMessagesIndicatorArmed = false;
  String _message = '';
  final ChatDraftStore _draftStore = const ChatDraftStore();
  String? _draftRestoredFor;
  MessagingProvider? _messagingProvider;
  Map<String, dynamic>? _storyReplyData;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Keep the provider reference before teardown. Looking it up from
    // `context` in dispose() is unsafe because the element is already being
    // removed from the widget tree at that point.
    _messagingProvider ??= context.read<MessagingProvider>();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MessagingProvider>().markNotificationsSeen();
    });
    controller.addListener(_onComposerChanged);
    scrollController.addListener(_onScrollChanged);
    _conversationId = widget.conversationId ?? widget.initialConversation?.id;
    _conversation = widget.initialConversation;
    _initialUnreadCount = widget.initialConversation?.unreadCount ?? 0;
    _storyReplyData = widget.initialStoryReply == null
        ? null
        : Map<String, dynamic>.from(widget.initialStoryReply!);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final provider = Provider.of<MessagingProvider>(context, listen: false);
      if (_conversationId != null) {
        await _initConversationById(_conversationId!);
        if (mounted && widget.initialMessageId != null) {
          await provider.loadMessagesIfStale(_conversationId!);
          await _jumpToMessage(widget.initialMessageId!);
        }
      } else if (widget.userId != null) {
        _initDirectConversation();
      }
      // The status viewer opens this screen with a pre-filled reply. Apply it
      // once the route has mounted as well as after the conversation is ready;
      // this covers both existing and newly-created conversations.
      _applyInitialStoryReply();
      provider.loadTipConfig();
      if (widget.initialMessageId == null) {
        Future.delayed(
          const Duration(milliseconds: 700),
          _positionAtUnreadBoundary,
        );
      }
    });
  }

  void _positionAtUnreadBoundary() {
    if (!mounted || !scrollController.hasClients || _conversation == null) {
      return;
    }
    final unread = _conversation!.unreadCount;
    if (unread <= 0) return;
    final target = (unread * 76.0).clamp(
      0.0,
      scrollController.position.maxScrollExtent,
    );
    // The message list is reverse-rendered and message bubbles have variable
    // heights. A short animated settle is less jarring than jumping while the
    // first page is still being laid out.
    scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
    if (mounted) {
      setState(() {
        _showScrollToBottom = true;
        _newMessagesIndicatorArmed = true;
      });
    }
  }

  void _clearNewMessagesIndicatorIfRead() {
    if (!_newMessagesIndicatorArmed ||
        _initialUnreadCount <= 0 ||
        !scrollController.hasClients ||
        scrollController.offset > 24) {
      return;
    }
    setState(() {
      _initialUnreadCount = 0;
      _newMessagesIndicatorArmed = false;
    });
  }

  void _closeConversation() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/chat?tab=direct');
    }
  }

  Future<void> _initConversationById(String conversationId) async {
    unawaited(
      PushNotificationService.instance.clearConversationNotifications(
        conversationId,
      ),
    );
    await _restoreDraft(conversationId);
    _applyInitialStoryReply();
    if (!mounted) return;
    final provider = Provider.of<MessagingProvider>(context, listen: false);
    final apiService = context.read<MessagingApiService>();
    provider.joinConversation(conversationId);
    await provider.loadMessagesIfStale(conversationId);
    provider.loadPinnedMessages(conversationId);

    if (_conversation == null) {
      if (!mounted) return;
      try {
        final conversation = await apiService.getConversation(conversationId);
        if (mounted) {
          final existingOtherUser = _conversation?.otherUser;
          setState(() {
            _conversation =
                conversation.otherUser == null && existingOtherUser != null
                ? conversation.copyWith(otherUser: existingOtherUser)
                : conversation;
            if (_initialUnreadCount == 0) {
              _initialUnreadCount = conversation.unreadCount;
            }
          });
        }
      } catch (e) {
        debugPrint('Failed to load conversation details: $e');
      }
    }

    var participant = _conversation?.otherUser;
    if (participant == null) {
      try {
        participant = await apiService.getOtherDirectUser(conversationId);
        if (mounted) {
          setState(() {
            _conversation = _conversation?.copyWith(otherUser: participant);
          });
        }
      } catch (error) {
        debugPrint('Failed to load DM participant: $error');
      }
    }
    // The conversation shell and cached participant are ready to show now.
    // Refreshing the avatar/relationship must not block the first frame.
    if (participant != null) {
      unawaited(_hydrateOtherUserProfile(participant));
    }
    _applyInitialStoryReply();
  }

  /// Conversation lists may contain an expired signed avatar URL from the
  /// local cache. Refresh the participant profile when opening a DM so the
  /// header always receives the current backend URL.
  Future<void> _hydrateOtherUserProfile(ChatUser participant) async {
    try {
      final profile = await context
          .read<UserProvider>()
          .userApiService
          .getUserById(participant.id);
      if (!mounted) return;

      final refreshed = participant.copyWith(
        username: profile.username ?? participant.username,
        displayName: profile.displayName ?? participant.displayName,
        profileUrl: profile.avatarUrl ?? participant.profileUrl,
        bio: profile.bio ?? participant.bio,
        relationshipStatus:
            profile.relationshipStatus ?? participant.relationshipStatus,
        isPlus: profile.isPlus || participant.isPlus,
      );
      setState(() {
        final current = _conversation;
        if (current == null) return;
        _conversation = current.copyWith(otherUser: refreshed);
      });
    } catch (error) {
      debugPrint('Failed to refresh DM participant profile: $error');
    }
  }

  Future<void> _initDirectConversation() async {
    if (widget.initialUser != null) {
      setState(() {
        _conversation = Conversation(
          id: '',
          type: ConversationType.dm,
          otherUser: widget.initialUser,
          memberIds: [],
          updatedAt: DateTime.now(),
          createdAt: DateTime.now(),
        );
      });
    }

    try {
      final provider = Provider.of<MessagingProvider>(context, listen: false);
      final conversation = await provider.startDirectChat(
        widget.userId!,
        otherUser: widget.initialUser,
      );
      if (mounted) {
        setState(() {
          _conversationId = conversation.id;
          _conversation =
              conversation.otherUser == null && widget.initialUser != null
              ? conversation.copyWith(otherUser: widget.initialUser)
              : conversation;
        });
        await _restoreDraft(conversation.id);
        _applyInitialStoryReply();
        final participant = _conversation?.otherUser;
        if (participant != null) {
          // Do not hold the DM open animation on a second profile request.
          unawaited(_hydrateOtherUserProfile(participant));
        }
        provider.joinConversation(conversation.id);
        unawaited(provider.loadMessagesIfStale(conversation.id));
      }
    } catch (e) {
      if (mounted) {
        NotificationService.showError(context, 'Failed to connect to chat: $e');
      }
    }
  }

  void _applyInitialStoryReply() {
    final initialText =
        _storyReplyData?['initialText']?.toString().trim() ?? '';
    if (initialText.isEmpty || controller.text.isNotEmpty) return;
    controller.value = TextEditingValue(
      text: initialText,
      selection: TextSelection.collapsed(offset: initialText.length),
    );
  }

  @override
  void dispose() {
    _scrollToBottomTimer?.cancel();
    _visibleDateHeaderTimer?.cancel();
    _typingTimer?.cancel();
    _draftSaveTimer?.cancel();
    if (_conversationId != null && controller.text.trim().isNotEmpty) {
      unawaited(_draftStore.write(_conversationId!, controller.text));
    }
    _highlightTimer?.cancel();
    if (_conversationId != null) {
      try {
        final provider = _messagingProvider;
        provider?.setTyping(_conversationId!, false);
        provider?.leaveConversation(_conversationId!);
      } catch (e) {
        debugPrint('MessagingProvider was already disposed: $e');
      }
    }
    controller.removeListener(_onComposerChanged);
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Future<void> _jumpToMessage(String messageId) async {
    final conversationId = _conversationId;
    if (conversationId == null) return;
    final provider = context.read<MessagingProvider>();

    for (var attempt = 0; attempt < 3; attempt++) {
      final messages = provider.getMessagesForConversation(conversationId);
      final index = messages.indexWhere((item) => item.id == messageId);
      if (index >= 0) {
        _highlightTimer?.cancel();
        if (mounted) setState(() => _highlightedMessageId = messageId);

        final targetContext = _messageKeys[messageId]?.currentContext;
        if (targetContext != null && targetContext.mounted) {
          await Scrollable.ensureVisible(
            targetContext,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            alignment: 0.45,
          );
        } else if (scrollController.hasClients) {
          final estimated = (index * 96.0)
              .clamp(
                scrollController.position.minScrollExtent,
                scrollController.position.maxScrollExtent,
              )
              .toDouble();
          await scrollController.animateTo(
            estimated,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
          await Future<void>.delayed(const Duration(milliseconds: 50));
          final builtContext = _messageKeys[messageId]?.currentContext;
          if (builtContext != null && builtContext.mounted) {
            await Scrollable.ensureVisible(
              builtContext,
              duration: const Duration(milliseconds: 180),
              alignment: 0.45,
            );
          }
        }

        _highlightTimer = Timer(const Duration(seconds: 2), () {
          if (mounted && _highlightedMessageId == messageId) {
            setState(() => _highlightedMessageId = null);
          }
        });
        return;
      }
      await provider.loadMessages(conversationId);
    }

    if (mounted) {
      NotificationService.showInfo(
        context,
        'The original message is no longer available.',
      );
    }
  }

  Future<void> _showMessageSearch() async {
    final id = _conversationId;
    if (id == null) return;
    final provider = context.read<MessagingProvider>();
    final messages = provider.getMessagesForConversation(id);
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        var query = '';
        var visibleCount = 40;
        return StatefulBuilder(
          builder: (context, setState) {
            final results = messages
                .where(
                  (m) => '${m.text} ${m.previewText}'.toLowerCase().contains(
                    query.toLowerCase().trim(),
                  ),
                )
                .toList(growable: false);
            return Dialog.fullscreen(
              child: Scaffold(
                appBar: AppBar(
                  title: const Text('Search messages'),
                  leading: IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(dialogContext),
                  ),
                ),
                body: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                  child: Column(
                    children: [
                      TextField(
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Search this conversation',
                          prefixIcon: Icon(Icons.search_rounded),
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(18)),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (value) => setState(() {
                          query = value;
                          visibleCount = 40;
                        }),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: query.trim().isEmpty
                            ? const _MessageSearchEmptyState(
                                title: 'Search this conversation',
                                subtitle:
                                    'Find messages, files and shared text.',
                                icon: Icons.manage_search_rounded,
                              )
                            : results.isEmpty
                            ? const _MessageSearchEmptyState(
                                title: 'No messages found',
                                subtitle: 'Try a different word or phrase.',
                                icon: Icons.search_off_rounded,
                              )
                            : ListView.builder(
                                itemCount:
                                    results.take(visibleCount).length +
                                    (results.length > visibleCount ? 1 : 0),
                                itemBuilder: (_, index) {
                                  if (index >= visibleCount) {
                                    return Center(
                                      child: TextButton.icon(
                                        onPressed: () => setState(() {
                                          visibleCount += 40;
                                        }),
                                        icon: const Icon(
                                          Icons.expand_more_rounded,
                                        ),
                                        label: Text(
                                          'View more (${results.length - visibleCount} remaining)',
                                        ),
                                      ),
                                    );
                                  }
                                  final result = results[index];
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.chat_bubble_outline_rounded,
                                      ),
                                      title: Text(
                                        result.previewText,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${result.createdAt.hour.toString().padLeft(2, '0')}:${result.createdAt.minute.toString().padLeft(2, '0')}',
                                      ),
                                      onTap: () => Navigator.pop(
                                        dialogContext,
                                        result.id,
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    if (selected != null && mounted) await _jumpToMessage(selected);
  }

  void _onComposerChanged() {
    final text = controller.text.trim();
    final isTyping = text.isNotEmpty;
    if (isTyping != _lastTypingState) {
      _lastTypingState = isTyping;
      if (_conversationId != null) {
        context.read<MessagingProvider>().setTyping(_conversationId!, isTyping);
      }
    }
    _typingTimer?.cancel();
    if (isTyping) {
      _typingTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && _lastTypingState) {
          _lastTypingState = false;
          if (_conversationId != null) {
            context.read<MessagingProvider>().setTyping(
              _conversationId!,
              false,
            );
          }
        }
      });
    }
    if (mounted) setState(() {});
    _scheduleDraftSave();
  }

  Future<void> _restoreDraft(String conversationId) async {
    if (_draftRestoredFor == conversationId || controller.text.isNotEmpty) {
      return;
    }
    _draftRestoredFor = conversationId;
    final draft = await _draftStore.read(conversationId);
    if (!mounted ||
        draft == null ||
        draft.isEmpty ||
        controller.text.isNotEmpty) {
      return;
    }
    controller.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  void _scheduleDraftSave() {
    final conversationId = _conversationId;
    if (conversationId == null || conversationId.isEmpty) return;
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 350), () {
      unawaited(_draftStore.write(conversationId, controller.text));
    });
  }

  void _onScrollChanged() {
    if (!scrollController.hasClients) return;
    _clearNewMessagesIndicatorIfRead();
    final conversationId = _conversationId;
    final nearPaginationEdge = scrollController.position.extentAfter < 500;
    if (!nearPaginationEdge) _paginationEdgeArmed = true;
    if (conversationId != null &&
        nearPaginationEdge &&
        _paginationEdgeArmed &&
        _messagingProvider?.hasMoreMessages(conversationId) == true &&
        _messagingProvider?.isLoadingMessages(conversationId) != true) {
      _paginationEdgeArmed = false;
      unawaited(_messagingProvider!.loadMessages(conversationId));
    }
    _visibleDateHeaderTimer?.cancel();
    if (!_showVisibleDateHeader) {
      setState(() => _showVisibleDateHeader = true);
    }
    _visibleDateHeaderTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _showVisibleDateHeader = false);
    });
    // Since reverse: true, 0 is bottom.
    // If offset > 400, user has scrolled up significantly.
    final bool show = scrollController.offset > 400;
    if (show != _showScrollToBottom) {
      setState(() => _showScrollToBottom = show);
    }
    _scheduleVisibleDateUpdate();
  }

  void _scheduleVisibleDateUpdate() {
    if (_dateUpdateScheduled) return;
    _dateUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dateUpdateScheduled = false;
      if (!mounted) return;
      final messages = _messagingProvider?.getMessagesForConversation(
        _conversationId ?? '',
      );
      if (messages == null || messages.isEmpty) return;
      final viewportTop = MediaQuery.paddingOf(context).top + kToolbarHeight;
      DateTime? candidate;
      double candidateTop = double.infinity;
      DateTime? fallback;
      double fallbackBottom = -double.infinity;
      for (final message in messages) {
        final renderObject = _messageKeys[message.id]?.currentContext
            ?.findRenderObject();
        if (renderObject is! RenderBox || !renderObject.hasSize) continue;
        final offset = renderObject.localToGlobal(Offset.zero);
        final top = offset.dy;
        final bottom = top + renderObject.size.height;
        if (bottom > fallbackBottom) {
          fallbackBottom = bottom;
          fallback = message.createdAt;
        }
        if (bottom >= viewportTop && top < candidateTop) {
          candidateTop = top;
          candidate = message.createdAt;
        }
      }
      final next = candidate ?? fallback;
      if (next != null &&
          (_visibleMessageDate == null ||
              !DateUtils.isSameDay(_visibleMessageDate, next))) {
        setState(() => _visibleMessageDate = next);
      }
    });
  }

  bool get _hasText => controller.text.trim().isNotEmpty;

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _scrollToBottom() {
    _scrollToBottomTimer?.cancel();
    _scrollToBottomTimer = Timer(const Duration(milliseconds: 100), () {
      if (!mounted || !scrollController.hasClients) return;
      try {
        if (scrollController.offset <= 2) return;
        unawaited(
          scrollController.animateTo(
            scrollController.position.minScrollExtent,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          ),
        );
      } catch (_) {
        // The route may be removed between the delayed callback and attach.
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = controller.text.trim();
    if (text.isEmpty) return;
    if (text.length > 4000) return;

    final provider = Provider.of<MessagingProvider>(context, listen: false);

    if (_editingMessage != null) {
      final message = _editingMessage!;
      if (text == message.text) {
        _cancelEditing();
        return;
      }
      try {
        await provider.editMessage(message.id, text);
        if (mounted) {
          _cancelEditing();
          NotificationService.showSuccess(context, 'Message edited');
        }
      } catch (_) {
        if (mounted) {
          NotificationService.showError(context, 'Could not edit message');
        }
      }
      return;
    }

    // If conversation is still being initialized, we wait or try to get it.
    String? conversationId = _conversationId;
    if (conversationId == null) {
      if (mounted) {
        setState(() {
          _loading = true; // We should add this bool to state
          _message = 'Initializing chat...'; // And this string
        });
      }
      try {
        if (widget.userId != null) {
          final conv = await provider.startDirectChat(widget.userId!);
          conversationId = conv.id;
          if (mounted) {
            final participant = _conversation?.otherUser ?? widget.initialUser;
            setState(() {
              _conversationId = conv.id;
              _conversation = conv.otherUser == null && participant != null
                  ? conv.copyWith(otherUser: participant)
                  : conv;
            });
          }
        }
      } catch (e) {
        if (mounted) {
          NotificationService.showError(context, 'Failed to start chat: $e');
          setState(() => _loading = false);
        }
        return;
      }
    }

    if (conversationId == null) return;

    final replyId = _replyingTo?.id;
    setState(() {
      _replyingTo = null;
      _loading = false;
    });

    try {
      final storyReply = _storyReplyData == null
          ? null
          : Map<String, dynamic>.from(_storyReplyData!);
      storyReply?.remove('initialText');
      await provider.sendMessage(
        conversationId,
        text,
        replyToMessageId: replyId,
        tipData: _storyReplyData == null ? null : {'storyReply': storyReply!},
      );
      controller.clear();
      _storyReplyData = null;
      await _draftStore.clear(conversationId);
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        String errorMsg = 'Message failed to send';
        if (e.toString().contains('403')) {
          errorMsg = 'You are no longer friends or have been blocked.';
        }
        NotificationService.showError(context, errorMsg);
      }
    }
  }

  void _beginEditing(ChatMessage message) {
    setState(() {
      _editingMessage = message;
      _replyingTo = null;
      controller.text = message.text;
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
    });
  }

  void _cancelEditing() {
    if (!mounted) return;
    setState(() {
      _editingMessage = null;
      controller.clear();
    });
  }

  void _showChatOptionsSheet(
    Conversation conversation,
    MessagingProvider provider,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final otherUser = conversation.otherUser;
    final isBlocked =
        otherUser != null && provider.blockedUserIds.contains(otherUser.id);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border(
            top: BorderSide(
              color: colorScheme.primary.withValues(alpha: 0.6),
              width: 1.5,
            ),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 24),
                decoration: BoxDecoration(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              _buildOptionTile(
                icon: Icons.search_rounded,
                label: 'Search Messages',
                onTap: () {
                  Navigator.pop(context);
                  _showMessageSearch();
                },
              ),
              _buildOptionTile(
                icon: Icons.notifications_off_outlined,
                label: 'Message notifications',
                onTap: () {
                  Navigator.pop(context);
                  if (_conversationId != null) {
                    showConversationNotificationSettingsSheet(
                      this.context,
                      conversationId: _conversationId!,
                    );
                  }
                },
              ),
              _buildOptionTile(
                icon: Icons.person_outline_rounded,
                label: 'View Profile',
                onTap: () {
                  Navigator.pop(context);
                  if (otherUser != null) {
                    context.push(
                      '/user/profile',
                      extra: otherUser.toUserModel(),
                    );
                  }
                },
              ),
              _buildOptionTile(
                icon: Icons.volunteer_activism_outlined,
                label: 'Tip User',
                onTap: () {
                  Navigator.pop(context);
                  TipSheet.show(
                    context,
                    recipients: otherUser != null ? [otherUser] : [],
                    conversationId: _conversationId,
                    conversationType: ConversationType.dm,
                  );
                },
              ),
              _buildOptionTile(
                icon: Icons.cleaning_services_outlined,
                label: 'Clear Chat',
                color: colorScheme.error,
                onTap: () {
                  Navigator.pop(context);
                  _handleClearChat(provider);
                },
              ),
              _buildOptionTile(
                icon: isBlocked ? Icons.block_flipped : Icons.block_rounded,
                label: isBlocked ? 'Unblock User' : 'Block User',
                color: colorScheme.error,
                onTap: () {
                  Navigator.pop(context);
                  _handleBlockUser(otherUser, provider);
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleClearChat(MessagingProvider provider) async {
    final conversationId = _conversationId;
    if (conversationId == null || conversationId.trim().isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear chat?'),
        content: const Text(
          'This clears the messages from your view only. The other person will keep their copy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear chat'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await provider.clearDirectMessages(conversationId);
      if (mounted) NotificationService.showSuccess(context, 'Chat cleared');
    } catch (_) {
      if (mounted) {
        NotificationService.showError(context, 'Failed to clear chat');
      }
    }
  }

  Future<void> _handleBlockUser(
    ChatUser? otherUser,
    MessagingProvider provider,
  ) async {
    if (otherUser == null) return;
    final isBlocked = provider.blockedUserIds.contains(otherUser.id);
    try {
      if (isBlocked) {
        await provider.unblockUser(otherUser.id);
        if (mounted) {
          NotificationService.showSuccess(context, 'User unblocked');
        }
      } else {
        await provider.blockUser(otherUser.id);
        if (mounted) {
          NotificationService.showSuccess(context, 'User blocked');
        }
      }
    } catch (e) {
      if (mounted) {
        NotificationService.showError(context, 'Failed to update block status');
      }
    }
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: color ?? colorScheme.primary),
      title: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
      onTap: onTap,
    );
  }

  Widget _buildAvatar(Conversation? conversation, MessagingProvider provider) {
    final colorScheme = Theme.of(context).colorScheme;
    final otherUser = conversation?.otherUser;
    final bool isOnline =
        (otherUser != null && provider.presenceMap[otherUser.id] == true) ||
        (otherUser?.isOnline ?? false);

    return Stack(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                colorScheme.primary.withValues(alpha: 0.25),
                colorScheme.primary.withValues(alpha: 0.05),
              ],
            ),
            border: Border.all(
              color: colorScheme.primary.withValues(alpha: 0.20),
            ),
          ),
          child: GriotAvatar(
            avatarUrl: otherUser?.profileUrl,
            radius: 22,
            backgroundColor: Colors.transparent,
          ),
        ),
        if (isOnline)
          Positioned(
            right: 1,
            bottom: 1,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
                border: Border.all(color: colorScheme.surface, width: 2),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final canPopRoute = context.canPop();

    return PopScope(
      canPop: canPopRoute,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && context.mounted) context.go('/chat?tab=direct');
      },
      child: Consumer<MessagingProvider>(
        builder: (context, provider, child) {
          final cid = _conversationId;
          // Conversations are loaded asynchronously. During a provider
          // refresh there may be no matching item yet, so never force-unwrap
          // the initial conversation from inside firstWhere's fallback.
          Conversation? baseConversation = _conversation;
          if (cid != null) {
            for (final conversation in provider.conversations) {
              if (conversation.id == cid) {
                baseConversation = conversation;
                break;
              }
            }
          }
          final providerOtherUser = baseConversation?.otherUser;
          final fallbackOtherUser = _conversation?.otherUser;
          final knownFriend = providerOtherUser == null
              ? null
              : provider.friends.cast<UserModel?>().firstWhere(
                  (friend) => friend?.id == providerOtherUser.id,
                  orElse: () => null,
                );
          final friendFallback = knownFriend == null
              ? null
              : ChatUser.fromUserModel(knownFriend);
          final freshOtherUser = fallbackOtherUser ?? friendFallback;
          final otherUser = providerOtherUser == null
              ? freshOtherUser
              : providerOtherUser.copyWith(
                  username: freshOtherUser?.username,
                  displayName: freshOtherUser?.displayName,
                  profileUrl: freshOtherUser?.profileUrl,
                  bio: freshOtherUser?.bio,
                  relationshipStatus: freshOtherUser?.relationshipStatus,
                  reputation: freshOtherUser?.reputation,
                  isPlus:
                      providerOtherUser.isPlus ||
                      (freshOtherUser?.isPlus ?? false),
                );
          final currentConversation = baseConversation?.copyWith(
            otherUser: otherUser,
          );
          final bool isOnline =
              (otherUser != null &&
                  provider.presenceMap[otherUser.id] == true) ||
              (otherUser?.isOnline ?? false);
          final bool isOtherUserTyping =
              otherUser != null &&
              (provider.typingUsers[cid ?? '']?.contains(otherUser.id) ??
                  false);

          return GestureDetector(
            onTap: _dismissKeyboard,
            child: GradientScaffold(
              useSafeArea: true,
              resizeToAvoidBottomInset: true,
              floatingActionButton: _showScrollToBottom
                  ? HeroMode(
                      enabled: false,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 84),
                        child: FloatingActionButton.small(
                          heroTag: 'dm-scroll-to-bottom-fab',
                          onPressed: _scrollToBottom,
                          backgroundColor: colorScheme.surface.withValues(
                            alpha: 0.9,
                          ),
                          foregroundColor: colorScheme.primary,
                          elevation: 4,
                          shape: const CircleBorder(),
                          child: const Icon(
                            Icons.arrow_downward_rounded,
                            size: 18,
                          ),
                        ),
                      ),
                    )
                  : null,
              appBar: AppBar(
                automaticallyImplyLeading: false,
                backgroundColor: colorScheme.surface,
                elevation: 0,
                scrolledUnderElevation: 0,
                leading: IconButton(
                  onPressed: _closeConversation,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                ),
                title: InkWell(
                  onTap: () {
                    if (otherUser != null) {
                      context.push(
                        '/user/profile',
                        extra: otherUser.toUserModel(),
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Row(
                    children: [
                      _buildAvatar(currentConversation, provider),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    otherUser?.effectiveDisplayName ?? 'Chat',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.5,
                                        ),
                                  ),
                                ),
                                if (otherUser?.isPlus == true) ...[
                                  const SizedBox(width: 6),
                                  const GriotPlusBadge(
                                    isPlus: true,
                                    compact: true,
                                  ),
                                ],
                                if (otherUser?.isPioneer == true) ...[
                                  const SizedBox(width: 4),
                                  const GriotPioneerBadge(compact: true),
                                ],
                              ],
                            ),
                            Text(
                              isOtherUserTyping
                                  ? 'typing...'
                                  : (isOnline ? 'online' : 'offline'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isOtherUserTyping || isOnline
                                    ? (colorScheme.primary.computeLuminance() >
                                              0.4
                                          ? colorScheme.onSurfaceVariant
                                          : colorScheme.primary)
                                    : colorScheme.onSurfaceVariant.withValues(
                                        alpha: 0.6,
                                      ),
                                fontWeight: isOnline
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  if (currentConversation != null) ...[
                    if (_conversationId != null)
                      ConversationCallButton(
                        conversationId: _conversationId!,
                        conversationType: 'dm',
                      ),
                    IconButton(
                      onPressed: () => TipSheet.show(
                        context,
                        recipients: otherUser != null ? [otherUser] : [],
                        conversationId: _conversationId,
                        conversationType: ConversationType.dm,
                      ),
                      icon: const Icon(Icons.volunteer_activism_outlined),
                      color: colorScheme.primary,
                    ),
                    IconButton(
                      onPressed: () =>
                          _showChatOptionsSheet(currentConversation, provider),
                      icon: const Icon(Icons.more_vert_rounded),
                    ),
                  ],
                  const SizedBox(width: 8),
                ],
              ),
              child: ChatWallpaper(
                child: Column(
                  children: [
                    if (cid != null)
                      Builder(
                        builder: (context) {
                          final pinnedIds = provider.pinnedMessageIds(cid);
                          final pinned =
                              provider
                                  .getMessagesForConversation(cid)
                                  .where(
                                    (message) =>
                                        pinnedIds.contains(message.id) ||
                                        (message.clientMessageId != null &&
                                            pinnedIds.contains(
                                              message.clientMessageId,
                                            )),
                                  )
                                  .toList()
                                ..sort((a, b) {
                                  int indexOf(ChatMessage message) {
                                    final id = message.id;
                                    final clientId = message.clientMessageId;
                                    final index = pinnedIds.indexOf(id);
                                    if (index >= 0) return index;
                                    return clientId == null
                                        ? pinnedIds.length
                                        : pinnedIds.indexOf(clientId);
                                  }

                                  return indexOf(a).compareTo(indexOf(b));
                                });
                          return PinnedMessagesBanner(
                            messages: pinned,
                            onMessageTap: (message) =>
                                _jumpToMessage(message.id),
                          );
                        },
                      ),
                    Expanded(
                      child: (cid == null && otherUser == null)
                          ? const ConversationMessagesLoading()
                          : Stack(
                              children: [
                                if (cid != null &&
                                    provider.isLoadingMessages(cid) &&
                                    provider
                                        .getMessagesForConversation(cid)
                                        .isEmpty)
                                  const ConversationMessagesLoading()
                                else
                                  ListView.builder(
                                    controller: scrollController,
                                    reverse: true,
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      16,
                                      12,
                                      12,
                                    ),
                                    itemCount:
                                        provider
                                            .getMessagesForConversation(
                                              cid ?? '',
                                            )
                                            .length +
                                        (_initialUnreadCount > 0 ? 1 : 0),
                                    itemBuilder: (context, index) {
                                      final messages = provider
                                          .getMessagesForConversation(
                                            cid ?? '',
                                          );
                                      final unreadBoundary = _initialUnreadCount
                                          .clamp(0, messages.length);
                                      if (unreadBoundary > 0 &&
                                          index == unreadBoundary) {
                                        return NewMessagesSeparator(
                                          colorScheme: colorScheme,
                                          count: _initialUnreadCount,
                                        );
                                      }
                                      final messageIndex =
                                          index > unreadBoundary
                                          ? index - 1
                                          : index;
                                      final message = messages[messageIndex];
                                      final isMe =
                                          message.senderId ==
                                          context.read<UserProvider>().user?.id;
                                      final nextMessage = messageIndex > 0
                                          ? messages[messageIndex - 1]
                                          : null;
                                      final prevMessage =
                                          messageIndex < messages.length - 1
                                          ? messages[messageIndex + 1]
                                          : null;

                                      final bool isLastInGroup =
                                          nextMessage == null ||
                                          nextMessage.senderId !=
                                              message.senderId;
                                      final bool isFirstInGroup =
                                          prevMessage == null ||
                                          prevMessage.senderId !=
                                              message.senderId;
                                      final startsNewDay =
                                          messageIndex == messages.length - 1 ||
                                          !_isSameCalendarDay(
                                            message.createdAt,
                                            messages[messageIndex + 1]
                                                .createdAt,
                                          );

                                      final keyId =
                                          _messageKeys.containsKey(message.id)
                                          ? '${message.id}#$messageIndex'
                                          : message.id;
                                      final messageKey = _messageKeys
                                          .putIfAbsent(keyId, GlobalKey.new);
                                      return KeyedSubtree(
                                        key: messageKey,
                                        child: Column(
                                          children: [
                                            if (startsNewDay)
                                              DaySeparator(
                                                date: message.createdAt,
                                                colorScheme: colorScheme,
                                              ),
                                            ReplySwipe(
                                              key: ValueKey(
                                                'reply-${message.id}',
                                              ),
                                              background: _replySwipeBackground(
                                                colorScheme,
                                              ),
                                              onReply: () => setState(
                                                () => _replyingTo = message,
                                              ),
                                              child: MessageBubble(
                                                key: ValueKey(message.id),
                                                message: message,
                                                isMe: isMe,
                                                isDark: isDark,
                                                colorScheme: colorScheme,
                                                onReply: (m) => setState(
                                                  () => _replyingTo = m,
                                                ),
                                                onReplyTap:
                                                    message.replyToMessageId ==
                                                        null
                                                    ? null
                                                    : () => _jumpToMessage(
                                                        message
                                                            .replyToMessageId!,
                                                      ),
                                                isHighlighted:
                                                    _highlightedMessageId ==
                                                    message.id,
                                                conversation:
                                                    currentConversation,
                                                canPinMessage: true,
                                                isPinned: provider
                                                    .pinnedMessageIds(cid ?? '')
                                                    .contains(message.id),
                                                onEdit: () =>
                                                    _beginEditing(message),
                                                isFirstInGroup: isFirstInGroup,
                                                isLastInGroup: isLastInGroup,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                if (_visibleMessageDate != null)
                                  Positioned(
                                    top: 8,
                                    left: 0,
                                    right: 0,
                                    child: Center(
                                      child: AnimatedOpacity(
                                        opacity: _showVisibleDateHeader ? 1 : 0,
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        child: StickyDateHeader(
                                          date: _visibleMessageDate!,
                                          colorScheme: colorScheme,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    _buildComposer(provider, cid, otherUser),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _replySwipeBackground(ColorScheme colors) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(left: 20),
      child: Icon(Icons.reply_rounded, color: colors.primary),
    ),
  );

  bool _isSameCalendarDay(DateTime first, DateTime second) {
    final a = first.toLocal();
    final b = second.toLocal();
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Widget _buildComposer(
    MessagingProvider provider,
    String? cid,
    ChatUser? otherUser,
  ) {
    if (otherUser == null) return const SizedBox.shrink();

    final relationship = provider.getRelationship(otherUser.id);
    final bool isFriend =
        relationship == RelationshipState.friends ||
        otherUser.relationshipStatus == 'friend';
    final bool isBlockedByMe =
        relationship == RelationshipState.blocked ||
        provider.blockedUserIds.contains(otherUser.id);
    final bool isBlockedByThem =
        otherUser.relationshipStatus == 'blocked_by_user';

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (isBlockedByMe || isBlockedByThem || !isFriend) {
      return _buildClosedComposer(provider, otherUser);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_replyingTo != null) _buildReplyPreview(),
        if (_storyReplyData != null) _buildStoryReplyComposerPreview(),
        if (_editingMessage != null) const SizedBox(height: 0),
        if (_loading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GriotPulseIndicator(size: 14, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(_message, style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
          ),
        MessageInput(
          controller: controller,
          colorScheme: Theme.of(context).colorScheme,
          textTheme: Theme.of(context).textTheme,
          onSend: _sendMessage,
          onAttachment: _showAttachmentSheet,
          onCamera: () => _pickImage(ImageSource.camera),
          onSticker: _showStickerPicker,
          onMicTap: () {
            if (cid == null) {
              NotificationService.showInfo(
                context,
                'Waiting for chat session...',
              );
              return;
            }
            VoiceRecordingSheet.show(
              context,
              conversationId: cid,
              replyToMessageId: _replyingTo?.id,
            );
          },
          hasText: _hasText,
          isEditing: _editingMessage != null,
          onCancelEdit: _cancelEditing,
        ),
      ],
    );
  }

  Widget _buildStoryReplyComposerPreview() {
    final colors = Theme.of(context).colorScheme;
    final data = _storyReplyData!;
    final name = data['displayName']?.toString().trim();
    final preview = data['preview']?.toString().trim();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: colors.primary, width: 3)),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_stories_rounded, size: 18, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Replying to ${name?.isNotEmpty == true ? name : 'status'}${preview?.isNotEmpty == true ? ': $preview' : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove status reply',
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
            onPressed: () {
              final initialText = data['initialText']?.toString() ?? '';
              setState(() {
                _storyReplyData = null;
                if (controller.text.trim() == initialText.trim()) {
                  controller.clear();
                }
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildReplyPreview() {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: colors.primary, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Replying to',
                  style: textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _replyingTo?.text ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => setState(() => _replyingTo = null),
          ),
        ],
      ),
    );
  }

  Widget _buildClosedComposer(MessagingProvider provider, ChatUser otherUser) {
    final isBlockedByMe = provider.blockedUserIds.contains(otherUser.id);

    if (isBlockedByMe) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          children: [
            Icon(
              Icons.block_rounded,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 32,
            ),
            const SizedBox(height: 12),
            const Text(
              'User Blocked',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => provider.unblockUser(otherUser.id),
                child: const Text('Unblock User'),
              ),
            ),
          ],
        ),
      );
    }

    final isBlockedByThem = otherUser.relationshipStatus == 'blocked_by_user';
    if (isBlockedByThem) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        child: Text(
          'Messaging Unavailable',
          style: TextStyle(
            color: Theme.of(
              context,
            ).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    // Handled Friend Request logic here similarly to chatting_screen.dart
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: const Text('Send a friend request to start messaging.'),
    );
  }

  void _showAttachmentSheet() {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => AttachmentSheet(
        onImage: () {
          Navigator.pop(sheetContext);
          _pickImage(ImageSource.gallery);
        },
        onCamera: () {
          Navigator.pop(sheetContext);
          _pickImage(ImageSource.camera);
        },
        onVideo: () {
          Navigator.pop(sheetContext);
          _pickVideo();
        },
        onFile: () {
          Navigator.pop(sheetContext);
          _pickFile();
        },
        onContact: () {
          Navigator.pop(sheetContext);
          _pickContact();
        },
        onTip: () {
          Navigator.pop(sheetContext);
          TipSheet.show(
            context,
            recipients: _conversation?.otherUser != null
                ? [_conversation!.otherUser!]
                : [],
            conversationId: _conversationId,
            conversationType: ConversationType.dm,
          );
        },
        onSticker: () {
          Navigator.pop(sheetContext);
          _showStickerPicker();
        },
      ),
    );
  }

  Future<void> _pickContact() async {
    final conversationId = _conversationId;
    if (conversationId == null) {
      if (mounted) {
        NotificationService.showInfo(context, 'Waiting for chat session...');
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Share a contact?'),
        content: const Text(
          'Choose one contact to share in this chat. Griot will send only the name and phone number you select.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Choose Contact'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final contact = await FlutterContacts.native.showPicker(
        properties: {ContactProperty.name, ContactProperty.phone},
      );
      if (!mounted || contact == null) return;

      final name = contact.displayName?.trim().isNotEmpty == true
          ? contact.displayName!.trim()
          : 'Contact';
      final phone = contact.phones.isNotEmpty
          ? contact.phones.first.number.trim()
          : '';

      if (phone.isEmpty) {
        NotificationService.showError(
          context,
          'This contact does not have a phone number.',
        );
        return;
      }

      await context.read<MessagingProvider>().sendContactMessage(
        conversationId: conversationId,
        contactName: name,
        contactPhone: phone,
        replyToMessageId: _replyingTo?.id,
      );
      if (mounted) {
        setState(() => _replyingTo = null);
        _scrollToBottom();
      }
    } catch (error) {
      if (mounted) {
        NotificationService.showError(
          context,
          'Could not share contact. Please try again.',
        );
      }
      debugPrint('Contact sharing failed: $error');
    }
  }

  Future<void> _showStickerPicker() async {
    final conversationId = _conversationId;
    if (conversationId == null) return;
    await StickerPickerSheet.show(
      context,
      onSelected: (asset) async {
        await context.read<MessagingProvider>().sendMediaMessage(
          conversationId: conversationId,
          filePath: asset.path,
          type: MessageType.sticker,
          replyToMessageId: _replyingTo?.id,
        );
        if (mounted) {
          setState(() => _replyingTo = null);
          _scrollToBottom();
        }
      },
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: source);
    if (file != null && _conversationId != null) {
      if (!mounted) return;
      await MediaPreviewSheet.show(
        context,
        filePath: file.path,
        type: MessageType.image,
        onSend: (caption) => context.read<MessagingProvider>().sendMediaMessage(
          conversationId: _conversationId!,
          filePath: file.path,
          type: MessageType.image,
          content: caption.isEmpty ? null : caption,
          replyToMessageId: _replyingTo?.id,
        ),
      );
      if (mounted) {
        setState(() => _replyingTo = null);
      }
      _scrollToBottom();
    }
  }

  Future<void> _pickVideo() async {
    final picker = ImagePicker();
    final file = await picker.pickVideo(source: ImageSource.gallery);
    if (file != null && _conversationId != null) {
      if (!mounted) return;
      await MediaPreviewSheet.show(
        context,
        filePath: file.path,
        type: MessageType.video,
        onSend: (caption) => context.read<MessagingProvider>().sendMediaMessage(
          conversationId: _conversationId!,
          filePath: file.path,
          type: MessageType.video,
          content: caption.isEmpty ? null : caption,
          replyToMessageId: _replyingTo?.id,
        ),
      );
      if (mounted) {
        setState(() => _replyingTo = null);
      }
      _scrollToBottom();
    }
  }

  Future<void> _pickFile() async {
    final file = await FilePicker.pickFile();
    if (file != null && file.path != null && _conversationId != null) {
      if (!mounted) return;
      await MediaPreviewSheet.show(
        context,
        filePath: file.path!,
        type: MessageType.file,
        onSend: (caption) => context.read<MessagingProvider>().sendMediaMessage(
          conversationId: _conversationId!,
          filePath: file.path!,
          type: MessageType.file,
          content: caption.isEmpty ? null : caption,
          replyToMessageId: _replyingTo?.id,
        ),
      );
      if (mounted) {
        setState(() => _replyingTo = null);
      }
      _scrollToBottom();
    }
  }
}
