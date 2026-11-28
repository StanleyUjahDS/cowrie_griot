import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:griot_cowrie/features/chat/widgets/camp_tale_components.dart';

void main() {
  testWidgets('short text has no expansion control', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CampTaleText(text: 'A short Tale')),
      ),
    );
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('overflowing text expands in place without opening the card', (
    tester,
  ) async {
    var cardTaps = 0;
    final text = List.generate(12, (i) => 'Line $i').join('\n');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: InkWell(
              onTap: () => cardTaps++,
              child: CampTaleCardSurface(child: CampTaleText(text: text)),
            ),
          ),
        ),
      ),
    );
    final collapsedHeight = tester
        .getSize(find.byType(CampTaleCardSurface))
        .height;
    expect(find.text('Show more'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(cardTaps, 0);
    expect(find.text('Show less'), findsOneWidget);
    expect(
      tester.getSize(find.byType(CampTaleCardSurface)).height,
      greaterThan(collapsedHeight),
    );
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(CampTaleCardSurface)).height,
      collapsedHeight,
    );
    expect(cardTaps, 0);
  });

  testWidgets('each thread part expands its own text independently', (
    tester,
  ) async {
    final text = List.generate(8, (i) => 'Line $i').join('\n');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                CampTaleText(key: const ValueKey('first'), text: text),
                CampTaleText(key: const ValueKey('second'), text: text),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Show more'), findsNWidgets(2));
    await tester.tap(find.text('Show more').first);
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    expect(find.text('Show more'), findsOneWidget);
  });
}
