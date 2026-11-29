import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import '../models/story_model.dart';
import '../providers/stories_provider.dart';
import '../providers/messaging_provider.dart';
import '../../../core/services/notification_service.dart';
import '../../auth/services/auth_storage_service.dart';
import '../../../core/network/api_config.dart';
import '../../../core/ui/widgets/griot_avatar.dart';

class StatusViewerScreen extends StatefulWidget {
  final List<Story> stories;
  final int initialIndex;
  final StoriesProvider provider;
  const StatusViewerScreen({
    super.key,
    required this.stories,
    required this.initialIndex,
    required this.provider,
  });
  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with TickerProviderStateMixin {
  late final PageController _pages;
  int _index = 0;
  VideoPlayerController? _video;
  AudioPlayer? _audio;
  bool _videoReady = false;
  String? _videoError;
  bool _audioReady = false;
  Map<String, String>? _mediaHeaders;
  bool _advancing = false;
  bool _pausedForReply = false;
  bool _heldToPause = false;
  bool _replyRouteOpen = false;
  bool _sendingReply = false;
  int? _viewerCount;
  AnimationController? _progress;
  final Set<String> _viewed = {};
  final TextEditingController _replyController = TextEditingController();
  final FocusNode _replyFocusNode = FocusNode();

  Story get _story => widget.stories[_index];

  void _markViewed(Story story) {
    if (story.isOwn || !_viewed.add(story.id)) return;
    // Mark immediately when a page becomes the target. This covers both
    // swipes and tap-to-advance, without waiting for media initialisation.
    unawaited(widget.provider.markViewed(story));
  }

  @override
  void initState() {
    super.initState();
    _index = widget.stories.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.stories.length - 1);
    _pages = PageController(initialPage: _index);
    _replyFocusNode.addListener(_handleReplyFocusChanged);
    if (widget.stories.isNotEmpty) _loadCurrent();
  }

  @override
  void dispose() {
    _progress?.dispose();
    _video?.dispose();
    _audio?.dispose();
    _pages.dispose();
    _replyController.dispose();
    _replyFocusNode.removeListener(_handleReplyFocusChanged);
    _replyFocusNode.dispose();
    super.dispose();
  }

  void _pauseForReply() {
    if (_pausedForReply) return;
    _pausedForReply = true;
    _progress?.stop();
    if (_video?.value.isPlaying == true) unawaited(_video!.pause());
    if (_audio?.playing == true) unawaited(_audio!.pause());
    if (mounted) setState(() {});
  }

  void _resumeAfterReply() {
    if (!_pausedForReply || !mounted) return;
    _pausedForReply = false;
    if (_replyFocusNode.hasFocus) return;
    _progress?.forward();
    if (_videoReady && _video != null && !_video!.value.isPlaying) {
      unawaited(_video!.play());
    }
    if (_audioReady && _audio != null && !_audio!.playing) {
      unawaited(_audio!.play());
    }
    setState(() {});
  }

  void _handleReplyFocusChanged() {
    if (_replyFocusNode.hasFocus) {
      _pauseForReply();
    } else if (!_replyRouteOpen) {
      _resumeAfterReply();
    }
  }

  void _pauseForHold() {
    if (_heldToPause) return;
    _heldToPause = true;
    _progress?.stop();
    if (_video?.value.isPlaying == true) unawaited(_video!.pause());
    if (_audio?.playing == true) unawaited(_audio!.pause());
    if (mounted) setState(() {});
  }

  void _resumeFromHold() {
    if (!_heldToPause || !mounted) return;
    _heldToPause = false;
    if (_pausedForReply || _replyFocusNode.hasFocus || _replyRouteOpen) {
      setState(() {});
      return;
    }
    _progress?.forward();
    if (_videoReady && _video != null && !_video!.value.isPlaying) {
      unawaited(_video!.play());
    }
    if (_audioReady && _audio != null && !_audio!.playing) {
      unawaited(_audio!.play());
    }
    setState(() {});
  }

  Future<void> _replyToStatus() async {
    final story = _story;
    final text = _replyController.text.trim();
    if (text.isEmpty || story.isOwn || _sendingReply) return;
    setState(() => _sendingReply = true);
    _pauseForReply();
    _replyFocusNode.unfocus();
    try {
      final messaging = context.read<MessagingProvider>();
      final conversation = await messaging.startDirectChat(story.userId);
      await messaging.sendMessage(
        conversation.id,
        text,
        tipData: {
          'storyReply': {
            'storyId': story.id,
            'displayName': story.displayName,
            'preview': _statusPreview(story),
            'mediaUrl': story.mediaUrl,
            'styleKey': story.styleKey,
          },
        },
      );
      if (!mounted) return;
      _replyController.clear();
      _replyRouteOpen = true;
      await context.push(
        '/conversation/${conversation.id}',
        extra: {'conversation': conversation},
      );
      _replyRouteOpen = false;
    } catch (error) {
      if (mounted) {
        NotificationService.showError(
          context,
          'Could not send status reply. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _sendingReply = false);
        _resumeAfterReply();
      }
    }
  }

  String _statusPreview(Story story) {
    final text = story.text?.trim() ?? '';
    if (text.isNotEmpty) return text;
    if (story.contentType?.startsWith('video/') == true) return 'Video status';
    if (story.contentType?.startsWith('audio/') == true) return 'Audio status';
    if (story.mediaUrl != null) return 'Photo status';
    return 'Status update';
  }

  bool _isVideoStory(Story story) {
    final type = story.contentType?.toLowerCase() ?? '';
    if (type == 'video' || type.startsWith('video/')) return true;
    final path = Uri.tryParse(story.mediaUrl ?? '')?.path.toLowerCase() ?? '';
    return RegExp(r'\.(mp4|m4v|mov|webm|m3u8|mpd)$').hasMatch(path);
  }

  String? _mediaUrl(Story story) {
    final raw = story.mediaUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    final parsed = Uri.tryParse(raw);
    if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
      return raw;
    }
    final base = Uri.tryParse(ApiConfig.baseUrl);
    if (base == null || base.host.isEmpty) return raw;
    final path = raw.startsWith('/') ? raw : '/$raw';
    return '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}$path';
  }

  Future<void> _loadCurrent() async {
    // Record the page as soon as it becomes active. Media teardown can take
    // a moment, and delaying this until afterwards caused the next status in
    // a sequence to remain unread when users swiped quickly.
    final story = _story;
    _advancing = false;
    _markViewed(story);
    _viewerCount = null;
    if (story.isOwn) {
      unawaited(_loadViewerCount(story.id));
    }
    _progress?.dispose();
    _progress = null;
    await _video?.dispose();
    _video = null;
    _videoReady = false;
    _videoError = null;
    await _audio?.dispose();
    _audio = null;
    _audioReady = false;
    final mediaUrl = _mediaUrl(story);
    final accessToken = await AuthStorageService().getAccessToken();
    _mediaHeaders = accessToken == null || accessToken.isEmpty
        ? null
        : <String, String>{'Authorization': 'Bearer $accessToken'};
    if (!mounted || _story.id != story.id) return;
    if (_isVideoStory(story) && mediaUrl != null) {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(mediaUrl),
        httpHeaders: accessToken == null || accessToken.isEmpty
            ? const <String, String>{}
            : <String, String>{'Authorization': 'Bearer $accessToken'},
      );
      _video = controller;
      try {
        await controller.initialize().timeout(const Duration(seconds: 20));
        if (!mounted || _video != controller) return;
        setState(() => _videoReady = true);
        final duration = controller.value.duration > Duration.zero
            ? controller.value.duration
            : const Duration(seconds: 15);
        _startProgress(duration);
        controller.addListener(() {
          if (!_advancing &&
              controller.value.isInitialized &&
              controller.value.position >= controller.value.duration &&
              mounted) {
            _advancing = true;
            _next();
          }
        });
        await controller.play();
      } catch (_) {
        if (mounted && identical(_video, controller)) {
          setState(() {
            _videoReady = false;
            _videoError = 'This video could not be loaded.';
          });
        }
      }
    } else if (story.contentType?.toLowerCase().startsWith('audio/') == true &&
        mediaUrl != null) {
      final player = AudioPlayer();
      _audio = player;
      try {
        final duration = await player.setAudioSource(
          AudioSource.uri(
            Uri.parse(mediaUrl),
            headers: accessToken == null || accessToken.isEmpty
                ? null
                : <String, String>{'Authorization': 'Bearer $accessToken'},
          ),
        );
        if (!mounted || _audio != player) return;
        setState(() => _audioReady = true);
        _startProgress(duration ?? const Duration(seconds: 30));
        player.playerStateStream.listen((state) {
          if (!_advancing &&
              state.processingState == ProcessingState.completed &&
              mounted) {
            _advancing = true;
            _next();
          }
        });
        await player.play();
      } catch (_) {
        if (mounted && identical(_audio, player)) {
          setState(() => _audioReady = false);
        }
      }
    } else {
      // Text statuses can advance immediately. Media statuses start their
      // timer only after a frame/audio source is actually ready; otherwise a
      // slow or failed load would look blank and pop back to the profile.
      if (mediaUrl == null) _startProgress(const Duration(seconds: 5));
      if (mounted) setState(() {});
    }
  }

  void _startProgress(Duration duration) {
    final progress = AnimationController(vsync: this, duration: duration);
    _progress = progress;
    progress.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          mounted &&
          !_advancing &&
          identical(_progress, progress)) {
        _advancing = true;
        _next();
      }
    });
    progress.forward();
  }

  Future<void> _loadViewerCount(String storyId) async {
    try {
      final viewers = await widget.provider.listViewers(storyId);
      if (mounted && _story.id == storyId) {
        setState(() => _viewerCount = viewers.length);
      }
    } catch (_) {
      // The viewer list remains available from the button even if the count
      // request fails.
    }
  }

  void _next() {
    if (_index >= widget.stories.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    _goTo(_index + 1);
  }

  void _previous() {
    if (_index <= 0) return;
    _goTo(_index - 1);
  }

  void _goTo(int value) {
    if (!_pages.hasClients) return;
    if (value >= 0 && value < widget.stories.length) {
      _markViewed(widget.stories[value]);
    }
    _advancing = false;
    _pages.animateToPage(
      value,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Future<void> _showViewers() async {
    final story = _story;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: FutureBuilder<List<StoryViewer>>(
            future: widget.provider.listViewers(story.id),
            builder: (context, snapshot) {
              final viewers = snapshot.data ?? const <StoryViewer>[];
              return SizedBox(
                height: MediaQuery.sizeOf(context).height * .58,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status viewers',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'People who viewed this status',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const Expanded(
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (snapshot.hasError || viewers.isEmpty)
                        Expanded(
                          child: Center(
                            child: Text(
                              snapshot.hasError
                                  ? 'Viewers could not be loaded.'
                                  : 'No one has viewed this status yet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView.separated(
                            itemCount: viewers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 4),
                            itemBuilder: (context, index) {
                              final viewer = viewers[index];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: GriotAvatar(
                                  radius: 20,
                                  avatarUrl: viewer.avatarUrl,
                                ),
                                title: Text(
                                  viewer.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                subtitle: Text(
                                  viewer.viewedAt == null
                                      ? 'Viewed this status'
                                      : 'Viewed ${_viewTime(viewer.viewedAt!)}',
                                ),
                                trailing: Icon(
                                  Icons.visibility_outlined,
                                  color: colors.primary,
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  String _viewTime(DateTime value) {
    final difference = DateTime.now().difference(value);
    if (difference.inMinutes < 1) return 'just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inDays < 1) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }

  Future<void> _deleteCurrent() async {
    final story = _story;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete status?'),
        content: const Text('This status will be removed immediately.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.provider.delete(story);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        NotificationService.showError(
          context,
          'Could not delete status: $error',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stories.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Camp Status')),
        body: const Center(child: Text('This status is no longer available.')),
      );
    }
    final story = _story;
    final colors = Theme.of(context).colorScheme;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final replyBottom = keyboardInset > 0 ? keyboardInset + 8.0 : 10.0;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPressStart: (_) => _pauseForHold(),
          onLongPressEnd: (_) => _resumeFromHold(),
          onLongPressCancel: _resumeFromHold,
          child: Stack(
            children: [
              PageView.builder(
                controller: _pages,
                itemCount: widget.stories.length,
                onPageChanged: (value) {
                  _advancing = false;
                  _markViewed(widget.stories[value]);
                  setState(() => _index = value);
                  _loadCurrent();
                },
                itemBuilder: (_, index) => _content(widget.stories[index]),
              ),
              // Keep tap navigation underneath the header so the close and
              // overflow controls remain interactive.
              Positioned.fill(
                child: Row(
                  children: [
                    Expanded(child: GestureDetector(onTap: _previous)),
                    Expanded(child: GestureDetector(onTap: _next)),
                  ],
                ),
              ),
              if (!_heldToPause)
                Positioned(
                  top: 10,
                  left: 12,
                  right: 12,
                  child: _progressBars(),
                ),
              if (!_heldToPause)
                Positioned(
                  top: 24,
                  left: 18,
                  right: 8,
                  child: GestureDetector(
                    onTap: story.userId.isEmpty || story.isOwn
                        ? null
                        : () => context.push('/camp/profile/${story.userId}'),
                    child: Row(
                      children: [
                        GriotAvatar(radius: 18, avatarUrl: story.avatarUrl),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                story.isOwn ? 'Your status' : story.displayName,
                                style: TextStyle(
                                  color: colors.onSurface,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (!story.isOwn &&
                                  story.username != null &&
                                  story.username!.trim().isNotEmpty)
                                Text(
                                  story.username!.startsWith('@')
                                      ? story.username!
                                      : '@${story.username}',
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                              Text(
                                _expiryLabel(story.expiresAt),
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: .84),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: colors.outlineVariant.withValues(
                                alpha: .7,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: colors.shadow.withValues(alpha: .26),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (story.isOwn)
                                InkWell(
                                  onTap: _showViewers,
                                  borderRadius: BorderRadius.circular(22),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.visibility_outlined,
                                          size: 18,
                                          color: colors.onSurface,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${_viewerCount ?? 0}',
                                          style: TextStyle(
                                            color: colors.onSurface,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              IconButton(
                                tooltip: story.isOwn ? 'More options' : 'Close',
                                onPressed: story.isOwn
                                    ? _deleteCurrent
                                    : () => Navigator.pop(context),
                                icon: Icon(
                                  story.isOwn
                                      ? Icons.more_vert_rounded
                                      : Icons.close,
                                  color: colors.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (story.isOwn) ...[
                          const SizedBox(width: 4),
                          _statusHeaderButton(
                            context,
                            icon: Icons.close,
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (!story.isOwn && !_heldToPause)
                Positioned(
                  left: 14,
                  right: 14,
                  // Keep the reply control at the bottom edge, while lifting
                  // it only when the keyboard is actually visible.
                  bottom: replyBottom,
                  child: _buildReplyComposer(story),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReplyComposer(Story story) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: _pauseForReply,
      child: Material(
        color: colors.surface.withValues(alpha: .94),
        borderRadius: BorderRadius.circular(28),
        elevation: 8,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: .7),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _replyController,
                  focusNode: _replyFocusNode,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onTap: _pauseForReply,
                  onSubmitted: (_) => _replyToStatus(),
                  onTapOutside: (_) {
                    _replyFocusNode.unfocus();
                    _resumeAfterReply();
                  },
                  decoration: InputDecoration(
                    hintText: 'Reply to ${story.displayName}…',
                    border: InputBorder.none,
                    isDense: true,
                    hintStyle: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: 'Send reply',
                onPressed: _sendingReply ? null : _replyToStatus,
                icon: _sendingReply
                    ? const SizedBox(
                        width: 19,
                        height: 19,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded, size: 19),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusHeaderButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: .84),
        shape: BoxShape.circle,
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: colors.onSurface),
      ),
    );
  }

  String _expiryLabel(DateTime expiresAt) {
    final remaining = expiresAt.difference(DateTime.now());
    if (remaining.isNegative || remaining.inSeconds <= 0) return 'Expired';
    if (remaining.inHours > 0) return 'Expires in ${remaining.inHours}h';
    return 'Expires in ${remaining.inMinutes.clamp(1, 59)}m';
  }

  Widget _progressBars() {
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _progress ?? kAlwaysCompleteAnimation,
      builder: (context, _) => Row(
        children: List.generate(widget.stories.length, (index) {
          final value = index < _index
              ? 1.0
              : index > _index
              ? 0.0
              : (_progress?.value ?? 0.0);
          return Expanded(
            child: Container(
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colors.outlineVariant.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(4),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value.clamp(0.0, 1.0),
                child: ColoredBox(color: colors.primary),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _content(Story story) {
    final colors = Theme.of(context).colorScheme;
    final style = StoryStyle.forTheme(context, story.styleKey);
    if (_isVideoStory(story) && _mediaUrl(story) != null) {
      return ColoredBox(
        color: style.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: _videoError != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: colors.onSurfaceVariant,
                          size: 42,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _videoError!,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                        TextButton.icon(
                          onPressed: _loadCurrent,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ],
                    )
                  : _videoReady && _video != null
                  ? Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: story.isOwn ? 0 : 106),
                        child: AspectRatio(
                          aspectRatio: _video!.value.aspectRatio > 0
                              ? _video!.value.aspectRatio
                              : 16 / 9,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              VideoPlayer(_video!),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 90),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: .42,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: IconButton(
                                      tooltip: _video!.value.isPlaying
                                          ? 'Pause video'
                                          : 'Play video',
                                      color: Colors.white,
                                      iconSize: 30,
                                      onPressed: () {
                                        setState(() {
                                          if (_video!.value.isPlaying) {
                                            _video!.pause();
                                            _progress?.stop();
                                          } else {
                                            _video!.play();
                                            if (!_pausedForReply) {
                                              _progress?.forward();
                                            }
                                          }
                                        });
                                      },
                                      icon: Icon(
                                        _video!.value.isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : CircularProgressIndicator(color: colors.primary),
            ),
            _captionOverlay(story),
          ],
        ),
      );
    }
    if (story.contentType?.toLowerCase().startsWith('audio/') == true &&
        _mediaUrl(story) != null) {
      return ColoredBox(
        color: style.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: story.isOwn ? 0 : 106),
                child: _audioReady
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 116,
                            height: 116,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.surfaceContainerHighest,
                              border: Border.all(color: colors.outline),
                            ),
                            child: Icon(
                              Icons.graphic_eq_rounded,
                              color: colors.primary,
                              size: 58,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Audio status',
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      )
                    : CircularProgressIndicator(color: colors.primary),
              ),
            ),
            _captionOverlay(story),
          ],
        ),
      );
    }
    final imageUrl = _mediaUrl(story);
    if (imageUrl != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: story.isOwn ? 0 : 106),
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                httpHeaders: _mediaHeaders,
                fit: BoxFit.contain,
                width: double.infinity,
                imageBuilder: (_, imageProvider) {
                  // Start the timer only after the first image frame is
                  // available, so a slow media request cannot dismiss the
                  // viewer while it is still showing a loader.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _story.id == story.id && _progress == null) {
                      _startProgress(const Duration(seconds: 5));
                    }
                  });
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: style.background,
                      image: DecorationImage(
                        image: imageProvider,
                        fit: BoxFit.contain,
                      ),
                    ),
                  );
                },
                placeholder: (_, _) => ColoredBox(
                  color: style.background,
                  child: Center(
                    child: CircularProgressIndicator(color: style.foreground),
                  ),
                ),
                errorWidget: (_, _, _) => ColoredBox(
                  color: style.background,
                  child: Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: style.foreground,
                      size: 42,
                    ),
                  ),
                ),
              ),
            ),
          ),
          _captionOverlay(story),
        ],
      );
    }
    return Center(
      child: Container(
        width: double.infinity,
        height: double.infinity,
        color: style.background,
        alignment: Alignment.center,
        padding: EdgeInsets.fromLTRB(32, 100, 32, story.isOwn ? 80 : 150),
        child: Text(
          story.text?.trim().isNotEmpty == true
              ? story.text!.trim()
              : 'Status update',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: style.foreground,
            fontSize: 28,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _captionOverlay(Story story) {
    final caption = story.text?.trim();
    if (caption == null || caption.isEmpty) return const SizedBox.shrink();
    // Media captions do not carry a text-background selection, so give each
    // status a stable, readable palette instead of applying one fixed black
    // overlay to every photo, video, and audio update.
    final style = story.mediaUrl == null
        ? StoryStyle.forTheme(context, story.styleKey)
        : StoryStyle.forTheme(
            context,
            StoryStyle
                .values[story.id.hashCode.abs() % StoryStyle.values.length]
                .key,
          );
    return Positioned(
      left: 18,
      right: 18,
      // Leave a clear lane for the status reply composer. Without this
      // offset a long media caption can sit directly behind the input field.
      bottom: story.isOwn ? 28 : 132 + MediaQuery.viewInsetsOf(context).bottom,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: style.background.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: style.foreground.withValues(alpha: .26)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              caption,
              textAlign: TextAlign.center,
              maxLines: story.mediaUrl == null ? 6 : 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: style.foreground,
                fontSize: 16,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
