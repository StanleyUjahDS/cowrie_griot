import 'dart:io';

import 'package:flutter/material.dart';
import '../../../core/services/notification_service.dart';
import 'package:video_trimmer/video_trimmer.dart';

/// Lightweight editor used before a video is posted as a status.
/// It keeps the original file untouched and returns a trimmed copy.
class StatusVideoEditor extends StatefulWidget {
  final File file;

  const StatusVideoEditor({super.key, required this.file});

  static Future<String?> show(BuildContext context, File file) {
    return showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StatusVideoEditor(file: file),
    );
  }

  @override
  State<StatusVideoEditor> createState() => _StatusVideoEditorState();
}

class _StatusVideoEditorState extends State<StatusVideoEditor> {
  final Trimmer _trimmer = Trimmer();
  double _start = 0;
  double _end = 60000;
  bool _loading = true;
  bool _saving = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await _trimmer.loadVideo(videoFile: widget.file);
      final duration = _trimmer.videoPlayerController?.value.duration;
      if (duration != null) _end = duration.inMilliseconds.toDouble();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _trimmer.saveTrimmedVideo(
        startValue: _start,
        endValue: _end,
        outputType: OutputType.video,
        onSave: (path) {
          if (!mounted) return;
          if (path == null || path.isEmpty) {
            setState(() => _saving = false);
            NotificationService.showError(
              context,
              'Could not edit this video.',
            );
            return;
          }
          Navigator.of(context).pop(path);
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      NotificationService.showError(context, 'Could not edit this video.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .82,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Edit video status',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              Text(
                'Trim the clip before adding your caption. Status videos can be up to 60 seconds.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : Center(
                        child: AspectRatio(
                          aspectRatio: 9 / 16,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: VideoViewer(trimmer: _trimmer),
                          ),
                        ),
                      ),
              ),
              TrimViewer(
                trimmer: _trimmer,
                viewerHeight: 56,
                viewerWidth: MediaQuery.sizeOf(context).width,
                maxVideoLength: const Duration(seconds: 60),
                onChangeStart: (value) => _start = value,
                onChangeEnd: (value) => _end = value,
                onChangePlaybackState: (value) {
                  if (mounted) setState(() => _playing = value);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  IconButton(
                    tooltip: _playing ? 'Pause preview' : 'Play preview',
                    onPressed: _loading
                        ? null
                        : () async {
                            final playing = await _trimmer.videoPlaybackControl(
                              startValue: _start,
                              endValue: _end,
                            );
                            if (mounted) setState(() => _playing = playing);
                          },
                    icon: Icon(
                      _playing
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                      size: 34,
                    ),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _loading || _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: const Text('Use edited video'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
