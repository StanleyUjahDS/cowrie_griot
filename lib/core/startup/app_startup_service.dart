// app_startup_service.dart
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/auth/services/auth_session_service.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/users/providers/user_provider.dart';
import '../../features/users/providers/user_preference_provider.dart';
import '../../features/chat/providers/messaging_provider.dart';
import '../services/push_notification_service.dart';
import '../../features/wallet/providers/wallet_provider.dart';
import '../../features/miner/providers/mining_provider.dart';
import '../../features/miner/providers/referral_provider.dart';
import '../../features/miner/providers/reputation_provider.dart';
import '../services/deep_link_service.dart';

class AppStartupService {
  final AuthSessionService _authSessionService;
  final AuthController _authController;
  final UserProvider _userProvider;
  final UserPreferenceProvider _userPreferenceProvider;
  final MessagingProvider _messagingProvider;
  final WalletProvider _walletProvider;
  final MiningProvider _miningProvider;
  final ReferralProvider _referralProvider;
  final ReputationProvider _reputationProvider;

  AppStartupService({
    required AuthSessionService authSessionService,
    required AuthController authController,
    required UserProvider userProvider,
    required UserPreferenceProvider userPreferenceProvider,
    required MessagingProvider messagingProvider,
    required WalletProvider walletProvider,
    required MiningProvider miningProvider,
    required ReferralProvider referralProvider,
    required ReputationProvider reputationProvider,
  }) : _authSessionService = authSessionService,
       _authController = authController,
       _userProvider = userProvider,
       _userPreferenceProvider = userPreferenceProvider,
       _messagingProvider = messagingProvider,
       _walletProvider = walletProvider,
       _miningProvider = miningProvider,
       _referralProvider = referralProvider,
       _reputationProvider = reputationProvider;

  Future<bool> initialize() async {
    try {
      debugPrint('AppStartup: Starting initialization...');
      // Deep-link setup must never hold the splash screen hostage.
      unawaited(DeepLinkService.instance.initialize());

      // The local profile cache is wallet-scoped and is used only as an
      // immediate offline fallback. A successful server response below
      // remains authoritative and replaces it.

      // 1. Sync Auth State (Storage -> Memory)
      await _authController.restoreSession();

      // Hydrate the wallet-scoped local profile before any network request.
      // This keeps the shell usable when the API is slow or temporarily
      // unavailable; a successful server response below will replace it.
      final localWalletAddress = await _authSessionService
          .getLocalWalletAddress();
      await _userProvider.loadLocalUser(
        expectedWalletAddress: localWalletAddress,
      );

      // 2. Restore Session (Network Check/Refresh)
      AuthSessionStatus status = await _authSessionService
          .restoreSession()
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () {
              debugPrint(
                'AppStartup: Session restore timed out; entering offline mode.',
              );
              return AuthSessionStatus.offline;
            },
          );

      if (status == AuthSessionStatus.needsRegistration) {
        debugPrint('AppStartup: Identity missing. Redirection required.');
        await _clearCachedAccountState();
        return false;
      }

      // 3. Sync Profile and Init Real-time
      if (status == AuthSessionStatus.authenticated) {
        debugPrint('AppStartup: Authenticated. Syncing profile...');
        try {
          // Keep cached profile data visible while the server refreshes it.
          // A bounded refresh prevents a slow API from holding the splash
          // screen indefinitely.
          await _userProvider
              .loadUser(useCachedFallback: false)
              .timeout(const Duration(seconds: 6));
          unawaited(_userPreferenceProvider.loadPreferences());

          final accessToken = await _authSessionService.getAccessToken();
          if (accessToken != null) {
            _messagingProvider.initSocket(accessToken);
          }

          // Warm the initial shell data before navigation. This keeps the
          // branded splash as the single startup loading state instead of
          // entering the app and showing a second conversation spinner.
          try {
            await _warmAppData().timeout(const Duration(seconds: 12));
          } on TimeoutException {
            debugPrint(
              'AppStartup: Initial data warm-up timed out; using cached data.',
            );
          }

          unawaited(PushNotificationService.instance.syncTokenWithBackend());
          unawaited(_messagingProvider.loadBlocks());
        } catch (e) {
          debugPrint('AppStartup: Profile sync failed: $e');

          // If the failure was a 401 (Unauthorized), then our assumed
          // session is actually invalid. Fallback to unauthenticated.
          final errorStr = e.toString();
          if (errorStr.contains('401') ||
              errorStr.toLowerCase().contains('unauthorized')) {
            debugPrint(
              'AppStartup: Session proved invalid (401). Falling back to login.',
            );
            status = AuthSessionStatus.unauthenticated;
            await _clearCachedAccountState();
          }
        }
      }

      // Check status AGAIN if it fell back above
      if (status == AuthSessionStatus.unauthenticated) {
        debugPrint(
          'AppStartup: Wallet exists but no session found. Redirection to login required.',
        );
        await _clearCachedAccountState();
        return false;
      }

      if (status == AuthSessionStatus.offline) {
        debugPrint('AppStartup: App is offline. Proceeding with local data.');
      }

      // CONTRACT: If a wallet exists and status is not 'needsRegistration' or 'unauthenticated',
      // we enter the app.
      return true;
    } catch (e) {
      debugPrint('AppStartup: Critical initialization error: $e');
      return false;
    }
  }

  Future<void> _clearCachedAccountState() async {
    _userProvider.clearUser();
    await _messagingProvider.clearState();
    await _walletProvider.clearState();
  }

  Future<void> _warmAppData() async {
    await Future.wait([
      _walletProvider.loadWallet(force: true),
      _messagingProvider.loadConversations(),
      _messagingProvider.loadRequests(),
      _messagingProvider.loadFriends(),
      _miningProvider.loadStatus(),
      _referralProvider.loadReferralStatus(),
      _reputationProvider.loadReputation(),
    ]);
  }
}
