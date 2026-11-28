import 'package:flutter/foundation.dart';
import '../models/story_model.dart';
import '../services/stories_api_service.dart';
import '../services/media_api_service.dart';

class StoriesProvider extends ChangeNotifier {
  final StoriesApiService api;
  StoriesProvider({required this.api});
  List<Story> _stories = const [];
  bool _loading = false;
  List<Story> get stories => _stories;
  bool get loading => _loading;

  Future<void> load({bool forceRefresh = false}) async {
    if (_loading) return;
    _loading = true;
    notifyListeners();
    try {
      final now = DateTime.now();
      _stories = (await api.list(
        forceRefresh: forceRefresh,
      )).where((story) => story.expiresAt.isAfter(now)).toList(growable: false);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> createText(String text, {String styleKey = 'midnight'}) async {
    await api.create(text: text, styleKey: styleKey);
    await load(forceRefresh: true);
  }

  Future<void> createMedia(
    String filePath,
    MediaApiService mediaApi, {
    String? caption,
  }) async {
    final upload = await mediaApi.uploadMedia(filePath);
    final mediaId = upload['id']?.toString();
    if (mediaId == null || mediaId.isEmpty || mediaId == 'null') {
      throw StateError('Media upload did not return an id.');
    }
    await api.create(
      mediaId: mediaId,
      text: caption,
      contentType: upload['contentType']?.toString(),
    );
    await load(forceRefresh: true);
  }

  Future<void> delete(Story story) async {
    await api.delete(story.id);
    _stories = _stories.where((item) => item.id != story.id).toList();
    notifyListeners();
  }

  Future<void> markViewed(Story story) async {
    if (story.viewed || story.isOwn) return;
    // Mark locally first so the Recent/Viewed sections update immediately,
    // even if the network request is still in flight or the viewer advances
    // to the next status before the response arrives.
    _stories = _stories
        .map((item) => item.id == story.id ? item.copyWith(viewed: true) : item)
        .toList(growable: false);
    notifyListeners();
    try {
      await api.view(story.id);
    } catch (_) {
      // A transient view-write failure must not prevent the user from moving
      // through the status viewer. The next refresh reconciles server state.
    }
  }

  Future<List<StoryViewer>> listViewers(String storyId) =>
      api.listViewers(storyId);
}
