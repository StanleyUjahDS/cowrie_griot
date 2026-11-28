import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// A consistent media loader for feed content.
///
/// Feed media URLs are stable API URLs. Keeping one cache key for that URL
/// prevents every card/gallery from re-downloading the same asset. Decode
/// sizes remain bounded, but are deliberately large enough that a full-width
/// Tale image does not look soft when the card is expanded.
class GriotFeedMedia extends StatelessWidget {
  const GriotFeedMedia({
    super.key,
    required this.url,
    this.headers,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.cacheHeight,
    this.borderRadius,
    this.backgroundColor,
    this.errorIcon = Icons.broken_image_outlined,
  });

  final String url;
  final Map<String, String>? headers;
  final BoxFit fit;
  final int? cacheWidth;
  final int? cacheHeight;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final IconData errorIcon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final image = CachedNetworkImage(
      imageUrl: url,
      cacheKey: 'griot-feed-v2:$url',
      httpHeaders: headers,
      fit: fit,
      filterQuality: FilterQuality.high,
      memCacheWidth: cacheWidth,
      memCacheHeight: cacheHeight,
      maxWidthDiskCache: cacheWidth,
      maxHeightDiskCache: cacheHeight,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholder: (_, _) => ColoredBox(
        color: colors.surfaceContainerHighest.withValues(alpha: .32),
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.primary,
            ),
          ),
        ),
      ),
      errorWidget: (_, _, _) => ColoredBox(
        color: colors.surfaceContainerHighest.withValues(alpha: .32),
        child: Center(child: Icon(errorIcon, color: colors.onSurfaceVariant)),
      ),
    );
    final content = backgroundColor == null
        ? image
        : ColoredBox(color: backgroundColor!, child: image);
    if (borderRadius == null) return content;
    return ClipRRect(borderRadius: borderRadius!, child: content);
  }
}
