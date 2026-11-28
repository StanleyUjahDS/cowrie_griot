import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:griot_cowrie/features/chat/screens/tale_public_screen.dart';
import 'package:griot_cowrie/features/chat/services/messaging_api_service.dart';
import 'package:griot_cowrie/features/users/providers/user_provider.dart';
import 'package:griot_cowrie/features/users/models/user_model.dart';
import 'package:griot_cowrie/features/auth/auth_controller.dart';

final tale = <String, dynamic>{
  'id': 'one',
  'threadId': 'thread',
  'threadCount': 2,
  'threadPosition': 1,
  'content': 'The first part.',
  'author': {'id': 'author', 'displayName': 'Author'},
};

class _Api extends Fake implements MessagingApiService {
  @override
  Future<Map<String, dynamic>> getTale(String id) async => tale;
  @override
  Future<Map<String, dynamic>> getTaleThread(String id) async => {
    'items': [
      tale,
      {
        ...tale,
        'id': 'two',
        'threadPosition': 2,
        'content': List.filled(9, 'Second part text').join('\n'),
        'mediaUrls': ['https://example.invalid/tale.png'],
      },
    ],
  };
  @override
  Future<List<Map<String, dynamic>>> getTaleComments(String id) async => [
    {
      'id': 'comment',
      'author_id': 'author',
      'content': 'Comment text',
      'author': {'displayName': 'Comment author'},
    },
    {
      'id': 'reply',
      'parent_comment_id': 'comment',
      'author_id': 'visitor',
      'content': 'Reply text',
      'author': {'displayName': 'Reply author'},
    },
  ];
}

class _User extends Fake implements UserProvider {
  @override
  UserModel? get user => const UserModel(id: 'visitor', walletAddress: '0x123');
}

class _Auth extends Fake implements AuthController {
  @override
  String? get accessToken => null;
}

void main() {
  testWidgets(
    'full reader renders expanded thread, media, comments and replies',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<MessagingApiService>.value(value: _Api()),
            Provider<UserProvider>.value(value: _User()),
            Provider<AuthController>.value(value: _Auth()),
          ],
          child: MaterialApp(
            home: TalePublicScreen(taleId: 'one', initialTale: tale),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('View all 2 parts'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Show fewer parts'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -1000));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
