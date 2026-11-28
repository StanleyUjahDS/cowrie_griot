import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:griot_cowrie/core/ui/widgets/griot_feed_media.dart';
import 'package:griot_cowrie/features/chat/widgets/camp_tale_media_gallery.dart';

void main() {
  for (final count in [1, 3, 8]) {
    testWidgets('profile gallery handles $count attachments on a narrow card', (
      tester,
    ) async {
      int? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: CampTaleMediaGallery(
                  urls: List.generate(
                    count,
                    (i) => 'https://example.invalid/$i.png',
                  ),
                  onOpen: (index) => opened = index,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(GriotFeedMedia), findsWidgets);
      final image = tester.widget<GriotFeedMedia>(
        find.byType(GriotFeedMedia).first,
      );
      expect(image.fit, BoxFit.contain);
      // No forced 4:3 frame: portrait and landscape images retain their proportions.
      expect(find.byType(AspectRatio), findsNothing);
      final size = tester.getSize(find.byType(CampTaleMediaGallery));
      expect(size.height, inInclusiveRange(150, 520));
      await tester.tap(find.byType(GriotFeedMedia).first);
      expect(opened, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
