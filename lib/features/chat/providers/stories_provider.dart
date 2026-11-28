import 'package:flutter/foundation.dart';
import '../models/story_model.dart';
import '../services/stories_api_service.dart';
import '../services/media_api_service.dart';

class StoriesProvider extends ChangeNotifier {
  final StoriesApiService api;
  StoriesProvider({required this.api});
  List<Story> _stories = const [];
  List<Story> _campStories = const [];
  bool _loading = false;
  bool _campLoading = false;
  String? _campError;
  List<Story> get stories => _stories;
  List<Story> get campStories => _campStories;
  bool get loading => _loading;
  bool get campLoading => _campLoading;
  String? get campError => _campError;

  Future<void> load({
    bool forceRefresh = false,
    String scope = 'friends',
  }) async {
    final isCamp = scope == 'camp';
    if (isCamp ? _campLoading : _loading) return;
    if (isCamp) {
      _campLoading = true;
      _campError = null;
    } else {
      _loading = true;
    }
    notifyListeners();
    try {
      final now = DateTime.now();
      final loaded = (await api.list(forceRefresh: forceRefresh, scope: scope))
          .where(
            (story) =>
                story.expiresAt.isAfter(now) &&
                // Camp has its own status stream. A personal status only
                // appears here when the backend explicitly links it to Camp
                // by returning scope=camp.
                (scope == 'camp'
                    ? story.scope == 'camp'
                    : story.scope == 'friends'),
          )
          .toList(growable: false);
      if (scope == 'camp') {
        _campStories = loaded;
      } else {
        _stories = loaded;
      }
    } catch (error) {
      if (isCamp) {
        _campError = error.toString();
      } else {
        rethrow;
      }
    } finally {
      if (isCamp) {
        _campLoading = false;
      } else {
        _loading = false;
      }
      notifyListeners();
    }
  }

  Future<void> createText(
    String text, {
    String styleKey = 'midnight',
    String scope = 'friends',
  }) async {
    await api.create(text: text, styleKey: styleKey, scope: scope);
    await load(forceRefresh: true, scope: scope);
  }

  Future<void> createMedia(
    String filePath,
    MediaApiService mediaApi, {
    String? caption,
    String scope = 'friends',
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
      scope: scope,
    );
    await load(forceRefresh: true, scope: scope);
  }

  Future<void> delete(Story story) async {
    await api.delete(story.id);
    _stories = _stories.where((item) => item.id != story.id).toList();
    _campStories = _campStories.where((item) => item.id != story.id).toList();
    notifyListeners();
  }

  Future<void> markViewed(Story story) async {
    if (story.viewed || story.isOwn) return;
    // Mark locally first so the Recent/Viewed sections update immediately,
    // even if the network request is still in flight or the viewer advances
    // to the next status before the response arrives.
    final source = story.scope == 'camp' ? _campStories : _stories;
    final updated = source
        .map((item) => item.id == story.id ? item.copyWith(viewed: true) : item)
        .toList(growable: false);
    if (story.scope == 'camp') {
      _campStories = updated;
    } else {
      _stories = updated;
    }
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
