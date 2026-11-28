import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/services/ad_service.dart';
import 'core/services/native_call_service.dart';
import 'core/services/push_notification_service.dart';
import 'core/theme/theme_controller.dart';
import 'firebase_options.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final type = message.data['type']?.toString();
  final status = message.data['status']?.toString().toLowerCase();
  final callId = (message.data['callId'] ?? message.data['call_id'])
      ?.toString()
      .trim();
  if (type == 'call_log' &&
      callId != null &&
      callId.isNotEmpty &&
      const {'ended', 'declined', 'missed', 'failed'}.contains(status)) {
    // Clear any Android/iOS native ringing surface when the terminal push is
    // delivered while the Flutter UI is not running.
    await NativeCallService.instance.end(callId);
  } else if (type == 'incoming_call') {
    try {
      await NativeCallService.instance.showIncoming(message.data);
    } catch (error) {
      debugPrint('NativeCallService: background FCM call failed: $error');
    }
  }
  debugPrint('Handling a background message: ${message.messageId}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The backend verifies Apple purchases with Apple's legacy receipt endpoint.
  // StoreKit 2 exposes only a signed transaction JWS to the Flutter plugin,
  // while StoreKit 1 supplies the base64 app receipt that endpoint requires.
  // Configure this before the IAP provider subscribes to purchaseStream so
  // purchases and restores can be verified and Plus can be granted server-side.
  if (Platform.isIOS) {
    try {
      // ignore: deprecated_member_use
      await InAppPurchaseStoreKitPlatform.enableStoreKit1();
    } catch (error) {
      debugPrint('IAP: unable to configure StoreKit 1: $error');
    }
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // Set background message handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Initialize notification service - don't let it block startup
    unawaited(PushNotificationService.instance.initialize());
    unawaited(NativeCallService.instance.initialize());
  } catch (e) {
    debugPrint('Firebase Initialization Error: $e');
  }

  // Google Mobile Ads owns loading, consent, and mediation configuration.
  debugPrint(
    'Ads: ${AppConfig.adsEnabled ? (AppConfig.usesTestAds ? 'test' : 'production') : 'disabled'} units',
  );
  // Load theme - also non-blocking if possible,
  // but GriotCowrieApp needs it for initial build.
  // We'll keep it awaited for now as it's just SharedPreferences.
  await ThemeController.instance.load();

  // ==========================================================
  // START APP
  // ==========================================================

  runApp(const ToastificationWrapper(child: GriotCowrieApp()));

  // Let the first frame render before the consent form/network work starts.
  // Ad widgets remain gated by AdService.canRequestAds and begin loading only
  // after UMP has completed and notifies them that the SDK is ready.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(AdService.instance.initialize());
  });
}
