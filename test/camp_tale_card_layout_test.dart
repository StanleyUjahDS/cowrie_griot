import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:griot_cowrie/features/chat/widgets/camp_tale_components.dart';
import 'package:griot_cowrie/features/chat/widgets/camp_tale_media_gallery.dart';

void main() {
  testWidgets('header keeps author and badges inside a narrow card', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: CampTaleCardSurface(
                child: CampTaleHeader(
                  authorName: 'An author with a long name',
                  subtitle: '@author · now',
                  badges: const [
                    SizedBox(width: 94, child: Text('Technology')),
                    SizedBox(width: 94, child: Text('Part 12/20')),
                  ],
                  menu: IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.more_horiz),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'thread card lays out text and gallery together in a scrolling feed',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: CampTaleCardSurface(
                  child: CampTaleThreadRail(
                    isLast: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CampTaleText(
                          text: List.filled(12, 'Long thread text').join('\n'),
                        ),
                        CampTaleMediaGallery(
                          urls: const ['https://example.invalid/image.png'],
                          onOpen: (_) {},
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
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(CampTaleCardSurface)).height.isFinite,
        isTrue,
      );
      await tester.tap(find.text('Show more'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
