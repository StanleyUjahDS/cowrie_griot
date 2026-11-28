import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

class MediaApiService {
  final ApiClient _apiClient;

  MediaApiService({required ApiClient apiClient}) : _apiClient = apiClient;

  Future<Map<String, dynamic>> uploadMedia(
    String filePath, {
    String? conversationId,
    bool optimizeImages = true,
  }) async {
    final prepared = optimizeImages
        ? await _prepareImageForUpload(filePath)
        : _PreparedUpload(filePath: filePath);
    final file = File(prepared.filePath);
    final filename = path.basename(prepared.filePath);
    final sizeBytes = await file.length();
    final contentType =
        prepared.contentType ?? _getContentType(prepared.filePath);

    // 1. Presign
    final presignResponse = await _apiClient.post(
      ApiConfig.mediaPresign,
      body: {
        'filename': filename,
        'contentType': contentType,
        'sizeBytes': sizeBytes,
        ...?conversationId == null ? null : {'conversationId': conversationId},
      },
    );

    final presignData = _getData(presignResponse);
    final mediaId = presignData['id'].toString();
    final uploadUrl = presignData['uploadUrl'].toString();

    // 2. Upload to S3 (Raw PUT)
    final fileBytes = await file.readAsBytes();
    final putResponse = await http.put(
      Uri.parse(uploadUrl),
      body: fileBytes,
      headers: {'Content-Type': contentType},
    );

    if (putResponse.statusCode < 200 || putResponse.statusCode >= 300) {
      throw Exception('S3 Upload failed: ${putResponse.statusCode}');
    }

    // 3. Complete
    final completeResponse = await _apiClient.post(
      ApiConfig.mediaComplete(mediaId),
    );
    final completeData = _getData(completeResponse);

    final rawMediaUrl = completeData['mediaUrl']?.toString().trim();
    if (rawMediaUrl == null || rawMediaUrl.isEmpty || rawMediaUrl == 'null') {
      throw Exception('Media upload completed without a media URL');
    }
    final mediaUrl = rawMediaUrl.startsWith('/')
        ? '${ApiConfig.baseUrl.replaceFirst(RegExp(r'/api/?$'), '')}$rawMediaUrl'
        : rawMediaUrl;
    if (prepared.temporaryFile) {
      try {
        await file.delete();
      } catch (_) {
        // A failed cleanup must not turn a successful upload into an error.
      }
    }
    return {
      'id': mediaId,
      'mediaUrl': mediaUrl,
      'contentType': contentType,
      'sizeBytes': sizeBytes,
      'optimized': prepared.temporaryFile,
    };
  }

  /// Produces a display-ready image before it is sent to Spaces.
  ///
  /// This follows the same broad pattern used by social platforms: preserve
  /// small uploads, but bound oversized dimensions and quality before storage.
  /// PNG files are left untouched so transparent logos and stickers retain
  /// their alpha channel.
  Future<_PreparedUpload> _prepareImageForUpload(String filePath) async {
    final contentType = _getContentType(filePath);
    if (!contentType.startsWith('image/')) {
      return _PreparedUpload(filePath: filePath, contentType: contentType);
    }

    // GIFs may contain multiple frames. Re-encoding them as JPEG would turn
    // an animated sticker into a delayed/static image, so preserve the GIF
    // bytes and frame timing exactly as created.
    if (contentType == 'image/gif') {
      return _PreparedUpload(filePath: filePath, contentType: contentType);
    }

    final original = File(filePath);
    final originalSize = await original.exists() ? await original.length() : 0;
    if (originalSize == 0 ||
        (originalSize <= _maxImageBytes && contentType == 'image/png')) {
      return _PreparedUpload(filePath: filePath, contentType: contentType);
    }

    final temporaryDirectory = await getTemporaryDirectory();
    final outputPath = path.join(
      temporaryDirectory.path,
      'griot_image_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    final inputBytes = await original.readAsBytes();
    Uint8List? compressed;
    for (final quality in <int>[88, 82, 76, 70]) {
      compressed = await FlutterImageCompress.compressWithList(
        inputBytes,
        minWidth: _maxImageDimension,
        minHeight: _maxImageDimension,
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: true,
      );
      if (compressed.length <= _maxImageBytes) break;
    }
    if (compressed == null || compressed.isEmpty) {
      return _PreparedUpload(filePath: filePath, contentType: contentType);
    }
    await File(outputPath).writeAsBytes(compressed, flush: true);
    return _PreparedUpload(
      filePath: outputPath,
      contentType: 'image/jpeg',
      temporaryFile: true,
    );
  }

  static const int _maxImageBytes = 10 * 1024 * 1024;
  static const int _maxImageDimension = 2560;

  String _getContentType(String filePath) {
    final ext = path.extension(filePath).toLowerCase();
    switch (ext) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.gif':
        return 'image/gif';
      case '.webp':
        return 'image/webp';
      case '.mp4':
        return 'video/mp4';
      case '.mov':
        // iOS camera/gallery videos commonly arrive as QuickTime containers.
        return 'video/quicktime';
      case '.m4v':
        return 'video/x-m4v';
      case '.webm':
        return 'video/webm';
      case '.mp3':
        return 'audio/mpeg';
      case '.m4a':
        return 'audio/mp4';
      case '.pdf':
        return 'application/pdf';
      case '.txt':
        return 'text/plain';
      default:
        return 'application/octet-stream';
    }
  }

  dynamic _getData(dynamic response) {
    if (response is Map<String, dynamic>) {
      if (response.containsKey('success')) {
        if (response['success'] == true) {
          return response['data'];
        }
        throw Exception(response['message'] ?? 'Request failed');
      }
    }
    return response;
  }
}

class _PreparedUpload {
  final String filePath;
  final String? contentType;
  final bool temporaryFile;

  const _PreparedUpload({
    required this.filePath,
    this.contentType,
    this.temporaryFile = false,
  });
}
