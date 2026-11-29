import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/notification_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:video_player/video_player.dart';
import '../models/story_model.dart';
import '../providers/stories_provider.dart';
import '../services/media_api_service.dart';
import 'status_viewer_screen.dart';
import '../../auth/services/auth_storage_service.dart';
import '../widgets/chatting/voice_recording_sheet.dart';
import '../widgets/status_video_editor.dart';
import '../../../core/ui/widgets/griot_avatar.dart';
import '../../../core/ui/widgets/griot_feed_media.dart';

class StoriesScreen extends StatefulWidget {
  const StoriesScreen({super.key});
  @override
  State<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends State<StoriesScreen> {
  static const _maxVideoDuration = Duration(seconds: 60);
  final _controller = TextEditingController();
  final _statusSearchController = TextEditingController();
  Timer? _statusRefreshTimer;
  String _statusSearchQuery = '';
  String _selectedTextStyleKey = 'midnight';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<StoriesProvider>().load(),
    );
    // Stories do not use the messaging socket, so keep the status feed fresh
    // while this screen is open. The provider coalesces overlapping requests.
    _statusRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        unawaited(context.read<StoriesProvider>().load(forceRefresh: true));
      }
    });
  }

  @override
  void dispose() {
    _statusRefreshTimer?.cancel();
    _controller.dispose();
    _statusSearchController.dispose();
    super.dispose();
  }

  Future<void> _compose() async {
    _controller.clear();
    _selectedTextStyleKey = 'midnight';
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, sheetSetState) => AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (MediaQuery.sizeOf(sheetContext).height -
                            MediaQuery.viewInsetsOf(sheetContext).bottom -
                            24)
                        .clamp(
                          280.0,
                          MediaQuery.sizeOf(sheetContext).height * .92,
                        ),
              ),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                  decoration: BoxDecoration(
                    color: Theme.of(sheetContext).colorScheme.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(30),
                    ),
                    border: Border(
                      top: BorderSide(
                        color: Theme.of(sheetContext).colorScheme.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Theme.of(sheetContext)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Write a status',
                              style: Theme.of(sheetContext).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Share a thought with your friends',
                          style: Theme.of(sheetContext).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  sheetContext,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: StoryStyle.forTheme(
                            sheetContext,
                            _selectedTextStyleKey,
                          ).background,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: TextField(
                          controller: _controller,
                          autofocus: true,
                          maxLines: 8,
                          minLines: 4,
                          maxLength: Story.maxTextLength,
                          buildCounter:
                              (
                                _, {
                                required currentLength,
                                required isFocused,
                                maxLength,
                              }) => null,
                          textCapitalization: TextCapitalization.sentences,
                          style: TextStyle(
                            color: StoryStyle.forTheme(
                              sheetContext,
                              _selectedTextStyleKey,
                            ).foreground,
                            fontSize: 18,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            hintText: 'What is on your mind?',
                            hintStyle: TextStyle(
                              color: StoryStyle.forTheme(
                                sheetContext,
                                _selectedTextStyleKey,
                              ).foreground.withValues(alpha: .66),
                            ),
                            counterStyle: TextStyle(
                              color: StoryStyle.forTheme(
                                sheetContext,
                                _selectedTextStyleKey,
                              ).foreground.withValues(alpha: .70),
                            ),
                            filled: true,
                            fillColor: Colors.transparent,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.all(18),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Choose a style',
                          style: Theme.of(sheetContext).textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 72,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: StoryStyle.values.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, index) {
                            final isRandom = index == StoryStyle.values.length;
                            final style = isRandom
                                ? null
                                : StoryStyle.values[index];
                            final themedStyle = style == null
                                ? null
                                : StoryStyle.forTheme(sheetContext, style.key);
                            final selected = isRandom
                                ? _selectedTextStyleKey == 'random'
                                : _selectedTextStyleKey == style!.key;
                            final label = isRandom
                                ? 'Random'
                                : style!.key[0].toUpperCase() +
                                      style.key.substring(1);
                            return Semantics(
                              button: true,
                              selected: selected,
                              label: '$label status style',
                              child: GestureDetector(
                                onTap: () => sheetSetState(() {
                                  _selectedTextStyleKey = isRandom
                                      ? 'random'
                                      : style!.key;
                                }),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: 94,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: isRandom
                                        ? LinearGradient(
                                            colors: [
                                              Theme.of(
                                                sheetContext,
                                              ).colorScheme.primaryContainer,
                                              Theme.of(
                                                sheetContext,
                                              ).colorScheme.secondaryContainer,
                                              Theme.of(
                                                sheetContext,
                                              ).colorScheme.tertiaryContainer,
                                            ],
                                          )
                                        : null,
                                    color: themedStyle?.background,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: selected
                                          ? Theme.of(
                                              sheetContext,
                                            ).colorScheme.primary
                                          : Theme.of(
                                              sheetContext,
                                            ).colorScheme.outlineVariant,
                                      width: selected ? 2.2 : 1,
                                    ),
                                    boxShadow: selected
                                        ? [
                                            BoxShadow(
                                              color: Theme.of(sheetContext)
                                                  .colorScheme
                                                  .primary
                                                  .withValues(alpha: .22),
                                              blurRadius: 8,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        isRandom
                                            ? Icons.shuffle_rounded
                                            : Icons.text_fields_rounded,
                                        color:
                                            themedStyle?.foreground ??
                                            Theme.of(
                                              sheetContext,
                                            ).colorScheme.onPrimaryContainer,
                                        size: 18,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color:
                                              themedStyle?.foreground ??
                                              Theme.of(
                                                sheetContext,
                                              ).colorScheme.onSurface,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Spacer(),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _controller,
                            builder: (_, value, _) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Text(
                                '${value.text.length}/${Story.maxTextLength}',
                                style: Theme.of(
                                  sheetContext,
                                ).textTheme.labelSmall,
                              ),
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: () =>
                                Navigator.pop(sheetContext, _controller.text),
                            icon: const Icon(Icons.send_rounded, size: 18),
                            label: const Text('Share'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted || text == null || text.trim().isEmpty) return;
    final styleKey = _selectedTextStyleKey == 'random'
        ? StoryStyle.values[Random().nextInt(StoryStyle.values.length)].key
        : _selectedTextStyleKey;
    await context.read<StoriesProvider>().createText(text, styleKey: styleKey);
  }

  Future<void> _chooseStatusType() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (sheetContext) => SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
              decoration: BoxDecoration(
                color: Theme.of(sheetContext).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(
                        sheetContext,
                      ).colorScheme.onSurfaceVariant.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Create a status',
                          style: Theme.of(sheetContext).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Choose what you want to share.',
                      style: Theme.of(sheetContext).textTheme.bodySmall
                          ?.copyWith(
                            color: Theme.of(
                              sheetContext,
                            ).colorScheme.onSurfaceVariant,
                          ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        sheetContext,
                      ).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Theme.of(
                          sheetContext,
                        ).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: Theme.of(
                            sheetContext,
                          ).colorScheme.primaryContainer,
                          child: Icon(
                            Icons.person_outline_rounded,
                            color: Theme.of(
                              sheetContext,
                            ).colorScheme.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Start a new status',
                            style: Theme.of(sheetContext).textTheme.bodyLarge
                                ?.copyWith(
                                  color: Theme.of(
                                    sheetContext,
                                  ).colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 16,
                          color: Theme.of(
                            sheetContext,
                          ).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: constraints.maxWidth < 360 ? 1.28 : 1.42,
                    children: [
                      _StatusTypeOption(
                        icon: Icons.text_fields_rounded,
                        label: 'Text',
                        subtitle: 'Write an update',
                        onTap: () => Navigator.pop(sheetContext, 'text'),
                      ),
                      _StatusTypeOption(
                        icon: Icons.photo_outlined,
                        label: 'Photo',
                        subtitle: 'Share a moment',
                        onTap: () => Navigator.pop(sheetContext, 'image'),
                      ),
                      _StatusTypeOption(
                        icon: Icons.videocam_outlined,
                        label: 'Video',
                        subtitle: 'Share a clip',
                        onTap: () => Navigator.pop(sheetContext, 'video'),
                      ),
                      _StatusTypeOption(
                        icon: Icons.mic_none_rounded,
                        label: 'Audio',
                        subtitle: 'Record your voice',
                        onTap: () => Navigator.pop(sheetContext, 'audio'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (type == 'text') return _compose();
    if (type == 'audio') return _composeAudio();
    if (type == 'image' || type == 'video') {
      return _composeMedia(forcedChoice: type);
    }
  }

  Future<void> _composeAudio() async {
    VoiceRecordingSheet.show(
      context,
      conversationId: 'status',
      fullScreenPreview: true,
      onSend: (filePath, caption) async {
        try {
          await context.read<StoriesProvider>().createMedia(
            filePath,
            context.read<MediaApiService>(),
            caption: caption.trim().isEmpty ? null : caption.trim(),
          );
        } catch (error) {
          if (mounted) {
            NotificationService.showError(
              context,
              'Could not post video status: $error',
            );
          }
        }
      },
    );
  }

  Future<void> _composeMedia({String? forcedChoice}) async {
    final picker = ImagePicker();
    final choice =
        forcedChoice ??
        await showModalBottomSheet<String>(
          context: context,
          useRootNavigator: true,
          useSafeArea: true,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          showDragHandle: false,
          builder: (sheetContext) {
            final colors = Theme.of(sheetContext).colorScheme;
            return SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  border: Border(
                    top: BorderSide(color: colors.primary, width: 1.5),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.onSurfaceVariant.withValues(alpha: .25),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Add a status',
                            style: Theme.of(sheetContext).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: colors.primaryContainer,
                            child: Icon(
                              Icons.photo_library_outlined,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Choose a photo or video from your device',
                              style: Theme.of(sheetContext).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StatusTypeOption(
                      icon: Icons.photo_outlined,
                      label: 'Photo',
                      subtitle: 'Choose an image',
                      onTap: () => Navigator.pop(sheetContext, 'image'),
                    ),
                    _StatusTypeOption(
                      icon: Icons.videocam_outlined,
                      label: 'Video',
                      subtitle: 'Choose a clip',
                      onTap: () => Navigator.pop(sheetContext, 'video'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
    if (!mounted || choice == null) return;
    final file = choice == 'video'
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(source: ImageSource.gallery);
    if (!mounted || file == null) return;
    var mediaPath = file.path;
    if (choice == 'image') {
      final cropped = await ImageCropper().cropImage(
        sourcePath: mediaPath,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 92,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Edit photo status',
            toolbarColor: Theme.of(context).colorScheme.surface,
            toolbarWidgetColor: Theme.of(context).colorScheme.onSurface,
            lockAspectRatio: false,
          ),
          IOSUiSettings(title: 'Edit photo status'),
        ],
      );
      if (!mounted || cropped == null) return;
      mediaPath = cropped.path;
    } else {
      final editedPath = await StatusVideoEditor.show(context, File(mediaPath));
      if (!mounted || editedPath == null || editedPath.isEmpty) return;
      mediaPath = editedPath;
    }

    VideoPlayerController? previewController;
    if (choice == 'video') {
      previewController = VideoPlayerController.file(File(mediaPath));
      try {
        await previewController.initialize();
        if (previewController.value.duration > _maxVideoDuration) {
          if (mounted) {
            NotificationService.showError(
              context,
              'Status videos can be up to 60 seconds. Please choose a shorter clip.',
            );
          }
          await previewController.dispose();
          return;
        }
        await previewController.setLooping(true);
        await previewController.play();
      } catch (_) {
        await previewController.dispose();
        if (mounted) {
          NotificationService.showError(
            context,
            'This video could not be previewed.',
          );
        }
        return;
      }
    }
    if (!mounted) return;
    String? caption;
    try {
      caption = await _captionForMedia(
        choice == 'video' ? 'Video status' : 'Photo status',
        mediaPath: mediaPath,
        videoController: previewController,
      );
    } finally {
      // The caption sheet can rebuild once during its closing animation. Do
      // not dispose the controller while its VideoPlayer is still mounted.
      final controller = previewController;
      if (controller != null) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        await controller.dispose();
      }
    }
    if (!mounted || caption == null) return;
    try {
      await context.read<StoriesProvider>().createMedia(
        mediaPath,
        context.read<MediaApiService>(),
        caption: caption,
      );
    } catch (error) {
      if (mounted) {
        NotificationService.showError(
          context,
          'Could not post video status: $error',
        );
      }
    }
  }

  Future<String?> _captionForMedia(
    String title, {
    required String mediaPath,
    VideoPlayerController? videoController,
  }) async {
    _controller.clear();
    return showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        final mediaQuery = MediaQuery.of(sheetContext);
        final keyboardInset = mediaQuery.viewInsets.bottom;
        final availableHeight = (mediaQuery.size.height - keyboardInset - 24)
            .clamp(280.0, mediaQuery.size.height * .92);
        final previewHeight = keyboardInset > 0
            ? 180.0
            : (mediaQuery.size.height * .56).clamp(300.0, 520.0);
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: keyboardInset > 0
                    ? 280
                    : mediaQuery.size.height * .9,
                maxHeight: availableHeight,
              ),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(30),
                    ),
                    border: Border(
                      top: BorderSide(color: colors.primary, width: 1.5),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.onSurfaceVariant.withValues(
                            alpha: 0.25,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Add a caption',
                              style: Theme.of(sheetContext).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: SizedBox(
                          height: previewHeight,
                          width: double.infinity,
                          child: videoController != null
                              ? Center(
                                  child: AspectRatio(
                                    aspectRatio:
                                        videoController.value.aspectRatio,
                                    child: VideoPlayer(videoController),
                                  ),
                                )
                              : Image.file(
                                  File(mediaPath),
                                  fit: BoxFit.contain,
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _controller,
                        autofocus: true,
                        maxLines: 3,
                        maxLength: Story.maxCaptionLength,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'Say something about this $title',
                          filled: true,
                          fillColor: colors.surfaceContainerHighest.withValues(
                            alpha: 0.55,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(
                            sheetContext,
                            _controller.text.trim(),
                          ),
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: const Text('Post'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Status',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            onPressed: _composeMedia,
            tooltip: 'Add photo or video',
            icon: const Icon(Icons.photo_camera_outlined),
          ),
          IconButton(
            onPressed: _compose,
            tooltip: 'Add text status',
            icon: const Icon(Icons.edit_rounded),
          ),
        ],
      ),
      body: Consumer<StoriesProvider>(
        builder: (context, provider, _) {
          if (provider.loading && provider.stories.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          final own = provider.stories.where((story) => story.isOwn).toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
          final friends =
              provider.stories.where((story) => !story.isOwn).toList()
                ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
          final friendGroups = <String, List<Story>>{};
          for (final story in friends) {
            friendGroups.putIfAbsent(story.userId, () => <Story>[]).add(story);
          }
          final query = _statusSearchQuery.trim().toLowerCase();
          final filteredFriendGroups = <String, List<Story>>{};
          for (final entry in friendGroups.entries) {
            final representative = entry.value.last;
            final matches =
                query.isEmpty ||
                representative.displayName.toLowerCase().contains(query) ||
                (representative.username?.toLowerCase().contains(query) ??
                    false) ||
                entry.value.any(
                  (story) => story.text?.toLowerCase().contains(query) ?? false,
                );
            if (matches) filteredFriendGroups[entry.key] = entry.value;
          }
          final friendRepresentatives =
              filteredFriendGroups.values
                  .map((stories) => stories.last)
                  .toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          final recentGroups = <String, List<Story>>{};
          final viewedGroups = <String, List<Story>>{};
          for (final entry in filteredFriendGroups.entries) {
            final target = entry.value.any((story) => !story.viewed)
                ? recentGroups
                : viewedGroups;
            target[entry.key] = entry.value;
          }
          final recentRepresentatives =
              recentGroups.values.map((stories) => stories.last).toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          final viewedRepresentatives =
              viewedGroups.values.map((stories) => stories.last).toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return RefreshIndicator(
            onRefresh: () => provider.load(forceRefresh: true),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Updates disappear after 24 hours',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                _statusSectionTitle(context, 'Your updates', own.length),
                const SizedBox(height: 10),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 0.82,
                  children: [
                    _AddStatusGridTile(onTap: _chooseStatusType),
                    if (own.isNotEmpty)
                      _OwnStatusGridTile(
                        story: own.last,
                        updateCount: own.length,
                        onTap: () => _openViewer(provider, own, 0),
                        onViewers: () => _showViewers(provider, own.last),
                        onDelete: () =>
                            _confirmDeleteStatus(provider, own.last),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                _statusSectionTitle(
                  context,
                  'Recent updates',
                  recentRepresentatives.length,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _statusSearchController,
                  onChanged: (value) =>
                      setState(() => _statusSearchQuery = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search friends’ statuses',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _statusSearchQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _statusSearchController.clear();
                              setState(() => _statusSearchQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    filled: true,
                    fillColor: colors.surfaceContainerHighest.withValues(
                      alpha: 0.55,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (friends.isEmpty)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.people_outline,
                        color: colors.onSurfaceVariant,
                      ),
                      title: const Text('No friends have posted yet'),
                      subtitle: const Text(
                        'New status updates from your accepted friends will appear here.',
                      ),
                    ),
                  )
                else if (friendRepresentatives.isEmpty)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.search_off_rounded,
                        color: colors.onSurfaceVariant,
                      ),
                      title: const Text('No matching statuses'),
                      subtitle: Text(
                        'No friend status matches “$_statusSearchQuery”.',
                      ),
                    ),
                  )
                else if (recentRepresentatives.isNotEmpty)
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: recentRepresentatives.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          // Give each friend's update enough room for a
                          // readable preview and a generous media surface.
                          // Three tiny tiles made status cards feel like a
                          // cramped gallery rather than stories.
                          crossAxisCount: 2,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 0.72,
                        ),
                    itemBuilder: (context, index) {
                      final story = recentRepresentatives[index];
                      final group = recentGroups[story.userId]!;
                      return _StoryGridTile(
                        story: story,
                        updateCount: group.length,
                        hasUnviewed: group.any((item) => !item.viewed),
                        onTap: () => _openViewer(provider, group, 0),
                      );
                    },
                  ),
                if (viewedRepresentatives.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _statusSectionTitle(
                    context,
                    'Viewed updates',
                    viewedRepresentatives.length,
                  ),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: viewedRepresentatives.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 0.72,
                        ),
                    itemBuilder: (context, index) {
                      final story = viewedRepresentatives[index];
                      final group = viewedGroups[story.userId]!;
                      return _StoryGridTile(
                        story: story,
                        updateCount: group.length,
                        hasUnviewed: false,
                        onTap: () => _openViewer(provider, group, 0),
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 30),
        child: FloatingActionButton.extended(
          onPressed: _chooseStatusType,
          icon: const Icon(Icons.add_rounded),
          label: const Text(
            'Add status',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _statusSectionTitle(BuildContext context, String title, int count) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
        ),
        if (count > 0)
          Text(
            '$count',
            style: TextStyle(
              color: colors.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
      ],
    );
  }

  void _openViewer(
    StoriesProvider provider,
    List<Story> stories,
    int initialIndex,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StatusViewerScreen(
          // Keep each person's status sequence together. Opening your own
          // update must never place friends' statuses beside it in the same
          // viewer, and opening a friend must stay within that friend's
          // updates only.
          stories: List<Story>.unmodifiable(stories),
          initialIndex: initialIndex,
          provider: provider,
        ),
      ),
    );
  }

  Future<void> _showViewers(StoriesProvider provider, Story story) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: FutureBuilder<List<StoryViewer>>(
            future: provider.listViewers(story.id),
            builder: (context, snapshot) {
              final viewers = snapshot.data ?? const <StoryViewer>[];
              return ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .68,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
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
                      const SizedBox(height: 14),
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
                                  : 'No one has viewed your active statuses yet.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: colors.onSurfaceVariant),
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
                                      : 'Viewed ${_formatStatusViewTime(viewer.viewedAt!)}',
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

  String _formatStatusViewTime(DateTime value) {
    final difference = DateTime.now().difference(value);
    if (difference.inMinutes < 1) return 'just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inDays < 1) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }

  Future<void> _confirmDeleteStatus(
    StoriesProvider provider,
    Story story,
  ) async {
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
    if (mounted && confirmed == true) {
      try {
        await provider.delete(story);
        if (mounted) {
          NotificationService.showSuccess(context, 'Status deleted');
        }
      } catch (error) {
        if (mounted) {
          NotificationService.showError(
            context,
            'Could not delete status: $error',
          );
        }
      }
    }
  }
}

List<Color> _storyGradient(Color base, ColorScheme colors) => [
  base,
  Color.lerp(base, colors.shadow, .28) ?? base,
];

bool _isImageStory(Story story) {
  final url = story.mediaUrl?.trim();
  if (url == null || url.isEmpty) return false;
  final type = story.contentType?.trim().toLowerCase() ?? '';
  if (type == 'image' || type.startsWith('image/')) return true;
  // Some older story rows did not persist a MIME type. The stable media
  // endpoint still points to the image, so use its extension as a fallback.
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  if (RegExp(r'\.(jpe?g|png|gif|webp|heic|heif)(?:$|\?)').hasMatch(path)) {
    return true;
  }
  // Stable `/api/media/<id>` URLs intentionally have no file extension. If
  // an older row omitted its MIME type, treat an unclassified media object as
  // an image unless its URL clearly identifies audio/video content.
  final isVideo =
      type == 'video' ||
      type.startsWith('video/') ||
      RegExp(r'\.(mp4|mov|m4v|webm|m3u8)(?:$|\?)').hasMatch(path);
  final isAudio =
      type == 'audio' ||
      type.startsWith('audio/') ||
      RegExp(r'\.(mp3|m4a|wav|aac|ogg)(?:$|\?)').hasMatch(path);
  return !isVideo && !isAudio;
}

class _AddStatusGridTile extends StatelessWidget {
  final VoidCallback onTap;

  const _AddStatusGridTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.primaryContainer, colors.secondaryContainer],
          ),
          border: Border(
            top: BorderSide(
              color: colors.primary.withValues(alpha: .6),
              width: 1.2,
            ),
            bottom: BorderSide(
              color: colors.primary.withValues(alpha: .6),
              width: 1.2,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: .10),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              top: 14,
              right: 14,
              child: CircleAvatar(
                radius: 16,
                backgroundColor: colors.primary,
                child: Icon(Icons.add_rounded, color: colors.onPrimary),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 34,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Add status',
                    style: TextStyle(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Photo, video or text',
                    style: TextStyle(
                      color: colors.onPrimaryContainer.withValues(alpha: .72),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnStatusGridTile extends StatelessWidget {
  final Story story;
  final int updateCount;
  final VoidCallback onTap;
  final VoidCallback onViewers;
  final VoidCallback onDelete;

  const _OwnStatusGridTile({
    required this.story,
    required this.updateCount,
    required this.onTap,
    required this.onViewers,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = Theme.of(context).colorScheme;
    final hasImage = _isImageStory(story);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: colors.surfaceContainerLow,
          border: Border(
            top: BorderSide(
              color: colors.primary.withValues(alpha: .6),
              width: 1.2,
            ),
            bottom: BorderSide(
              color: colors.primary.withValues(alpha: .6),
              width: 1.2,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: theme.shadowColor.withValues(alpha: .12),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImage)
                GriotFeedMedia(
                  url: story.mediaUrl!,
                  fit: BoxFit.cover,
                  cacheWidth: 900,
                  cacheHeight: 900,
                )
              else
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _storyGradient(
                        StoryStyle.forTheme(context, story.styleKey).background,
                        colors,
                      ),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      story.text?.isNotEmpty == true
                          ? story.text!
                          : 'Your status',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: StoryStyle.forTheme(
                          context,
                          story.styleKey,
                        ).foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        colors.shadow.withValues(alpha: .72),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 8,
                bottom: 8,
                child: Text(
                  updateCount > 1 ? '$updateCount updates' : 'Your status',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Positioned(
                top: 6,
                right: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        padding: EdgeInsets.zero,
                        tooltip: 'See viewers',
                        onPressed: onViewers,
                        icon: Icon(
                          Icons.visibility_outlined,
                          color: colors.onSurface,
                          size: 17,
                        ),
                      ),
                      PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          color: colors.onSurface,
                          size: 18,
                        ),
                        onSelected: (_) => onDelete(),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete status'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoryGridTile extends StatelessWidget {
  final Story story;
  final int updateCount;
  final bool hasUnviewed;
  final VoidCallback onTap;

  const _StoryGridTile({
    required this.story,
    required this.updateCount,
    required this.hasUnviewed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = Theme.of(context).colorScheme;
    final hasImage = _isImageStory(story);
    final hasVideo =
        story.mediaUrl != null &&
        (story.contentType?.toLowerCase() == 'video' ||
            story.contentType?.toLowerCase().startsWith('video/') == true);
    final remaining = story.expiresAt.difference(DateTime.now());
    final timeLabel = remaining.inHours > 0
        ? '${remaining.inHours}h left'
        : '${remaining.inMinutes.clamp(1, 59)}m left';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          border: Border(
            top: BorderSide(
              color: hasUnviewed
                  ? colors.primary.withValues(alpha: .6)
                  : colors.primary.withValues(alpha: .28),
              width: 1.2,
            ),
            bottom: BorderSide(
              color: hasUnviewed
                  ? colors.primary.withValues(alpha: .6)
                  : colors.primary.withValues(alpha: .28),
              width: 1.2,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: theme.shadowColor.withValues(alpha: .10),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasImage)
                      GriotFeedMedia(
                        url: story.mediaUrl!,
                        fit: BoxFit.cover,
                        cacheWidth: 900,
                        cacheHeight: 900,
                      )
                    else if (hasVideo)
                      _StatusVideoThumbnail(
                        url: story.mediaUrl!,
                        fallback: _statusPlaceholder(
                          colors,
                          video: true,
                          text: story.text,
                          styleKey: story.styleKey,
                        ),
                      )
                    else
                      _statusPlaceholder(
                        colors,
                        text: story.text,
                        styleKey: story.styleKey,
                      ),
                    if (hasVideo)
                      Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.72),
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: colors.onSurface,
                              size: 26,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 1400),
                        curve: Curves.easeOutCubic,
                        builder: (context, progress, child) => Transform.scale(
                          scale: 0.92 + (progress * 0.08),
                          child: Container(
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: hasUnviewed
                                  ? SweepGradient(
                                      colors: [
                                        colors.primary,
                                        colors.tertiary,
                                        colors.secondary,
                                        colors.primary,
                                      ],
                                    )
                                  : null,
                              color: hasUnviewed ? null : colors.surface,
                              border: hasUnviewed
                                  ? null
                                  : Border.all(
                                      color: colors.outline.withValues(
                                        alpha: 0.45,
                                      ),
                                      width: 2,
                                    ),
                              boxShadow: hasUnviewed
                                  ? [
                                      BoxShadow(
                                        color: colors.primary.withValues(
                                          alpha: 0.25,
                                        ),
                                        blurRadius: 14,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: GriotAvatar(
                              radius: 22,
                              avatarUrl: story.avatarUrl,
                              backgroundColor: colors.primaryContainer,
                              iconColor: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      story.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      updateCount > 1
                          ? '$updateCount updates · $timeLabel'
                          : (story.text?.isNotEmpty == true
                                ? story.text!
                                : '${hasVideo
                                      ? 'Video'
                                      : hasImage
                                      ? 'Photo'
                                      : 'Text'} · $timeLabel'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusPlaceholder(
    ColorScheme colors, {
    bool video = false,
    String? text,
    String? styleKey,
  }) {
    final style = StoryStyle.forColors(colors, styleKey);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _storyGradient(style.background, colors),
        ),
      ),
      child: Center(
        child: video
            ? Icon(Icons.videocam_outlined, size: 42, color: style.foreground)
            : Text(
                text?.isNotEmpty == true ? text! : 'Status',
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: style.foreground,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
      ),
    );
  }
}

/// Loads the first frame of a video status for the status grid. The viewer
/// remains responsible for playback; this lightweight preview makes video
/// statuses recognisable before they are opened without auto-playing every
/// video in a scrolling list.
class _StatusVideoThumbnail extends StatefulWidget {
  const _StatusVideoThumbnail({required this.url, required this.fallback});
  final String url;
  final Widget fallback;

  @override
  State<_StatusVideoThumbnail> createState() => _StatusVideoThumbnailState();
}

class _StatusVideoThumbnailState extends State<_StatusVideoThumbnail> {
  VideoPlayerController? _controller;
  Future<void>? _initialization;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = await AuthStorageService().getAccessToken();
    if (!mounted) return;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      httpHeaders: token == null || token.isEmpty
          ? const <String, String>{}
          : <String, String>{'Authorization': 'Bearer $token'},
    );
    _controller = controller;
    final future = controller.initialize();
    _initialization = future;
    try {
      await future.timeout(const Duration(seconds: 8));
      if (mounted) setState(() {});
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _controller = null);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || _initialization == null) return widget.fallback;
    return FutureBuilder<void>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.hasError || !controller.value.isInitialized) {
          return widget.fallback;
        }
        return FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: controller.value.size.width,
            height: controller.value.size.height,
            child: VideoPlayer(controller),
          ),
        );
      },
    );
  }
}

class _StatusTypeOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  const _StatusTypeOption({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          border: Border(
            top: BorderSide(
              color: colors.primary.withValues(alpha: .6),
              width: 1.2,
            ),
            bottom: BorderSide(
              color: colors.primary.withValues(alpha: .6),
              width: 1.2,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: .09),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: colors.primary),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
