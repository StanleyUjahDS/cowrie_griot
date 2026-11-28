import 'package:flutter/material.dart';
import '../../../core/ui/widgets/griot_feed_media.dart';

/// The Camp profile gallery, shared by feed cards, profile cards and readers.
/// Images keep their source proportions; multiple attachments scroll sideways.
class CampTaleMediaGallery extends StatelessWidget {
  const CampTaleMediaGallery({
    super.key,
    required this.urls,
    required this.onOpen,
    this.headers,
  });

  final List<String> urls;
  final ValueChanged<int> onOpen;
  final Map<String, String>? headers;

  @override
  Widget build(BuildContext context) {
    final visible = urls.take(6).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final mediaTileWidth = (availableWidth * .90).clamp(240.0, 340.0);
        final mediaTileHeight = mediaTileWidth * .75;
        Widget tile(int index) => GestureDetector(
          onTap: () => onOpen(index),
          child: ClipRRect(
            // Keep media as one continuous surface. The enclosing Tale card
            // supplies the themed border/elevation; a second media box reads as
            // an image trapped inside another card.
            borderRadius: BorderRadius.circular(17),
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Align(
                    alignment: Alignment.center,
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: visible.length > 1 ? mediaTileHeight : 180,
                        maxHeight: visible.length > 1 ? mediaTileHeight : 520,
                      ),
                      child: GriotFeedMedia(
                        url: visible[index],
                        headers: headers,
                        // Preserve the source aspect ratio while keeping the
                        // full image visible inside the social card.
                        fit: BoxFit.contain,
                        cacheWidth: 1800,
                        cacheHeight: 1800,
                      ),
                    ),
                  ),
                ),
                if (index == visible.length - 1 && urls.length > visible.length)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: .48),
                      child: Center(
                        child: Text(
                          '+${urls.length - visible.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
        final media = visible.length == 1
            ? tile(0)
            : SizedBox(
                height: mediaTileHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.zero,
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, index) =>
                      SizedBox(width: mediaTileWidth, child: tile(index)),
                ),
              );
        return SizedBox(width: availableWidth, child: media);
      },
    );
  }
}
