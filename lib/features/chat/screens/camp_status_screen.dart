import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../../core/services/notification_service.dart';
import '../../../core/ui/widgets/griot_avatar.dart';
import '../../../core/ui/widgets/griot_feed_media.dart';
import '../../../core/network/api_config.dart';
import '../models/story_model.dart';
import '../providers/stories_provider.dart';
import '../services/media_api_service.dart';
import '../../users/providers/user_provider.dart';
import 'status_viewer_screen.dart';
import '../widgets/status_video_editor.dart';
import '../widgets/camp_card_shimmer.dart';
import '../widgets/camp_tale_components.dart';

/// Camp-scoped status updates. They use the existing 24-hour status engine,
/// but stay separate from personal Messenger statuses.
class CampStatusScreen extends StatefulWidget {
  const CampStatusScreen({super.key});

  @override
  State<CampStatusScreen> createState() => _CampStatusScreenState();
}

class _CampStatusScreenState extends State<CampStatusScreen> {
  final _text = TextEditingController();
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<StoriesProvider>().load(scope: 'camp'),
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _postText() async {
    _text.clear();
    final value = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 8,
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 22,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Write a Camp Status',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            TextField(
              controller: _text,
              autofocus: true,
              maxLines: 5,
              maxLength: Story.maxTextLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Share an update with Camp…',
                filled: true,
                fillColor: Theme.of(
                  sheetContext,
                ).colorScheme.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Navigator.pop(sheetContext, _text.text.trim()),
              icon: const Icon(Icons.publish_rounded),
              label: const Text('Post to Camp Status'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || value == null || value.isEmpty) return;
    try {
      await context.read<StoriesProvider>().createText(value, scope: 'camp');
    } catch (error) {
      if (mounted) {
        NotificationService.showError(context, 'Could not post status: $error');
      }
    }
  }

  Future<void> _postPhoto() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 92,
      maxWidth: 2400,
    );
    if (picked == null || !mounted) return;
    final cropped = await ImageCropper().cropImage(
      sourcePath: picked.path,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 92,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Edit Camp Status photo',
          lockAspectRatio: false,
        ),
        IOSUiSettings(title: 'Edit Camp Status photo'),
      ],
    );
    if (!mounted || cropped == null) return;
    await _reviewAndPostMedia(cropped.path, isVideo: false);
  }

  Future<void> _postVideo() async {
    final picked = await _picker.pickVideo(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final edited = await StatusVideoEditor.show(context, File(picked.path));
    if (!mounted || edited == null || edited.isEmpty) return;
    await _reviewAndPostMedia(edited, isVideo: true);
  }

  Future<void> _reviewAndPostMedia(String path, {required bool isVideo}) async {
    final caption = TextEditingController();
    VideoPlayerController? video;
    if (isVideo) {
      video = VideoPlayerController.file(File(path));
      try {
        await video.initialize();
        await video.setLooping(true);
        await video.play();
      } catch (_) {
        await video.dispose();
        if (mounted) {
          NotificationService.showError(
            context,
            'This video could not be previewed.',
          );
        }
        return;
      }
    }
    if (!mounted) {
      await video?.dispose();
      return;
    }
    final value = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isVideo
                    ? 'Preview Camp Status video'
                    : 'Preview Camp Status photo',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: isVideo
                    ? AspectRatio(
                        aspectRatio: video!.value.aspectRatio,
                        child: VideoPlayer(video),
                      )
                    : Image.file(File(path), height: 280, fit: BoxFit.cover),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: caption,
                maxLength: Story.maxCaptionLength,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Add a caption (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () =>
                    Navigator.pop(sheetContext, caption.text.trim()),
                icon: const Icon(Icons.publish_rounded),
                label: const Text('Post to Camp Status'),
              ),
            ],
          ),
        ),
      ),
    );
    caption.dispose();
    if (video != null) await video.dispose();
    if (!mounted || value == null) return;
    try {
      await context.read<StoriesProvider>().createMedia(
        path,
        context.read<MediaApiService>(),
        caption: value.isEmpty ? null : value,
        scope: 'camp',
      );
    } catch (error) {
      if (mounted) {
        NotificationService.showError(
          context,
          'Could not post Camp Status: $error',
        );
      }
    }
  }

  Future<void> _chooseCreate() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Write a status'),
              onTap: () => Navigator.pop(sheetContext, 'text'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: const Text('Add a photo'),
              onTap: () => Navigator.pop(sheetContext, 'photo'),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('Add a video'),
              subtitle: const Text('Camp Status supports short video clips'),
              onTap: () => Navigator.pop(sheetContext, 'video'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'photo') {
      await _postPhoto();
    } else if (choice == 'video') {
      await _postVideo();
    } else if (choice == 'text') {
      await _postText();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Camp Status')),
      body: Consumer<StoriesProvider>(
        builder: (context, provider, _) {
          final statuses = provider.campStories;
          if (provider.campLoading && statuses.isEmpty) {
            return ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: [CampCardShimmer(tale: true, count: 3)],
            );
          }
          if (provider.campError != null && statuses.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 42,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Camp Status could not be loaded',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Check your connection and try again.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () =>
                          provider.load(scope: 'camp', forceRefresh: true),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }
          final own = statuses
              .where((story) => story.isOwn)
              .toList(growable: false);
          final representatives = <String, Story>{};
          for (final story in statuses) {
            if (story.isOwn) continue;
            final previous = representatives[story.userId];
            if (previous == null ||
                story.createdAt.isAfter(previous.createdAt)) {
              representatives[story.userId] = story;
            }
          }
          final railStories = representatives.values.toList()
            ..sort((a, b) {
              final viewedOrder = (a.viewed ? 1 : 0).compareTo(
                b.viewed ? 1 : 0,
              );
              if (viewedOrder != 0) return viewedOrder;
              return b.createdAt.compareTo(a.createdAt);
            });
          final statusCounts = <String, int>{};
          for (final story in statuses) {
            statusCounts.update(
              story.userId,
              (count) => count + 1,
              ifAbsent: () => 1,
            );
          }
          final children = <Widget>[
            CampStatusRail(
              own: own,
              stories: railStories,
              statusCounts: statusCounts,
              ownAvatarUrl: own.isNotEmpty
                  ? own.last.avatarUrl
                  : context.read<UserProvider>().user?.avatarUrl,
              onAdd: _chooseCreate,
              onOpen: (story) {
                final group = statuses
                    .where((item) => item.userId == story.userId)
                    .toList(growable: false);
                final initial = group.indexWhere((item) => item.id == story.id);
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) => StatusViewerScreen(
                      stories: group,
                      initialIndex: initial < 0 ? 0 : initial,
                      provider: provider,
                    ),
                  ),
                );
              },
              onOpenOwn: own.isEmpty
                  ? _chooseCreate
                  : () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) => StatusViewerScreen(
                            stories: own,
                            initialIndex: own.length - 1,
                            provider: provider,
                          ),
                        ),
                      );
                    },
            ),
            // A single compact native placement keeps the status surface
            // useful while browsing without inserting ads into the full-screen
            // status viewer or between a user's status items.
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Expanded(child: Divider(height: 1, thickness: 1)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'Sponsored',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .5,
                      ),
                    ),
                  ),
                  Expanded(child: Divider(height: 1, thickness: 1)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const CampNativeAdCard(placement: 'Camp Status', compact: true),
          ];
          // Camp Status is represented by the circular rail. Keep this route
          // as the creation/viewing entry point, but do not duplicate every
          // status as a second vertical card list.
          if (children.isNotEmpty) {
            return RefreshIndicator(
              triggerMode: RefreshIndicatorTriggerMode.anywhere,
              onRefresh: () => provider.load(scope: 'camp', forceRefresh: true),
              child: ListView(
                physics: campScrollPhysics,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: children,
              ),
            );
          }
          if (statuses.isEmpty) {
            children.add(
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 18, 12, 24),
                child: Column(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 44,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No Camp Status yet',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Share text, a photo, or a video. Camp Status disappears after 24 hours.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          } else {
            for (final story in statuses) {
              final style = StoryStyle.forTheme(context, story.styleKey);
              final mediaUrl = _absoluteMediaUrl(story.mediaUrl);
              final contentType = story.contentType?.toLowerCase().trim();
              final hasImage =
                  mediaUrl != null &&
                  (contentType?.startsWith('image') == true ||
                      contentType == 'photo');
              final hasVideo =
                  mediaUrl != null && contentType?.startsWith('video') == true;
              children.add(
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _statusCard(
                    context,
                    provider,
                    statuses,
                    story,
                    style,
                    mediaUrl,
                    hasImage,
                    hasVideo,
                  ),
                ),
              );
            }
          }
          return RefreshIndicator(
            triggerMode: RefreshIndicatorTriggerMode.anywhere,
            onRefresh: () => provider.load(scope: 'camp', forceRefresh: true),
            child: ListView(
              physics: campScrollPhysics,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: children,
            ),
          );
          /* LEGACY_SEPARATED_LIST_REMOVED
                if (index == 0) {
                  return CampStatusRail(
                    own: own,
                    stories: railStories,
                    statusCounts: statusCounts,
                    // Prefer the avatar returned with the user's Camp Status
                    // from the backend; fall back to the hydrated profile
                    // only before the first status has been created.
                    ownAvatarUrl: own.isNotEmpty
                        ? own.last.avatarUrl
                        : context.read<UserProvider>().user?.avatarUrl,
                    onAdd: _chooseCreate,
                    onOpen: (story) {
                      final group = statuses
                          .where((item) => item.userId == story.userId)
                          .toList(growable: false);
                      final initial = group.indexWhere(
                        (item) => item.id == story.id,
                      );
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) => StatusViewerScreen(
                            stories: group,
                            initialIndex: initial < 0 ? 0 : initial,
                            provider: provider,
                          ),
                        ),
                      );
                    },
                    onOpenOwn: own.isEmpty
                        ? _chooseCreate
                        : () {
                            Navigator.of(context, rootNavigator: true).push(
                              MaterialPageRoute(
                                builder: (_) => StatusViewerScreen(
                                  stories: own,
                                  initialIndex: own.length - 1,
                                  provider: provider,
                                ),
                              ),
                            );
                          },
                  );
                }
                if (statuses.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 18, 12, 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          size: 44,
                          color: colors.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No Camp Status yet',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Share text, a photo, or a video. Camp Status disappears after 24 hours.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }
                final story = statuses[index - 1];
                final style = StoryStyle.forTheme(context, story.styleKey);
                final mediaUrl = _absoluteMediaUrl(story.mediaUrl);
              final contentType = story.contentType?.toLowerCase().trim();
                final hasImage =
                    mediaUrl != null &&
                  (contentType?.startsWith('image') == true ||
                      contentType == 'photo');
                final hasVideo =
                    mediaUrl != null &&
                  contentType?.startsWith('video') == true;
                return Card(
                  clipBehavior: Clip.antiAlias,
                  elevation: 3,
                  child: InkWell(
                    onTap: () {
                      // A card represents one person's status sequence. Do
                      // not place every Camp status in the same viewer or a
                      // tap can jump to another person's update.
                      final group = statuses
                          .where((item) => item.userId == story.userId)
                          .toList(growable: false);
                      final initial = group.indexWhere(
                        (item) => item.id == story.id,
                      );
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(
                          builder: (_) => StatusViewerScreen(
                            stories: group,
                            initialIndex: initial < 0 ? 0 : initial,
                            provider: provider,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      // This card lives inside a ListView. Give the content a
                      // real vertical bound so Spacer/media previews cannot
                      // receive infinite height and break the viewport.
                      height: 180,
                      decoration: BoxDecoration(
                        color: hasImage ? null : style.background,
                        image: hasImage
                            ? DecorationImage(
                                image: NetworkImage(mediaUrl),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              GriotAvatar(
                                avatarUrl: story.avatarUrl,
                                radius: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      story.displayName,
                                      style: TextStyle(
                                        color: hasImage
                                            ? Colors.white
                                            : style.foreground,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (story.username != null &&
                                        story.username!.trim().isNotEmpty)
                                      Text(
                                        story.username!.startsWith('@')
                                            ? story.username!
                                            : '@${story.username}',
                                        style: TextStyle(
                                          color: hasImage
                                              ? Colors.white70
                                              : style.foreground.withValues(
                                                  alpha: .72,
                                                ),
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                _timeLeft(story.expiresAt),
                                style: TextStyle(
                                  color: hasImage
                                      ? Colors.white70
                                      : style.foreground.withValues(alpha: .75),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          if (story.text?.isNotEmpty == true) ...[
                            const Spacer(),
                            Text(
                              story.text!,
                              style: TextStyle(
                                color: hasImage
                                    ? Colors.white
                                    : style.foreground,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          if (hasVideo) ...[
                            const Spacer(),
                            Icon(
                              Icons.play_circle_fill_rounded,
                              size: 42,
                              color: style.foreground,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Video status · Tap to play',
                              style: TextStyle(color: style.foreground),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ); */
        },
      ),
    );
  }

  Widget _statusCard(
    BuildContext context,
    StoriesProvider provider,
    List<Story> statuses,
    Story story,
    StoryStyle style,
    String? mediaUrl,
    bool hasImage,
    bool hasVideo,
  ) {
    final foreground = hasImage ? Colors.white : style.foreground;
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 3,
      child: InkWell(
        onTap: () {
          final group = statuses
              .where((item) => item.userId == story.userId)
              .toList(growable: false);
          final initial = group.indexWhere((item) => item.id == story.id);
          Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => StatusViewerScreen(
                stories: group,
                initialIndex: initial < 0 ? 0 : initial,
                provider: provider,
              ),
            ),
          );
        },
        child: Container(
          height: 180,
          color: hasImage ? null : style.background,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImage)
                GriotFeedMedia(
                  url: mediaUrl!,
                  fit: BoxFit.cover,
                  cacheWidth: 900,
                  errorIcon: Icons.image_not_supported_outlined,
                ),
              if (hasImage)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black26, Colors.black54],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GriotAvatar(avatarUrl: story.avatarUrl, radius: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            story.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: foreground,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          _timeLeft(story.expiresAt),
                          style: TextStyle(
                            color: foreground.withValues(alpha: .8),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    if (story.text?.trim().isNotEmpty == true) ...[
                      const Spacer(),
                      Text(
                        story.text!.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ] else if (hasVideo) ...[
                      const Spacer(),
                      Icon(
                        Icons.play_circle_fill_rounded,
                        size: 42,
                        color: foreground,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Video status · Tap to play',
                        style: TextStyle(color: foreground),
                      ),
                    ] else if (mediaUrl != null) ...[
                      const Spacer(),
                      Text(
                        'Photo status · Tap to view',
                        style: TextStyle(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _timeLeft(DateTime expiry) {
    final remaining = expiry.difference(DateTime.now());
    if (remaining.inHours > 0) return '${remaining.inHours}h left';
    return '${remaining.inMinutes.clamp(1, 59)}m left';
  }

  String? _absoluteMediaUrl(String? value) {
    final raw = value?.trim();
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
}

/// Compact Camp Status rail shared by the Camp home and the full status page.
class CampStatusRail extends StatelessWidget {
  final List<Story> own;
  final List<Story> stories;
  final Map<String, int> statusCounts;
  final String? ownAvatarUrl;
  final VoidCallback onAdd;
  final VoidCallback onOpenOwn;
  final ValueChanged<Story> onOpen;
  final VoidCallback? onViewAll;

  const CampStatusRail({
    super.key,
    required this.own,
    required this.stories,
    this.statusCounts = const <String, int>{},
    this.ownAvatarUrl,
    required this.onAdd,
    required this.onOpenOwn,
    required this.onOpen,
    this.onViewAll,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Camp Status',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const Spacer(),
            if (own.isNotEmpty)
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            if (onViewAll != null && (own.isNotEmpty || stories.isNotEmpty))
              TextButton(
                onPressed: onViewAll,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                child: const Text('View all'),
              ),
            Text(
              '24 hours',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 148,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _CampStatusRailTile(
                label: own.isEmpty ? 'Your status' : 'Your update',
                avatarUrl: ownAvatarUrl,
                previewText: own.isEmpty ? null : own.last.text,
                previewMediaUrl: own.isEmpty ? null : own.last.mediaUrl,
                previewIsVideo: own.isEmpty
                    ? false
                    : own.last.contentType?.toLowerCase().startsWith('video') ==
                          true,
                isOwn: true,
                statusCount: own.length,
                hasUnviewed: false,
                onTap: own.isEmpty ? onAdd : onOpenOwn,
                onAdd: onAdd,
              ),
              ...stories.map(
                (story) => _CampStatusRailTile(
                  label: story.displayName,
                  avatarUrl: story.avatarUrl,
                  previewText: story.text,
                  previewMediaUrl: story.mediaUrl,
                  previewIsVideo:
                      story.contentType?.toLowerCase().startsWith('video') ==
                      true,
                  isOwn: false,
                  statusCount: statusCounts[story.userId] ?? 1,
                  hasUnviewed: !story.viewed,
                  onTap: () => onOpen(story),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CampStatusRailTile extends StatelessWidget {
  final String label;
  final String? avatarUrl;
  final bool isOwn;
  final int statusCount;
  final bool hasUnviewed;
  final String? previewText;
  final String? previewMediaUrl;
  final bool previewIsVideo;
  final VoidCallback onTap;
  final VoidCallback? onAdd;

  const _CampStatusRailTile({
    required this.label,
    required this.avatarUrl,
    required this.isOwn,
    this.statusCount = 1,
    required this.hasUnviewed,
    this.previewText,
    this.previewMediaUrl,
    this.previewIsVideo = false,
    required this.onTap,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final preview = previewText?.trim() ?? '';
    return SizedBox(
      width: 102,
      child: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: hasUnviewed || isOwn
                            ? colors.primary
                            : colors.outlineVariant,
                        width: 2.5,
                      ),
                    ),
                    child: GriotAvatar(avatarUrl: avatarUrl, radius: 29),
                  ),
                  if (isOwn)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Material(
                        color: colors.primary,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onAdd,
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colors.surface,
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.add_rounded,
                              size: 15,
                              color: colors.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (statusCount > 0)
                    Positioned(
                      top: -2,
                      right: -3,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 20),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colors.surface, width: 2),
                        ),
                        child: Text(
                          '$statusCount',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.onPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (previewMediaUrl != null || preview.isNotEmpty)
                Container(
                  width: 92,
                  height: 30,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: colors.surfaceContainerHighest,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (previewMediaUrl != null)
                        GriotFeedMedia(
                          url: previewMediaUrl!,
                          fit: BoxFit.cover,
                          cacheWidth: 240,
                          errorIcon: Icons.image_not_supported_outlined,
                        ),
                      if (previewMediaUrl != null)
                        ColoredBox(color: Colors.black.withValues(alpha: .28)),
                      if (previewIsVideo)
                        const Center(
                          child: Icon(
                            Icons.play_circle_fill_rounded,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      if (previewMediaUrl == null && preview.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
