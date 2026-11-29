import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../models/story_model.dart';

class StoriesApiService {
  final ApiClient _client;
  StoriesApiService({required ApiClient client}) : _client = client;

  Future<List<Story>> list({
    bool forceRefresh = false,
    String scope = 'friends',
  }) async {
    final response = await _client.get(
      Uri.parse(
        ApiConfig.stories,
      ).replace(queryParameters: {'scope': scope}).toString(),
      forceRefresh: forceRefresh,
    );
    // Production has returned both `{data: [...]}` and `{data: {stories: [...]}}`
    // over the lifetime of the endpoint. Accept both so a successful response
    // cannot silently become an empty Camp Status rail.
    // Be tolerant of the response envelope used by older deployments
    // (`data`, `result`, or `payload`, sometimes nested more than once).
    // A successful response must never become a blank Camp Status page just
    // because one proxy added another envelope.
    dynamic data = response;
    for (var depth = 0; depth < 4 && data is Map; depth++) {
      final map = Map<String, dynamic>.from(data);
      final next =
          map['stories'] ??
          map['statuses'] ??
          map['items'] ??
          map['data'] ??
          map['result'] ??
          map['payload'];
      if (next == null || identical(next, data)) break;
      data = next;
    }
    return data is List
        ? data
              .whereType<Map>()
              .map(
                (e) => Story.fromJson(
                  Map<String, dynamic>.from(e),
                  fallbackScope: scope,
                ),
              )
              .toList()
        : <Story>[];
  }

  Future<Story> create({
    String? text,
    String? mediaId,
    String? styleKey,
    String? contentType,
    String scope = 'friends',
  }) async {
    final response = await _client.post(
      ApiConfig.stories,
      body: {
        if (text != null && text.trim().isNotEmpty) 'text': text.trim(),
        if (styleKey != null && styleKey.trim().isNotEmpty)
          'styleKey': styleKey,
        if (contentType != null && contentType.trim().isNotEmpty)
          'contentType': contentType,
        'scope': scope,
        ...?mediaId == null ? null : {'mediaId': mediaId},
      },
    );
    final data = response is Map ? response['data'] : response;
    return Story.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> view(String storyId) =>
      _client.post(ApiConfig.storyView(storyId));

  Future<List<StoryViewer>> listViewers(String storyId) async {
    final response = await _client.get(
      ApiConfig.storyViewers(storyId),
      forceRefresh: true,
    );
    final data = response is Map ? response['data'] : response;
    return data is List
        ? data
              .whereType<Map>()
              .map((e) => StoryViewer.fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : <StoryViewer>[];
  }

  Future<void> delete(String storyId) =>
      _client.delete(ApiConfig.story(storyId));
}
